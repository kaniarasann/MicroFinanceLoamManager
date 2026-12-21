/// Pure validators for the Vault write paths (2026-12-17 run, Task 5).
///
/// Each returns every failure (empty = valid). `VaultRepository` throws the
/// first one as a `ValidationFailure`; the Vault forms (Task 8) bind the
/// same lists to `FormGate`, so a shown error and a blocked save agree.
library;

import '../../core/money/inr_format.dart';
import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/vault_account.dart';
import '../models/vault_category.dart';
import '../activity/activity_builder.dart' show vaultEntryTypeLabel;
import '../models/vault_entry.dart';
import '../models/vault_lender.dart';
import 'lender_interest.dart' show replayLender;
import 'validators.dart' show ValidationError;
import 'vault_accounts.dart';
import 'vault_ledger.dart' show startDateChangeBlocker;

/// Form field names of the Vault errors.
abstract final class VaultFields {
  static const String name = 'name';
  static const String last4 = 'last4';
  static const String amount = 'amount';
  static const String on = 'on';
  static const String type = 'type';
  static const String accountId = 'accountId';
  static const String toAccountId = 'toAccountId';
  static const String lenderId = 'lenderId';
  static const String categoryId = 'categoryId';
  static const String note = 'note';
  static const String reason = 'reason';
  static const String startOn = 'startOn';
  static const String openings = 'openings';
  static const String banks = 'banks';
  static const String vault = 'vault';
}

/// Longest account name (B-1).
const int maxVaultAccountName = 40;

/// Longest custom category name (C-2).
const int maxVaultCategoryName = 30;

/// Longest note / reversal reason (C-1, C-3).
const int maxVaultNote = 200;

/// Most bank accounts created in the one set-up batch. Every bank adds a
/// rules lookup (`existsAfter`) to that batch, and production allows 20
/// per batch; the batch also reads the company, settings, Cash and the
/// activity doc. More banks are added afterwards, one batch each.
const int maxSetUpBanks = 10;

final RegExp _last4 = RegExp(r'^[0-9]{4}$');

/// Name of a new or renamed account: 1–40 characters, unique among
/// [accounts] ignoring case (archived included, [exceptId] skipped).
List<ValidationError> validateVaultAccountName(
  String name,
  Iterable<VaultAccount> accounts, {
  String? exceptId,
}) {
  final n = name.trim();
  if (n.isEmpty) {
    return const <ValidationError>[
      ValidationError(VaultFields.name, 'Enter a name.'),
    ];
  }
  if (n.length > maxVaultAccountName) {
    return const <ValidationError>[
      ValidationError(
        VaultFields.name,
        'Keep the name within $maxVaultAccountName characters.',
      ),
    ];
  }
  final lower = n.toLowerCase();
  for (final a in accounts) {
    if (a.id != exceptId && a.name.trim().toLowerCase() == lower) {
      return const <ValidationError>[
        ValidationError(VaultFields.name, 'Name already used.'),
      ];
    }
  }
  return const <ValidationError>[];
}

/// Optional last 4 digits of a bank account number.
List<ValidationError> validateLast4(String? last4) {
  final v = last4?.trim() ?? '';
  return v.isEmpty || _last4.hasMatch(v)
      ? const <ValidationError>[]
      : const <ValidationError>[
          ValidationError(VaultFields.last4, 'Enter exactly 4 digits.'),
        ];
}

/// Optional note (≤ 200 characters).
List<ValidationError> validateVaultNote(String? note) =>
    (note?.trim().length ?? 0) > maxVaultNote
    ? const <ValidationError>[
        ValidationError(
          VaultFields.note,
          'Keep the note within $maxVaultNote characters.',
        ),
      ]
    : const <ValidationError>[];

/// Vault start: on or before [today] (IST).
List<ValidationError> validateVaultStart(CivilDate startOn, CivilDate today) =>
    startOn.isAfter(today)
    ? const <ValidationError>[
        ValidationError(
          VaultFields.startOn,
          'The start date cannot be in the future.',
        ),
      ]
    : const <ValidationError>[];

/// A-2 set-up: the start date, each opening amount ≥ ₹0 and at least one
/// > ₹0, at most [maxSetUpBanks] banks, and each bank name / last 4 valid
/// and unique (Cash included).
List<ValidationError> validateVaultSetUp({
  required CivilDate startOn,
  required CivilDate today,
  required Money cashOpening,
  required List<({String name, String? last4, Money opening})> banks,
}) {
  final errors = <ValidationError>[...validateVaultStart(startOn, today)];
  final amounts = <Money>[cashOpening, for (final b in banks) b.opening];
  if (amounts.any((Money m) => m.isNegative)) {
    errors.add(
      const ValidationError(
        VaultFields.openings,
        'Opening amounts cannot be below ₹0.',
      ),
    );
  } else if (!amounts.any((Money m) => m.isPositive)) {
    errors.add(
      const ValidationError(
        VaultFields.openings,
        'Enter an opening amount above ₹0 for at least one account.',
      ),
    );
  }
  if (banks.length > maxSetUpBanks) {
    errors.add(
      const ValidationError(
        VaultFields.banks,
        'Add at most $maxSetUpBanks bank accounts now. You can add more '
        'later in Vault settings.',
      ),
    );
  }
  final seen = <String>{'cash'};
  for (final b in banks) {
    final n = b.name.trim();
    if (n.isEmpty || n.length > maxVaultAccountName) {
      errors.add(
        const ValidationError(
          VaultFields.name,
          'Give every bank account a name of 1–$maxVaultAccountName '
          'characters.',
        ),
      );
    } else if (!seen.add(n.toLowerCase())) {
      errors.add(const ValidationError(VaultFields.name, 'Name already used.'));
    }
    errors.addAll(validateLast4(b.last4));
  }
  return errors;
}

/// The date of a new entry, transfer or reversal: Vault start ≤ [on] ≤
/// [today] (C-1).
List<ValidationError> validateVaultDate(
  CivilDate on, {
  required CivilDate startOn,
  required CivilDate today,
}) {
  if (on.isAfter(today)) {
    return const <ValidationError>[
      ValidationError(VaultFields.on, 'The date cannot be in the future.'),
    ];
  }
  if (on.isBefore(startOn)) {
    return <ValidationError>[
      ValidationError(
        VaultFields.on,
        'Pick a date on or after the Vault start, '
        '${formatCivilDate(startOn)}.',
      ),
    ];
  }
  return const <ValidationError>[];
}

/// An account a new entry may use: known and not archived.
bool _usable(String? id, Iterable<VaultAccount> accounts) =>
    id != null && accounts.any((VaultAccount a) => a.id == id && !a.archived);

/// C-1 / C-2: a regular entry (every type except opening capital,
/// transfer and reversal). [lenderName] / [lenderOutstanding] describe the
/// chosen lender; a principal repayment above [lenderOutstanding] (when
/// known) is blocked (D-2).
List<ValidationError> validateVaultEntry({
  required VaultEntryType type,
  required Money amount,
  required CivilDate on,
  required String? accountId,
  required Iterable<VaultAccount> accounts,
  required CivilDate startOn,
  required CivilDate today,
  String? lenderId,
  String? lenderName,
  Money? lenderOutstanding,
  String? categoryId,
  Iterable<VaultCategory> categories = const <VaultCategory>[],
  String? note,
}) {
  final errors = <ValidationError>[];
  if (type == VaultEntryType.openingCapital ||
      type == VaultEntryType.transfer ||
      type == VaultEntryType.reversal) {
    errors.add(
      const ValidationError(VaultFields.type, 'Choose an entry type.'),
    );
  }
  if (!amount.isPositive) {
    errors.add(
      const ValidationError(VaultFields.amount, 'Enter an amount above ₹0.'),
    );
  } else if (type == VaultEntryType.lenderPrincipalRepaid &&
      lenderOutstanding != null &&
      amount > lenderOutstanding) {
    errors.add(
      ValidationError(
        VaultFields.amount,
        'More than the ${formatInr(lenderOutstanding)} outstanding to '
        '${lenderName ?? 'this lender'}.',
      ),
    );
  }
  errors.addAll(validateVaultDate(on, startOn: startOn, today: today));
  if (!_usable(accountId, accounts)) {
    errors.add(
      const ValidationError(VaultFields.accountId, 'Choose an account.'),
    );
  }
  if (type.isLender && (lenderId == null || lenderId.isEmpty)) {
    errors.add(const ValidationError(VaultFields.lenderId, 'Choose a lender.'));
  }
  final noteText = note?.trim() ?? '';
  if (type == VaultEntryType.expense) {
    final known =
        categoryId != null &&
        (presetExpenseCategory(categoryId) != null ||
            categories.any((VaultCategory c) => c.id == categoryId));
    if (!known) {
      errors.add(
        const ValidationError(VaultFields.categoryId, 'Choose a category.'),
      );
    } else if (categoryId == otherCategoryId && noteText.isEmpty) {
      errors.add(
        const ValidationError(VaultFields.note, 'Add a note for "Other".'),
      );
    }
  }
  errors.addAll(validateVaultNote(note));
  return errors;
}

/// B-2: a transfer between two different, usable accounts.
List<ValidationError> validateVaultTransfer({
  required Money amount,
  required CivilDate on,
  required String? fromAccountId,
  required String? toAccountId,
  required Iterable<VaultAccount> accounts,
  required CivilDate startOn,
  required CivilDate today,
  String? note,
}) {
  final errors = <ValidationError>[];
  if (!amount.isPositive) {
    errors.add(
      const ValidationError(VaultFields.amount, 'Enter an amount above ₹0.'),
    );
  }
  errors.addAll(validateVaultDate(on, startOn: startOn, today: today));
  if (!_usable(fromAccountId, accounts)) {
    errors.add(
      const ValidationError(VaultFields.accountId, 'Choose an account.'),
    );
  }
  if (!_usable(toAccountId, accounts)) {
    errors.add(
      const ValidationError(VaultFields.toAccountId, 'Choose an account.'),
    );
  } else if (toAccountId == fromAccountId) {
    errors.add(
      const ValidationError(
        VaultFields.toAccountId,
        'Choose a different account.',
      ),
    );
  }
  errors.addAll(validateVaultNote(note));
  return errors;
}

/// C-3: reversing [original] on [on] with [reason]. Not a reversal itself,
/// not reversed already (a `rev-<id>` doc among [entries]).
List<ValidationError> validateVaultReversal({
  required VaultEntry original,
  required Iterable<VaultEntry> entries,
  required CivilDate on,
  required String? reason,
  required CivilDate startOn,
  required CivilDate today,
  Iterable<VaultLender> lenders = const <VaultLender>[],
}) {
  final errors = <ValidationError>[];
  final revId = reversalIdFor(original.id);
  if (original.isReversal) {
    errors.add(
      const ValidationError(
        VaultFields.vault,
        'A reversal cannot be reversed.',
      ),
    );
  } else if (entries.any((VaultEntry e) => e.id == revId)) {
    errors.add(const ValidationError(VaultFields.vault, 'Already reversed.'));
  }
  errors.addAll(validateVaultDate(on, startOn: startOn, today: today));
  // C-4: a reversal never lands before the entry it undoes, so it can't
  // restate a closed year.
  if (on.isBefore(original.on)) {
    errors.add(
      const ValidationError(
        VaultFields.on,
        "A reversal can't be dated before the entry it reverses.",
      ),
    );
  }
  // D-2: undoing money received must not leave later principal
  // repayments above what was borrowed.
  if (original.type == VaultEntryType.lenderReceived) {
    final lender = lenders
        .where((VaultLender l) => l.id == original.lenderId)
        .firstOrNull;
    // Lenders are never deleted, so a missing one has not loaded yet.
    if (lender == null) {
      errors.add(
        const ValidationError(
          VaultFields.vault,
          'Lender details are still loading. Try again in a moment.',
        ),
      );
    } else if (replayLender(
      lender,
      <VaultEntry>[
        for (final e in entries)
          if (e.id != original.id) e,
      ],
      asOf: today,
      startOn: startOn,
    ).overRepaid) {
      errors.add(
        ValidationError(
          VaultFields.vault,
          'Later principal repayments to ${lender.name} would be more than '
          'was borrowed. Reverse those repayments first.',
        ),
      );
    }
  }
  final r = reason?.trim() ?? '';
  if (r.isEmpty) {
    errors.add(const ValidationError(VaultFields.reason, 'Add a reason.'));
  } else if (r.length > maxVaultNote) {
    errors.add(
      const ValidationError(
        VaultFields.reason,
        'Keep the reason within $maxVaultNote characters.',
      ),
    );
  }
  return errors;
}

/// C-2: a custom category name, 1–30 characters, unique ignoring case
/// among the presets and [categories].
List<ValidationError> validateVaultCategoryName(
  String name,
  Iterable<VaultCategory> categories,
) {
  final n = name.trim();
  if (n.isEmpty) {
    return const <ValidationError>[
      ValidationError(VaultFields.name, 'Enter a name.'),
    ];
  }
  if (n.length > maxVaultCategoryName) {
    return const <ValidationError>[
      ValidationError(
        VaultFields.name,
        'Keep the name within $maxVaultCategoryName characters.',
      ),
    ];
  }
  final lower = n.toLowerCase();
  final taken =
      presetExpenseCategories.any((p) => p.name.toLowerCase() == lower) ||
      categories.any((VaultCategory c) => c.name.trim().toLowerCase() == lower);
  return taken
      ? const <ValidationError>[
          ValidationError(VaultFields.name, 'Name already used.'),
        ]
      : const <ValidationError>[];
}

/// A-3: moving the Vault start from [current] to [newStart] (≤ [today]).
/// Refused for the same date, and while [startDateChangeBlocker] names an
/// entry of [entries] dated before [newStart]; the message names that
/// earliest entry. Opening capital and its reversals follow the start, so
/// they never block.
List<ValidationError> validateVaultStartChange({
  required CivilDate current,
  required CivilDate newStart,
  required CivilDate today,
  required List<VaultEntry> entries,
}) {
  final future = validateVaultStart(newStart, today);
  if (future.isNotEmpty) return future;
  if (newStart == current) {
    return const <ValidationError>[
      ValidationError(VaultFields.startOn, 'Pick a different date.'),
    ];
  }
  final blocker = startDateChangeBlocker(entries, newStart);
  if (blocker == null) return const <ValidationError>[];
  final on = formatCivilDate(blocker.on);
  return <ValidationError>[
    ValidationError(
      VaultFields.startOn,
      'Entries exist before ${formatCivilDate(newStart)}: reverse them '
      'first. The earliest is ${vaultEntryTypeLabel(blocker.type)} on $on.',
    ),
  ];
}

/// A-3 "Correct opening capital": [original] (an opening entry) is
/// reversed and replaced by [newAmount]. The new opening is dated at
/// [startOn] and the reversal on [openingCorrectionOn] (never before the
/// original); the engine counts both on the start. The
/// reversal rules apply (not reversed already, a reason), and the new
/// amount must be above ₹0 and differ from the old one.
List<ValidationError> validateVaultOpeningCorrection({
  required VaultEntry original,
  required Iterable<VaultEntry> entries,
  required Money? newAmount,
  required String? reason,
  required CivilDate startOn,
  required CivilDate today,
}) {
  final amount = newAmount ?? Money.zero;
  return <ValidationError>[
    if (original.type != VaultEntryType.openingCapital)
      const ValidationError(
        VaultFields.vault,
        'Only an opening capital entry can be corrected here.',
      ),
    ...validateVaultReversal(
      original: original,
      entries: entries,
      on: openingCorrectionOn(original, startOn),
      reason: reason,
      startOn: startOn,
      today: today,
    ),
    if (!amount.isPositive)
      const ValidationError(
        VaultFields.amount,
        'Enter an amount above ₹0. To remove it, reverse the entry.',
      )
    else if (amount == original.amount)
      const ValidationError(VaultFields.amount, 'Enter a different amount.'),
  ];
}

/// The stored date of the reversal written by "Correct opening capital":
/// the Vault start, or the original opening's date when the start has
/// since moved earlier (a reversal is never dated before its original).
/// The engine counts it on the start either way.
CivilDate openingCorrectionOn(VaultEntry original, CivilDate startOn) =>
    original.on.isAfter(startOn) ? original.on : startOn;
