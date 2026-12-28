import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/detail_section.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../promises/application/promise_providers.dart';
import 'active_contract_card.dart';
import 'closed_contract_card.dart';
import 'ledger_entry_tile.dart';

/// The profile's Loans tab: the active loan cards (each with "Record ₹X"
/// and a tap to open), then collapsed sections for the closed loans (with
/// the rolled-over successor link), the cancelled loans (only when there
/// is one) and the full ledger, and the recent receipts at the bottom.
/// The recent receipts hide while the ledger is open, which already lists
/// them, so a payment is never shown twice.
class BorrowerLoansTab extends ConsumerStatefulWidget {
  const BorrowerLoansTab({required this.summary, super.key});

  final BorrowerSummary summary;

  @override
  ConsumerState<BorrowerLoansTab> createState() => _BorrowerLoansTabState();
}

class _BorrowerLoansTabState extends ConsumerState<BorrowerLoansTab> {
  bool _ledgerOpen = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.summary;
    final promiseViews = ref.watch(activePromiseViewsProvider).value;
    void open(String id) =>
        unawaited(context.push<void>(AppRoutes.contract(id)));
    return Column(
      key: const ValueKey<String>('borrower_loans_tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Semantics(
            header: true,
            child: Text(
              'Active (${s.active.length})',
              style: AppTextStyles.titleMdTabular,
            ),
          ),
        ),
        if (s.active.isEmpty)
          const _InlineEmpty(text: 'No active loans.')
        else
          for (final p in s.active) ...<Widget>[
            ActiveContractCard(
              projection: p,
              promise: promiseViews?[p.contract.id],
              onOpen: () => open(p.contract.id),
              onRecord: () => unawaited(
                context.push<void>(AppRoutes.recordPayment(p.contract.id)),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
        const SizedBox(height: AppSpacing.sm),
        // Closed loans, Cancelled (only when there is one) and the Ledger:
        // slim collapsed rows in one card.
        AppCard(
          key: const ValueKey<String>('loan_history_card'),
          padding: AppCardPadding.none,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              DetailSection(
                key: const ValueKey<String>('closed_section'),
                bordered: false,
                title: 'Closed loans (${s.closed.length})',
                child: s.closed.isEmpty
                    ? const _MutedText(text: 'No closed loans.')
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (final c in s.closed) ...<Widget>[
                            ClosedContractCard(
                              contract: c,
                              successor: c.rolledOverToContractId == null
                                  ? null
                                  : s.contractsById[c.rolledOverToContractId],
                              onOpen: () => open(c.id),
                              onOpenSuccessor: c.rolledOverToContractId == null
                                  ? null
                                  : () => open(c.rolledOverToContractId!),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                          ],
                        ],
                      ),
              ),
              if (s.cancelled.isNotEmpty) ...<Widget>[
                const Divider(height: AppSizes.borderWidth),
                DetailSection(
                  key: const ValueKey<String>('cancelled_section'),
                  bordered: false,
                  title: 'Cancelled (${s.cancelled.length})',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      for (final c in s.cancelled) ...<Widget>[
                        ClosedContractCard(
                          contract: c,
                          onOpen: () => open(c.id),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                    ],
                  ),
                ),
              ],
              const Divider(height: AppSizes.borderWidth),
              DetailSection(
                key: const ValueKey<String>('ledger_section'),
                bordered: false,
                title: 'Ledger',
                onExpandedChanged: (bool open) =>
                    setState(() => _ledgerOpen = open),
                child: s.ledger.isEmpty
                    ? const _MutedText(text: 'No transactions yet.')
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (var i = 0; i < s.ledger.length; i++) ...<Widget>[
                            if (i > 0) const Divider(),
                            LedgerEntryTile(entry: s.ledger[i]),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
        if (!_ledgerOpen) ...<Widget>[
          const SectionHeader(title: 'Recent receipts'),
          if (s.recentReceipts.isEmpty)
            const _InlineEmpty(text: 'No payments recorded yet.')
          else
            AppCard(
              key: const ValueKey<String>('recent_receipts'),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (var i = 0; i < s.recentReceipts.length; i++) ...<Widget>[
                    if (i > 0) const Divider(),
                    LedgerEntryTile(entry: s.recentReceipts[i]),
                  ],
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _MutedText extends StatelessWidget {
  const _MutedText({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
  );
}

class _InlineEmpty extends StatelessWidget {
  const _InlineEmpty({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => AppCard(child: _MutedText(text: text));
}
