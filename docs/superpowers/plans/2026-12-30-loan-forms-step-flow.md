# Loan forms as a step flow: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn New loan, Existing loan (onboard) and Rollover into guided step-by-step pages behind one "Add loan" entry, and restyle the loan Timeline, with no change to any ledger write.

**Architecture:**
- A shared `StepFlow` widget in `core/widgets/` owns the progress, Back / Next, page skipping, the Review "Edit" round-trip, system back and the optional expanded side pane. It is driven by a list of `StepFlowPage`s and the screen's existing single error list.
- The three screens keep their state, `FormGate`, `_errors` and `_submit` exactly as today; only their `ListView` body becomes `StepFlow(pages: …)`.
- The Timeline is a pure presentation restyle of `LoanTimelineView`.

**Tech Stack:** Flutter, Riverpod (code-gen), go_router 17.5.0, flutter_test with fake_cloud_firestore.

**Spec:** `docs/superpowers/specs/2026-12-30-loan-forms-step-flow-design.md` (approved by the owner on 2026-12-30), and the Stitch screens listed there.

**Branch:** `feature/loan-step-flow` from `main`.

## Global Constraints

- Tokens only (`AppColors` / `AppSpacing` / `AppRadii` / `AppTextStyles` / `AppSizes`); never a raw hex, size, radius or padding. Add a token if one is missing.
- One navy fill per screen: the footer primary (Next / Create & disburse ₹… / Onboard loan / Confirm rollover). Selected choices use `primarySubtle` + a `borderFocus` border, never a navy fill.
- Touch targets ≥ 48dp; inputs 56 tall; every number via `MoneyText` / `*Tabular` styles; sentence case; the layout survives text scale 1.3×.
- `FormGate` stays the single error source; validation stays frozen while saving. No change to repositories, drafts, `WriteBatch`es, activity entries or account stamping.
- Owner only, as today (collectors are bounced by the existing `_leave`).
- Keep existing widget keys (`create_contract_submit`, `rollover_confirm`, `outflow_line`, `rollover_outflow`, `onboard_preview_pane`, field keys) so tests and the emulator driving stay valid.
- One public widget per file in `presentation/widgets/`; `flutter analyze` clean; commit only when the owner asks.

## Review Focus

1. **Text scale 1.3× on a 360-wide phone:** the footer (outflow line + Back + primary with "Create & disburse ₹1,00,000") must not overflow. The primary label wraps or shrinks; Back stays ≥ 48. Test in Task 1.
2. **System / app-bar back on page n > 1:** returns to the previous shown page and never leaves the form. On page 1 it leaves. Test in Task 1 (`PopScope`).
3. **Save in flight:** while `gate.saving`, Back, Edit and page changes are disabled and inputs stay frozen. A failed save stays on Review with the error line. Test in Task 3.
4. **A preset borrower id that no longer resolves** (deleted / other company): the Borrower page is shown instead of skipped, with "Choose a borrower." Test in Task 3.
5. **Switching Upfront ↔ Interest after typing:** both drafts keep their values. Review and Save use only the selected kind; errors of the unselected kind never block Next. Test in Task 3.

---

### Task 1: `StepFlow` + `ChoiceCard` (shared widgets)

**Files:**
- Create: `lib/core/widgets/step_flow.dart` (`StepFlowPage`, `StepFlow`)
- Create: `lib/core/widgets/choice_card.dart`
- Modify: `lib/core/theme/app_theme.dart` (only if a token is missing, e.g. `AppSizes.progressBarHeight = 4`, `AppSizes.choiceCardMinHeight = 96`)
- Test: `test/core/widgets/step_flow_test.dart`, `test/core/widgets/choice_card_test.dart`
- Test helper: `test/helpers/step_flow_driver.dart`

**Interfaces (produces):**
```dart
@immutable
class StepFlowPage {
  const StepFlowPage({
    required this.id,            // 'kind', 'borrower', 'amount', 'schedule', 'details', …
    required this.title,         // headlineLg page heading
    this.subtitle,
    required this.builder,       // WidgetBuilder for the page body
    this.fields = const <String>{},  // FormGate field ids shown on this page
    this.catchAll = false,       // receives errors whose field no page lists
    this.visible = true,         // false = skipped on this branch
    this.optional = false,       // shows "Skip" while [isEmpty] is true
    this.isEmpty,                // bool Function()? for optional pages
    this.footerLine,             // Widget? (outflow line) above the buttons
  });
}

class StepFlow extends StatefulWidget {
  const StepFlow({
    required this.flowKey,       // String, prefixes keys: '${flowKey}_page_$id'
    required this.pages,         // List<StepFlowPage>; the last visible page is Review
    required this.errors,        // List<FieldError>, the screen's _errors(...)
    required this.gate,          // FormGate
    required this.submitLabel,   // e.g. 'Create & disburse ₹45,000'
    required this.submitKey,     // keeps 'create_contract_submit' etc.
    required this.onSubmit,      // VoidCallback (the screen's _submit)
    this.submitError,            // String? shown on Review (the screen's _error)
    this.sidePane,               // WidgetBuilder? used only on expanded (Task 4)
    this.hideOnExpanded = const <String>{}, // page ids skipped when sidePane shows
    this.appBarTitle,            // String
    super.key,
  });
}
// StepFlowState public API (tests and Review "Edit" use it):
//   String get currentId; void goTo(String id, {bool returnToReview = false});
```
Keys: `step_flow_next`, `step_flow_back`, `step_flow_skip`, `step_flow_progress`, `step_flow_counter` ("Step n of N"), and the page `ValueKey('${flowKey}_page_$id')`.

`ChoiceCard({required String title, required String body, required IconData icon, required bool selected, required VoidCallback onTap, Key? key})`. It is a 96-min-height card: selected = `primarySubtle` fill + 2px `borderFocus` + check icon, with `Semantics(selected:, button: true)`.

Behaviour decided here:
- **Progress:** N counts only visible pages (minus `hideOnExpanded` when the side pane shows). The last page shows "Review" instead of "Step n of N".
- **Next:**
  - Always tappable. If any error whose field ∈ the page's `fields` (or any unlisted error on a `catchAll` page), it calls `gate.touch` for those fields, scrolls to the first via `gate.anchor`, and stays.
  - Otherwise it advances to the next visible page.
  - In `returnToReview` mode (entered via `goTo(id, returnToReview: true)`), it advances to the next page that now has an error, else jumps back to Review.
- **Review primary:** calls `onSubmit`. If the screen's `trySubmit` fails, `StepFlow` (via `didUpdateWidget` seeing `gate.submitted` with errors) jumps to the first failing page.
- **Back / system back:** `PopScope(canPop: index == 0)`. Back on page > 0 goes to the previous visible page. Everything is disabled while `gate.saving`.
- **Layout:**
  - The body is a `ListView` with `AppSizes.formMaxWidth` and the window margin.
  - The footer is white with a 1px top border: `footerLine`, then `Row[Back (secondary, flex 1), (Skip ghost), primary (flex 2)]`. On page 1 there is no Back.
  - At 1.3× the primary label is `FittedBox(scaleDown)`, max 2 lines.
- **Expanded + `sidePane`:** a 7/5 `Row` (flow | pane), as onboard does today.

- [ ] **Step 1: Write failing tests** in `step_flow_test.dart` with a 3-page fake flow (`a` fields {'x'}, `b` visible:false, `c` optional, then `review`):
  - `next skips invisible pages`: Next from `a` (no errors) shows `f_page_c`; counter reads 'Step 2 of 3'.
  - `next with a page error reveals it and stays`: errors `[FieldError('x','Enter x.')]` → tap Next → still `f_page_a`, `gate.isTouched('x')` true.
  - `errors of other pages never block`: error on field 'y' listed by `c` → Next from `a` advances.
  - `edit from review returns to review`: `goTo('a', returnToReview: true)` then Next → `f_page_review`.
  - `edit walks to a page that became invalid`: in return mode with a new error on `c` → Next from `a` lands on `c`.
  - `system back goes to the previous page; on page 1 it pops` (use `tester.binding.handlePopRoute()`).
  - `skip shows only while the optional page is empty`.
  - `saving disables back and next` (`gate.trySubmit([], freeze: 1)` then expect both `onPressed == null`).
  - `footer survives 1.3× at 360 wide` (no `tester.takeException()`; `submitLabel: 'Create & disburse ₹1,00,000'`).
  - `choice card selected state`: `ChoiceCard` exposes `isSelected` semantics and shows `Icons.check_circle`.
- [ ] **Step 2:** `flutter test test/core/widgets/step_flow_test.dart test/core/widgets/choice_card_test.dart`. Expected: FAIL (files missing).
- [ ] **Step 3:** Implement `step_flow.dart` and `choice_card.dart` as above.
- [ ] **Step 4:** Add `test/helpers/step_flow_driver.dart`:
  - `Future<void> goToStep(WidgetTester t, String flowKey, String id)`: taps `step_flow_next` until `${flowKey}_page_$id` shows; fails after 10 taps with the current page id in the message.
  - `Future<void> submitFlow(WidgetTester t, String flowKey, Key submitKey)`: goes to Review if every page passes, then taps `submitKey`. If a page blocks, it stops there so error-text assertions still work.
- [ ] **Step 5:** Run the tests: PASS. Run `flutter analyze`: clean.
- [ ] **Step 6:** Commit `StepFlow: shared step-by-step form shell`.

### Task 2: `LoanReviewCard`

**Files:** Create `lib/features/contracts/presentation/widgets/loan_review_card.dart`; Test `test/features/contracts/loan_review_card_test.dart`.

**Interfaces (produces):** `LoanReviewCard({required String title, required List<(String label, Widget value)> rows, VoidCallback? onEdit, Key? key})`.
- An `AppCard` with a `titleMd` title and a ghost "Edit" button (48dp, key `review_edit_<title lowercased>`, hidden when `onEdit == null`).
- Its rows are built from the existing `AmountRow` (`core/widgets/amount_row.dart`) where the value is money; otherwise a label/value `Row` with `labelMd` secondary on the left and `currencyItem`-tabular on the right. Values wrap at 1.3×.

- [ ] **Step 1:** Failing test: the title, an 'Edit' tap calling back, '—' for an empty value, and no overflow at 1.3× / 360 wide.
- [ ] **Step 2:** Run: FAIL. **Step 3:** Implement. **Step 4:** Run: PASS.
- [ ] **Step 5:** Commit `Loan review card for the step flows`.

### Task 3: New loan as a step flow (`CreateContractScreen`)

**Files:**
- Modify: `lib/features/contracts/presentation/screens/create_contract_screen.dart` (build → `StepFlow`; `_submit` / `_errors` / `_createInterest` unchanged)
- Create: `lib/features/contracts/presentation/widgets/loan_type_choice.dart` (page 1: two `ChoiceCard`s, "New loan" / "Existing loan", plus a `BorrowerCard`-style context line with "Change" when a borrower is known)
- Create: `lib/features/contracts/presentation/widgets/contract_kind_choice.dart` (Upfront / Interest loan `ChoiceCard`s with the copy from Stitch `8f3c18919a4347a2bb2a277c0d2291cf`)
- Delete (after Tasks 3–4 no longer use them): `loan_kind_toggle.dart`, `contract_kind_toggle.dart` if unreferenced
- Test: migrate `test/features/contracts/create_contract_screen_test.dart`, `s11c_create_interest_screen_test.dart`, `s11c_tester_create_test.dart`, `tenure_create_screen_test.dart`, `tenure_tester_sprint1_test.dart`, `loan_attachments_screen_test.dart`, `test/features/form_gate/loan_forms_gate_test.dart` (create cases), `test/features/borrowers/reliability_ui_test.dart` (create cases), `test/features/contracts/tester/s5_collector_guard_test.dart`, `test/responsive/sprint8_responsive_test.dart` (create cases), to drive pages with `goToStep` / `submitFlow`.

**Interfaces:** consumes Task 1 (`StepFlow`, `StepFlowPage`, `ChoiceCard`, the driver) and Task 2 (`LoanReviewCard`). `flowKey: 'new_loan'`.

**Pages** (ids, fields):

| id | title | body | fields | visible |
|---|---|---|---|---|
| `type` | Is this a new loan or one you already gave? | `LoanTypeChoice` (New selected) | — | always |
| `borrower` | Who is borrowing? | `BorrowerCard` + `ReliabilitySummaryCard` | {'borrower'} | `widget.borrowerId == null` **or** the preset borrower does not resolve |
| `kind` | How will interest be charged? | `ContractKindChoice` | — | always |
| `amount` | How much are you lending? | upfront: `LoanAmountFields` + `LoanSummaryCard` + `AccountPickerField`; interest: `InterestTermsFields` + `AccountPickerField` | sanctioned, upfrontInput, interestRateBps, principalPerPeriod, fee fields; `catchAll: true` | always |
| `schedule` | When will {first name} pay? | upfront: `LoanScheduleFields(showTenureField: true)`; interest: `InterestScheduleFields` | installmentAmount, installmentCount, preferredWeekday, preferredMonthDay, scheduleMonthDays, everyNWeeks, firstDueDate, disbursedOn | always |
| `details` | Anything else to note? | `LoanNameField`, guarantor, purpose chips, notes, `PendingAttachmentsField` | — | always; `optional`, `isEmpty` = all empty and no files |
| `review` | Check and create | hero (`currencyDisplay` net payout + repays line) + `LoanReviewCard`s Borrower / Loan / Schedule / Details, each `onEdit: goTo(<page>, returnToReview: true)` | — | always |

- Choosing "Existing loan" on `type`:
  - if the owner has typed nothing past page 1 (terms untouched, details empty), `pushReplacement(AppRoutes.onboardContract(borrowerId: _borrowerId))`;
  - otherwise show a dialog first: "Switch to Existing loan? / The amounts and dates you entered will be cleared.", with Cancel / Switch.
  - My call, replacing the spec's carry-across, because the two screens keep separate drafts. Record it in the spec's "Settled" list.
- `submitLabel`: upfront 'Create & disburse ${formatInr(draft.netDisbursed)}'; interest 'Create & disburse ${formatInr(interest.netDisbursed)}'. `footerLine` = today's outflow text (key `outflow_line`) on `amount`, `schedule` and `review`.

- [ ] **Step 1:** Write failing tests in `create_contract_screen_test.dart`:
  - `a new loan from a profile skips the borrower page`: `/contracts/new?borrowerId=b1` → page 1, Next → `new_loan_page_kind`; counter 'Step 2 of 6'.
  - `without a borrower id the borrower page shows and blocks`: Next from `borrower` shows 'Choose a borrower.'.
  - `a preset borrower that does not resolve shows the borrower page` (Review Focus 4).
  - `upfront → interest keeps both drafts` (Review Focus 5): type 50,000 on amount (upfront), Back, pick Interest, Next → the principal field is empty; Back, pick Upfront → 50,000 still there.
  - `review edit round-trip`: on Review tap `review_edit_loan`, change the amount, Next → back on Review with the new outflow.
  - `create writes the same contract as before`: fill → `submitFlow` → the Firestore contract doc equals today's expected fields (reuse the existing assertion helpers in `contract_test_support.dart`).
  - `save in flight disables back and edit; a failed save stays on review` (Review Focus 3): use the existing failing-repository override from `loan_forms_gate_test.dart`.
  - `switching to existing after typing asks first`.
  - At expanded width (1280): renders centred at `formMaxWidth`; no overflow at 1.3×.
- [ ] **Step 2:** Run: FAIL.
- [ ] **Step 3:** Implement the page list and widgets in `create_contract_screen.dart`.
- [ ] **Step 4:** Migrate the listed create tests: replace direct field access with `goToStep(t, 'new_loan', <id>)`, and replace taps on `create_contract_submit` with `submitFlow`. Keep every assertion's expected values.
- [ ] **Step 5:** `flutter test test/features/contracts test/features/form_gate test/features/borrowers test/responsive`: PASS. `flutter analyze`: clean.
- [ ] **Step 6:** Commit `New loan: step-by-step pages`.

### Task 4: Existing loan as a step flow (`OnboardContractScreen`)

**Files:**
- Modify: `lib/features/contracts/presentation/screens/onboard_contract_screen.dart`
- Test: migrate `onboard_contract_screen_test.dart`, `tester/s7c_onboard_screen_test.dart`, and the onboard cases in `loan_forms_gate_test.dart` / `sprint8_responsive_test.dart`

`flowKey: 'existing_loan'`. Pages:

| id | title | body | fields | visible |
|---|---|---|---|---|
| `type` | (as Task 3, Existing selected; choosing New mirrors the Task 3 dialog / `pushReplacement(newContract)`) | | — | always |
| `borrower` | as Task 3 | | {'borrower'} | as Task 3 |
| `original` | What was the original loan? | `LoanAmountFields` + `LoanSummaryCard` + "Disbursed on" `DateField` | sanctioned, upfrontInput, disbursedOn; `catchAll` | always |
| `schedule` | How was it being repaid? | `LoanScheduleFields(showSchedulePreview: false)` | installment*, preferred*, scheduleMonthDays, everyNWeeks, firstDueDate | always |
| `collected` | What has {first name} paid so far? | `PastPaymentsSection` (unchanged, incl. Fill from schedule / Replace dialog) | openingTotal, pastPayments, `pastPayments.<n>` (match by prefix) | always |
| `today` | As of today | `OnboardingPreview` | — | always; listed in `hideOnExpanded` |
| `details` | Anything else to note? | previous ref, name, guarantor, purpose, notes, attachments | previousRef | optional |
| `review` | Check and onboard | `LoanReviewCard`s Borrower / Original loan / Schedule / Collected so far / Details | — | always |

- `sidePane`: today's expanded preview pane (key `onboard_preview_pane`). `submitLabel` 'Onboard loan'.
- `StepFlowPage.fields` matching supports a trailing `.*` (`'pastPayments.*'`); add that to Task 1's matcher if it is not already there.

- [ ] **Step 1:** Failing tests:
  - `existing loan pages in order` (type → original → schedule → collected → today → details → review from a profile);
  - `expanded shows the side pane and skips the today page` (counter 'Step 5 of 6');
  - `a past payment error blocks the collected page`;
  - `fill from schedule still asks to replace`;
  - `onboard writes the same docs as before` (`submitFlow`, reuse `onboard_contract_repository_test` expectations).
- [ ] **Step 2:** Run: FAIL. **Step 3:** Implement. **Step 4:** Migrate the listed tests.
- [ ] **Step 5:** `flutter test test/features/contracts test/features/form_gate test/responsive`: PASS. Analyze clean.
- [ ] **Step 6:** Commit `Existing loan: step-by-step pages`.

### Task 5: Rollover as a step flow

**Files:** Modify `lib/features/rollover/presentation/screens/rollover_screen.dart`; migrate `test/features/rollover/rollover_screen_test.dart`, `test/features/rollover/tester/*`, and the rollover cases in `test/features/payments/record_payment_sheet_test.dart`.

`flowKey: 'rollover'`. Pages:

| id | title | body | fields |
|---|---|---|---|
| `old` | Loan {n} closes | `ClosingContractCard` + an info note "The ₹… outstanding is settled from the new loan." | — |
| `terms` | New loan amount | `LoanAmountFields(sanctionedLabel: 'New sanctioned amount')` + `RolloverSettlementCard` + `AccountPickerField` (only when `quote.netCash.isPositive`) | sanctioned, upfrontInput, the `_netField`; `catchAll` |
| `schedule` | When will {first name} pay? | `LoanScheduleFields` | schedule fields as Task 3 |
| `review` | Check and roll over | `LoanReviewCard`s Old loan closes / New loan / Schedule | — |

- `submitKey: rollover_confirm`, `submitLabel: 'Confirm rollover'`, `footerLine` = today's `rollover_outflow` text.
- Width stays `AppSizes.dialogMaxWidth` on every window (spec: stays a route).
- The negative-handover error shows on `terms` at once, as today (`netError` logic unchanged).

- [ ] **Step 1:** Failing tests:
  - `rollover pages and counter` ('Step 1 of 4' … 'Review');
  - `a negative handover blocks the terms page`;
  - `confirm writes the same settlement as before` (reuse the `rollover_repository_test` expectations through `submitFlow`).
- [ ] **Step 2:** Run: FAIL. **Step 3:** Implement. **Step 4:** Migrate the tests.
- [ ] **Step 5:** `flutter test test/features/rollover test/features/payments`: PASS. Analyze clean.
- [ ] **Step 6:** Commit `Rollover: step-by-step pages`.

### Task 6: One "Add loan" entry

**Files:**
- Modify: `lib/features/borrowers/presentation/widgets/borrower_profile_view.dart`
  - `ProfileCopy.newLoan` becomes 'Add loan';
  - remove the `borrower_existing_loan` overflow `BarAction` and `ProfileCopy.onboard` if unused.
- Modify: `lib/features/dashboard/presentation/screens/dashboard_screen.dart` (the L278 label becomes 'Add loan') and `home_screen.dart` (the L173 tooltip becomes 'Add loan').
- Modify: `docs/kani/design/functionality-inventory.md` (LO-01, LO-02 and LO-11 rows: a single "Add loan", with page 1 choosing new / existing) and `docs/kani/design/functionality-mind-map.md` (the matching nodes).
- Test: update the borrower-profile, dashboard and home tests that find 'New loan' / `borrower_existing_loan` (`grep -rln "borrower_existing_loan\|'New loan'" test`).

- [ ] **Step 1:** Failing tests:
  - `the profile shows one Add loan action and no Existing loan item`;
  - `the dashboard and rail say Add loan`;
  - `Add loan from a profile opens page 1 with the borrower`.
- [ ] **Step 2:** Run: FAIL. **Step 3:** Implement and update the docs. **Step 4:** Run the affected test folders: PASS.
- [ ] **Step 5:** Commit `One Add loan entry for new and existing loans`.

### Task 7: Timeline restyle

**Files:** Modify `lib/features/timeline/presentation/widgets/loan_timeline_view.dart` and `timeline_entry_tile.dart`; Create `lib/features/timeline/presentation/widgets/timeline_month_header.dart`; add `String timelineMonthLabel(CivilDate)` and `Money? timelineBalanceAfter(TimelineEntry)` next to the existing `timelineDayLabel` helpers (presentation layer, no domain change); Test `test/features/timeline/contract_timeline_test.dart`.

Decided here:
- Group `timeline.days` by month, newest first, with a `TimelineMonthHeader` ('December 2026', key `month_2026-12`).
- Each row:
  - a 12px status dot on a continuous 2px `border` rail drawn behind the rows (dot colour from the existing `timelineEntryStatus(kind).foreground`);
  - the day label as the row's secondary line, replacing the per-day headers, but keep the `day_<date>` key on the first row of each day so existing scroll-to-entry tests stay valid;
  - the title and the effect line as today;
  - right-aligned 'Bal ₹…' (key `bal_<entryId>`) only when `timelineBalanceAfter` is non-null: `BalanceChangeEffect.after`, `InterestSplitEffect.principalAfter`, `LoanTermsEffect.sanctioned`. It is null when `reversed` / `undone`.
- The rows sit in one `AppCard` per month (no per-day cards). The highlight, links, empty state and errors are unchanged.

- [ ] **Step 1:** Failing tests:
  - `entries are grouped under month headers`;
  - `balance shows only on balance-changing rows`;
  - `a reversed row shows no balance and keeps its tag`;
  - existing marker → entry scroll and link tests still pass;
  - no overflow at 1.3× on a phone.
- [ ] **Step 2:** Run: FAIL. **Step 3:** Implement. **Step 4:** Run `flutter test test/features/timeline`: PASS.
- [ ] **Step 5:** Commit `Loan timeline: month groups, rail and balances`.

### Task 8: Whole-branch verification

- [ ] `dart run build_runner build --delete-conflicting-outputs` (only if any provider changed), then restore CRLF-only noise (`git checkout` the vault `.g.dart` files and `firebase/test/fixtures/vault_maps.json` if `git diff --ignore-cr-at-eol` is empty).
- [ ] `flutter analyze`: no issues. Then run `flutter test`: all pass (baseline 3,991 + new).
- [ ] Emulator (Pixel 9 Pro):
  - build with `cd android && ./gradlew assembleDebug -q`, then `adb install -r`;
  - the owner unlocks the MPIN;
  - in **Test Company** only: create one upfront and one interest loan, onboard one existing loan, and roll over one loan;
  - check the counter, Back, system back, the Review edit, and the Timeline;
  - in S.P. Finance: view only.
- [ ] Update `docs/kani/design/stitch-v2-screens.md` with the ten new screen ids (rows "built").
- [ ] Commit `Docs: step-flow screens`. Open a PR only when the owner asks.
