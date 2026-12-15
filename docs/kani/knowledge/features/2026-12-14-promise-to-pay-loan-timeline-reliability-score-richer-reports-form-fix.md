# Promise-to-pay, loan timeline, reliability score, richer reports, form fix
**Type:** feature
**Run ID:** 2026-12-14-promise-to-pay-loan-timeline-reliability-score-richer-reports-form-fix
**Living doc:** docs/kani/runs/2026-12-14-promise-to-pay-loan-timeline-reliability-score-richer-reports-form-fix.md

## Summary
This run was Phase 1 of a two-phase request. It delivered five things, for both upfront and interest loans:
- a fix for forms that showed red errors but still saved;
- promise to pay, with a Promised hold, a reminder, and derived kept / broken outcomes;
- a per-loan timeline with a balance chart;
- an on-device borrower reliability score;
- richer PDF and Excel reports with itemised collections, a Promises section and charts.

All 8 sprints passed. The full regression passed 33 of 33 checks, covering 35 of 35 criteria, on 2,832 Flutter tests and 1,051 rules tests. The Vault and XIRR are deferred to Phase 2. Nothing is committed yet, and a device check on the live project is still pending.

## Key Decisions
- **Score on the device, not in Cloud Functions.** A server score would not work offline and would risk breaking company tenancy. The project is on Blaze, with no Functions in use, and CLAUDE.md was corrected to say so.
- **Vault and XIRR deferred to Phase 2.** The Vault will use a derived cash-in-hand model: only outside money is stored, and the balance is derived. XIRR will have two views: lending, and net of funding.
- **Save bug root cause (A-1).** The Tech Lead's guess (errors held outside `draft.errors`) did not reproduce. The real cause: during the up-to-2 s `awaitServerAck` wait, a form re-validates against live data that already holds its own cached write.
  - The fix is `FormGate` (`lib/core/widgets/form_gate.dart`), with `trySubmit(errors, freeze:, revealIn:)`, `errorFor`, `anchor` and `frozenOr`.
  - The form keeps one error list and freezes its inputs while saving.
  - It is used by all 17 forms.
- **`promises` collection** (`companies/{cid}/promises`):
  - It is append-only. A withdrawal is a second doc (`type: withdrawal`), and the rules use `existsAfter` to check its activity doc.
  - Any member can create a promise. Only the recorder or an owner can withdraw one.
  - The 7-day window and the one-open-promise rule are enforced in the client and the repository, not in the rules.
- **Promise overlay** (`domain/ledger/promise_overlay.dart`):
  - It sits on top of `ContractProjection`, and neither ledger engine changed.
  - `promiseViewFor` and `promiseOutcomesFor` are the single source of open / kept / broken / withdrawn for screens, the score, the timeline, the dashboard and reports.
  - Every overdue consumer reads `PromiseView.effectiveOverdue`. Record Payment, onboarding and `ContractView.immediate` keep the raw figures.
- **The overlay is optional everywhere** and defaults to "no promises", so existing figures and tests did not change (F-4).
  - Providers read `activePromiseViewsProvider.value` and never wait on it.
  - If the promises listener fails, they fall back to "no promises".
- **Promise reminder:**
  - It follows the "Overdue nudges" toggle, on its own Android channel.
  - The body shows the amount still to collect.
  - The calendar marks Promised with an amber ring, not a filled dot.
- **Interest loans gained `InterestPeriod.clearedOn`,** a derived date with no change to any amount.
  - The score reads it for interest loans and uses `rowSettlements` for upfront loans.
  - Waivers count as paid. Reversals un-clear a due.
- **Timeline and balance chart:** `buildLoanTimeline` emits both the list and the balance series, so they cannot disagree. Above 120 points the series is down-sampled. "Keep as overdue" writes no record, so it is not on the timeline.
- **Score window is calendar-aligned:** the current month plus the 11 previous months, so the monthly buckets add up to the totals. Closed loans use per-borrower full-history queries, with equality-only filters, so no composite index was needed.
- **Reports:**
  - The transaction ref is `shortTxRef` (the app has no receipt numbers).
  - Rows are sorted by `paidOn`, then `clientRecordedAt`.
  - `ReportSection.recommended` holds the new defaults.
  - The new sections are in the exports only, not the on-screen preview.
  - The only new range chip is "Today".
  - The PDF stays A4 portrait and draws tables in 120-row chunks, with a 5,000-row guard. Excel is built on an isolate.
  - Due amounts are shown only from `chartWindowStart`.

## Patterns & Learnings
- **Validation during an in-flight save:** in an offline-first app, a form's own queued write can change the live data it validates against. Freeze the inputs while saving, and keep a single error list that both the UI and the repository use.
- **Adding an overlay:** add it as an optional parameter that defaults to "no effect", so existing figures and tests stay unchanged. Give each derived status one shared function, and grep every consumer.
- **Providers that depend on a new collection must not stay loading when its listener is denied.** The listener is denied until the rules are deployed. Fall back to the neutral value.
- **`pdf` package performance:** a single `pw.Table` re-lays out on every page it spans. Split large tables into 120-row chunks, which cut 12.8 s to 2.3 s.
- **PDF text cannot be extracted in tests** (embedded TTF subsets). Test the pure table specs instead, plus structural checks on the uncompressed file.
- **Stitch:**
  - An `edit_screens` call that returns no new screen ID did not persist (this happened twice). Ask for a full regeneration, then download the HTML to verify it.
  - Prompts must state terracotta `#C2410C`, and colour drift (brown-orange, `shadow-sm`, odd greens) needs review.
  - Superseded screens pile up and should be deleted.
- **Check rules drift** by fetching the live ruleset and comparing it, after normalising CRLF. Redeploy only if they differ.
- **Perf tests:** use a hard ceiling (10 s) and print the NFR target (3 s), so plain `flutter test` stays reliable on slower machines.
- **Do not run `dart format` on a whole folder.** Sprint 4 reformatted 13 unrelated test files this way.
- **Rules emulator:** expect an occasional Vitest "Worker exited unexpectedly" crash. Re-run before treating it as a defect.

## Acceptance Criteria Met
All 35 criteria were met (two are met with an accepted deviation):
- A-1 to A-4: save-validation bug (root cause recorded; Save blocked on any visible error on all 17 forms; no red flash on a valid save; one error source per form)
- B-1 to B-8: promise to pay (record with date/amount/reason, immutable with withdrawal, one open promise, Promised status everywhere, derived kept/broken, reminder, both loan types offline, rules per role)
- C-1 to C-4: loan timeline (all event types except "Keep as overdue", which writes no record; effect lines and correction links; from the ledger for collectors and offline; compact/expanded/1.3×)
- D-1 to D-4: reliability score (formula with a calendar-aligned window; bands and the new-borrower state; profile, list pill and create loan with the explainer; advisory and never stored)
- E-1 to E-6: richer reports (itemised collections with totals and "Today"; richer loan rows; overdue apart from promised; Promises section; Excel/PDF format rules; owner only)
- G-1 to G-5: charts (balance chart, score gauge and monthly chart, PDF charts with Excel tables, dashboard Promises card, pure chart data and widget tests)
- F-1 to F-4: design and quality (Stitch first; paise, IST, tabular figures, tokens, coverage; activity types in the rules, deployed; analyze clean and suites green)
