# Interest per period on a reducing balance (interest loans), Phase 1
**Type:** feature
**Run ID:** 2026-12-03-interest-loans-phase-1
**Living doc:** docs/kani/runs/2026-11-20-nordic-ledger-multi-company-money-lending-app-architecture-schema-claudemd.md (2026-12-03 (b) addenda; Sprints 11–11d)

## Summary
Owners asked to lend on interest charged per period (for example 2% a week) on the principal still outstanding, alongside the existing upfront-interest loans. Phase 1 added interest loans (open-ended and fixed principal + interest) with an optional processing fee. It also added semi-monthly and custom (every N weeks) frequencies for both loan types, payment splitting, overdue interest, the owner-only waive / add-to-principal / defer actions, rate changes and foreclosure, plus dashboard, report, activity and receipt integration and 6 Stitch screens. All 4 sprints passed, and the full regression passed 36 of 36 after two late fixes. Phase 2 (onboarding existing interest loans, and rollover / top-up) is a separate later run.

## Key Decisions
- A second pure-Dart engine, `lib/domain/ledger/interest_projection.dart`, sits behind `Contract.kind`. Upfront docs omit `kind` (absent or unknown = upfront), and the existing engine is untouched. `projectAny` (`ledger.dart`) routes by kind and returns a `ContractProjection`. Code that needs the splits (payments, events, reports) calls `projectInterestLoan` directly.
- The adapter `toContractProjection` lets the dashboard, calendar, overdue tracker, notifications and borrower summary consume interest loans unchanged.
- Deterministic replay ordered by `(date, clientRecordedAt, rank, id)`. The interest/principal split is never stored on a payment; activity `meta.interestPaise/principalPaise/deferredPaise` is an informational snapshot only.
- Interest = `rateBps × opening principal`, rounded half up to the rupee, due in full on each due date (the first included). Principal changes and capitalised interest take effect from the next period.
- Allocation: overdue interest oldest first, current interest, then (fixed style) overdue principal parts and the current part, then principal, then deferred interest. The user confirmed overdue parts go before the current part.
- Owner actions and rate changes are immutable docs in a new `contractEvents` collection, each written with exactly one activity doc (rules check `activityId` with `!exists && existsAfter`). Undo is an `eventReversal` record. Rules are owner only and per-type shape checked; update and delete are false.
- A rate change is allowed only from the period after the running one ("current period" = the first due date on or after today, from the schedule, not `nextDue`). This is enforced in the client and repository only.
- Overpayment above the payoff is refused. The payoff for a date is the most the loan can take without adding excess anywhere in the replay, including later payments a back-dated entry would push into excess. It is found by direct calculation or a binary search.
- Semi-monthly picks the smallest clamped candidate after the date, so duplicate month-end days collapse. Custom anchors on a weekday and steps `7 × N` days. Stored frequency string `semimonthly` differs from the Dart name; use `Frequency.storedName`.
- Rollover and onboarding stay upfront only in Phase 1, with a repository guard.

## Patterns & Learnings
- **Back-dated probes need whole-replay checks.** A preview payment inserted before existing payments can push those later payments into excess. Check the total excess delta, not the probe's own leftover. Display figures for a back-dated date must come from a replay "as of" that date (`InterestProjection.asOf`), not from today's replay.
- **"Next period" is not `nextDue`.** `nextDue` skips a paid running period, which nearly let a rate change re-price paid interest. Derive the running period from the schedule.
- **Interest-loan balances come from the replay.** Subtracting a whole payment from principal (as the borrower ledger did) is wrong for interest loans; use the replay's `principalAfter`, and show no balance where the replay cannot place a row.
- **Stitch's "Nordic Ledger" design system still uses red `#DC2626` for overdue.** Every prompt must state terracotta `#C2410C`. `edit_screens` writes a new screen ID, so superseded screens pile up and need deleting.
- **Never back-fill `kind` on upfront docs**: owner-update rules treat it as an immutable term, so a full-doc set would be denied.
- Device walk-throughs on the live project found bugs that the widget tests missed (rate-change period, borrower ledger balance). Keep a device gate for money flows, and record the QA data created so it can be cleaned up.
- A whole-company `contractEvents` listener feeding the projection memo (compared per contract) keeps re-projection cheap: 200 daily loans replay in 18 ms.

## Acceptance Criteria Met
- [x] Loan type choice on New loan; upfront flow unchanged.
- [x] Interest loan fields: principal, rate 0.01–50% (2 decimals), frequency, style, processing fee, first due, guarantor / notes / attachments.
- [x] Open-ended helper text; fixed-style principal per period, period count, last due, remainder.
- [x] 3-period pre-save preview with fee; one offline batch with one `loanCreated` entry; loan numbers continue.
- [x] Semi-monthly (default 1st/16th, month-end clamping) and custom every N weeks (1–8) on a weekday, for both loan types; daily / weekly / monthly unchanged.
- [x] Interest rounded half up per period, due in full; allocation order; payoff refusal; next-period principal effect; reference table exact.
- [x] Split always recalculated; back-dated payments and reversals re-split correctly.
- [x] Record Payment sheet figures, chips and live split; receipt split text.
- [x] Overdue interest surfaces; no interest-on-interest unless capitalised; owner waive / capitalise / defer / keep as immutable records with one activity each; collectors blocked in the UI and the rules.
- [x] Rate change from a future period with rate history and activity; collectors blocked.
- [x] Foreclosure payoff, closure on payment, owner settle-for-less split into interest and principal waived.
- [x] Interest-loan detail screen, dashboard KPIs and Interest earned card, report interest / principal columns, 4 new activity types.
- [x] Quality bar: int paise, IST clock, full engine coverage, rules tests per role, compact / expanded / 1.3× widget tests, colour + label statuses, Stitch designs first, upfront figures unchanged.
