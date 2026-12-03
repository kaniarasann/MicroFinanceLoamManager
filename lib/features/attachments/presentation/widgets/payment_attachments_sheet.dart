import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../domain/models/models.dart';
import '../../application/attachment_providers.dart';
import '../attachment_copy.dart';
import 'attachment_strip.dart';

/// Opens a payment's attachments (bottom sheet on phones, dialog on wider
/// windows): the payment's own files with Add, and, once reversed, the
/// reversal's files.
Future<void> showPaymentAttachmentsSheet(
  BuildContext context, {
  required Contract contract,
  required LedgerTransaction payment,
  LedgerTransaction? reversal,
}) => showAdaptiveSheet<void>(
  context,
  (BuildContext _) => PaymentAttachmentsSheet(
    contract: contract,
    payment: payment,
    reversal: reversal,
  ),
);

/// A payment's attachments, live from the contract's attachment stream.
/// The ledger transaction itself is never edited: each file is its own
/// linked record.
class PaymentAttachmentsSheet extends ConsumerWidget {
  const PaymentAttachmentsSheet({
    required this.contract,
    required this.payment,
    this.reversal,
    super.key,
  });

  final Contract contract;
  final LedgerTransaction payment;
  final LedgerTransaction? reversal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(attachmentsForContractProvider(contract.id));
    final byParent = attachmentsByParent(async.value ?? const <Attachment>[]);
    final reversal = this.reversal;
    return Column(
      key: const ValueKey<String>('payment_attachments_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    AttachmentCopy.paymentAttachments,
                    style: AppTextStyles.headlineSm,
                  ),
                  Text(
                    '${formatInr(payment.amount)} · '
                    '${formatCivilDate(payment.paidOn)}',
                    style: AppTextStyles.bodyMdTabular.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              key: const ValueKey<String>('payment_attachments_close'),
              tooltip: AttachmentCopy.close,
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        AttachmentStrip(
          key: const ValueKey<String>('payment_attachment_strip'),
          attachments: byParent[payment.id] ?? const <Attachment>[],
          parent: AttachmentParent.transaction(
            txId: payment.id,
            contract: contract,
          ),
          loading: async.isLoading && !async.hasValue,
        ),
        if (reversal != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          AttachmentStrip(
            key: const ValueKey<String>('reversal_attachment_strip'),
            title: AttachmentCopy.reversalAttachments,
            attachments: byParent[reversal.id] ?? const <Attachment>[],
            parent: AttachmentParent.transaction(
              txId: reversal.id,
              contract: contract,
            ),
          ),
        ],
      ],
    );
  }
}
