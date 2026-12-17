# Extra phone numbers, multi-loan payment split, loan tenure
**Type:** feature
**Run ID:** 2026-12-15-extra-phone-numbers-multi-loan-payment-split-loan-tenure
**Living doc:** docs/kani/runs/2026-12-15-extra-phone-numbers-multi-loan-payment-split-loan-tenure.md

## Summary
The run asked for three field-collection improvements, and all three were delivered in 4 sprints, with none skipped:
- **Fixed tenure:** an optional number of instalments for upfront loans, with the leftover added to the last instalment.
- **Extra phone numbers:** up to 3 labelled extra numbers per borrower, with a Call/WhatsApp number picker.
- **Combined payment:** one payment split across a borrower's loans and written as one ordinary payment per loan, with one activity entry.

The full regression passed 31 of 31 rows (3,055 Flutter tests, 1,078 Firestore rules tests). The user checked a split with an advance and a closing combined payment on the emulator against the live project. The rules are deployed, and the work is not committed.

## Key Decisions
- **Tenure:**
  - Optional `tenure` on `generateSchedule` and `validateContractTerms`. N rows: rows 1..N−1 are the instalment amount, and row N = sanctioned − instalment × (N − 1). It must be from 1 to `maxTenure` = min(⌈s/i⌉, 366).
  - There is no new contract field: `baseInstallmentCount` = tenure, and the installment docs carry the larger last row.
  - New loan form only. Onboarding and rollover return `tenure => null`.
  - A typed tenure owns the `LedgerFields.installmentCount` error, so it never shows twice.
  - `scheduleBreakdown` shows "N × ₹X + last ₹Y" whenever the last row differs (the user asked for this for blank tenure too).
- **Extra phones:**
  - `Borrower.otherPhones: List<BorrowerPhone{e164, label?}>?`. It is omitted when empty, cleared with `FieldValue.delete()`, and `schemaVersion` stays 1.
  - On update, null means keep, `[]` means clear, and a list means replace.
  - `validateOtherPhones` lives in the domain. The +91 regex and copy are duplicated there, because the domain cannot import `core/phone`, and a test pins the copy.
  - The rules check `validOtherPhones`: 1–3 entries, `hasOnly(e164, label)`, `^[+]91[6-9][0-9]{9}$`, and a label of 1–30 characters. Duplicate checks are client and repository only. The collector location-only branch is unchanged.
  - Call sites read the extras by `borrowerId` from the cached `borrowersProvider` (`watchOtherPhones`), so there are no extra queries. Reminders, receipts, reports and the loan phone stay on the primary.
- **Combined payment:**
  - **Per-loan payments:** each share is a normal per-loan payment tx with a shared `groupId`. The rules require `groupId` to be a string of at most 64 characters when present. Payments are never one tx spanning loans, so FIFO, closing, reversal, promises, reports and the Phase 2 Vault/XIRR work unchanged.
  - **Allocation:** pure `domain/ledger/combined_payment.dart`:
    - `dueNow` = `promisableAmount` (raw);
    - the cap is the outstanding balance (upfront) or `payoff(paidOn)` (interest);
    - a short amount fills the oldest due first, then the lowest loan number;
    - an extra amount is left "to assign" by the user.
  - **Write:** `recordPayment` was split into `_checkPayment` / `_planPayment` with no behaviour change. `recordCombinedPayment` builds one `ChunkedBatch` and re-validates every part against the live snapshot (`ValidationFailure(combinedShare.<id>)`, nothing written).
  - **Activity:** one new `combinedPaymentRecorded` entry (any member). Its subject is the borrower, `meta.parts` is a list of maps, and its categories are money, plus loans when a part closes a loan.
  - **Eligibility:** only `status == active` loans are offered, so rolled-over loans are excluded.
  - **User decision:** a combined payment needs at least 2 positive shares. With one, the sheet points to Record Payment.
  - **UI:** the sheet uses `FormGate.immediate()` and `showAdaptiveSheet` (dialog with max width 560 on wider screens). "Pay all N loans" sits on the borrower's first open due row (dashboard and calendar, from today back to the 30-day backdate limit).
  - **Snackbar:** the receipt snackbar uses `persist: false`, an 8 s duration and `removeCurrentSnackBar()`. The banner is hidden at ₹0.

## Patterns & Learnings
- **Splitting a multi-record action.** Write one normal record per subject plus a shared group id, not one record spanning subjects. Every downstream projection then works unchanged, and one activity entry with a `meta.parts` list keeps the one-entry-per-action rule.
- **Refactor before you multiply.** Before writing N of an existing write, extract its plan and check (`_planPayment` / `_checkPayment`) so single and combined writes share the same checks. Keep the uuid order so the existing tests stay stable.
- **Batch ordering.** `ChunkedBatch.commit` runs every batch under `Future.wait`; it does not wait for batch 1 before sending the rest. That is safe only when the later batches' rules don't depend on batch 1 docs, as with the `contractActive` flips (`onlyChanged`, no `get`/`getAfter`). Check this against the memory note "Firestore batch ordering" before adding dependent spill ops.
- **Duplicated domain rules.** The domain layer re-states data-layer formulas (upfront cap = `ContractSnapshot.outstanding`, payment-mode labels), so the repository must always re-validate against the live snapshot.
- **Share map keys.** Key the share map strictly to the listed loans. `combinedUnassigned` sums every entry, while `validateCombinedSplit` sums only the listed ids.
- **Live rules.** The live `validBorrower` had no key allow-list. A new optional field is therefore accepted without checks until the rules deploy, rather than denied, so deploy the rules first to add validation.
- **Activity without a contractId.** An activity entry with no `contractId` does not appear in a single loan's activity tab.
- **Rules test environment.** The Storage rules tests need the Firestore and Storage emulators in the same hub. A foreign emulator on 8080 blocks `npm test`, so run the full suite with no other emulator running.
- **Live test data.** QA Test Borrower on Kani & Co holds the test extra numbers, 2 combined payments and a closed Loan #04.

## Acceptance Criteria Met
All 28 acceptance criteria were met (see Section 6 of the living doc):
- **Extra phone numbers:** Add, Validation, Edit, Display, Call and WhatsApp picker, Primary only elsewhere, Permissions.
- **Combined payment:** Offered, Sheet, Even split, Short, Extra, Zero shares (a single share is sent to Record Payment), Write, Offline, Interest loans, Reversal, Receipt, Promises.
- **Optional tenure:** Field, Larger last instalment, Validation, Preview, Downstream, Stored, Other forms.
- **Cross-cutting:**
  - Money and display.
  - Quality: analyze is clean and 3,055 Flutter + 1,078 rules tests pass. The 26 Storage rules tests were not run because of a port conflict; `storage.rules` is unchanged.
