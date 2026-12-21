import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/civil_date.dart';
import '../../../core/time/today_provider.dart';
import '../../../core/widgets/form_gate.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../domain/ledger/vault_ledger.dart';
import '../../../domain/models/models.dart';
import '../../contracts/presentation/widgets/ledger_banner.dart';
import '../application/vault_providers.dart';
import '../data/vault_repository.dart'
    show LedgerWriteResult, VaultSnapshot, WriteOutcome;

// Shared plumbing of the Vault forms (Task 8): what they validate against,
// the save sequence (FormGate → one write → snack bar → close), the sheet
// header and the account order of the pickers.

/// What a Vault form validates against. Frozen by the form's [FormGate]
/// while a save is in flight, so the form never re-validates against its
/// own write (it lands in the local cache before the server ack).
typedef VaultFormView = ({
  VaultSnapshot vault,
  VaultSettings settings,
  List<VaultFlow> flows,
  CivilDate today,
});

/// The live [VaultFormView], or null while the Vault is loading (or not
/// set up, or the user is not an owner).
VaultFormView? watchVaultFormView(WidgetRef ref) {
  final vault = ref.watch(vaultSnapshotProvider).value;
  final flows = ref.watch(vaultFlowsProvider).value;
  final today = ref.watch(todayProvider);
  final settings = vault?.settings;
  if (vault == null || settings == null || flows == null) return null;
  return (vault: vault, settings: settings, flows: flows, today: today);
}

/// The accounts a picker offers: unarchived, Cash first, then the banks
/// by name.
List<VaultAccount> vaultPickableAccounts(Iterable<VaultAccount> accounts) =>
    <VaultAccount>[
      for (final a in accounts)
        if (!a.archived) a,
    ]..sort(
      (VaultAccount a, VaultAccount b) => a.isCash != b.isCash
          ? (a.isCash ? -1 : 1)
          : a.nameLower.compareTo(b.nameLower),
    );

/// The balance of [accountId] at the end of [on] (every flow dated ≤ it).
VaultBalances vaultBalancesOn(
  List<VaultFlow> flows,
  Iterable<VaultAccount> accounts,
  CivilDate on,
) => balancesAsOf(flows, <String>[for (final a in accounts) a.id], on);

/// The snack bar text after a save: queued offline, or [done].
String vaultSavedMessage(LedgerWriteResult r, String done) =>
    r.outcome == WriteOutcome.queued ? 'Saved · will sync' : done;

/// The save sequence of a Vault form, shared by every sheet: FormGate
/// decides (one error list drives the errors shown and the gate), the
/// write is one repository action (one batch, one activity entry), the
/// outcome is a snack bar ("Saved · will sync" when queued offline), and
/// the sheet closes with `true`. A failure keeps the form and shows
/// [failure].
mixin VaultFormSave<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  /// This form's gate (see [newGate]).
  late final FormGate gate = newGate();

  /// The gate to use: errors show once touched or after Save. Override
  /// for [FormGate.immediate].
  FormGate newGate() => FormGate();

  /// The last save's failure message, shown above Save.
  String? failure;

  /// Runs the save. [write] returns null when there was nothing to write
  /// (an edit with no change): the sheet just closes.
  Future<void> runVaultSave({
    required List<FieldError> errors,
    required Object freeze,
    required Future<LedgerWriteResult?> Function() write,
    required String done,
  }) async {
    final ok = gate.trySubmit(errors, freeze: freeze, revealIn: context);
    setState(() {
      if (ok) failure = null;
    });
    if (!ok) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final r = await write();
      if (r != null) {
        messenger?.showSnackBar(
          SnackBar(content: Text(vaultSavedMessage(r, done))),
        );
      }
      if (!mounted) return;
      setState(gate.succeeded);
      navigator.pop(true);
    } on AppFailure catch (f) {
      _failed(f.userMessage);
    } on Object {
      _failed(const UnknownFailure(null).userMessage);
    }
  }

  void _failed(String message) {
    if (!mounted) return;
    setState(() {
      gate.failed();
      failure = message;
    });
  }

  /// The failure banner (nothing when there is no failure).
  List<Widget> failureBanner(String key) => <Widget>[
    if (failure != null) ...<Widget>[
      const SizedBox(height: AppSpacing.md),
      LedgerBanner(
        key: ValueKey<String>(key),
        text: failure!,
        kind: StatusKind.overdue,
        icon: Icons.error_outline,
      ),
    ],
  ];

  /// The spinner shown inside a busy Save button.
  static const Widget savingIndicator = SizedBox.square(
    dimension: AppSizes.iconSm,
    child: CircularProgressIndicator(
      strokeWidth: 2,
      color: AppColors.onPrimary,
    ),
  );
}

/// A sheet / dialog title row with a close button (disabled while saving).
class VaultSheetHeader extends StatelessWidget {
  const VaultSheetHeader({
    required this.title,
    required this.busy,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final bool busy;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(title, style: AppTextStyles.headlineSm),
            ),
            if (subtitle != null)
              Text(
                subtitle!,
                style: AppTextStyles.bodyMdTabular.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
      ),
      IconButton(
        key: const ValueKey<String>('vault_sheet_close'),
        tooltip: 'Close',
        icon: const Icon(Icons.close),
        onPressed: busy ? null : () => Navigator.of(context).pop(),
      ),
    ],
  );
}

/// The body shown while a sheet's Vault data loads.
class VaultSheetLoading extends StatelessWidget {
  const VaultSheetLoading({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: AppInsets.emptyState,
    child: Center(child: CircularProgressIndicator()),
  );
}
