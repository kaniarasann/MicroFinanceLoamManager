# Kani Orchestrator — Knowledge Base

> Living, append-only index of every completed run, newest first. The Business Analyst updates this file automatically at the end of each run. Use it to scan business impact across runs without opening every individual knowledge doc. Per-run detail lives in `docs/kani/knowledge/[type]s/[run_id].md` and `docs/kani/runs/[run_id].md`.

<!-- NEW_ENTRY_MARKER -->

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
