# Vault (financial-year capital ledger) and XIRR
**Type:** feature
**Run ID:** 2026-12-17-vault-financial-year-capital-ledger-and-xirr
**Living doc:** docs/kani/runs/2026-12-17-vault-financial-year-capital-ledger-and-xirr.md

## Summary
The owner wanted to see the business's own money: how much it holds, in which account, what it owes capital lenders, and what the year really returns. This run built an owner-only Vault for each financial year (April to March), with:
- Cash and named banks, transfers, entries and reversals;
- capital lenders with two interest types and due-date reminders;
- an Account stamp on new loan payouts and payments;
- derived cash in hand with automatic carry-forward from year to year;
- XIRR on lending and after funding costs;
- a CSV and PDF year statement, and a dashboard card.

All 7 sprints passed and the full regression passed 49/49 after one low-severity fix (the below-₹0 warning on loan payouts). 42 of 42 criteria are met. The rules are deployed (2026-12-18). The work is not committed.

## Key Decisions
- **Gate 1:**
  - Old disbursements with no account count against Cash.
  - Collectors stamp the default bank silently at save time. `defaultBankAccountId` sits on the company doc, which collectors can read, and the Vault itself stays owner only.
  - Lender part months are prorated by days.
  - Both XIRR views exclude expenses and withdrawals.
- **One cash ledger:** `vaultFlows` (`lib/domain/ledger/vault_ledger.dart`) is the single source. The Vault home, `vaultYear`, the XIRR and the statement all read it, so their totals cannot differ.
- **Counting rule:** a loan tx counts only if:
  - it is a disbursement, payment or reversal;
  - it is dated on or after `startOn`;
  - its loan's status is not `cancelled` (a missing contract still counts);
  - for a reversal, its original also counts.
- **Opening at the start:** opening capital, and any reversal of it, is always booked at the current `startOn`. This fixed Sprint 3 Bug 1, where cash was overstated after a correction followed by an earlier start date.
- **Opening in `vaultYear`:** the opening is every flow before the window plus the opening capital dated on `window.from`. Reversals have their own kinds, so a closed year is never restated.
- **Account resolution:**
  - `defaultAccountFor` stamps only disbursements and payments (never reversals, waivers, reschedules or settlements).
  - `resolveTxAccount` applies the fallback for missing or unknown ids.
  - A loan reversal takes its original's account.
  - The stamp is read at save time through `readAccountStamp`, which waits up to 3 s for the company doc.
- **Reversals:** a Vault reversal uses the deterministic id `rev-<originalId>`, so a second reversal is an update and is denied, even offline. No other entry may use a `rev-` id. A reversal is never dated before its original.
- **Rules:**
  - Every `vault*` collection is `read/create: owner`, with `delete: false`; entries and categories have no update rule.
  - Account and lender edits are `update()`s of allow-listed keys only.
  - The tx `accountId` is allowed only on disbursements and payments, and only as `cash` or an existing account.
- **Set-up batch cap:** `maxSetUpBanks = 10` keeps set-up inside production's per-batch lookup budget. A live 10-bank set-up was accepted as one batch.
- **Flat lender base restarts after a full repayment** (owner decision, Sprint 5). Rate changes are append-only and apply from the next due date. A second change is blocked until the saved one starts.
- **XIRR:**
  - The 90+ day ₹0 valuation is applied at both window edges.
  - A later FY's lender start balance is principal plus interest due.
  - XIRR ignores the account filter.
  - It runs in `compute`, with a 2 s debounce on refresh.
- **Notifications:** one shared cap of 450 (`capNotificationPlan`) across loan, promise and lender reminders, keeping the soonest ones (user decision).
- **PDF:** a whole statement is built and rendered in one `compute`. Notes are collapsed to one line and split onto continuation rows. Amount cells are fitted on one line.
- **Accepted scope cuts:**
  - Stitch has phone layouts only.
  - The tablet lender pick does not change the URL.
  - The cash part of a waiver close is not stamped.

## Patterns & Learnings
- **Gate before watch:** every owner-only provider checks `vaultReadableProvider` first and attaches nothing otherwise. A collector should never issue a denied listener, and the scheduler and exporter are gated as well.
- **Derived, never stored:** balances, lender dues, XIRR and the statement are all pure Dart in `lib/domain/ledger/`, recomputed from cached snapshots. Memoise per input identity (`VaultMemo`) so dependants do not rebuild.
- **Deterministic reversal ids** (`rev-<id>`) give "reverse at most once" offline without a transaction.
- **Riverpod 3 gotcha:** `ref.read(provider.future)` never resolves on a paused (unlistened) provider. Listen until the first value arrives instead. Riverpod also keeps the old value during `AsyncLoading`, so a save during a company switch can read the previous company's doc (Sprint 4 Bug 1).
- **`fake_cloud_firestore` gotcha:** it does not re-emit a converted (`withConverter`) doc reference on `update()`. Listen to the raw doc in tests.
- **The emulator does not enforce production's per-batch lookup budget.** Prove large batches with one live write in a QA company.
- **PDF gotcha:** a `pw.Table` row cannot break across pages. Long or many-line notes throw `TooManyPagesException`, so bound row height (collapse whitespace, split into continuation rows).
- **Android alarm budget (~500):** when adding a new reminder kind, apply one shared cap across all kinds instead of a cap per kind.
- **Advisory warnings** (B-3) stay out of the FormGate error list and use amber, so they never block a save. Terracotta is kept for blocking errors and "Below ₹0".
- **Spec sentences listing several flows** (for example "or a loan payout") need a test for each listed flow. The regression caught a flow that had no warning and no test.
- **Still open:**
  - The 20,000-row PDF has not been timed on a mid-range phone.
  - These were covered only by tests, not on a device: collector sessions, 1024 dp tablet, a lender reminder firing, the Rollover picker, two owners offline at once, and the payout warning.
  - Branch coverage could not be measured by the toolchain (line coverage is 100%).

## Acceptance Criteria Met
42 of 42 (A-1 to A-3, B-1 to B-3, C-1 to C-5, D-1 to D-5, E-1 to E-4, F-1 to F-7, G-1 to G-5, H-1 to H-3, I-1, J-1 to J-6). J-1, J-5, D-4 and A-2 are met as amended by user decisions (silent collector stamping, phone-only Stitch layouts, the flat base restarting after full repayment, and the 10-bank set-up cap). B-3 was met after the full-regression fix. See Section 6 of the living doc for the full list.
