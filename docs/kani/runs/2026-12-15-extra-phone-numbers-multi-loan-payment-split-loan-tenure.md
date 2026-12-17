# Kani Orchestrator Run
**Title:** Extra phone numbers, multi-loan payment split, loan tenure
**Type:** feature
**Date:** 2026-12-15
**Status:** Completed
**Run ID:** 2026-12-15-extra-phone-numbers-multi-loan-payment-split-loan-tenure

---

## 0. Feasibility & Approach Review
> Filled by: Principal Architect

**Approach Assessed:** Extra borrower phone numbers, a single payment split across several loans (asking where to apply any difference), and optional tenure for upfront-interest loans with the remainder added to the last instalment.

**Completeness Check:**
- *Flagged:*
  - what "make schedule optional" means;
  - over-payment beyond the total due in a combined payment;
  - how the extra phone numbers are used.
- *User's answers:*
  - an optional tenure field, with a blank field keeping today's flow;
  - the user chooses where any extra goes, and it counts as an advance on those loans;
  - up to 3 extra numbers with labels and a Call/WhatsApp picker, while reminders and reports use the primary number.
- *XIRR:* the user raised the "existing" wallet XIRR. None exists in this app (Vault and XIRR were designed in the 2026-12-14 run and deferred to Phase 2). The user chose to keep this run compatible only, not to build them now.
- The user confirmed nothing else is missing.

**Concerns Raised:** None blocking. Three guardrails:
- **One record per loan:** a combined payment must be written as one payment record per loan, never one record spanning loans, to protect oldest-first allocation, closing on full payment, reversal, and the Phase 2 XIRR cash flows.
- **Tenure limits:** tenure must be between 1 and ⌈sanctioned ÷ instalment⌉, so the last instalment is never zero or negative.
- **Activity log:** one user action still writes exactly one activity entry, so the combined payment needs a single entry that lists its loans.

**Alternative(s) Proposed:** N/A.

**Outcome:** Scope as in the Final Description. All of these are in scope:
- extra phones with labels and the picker;
- a combined payment written as per-loan payments in one offline-queued batch, with one activity entry for the whole action and the user choosing where any shortfall or extra goes;
- optional tenure with the remainder added to the last instalment, the blank-field behaviour unchanged.

Out of scope: Vault and XIRR (Phase 2), kept compatible.

**Final Description:** (1) Borrowers may have up to 3 additional phone numbers, each with an optional label (e.g. "Spouse"), collected on the borrower form and non-mandatory (the primary +91 number stays required). Call and WhatsApp actions let the user pick which number; reminders, reports and the loan's stored phone keep using the primary number. (2) Multi-loan payment split: when a borrower pays several loans at once (e.g. 3 loans due the same day), record one combined payment that is split across those loans, upfront and interest loans alike. The split defaults to each loan's amount due. If the amount received is less or more than the total due, the user chooses where it goes (which loans, how much each); extra counts as an advance on the chosen loans' next instalments. (3) Optional tenure for upfront-interest loans: an optional "Number of instalments" field. When filled (e.g. ₹1,50,000 sanctioned, ₹15,000 upfront interest, 7 weekly × ₹20,000), the leftover is added to the last instalment (₹30,000). When blank, today's behaviour is kept (⌈sanctioned ÷ instalment⌉ rows, last row takes the smaller remainder). Vault and XIRR (Phase 2, designed, not built) are out of scope, but every split part and tenure instalment must be a dated per-loan cash flow so they work unchanged later. Nordic Ledger Flutter app: Firestore offline-first, ledger maths in lib/domain/ledger, append-only transactions, one activity log entry per action.

---

## 1. Business Requirements
> Filled by: Business Analyst

**Knowledge Sources Consulted:**
- `docs/kani/knowledge/KNOWLEDGE_BASE.md`: all three entries.
- `docs/kani/knowledge/features/2026-12-02-borrower-contact-picker-attachments-and-geo-location.md`: contact picker, `IndianPhone.toE164`, the duplicate-number warning, and optional fields omitted and cleared with `FieldValue.delete()`.
- `docs/kani/knowledge/features/2026-12-03-interest-loans-phase-1.md` and `docs/kani/knowledge/features/2026-12-14-promise-to-pay-loan-timeline-reliability-score-richer-reports-form-fix.md`: skimmed through the index for the interest replay, payment splitting, `FormGate`, and the Vault/XIRR deferral.
- `README.md`: the stock Flutter template, nothing relevant. `docs/play-publishing-checklist.md`: not relevant.
- `CLAUDE.md`: money in paise, offline `WriteBatch`es, append-only transactions, one activity entry per action, roles, and `FormGate`.
- Source:
  - `lib/domain/ledger/schedule_generator.dart`: `installmentCount` = ⌈sanctioned ÷ instalment⌉, and `generateSchedule` puts the smaller remainder last.
  - `lib/features/contracts/data/contract_repository.dart`: the schedule is generated once at create, and `baseInstallmentCount` is stored.
  - `lib/features/payments/data/payment_repository.dart`: `recordPayment` caps one loan's payment at its outstanding balance and closes the loan at ₹0.
  - `lib/domain/models/borrower.dart` and `borrower_form.dart`: a single `phoneE164`, plus the duplicate check.
  - `lib/features/dashboard/presentation/contact_actions.dart` and `borrower_profile_view.dart`: Call and WhatsApp use one number.
  - `firebase/firestore.rules`: the borrower and contract checks.

**Request Summary:**
Three field-collection improvements for lenders:
- **Extra phone numbers:** a borrower can be reached on more than one number.
- **Combined payment:** one cash handover that covers several loans is recorded once and split across them, instead of loan by loan.
- **Fixed tenure:** an upfront-interest loan can run for a fixed number of instalments, with the leftover added to the last instalment (₹1,50,000 over 7 weeks at ₹20,000, so ₹30,000 in the last week).

These remove repetitive data entry and match how loans are actually agreed with borrowers.

**Stakeholder Impact:**
- **Collectors (field staff):** record one combined payment per borrower visit instead of 2 or more separate ones, and can call or WhatsApp a borrower's alternate number (a spouse's, a shop's) when the main one fails.
- **Owners:**
  - create loans with the tenure agreed with the borrower;
  - see per-loan payments and balances exactly as today, because each part of a combined payment is a normal payment on its loan;
  - see one activity entry per combined payment.
- **Borrowers:** no direct app access. They get receipts and agreed schedules that match what they were told.
- **Downstream:**
  - every report, the dashboard, overdue, the timeline, the reliability score and promises keep reading per-loan payments and per-loan instalments, unchanged in shape;
  - Phase 2 Vault and XIRR will read the same dated per-loan cash flows;
  - the Firestore rules need a borrower change for the extra phones, which must be deployed before release.

**Acceptance Criteria:**

*Extra phone numbers*
- [ ] **Add.** The borrower form (add and edit) has an optional "Other numbers" section. Up to 3 extra numbers can be added, each with an optional label of up to 30 characters (e.g. "Spouse"). Saving with none still works, and the primary number stays required.
- [ ] **Validation.** Each extra number is validated and stored like the primary: +91 E.164, entered by typing or with the existing contact picker. An invalid number shows a field error and blocks Save (`FormGate`). A number equal to the primary or to another extra on the same borrower is rejected.
- [ ] **Edit.** Extra numbers can be edited and removed. A borrower edit that changes them writes one `borrowerEdited` activity entry listing the change.
- [ ] **Display.** The borrower profile shows the extra numbers with their labels, formatted like `+91 98450 12890`.
- [ ] **Call and WhatsApp picker.**
  - With extra numbers: Call and WhatsApp, wherever they are offered (borrower profile, dashboard, overdue), let the user pick which number.
  - With none: they act immediately on the primary, as today.
- [ ] **Primary only elsewhere.** Reminders, reports, receipts and the phone stored on each loan keep using the primary number.
- [ ] **Permissions.** Collectors can see the extra numbers but cannot edit them (same as the primary). The rules allow at most 3 numbers and reject invalid shapes.

*Combined payment across loans*
- [ ] **Offered.** A borrower with 2 or more active loans offers "Record combined payment" to owners and collectors, from the borrower profile and from the borrower's group of dues on the dashboard or calendar.
- [ ] **Sheet.** The sheet lists each active loan with its amount due now (overdue + due today, raw figures, as Record Payment uses) and an editable amount for that loan. The total received, the date, the mode, the reference, the note and attachments are entered once.
- [ ] **Even split.** When the total received equals the total due, each loan defaults to its own due amount and Save is enabled.
- [ ] **Short.** When the total received is less than the total due, the sheet says so and the user decides each loan's share. A suggested default fills the oldest-due loans first, and every share can be edited. Save is enabled only when the shares add up to the total received.
- [ ] **Extra.** When the total received is more than the total due, the user chooses which loan or loans take the extra, as an advance on their next instalments. No loan's share may exceed that loan's outstanding balance (the same cap as a single payment). Save is blocked, with an error, if the total exceeds the borrower's combined outstanding.
- [ ] **Zero shares.** A loan with a ₹0 share gets no payment. At least one loan must receive an amount.
- [ ] **Write.** Saving writes, in one offline-queuable batch:
  - one payment per loan with a share, each identical in shape to a single-loan payment (same date, mode and reference), on its own loan;
  - each loan's total-paid increment;
  - closing any loan whose balance reaches ₹0;
  - exactly one activity entry for the combined action, listing the loans and amounts.
- [ ] **Offline.** It works offline (the write queues), and a retried save does not duplicate payments (client-generated IDs).
- [ ] **Interest loans.** Each interest loan's share goes through its own interest/principal split, exactly as a single payment of that amount would.
- [ ] **Reversal.** Each part shows on its own loan's payment list and can be reversed individually, as any payment can today.
- [ ] **Receipt.** One combined receipt or summary message lists each loan and the amount applied.
- [ ] **Promises.** A loan's open promise is kept or broken from its own share, exactly as with single payments.

*Optional tenure for upfront-interest loans*
- [ ] **Field.** The new-loan form (upfront kind) has an optional "Number of instalments" field. When it is blank, the schedule is generated exactly as today: ⌈sanctioned ÷ instalment⌉ rows, with the last row taking the smaller remainder.
- [ ] **Larger last instalment.** With tenure N, the schedule has exactly N instalments of the instalment amount, except the last, which is sanctioned − instalment × (N − 1). Example: ₹1,50,000 sanctioned, ₹15,000 upfront interest, ₹20,000 weekly, tenure 7 gives six of ₹20,000 and a seventh of ₹30,000, totalling ₹1,50,000, with ₹1,35,000 disbursed.
- [ ] **Validation.** Tenure must be a whole number from 1 to ⌈sanctioned ÷ instalment⌉ (and ≤ 366). Anything outside that shows a field error and blocks Save, e.g. tenure 9 at ₹20,000 on ₹1,50,000 would make the last instalment ≤ 0.
- [ ] **Preview.** The schedule preview shows the larger last instalment before saving.
- [ ] **Downstream.** After creation, a tenure loan behaves like any upfront loan everywhere: projection, overdue, auto-extension, reschedule, promises, timeline, reports, rollover-out and the reliability score.
- [ ] **Stored.** The stored `baseInstallmentCount` equals the tenure.
- [ ] **Other forms.** The onboarding (existing loan) and rollover forms keep their current behaviour unless tenure is added to them by design (Tech Lead to state).

*Cross-cutting*
- [ ] **Money and display.** Amounts are paise integers and dates are IST civil dates. Every number uses tabular figures and design tokens, and layouts survive compact and expanded widths at 1.3× text.
- [ ] **Quality.** `flutter analyze` is clean and all existing tests pass. There are new unit tests for the tenure schedule and the payment allocation (100% branch coverage on new ledger maths), widget tests at compact and expanded widths, and rules tests for the borrower phone fields and the combined payment batch for both roles.

**Scope:**

In scope:
- Borrower extra phone numbers (model, form, profile, Call/WhatsApp picker, rules, activity diff).
- The combined payment sheet, domain allocation logic, repository batch, activity entry, combined receipt, and its entry points.
- Optional tenure on the new-loan form for upfront loans: schedule generation, validation, preview.
- The Firestore rules changes, with tests, and their deploy once approved.

Out of scope:
- **Vault and XIRR (Phase 2).** This run only keeps them compatible by writing per-loan dated payments.
- **Interest-loan tenure.** Interest loans already have a fixed principal-per-period style, so this run doesn't change it.
- **Combined payments across different borrowers.**
- **Editing or deleting past payments, and reversing a whole combined payment in one action.** Each part is reversed separately with the existing flow.
- **SMS or automated messages to the extra numbers, and using extra numbers for borrower search or duplicate detection across borrowers.**
- **Changing the schedule of existing loans** to a tenure after creation.

**Risks & Dependencies:**
- **Rules deploy.** The borrower rules change (extra phones) must be deployed before a build that writes the new fields, or those saves will be denied.
- **Combined batch and rules.** Each loan's payment rules (closing, `contractActive` flips, total increments) must pass inside one batch with several contracts. A loan closed by its share flips every installment and transaction doc. Three closing daily loans could exceed the per-batch op and rules budget, which needs sequencing (see memory: Firestore batch ordering).
- **One activity entry for a multi-loan action.** It needs a shape the rules accept: a borrower subject with the loans in `meta`, or a new type, added to both `ActivityType` and `firestore.rules`.
- **Interest-loan shares.** These must respect the payoff cap on the payment date, and back-dated combined payments need the same "as of" handling as single payments.
- **Tenure in later flows.** Tenure loans have a larger last instalment, and any code that assumes "the last instalment is the smallest" (preview copy, rollover settlement, reschedule hints) needs checking.
- **Overlap with work not yet committed.** The loan-name feature, collapsible reliability card and promise change are not committed yet and touch the same create-loan form and payment sheets, so they should be committed before this run's sprints start.

---

## 2. Technical Design
> Filled by: Tech Lead

**Tech Stack Detected:**
- **App:** Flutter (Dart 3) for Android phones and tablets. Riverpod with code-gen (`@riverpod`), go_router, freezed and json_serializable (`dart run build_runner build`).
- **Data:** Cloud Firestore, offline-first (unlimited cache, `WriteBatch`/`ChunkedBatch` writes), and Firebase Auth.
- **Firestore rules** live in `firebase/firestore.rules`, tested with `@firebase/rules-unit-testing` and vitest on the emulator (`cd firebase && npm test`).
- **Design:** Stitch project `7509627548686012595`, "Nordic Ledger".
- **Pure-Dart ledger maths:** `lib/domain/ledger/`.

**Architecture Decision:**
Three independent slices, each following an existing pattern.

1. **Optional tenure (upfront loans).**
   - **Where the schedule comes from:** it is generated once, at create, by `generateSchedule` (`lib/domain/ledger/schedule_generator.dart`) and stored as installment docs. Projection, overdue, reschedule, promises, timeline and reports all read those docs, never a re-derived count, and `Contract.baseInstallmentCount` already stores the count.
   - **The change:** an optional `tenure` (int?) goes through the existing `LoanTermsInput` → `planContract` path (`contract_repository.dart` ~L320–370).
     - With `tenure == null`: exactly today's maths.
     - With `tenure == N`: N rows, rows 1..N−1 = `installmentAmount`, row N = `sanctioned − installmentAmount × (N−1)`.
   - **Validity:** `1 ≤ N ≤ min(⌈sanctioned ÷ installment⌉, 366)`, so the last row is always > 0.
   - **No new contract field and no rules change:** the rules already accept any `baseInstallmentCount` from 1 to 366 and any positive `amountDuePaise`.
   - **Other forms:** onboarding (`OnboardContractCommand`, `_DraftTerms`) and rollover (`RolloverCommand`) return `tenure => null` this run, so their behaviour is unchanged. Tenure appears only on the New loan form's upfront kind.
2. **Extra phone numbers.**
   - **Model:** `Borrower` gains optional `otherPhones: List<BorrowerPhone>?` (`{e164, label?}`). It is omitted when empty, the same pattern as `location`, so `schemaVersion` stays 1.
   - **Writes:** the owner-only create and edit (`BorrowerRepository.create`/`edit`) carry it, and `borrowerDiff` adds an "Other numbers" change to the existing single `borrowerEdited` entry.
   - **Rules:** `validBorrower` checks the list (≤ 3, each a +91 E.164 string, label ≤ 30, keys `e164`/`label` only). The collector location-only branch is unchanged.
   - **Call / WhatsApp:**
     - `contact_actions.dart` (`callBorrower`/`whatsAppBorrower`) and `borrower_profile_view.dart` gain a borrower-aware entry: if the borrower doc has `otherPhones`, show a number picker sheet (primary first), otherwise act on the primary immediately.
     - Call sites that only hold `borrowerPhoneE164` pass `borrowerId`, and the picker reads `borrowerProvider(id)`.
     - Reminders, receipts, reports and `Contract.borrowerPhoneE164` stay on the primary.
3. **Combined payment.**
   - **Domain:** `lib/domain/ledger/combined_payment.dart` (pure) holds the allocation: due-now per loan, the suggested split (exact → each loan's due; short → oldest due first; extra → left "to assign"), and validation (Σ shares = total; each share ≤ that loan's cap; ≥ 1 positive share; total ≤ Σ caps).
     - **Upfront loans:** cap = `snapshot.outstanding`. A rolled-over loan is excluded from the sheet.
     - **Interest loans:** cap = `InterestProjection.payoff(paidOn)`, exactly the single-payment cap.
     - **Due now:** `promisableAmount(projection)` (raw overdue + due today, as Record Payment uses).
   - **Repository:**
     - **Refactor:** `PaymentRepository.recordPayment` (`payment_repository.dart` L603–727) moves its per-loan body into `_PaymentPlan _planPayment(ContractSnapshot snap, Money amount, CivilDate paidOn, …)`, which returns the tx, the contract update map, `closes`, `after` and the interest `split`. `recordPayment` keeps its behaviour and its tests unchanged.
     - **New method:** `recordCombinedPayment(RecordCombinedPaymentCommand)` builds ONE `ChunkedBatch`:
       - primary ops: one payment `LedgerTransaction` per loan with a positive share (client uuid, same `paidOn`/`mode`/`reference`/`note`, plus a shared `groupId` field for traceability);
       - each loan's contract update (`totalPaidPaise` increment, `lastPaymentOn`, close fields);
       - exactly ONE new activity entry, `combinedPaymentRecorded`;
       - the attachment docs, parented on the largest share's transaction (ties go to the lower loan number).
     - **Spill:** the `contractActive` flips for each closing loan go to `spill`. `ChunkedBatch.commit` commits batch 1 first, and later batches only after it, which honours memory "Firestore batch ordering".
     - **Why per-loan payments:** transactions stay per-loan and append-only, so FIFO, closure, reversal, promises, reports, the timeline and the Phase 2 Vault/XIRR all work unchanged. Reversal stays per part, with the existing flow.
   - **Activity entry `combinedPaymentRecorded`:**
     - categories `money` (+ `loans` if any part closes a loan);
     - subjectKind `borrower`, `subjectId`/`borrowerId` = the borrower, `amountPaise` = total, `mode`;
     - `meta.parts` = `[{contractId, loanNo, amountPaise, closes}]`, plus `meta.attachments` when > 0;
     - any member may create it: added to `ActivityType`, `activityTypes()`, `anyMemberTypes()` and `primaryCategory()` in the rules (CLAUDE.md activity rule).
   - **Receipt:** one combined receipt or summary message (a new pure builder next to the existing `payment_providers.dart` receipt text) lists each loan (`loanName`) and the amount applied.
   - **UI:** a new adaptive sheet (bottom sheet when compact; dialog or side sheet with max width 560 when expanded), designed first in Stitch. Entry points:
     - borrower profile: "Record combined payment" when ≥ 2 active (non-rolled-over) loans;
     - the dashboard and calendar due list: a "Pay all N loans" action on a borrower's due row when that borrower has ≥ 2 loans due that day.

   Owners and collectors both get these entry points (`currentRoleProvider`, mirrored by the rules: payments and this activity type are any-member).

**Component Breakdown:**

| Component | Responsibility | Owner (skill) | Depends On |
|-----------|---------------|-------|------------|
| Tenure schedule maths | `generateSchedule(tenure:)`, `maxTenure()`, `validateContractTerms(tenure:)` | `kani-orchestrator:role-ui-team` | none |
| Tenure plumbing + form | `LoanTermsInput.tenure`, `CreateContractCommand`, `ContractDraft`, `ContractActions.create`, `LoanScheduleFields` "Number of instalments (optional)", preview of the larger last row | `kani-orchestrator:role-ui-team` | Tenure schedule maths |
| Borrower phones model + repository | `BorrowerPhone` freezed model, `Borrower.otherPhones`, validation (`validateOtherPhones`), `borrowerDiff`, `BorrowerRepository.create/edit` | `kani-orchestrator:role-ui-team` | none |
| Borrower phones rules | `validOtherPhones` in `validBorrower`, plus rules tests | `kani-orchestrator:role-database-admin` | Borrower phones model + repository |
| Borrower phones UI | Borrower form "Other numbers" section (≤ 3 rows, contact picker, label, remove), profile display, number picker sheet for Call/WhatsApp at every call site | `kani-orchestrator:role-ui-team` | Borrower phones model + repository |
| Combined payment allocation | `combined_payment.dart`: `CombinedLoanDue`, `suggestCombinedSplit`, `validateCombinedSplit`, combined receipt text | `kani-orchestrator:role-ui-team` | none |
| Combined payment write | `_planPayment` refactor, `recordCombinedPayment`, `ActivityType.combinedPaymentRecorded` (+ builder, feed copy, icon, tone) | `kani-orchestrator:role-ui-team` | Combined payment allocation |
| Combined payment rules | New activity type in the rules, plus rules tests replaying the exact combined batch for owner and collector | `kani-orchestrator:role-database-admin` | Combined payment write |
| Combined payment design | Stitch screens: combined payment sheet (compact + expanded, exact / short / extra states), borrower "Other numbers" + number picker | `kani-orchestrator:role-ui-team` | none |
| Combined payment UI | Providers (`combinedPaymentDuesProvider(borrowerId, paidOn)`), `CombinedPaymentSheet` with `FormGate`, entry points (profile, dashboard/calendar due row), receipt/snackbar | `kani-orchestrator:role-ui-team` | Combined payment allocation, Combined payment write, Combined payment design |

**API Contracts (if applicable):**
There are no HTTP endpoints. The app writes Firestore directly through repositories; these are the Dart contracts.

```dart
// lib/domain/ledger/schedule_generator.dart
List<PlannedInstallment> generateSchedule({
  required Money sanctioned, required Money installmentAmount,
  required Frequency frequency, required CivilDate firstDueDate,
  int? preferredWeekday, int? preferredMonthDay, List<int>? scheduleMonthDays,
  int? everyNWeeks,
  int? tenure, // null = ⌈sanctioned/installment⌉ rows, smaller remainder last
});            // N = rows 1..N-1 = installment, row N = sanctioned − installment×(N−1)
int maxTenure(Money sanctioned, Money installment); // min(installmentCount(..), 366)

// validators.dart: validateContractTerms(..., int? tenure)
// error on LedgerFields.installmentCount:
// "Choose 1 to {max} instalments. More would leave the last instalment at ₹0 or less."

// lib/domain/ledger/combined_payment.dart
final class CombinedLoanDue {
  final String contractId; final int loanNo; final String loanName;
  final bool isInterest;
  final Money dueNow;      // promisableAmount(projection), raw
  final Money cap;         // upfront: outstanding; interest: payoff(paidOn)
  final CivilDate? oldestDueDate; // oldest unpaid due row, null if none due
}
Map<String, Money> suggestCombinedSplit(List<CombinedLoanDue> loans, Money total);
//  total == Σ dueNow → each dueNow
//  total <  Σ dueNow → fill by oldestDueDate asc, then loanNo asc
//  total >  Σ dueNow → each dueNow; remainder unassigned (UI shows "₹X to assign")
List<ValidationError> validateCombinedSplit(
  List<CombinedLoanDue> loans, Money total, Map<String, Money> shares);
//  total > 0; total ≤ Σ cap; Σ shares == total; 0 ≤ share ≤ cap; ≥1 share > 0
String combinedReceiptText({required String borrowerName, required CivilDate paidOn,
  required PaymentMode mode, required List<(String loanName, Money amount, bool closes)> parts});

// lib/features/payments/data/payment_repository.dart
final class RecordCombinedPaymentCommand {
  final String cid; final Borrower borrower;
  final List<(ContractSnapshot snapshot, Money amount)> parts; // amount > 0 only
  final CivilDate paidOn; final PaymentMode mode; final LedgerActor actor;
  final String? reference; final String? note;
  final List<PreparedAttachment> attachments;
}
final class CombinedPaymentResult {
  final String groupId; final WriteOutcome outcome;
  final List<PaymentWriteResult> parts; // per loan: txId, closed, balanceAfter
}
Future<CombinedPaymentResult> recordCombinedPayment(RecordCombinedPaymentCommand cmd);
// Re-validates every part exactly as recordPayment does (cancelled/closed/rolled-over refused,
// upfront ≤ outstanding, interest ≤ payoff(paidOn)); any failure → ValidationFailure, nothing written.

// lib/domain/activity/activity_builder.dart
static ActivityEvent combinedPaymentRecorded({required String id, required Borrower borrower,
  required List<CombinedPart> parts, required PaymentMode mode, required ActivityActor actor,
  required DateTime now, int attachments = 0});
```

**Data Models (if applicable):**

Collection: `companies/{cid}/borrowers`
- `otherPhones`: list of maps, optional. Omitted when there are none, and cleared with `FieldValue.delete()`. At most 3. Each entry is `{e164: string '+91XXXXXXXXXX', label?: string ≤ 30}`, and an e164 equal to `phoneE164` or to another entry is rejected (client and repository).

Collection: `companies/{cid}/transactions` (shape unchanged)
- `groupId`: string, optional. A shared uuid on every payment written by one combined payment, informational only; nothing derives from it. Absent on normal payments. *(The rules don't restrict extra transaction keys, so no rules change is needed.)*

Collection: `companies/{cid}/contracts`: no new fields. A tenure loan stores `baseInstallmentCount = tenure`, and its last installment doc carries the larger amount.

Collection: `companies/{cid}/activity`, new type `combinedPaymentRecorded`:
- `type`: `'combinedPaymentRecorded'`
- `categories`: `['money']`, or `['money','loans']` when any part closes a loan
- `subjectKind`: `'borrower'`, `subjectId`/`borrowerId` = borrower id, `subjectLabel` = borrower name
- `amountPaise` = total, `mode`
- `meta`: `{ parts: [{contractId, loanNo, amountPaise, closes}], groupId, attachments? }`

**Non-Functional Requirements:**
- **Security:**
  - Extra phones: owner-only create and edit, as today. The rules validate list size, key set, E.164 format (`^\+91[6-9][0-9]{9}$`) and label length.
  - Combined payment: any member, as single payments. Every transaction passes the existing `validNewTx` and `stamped()`.
  - The activity type is in `anyMemberTypes()`, and `actorUid == request.auth.uid` holds.
  - The repository re-validates every share against the live snapshot (never trust the sheet).
  - Every gate (`currentRoleProvider`) is mirrored in the rules.
- **Error handling:**
  - The sheet uses `FormGate`: one error list from `validateCombinedSplit` drives the field errors, the summary banner and Save, frozen while saving.
  - The repository throws `ValidationFailure` (nothing written) when a loan closed, was cancelled or rolled over, or a share exceeds its cap since the sheet opened. The sheet shows the message and keeps its values.
  - Offline: the batch queues, and the snackbar says "Saved · will sync".
  - The tenure field shows the `LedgerFields.installmentCount` error inline.
  - An invalid or duplicate extra phone shows an inline error and blocks Save.
- **Performance:**
  - The combined sheet uses the already cached per-contract snapshots (`contractViewProvider`), with no extra queries and no `count()`/`sum()`.
  - The primary batch holds 2 ops per loan + 1 activity + attachments (≤ 10). Closing flips spill into later batches, sequenced after batch 1 lands.
  - `maxLedgerItemsPerBatch` applies to the primary: a combined payment with more than 50 loans is refused with a message. *(In practice it's 2–5.)*

**Assignable Tasks:**

| # | Task Name | Owner (skill) | Depends On |
|---|-----------|-------|------------|
| 1 | **Tenure maths.**<br>• Add `tenure` to `generateSchedule`, add `maxTenure`, and validate `tenure` in `validateContractTerms` (1..`maxTenure`, error on `LedgerFields.installmentCount`).<br>• Unit tests with 100% branch coverage of the new code, covering: ₹1,50,000 / ₹20,000 / 7 → 6 × ₹20,000 + ₹30,000; tenure null = today's rows; tenure = max equals the blank result; an exact multiple with a lower tenure; tenure 0, max + 1 and > 366 rejected; daily, weekly and monthly dates unchanged. | `kani-orchestrator:role-ui-team` | none |
| 2 | **Tenure plumbing and form.**<br>• Add `int? get tenure` to `LoanTermsInput`: on `CreateContractCommand` it carries the value; onboarding and rollover return null.<br>• Pass it through `planContract` (`baseInstallmentCount` = rows), `ContractDraft.tenure` and the `cycles` getter, and `ContractActions.create(tenure:)`.<br>• `LoanScheduleFields`: an optional "Number of instalments (optional)" integer field with helper text "Blank: {⌈s/i⌉} instalments, last ₹X. Fewer: the leftover is added to the last".<br>• Preview and summary show the last instalment amount.<br>• Widget tests at 400 and 1024 widths × 1.0 and 1.3 text scale (blank = unchanged; 7 → last ₹30,000 saved; invalid blocks Save); a repository test that the stored rows and `baseInstallmentCount` match. | `kani-orchestrator:role-ui-team` | Task 1 |
| 3 | **Borrower phones: model and repository.**<br>• A `BorrowerPhone` freezed model, `Borrower.otherPhones` (`includeIfNull: false`, `[]` normalised to null), and `validateOtherPhones(primary, list)` (≤ 3, valid +91, no duplicates, label ≤ 30) in validators.<br>• `BorrowerRepository.create`/`edit` write it (`FieldValue.delete()` when cleared).<br>• `borrowerDiff` adds an "Other numbers" change.<br>• Run build_runner.<br>• Unit and repository tests. | `kani-orchestrator:role-ui-team` | none |
| 4 | **Borrower phones: rules.**<br>• `validOtherPhones` in `validBorrower` (owner create and update), with the collector location branch unchanged.<br>• Rules tests: owner create and edit with 0–3 numbers OK; 4 denied; a bad E.164 denied; a label over 30 denied; an unknown key denied; a collector edit of `otherPhones` denied; a collector location update still OK on a borrower with numbers. | `kani-orchestrator:role-database-admin` | Task 3 |
| 5 | **Borrower phones: UI.**<br>• Borrower form "Other numbers (optional)": add up to 3 rows (phone with contact picker and `IndianPhone` formatting, label, remove), with errors through `FormGate`.<br>• The profile lists the numbers and labels in tabular figures.<br>• `pickBorrowerNumber` sheet; `callBorrower`/`whatsAppBorrower` take `borrowerId` and show the picker only when extras exist, at all call sites (profile, dashboard due row, overdue cards and pane, promised card).<br>• Widget tests at 400 and 1024. | `kani-orchestrator:role-ui-team` | Task 3 |
| 6 | **Combined payment design.**<br>• Stitch screens in project `7509627548686012595` for the combined payment sheet: compact and expanded; states exact, short (with "₹X short: choose how to split") and extra (with "₹X to assign: choose loans"); per-loan rows with due, max and share; a summary banner; the Save button.<br>• Also the borrower "Other numbers" form section and the number picker sheet.<br>• Tokens only (terracotta `#C2410C`).<br>• Record the screen IDs in Section 4. | `kani-orchestrator:role-ui-team` | none |
| 7 | **Combined payment allocation.**<br>• `lib/domain/ledger/combined_payment.dart`: `CombinedLoanDue`, `suggestCombinedSplit`, `validateCombinedSplit` and `combinedReceiptText` per the contract above.<br>• Unit tests with 100% branch coverage: exact, short (oldest first, then loan number), extra (unassigned), share > cap, Σ ≠ total, all zero, total > Σ caps, interest cap, a loan with nothing due. | `kani-orchestrator:role-ui-team` | none |
| 8 | **Combined payment write.**<br>• Refactor `recordPayment` into `_planPayment`, with no behaviour change (all existing payment tests pass).<br>• `RecordCombinedPaymentCommand`/`CombinedPaymentResult`/`recordCombinedPayment`: ONE `ChunkedBatch`, payments with a shared `groupId`, contract updates, one `combinedPaymentRecorded` activity, attachments on the largest share, closing flips spilled.<br>• `ActivityType.combinedPaymentRecorded` (category money), builder, `activitySummary`/label/tone/icon.<br>• Tests: N transactions + 1 activity in batch 1; a closing loan flips; interest share split; re-validation refuses a stale share with nothing written; the `PathRecordingFirestore` one-activity check. | `kani-orchestrator:role-ui-team` | Task 7 |
| 9 | **Combined payment rules.**<br>• Add `combinedPaymentRecorded` to `activityTypes()`, `anyMemberTypes()` and `primaryCategory()` (`money`).<br>• Rules tests replaying the exact maps `recordCombinedPayment` writes, for owner and collector (3 loans, one closing), plus denial for a non-member and for a wrong category.<br>• Update `firebase/test/sprint9b_activity.test.js` `TYPES`.<br>• Deploy only after explicit user approval. | `kani-orchestrator:role-database-admin` | Task 8 |
| 10 | **Combined payment UI.**<br>• `combinedPaymentDuesProvider(borrowerId, paidOn)` (from cached contract views, excluding rolled-over, cancelled and closed loans).<br>• `CombinedPaymentSheet` (adaptive; `FormGate`; total; date; mode; reference; note; attachments; per-loan share fields; "Use suggested split"; summary banner; Save gated by `validateCombinedSplit`), the combined receipt and snackbar.<br>• Entry points: borrower profile button (≥ 2 active loans) and dashboard/calendar due-row "Pay all N loans" (≥ 2 due that day).<br>• Widget tests at 400 and 1024 × 1.0 and 1.3 text scale: exact saves 3 payments + 1 activity; short requires shares; extra requires assignment; a collector can save; the entry point is hidden with one loan. | `kani-orchestrator:role-ui-team` | Tasks 6, 7, 8 |

---

## 3. Sprint Plan
> Filled by: Scrum Master

**Sprint Breakdown:**

| Sprint | Tasks (# from Section 2) | Owner(s) | Depends On (Sprint #) | Status | Sprint Goal |
|--------|---------------------------|----------|------------------------|--------|-------------|
| 1 | 1 Tenure maths; 2 Tenure plumbing and form | `kani-orchestrator:role-ui-team` | none | passed | The New loan form accepts an optional number of instalments: ₹1,50,000 at ₹20,000 over 7 creates six ₹20,000 instalments and a ₹30,000 last one, and a blank field behaves exactly as today. |
| 2 | 3 Borrower phones: model and repository; 4 Borrower phones: rules; 5 Borrower phones: UI | `kani-orchestrator:role-ui-team`, `kani-orchestrator:role-database-admin` | none | passed | Owners can add up to 3 labelled extra numbers to a borrower (validated, rules-checked, shown on the profile, logged in the activity feed), and Call or WhatsApp lets you pick a number. |
| 3 | 6 Combined payment design; 7 Combined payment allocation | `kani-orchestrator:role-ui-team` | none | passed | Stitch screens for the combined payment sheet (exact, short and extra states) and the phone picker are reviewable, and the split and validation maths is verified by unit tests on exact, short, extra and capped cases. |
| 4 | 8 Combined payment write; 9 Combined payment rules; 10 Combined payment UI | `kani-orchestrator:role-ui-team`, `kani-orchestrator:role-database-admin` | 3 | passed | A borrower with 2 or more loans can be paid in one combined payment from the profile or a due row. It writes one payment per loan and one activity entry, passes the rules for owner and collector, and each part shows and reverses on its own loan. |

**Total sprints:** 4

**Testing Strategy:** per-sprint

**Chunking notes:**
- **Sprints 1–3:** tenure and phones are independent slices that each ship end to end, so neither waits on the combined payment.
- **Sprint 4:** the combined payment write, rules and UI stay together, because a write with no screen or rules can't be verified by a human.
- **Sprint 3:** carries only the design and the pure allocation maths, so the design can be reviewed before the sheet is built.

---

## 4. Implementation Log
> Filled by: Team Members + Module Lead, one `### Sprint N` subsection appended per sprint — never overwritten

### Sprint 1
**Sprint Goal:** The New loan form accepts an optional number of instalments: ₹1,50,000 at ₹20,000 over 7 creates six ₹20,000 instalments and a ₹30,000 last one, and a blank field behaves exactly as today.

**kani-orchestrator:role-ui-team — Tenure maths:**

Files created/modified:
- `lib/domain/ledger/schedule_generator.dart`: adds `maxTenure(sanctioned, installment)` = min(⌈s/i⌉, 366), and an optional `int? tenure` on `generateSchedule` (N rows, the last = s − i×(N−1)). It throws `ArgumentError` outside 1..maxTenure.
- `lib/domain/ledger/validators.dart`: `validateContractTerms` takes `int? tenure` and adds the `installmentCount` error "Choose 1 to {max} instalments. More would leave the last instalment at ₹0 or less." The 366 check now uses the effective count (tenure ?? ⌈s/i⌉).
- `test/domain/ledger/tenure_test.dart` (new, 18 tests): covers maxTenure below and at the cap; 1,50,000/20,000/7 → 6×20k + 30k; blank = 8 rows with last 10k; tenure = max equals blank; 1,00,000/20,000/4 → last 40k; tenure 1; tenure 366 clearing the 366 cap; throws on 0/−1/max+1/367; validator rejects 0, max+1 and >366; daily/weekly/monthly dates match a blank 7-row schedule; tenure is skipped when the amounts are invalid.

Key decisions:
- An invalid tenure reports only the tenure error, not the "> 366" one as well. A valid tenure is ≤ maxTenure ≤ 366, so the effective-count 366 check can fire only when tenure is null. Gating it on `tenureOk` avoids two messages on the same field.
- The tenure range is checked only when sanctioned and installment are both valid (the same gate as the existing count check), because maxTenure needs positive amounts.
- `generateSchedule` checks the tenure range before computing rows. The existing > 366 guard stays as defence for a blank tenure.

Known limitations:
- None. This is the maths only: wiring `tenure` into the form, the repository and storage on `Contract` is for later tasks.

**kani-orchestrator:role-ui-team — Tenure plumbing and form:**

Files created/modified:
- `lib/features/contracts/data/contract_repository.dart` — `LoanTermsInput.tenure`; `CreateContractCommand(tenure:)`; `validateCommandTerms` and `planNewContract` pass `tenure` (so `baseInstallmentCount` = rows = tenure, and an out-of-range tenure throws `ValidationFailure` before any write).
- `lib/features/contracts/data/onboarding_plan.dart`, `lib/features/contracts/application/onboarding_draft.dart` (`_DraftTerms`), `lib/features/rollover/data/rollover_repository.dart` — `int? get tenure => null` (New loan only this run).
- `lib/features/contracts/application/contract_draft.dart` — `tenure` field passed to `validateContractTerms` / `generateSchedule`; `cycles` = in-range tenure ?? ⌈s/i⌉; new `blankCycles`, `blankLastInstallment` (helper text) and top-level `scheduleBreakdown(schedule)` ("7 instalments: 6 × ₹20,000 + last ₹30,000").
- `lib/features/contracts/application/contract_providers.dart` — `ContractActions.create` passes `draft.tenure`.
- `lib/features/contracts/presentation/widgets/loan_terms_controller.dart` — `tenure` text controller, `tenureValue`, `tenureChanged`; the draft carries it.
- `lib/features/contracts/presentation/widgets/loan_schedule_fields.dart` — `showTenureField` flag (default false); the digits-only, at most 3 characters `tenure_field` with the "Blank: N instalments, last ₹X. Fewer: …" helper (a plain helper while the amounts are invalid) and the `installmentCount` error.
- `lib/features/contracts/presentation/widgets/schedule_preview.dart` — a `preview_breakdown` line when the last row is larger.
- `lib/features/contracts/presentation/screens/create_contract_screen.dart` — turns the field on (upfront kind); the footer reads "Outflow ₹1,35,000 · 6 × ₹20,000 + last ₹30,000" with a tenure.
- `test/features/contracts/tenure_repository_test.dart` (new, 3 tests) — tenure 7 → 7 rows, the last 3000000, `baseInstallmentCount` 7; blank → 8 rows; tenure 9 → `ValidationFailure`, with nothing written (contracts, installments, transactions, activity, `nextLoanNo`).
- `test/features/contracts/tenure_create_screen_test.dart` (new, 13 tests) — blank / 7 / 9 at 400 and 1024 × 1.0 and 1.3 (preview, footer, saved docs, field error, Save blocked, `takeException` null), plus onboarding has no tenure field.

Key decisions:
- **Which field shows the count error.** Both errors share `LedgerFields.installmentCount`. A typed tenure owns it, because Task 1's validator then reports only the tenure range. Otherwise it stays on the installment field (the existing > 366 rows case), so it never shows twice.
- **When the breakdown appears.** The breakdown line (preview and footer) shows only when the last row is *larger* (a fixed tenure). Blank-tenure output, including today's smaller remainder, is byte-identical to before, so the blank preview and footer are unchanged.
- **Plain helper text.** The helper wording is "instalments" as specified. It uses `formatInr` and `bodySmTabular`, with `helperMaxLines` / `errorMaxLines` 3 for 1.3× at 400dp.
- **Summary card.** `LoanSummaryCard` (sanctioned / upfront / net) has no instalment figures, so it was not changed.

Known limitations:
- Tenure is not stored on `Contract` (not needed: `baseInstallmentCount` and the installment docs carry it). Onboarding and rollover have no tenure by design this run.



**Module Lead — Sprint 1 Review (attempt 1):**
Date: 2026-12-16

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- No issues found. All components align with Technical Design.
- **Wiring checked:** `tenure` flows form → `LoanTermsController` → `ContractDraft` (validation, preview, `cycles`) → `ContractActions.create` → `CreateContractCommand` → `planContract`. It is passed to both `validateContractTerms` (L283) and `generateSchedule` (L346), so an out-of-range tenure is rejected as a `ValidationFailure` before anything is written.
- **Other forms:** onboarding and rollover return `tenure => null`, so their behaviour is unchanged.
- **Quality:** `flutter analyze` is clean, and the full suite passes (2,890).
- **Note:** Task 2 ran `dart format` over `lib/features/contracts`, which also holds the uncommitted loan-name work. It changes formatting only.

**Tester — Sprint 1 Results (attempt 1):**

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Task 1: `generateSchedule` ₹1,50,000 / ₹20,000 / tenure 7 (`tenure_test.dart`) | happy | 6 × ₹20,000 + ₹30,000 = ₹1,50,000 | as expected | pass |
| 2 | Task 1: tenure = max (8) equals blank; tenure 366 clears the 366 cap; exact multiple tenure 5 = 5 × ₹20,000 | edge | identical to today's schedule | as expected | pass |
| 3 | Task 1: tenure 0 / −1 / max+1 / 367 | failure | `ArgumentError` from the generator; one `installmentCount` error from the validator (no duplicate > 366 message) | as expected | pass |
| 4 | Task 2: create with tenure 7 (repository, and the form at 400/1024 × 1.0/1.3) | happy | 7 installment docs, last 3000000 paise, `baseInstallmentCount` 7, preview "7 instalments: 6 × ₹20,000 + last ₹30,000", footer breakdown | as expected | pass |
| 5 | Task 2: blank tenure; tenure 1 (one ₹1,50,000 row); typing 7 then clearing returns to the blank 8-row schedule and saves 8 | edge | blank output unchanged from today | as expected | pass |
| 6 | Task 2: tenure 9 and 0 in the form; tenure 0 and 9 in the repository; tenure 7 then sanctioned lowered to ₹1,00,000 | failure | field error "Choose 1 to N instalments…", Save blocked, nothing written; the repository throws `ValidationFailure` before any write | as expected | pass |
| 7 | Task 2: onboarding has no tenure field; onboarding and rollover terms return `tenure => null` | edge | behaviour unchanged | as expected | pass |
| 8 | Regression: `flutter analyze` and the full `flutter test` | happy | clean, all pass | clean; 2,896 passed | pass |

Tester-added file: `test/features/contracts/tenure_tester_sprint1_test.dart` (6 tests: repository tenure 1, exact multiple and 0; form tenure 0, clearing after typing, and sanctioned lowered below the tenure). The team's 34 sprint tests were also re-run and pass.

**Bugs Found:** None.

**Sprint Test Summary:** 8 passed, 0 failed (40 automated tests for the slice: 34 from the team and 6 from the tester).

**Orchestrator — Sprint 1 emulator review (2026-12-16, Kani & Co, QA Test Borrower, not saved):**
- Blank: 8 cycles, helper "Blank: 8 instalments, last ₹10,000", maturity 10 Feb 2027, as today.
- Tenure 7: "7 instalments: 6 × ₹20,000 + last ₹30,000" in the preview and the footer, with maturity 3 Feb 2027.
- Tenure 9: "Choose 1 to 8 instalments…" on the field, and pressing Create wrote nothing. The button stays navy by the existing FormGate design (validate on press), not a tenure change.
- **Fixed: helper copy.**
  - It read "Blank: 1 instalments, last ₹1,50,000" next to the "cannot exceed the sanctioned amount" error, which was wrong number agreement and implied a valid plan.
  - It now shows the generic helper while the instalment exceeds the sanctioned amount, and "Blank: 1 instalment of ₹X." for a one-row plan.
  - Fix in `loan_schedule_fields.dart` `_tenureHelper`; 2 tests added to `tenure_tester_sprint1_test.dart`.
  - `flutter analyze` is clean, and the full suite passes (2,898).
- **Fixed at the user's request: blank footer.**
  - With a blank tenure, the footer and preview now read "7 × ₹20,000 + last ₹10,000" (was "8 × ₹20,000").
  - `scheduleBreakdown` now returns a breakdown whenever the last row differs, not only when it is larger.
  - Updated 3 test files that pinned the old wording.
  - `flutter analyze` is clean, and the full suite passes (2,898).

### Sprint 2
**Sprint Goal:** Owners can add up to 3 labelled extra numbers to a borrower (validated, rules-checked, shown on the profile, logged in the activity feed), and Call or WhatsApp lets you pick a number.

**kani-orchestrator:role-ui-team — Borrower phones: model and repository:**

Files created/modified:
- `lib/domain/models/borrower_phone.dart` (+ generated `.freezed.dart` / `.g.dart`): new freezed `BorrowerPhone {e164, label?}`, with `label` omitted when null. Exported from `models.dart`.
- `lib/domain/models/borrower.dart` (+ generated): `@JsonKey(includeIfNull: false) List<BorrowerPhone>? otherPhones`. Older docs read null, and `schemaVersion` stays 1.
- `lib/domain/ledger/validators.dart`: adds `LedgerFields.otherPhones` / `LedgerFields.otherPhone(i)` (`otherPhone.N`), `maxOtherPhones` (3), `maxOtherPhoneLabel` (30), `invalidIndianMobileMessage`, `normaliseOtherPhones` (trims labels, blank → null, empty list → null) and `validateOtherPhones(primaryE164, list)`.
- `lib/domain/activity/activity_builder.dart`: `borrowerDiff` gains an "Other numbers" change (last, after Location), and adds a new `otherPhonesLabel` ("+91 90000 00001 (Shop), +91 80000 00002" or "None").
- `lib/features/borrowers/data/borrower_repository.dart`:
  - `createBorrower` / `updateBorrower` take `List<BorrowerPhone>? otherPhones`.
  - `_validatedOthers` normalises each number with `IndianPhone.toE164` (left as typed when that fails, so it gets the invalid error), then validates. It throws `ValidationFailure(field, message)` for the first error, before any batch.
  - Adds a new static `otherPhonesValue` (list of maps, or `FieldValue.delete()` for null/empty).
  - The update writes `otherPhones` only when the list changed.
  - `setBorrowerLocation` is untouched.
- `lib/features/borrowers/application/borrower_providers.dart`: `BorrowerActions.create` / `update` thread an optional `otherPhones` (default null).
- Tests (23 new):
  - `test/domain/ledger/other_phones_validator_test.dart`
  - `test/domain/models/borrower_phone_json_test.dart`
  - `test/features/borrowers/borrower_other_phones_repository_test.dart`

Key decisions:
- **Firestore shape:** `otherPhones: [{e164: '+919000000001', label: 'Shop'}, {e164: '+918000000002'}]`. A blank label is omitted (not stored as null), and an empty list is never stored.
- **Update semantics:**
  - null = keep the stored list;
  - `[]` = clear (`FieldValue.delete()`);
  - a list = replace.
  - A kept list is still checked against a changed main number: making the main number equal to an extra one is rejected on `otherPhone.N`.
- **Validation in the domain:** the validator lives in `domain/ledger/validators.dart`, so it stays pure Dart. Because the domain cannot import `core/phone/indian_phone.dart` (it imports Flutter), the regex and the invalid-number copy are duplicated there, and a test pins the copy equal to `IndianPhone.invalidMessage`. The repository does the E.164 normalisation before validating.
- **One error per row,** checked in this order: format, then "Same as the main number", then "Already added" (on the later row), then the label length. A count over 3 is reported on `otherPhones`.
- **No converter change was needed:** `build.yaml` already sets `explicit_to_json: true`, and `ModelCodec._readValue` already recurses into lists.

Known limitations:
- **Long "Other numbers" text is clipped:** the change value is capped at 120 characters (`maxActivityChangeValue`) like every other change, so 3 numbers with long labels are clipped with an ellipsis.
- **Rules not done here:** the Firestore rules for `otherPhones` are a separate task, and nothing has been deployed. Until the rules allow the key, a write with extra numbers would be rejected by the live rules.
- Verification: `flutter analyze` is clean, and the full `flutter test` passes (2,921 = 2,898 + 23).

**kani-orchestrator:role-database-admin — Borrower phones: rules:**

Files created/modified:
- `firebase/firestore.rules`: adds `validPhoneEntry(e)` and `validOtherPhones(d)` inside `match /borrowers/{borrowerId}`, and calls `validOtherPhones(request.resource.data)` in the owner create branch and the owner update branch. The collector branch (`onlyChanged(['location', 'updatedAt'])`) is unchanged. The file keeps its CRLF line endings.
- `firebase/test/borrower_other_phones.test.js`: 33 new rules tests. They replay the repository's create (`Borrower.toJson`) and update maps.

Key decisions:
- **Absent means the key is missing:** "absent" is checked as `!('otherPhones' in d)`, so an explicit `otherPhones: null` is denied. The repository never writes null: `includeIfNull: false` on create, and `FieldValue.delete()` on clear.
- **Entry shape:** an entry needs `e164` (`hasAll`) and may only have `e164`/`label` (`hasOnly`). `e164` must match `^[+]91[6-9][0-9]{9}$`, and `label`, if present, must be a string of 1–30 characters. `[+]` is used in place of `\+` to avoid escaping problems in the rules string.
- **List checks:** the list must have 1–3 entries. Indices 0, 1 and 2 are checked explicitly behind `size()` guards, because rules short-circuit.
- **Owner update checks the whole doc:** the owner update validates the resulting doc, so an unrelated owner edit on a borrower that already has numbers re-checks the stored list (it is valid by construction). A collector's location-only update never reaches `validOtherPhones`.
- **No duplicate check:** the rules do not check duplicates against `phoneE164`. That stays in the client and repository only, as specified.

Known limitations:
- **Not deployed:** nothing has been deployed. The rules must go out (`firebase deploy --only firestore:rules`) before a build that writes `otherPhones` ships, and that needs the user's approval.
- **Suite:** `npm test` passes, 32 files and 1,090 tests: the 1,048 from before, the 33 new ones, and the tests of the untracked `firebase/test/loan_name.test.js`, which this task did not add. On the first run one vitest worker exited unexpectedly (an emulator fork crash, not an assertion failure); the clean re-run passed fully.

**kani-orchestrator:role-ui-team — Borrower phones: UI:**

Files created/modified:
- `lib/features/borrowers/presentation/widgets/borrower_form.dart`: adds the "Other numbers (optional)" section. Each row has a number (`PhoneField` with the contacts button), "Label (optional)" (max 30) and a remove button. "Add number" is a ghost button, hidden at 3 rows. The `validateOtherPhones` errors feed the same `FormGate` list as the other fields. Edit pre-fills the rows. Save passes the full list (`[]` when all are removed).
- `lib/features/borrowers/presentation/widgets/borrower_number_picker.dart` (new): `pickBorrowerNumber(...)` returns the main number straight away when there are no extras. Otherwise it opens `BorrowerNumberPicker` through `showAdaptiveSheet` (a sheet on compact, a dialog wider), listing "Main · +91 …" first, then each extra as "Shop · +91 …".
- `lib/features/borrowers/presentation/widgets/borrower_profile_view.dart`: the header lists each extra number as `+91 99001 12244 · Shop` in `bodyMdTabular` (`otherPhoneLine`), with nothing shown when there are none. Call and WhatsApp go through the picker.
- `lib/features/dashboard/presentation/contact_actions.dart`: `callBorrower` / `whatsAppBorrower` take `others:` and use the picker. New `watchOtherPhones(ref, borrowerId)` reads the extras from the cached `borrowersProvider` (keepAlive).
- `lib/features/dashboard/presentation/widgets/due_row_card.dart`: the Call button uses the picker. This covers the dashboard Due today list and the calendar day agenda.
- `lib/features/overdue/presentation/widgets/overdue_actions.dart`: Call and WhatsApp use the picker. This covers the overdue cards and the expanded detail pane.
- `lib/core/widgets/phone_field.dart`: new optional `pickKey`, so a form with several phone fields gives each contacts button its own key. The default key is unchanged.
- `test/features/borrowers/borrower_other_phones_ui_test.dart` (new): 21 tests at 400/1024 × 1.0/1.3. They cover: add 2 labelled numbers (one picked from contacts) and save; no 4th row; the main number again shows "Same as the main number" and blocks Save; an invalid number shows an error; a label with no number shows an error; edit pre-fills, and removing all deletes the field; the profile lists the extras in tabular figures; Call opens a picker with 3 entries and dials the picked number; WhatsApp picks a number and Cancel launches nothing; with no extras Call dials the main number directly; no exceptions.
- `test/features/dashboard/other_phones_call_sites_test.dart` (new): 5 tests. The Due today Call and the Overdue Call/WhatsApp open the picker at 400 and 1024. A borrower with no extras is called directly.

Key decisions:
- **Blank rows are ignored, not errors.** An empty added row is left out of the saved list, so it never blocks Save with a hidden error. A row with a label but no number gets "Enter the number, or remove this row." Every other-number field is touched in `initState`, so any error shows as soon as it applies (error visible ⇔ Save blocked).
- **Row errors are re-indexed.** The validator runs on the filled rows only, and each error field (`otherPhone.j`) is mapped back to its row on screen. Errors show as an inline warning (icon + text), anchored for the `FormGate` reveal.
- **Where the extras come from on rows that carry only the loan's phone.** Due rows and overdue cards look them up by `borrowerId` in the keepAlive `borrowersProvider`, watched in `build` so a row rebuilds once the list loads. The "Main" entry stays the phone stored on the loan. When the list is not loaded, or the borrower is archived (not in the list), they fall back to the main number.
- **Main number check uses the typed text.** "Same as the main number" compares against the main number as currently typed, so it re-checks live as the main field changes.
- Reminders, receipts and reports are unchanged and use the primary number only.

Known limitations:
- **Archived borrowers:** an archived borrower's extras are not offered on overdue cards (they are not in `borrowersProvider`). The main number still works.
- **Picker title:** the picker title is "Call which number?" / "WhatsApp which number?" and does not include the borrower's name.
- **Suite:** `flutter analyze` is clean. The full `flutter test` passes 2,947 tests (2,921 before, plus the 26 new ones).


**Module Lead — Sprint 2 Review (attempt 1):**
Date: 2026-12-16

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- No blocking issues. All components align with the Technical Design.
- **Shape check:** Task 3 writes `otherPhones: [{e164, label?}]` (1–3 entries, never empty or null; cleared with `FieldValue.delete()`), and Task 4's `validOtherPhones` accepts exactly that shape on the owner create and update branches. The collector location-only branch is unchanged.
- **Validation:** client (`validateOtherPhones` through `FormGate`), repository (`ValidationFailure` before any write) and rules all agree. The duplicate-of-primary check is client and repository only, as designed.
- **Layering:** no presentation file imports `cloud_firestore`. Call sites read the extras from the cached `borrowersProvider` (`watchOtherPhones`), with no extra queries.
- **Correction to the Task 3 notes:** they say the live server rejects `otherPhones` until the rules deploy. That is wrong: today's live `validBorrower` has no key allow-list, so the live server accepts the field unvalidated. Deploying the new rules adds the checks; it does not unblock anything.
- **Accepted limitation:** archived borrowers (not in `borrowersProvider`) and a not-yet-loaded borrower list fall back to the primary number.
- **Quality:** `flutter analyze` is clean, the full suite passes (2,947), and the rules suite passes (1,090).
- **Deploy pending:** the rules are not deployed and need the user's approval.

**Tester — Sprint 2 Results (attempt 1):**

Runs: the 5 sprint Dart test files gave 49 passed and 0 failed. `flutter analyze` was clean. `borrower_other_phones.test.js` on the emulator gave 33 passed and 0 failed. I also reviewed the code for the primary-only, role-gating and activity paths.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Create a borrower with 2 numbers (1 labelled) | happy | Normalised list of `{e164, label?}` maps written | Matches (repo test + UI test at 400/1024 × 1.0/1.3) | pass |
| 2 | Create with no extras or with `[]` | edge | Field omitted, primary still required | Omitted | pass |
| 3 | A 4th row is not offered; validator rejects more than 3 | edge | "Add number" hidden at 3, `otherPhones` error | As expected | pass |
| 4 | Invalid number blocks Save (`FormGate`) | failure | Field error, Save disabled, nothing written | Error shown, Save blocked, the repository throws `ValidationFailure` before the batch | pass |
| 5 | Extra equal to the primary, or a duplicate of another extra | failure | "Same as the main number" / "Already added" | As expected, re-checked when the main number changes | pass |
| 6 | Label of 30 characters vs 31 | edge | 30 accepted, 31 rejected (client + rules) | As expected | pass |
| 7 | Edit: change or remove numbers | happy | One `borrowerEdited` activity entry with an "Other numbers" change; clearing all writes `FieldValue.delete()` | As expected; an unchanged list writes no change | pass |
| 8 | Profile display | happy | `+91 99001 12244 · Shop` in tabular figures; nothing shown when there are none | As expected | pass |
| 9 | Call/WhatsApp with extras (profile, due row, overdue) | happy | Picker lists Main first, then the extras; the picked number is used; Cancel launches nothing | As expected at 400 and 1024 | pass |
| 10 | Call/WhatsApp with no extras | edge | Main number used straight away | As expected | pass |
| 11 | Reminders, receipts, reports and the loan phone use the primary only | happy | No use of `otherPhones` outside the borrower, form, profile and contact files | Grep of `lib/`: `otherPhones` is used only in the model, validator, activity builder, borrower repo/providers, form, profile and contact_actions | pass |
| 12 | Collectors are read-only | auth | Edit menu is owner-only; rules deny collector create/update/delete of `otherPhones`; location-only update still allowed | `isOwner`-gated menu; rules tests pass | pass |
| 13 | Rules limit and shape | failure | 4 entries, `[]`, null, non-list, bad e164, unknown key, missing e164, non-map entry, empty/31-char/non-string label all denied | All denied; 0–3 valid entries allowed | pass |

**Bugs Found:**
None.

Observations (not bugs):
- Label length is counted in UTF-16 units on the client and in characters by the rules. The client is the stricter of the two, so nothing it allows is denied.
- The rules are not deployed yet; this needs the user's approval.

**Sprint Test Summary:** 13 passed, 0 failed. Underlying automated runs: 82 tests, 0 failures.

**Orchestrator — Sprint 2 emulator review (2026-12-16, live project, Kani & Co / QA Test Borrower):**
- **Rules deployed** to `microfinance-loan-mgr` with the user's approval (`firebase deploy --only firestore:rules`).
- **Emulator restarted** at the user's request; the old instance had lost its package service.
- **Edit borrower:** entering the main number again as an extra showed "Same as the main number" and greyed out Save.
- **Saved** `+91 90000 00001` (Shop) and `+91 80000 00002`. The "Borrower updated" snackbar appeared, and the profile lists both numbers in tabular figures.
- **Server check** (read back from the live project):
  - borrower `otherPhones = [{e164:+919000000001,label:Shop},{e164:+918000000002}]`, accepted by the new rules;
  - one `borrowerEdited` activity, written at the same `createTime` as the borrower update, with the change "Other numbers: None → +91 90000 00001 (Shop), +91 80000 00002".
- **Call picker:** "Call which number?" listed Main, Shop and the unlabelled number. Picking Shop opened the dialer with +91 90000 00001; no call was placed.
- **Left in place for Sprint 4 testing:** QA Test Borrower keeps the 2 test extra numbers.

### Sprint 3
**Sprint Goal:** Stitch screens for the combined payment sheet (exact, short and extra states) and the phone picker are reviewable, and the split and validation maths is verified by unit tests on exact, short, extra and capped cases.

**kani-orchestrator:role-ui-team — Combined payment allocation:**

Files created/modified:
- `lib/domain/ledger/combined_payment.dart` — new, pure Dart: `CombinedLoanDue`, `combinedLoanDueFor`, `suggestCombinedSplit`, `combinedUnassigned`, `validateCombinedSplit`, `CombinedReceiptPart`, `combinedReceiptText`.
- `lib/domain/ledger/ledger.dart` — exports `combined_payment.dart`.
- `lib/domain/ledger/validators.dart` — `LedgerFields.combinedSplit` and `LedgerFields.combinedShare(contractId)` (`combinedShare.<id>`).
- `test/domain/ledger/combined_payment_test.dart` — 21 tests, 100% line coverage of the new file (81/81).

Key decisions:
- One `projectAny(..., today: paidOn)` call per loan. `dueNow = promisableAmount(projection)`, which is the same figure as `promisableThrough(promisedOn: paidOn)`.
- The caps match `PaymentRepository.recordPayment`:
  - Upfront: `max(sanctioned − paidPool(contract.id, transactions), 0)`, the same formula as `ContractSnapshot.outstanding`. It is inlined because that getter is in the data layer.
  - Interest: `InterestProjection.payoff(paidOn)`, read from `projection.interest`, the replay that `projectAny` already ran.
  - `recordPayment` replays on today, not on paidOn, but `payoff(date)` depends only on the timeline and the probe date.
- `oldestDueDate` is the first open row with status overdue or dueToday. Rows come in due-date order with extension rows last, so the first such row is the oldest. It is null whenever `dueNow` is 0.
- Short split order: `oldestDueDate` ascending, null last, then `loanNo`. `validateCombinedSplit` returns every error, with the amount errors first. A missing share id counts as 0. A negative share gets the error "Share cannot be negative". When no share is above 0, the error is "Assign the amount to at least one loan".
- The receipt matches the example format and uses `formatCivilDate` and `formatInr`. The payment-mode labels (UPI, Cash, Bank) are copied into a private switch, because the domain layer cannot import `paymentModeLabel` from `features/contracts/application/loan_label.dart`.

Known limitations:
- A rolled-over upfront loan: single `recordPayment` accepts a late payment of any amount there, but the combined cap uses the outstanding, which is ₹0 after rollover. Sprint 4 should leave rolled-over, closed and cancelled loans out of the combined sheet, or define their cap.

**kani-orchestrator:role-ui-team — Combined payment design:**

Files created/modified (Stitch project `7509627548686012595`, design system `assets/e7fe6426707748c689e5ea7af2b5e6bb` "Nordic Ledger"; no repo files):
- `60c9bce3d06447179d7c97cb99d1ac10` — C1. Combined payment — split matches — compact bottom sheet, EXACT state: ₹45,000 received, Cash, three loan rows (Loan #04 · ₹1,50,000 / #07 · ₹80,000 / #09 · ₹50,000) with Due now, Max and a ₹ share field (₹20,000 + ₹15,000 + ₹10,000), "Split total ₹45,000 of ₹45,000", sage banner "Split matches the amount received", primary "Record ₹45,000 across 3 loans".
- `618ad53be60442f394694fb38c76cd5b` — C2. Combined payment — short — ₹30,000 against ₹45,000 due: amber `#FEF3C7` banner "₹15,000 short — choose how to split" with "Suggested: oldest due first. Unpaid amounts stay due.", ghost "Use suggested split", shares ₹20,000 / ₹10,000 / ₹0 with per-row "₹X stays due" helpers and an "Oldest due" pill, button "Record ₹30,000 across 2 loans".
- `6a110915834342bb98a8308ba04e870b` — C3. Combined payment — extra — ₹60,000: banner "₹15,000 to assign — choose which loans get the extra" / "Extra counts as an advance on that loan.", Loan #04 share ₹25,000 "Includes ₹5,000 advance", Loan #09 share field in error (terracotta `#C2410C` border, `#FFF1EB` fill, "More than this loan's outstanding ₹12,000"), totals "₹5,000 left to assign", disabled Save with "Shares must add up to ₹60,000 to save".
- `c4e6a98f06fe4c4d975cdff361f9d1c7` — C1x. Combined payment (Tablet dialog) — expanded EXACT state as a centred dialog (max 560) over the dimmed Borrowers view with NavigationRail; loans laid out as a Loan / Due now / Max / Share table; Cancel + primary right-aligned.
- `4d169f12081f48e993aa0539779082d0` — C5. Borrower form — Other numbers — "Edit borrower" with a Details card and an "Other numbers (optional)" card: 2 rows of +91 phone + label + remove icon (48dp, "Remove number"), ghost "+ Add number", sticky "Save borrower".
- `0f4d9429e6554a9cbed983348b92b4bc` — C6. Call which number? — picker sheet: Main · +91 98765 43210, Shop · +91 90000 00001, unlabelled +91 80000 00002, outlined Cancel.

Key decisions:
- The sheet follows the Record Payment sheet order (amount → date → mode chips → reference), then the loan list, then the banner and a sticky footer. The primary label always states the amount and the number of loans that receive a share above ₹0 (so the short state says "across 2 loans").
- Each state banner has its own icon and wording, so colour is never the only signal: sage check for exact, amber warning triangle for short, navy info icon on `primarySubtle #EDF2F7` for extra. Extra is not an error, so it does not use amber or terracotta. Terracotta is kept for the per-field cap error.
- The split total line sits under the loan card in every state ("Split total ₹X of ₹Y", plus "₹Z left to assign" when unbalanced), so Save being disabled always has a visible reason.
- C3 shows Loan #09's Max as ₹12,000 (not ₹38,000 as in C1/C2) so its cap error matches the brief's "outstanding ₹12,000".
- The tablet variant uses a table (Loan | Due now | Max | Share) because the 560 dialog has room for the columns, which keeps the figures aligned.

Known limitations:
- Stitch screenshots and HTML need OAuth to download, so I could not inspect the renders. Verification is limited to the generator's echoed specs. A reviewer should open the 6 screens in Stitch and check them, especially for tabular figures and that no stock `#DC2626` red is used (the design system's default overdue token is still red).
- `list_screens` / `get_project` did not show the new screens during this session (the index lags). 3 earlier generation calls timed out (first C1, two C1x attempts) and were regenerated, so the project may later show up to 3 extra screens with those titles. Use the IDs above. The extras can be deleted in the Stitch UI.
- No dashboard/calendar "Pay all 3 loans" entry-point screen was designed. The brief listed the entry points but did not ask for screens of them.

**Module Lead — Sprint 3 Review (attempt 1):**
Date: 2026-12-16

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- No blocking issues.
- **Task 7:**
  - `combined_payment.dart` matches the Section 2 contract; `LedgerFields.combinedSplit` and `combinedShare(id)` are added.
  - `dueNow` = `promisableAmount(projectAny(today: paidOn))`. The interest cap is `projection.interest!.payoff(paidOn)`, the same as `recordPayment`.
  - The upfront cap re-states `ContractSnapshot.outstanding` (`max(sanctioned − paidPool, 0)`) in the domain layer. The Sprint 4 repository must still re-validate every share against the live `ContractSnapshot`, so that copy can never drift unnoticed.
  - Rolled-over, closed and cancelled loans must be excluded from the sheet. Their cap is undefined; for rolled-over loans in particular, single Record Payment accepts any amount.
  - 21 tests, with 100% line coverage of the new file. The full suite passes (2,968), and `flutter analyze` is clean.
- **Task 6:** 6 Stitch screens, all present in project `7509627548686012595` (checked with `get_screen`).
  - C1 and C3 renders were reviewed; C3's HTML colours were checked.
  - Tokens are on-brand (navy `#1E3A5F`, sage banner, terracotta `#C2410C` field error). The design system's `error #ba1a1a` is declared but unused.
  - **Note for Sprint 4:** C3's banner says "₹15,000 to assign" while its total line says "₹5,000 left to assign" after the user's edits. The built sheet must show the live `combinedUnassigned` value in one place, not the initial extra.
  - Possible duplicate screens from timed-out generations may appear in Stitch; the IDs above are the ones to use.

**Tester — Sprint 3 Results (attempt 1):**

Automated: `flutter test test/domain/ledger/combined_payment_test.dart test/domain/ledger/combined_payment_edge_test.dart`: 34 passed, 0 failed (21 existing + 13 new Tester edge cases in `test/domain/ledger/combined_payment_edge_test.dart`). `flutter analyze` is clean.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | `combinedLoanDueFor`: upfront dueNow, outstanding cap, oldest date; paid rows skipped; nothing due; over-paid floor; interest cap = payoff (5 existing tests) | happy/edge | Same figures as single Record Payment | As expected | pass |
| 2 | Exact: total = Σ dueNow, each share defaults to its dueNow | happy | Each loan its dueNow, advance-only loan 0 | As expected | pass |
| 3 | Short: oldest-due first, null oldest last | happy | Oldest loan filled first, the rest partial/0, unassigned 0 | As expected | pass |
| 4 | Short: tie on oldest date broken by loan number (any input order) | edge | Lower loan number first | As expected | pass |
| 5 | Short with paise (₹12,000.75 over ₹10,000.50 + ₹5,000.25) | edge | Filled to the exact paisa, validates clean | As expected | pass |
| 6 | Extra: each loan its dueNow, the rest left unassigned | happy | `combinedUnassigned` = extra | As expected | pass |
| 7 | Advance-only loan (dueNow 0, cap > 0): 0 in short/exact/extra suggestions; user-assigned extra validates | edge | 0 suggested; manual share accepted | As expected | pass |
| 8 | Only advance-only loans; empty loan list; total ≤ 0 | edge | All 0 / empty map; full amount unassigned | As expected | pass |
| 9 | Total = Σ caps with each share exactly its cap | edge | No errors | No errors | pass |
| 10 | Total one paisa above Σ caps; share one paisa above cap; share on a cap-0 loan | failure | Amount error + per-share cap error | As expected | pass |
| 11 | Σ shares ≠ total (below, above, paise left "₹0.50 still to assign") | failure | `combinedSplit` error with the gap | As expected | pass |
| 12 | All shares 0 / negative share / negative or 0 total | failure | "Assign the amount to at least one loan" / "Share cannot be negative" / amount error | As expected | pass |
| 13 | Receipt lists each loan in order, "(closed)" marker, paise and Indian grouping, total, mode labels | happy/edge | `Loan #01: ₹1,23,456.50` … `Total ₹1,24,457` | As expected | pass |
| 14 | Design C1 (`60c9bce3…`) exact state | manual | Human review: shares default to due now, "Split total ₹45,000 of ₹45,000", sage banner with check icon, primary label states amount and loan count | Not renderable by Tester | manual — human review |
| 15 | Design C2 (`618ad53b…`) short state | manual | Human review: amber banner + warning icon with text, "Use suggested split", "Oldest due" pill, "₹X stays due" helpers, label counts only loans with a share above ₹0 | Not renderable by Tester | manual — human review |
| 16 | Design C3 (`6a110915…`) extra state | manual | Human review: navy info banner (not amber/terracotta), field cap error in terracotta `#C2410C` / `#FFF1EB` (no `#DC2626` or `#ba1a1a` red), disabled Save with a visible reason; the "to assign" figure must be the live value in one place (banner ₹15,000 vs total line ₹5,000 conflict noted by Module Lead) | Not renderable by Tester | manual — human review |
| 17 | Design C1x (`c4e6a98f…`) tablet dialog | manual | Human review: centred dialog max 560 over NavigationRail layout, Loan / Due now / Max / Share columns aligned with tabular figures, Cancel + primary right-aligned | Not renderable by Tester | manual — human review |
| 18 | Designs C5 (`4d169f12…`) Other numbers and C6 (`0f4d9429…`) number picker | manual | Human review: phones shown as `+91 98450 12890`, labels, 48dp remove targets, ghost "+ Add number"; picker lists labelled and unlabelled numbers | Not renderable by Tester | manual — human review |
| 19 | ₹ formatting across all 6 designs | manual | Human review: `₹` prefix with no space, Indian grouping (`₹1,50,000`), no paise when zero, tabular figures | Not renderable by Tester | manual — human review |

**Bugs Found:**
None in the allocation maths.

Observations (not bugs, for Sprint 4):
- `combinedUnassigned(total, shares)` sums every entry in `shares`, but `validateCombinedSplit` only sums ids in `loans`. If the sheet ever keeps a share for a loan no longer in the list, the "to assign" figure and the Save gate would disagree. Sprint 4 should key the share map strictly to the listed loans.
- `suggestCombinedSplit` caps a suggestion at `dueNow`, not at `cap`. That is safe while `dueNow ≤ cap`, which holds for upfront loans; Sprint 4 should keep a validation pass after applying a suggestion (the sheet does, through `FormGate`).

**Sprint Test Summary:** 13 automated rows passed (34 unit tests), 0 failed; 6 design rows are manual and await human review.

### Sprint 4
**Sprint Goal:** A borrower with 2 or more loans can be paid in one combined payment from the profile or a due row. It writes one payment per loan and one activity entry, passes the rules for owner and collector, and each part shows and reverses on its own loan.

**kani-orchestrator:role-ui-team — Combined payment write:**

Files created/modified:
- `lib/features/payments/data/payment_repository.dart`: `recordPayment`'s per-loan body moved into `_checkPayment` (validation) and `_planPayment` (returns `_PaymentPlan`: tx, contract update, closes, balanceAfter, interest split). `recordPayment` now uses them, with no behaviour change. Adds `RecordCombinedPaymentCommand`, `CombinedPaymentResult`, `maxCombinedParts = 50` and `recordCombinedPayment`.
- `lib/domain/models/ledger_transaction.dart` (+ regenerated `.freezed`/`.g`): new `@JsonKey(includeIfNull: false) String? groupId`. It is absent on every other tx, so existing write shapes are unchanged.
- `lib/domain/models/activity_event.dart` (+ `.g`): `ActivityType.combinedPaymentRecorded` is the last enum value. It is category money and `anyMember`.
- `lib/domain/activity/activity_builder.dart`: `CombinedActivityPart`, `ActivityBuilder.combinedPaymentRecorded`, and an `activitySummary` case ("₹45,000 across 3 loans · Anita Sharma · 1 loan closed").
- `lib/domain/activity/activity_feed.dart`: tone moneyIn (same as `paymentRecorded`) and label "Combined payment".
- `lib/features/activity/presentation/activity_visuals.dart`: icon `Icons.call_split`.
- `test/features/payments/combined_payment_write_test.dart`: 18 new tests.
- `test/domain/activity/activity_builder_test.dart`: the any-member list now includes the new type.

Exact write shapes (for the rules task):
- **Each payment tx** (`companies/{cid}/transactions/{uuid}`, `set`): `contractId, borrowerId, borrowerName, loanNo, contractActive, type:'payment', amountPaise, paidOn, mode, reference, note, reversesTxId:null, relatedContractId:null, rescheduleInfo:null, origin:'live', openingBalance:false, groupId (string uuid v4, the same on every part), recordedBy, recordedByName, recordedAt (serverTimestamp), clientRecordedAt (Timestamp), deviceId, schemaVersion:1`. These are the same keys as a single payment, plus `groupId`. `contractActive` is false on the tx of a loan this share closes.
- **Each contract update**: `{totalPaidPaise: increment(share), lastPaymentOn, updatedAt}`, plus `status:'closed', closedAt` when the share closes the loan. This is identical to single Record Payment.
- **Activity** (`companies/{cid}/activity/{uuid}`, exactly one doc). Keys written: `type:'combinedPaymentRecorded', categories:['money'] or ['money','loans'] (the second when any part closes), actorUid, actorName, actorRole, occurredAt, recordedAt (serverTimestamp), deviceId, subjectKind:'borrower', subjectId:<borrowerId>, subjectLabel:<borrower name>, borrowerId, amountPaise:<total>, mode, meta, schemaVersion:1`. There is no `contractId` or `loanNo` (null keys are omitted).
- **`meta`** = `{parts: [ {contractId, loanNo, amountPaise, closes(bool)} … ], groupId, paidOn:'yyyy-MM-dd', attachments?(int, only when > 0)}`. An interest-loan part also carries `interestPaise, principalPaise, deferredPaise?(when > 0)`. That makes 3–4 top-level keys. `meta.parts` is a **list of maps**.
- **Attachment docs**: the same shape as Record Payment, with parent = the largest share's tx.

Batch layout:
- **Batch 1 (atomic):**
  - for each part (in command order): tx set, then contract update;
  - then the one activity;
  - then the attachment docs.
  - That is 2×N + 1 + files ops.
- **Spill:** `contractActive:false` updates on the installments and older txs of every loan a share closes.
- **Ordering:** `ChunkedBatch.commit` actually calls every batch's `commit()` at once under `Future.wait`. Batch 1 is committed first in call order, but the later batches are not held back until it is acknowledged. This contradicts the task brief, and I left it unchanged. It is safe here because the flips only update existing docs and do not depend on batch 1.

Key decisions:
- A rolled-over loan is refused in a combined payment, even though single Record Payment still accepts a late payment on one.
- Refusals happen before anything is written:
  - fewer than 2 positive parts: `combinedSplit` "Use Record Payment for a single loan";
  - more than 50 parts: `combinedSplit`;
  - a duplicate loan: `combinedSplit` "<loan> is listed twice";
  - another borrower's loan: `combinedShare.<id>`;
  - a negative share: `combinedSplit`.
- Per-part checks use the single Record Payment checks. A failure is re-thrown as `ValidationFailure(combinedShare.<id>, '<loanName>: <original message>')`.
- `meta.paidOn` and the optional interest split on each part were added beyond the brief, to match `paymentRecorded`. Both are informational only.
- `recordPayment` keeps the same validation order and uuid order (tx id, then activity id), so the existing SeqUuid tests are unchanged. The cost is that the interest replay runs twice per single payment, which is negligible.

Known limitations:
- **Rules (Task 9):**
  - add `combinedPaymentRecorded` to `activityTypes()`, to `primaryCategory` (money) and to `anyMemberTypes()`;
  - `validActivity` allows `meta` up to 12 keys and does not restrict value types, so the `parts` list of maps passes as written;
  - tx create has no key whitelist, so `groupId` passes;
  - optionally assert `groupId is string` when present.
- The feed shows no per-loan breakdown line for a combined entry (only its summary). The entry has no `contractId`, so it does not appear in the loan-level activity, only on the borrower and in the company feed.

**kani-orchestrator:role-database-admin — Combined payment rules:**

Files created/modified:
- `firebase/firestore.rules` — `combinedPaymentRecorded` added to `activityTypes()`, `anyMemberTypes()` and `primaryCategory()` (→ `money`); `validNewTx` now requires `groupId` to be a string ≤ 64 chars when present (absent/null still allowed). CRLF kept.
- `firebase/test/combined_payment.test.js` — new (13 tests): replays the exact `recordCombinedPayment` batch 1 (3 tx parts with `groupId`, 3 contract increments, c3 closing, one borrower-subject activity with `meta.parts`, one attachment on the largest share) and the spill flips. Covers owner/collector allowed, non-member denied, wrong category (`loans` first, `team`) denied, unknown type denied, foreign `actorUid` denied, `groupId` number / > 64 chars denied, single payment without `groupId` still allowed, interest split fields in parts allowed, `[money]`-only (no close) allowed, meta > 12 keys denied.
- `firebase/test/sprint9b_activity.test.js` — `combinedPaymentRecorded` added to `TYPES` and `ANY_MEMBER`.

Key decisions:
- `validActivity` needed no change: `subjectKind: 'borrower'`, no `contractId`/`loanNo`, `meta` with a list value (4 keys ≤ 12) and `['money','loans']` already pass.
- `groupId` hardening is in `validNewTx`, so it also covers onboarding-origin txs; it is permissive for every existing tx without the field.

Known limitations:
- Rules do not check that the parts' sum equals `amountPaise` or that the parts share one `groupId` (not expressible cheaply in rules); the client enforces it.
- Not deployed. Rules must be deployed (`firebase deploy --only firestore:rules`) before a build ships the combined payment UI, otherwise its activity doc is denied and the whole batch fails.
- Suite: 1104 passed (1090 before + 13 new + 1 sprint9b matrix case), one run, no worker crash.

**kani-orchestrator:role-ui-team — Combined payment UI:**

Files created/modified:
- `lib/features/payments/application/combined_payment_providers.dart` (+ `.g.dart`): `combinedPaymentDuesProvider(borrowerId, paidOn)` builds `CombinedPaymentLoan {due, view, snapshot}` from `activeContractsProvider` + each loan's `contractViewProvider`, keeps active loans only, and sorts by oldest due then loan number. Also `combinedDueNow` and `combinedEligible`.
- `lib/features/payments/application/payment_providers.dart`: `PaymentActions.recordCombined(...)` builds `RecordCombinedPaymentCommand` with only the positive shares, through `runWithAttachments`.
- `lib/features/payments/presentation/screens/combined_payment_sheet.dart`:
  - `CombinedPaymentSheet` and `showCombinedPaymentSheet(context, borrowerId:, paidOn:)`, opened through `showAdaptiveSheet` (bottom sheet on compact, dialog with max width 560 elsewhere).
  - Header, amount, date, mode, reference, the one live summary banner, per-loan share rows (`combined_share_<id>`), "Use suggested split", note, attachments and the Save button "Record ₹X across N loans".
  - On save, a snackbar with a "Share receipt" action that sends `combinedReceiptText` (WhatsApp, falling back to SMS, as `ReceiptSharePanel` does).
- `lib/features/dashboard/application/pay_all_loans.dart`: `payAllPlacements(all, shown:)` puts one "Pay all N loans" per borrower, on the first open row of a borrower with open rows on 2 or more active loans.
- `lib/features/dashboard/presentation/widgets/due_row_card.dart`: optional `payAllCount` / `payAllOn` add an outlined "Pay all N loans" button (`pay_all_loans_<borrowerId>`, 48dp) under the row's actions.
- `lib/features/dashboard/presentation/widgets/due_today_list.dart`, `lib/features/calendar/presentation/widgets/day_agenda.dart`: wire the placements in. The calendar offers it only from today back to the 30-day backdate limit, and opens on that day.
- `lib/features/borrowers/presentation/widgets/borrower_profile_view.dart`: "Record combined payment" (`combined_payment_button`) in the action row, for owners and collectors, when the borrower has 2 or more active loans.
- `test/features/payments/combined_payment_sheet_test.dart`: 32 widget tests.
  - At 400 and 1024 width × 1.0 and 1.3 text scale: exact, short, extra, share above max, manual edit with "Use suggested split", and collector save.
  - Profile button shown / hidden (single loan, second loan rolled over).
  - Dashboard "Pay all" for 3 loans and not for a single loan.

Key decisions:
- `FormGate.immediate()`: Save is disabled while any error applies, so every error shows at once. Per-share errors go on their field. Amount errors go in the banner area under the summary banner. The split errors ("to assign" / "exceed") are what the summary banner already says, so they are not repeated.
- The repository refuses fewer than 2 positive shares, so the sheet adds the same rule to its error list ("Only one loan has a share. Use Record payment on that loan instead.") and blocks Save, rather than failing on save.
- Re-suggesting runs in the change handlers (amount, date, "Use suggested split"), never during build, so the share controllers are never changed mid-build.
  - The date handler reads the provider for the new date synchronously: the views are cached, so the projection is synchronous.
  - An amount the user has not typed follows Σ due now when the date changes.
- The validation context (the loans list) is frozen through `FormGate` while saving, as Record Payment does.
- "Pay all" is placed on the borrower's first open row instead of a group header, so the list structure and the existing row keys stay as they were.
- Share rows stack the share field under the loan text (not side by side as in Stitch), so the field and its error survive 400dp at 1.3×.

Known limitations:
- The default mode is UPI, matching single Record Payment; Stitch C1 shows Cash.
- The combined flow has no full-page receipt panel. The receipt is shared from the snackbar action only.
- Suite: 3,031 passed (2,999 + 32 new). `flutter analyze` clean.

**Module Lead — Sprint 4 Review (attempt 1):**
Date: 2026-12-16

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- No blocking issues.
- **Interfaces:** the sheet → `PaymentActions.recordCombined` → `RecordCombinedPaymentCommand` → `recordCombinedPayment` chain matches. Task 9 replays Task 8's exact tx and activity maps (13 rules tests).
- **Eligibility:** `combinedEligible` is `status == active`, which excludes closed, rolled-over and cancelled loans, consistent with the repository refusals.
- **Batch ordering:**
  - Task 8 notes that `ChunkedBatch.commit` runs `Future.wait` over every batch, so later batches do not wait for batch 1. This contradicts the Section 2 assumption.
  - It was checked against memory "Firestore batch ordering": the spill batches only flip `contractActive` on existing installments and txs. Their rules (`onlyChanged(['contractActive'])` + bool) have no `get`/`getAfter` on the contract, so the batches are independent and safe. Single `recordPayment` relies on the same pattern.
  - **Live smoke test still required.**
- **Validation:**
  - Client: `validateCombinedSplit` through `FormGate`, plus a single-positive-share block.
  - Repository: re-checks every part against the live snapshot; nothing is written on failure.
  - Rules: the type is in `anyMemberTypes`, `actorUid` must match, and `groupId` must be a string ≤ 64.
- **Layering:** no presentation file imports `cloud_firestore`.
- **Quality:** `flutter analyze` is clean. The full suite passes (3,031) and the rules suite passes (1,104).
- **Decision for the user:** a combined payment needs at least 2 loans with a positive share; with only one, the sheet points to Record Payment.
- **Known limitation:** the combined activity entry has no `contractId`, so it appears in the borrower and company feeds but not in a single loan's activity list. Each loan still shows its own payment tx and timeline entry.
- **Deploy pending:** the rules are not deployed and need the user's approval before a build with the sheet syncs.

**Tester — Sprint 4 Results (attempt 1):**

New tester files: `test/features/payments/combined_payment_tester_s4_test.dart` (7 tests) and `test/features/payments/combined_payment_tester_s4_sheet_test.dart` (4 widget tests). I also re-ran the team's tests: domain + write + sheet (71), the payments, dashboard and activity folders (434), and rules `combined_payment.test.js` + `sprint9b_activity.test.js` (59, emulator). `flutter analyze` is clean.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Write: amount = Σ caps (₹60,000 over 3 upfront loans) | edge | Validation is clean, all 3 close, every tx/installment flips to `contractActive:false`, 1 activity `['money','loans']` of 6,000,000 paise. One paisa over Σ caps gives an amount error. | As expected | pass |
| 2 | Write: paise share ₹12,345.67 (partial) + a closing share | edge | Exact paise on the tx, the increment and the activity total. Only the closing loan closes and flips. | As expected | pass |
| 3 | Write: interest payoff ₹10,192 + upfront payoff in one payment | edge | The cap equals the payoff on paidOn. Both close. Interest + principal on the interest part = 1,019,200 paise. The upfront part has no split. | As expected | pass |
| 4 | Promises judged per loan from the combined txs | happy | A ₹5,000 promise on c2 with a ₹5,000 share is kept. A ₹5,000 promise on c1 with a ₹4,000 share stays open, with ₹4,000 collected (c2's share is not counted). | As expected | pass |
| 5 | Reverse the part that closed its loan | edge | Only c2 reopens (total 0, active, ₹20,000 due). The c1 part and its `groupId` stay. The combined activity stays, plus exactly 1 reversal entry. | As expected | pass |
| 6 | One share 1 paisa over its cap | failure | `ValidationFailure(combinedShare.c2)`. No batch and no activity. | As expected | pass |
| 7 | `combinedLoanDueFor` on a back date | edge | Due now ₹10,000 on 31 Oct, ₹20,000 on 7 Nov. Oldest due is 31 Oct. | As expected | pass |
| 8 | Sheet: change the date to 31 Oct, then back to today, @400×1.3 and @1024×1.0 | edge | The subtitle shows "₹5,000 due now", amount 5,000, only c2's share is set, and Save is blocked by the single-loan hint. Back on today: 22,000 / 10,000 / 10,000 / 2,000. No overflow. | As expected | pass |
| 9 | Sheet: a typed amount survives a date change, @400×1.3 and @1024×1.0 | edge | The amount stays 12,000, the shares follow the new dues (c2 5,000), and Save is blocked while ₹7,000 is unassigned. | As expected | pass |
| 10 | Team suites (domain, write, sheet, payments, dashboard, activity) + rules (owner/collector/non-member, groupId shape, categories) | happy/failure | All pass | 434 Flutter + 59 rules passed | pass |

**Bugs Found:** none.

**Observations (not bugs):**
- When a short amount reaches only the oldest loan, the suggested split leaves one positive share, so Save is blocked with "Use Record payment". This follows the documented decision, but the user has to edit the split or switch flows.
- `ChunkedBatch` sends the spill batches without waiting for batch 1 (as the Module Lead noted). The flips are independent, but a live smoke test is still needed.

**Sprint Test Summary:** 13 passed, 0 failed (11 new tester tests + 2 re-run team suites).

**Orchestrator — Sprint 4 live smoke test (2026-12-17):**
- Rules deployed to microfinance-loan-mgr with user approval.
- Emulator, Kani & Co, QA Test Borrower, owner: combined payment of ₹1,112 = Loan #06 ₹612 (the due amount) + Loan #04 ₹500 (advance, assigned by hand after the "to assign" banner).
- Server read-back:
  - 2 payment txs with the same groupId (2d012fa9...).
  - 1 `combinedPaymentRecorded` activity: categories [money], amountPaise 111200, 2 parts.
  - Per-part interest/principal split: #06 612/0; #04 147/353.
  - Collected on the profile went from ₹400 to ₹1,512.
- Not exercised live: a part that closes a loan, which is the path with later batches sent without waiting for the main save.

**Orchestrator — Sprint 4 live closing test (2026-12-17, user approved):**
- ₹9,547 = Loan #04 ₹9,447 (its payoff) + Loan #06 ₹100.
- Server read-back:
  - Loan #04 contract: status closed, closedAt set, totalPaidPaise 1034700.
  - All 4 Loan #04 txs show contractActive:false, and their updateTime equals the batch-1 commit time, so the later batches landed without error.
  - The activity has categories [money, loans] and part #04 closes:true. Loan #06 totalPaidPaise is 71200.
  - Profile: Active 2, Closed 1.
  - Interest loans have no installment docs, so no installment flips applied.
- Minor UI findings:
  - (a) The earlier "Share receipt" snackbar stays until dismissed, so the new "Recorded ₹9,547" snackbar queues behind the stale "₹1,112" one.
  - (b) With a ₹0 amount the banner shows the green "Split matches" beside the "Amount must be more than ₹0" error.

**Orchestrator — Sprint 4 minor fixes (user chose "Fix both"):**
- `combined_payment_sheet.dart`:
  - the receipt snackbar now sets `persist: false` with `combinedSnackbarDuration` (8 s), and calls `removeCurrentSnackBar()` before showing, so a new save never queues behind an old receipt;
  - the summary banner is hidden when the amount is ₹0 and nothing is over-assigned or short.
- Single Record Payment snackbars have no action, so they already time out; no change there.
- Tests: 2 new cases × 2 widths in `combined_payment_sheet_test.dart`. Both fail with the fix removed and pass with it.
- Full suite: 3,046 passed. `flutter analyze` is clean.
- Sprint 4 approved by the user after the live smoke and closing tests.

---

## 5. Final Review & Full Regression
> Filled by: Module Lead (combined review) + Tester (full feature regression)

**Module Lead — Combined Review:**
Date: 2026-12-17
Sprints reviewed: 4
Sprints skipped: none

**Cross-Sprint Integration Checklist:**
- [x] Interfaces between dependent sprints match as designed
- [x] Non-functional requirements (security/error handling/performance) hold across the full feature
- [x] No gaps left by skipped sprints, or gaps are explicitly acceptable

**Findings:**
- **Sprint 3 → Sprint 4:**
  - The sheet and `recordCombinedPayment` both consume `combinedLoanDueFor` / `suggestCombinedSplit` / `validateCombinedSplit` unchanged. Field ids (`combinedShare.<id>`, `combinedSplit`) match between the domain, the repository failures and the sheet errors.
  - Verified live: a share split, an advance and a closing payment.
- **Sprint 1 → Sprint 4:** a tenure loan's enlarged last instalment is an ordinary installment doc, so `combinedLoanDueFor` (from the projection) sees its true dueNow and cap. No special case is needed.
- **Sprint 2 → Sprint 4:** the combined receipt goes to the primary number (`phoneE164`), as single receipts do. Extra numbers stay a Call/WhatsApp choice, not a receipt target.
- **NFR security:**
  - Rules deployed and replayed for owner, collector and non-member.
  - The repository re-validates every part against the live snapshot.
  - `otherPhones` validated in rules (deployed in Sprint 2).
- **NFR error handling:** `FormGate` on every new form. `ValidationFailure` keeps sheet values. Offline gives "Saved · will sync".
- **Deviation from the NFR text:**
  - Closing flips are committed alongside batch 1 (`Future.wait`), not sequenced after it.
  - Accepted: the flip rules have no dependency on batch 1 docs (`onlyChanged(['contractActive'])`). It was proven live on 17 Dec, where all Loan #04 txs flipped at the batch-1 commit time.
- **Known limitations (accepted):**
  - The combined activity entry has no `contractId`, so it is not listed in a single loan's activity tab; each loan still shows its payment.
  - A single-share combined payment is redirected to Record Payment (user decision).

**Tester — Full Feature Regression:**
Date: 2026-12-17

Runs:
- `flutter analyze`: clean (also after the tester files below).
- Full `flutter test`: **3,046 passed, 0 failed** before the tester additions; **3,055 passed, 0 failed** after them (+9 tests).
- Rules: port 8080 was held by an already running Firestore emulator (java PID 61004, not started by me, left running), so `npm test` (the `emulators:exec` wrapper) could not start. I ran `npx vitest run` directly against it, as the Sprint 4 tester did.
  - Run 1: 1,068 passed, 26 skipped, 0 assertion failures. The 2 Storage files (`sprint10_storage.test.js`, `tester_s10c.test.js`, 26 tests) could not reach a Storage emulator on 9199 (ECONNREFUSED), and a vitest worker exited as a result.
  - Run 2 (re-run once, as instructed): 1,078 passed, 26 skipped (the same 2 Storage files), 0 failures, no worker crash.
  - A separate attempt with a Storage-only emulator failed, because the Storage rules need the Firestore emulator in the same hub ("Cannot determine host and port of firestore").
  - So every Firestore rules test passed, including `borrower_other_phones.test.js` (33), `combined_payment.test.js` (13) and `sprint9b_activity.test.js`. The 26 Storage tests are **not run** in this environment. `storage.rules` is not changed by this feature.

Tester-added files (gaps with no prior coverage):
- `test/domain/ledger/tester/regression_tenure_downstream_test.dart` (4): a tenure-7 loan through projection, overdue, auto-extension, settlement and combined-payment due/cap.
- `test/features/payments/combined_payment_tester_regression_test.dart` (3): an offline combined payment queues one batch with client uuid ids; calendar "Pay all 3 loans" today (opens the sheet) and not on a future day, at 400 and 1024.
- `test/features/borrowers/other_phones_collector_regression_test.dart` (2): a collector sees the extra numbers and can pick one to call, but has no edit menu, at 400 and 1024.

| # | Test Case (acceptance criterion → evidence) | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Phones **Add**: up to 3 labelled extras, none OK, primary required → `borrower_other_phones_ui_test.dart`, `borrower_other_phones_repository_test.dart`, `borrower_phone_json_test.dart` | happy/edge | 0–3 saved, no 4th row, field omitted when none | As expected | pass |
| 2 | Phones **Validation**: invalid, same as primary, duplicate, label 31 → `other_phones_validator_test.dart`, UI test, repository test | validation/failure | Field error, Save blocked, `ValidationFailure` with nothing written | As expected | pass |
| 3 | Phones **Edit**: edit/remove/clear, one `borrowerEdited` with "Other numbers" → repository test (edit group), UI edit test | happy/edge | One activity entry; clear writes `FieldValue.delete()`; unchanged list writes no change | As expected | pass |
| 4 | Phones **Display**: `+91 99001 12244 · Shop`, tabular → UI profile test | happy | Formatted, tabular figures | As expected | pass |
| 5 | Phones **Call/WhatsApp picker** at profile, dashboard, overdue; none → direct → UI test, `other_phones_call_sites_test.dart` | happy/edge | Picker with extras; immediate dial without | As expected at 400/1024 | pass |
| 6 | Phones **Primary only elsewhere** → Sprint 2 grep (`otherPhones` absent from reminders/reports/receipts/contract); combined receipt uses `borrower.phoneE164` (`combined_payment_sheet.dart` L269) | integration | Primary only | As expected (code inspection + grep) | pass |
| 7 | Phones **Permissions**: collector reads but cannot edit; rules ≤ 3 and shape → `borrower_other_phones.test.js` (33) + new collector widget test | auth | Collector sees extras, no edit; rules deny collector writes, 4 entries, bad shapes | As expected | pass |
| 8 | Combined **Offered** (≥ 2 active loans; profile, dashboard, calendar; owner + collector) → `combined_payment_sheet_test.dart` (profile shown/hidden, dashboard Pay all, collector save) + new calendar test | happy/edge | Shown with ≥ 2, hidden with 1 or rolled over; calendar only on payable days | As expected | pass |
| 9 | Combined **Sheet** rows (due now raw, editable share; total/date/mode/ref/note/attachments once) → sheet test, tester S4 sheet test (date change) | happy | Due now per loan, one set of shared fields | As expected | pass |
| 10 | Combined **Even split** → `combined_payment_test.dart` exact, sheet exact test | happy | Shares = due now, Save enabled | As expected | pass |
| 11 | Combined **Short** (oldest first, editable, Save only when Σ = total) → domain short tests, edge test, sheet short test | edge | Banner, suggestion, gated Save | As expected | pass |
| 12 | Combined **Extra** (assign advance; share ≤ cap; total ≤ Σ caps) → domain extra/cap tests, sheet extra + above-max tests, tester S4 T1 | edge/failure | "to assign" blocks Save; cap errors | As expected | pass |
| 13 | Combined **Zero shares** → write test "a zero share is ignored", domain "all shares zero" | edge | No payment for ₹0; ≥ 1 share required (single share → Record Payment, user decision) | As expected | pass |
| 14 | Combined **Write** (one batch: N payments same date/mode/ref, increments, closes, one activity) → `combined_payment_write_test.dart`, tester S4 T1/T2, `combined_payment.test.js`; live smoke + closing tests (Section 4) | integration | Matches single-payment shape + `groupId`; 1 activity | As expected | pass |
| 15 | Combined **Offline** + idempotent retry → new offline test | integration | `queued`, one primary batch, every tx and the activity on a client uuid v4 path (`set`), 2 payments only | As expected | pass |
| 16 | Combined **Interest loans** split as a single payment → write test interest group, tester S4 T3; live smoke split 147/353 | integration | Same split as Record Payment; payoff cap | As expected | pass |
| 17 | Combined **Reversal** per part → write test "each part reverses on its own", tester S4 T5 | integration | Only that loan reopens | As expected | pass |
| 18 | Combined **Receipt** lists each loan → `combinedReceiptText` tests, sheet exact test (Share receipt) | happy | One message, each loan + total | As expected | pass |
| 19 | Combined **Promises** per loan → tester S4 T4 | integration | Kept/open judged from each loan's own share | As expected | pass |
| 20 | Tenure **Field** blank = today → `tenure_test.dart`, `tenure_repository_test.dart`, `tenure_create_screen_test.dart` | happy | ⌈s/i⌉ rows, smaller remainder last | As expected | pass |
| 21 | Tenure **Larger last instalment** (₹1,50,000/₹20,000/7 → 6 × ₹20,000 + ₹30,000, ₹1,35,000 disbursed) → same files | happy | Exact rows and net disbursed | As expected | pass |
| 22 | Tenure **Validation** 1..min(⌈s/i⌉, 366) → `tenure_test.dart`, `tenure_tester_sprint1_test.dart` | validation/failure | 0, 9, > 366 rejected; Save blocked; nothing written | As expected | pass |
| 23 | Tenure **Preview** → create screen test (preview + footer breakdown) | happy | Larger last row shown before save | As expected | pass |
| 24 | Tenure **Downstream** → new `regression_tenure_downstream_test.dart` (projection, overdue, auto-extension, settlement, combined due/cap); reschedule, promises, timeline, reports, rollover and reliability read the stored installment docs unchanged (Section 2; no tenure-specific code path) | integration | Behaves like any upfront loan | As expected | pass |
| 25 | Tenure **Stored** `baseInstallmentCount` = tenure → `tenure_repository_test.dart` | happy | 7 | 7 | pass |
| 26 | Tenure **Other forms** unchanged → `tenure_create_screen_test.dart` (no onboarding field), `tenure => null` on onboarding/rollover | edge | Unchanged | As expected | pass |
| 27 | **Money and display** (paise, IST, tabular, tokens, 400/1024 × 1.3) → every sprint widget test runs 400/1024 × 1.0/1.3 with `takeException` null; tabular asserted on phone lines | happy | No overflow; tabular figures | As expected | pass |
| 28 | **Quality** (analyze clean, all tests pass, new unit/widget/rules tests) | happy | Clean; all pass | analyze clean; 3,055 Flutter + 1,078 rules passed; 26 Storage rules tests not runnable here (environment) | pass |
| 29 | Auth: non-member, foreign `actorUid`, wrong category, bad `groupId` on the combined batch → `combined_payment.test.js` | auth | Denied | Denied | pass |
| 30 | Integration Sprint 1 → 4: a tenure loan's ₹30,000 last row feeds combined due now/cap (₹50,000 on 12 Dec with 5 Dec overdue) | integration | Due now ₹50,000, cap ₹50,000, oldest 5 Dec | As expected | pass |
| 31 | Error handling: stale share / rolled-over / cancelled / other borrower's loan → write test refusals group, tester S4 T6 | failure | `ValidationFailure` naming the loan, nothing written | As expected | pass |

**Bugs Found:**
None.

**Observations (not bugs):**
- The 26 Storage rules tests could not run because an external emulator held port 8080 without Storage. They should be run once with `cd firebase && npm test` after that emulator is stopped. This feature does not touch `storage.rules`.
- The combined sheet test checks the receipt text and `wa.me` host, but not the target number. That the receipt goes to the primary number rests on code inspection (`borrower.phoneE164`).

**Test Summary:**
- Total tests: 31 regression rows (backed by 3,055 Flutter tests and 1,078 Firestore rules tests)
- Passed: 31
- Failed: 0
- Acceptance criteria coverage: 28 of 28 criteria tested


---

## 6. Project Update
> Filled by: Business Analyst (final pass)

**Delivery Summary:**
All 4 sprints passed, none skipped, and the user checked each one.
- **Fixed tenure for upfront loans:**
  - The New loan form has an optional "Number of instalments" field. Fill it in and the loan runs for exactly that many instalments, with the leftover added to the last one (₹1,50,000 at ₹20,000 over 7 weeks gives six of ₹20,000 and a last one of ₹30,000).
  - Leave it blank and the schedule is built as before. The preview and the footer show the breakdown before saving (for example "6 × ₹20,000 + last ₹30,000").
  - A tenure that would leave the last instalment at ₹0 or less is blocked.
- **Extra phone numbers:**
  - Owners can add up to 3 extra numbers to a borrower, each with an optional label such as "Shop" or "Spouse". They are validated like the main number and shown on the profile.
  - Every change is logged in the activity feed.
  - Wherever Call or WhatsApp is offered (profile, dashboard, calendar, overdue), the user picks which number to use. A borrower with no extra numbers is still called straight away.
  - Reminders, receipts and reports still use the main number only.
- **Combined payment:**
  - When a borrower pays several loans in one visit, owners and collectors record it once. The entry points are "Record combined payment" on the borrower profile and "Pay all N loans" on the dashboard and calendar due rows.
  - The sheet suggests a split:
    - **Exact amount:** each loan gets its own amount due.
    - **Short amount:** the oldest dues are filled first.
    - **Extra amount:** the user chooses which loans take it as an advance.
  - Each loan gets an ordinary payment of its own, so balances, closing, reversal, promises, reports and interest splits work exactly as with single payments. One activity entry covers the whole action, and one receipt message lists every loan.
- The Firestore rules for both new features are deployed to the live project, with the user's approval. On the emulator against the live project, the user checked a split payment with an advance, and then a combined payment that closed a loan.

**Acceptance Criteria Status:**

*Extra phone numbers*
- [x] **Add.** An optional "Other numbers" section on the borrower form (add and edit), with up to 3 numbers, each with a label of up to 30 characters. Saving with none works, and the primary number stays required.
- [x] **Validation.** +91 E.164, typed or picked from contacts. An invalid number blocks Save (`FormGate`), and a number equal to the primary or to another extra is rejected.
- [x] **Edit.** Numbers can be edited and removed, and the edit writes one `borrowerEdited` entry with an "Other numbers" change.
- [x] **Display.** The profile shows the numbers and labels, formatted `+91 98450 12890`.
- [x] **Call and WhatsApp picker.** A picker appears when a borrower has extra numbers, and the main number is used straight away when there are none (profile, dashboard, calendar, overdue).
- [x] **Primary only elsewhere.** Reminders, reports, receipts and the loan's stored phone use the primary number.
- [x] **Permissions.** Collectors can see the numbers but not edit them. The rules allow at most 3 numbers and reject invalid shapes.

*Combined payment across loans*
- [x] **Offered.** "Record combined payment" is offered to owners and collectors for a borrower with 2 or more active loans, from the profile and from the dashboard and calendar due rows.
- [x] **Sheet.** Each loan's raw amount due now has an editable share, and the total, date, mode, reference, note and attachments are entered once.
- [x] **Even split.** When the total equals the amount due, each loan defaults to its own due and Save is enabled.
- [x] **Short.** The sheet flags the shortfall and suggests filling the oldest dues first. Every share is editable, and Save is enabled only when the shares add up to the total.
- [x] **Extra.** The user assigns the extra as an advance. A share may not exceed its loan's outstanding balance, and a total above the combined outstanding is blocked.
- [x] **Zero shares.** A loan with a ₹0 share gets no payment, and at least one share is required. A combined payment with only one positive share is sent to Record Payment (user decision).
- [x] **Write.** One offline-queuable batch holds one payment per loan, in the same shape as a single payment (plus a shared `groupId`), each loan's increment and close, and exactly one `combinedPaymentRecorded` activity entry.
- [x] **Offline.** The write queues offline, and client-generated IDs make a retry idempotent.
- [x] **Interest loans.** Each interest share is split into interest and principal exactly as a single payment would be.
- [x] **Reversal.** Each part shows on its own loan and can be reversed on its own.
- [x] **Receipt.** One combined receipt message lists each loan and the amount applied.
- [x] **Promises.** A loan's open promise is kept or broken from that loan's own share.

*Optional tenure for upfront-interest loans*
- [x] **Field.** An optional "Number of instalments" field; when it is blank the schedule is unchanged from today.
- [x] **Larger last instalment.** With tenure N, there are N rows and the last is sanctioned − instalment × (N − 1). ₹1,50,000 / ₹20,000 / 7 gives 6 × ₹20,000 + ₹30,000, with ₹1,35,000 disbursed.
- [x] **Validation.** Tenure must be from 1 to min(⌈sanctioned ÷ instalment⌉, 366). Anything outside that shows a field error and blocks Save.
- [x] **Preview.** The preview and the footer show the larger last instalment before saving.
- [x] **Downstream.** A tenure loan behaves like any upfront loan everywhere.
- [x] **Stored.** `baseInstallmentCount` equals the tenure.
- [x] **Other forms.** Onboarding and rollover are unchanged; tenure is offered on the New loan form only.

*Cross-cutting*
- [x] **Money and display.** Money is in paise, dates are IST, numbers use tabular figures and layouts use tokens. Layouts survive 400 and 1024 widths at 1.3× text.
- [x] **Quality.** `flutter analyze` is clean and the Flutter suite passes (3,055 tests), with new unit, widget and rules tests. 1,078 Firestore rules tests pass. The 26 Storage rules tests were not run in the final regression (see What to Watch).

**Deviations from Original Requirements:**
- **One-share combined payment:** a combined payment needs at least 2 loans with a positive share. With only one, the sheet points the user to Record Payment (user decision).
- **Closing a loan in a combined payment:** the updates that mark a closed loan's older records as inactive are sent at the same time as the main save, not after it as the design assumed. This is accepted: those updates do not depend on the main save, and the live closing test on 17 Dec landed them cleanly.
- **Rolled-over loans:** they are left out of the combined payment. A late payment on one still goes through single Record Payment.
- **Receipt:** the combined receipt is shared from the snackbar's "Share receipt" action. There is no full-page receipt panel. The default mode is UPI, matching single Record Payment (the Stitch mock-up shows Cash).
- **Two minor UI fixes made after the live test (user chose "Fix both"):**
  - the receipt snackbar no longer stays open or queues behind an older one;
  - the green "Split matches" banner no longer shows at a ₹0 amount.
- No sprint was skipped.

**What to Watch:**
- **Storage rules tests not run.** The 26 Storage rules tests were not run in the final regression, because an external emulator held port 8080 (a port conflict). `storage.rules` is unchanged by this feature. Run `cd firebase && npm test` once that emulator is stopped.
- **Loan activity tab.** The combined activity entry does not appear in a single loan's activity tab, only in the borrower and company feeds. Each loan still shows its own payment and timeline entry.
- **Test data in the live project.** QA Test Borrower on Kani & Co now holds 2 test combined payments and a closed Loan #04 (and the 2 test extra numbers from Sprint 2). Reverse or clean these up if that company is used for real figures.
- **Archived borrowers.** Their extra numbers are not offered on overdue cards; the main number still works.
- **Short payments.** When a short amount covers only the oldest loan, the suggested split leaves one share, so the user is pointed to Record Payment.
- **Phase 2.** Vault and XIRR (Phase 2) can read the per-loan dated payments unchanged.
- **Not committed.** The work is not committed yet.

---

**Post-run live check of the minor fixes (2026-12-17, user approved):**
- ₹0 with nothing due: no "Split matches" banner, only the amount error (confirmed on the emulator).
- The receipt snackbar was present at about 2 s and gone by about 11 s, so it now times out (confirmed).
- Instant replacement by a second save was not shown live: the saves were about 8.4 s apart and both for ₹100. It is covered by the widget test, which fails without the fix.
- QA Test Borrower test data on 17 Dec: combined payments of ₹1,112, ₹9,547, ₹200, ₹100 and ₹100; Loan #04 closed.
