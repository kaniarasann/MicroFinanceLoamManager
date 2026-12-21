import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/money/money.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/currency_field.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/vault_validation.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../../contracts/presentation/widgets/date_field.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/vault_actions.dart';
import '../../data/vault_repository.dart' show VaultBankInput, WriteOutcome;

/// One bank account typed at set-up.
final class _BankDraft {
  final TextEditingController name = TextEditingController();
  final TextEditingController last4 = TextEditingController();
  final TextEditingController amount = TextEditingController();
  Money? opening;

  void dispose() {
    name.dispose();
    last4.dispose();
    amount.dispose();
  }
}

/// `/vault/setup` (owners only): Set up Vault (Stitch V2, A-2).
///
/// The start date (≤ today, IST), the opening amount in Cash and in each
/// bank account added here (at most [maxSetUpBanks]: the set-up is one
/// batch; more banks are added later in Vault settings). The first bank is
/// the default bank (B-1); "Make default" moves a bank to the top. At least
/// one amount must be above ₹0.
///
/// One error list (`validateVaultSetUp`, the repository's own validator)
/// drives what is shown and the Save gate (`FormGate`). The save is one
/// offline-capable write with one activity entry.
class VaultSetUpScreen extends ConsumerStatefulWidget {
  const VaultSetUpScreen({super.key});

  @override
  ConsumerState<VaultSetUpScreen> createState() => _VaultSetUpScreenState();
}

class _VaultSetUpScreenState extends ConsumerState<VaultSetUpScreen> {
  final FormGate _gate = FormGate();
  final TextEditingController _cashText = TextEditingController();
  final List<_BankDraft> _banks = <_BankDraft>[];
  CivilDate? _startOn;
  Money? _cash;
  String? _failure;

  @override
  void dispose() {
    _cashText.dispose();
    for (final b in _banks) {
      b.dispose();
    }
    super.dispose();
  }

  List<VaultBankInput> _bankInputs() => <VaultBankInput>[
    for (final b in _banks)
      (
        name: b.name.text,
        last4: b.last4.text.trim().isEmpty ? null : b.last4.text.trim(),
        opening: b.opening ?? Money.zero,
      ),
  ];

  /// The single error source (shared with `VaultRepository.setUp`).
  List<FieldError> _errors(CivilDate startOn, CivilDate today) =>
      validateVaultSetUp(
        startOn: startOn,
        today: today,
        cashOpening: _cash ?? Money.zero,
        banks: _bankInputs(),
      );

  void _addBank() => setState(() {
    _banks.add(_BankDraft());
    _gate.touch(VaultFields.banks);
  });

  void _removeBank(int i) => setState(() {
    _banks.removeAt(i).dispose();
    _gate
      ..touch(VaultFields.openings)
      ..touch(VaultFields.banks);
  });

  /// The first bank becomes the default bank (B-1).
  void _makeDefault(int i) => setState(() {
    _banks.insert(0, _banks.removeAt(i));
  });

  Future<void> _save(
    CivilDate startOn,
    CivilDate today,
    List<FieldError> errors,
  ) async {
    final ok = _gate.trySubmit(errors, freeze: today, revealIn: context);
    setState(() {
      if (ok) _failure = null;
    });
    if (!ok) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final r = await ref
          .read(vaultActionsProvider)
          .setUp(
            startOn: startOn,
            cashOpening: _cash ?? Money.zero,
            banks: _bankInputs(),
          );
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            r.outcome == WriteOutcome.queued
                ? 'Saved · will sync'
                : 'Vault set up',
          ),
        ),
      );
      if (!mounted) return;
      setState(_gate.succeeded);
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go(AppRoutes.vault);
      }
    } on AppFailure catch (f) {
      _failed(f.userMessage);
    } on Object {
      _failed(const UnknownFailure(null).userMessage);
    }
  }

  void _failed(String message) {
    if (!mounted) return;
    setState(() {
      _gate.failed();
      _failure = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = _gate.frozenOr<CivilDate>(ref.watch(todayProvider));
    final company = ref.watch(activeCompanyProvider).value;
    final role = ref.watch(currentRoleProvider);
    final size = WindowSize.of(context);

    Widget page(Widget child) => Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const ValueKey<String>('vault_setup_close'),
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          onPressed: _gate.saving
              ? null
              : () => context.canPop()
                    ? context.pop()
                    : context.go(AppRoutes.home),
        ),
        title: const Text('Set up Vault'),
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.dialogMaxWidth,
            ),
            child: child,
          ),
        ),
      ),
    );

    if (role != Role.owner) {
      return page(
        const Center(
          key: ValueKey<String>('vault_setup_owner_only'),
          child: Text(
            'Only owners can set up the Vault.',
            style: AppTextStyles.bodyLg,
          ),
        ),
      );
    }
    if (company == null) {
      return page(const Center(child: CircularProgressIndicator()));
    }
    if (company.vaultEnabled && !_gate.frozen) {
      return page(
        Padding(
          padding: AppInsets.emptyState,
          child: Column(
            key: const ValueKey<String>('vault_setup_done'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const LedgerBanner(
                text: 'The Vault is already set up for this company.',
                kind: StatusKind.info,
                icon: Icons.info_outline,
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: () => context.go(AppRoutes.vault),
                child: const Text('Open Vault'),
              ),
            ],
          ),
        ),
      );
    }

    final startOn = _startOn ?? today;
    final errors = _errors(startOn, today);
    final busy = _gate.saving;
    final total = Money.sum(<Money>[
      _cash ?? Money.zero,
      for (final b in _banks) b.opening ?? Money.zero,
    ]);
    final openingsError = _gate.errorFor(errors, VaultFields.openings);
    final bankErrors = <String>{
      for (final f in <String>[
        VaultFields.name,
        VaultFields.last4,
        VaultFields.banks,
      ])
        ?_gate.errorFor(errors, f),
    };

    return page(
      SingleChildScrollView(
        key: const ValueKey<String>('vault_setup'),
        padding: EdgeInsets.fromLTRB(
          size.margin,
          AppSpacing.sm,
          size.margin,
          AppSpacing.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const LedgerBanner(
              text:
                  'Vault tracks money coming into and going out of the '
                  'business. Loans and collections count from the start '
                  'date.',
              kind: StatusKind.info,
              icon: Icons.info_outline,
            ),
            const SizedBox(height: AppSpacing.lg),
            DateField(
              fieldKey: const ValueKey<String>('vault_setup_start'),
              label: 'Start date',
              value: startOn,
              first: CivilDate(today.year - 10, 4, 1),
              last: today,
              errorText: _gate.errorFor(errors, VaultFields.startOn),
              onChanged: (CivilDate d) {
                if (busy) return;
                setState(() {
                  _startOn = d;
                  _gate.touch(VaultFields.startOn);
                });
              },
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Opening balances are what each account held on this date.',
              style: AppTextStyles.bodySm.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            KeyedSubtree(
              key: _gate.anchor(VaultFields.openings),
              child: _openingCard(
                busy: busy,
                total: total,
                openingsError: openingsError,
                bankErrors: bankErrors,
              ),
            ),
            if (_failure != null) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              LedgerBanner(
                key: const ValueKey<String>('vault_setup_failure'),
                text: _failure!,
                kind: StatusKind.overdue,
                icon: Icons.error_outline,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              key: const ValueKey<String>('vault_setup_save'),
              onPressed: busy
                  ? null
                  : () => unawaited(_save(startOn, today, errors)),
              child: Text(busy ? 'Saving…' : 'Start Vault'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _openingCard({
    required bool busy,
    required Money total,
    required String? openingsError,
    required Set<String> bankErrors,
  }) {
    final atLimit = _banks.length >= maxSetUpBanks;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.lgAll,
        border: Border.all(color: AppColors.border),
      ),
      child: Padding(
        padding: AppInsets.cardCompact,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: const Text(
                'Opening balances',
                style: AppTextStyles.titleMd,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            CurrencyField(
              key: const ValueKey<String>('vault_setup_cash'),
              controller: _cashText,
              label: 'Cash',
              enabled: !busy,
              onChanged: (Money? m) => setState(() {
                _cash = m;
                _gate.touch(VaultFields.openings);
              }),
            ),
            for (var i = 0; i < _banks.length; i++) ...<Widget>[
              const Divider(height: AppSpacing.xl),
              _bankRow(i, busy: busy),
            ],
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey<String>('vault_setup_add_bank'),
                onPressed: busy || atLimit ? null : _addBank,
                icon: const Icon(Icons.add),
                label: const Text('Add bank account'),
              ),
            ),
            if (atLimit)
              Text(
                'Up to $maxSetUpBanks bank accounts now. Add more later in '
                'Vault settings.',
                key: const ValueKey<String>('vault_setup_bank_limit'),
                style: AppTextStyles.bodySmTabular.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            for (final message in bankErrors)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  message,
                  key: ValueKey<String>('vault_setup_bank_error_$message'),
                  style: AppTextStyles.bodySm.copyWith(
                    color: AppColors.overdue,
                  ),
                ),
              ),
            const Divider(height: AppSpacing.xl),
            Row(
              children: <Widget>[
                const Expanded(
                  child: Text('Opening capital', style: AppTextStyles.titleMd),
                ),
                const SizedBox(width: AppSpacing.sm),
                MoneyText(
                  total,
                  key: const ValueKey<String>('vault_setup_total'),
                  style: AppTextStyles.headlineSm,
                ),
              ],
            ),
            if (openingsError != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                openingsError,
                key: const ValueKey<String>('vault_setup_openings_error'),
                style: AppTextStyles.bodySm.copyWith(color: AppColors.overdue),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _bankRow(int i, {required bool busy}) {
    final b = _banks[i];
    return Column(
      key: ObjectKey(b),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          key: ValueKey<String>('vault_setup_bank_name_$i'),
          controller: b.name,
          enabled: !busy,
          maxLength: maxVaultAccountName,
          maxLengthEnforcement: MaxLengthEnforcement.none,
          textCapitalization: TextCapitalization.words,
          onChanged: (String _) =>
              setState(() => _gate.touch(VaultFields.name)),
          decoration: const InputDecoration(
            labelText: 'Bank name',
            hintText: 'e.g. HDFC Current',
            counterText: '',
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          key: ValueKey<String>('vault_setup_bank_last4_$i'),
          controller: b.last4,
          enabled: !busy,
          keyboardType: TextInputType.number,
          style: AppTextStyles.bodyLgTabular,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          onChanged: (String _) =>
              setState(() => _gate.touch(VaultFields.last4)),
          decoration: const InputDecoration(
            labelText: 'Last 4 digits (optional)',
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        CurrencyField(
          key: ValueKey<String>('vault_setup_bank_opening_$i'),
          controller: b.amount,
          label: 'Opening balance',
          enabled: !busy,
          onChanged: (Money? m) => setState(() {
            b.opening = m;
            _gate.touch(VaultFields.openings);
          }),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: <Widget>[
            if (i == 0)
              const StatusPill(
                key: ValueKey<String>('vault_setup_default_pill'),
                label: 'Default bank',
                kind: StatusKind.info,
                icon: Icons.star_outline,
              )
            else
              TextButton(
                key: ValueKey<String>('vault_setup_bank_default_$i'),
                onPressed: busy ? null : () => _makeDefault(i),
                child: const Text('Make default'),
              ),
            TextButton.icon(
              key: ValueKey<String>('vault_setup_bank_remove_$i'),
              onPressed: busy ? null : () => _removeBank(i),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Remove'),
            ),
          ],
        ),
      ],
    );
  }
}
