# Kani Orchestrator — Knowledge Base

> Living, append-only index of every completed run, newest first. The Business Analyst updates this file automatically at the end of each run. Use it to scan business impact across runs without opening every individual knowledge doc. Per-run detail lives in `docs/kani/knowledge/[type]s/[run_id].md` and `docs/kani/runs/[run_id].md`.

<!-- NEW_ENTRY_MARKER -->

## 2026-12-20 — Vault (financial-year capital ledger) and XIRR (`feature`)
**Run ID:** 2026-12-17-vault-financial-year-capital-ledger-and-xirr
**Knowledge doc:** `docs/kani/knowledge/features/2026-12-17-vault-financial-year-capital-ledger-and-xirr.md`
**Living doc:** `docs/kani/runs/2026-12-17-vault-financial-year-capital-ledger-and-xirr.md`

**Summary:** This run delivered an owner-only Vault for each financial year (April to March). It covers:
- Cash and named banks, with transfers, entries and reversals;
- capital lenders with interest reminders;
- an Account stamp on new loan payouts and payments;
- derived cash in hand that carries forward each year;
- two XIRR views;
- a CSV and PDF statement, and a dashboard card.

All 7 sprints passed. The regression passed 49 of 49 rows after one low-severity fix (3,587 Flutter tests, 1,235 rules tests). 42 of 42 criteria are met. The rules are deployed, and the work is not committed.

**Business Impact:**
- Owners see how much money the business holds and in which account, what they owe capital lenders, and the year's real return. They can export a statement for their accountant.
- Collectors see no Vault, but their UPI and bank payments are filed under the default bank in the background.
- Loan and payment flows are never blocked, and nothing changes when no Vault exists.

**Key Patterns/Decisions:**
- **One cash ledger:** `vaultFlows` is the single source for the screen, the year summary, the XIRR and the statement. Everything is derived and nothing is stored.
- **Gate before watch:** owner-only providers check `vaultReadableProvider` before attaching any listener.
- **Reversals:** the `rev-<id>` reversal id gives "reverse at most once" offline. Opening capital and its reversals are always booked at the current start date.
- **Gotchas:**
  - The emulator does not enforce production's per-batch lookup budget, so prove big batches live (the 10-bank set-up was).
  - A `pw.Table` row cannot span pages.
  - On a paused Riverpod 3 provider, `ref.read(.future)` hangs.
- **Alarm cap:** one shared cap of 450 across all reminder kinds keeps the plan under Android's ~500-alarm limit.
- **Still open:**
  - The 20,000-row PDF has not been timed on a mid-range phone.
  - Several flows were tested only by tests, not on a device.
  - Branch coverage could not be measured (line coverage is 100%).

---

## 2026-12-17 — Extra phone numbers, multi-loan payment split, loan tenure (`feature`)
**Run ID:** 2026-12-15-extra-phone-numbers-multi-loan-payment-split-loan-tenure
**Knowledge doc:** `docs/kani/knowledge/features/2026-12-15-extra-phone-numbers-multi-loan-payment-split-loan-tenure.md`
**Living doc:** `docs/kani/runs/2026-12-15-extra-phone-numbers-multi-loan-payment-split-loan-tenure.md`

**Summary:** This run delivered three features:
- an optional number of instalments for upfront loans, with the leftover added to the last instalment;
- up to 3 labelled extra phone numbers per borrower, with a Call/WhatsApp number picker;
- a combined payment split across a borrower's loans, written as one payment per loan with one activity entry.

All 4 sprints passed, and the regression passed 31 of 31 rows (3,055 Flutter tests, 1,078 rules tests). The 26 Storage rules tests were not run. The rules are deployed, and the work is not committed.

**Business Impact:**
- Collectors record one payment per borrower visit instead of one per loan, and can reach a borrower on an alternate number.
- Owners create loans with the agreed tenure (for example 6 × ₹20,000 + last ₹30,000).
- Per-loan balances, reversal, promises and reports are unchanged.
- The new `otherPhones` and `combinedPaymentRecorded` rules are live.

**Key Patterns/Decisions:**
- **Split by subject:** write one normal record per loan plus a shared `groupId`, never one record spanning loans. One activity entry carries a `meta.parts` list.
- **Shared checks:** extract `_planPayment` / `_checkPayment` so single and combined payments share the same checks. The repository re-validates every share against the live snapshot.
- **Batch ordering:** `ChunkedBatch.commit` sends every batch under `Future.wait`. That is safe only when the spill batches' rules don't depend on batch 1.
- **Single share:** a combined payment with only one positive share is sent to Record Payment (user decision).
- **Activity tab:** the combined activity has no `contractId`, so it does not show in a single loan's activity tab.
- **Tenure storage:** tenure is stored only as `baseInstallmentCount` plus the installment docs. Onboarding and rollover have no tenure.

---

## 2026-12-15 — Promise-to-pay, loan timeline, reliability score, richer reports, form fix (`feature`)
**Run ID:** 2026-12-14-promise-to-pay-loan-timeline-reliability-score-richer-reports-form-fix
**Knowledge doc:** `docs/kani/knowledge/features/2026-12-14-promise-to-pay-loan-timeline-reliability-score-richer-reports-form-fix.md`
**Living doc:** `docs/kani/runs/2026-12-14-promise-to-pay-loan-timeline-reliability-score-richer-reports-form-fix.md`

**Summary:** This is Phase 1, for both loan types. It delivered:
- a fix for forms that showed errors yet still saved (`FormGate`);
- promise to pay, with a Promised hold, a reminder, and derived kept / broken outcomes;
- a per-loan timeline with a balance chart;
- an on-device reliability score;
- itemised PDF and Excel reports with charts.

All 8 sprints passed, and the regression passed 33 of 33 checks (2,832 Flutter tests, 1,051 rules tests). The Vault and XIRR are deferred to Phase 2. The work is not committed, and a device check is still pending.

**Business Impact:**
- Collectors record doorstep promises and get a reminder on the date. Promised dues no longer clutter the overdue lists.
- Owners see a full history of each loan, a reliability score when they lend, and row-level reports for daily cash reconciliation.
- Forms no longer save with errors showing.
- The new `promises` rules are live, and CLAUDE.md now says Blaze, with no Functions in use.

**Key Patterns/Decisions:**
- An offline-first form can re-validate against its own queued write. Freeze the inputs while saving, and use one error list for both the UI and the repository (`FormGate`).
- The promise overlay sits on top of `ContractProjection`. It defaults to "no promises", so existing figures are unchanged. Every overdue consumer uses `PromiseView.effectiveOverdue`, except Record Payment and onboarding, which use the raw figures.
- `promiseViewFor` / `promiseOutcomesFor` are the one source of outcomes for screens, the score, the timeline, the dashboard and reports.
- A provider that depends on a newly ruled collection must fall back, not hang, when its listener is denied.
- In the `pdf` package, split big tables into 120-row chunks (12.8 s → 2.3 s).
- In Stitch, an `edit_screens` call that returns no new ID did not persist. Regenerate, and verify by downloading the HTML.
- Check rules drift by comparing the live ruleset with the local file before redeploying.

---

## 2026-12-08 — Interest per period on a reducing balance (interest loans), Phase 1 (`feature`)
**Run ID:** 2026-12-03-interest-loans-phase-1
**Knowledge doc:** `docs/kani/knowledge/features/2026-12-03-interest-loans-phase-1.md`
**Living doc:** `docs/kani/runs/2026-11-20-nordic-ledger-multi-company-money-lending-app-architecture-schema-claudemd.md` (2026-12-03 (b) addenda; Sprints 11–11d)

**Summary:** Added interest loans: a % per period on the outstanding principal, open-ended or fixed principal + interest, with an optional processing fee. Also added semi-monthly and custom frequencies for both loan types, payment splitting, overdue interest, the owner-only waive / add-to-principal / defer actions, rate changes and foreclosure, and integration into the dashboard, reports, activity and receipts, with 6 Stitch screens. All 4 sprints passed, and the regression passed 36 of 36 after two back-dating fixes. Phase 2 (onboarding and rollover of interest loans) is a later run.

**Business Impact:**
- Owners can lend on per-period interest, see interest earned apart from principal recovered, and negotiate rates and missed interest with an audit trail.
- Collectors see exactly what is interest and what is principal, but cannot change rates or forgive interest.
- Receipts show the split and the new principal.
- Upfront loans gain the two new frequencies, with figures unchanged.
- New `contractEvents` rules were deployed on 2026-12-06.

**Key Patterns/Decisions:**
- A second pure-Dart replay engine behind `Contract.kind`, with an adapter to `ContractProjection`; the split is derived, never stored.
- Back-dated payments: check the total excess across the whole replay, and show "as of" figures for the chosen date.
- "Next period" for a rate change comes from the schedule, not `nextDue`.
- Interest-loan balances come from the replay's `principalAfter`.
- Stitch prompts must state terracotta `#C2410C`; `edit_screens` creates new screen IDs.
- Keep device gates on money flows; they caught bugs the widget tests missed.

---

## 2026-12-03 — Borrower contact picker, attachments (image/PDF) and geo-location (`feature`)
**Run ID:** 2026-12-02-borrower-contact-picker-attachments-and-geo-location
**Knowledge doc:** `docs/kani/knowledge/features/2026-12-02-borrower-contact-picker-attachments-and-geo-location.md`
**Living doc:** `docs/kani/runs/2026-11-20-nordic-ledger-multi-company-money-lending-app-architecture-schema-claudemd.md` (2026-12-02 addenda; Sprints 10–10d)

**Summary:** Added three things to Nordic Ledger:
- a permission-free contact picker for borrower phone numbers;
- offline GPS capture of borrower locations, with Directions;
- image and PDF attachments on payments, reversals, loans and borrowers, uploaded through an offline outbox to Cloud Storage (us-east1).

Also included: a Reports attachment count, privacy and Data safety updates, and a landscape camera-cutout fix. All 4 sprints passed, with no open bugs.

**Business Impact:**
- Field staff enter borrowers faster and with fewer errors, keep receipts with the records they prove, and can navigate to borrowers.
- Owners get audited attachment removal.
- The Play Data safety form now declares Photos, Files and docs, and Precise location.
- Attachment files are stored in the US, while Firestore stays in India.

**Key Patterns/Decisions:**
- Strip `open_filex`'s injected storage and media permissions, and guard the release manifest with `tool/check_manifest_permissions.dart`.
- Attachments are separate soft-removed docs written in the action's batch, and transactions stay immutable.
- Use an outbox for offline files (Cloud Storage doesn't queue offline). The Storage rules bind an upload to its pending metadata doc and deny overwrites (`resource == null`).
- Enforce caller stamps like `capturedBy` only when the value changes.
- Set window flags on `NormalTheme` in every `values*` variant, not just `LaunchTheme`.
- Replay the exact maps the Dart code writes against the deployed rules.

---
