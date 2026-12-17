import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../domain/ledger/ledger.dart';

/// The icon of a timeline entry kind (always shown beside its label).
IconData timelineEntryIcon(TimelineEntryKind k) => switch (k) {
  TimelineEntryKind.loanCreated => Icons.account_balance_wallet_outlined,
  TimelineEntryKind.loanOnboarded => Icons.input,
  TimelineEntryKind.rolloverIn ||
  TimelineEntryKind.rolloverOut => Icons.swap_horiz,
  TimelineEntryKind.closed => Icons.task_alt,
  TimelineEntryKind.cancelled => Icons.block,
  TimelineEntryKind.payment => Icons.payments_outlined,
  TimelineEntryKind.reversal => Icons.undo,
  TimelineEntryKind.waiver => Icons.money_off,
  TimelineEntryKind.reschedule => Icons.event_repeat,
  TimelineEntryKind.promiseRecorded => Icons.handshake_outlined,
  TimelineEntryKind.promiseKept => Icons.check_circle_outline,
  TimelineEntryKind.promiseBroken => Icons.error_outline,
  TimelineEntryKind.promiseWithdrawn => Icons.remove_circle_outline,
  TimelineEntryKind.rateChange => Icons.percent,
  TimelineEntryKind.interestWaived => Icons.money_off,
  TimelineEntryKind.interestCapitalised => Icons.add_circle_outline,
  TimelineEntryKind.interestDeferred => Icons.schedule,
  TimelineEntryKind.eventUndone => Icons.undo,
  TimelineEntryKind.attachmentAdded => Icons.attach_file,
  TimelineEntryKind.attachmentRemoved => Icons.link_off,
  TimelineEntryKind.renamed => Icons.drive_file_rename_outline,
};

/// The tint of a timeline entry's icon badge.
StatusKind timelineEntryStatus(TimelineEntryKind k) => switch (k) {
  TimelineEntryKind.payment ||
  TimelineEntryKind.promiseKept ||
  TimelineEntryKind.closed => StatusKind.collected,
  TimelineEntryKind.reversal ||
  TimelineEntryKind.promiseBroken ||
  TimelineEntryKind.cancelled => StatusKind.overdue,
  TimelineEntryKind.promiseRecorded ||
  TimelineEntryKind.reschedule ||
  TimelineEntryKind.interestCapitalised ||
  TimelineEntryKind.interestDeferred => StatusKind.upcoming,
  TimelineEntryKind.attachmentAdded ||
  TimelineEntryKind.attachmentRemoved ||
  TimelineEntryKind.promiseWithdrawn ||
  TimelineEntryKind.eventUndone => StatusKind.neutral,
  _ => StatusKind.info,
};

/// Chart marker glyph (Stitch P3: ✓ + % ! • and friends), so a marker is
/// never told apart by colour alone.
IconData markerGlyph(BalanceMarkerKind k) => switch (k) {
  BalanceMarkerKind.payment => Icons.check,
  BalanceMarkerKind.reversal => Icons.undo,
  BalanceMarkerKind.waiver => Icons.remove,
  BalanceMarkerKind.capitalise => Icons.add,
  BalanceMarkerKind.rateChange => Icons.percent,
  BalanceMarkerKind.promiseRecorded => Icons.circle,
  BalanceMarkerKind.promiseKept => Icons.done_all,
  BalanceMarkerKind.promiseBroken => Icons.priority_high,
  BalanceMarkerKind.rollover => Icons.swap_horiz,
};

/// Chart marker fill.
Color markerColor(BalanceMarkerKind k) => switch (k) {
  BalanceMarkerKind.payment ||
  BalanceMarkerKind.promiseKept => AppColors.collected,
  BalanceMarkerKind.reversal ||
  BalanceMarkerKind.promiseBroken => AppColors.overdue,
  BalanceMarkerKind.capitalise ||
  BalanceMarkerKind.promiseRecorded => AppColors.upcoming,
  BalanceMarkerKind.waiver ||
  BalanceMarkerKind.rateChange ||
  BalanceMarkerKind.rollover => AppColors.primary,
};
