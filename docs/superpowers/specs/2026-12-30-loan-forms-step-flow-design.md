# Loan forms as a step flow (Create loan, Onboard, Rollover) + Timeline restyle

Date: 2026-12-30 · Status: draft for owner approval

## Intent

New loan, Existing loan (onboard) and Rollover are each one long scrolling form with many fields. The owner finds them heavy to fill in. They want a guided flow where each answer decides what comes next: first "new or existing loan?", then "upfront or interest?", then only the fields for that choice, and so on. The loan Timeline gets a fresh look in the same pass. It is read-only, so it gets no steps.

Success: an owner can create, onboard or roll over a loan by answering a few small pages in order, and catch mistakes on the page where they happen and again on a final review page, before any money is recorded.

## Goals

- One shared step flow (`LoanStepFlow`) used by Create, Onboard and Rollover. It has:
  - a step list;
  - a progress indicator ("Step 2 of 6" + a thin bar);
  - Back / Next;
  - a final Review page with an "Edit" link per section.
- **Small groups per page** (owner's choice): related fields share a page, e.g. amount + upfront interest + the "Paid out / repays" summary. This is not one question per page.
- Branching: pages that do not apply are skipped, not shown disabled.
- Per-page validation: Next is disabled while that page has an error, and the error shows on that page. The final Save keeps today's `FormGate` freeze and submit behaviour.
- Design every page in Stitch (project `486838724538681405`, design system "Nordic Ledger v2") and get the owner's approval before any Flutter build.
- Timeline: restyled from the existing Stitch mock `05025e24e29f4421a251c9025b04beae`.
  - Keep the balance chart.
  - Group entries under month headers, with a vertical line joining the entry dots and the balance on the right of each row.
  - Keep the Reversed / Undone tags and the linked-entry jumps.

## Non-goals

- No new ledger behaviour. The writes, `WriteBatch`es, activity entries, account stamping and validation rules stay exactly as they are; only the screens around them change.
- No interest-loan onboarding or interest-loan rollover. Both are upfront-only today and stay so; their flows skip the "Upfront or interest?" page.
- No Timeline filters, search or other new Timeline features (would go beyond the redesign; owner's call later).
- No saving of half-filled drafts across app restarts or auto-lock (a known limit, unchanged).

## Anti-goals (a failure even if it works)

- More taps to get the same loan created than the owner will tolerate at the counter. Keep about 6–7 pages for a new loan, with the optional page skippable in one tap.
- An error that blocks Save but is not visible on the page the owner is on, i.e. a page that says "Next" is fine while the Review page then refuses. Every error must map to exactly one page.
- Losing typed values when going Back.

## Constraints (from CLAUDE.md)

- Owner only, as today (`currentRoleProvider`; collectors are bounced as now).
- Every form uses `FormGate`. One error list drives both display and the gate. Validation is frozen while the save is in flight.
- Tokens only: one navy fill per screen (the primary button: Next / Create & disburse / Confirm rollover); selected choices use `primarySubtle`. Inputs 56 tall, touch targets ≥ 48, tabular figures for every number. The layout must survive text scale 1.3×.
- Responsive:
  - Compact: full-screen page.
  - Medium and expanded: the flow is centred, max `AppSizes.formMaxWidth`.
  - Rollover on expanded: a dialog / side sheet, max 560, as today.
- Copy follows Stitch, minus the known mock errors (no "daily interest accruals", etc.). Build notes in `docs/kani/design/stitch-v2-screens.md` still apply, including LO-08 / LO-09 for the account and purpose page (not the mock's "Cash · Shop stock").

## Approaches considered

1. **One shared step flow reused by all three forms (picked).**
   - Each form supplies its own list of steps; the flow owns the progress, navigation, skipping and review.
   - Steps reuse today's field widgets: `LoanAmountFields`, `LoanSummaryCard`, `LoanScheduleFields`, `InterestTermsFields`, `InterestScheduleFields`, `PastPaymentsSection`, `OnboardingPreview`, `AccountPickerField`, `LoanNameField`, `BorrowerCard`, `RolloverSettlementCard`, `ClosingContractCard`.
   - Polish and fixes land everywhere at once.
2. **A separate step flow per screen.** Free to tune each, but three copies of the Back/Next/review logic that would drift apart.
3. **Keep one page with accordion sections (one open at a time).** Cheapest, but it is still the long form the owner wants gone.

The owner handed the "how" to me; option 1 is my call.

## Entry point: one "Add loan" (owner decision, 2026-12-30)

- Every place that starts a loan offers a single **Add loan** action:
  - the borrower profile's "New loan" and "Existing loan" buttons become one "Add loan" button;
  - the dashboard "New loan" button and the expanded rail FAB become "Add loan".
- "Add loan" always opens page 1, "New or existing loan?". New loan and Existing loan are two branches of **one** flow, not two screens that swap with `pushReplacement`.
  - Values already typed that both branches share (borrower, amount, upfront interest, schedule, details) carry across if the owner goes back and switches branch.
- Routing:
  - `/contracts/new` (optionally `?borrowerId=`) is the flow.
  - `/contracts/onboard` stays as an alias that opens the flow with "Existing loan" preselected (page 1 still shown, so deep links and old tests keep working).
  - The builder may fold the two screens' state into one flow state.

## The flows

Page titles are sentence case. "(skip)" means the page is not shown when its condition holds.

### New loan (`/contracts/new`)

| # | Page | Contents | Shown when |
|---|---|---|---|
| 1 | New or existing loan? | Two large choice cards: "New loan" / "Existing loan" (already lent, being moved into the app). Choosing Existing continues on the Existing-loan branch below | always |
| 2 | Borrower | `BorrowerCard` (pick / change / new borrower) + `ReliabilitySummaryCard` (advisory) | (skip) when started with a borrower id, e.g. from a borrower profile; that borrower then shows on the Review page with "Change" |
| 3 | Upfront or interest? | Two choice cards with a one-line explanation each | always |
| 4a | Amount (upfront) | sanctioned amount + presets, upfront interest, `LoanSummaryCard` ("Paid out ₹45,000 · repays ₹50,000"), "Paid out from" account (Vault owners only) | upfront |
| 4b | Principal & rate (interest) | `InterestTermsFields` (principal, rate per period, repayment style, principal per period, processing fee), "Paid out from" account | interest |
| 5 | Schedule | upfront: `LoanScheduleFields` (frequency, collection day, first date, tenure; installment + last collection summary). interest: `InterestScheduleFields` | always |
| 6 | Details (optional) | loan name, guarantor, purpose chips, notes, attachments. A "Skip" ghost button next to Next | always (skippable) |
| 7 | Review | Sections Borrower · Loan · Schedule · Details, each with "Edit" (jumps to that page; Next from there returns to Review). Footer: outflow line + **Create & disburse ₹45,000** | always |

### Existing loan / onboard (`/contracts/onboard`)

| # | Page | Contents | Shown when |
|---|---|---|---|
| 1 | New or existing loan? | the same page 1, with "Existing loan" chosen | always |
| 2 | Borrower | as above | (skip) as above |
| 3 | Original loan | amount fields + summary, "Disbursed on" | always (upfront only; no kind page) |
| 4 | Original schedule | `LoanScheduleFields` (no schedule preview, as today) | always |
| 5 | Collected so far | `PastPaymentsSection` (opening total / itemised, Add payment, Fill from schedule, "Replace the payments?" confirm) | always |
| 6 | As of today | `OnboardingPreview` | always |
| 7 | Details (optional) | previous reference no., guarantor, purpose, notes, attachments | always (skippable) |
| 8 | Review | as above. Footer **Onboard loan** | always |

### Rollover (`/contracts/:id/rollover`)

| # | Page | Contents |
|---|---|---|
| 1 | Old loan | `ClosingContractCard`: what closes, the outstanding being settled |
| 2 | New terms | `LoanAmountFields` (label "New sanctioned amount") + `RolloverSettlementCard` ("Settles ₹12,500 · hands over ₹32,500", negative-handover error shows here at once, as today) + "Paid out from" only when cash is handed over |
| 3 | Schedule | `LoanScheduleFields` |
| 4 | Review | old loan closes → new loan opens. Footer outflow line + **Confirm rollover** |

### Timeline (`/contracts/:id/timeline`, and the expanded right pane)

- Not a step flow; a restyle of `LoanTimelineView`.
- Balance card / chart on top, unchanged in behaviour: tap a marker to jump to its entry.
- Entries below, grouped by month header ("December 2026"), newest first as today.
  - Each row: dot on a vertical rail, date, title, amount + mode, and "Bal ₹…" right-aligned.
  - Tags (Reversed / Undone) and the "→ linked entry" jump as today.
- The empty state and "Loan not found" are unchanged.

## Shared behaviour

- **Progress**: "Step n of N" (N counts only pages that will be shown on the current branch) + a thin `track`/`primary` bar under the app bar.
- **Back**: the app-bar back arrow and system back go to the previous shown page. Back on page 1 leaves the flow (same as closing today's form). No discard dialog, matching today's forms.
- **Next**:
  - disabled (not hidden) while the page has an error;
  - the page's errors show once a field is touched or Next is tapped, using the existing `FormGate` reveal;
  - the footer keeps the running outflow line on the money pages.
- **State**: all values live in the one flow state (today's `LoanTermsController`, text controllers, picked ids), so Back / Edit never loses input.
- **Errors → pages**: each existing `ValidationError.field` id is assigned to exactly one page. Save on Review runs the full list; if anything fails (e.g. a borrower became invalid), the flow jumps to the first failing page and reveals it.
- **Save**: unchanged `_submit` path (`FormGate.trySubmit` with freeze, then the repository write, success navigation and failure message).

## Settled after the builder check (my calls unless marked)

- **Page 1 is always shown** (owner): every entry is the single "Add loan" action. The Borrower page is skipped when the flow starts with a borrower id, so from a profile a new loan is 6 pages (1, 3, 4, 5, 6, 7).
- **Edit from Review, cross-page errors.** Each error belongs to the page where its field sits.
  - After an Edit, Next goes to the next page (in order) that now has an error, and only when none remains does it return to Review.
  - Save on Review still jumps to the first failing page as a backstop.
  - Fields that depend on another page: `installmentAmount` / `installmentCount` on Schedule depend on the amount; `firstDueDate` and the past payments depend on `disbursedOn`.
- **Onboard on expanded keeps the live "As of today" side pane** (`onboard_preview_pane`, today's 7/5 split). The "As of today" page is shown only on compact and medium. `LoanStepFlow` therefore takes an optional side-pane builder, used on expanded.
- **Rollover on expanded stays a route** constrained to `dialogMaxWidth`, as today. Turning it into a real dialog means routing work that is out of scope.
- **Timeline "Bal ₹…"** shows only on entries that carry a balance in `loan_timeline.dart` today (balance-change / interest-split entries); it is omitted on others.
  - Reversed and undone rows keep their strike-through and show no balance.
  - No new domain code.
- **Details page "Skip".**
  - The secondary button reads "Skip" only while every field on the page is empty; once anything is typed or attached, only "Next" shows.
  - Values are never cleared by navigation.

### Settled while planning (my calls)

- **Next is always tappable.** With an error on the page it shows that page's errors and stays; it never advances past an error. This replaces "disabled while the page has an error", because a disabled Next could not reveal why.
- **Switching branch on page 1.**
  - New loan and Existing loan keep separate drafts (two screens, as today).
  - Switching carries the borrower only. If anything was typed past page 1, a dialog asks first: "The amounts and dates you entered will be cleared."
  - This replaces the carry-across of shared values: the owner answers page 1 first, so this rarely costs anything, and it avoids merging two 500-line screens.

## Stitch work (before any Flutter build)

- Generate phone screens in project `486838724538681405`, applying design system "Nordic Ledger v2":
  - New loan: pages 1, 2, 3, 4a, 4b, 5 (upfront), 5 (interest), 6, 7.
  - Onboard: pages 3, 5, 6, 8 (pages 1, 2, 4, 7 reuse the New-loan look).
  - Rollover: pages 1, 2, 4.
  - Timeline: a refresh of `05025e24…` with month groups.
- Use realistic, consistent sample data (Priya Menon, ₹50,000, ₹5,000 upfront, weekly Monday, 20 weeks).
- Check every screen against the tokens and build notes (one navy fill, 48dp targets, 56 inputs, no mock-error copy).
- Show the owner the screenshots; build only after approval.
- Then add the new screen ids to `docs/kani/design/stitch-v2-screens.md`.

### Stitch screens drawn (2026-12-30, awaiting owner approval)

| Page | Screen id |
|---|---|
| Add loan · New or existing? | `2aa3dab382d548b68945e9e848dd2be5` |
| New loan · Upfront or interest? | `8f3c18919a4347a2bb2a277c0d2291cf` |
| New loan · Amount (upfront) | `e48a59fb516846fe9d145020031d343f` |
| New loan · Principal & rate (interest) | `167cf2ddfcaf4aefa9a62df3bc3a48a6` |
| New loan · Schedule | `64773d52841e42f38633204fd9ce3f75` |
| New loan · Details (optional) | `cb7e8b4b7f4948409360200014356b59` |
| New loan · Review | `45a45343e0cb40bbaeb2493c4c6935c1` |
| Existing loan · Collected so far | `4599e0542ab64f8087bcb25a8f24c191` |
| Rollover · New terms | `c7430a86e88d4abfbf8cf4626f10b08e` |
| Loan timeline (refresh) | `c0691b4d0124483cb08b3ee4812ead86` |

Build notes for these mocks:
- The "Step n of N" counts are illustrative; build them from the shown pages on the current branch.
- Step 1's borrower line truncates the phone; build it to wrap.
- The timeline chart's line does not match the sample rows; build it from the projection.
- Not drawn: Rollover "Old loan" and "Review", plus the Existing-loan Original loan / Original schedule / As of today / Review pages. They reuse the drawn patterns (choice / fields + summary card / Review cards).

## Tests

- Widget tests per flow at compact and expanded widths:
  - branching (upfront vs interest; borrower page skipped with a borrower id);
  - Next disabled with an error on the page;
  - Back keeps values;
  - Review "Edit" round-trip;
  - Save calls the same repository method with the same draft as today;
  - text scale 1.3×.
- Existing create / onboard / rollover tests are migrated to drive the pages (keys preserved where possible, e.g. `create_contract_submit`, `rollover_confirm`).
- Timeline: month grouping, rail and the existing marker/entry/link tests.

## Left to the builder

- Widget names and file layout under `core/widgets/` or `features/contracts/presentation/widgets/` (one public widget per file).
- Page transition (a simple horizontal slide or none).
- Exact Review page section layout, as long as it matches the approved Stitch screen.
