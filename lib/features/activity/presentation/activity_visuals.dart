import 'package:flutter/material.dart';

import '../../../core/widgets/status_pill.dart';
import '../../../domain/activity/activity_feed.dart';
import '../../../domain/models/models.dart';

/// The icon of an activity type (always shown with its text label).
IconData activityTypeIcon(ActivityType t) => switch (t) {
  ActivityType.loanCreated => Icons.add_card_outlined,
  ActivityType.loanOnboarded => Icons.history_edu_outlined,
  ActivityType.loanRolledOver => Icons.autorenew,
  ActivityType.loanCancelled => Icons.cancel_outlined,
  ActivityType.loanRenamed => Icons.drive_file_rename_outline,
  ActivityType.paymentRecorded => Icons.payments_outlined,
  ActivityType.paymentReversed => Icons.undo,
  ActivityType.waiverRecorded => Icons.money_off_outlined,
  ActivityType.openingBalanceReversed => Icons.undo,
  ActivityType.onboardingRepaired => Icons.build_outlined,
  ActivityType.borrowerAdded => Icons.person_add_alt_outlined,
  ActivityType.borrowerEdited => Icons.edit_outlined,
  ActivityType.borrowerArchived => Icons.archive_outlined,
  ActivityType.installmentRescheduled => Icons.event_repeat_outlined,
  ActivityType.companyCreated => Icons.add_business_outlined,
  ActivityType.memberJoined => Icons.group_add_outlined,
  ActivityType.memberRoleChanged => Icons.manage_accounts_outlined,
  ActivityType.memberRemoved => Icons.person_remove_outlined,
  ActivityType.memberLeft => Icons.logout,
  ActivityType.inviteSent => Icons.send_outlined,
  ActivityType.inviteRevoked => Icons.block,
  ActivityType.companySettingsChanged => Icons.edit_note_outlined,
  ActivityType.attachmentAdded => Icons.attach_file,
  ActivityType.attachmentRemoved => Icons.delete_outline,
  ActivityType.borrowerLocationSet => Icons.location_on_outlined,
  ActivityType.interestRateChanged => Icons.percent,
  ActivityType.interestWaived => Icons.money_off_outlined,
  ActivityType.interestCapitalised => Icons.add_circle_outline,
  ActivityType.interestDeferred => Icons.update,
  ActivityType.promiseRecorded => Icons.handshake_outlined,
  ActivityType.promiseWithdrawn => Icons.event_busy_outlined,
  ActivityType.combinedPaymentRecorded => Icons.call_split,
  ActivityType.vaultSetUp => Icons.account_balance_outlined,
  ActivityType.vaultStartChanged => Icons.event_outlined,
  ActivityType.vaultAccountAdded => Icons.account_balance_wallet_outlined,
  ActivityType.vaultAccountEdited => Icons.edit_outlined,
  ActivityType.vaultAccountArchived => Icons.archive_outlined,
  ActivityType.vaultDefaultBankChanged => Icons.star_outline,
  ActivityType.vaultEntryRecorded => Icons.receipt_long_outlined,
  ActivityType.vaultTransferRecorded => Icons.swap_horiz,
  ActivityType.vaultEntryReversed => Icons.undo,
  ActivityType.lenderAdded => Icons.person_add_alt_outlined,
  ActivityType.lenderEdited => Icons.edit_outlined,
  ActivityType.vaultCategoryAdded => Icons.label_outline,
};

/// Token colours of a tone: navy (neutral), sage (money in), terracotta
/// (cancel / reversal), amber (reschedule).
StatusKind activityStatusKind(ActivityTone tone) => switch (tone) {
  ActivityTone.neutral => StatusKind.info,
  ActivityTone.moneyIn => StatusKind.collected,
  ActivityTone.destructive => StatusKind.overdue,
  ActivityTone.schedule => StatusKind.upcoming,
};

/// The type pill: icon + label in the type's tone.
StatusPill activityTypePill(ActivityType t, {Key? key}) => StatusPill(
  key: key,
  label: activityTypeLabel(t),
  kind: activityStatusKind(activityTone(t)),
  icon: activityTypeIcon(t),
);

/// The pill of one entry: like [activityTypePill], but a reversal of an
/// interest-loan action reads "… reversed" with an undo icon in terracotta.
StatusPill activityEventPill(ActivityEvent e, {Key? key}) => StatusPill(
  key: key,
  label: activityEventLabel(e),
  kind: activityStatusKind(activityEventTone(e)),
  icon: isActivityReversal(e) ? Icons.undo : activityTypeIcon(e.type),
);
