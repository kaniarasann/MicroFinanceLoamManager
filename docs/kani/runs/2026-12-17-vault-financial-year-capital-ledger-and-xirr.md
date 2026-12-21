# Kani Orchestrator Run
**Title:** Vault (financial-year capital ledger) and XIRR
**Type:** feature
**Date:** 2026-12-17
**Status:** Completed
**Run ID:** 2026-12-17-vault-financial-year-capital-ledger-and-xirr

---

## 0. Feasibility & Approach Review
> Filled by: Principal Architect

**Approach Assessed:** Build the Vault and XIRR as designed in the 2026-12-14 run's Section 0, with the screens designed in Stitch.

**Completeness Check:** I flagged six possibly missing pieces. The user decided:
- **Access:** owners only.
- **Capital lenders:** tracked per lender, with an interest rate and reminders. The interest type is chosen per lender: monthly % on the outstanding principal, or flat % on the original amount.
- **Year end:** each year opens automatically with the previous year's closing balances. The first year starts on an opening date and capital the owner enters, which can be mid-year.
- **Accounts:** the user added separate cash and bank balances, with several named banks.
- **Expenses and export:** the user added expense categories and a year statement export in both CSV and PDF.
- **Dashboard:** the user added a card showing cash in hand and XIRR.

The user confirmed nothing else is missing.

**Concerns Raised:**
- **Loan money has no account.** Disbursement transactions store no payment mode, and payments store only upi, cash or bank, never which bank. Per-account balances can't be derived from that.
- **Loan history would count twice.** Loan transactions dated before the Vault start, including onboarded loans' history and opening balances, would double-count against the opening capital.
- **Size.** The scope is about 6–7 sprints across six areas plus the Stitch designs.

**Alternative(s) Proposed:**
- **Accounts:** an optional `accountId` on new disbursement and payment transactions, picked in the loan and payment screens once the Vault exists. It defaults by mode, and older transactions fall back to the same defaults. The other option offered was a single combined pool for loan money.
- **Start date:** count loan money only from the Vault start date.
- **Phasing:** one run tested sprint by sprint, or two separate runs.

**Outcome:**
- Account attribution on new loan money is accepted, with defaults by mode and fallback for older records.
- Loan money counts only from the Vault start date.
- One run, tested per sprint, with Stitch design first and XIRR and export in the later sprints.
- The existing `pdf` package, PDF theme and local notification gateway are reused, so no new infrastructure is needed.
- This is the final scope for the Business Analyst.

**Final Description:** A per-company Vault, owner-only, covering the financial year (April to March), plus XIRR in two views. The screens are designed in Stitch (project 7509627548686012595, Nordic Ledger).

- **Accounts:** Cash plus any number of named bank accounts, each with its own derived balance, and transfers between accounts.
- **Vault entries:** append-only, corrected by a reversal entry. Each entry picks an account. The types are:
  - opening capital, entered with the Vault start date, which can fall mid-year;
  - capital added;
  - lender money received;
  - lender principal repaid;
  - lender interest paid;
  - owner withdrawals;
  - expenses, with categories (fuel, salary, rent and so on).
- **Capital lenders:** a name, an interest rate, and the interest type (monthly % on the outstanding principal, or flat % on the original amount, chosen per lender).
  - The app derives each lender's outstanding principal, interest due and total interest paid.
  - Local notifications remind the owner on interest due dates.
- **Loan money attributed to accounts:** once the Vault exists, the New loan and Rollover payouts and the Record payment and Combined payment collections get an Account picker. It defaults by mode: Cash goes to Cash, UPI or Bank goes to the default bank. Older records fall back to the same defaults.
- **Cash in hand is derived, never stored twice:** opening capital + capital added + lender money received − net disbursed + collected − lender repayments and interest − withdrawals and expenses, worked out per account.
  - Only loan money dated on or after the Vault start counts, so onboarded loans' history and opening balances are excluded.
  - Each year opens automatically with the previous year's closing balances; there is no manual close.
- **XIRR:** two views, lending and net of funding. Loans still open at year end count at their outstanding principal, and loans 90 or more days overdue are left out. Everything is computed on the device in `lib/domain/ledger`.
- **Export:** a CSV and a PDF Vault statement for the year, shared through the share sheet.
- **Dashboard:** a card on the owner dashboard showing cash in hand and this year's XIRR.
- **Platform constraints:** Firestore offline-first (WriteBatch, append-only docs, one activity entry per action), rules that deny collectors entirely, and money as int paise.

---

## 1. Business Requirements
> Filled by: Business Analyst

**Knowledge Sources Consulted:**
- `docs/kani/knowledge/KNOWLEDGE_BASE.md` (all four prior runs; the 2026-12-14 and 2026-12-15 entries are the closest)
- `docs/kani/runs/2026-12-14-promise-to-pay-loan-timeline-reliability-score-richer-reports-form-fix.md`: Section 0 (the original Vault/XIRR design and cash-in-hand model), and Sections 1 and 6 (the Phase 2 deferral)
- This run's Section 0 (the vetted scope and Final Description)
- `CLAUDE.md` (money in paise, IST dates, WriteBatch offline, append-only docs, one activity per action, roles mirrored in rules, FormGate, design tokens, chart rules) and `.claude/CLAUDE.md`
- `README.md`, plus the `docs/` listing (`play-publishing-checklist.md`: nothing relevant)
- Code:
  - `lib/domain/models/ledger_transaction.dart`: `mode` is optional and never set on disbursements; reversals carry `reversesTxId`; `origin` and `openingBalance` flags.
  - `lib/domain/models/enums.dart`: `TxType` is disbursement / payment / rolloverSettlement / reversal / reschedule / waiver; `PaymentMode` is upi / cash / bank.
  - `lib/domain/models/contract.dart`: `netDisbursed` = sanctioned − upfront, also minus the settled old outstanding for a rollover.
  - `lib/features/contracts/data/contract_repository.dart`: the disbursement tx amount is `netDisbursed`.
  - `lib/domain/ledger/rollover_calculator.dart`: rollover net cash.
  - `lib/features/payments/data/payment_repository.dart` `cancelLoan`: a cancelled loan writes no reversal; `contractActive: false` takes it out of every metric.
  - `lib/domain/models/activity_event.dart`: the current `ActivityType` list.
  - `lib/features/dashboard/presentation/` (owner-gated cards) and `lib/core/export/pdf_theme.dart`.

**Request Summary:**
Owners can see what the loan book earns, but not how much money the business actually holds, where it sits (cash or which bank), what they owe the people who lend them capital, or the year's true return. This run adds an owner-only **Vault**: a financial-year (April to March) capital ledger with Cash and named bank accounts, capital-lender tracking with interest reminders, expenses and withdrawals, a derived cash in hand per account, XIRR in two views (lending, and net of funding), a CSV/PDF year statement and a dashboard card. Everything is derived on the device and works offline.

**Stakeholder Impact:**
- **Owners:**
  - set up the Vault once (start date + opening capital per account);
  - record capital, lender money, expenses, withdrawals and transfers;
  - pick the account on New loan, Rollover, Record payment and Combined payment;
  - see live cash in hand per account and lender dues, get interest-due reminders, read the year's XIRR, and export the year statement for their accountant.
- **Collectors:**
  - no Vault access at all: no screens, no reads, no writes, no Account picker;
  - their payments carry no account and fall back by mode;
  - otherwise their flows are unchanged.
- **Borrowers:** unaffected.
- **Capital lenders (outside people):** not users of the app. They are tracked as records only.
- **Downstream systems:**
  - new Firestore collections (accounts, vault entries, lenders, Vault settings) plus rules and rules tests;
  - a new optional `accountId` on new disbursement and payment transactions;
  - new activity types;
  - the notification plan (lender interest reminders);
  - the owner dashboard;
  - a new CSV writer and PDF statement on the existing `pdf` theme.

**Definitions used below:**
- **FY** = 1 April to 31 March, using IST civil dates. "FY 2026-27" = 2026-04-01 to 2027-03-31.
- **Vault start** = the start date the owner enters at set-up (any date up to today; it may fall mid-year).
- **Loan money** = disbursement, payment and reversal transactions of the company's loans. Waivers, reschedules and rollover settlements move no cash and are never counted.
- **Counts** = a loan transaction counts toward the Vault only if:
  - its `paidOn` is on or after the Vault start;
  - its loan is not cancelled;
  - for a reversal, the transaction it reverses also counts.

**Acceptance Criteria:**

*A. Access and set-up*
- [ ] A-1 The Vault is owner only. Owners reach it from the dashboard Vault card and from Settings. Collectors see no Vault entry point, card, picker or menu item at any width. A collector who deep-links to a Vault route is redirected to the dashboard.
- [ ] A-2 Before set-up, the Vault screen and the dashboard card show "Set up Vault". Set-up asks for the start date (≤ today, IST) and an opening capital per account. Cash is always present, and the owner can add bank accounts in the same flow. At least one opening amount must be > ₹0, and each amount must be ≥ ₹0. Set-up is one offline-capable write with exactly one activity entry.
- [ ] A-3 Opening capital applies as at the Vault start. An opening amount is corrected by reversing that opening entry and recording a new one, never by editing. The start date can be changed later in Vault settings (owner, one activity entry). Every figure is then recomputed from the new date.

*B. Accounts and transfers*
- [ ] B-1 Accounts are:
  - **Cash**: exactly one, created at set-up, cannot be removed;
  - any number of **bank accounts**: name 1–40 characters, unique within the company ignoring case, optional last 4 digits of the account number.
  
  The first bank account added becomes the **default bank**. The owner can change the default bank. A bank account can be archived (hidden from pickers, never deleted). Archiving is allowed only when its balance is ₹0.
- [ ] B-2 A **transfer** moves an amount (> ₹0) from one account to a different account on a date (Vault start ≤ date ≤ today). It is one immutable record with one activity entry. It changes the two account balances and **never changes total cash in hand**. Example: Cash ₹4,66,000 and HDFC ₹20,44,000 (total ₹25,10,000). After a ₹2,00,000 transfer Cash → HDFC, the balances are Cash ₹2,66,000 and HDFC ₹22,44,000, and the total is still ₹25,10,000.
- [ ] B-3 Any outflow (transfer, withdrawal, expense, lender repayment or interest, or a loan payout) that would take an account below ₹0 on its date shows a warning naming the account and its balance, but does not block the save. Loan and payment flows are never blocked by the Vault.

*C. Vault entries and reversal*
- [ ] C-1 The owner can record each entry type, each with: amount > ₹0, a date (Vault start ≤ date ≤ today), an account and an optional note (≤ 200 characters). The types and their effect:
  - **opening capital**: + (set-up only);
  - **capital added**: +;
  - **lender money received**: + (requires a lender);
  - **lender principal repaid**: − (requires a lender);
  - **lender interest paid**: − (requires a lender);
  - **owner withdrawal**: −;
  - **expense**: − (requires a category);
  - **transfer**: see B-2.
- [ ] C-2 Expense categories come preset: Fuel, Salary, Rent, Phone & internet, Travel, Bank charges, Stationery, Other. The owner can add custom category names (1–30 characters, unique ignoring case). "Other" requires a note.
- [ ] C-3 Entries are immutable: no edit and no delete for anyone. A wrong entry is corrected by a **reversal entry**, which:
  - links to the original;
  - requires a reason;
  - is dated on its own date;
  - cancels the original's effect in the same account(s), with both legs for a transfer;
  - writes one activity entry.
  
  An entry can be reversed at most once, and a reversal cannot be reversed. Example: a ₹3,000 Fuel expense from Cash, reversed, returns Cash to its earlier balance. Both rows stay visible, marked "Reversed" and "Reversal".
- [ ] C-4 Reversal across a year boundary: an entry dated 30 Mar 2027 and reversed on 2 Apr 2027 stays in FY 2026-27's closing balance. The reversal appears in FY 2027-28. A closed year is never restated.
- [ ] C-5 Every Vault form uses `FormGate`: the errors shown and the Save gate come from one list, and the inputs are frozen while a save is in flight. A test per form proves "error visible ⇔ save blocked".

*D. Capital lenders*
- [ ] D-1 The owner can add a lender with:
  - a name (required);
  - an optional phone (+91);
  - an interest rate (% per month, > 0 and ≤ 10, two decimals);
  - an interest type: **monthly on outstanding principal** or **flat on original amount**;
  - an interest due day of the month (1–31, clamped to the month length);
  - optionally, an **opening outstanding principal as at the Vault start**. This has no cash effect, because the money is already inside opening capital. For a flat lender, an original amount is also entered.
  
  Lender details can be changed with one activity entry each. A rate change applies only from the next period.
- [ ] D-2 For each lender the app derives, as of today:
  - outstanding principal = opening outstanding + received − principal repaid, net of reversals;
  - interest accrued per period and the interest due (accrued for due dates ≤ today − interest paid);
  - total interest paid (this FY and since start);
  - the next due date and amount.
  
  Interest overpaid shows as "Paid in advance ₹X". A principal repayment above the outstanding as of its date is blocked with a message.
- [ ] D-3 **Monthly-on-outstanding example:**
  - ₹10,00,000 received 1 Apr 2026 into HDFC, 1.5% per month, due day 1. Interest due 1 May 2026 is **₹15,000**.
  - ₹4,00,000 principal is repaid on 16 Jun 2026. In the period 1 Jun to 30 Jun (30 days), 15 days are at ₹10,00,000 and 15 days at ₹6,00,000, so the interest due 1 Jul 2026 is ₹7,500 + ₹4,500 = **₹12,000**.
  - From then on the interest is **₹9,000** a month.
  - Interest is prorated by days within a period and rounded half-up to the paisa once per period.
- [ ] D-4 **Flat-on-original example:**
  - ₹5,00,000 received 10 Apr 2026, 2% per month flat, due day 10. **₹10,000** is due every 10th.
  - After a ₹2,00,000 principal repayment on 10 Jul 2026, the interest due 10 Aug 2026 is still **₹10,000**.
  - If a further ₹1,00,000 is received on 10 Aug 2026, the original amount becomes ₹6,00,000 and the interest due 10 Sep 2026 is **₹12,000**.
  - Once the principal is fully repaid, no further interest accrues.
- [ ] D-5 On each lender's interest due date, the owner's device shows a local notification, e.g. "Interest due to Ramesh Capital: ₹15,000 today". It follows the existing notification settings and opens the lender's Record interest form. A lender with no outstanding principal and no interest due gets no reminder. Collectors' devices never schedule lender reminders.

*E. Loan money attributed to accounts*
- [ ] E-1 Once the Vault is set up, an **Account** picker appears for owners in four places, each defaulting as listed:
  - New loan payout: defaults to **Cash**;
  - Rollover net-cash payout: defaults to **Cash**; no picker when the net cash is ₹0;
  - Record payment: defaults by mode (Cash → Cash; UPI or Bank → default bank, or Cash if no bank account exists);
  - Combined payment: one account for the whole payment, applied to every loan's share, defaulting by mode as for Record payment.
  
  The chosen `accountId` is stored on the new transaction at creation. It is never added to or changed on an existing transaction. Reversals carry no account of their own and always use the account of the transaction they reverse.
- [ ] E-2 Before the Vault exists, and for collectors at any time, no picker is shown and no `accountId` is written. The loan and payment flows are otherwise unchanged, and their existing tests pass unmodified.
- [ ] E-3 **Fallback for transactions without `accountId`** (older records, collector payments, and records written before the Vault was set up):
  - payment with mode cash → Cash;
  - payment with mode upi or bank → the current default bank, or Cash if none exists;
  - payment with no mode → Cash;
  - **disbursements (which never have a mode) → Cash**.
  
  An `accountId` naming an account that does not exist falls back the same way. Changing the default bank re-attributes fallback records to the new default. The change dialog says so, and total cash is unchanged.
- [ ] E-4 Non-cash loan records are never counted: waivers, reschedules (₹0) and rollover settlements. A rollover counts only its net-cash disbursement on the new loan. A cancelled loan's disbursement does not count. Example: from ₹25,00,000, a ₹1,00,000 loan that is then cancelled leaves cash in hand at ₹25,00,000.

*F. Cash in hand and the financial year*
- [ ] F-1 Cash in hand is derived and never stored. Per account, it is:
  - opening capital + capital added + lender money received;
  - − loan money paid out (counting disbursements) + loan money collected (counting payments), adjusted by counting reversals;
  - − lender principal repaid − lender interest paid − withdrawals − expenses;
  - ± transfers;
  - ± Vault reversals.
  
  The total is the sum over accounts. It is computed in `lib/domain/` from the cached snapshot, with no Firestore `count()`/`sum()`, and is unit-tested with 100% branch coverage.
- [ ] F-2 **Worked example:**
  - Opening on 1 Apr 2026: Cash ₹5,00,000 + HDFC (default) ₹20,00,000 = **₹25,00,000**.
  - A loan is created: sanctioned ₹1,10,000, upfront ₹10,000, net disbursed ₹1,00,000 from Cash. Cash ₹4,00,000, total **₹24,00,000**.
  - All 10 installments of ₹11,000 are collected (6 in cash, 4 by UPI): Cash ₹4,66,000, HDFC ₹20,44,000, total **₹25,10,000**. The ₹10,000 gain equals the upfront interest.
- [ ] F-3 **Reversal of loan money:** reversing one ₹11,000 cash collection on its reversal date reduces Cash by ₹11,000 (total ₹24,99,000). A reversal of a payment dated before the Vault start has no Vault effect, even if the reversal is dated after the start.
- [ ] F-4 **Before the start date is excluded:** with Vault start 15 Sep 2026, a payment dated 14 Sep 2026 has no effect, and a payment dated 15 Sep 2026 counts. Loan payments dated on or after the start on loans disbursed before it **do** count, because that cash arrives after the start. Onboarded loans follow the same date rule (history and opening-balance payments dated before the start are excluded). Vault entries cannot be dated before the start.
- [ ] F-5 **Mid-year start:** with Vault start 15 Sep 2026, FY 2026-27 runs from 15 Sep 2026 to 31 Mar 2027. There is no earlier year in the year picker. Its opening balances are the set-up amounts.
- [ ] F-6 **Year boundary carry-forward:** each FY's opening balance per account equals the previous FY's closing balance (as at 31 Mar), with no manual close and no write. A record dated 31 Mar 2027 belongs to FY 2026-27, and one dated 1 Apr 2027 to FY 2027-28. Example: closing 31 Mar 2027 of Cash ₹2,66,000 and HDFC ₹22,44,000 gives FY 2027-28 opening balances of the same amounts. A late-synced or back-dated record in an earlier year changes that year's closing balance and every later opening balance.
- [ ] F-7 The Vault screen shows:
  - a year picker (FYs from the start's FY to the current one);
  - per-account and total opening, inflows by type, outflows by type, and closing (or "today" for the current FY);
  - the lender summary;
  - an itemised list of entries and loan money, filterable by account and type.
  
  Every figure uses `MoneyText` with tabular figures and Indian grouping.

*G. XIRR*
- [ ] G-1 XIRR is computed in `lib/domain/ledger/` (pure Dart, unit-tested), annualised on an actual/365 basis, for the window from max(FY start, Vault start) to min(FY end, today).
- [ ] G-2 **Lending view** cash flows:
  - counting disbursements (−) and counting collections (+), net of counting reversals;
  - loans open at the window start count as − their outstanding principal on that date;
  - loans open at the window end count as + their outstanding principal on that date (for upfront loans, the outstanding receivable; for interest loans, the replay's `principalAfter`);
  - loans 90 or more days overdue at the window end (using `PromiseView.effectiveOverdue`) are valued at ₹0.
- [ ] G-3 **Net-of-funding view** = the lending view's flows plus lender flows:
  - money received (+), principal repaid (−) and interest paid (−);
  - lender principal outstanding at the window start (+);
  - lender principal outstanding plus interest due at the window end (−).
  
  Capital added, withdrawals, expenses and transfers are excluded from both views.
- [ ] G-4 **Worked example** (FY 2026-27, start 1 Apr 2026, view as at 31 Mar 2027):
  - Lending: −₹1,00,000 on 1 Apr 2026, +₹60,000 on 1 Oct 2026, and the loan is open on 31 Mar 2027 with ₹50,000 outstanding (+₹50,000). **XIRR = 14.1%** (±0.1).
  - Net of funding: add a monthly lender with ₹50,000 received 1 Apr 2026 at 1% per month, repaid on 1 Oct 2026 with ₹50,000 principal and ₹3,000 interest. The flows are −₹50,000 / +₹7,000 / +₹50,000. **XIRR = 15.1%** (±0.1).
  - The same loan 90+ days overdue at 31 Mar 2027 (terminal value ₹0) gives a lending **XIRR = −63.9%** (±0.1).
  - Sanity check: −₹1,00,000 on 1 Apr 2026 and +₹1,10,000 on 1 Apr 2027 gives **10.0%**.
- [ ] G-5 When the flows have no outflow or no inflow, or the solver does not converge, the view shows "Not enough data" (not 0% and not an error). A "How is this calculated?" explainer lists the flows used, with loans excluded as 90+ days overdue listed separately.

*H. Export*
- [ ] H-1 For a chosen FY, the owner can export a **CSV** and a **PDF** Vault statement and share them through the share sheet. Both work offline from the cached data.
- [ ] H-2 Both files contain:
  - company name, FY and the period covered (a mid-year start shows the start date);
  - opening balance per account;
  - every counting entry and loan-money row: date, type, account, counterparty (lender, borrower + loan no, or category), note, in, out and recorded by;
  - totals by type;
  - closing balance per account;
  - the lender summary (outstanding, interest paid this FY, interest due);
  - both XIRR figures.
  
  Reversed and reversal rows are marked.
- [ ] H-3 CSV amounts are numeric rupees with 2 decimals (no ₹ and no grouping), dates are `yyyy-MM-dd`, the encoding is UTF-8, and there is one header row. PDF amounts use ₹ Indian grouping and tabular figures, large tables are split into 120-row chunks, and nothing is truncated (wrapping is allowed). The PDF totals equal the on-screen figures exactly.

*I. Dashboard*
- [ ] I-1 The owner dashboard shows a **Vault** card with:
  - total cash in hand today;
  - Cash vs bank split;
  - this FY's lending XIRR and net-of-funding XIRR, or "Not enough data".
  
  Tapping the card opens the Vault. Before set-up the card shows "Set up Vault". Collectors' dashboards are unchanged. The card is tested at compact and expanded widths and at 1.3× text scale.

*J. Platform, security and quality*
- [ ] J-1 Security rules: on every Vault collection (Vault settings, accounts, entries, lenders, categories), owners can read and create. Entries can never be updated or deleted by anyone. Collectors and non-members are denied **all reads and all writes**. A collector cannot write a transaction carrying `accountId`. There is a rules test for every collection × role (owner, collector, non-member). The rules are deployed before the build that uses them.
- [ ] J-2 Every Vault action (set-up, account add/edit/archive/default change, entry, transfer, reversal, lender add/edit, category add, start-date change) is one `WriteBatch` with exactly one activity doc written through `ActivityWriter`. Each new activity type is added to `ActivityType` and `firestore.rules`. Every write stamps `recordedBy`, `recordedByName`, `recordedAt` and `clientRecordedAt`, and uses client uuid v4 IDs.
- [ ] J-3 **Offline:** with the device in airplane mode, the owner can set up the Vault, record entries, transfers and reversals, and pick accounts on loans and payments. Balances, lender figures and XIRR update immediately from the local cache, pending writes are marked as pending, and everything syncs on reconnect without duplicates. Two owners recording offline on two devices both land, and nothing is lost. No `runTransaction` is used.
- [ ] J-4 Money is `int` paise throughout, "today" comes only from the IST clock, statuses use colour + label + icon, touch targets are ≥ 48dp, all colours, spacing and fonts come from tokens, and layouts survive 1.3× text scale. Compact uses full screens and bottom sheets. Expanded uses list-detail for the Vault and lenders, and dialogs or side sheets (max 560) for forms.
- [ ] J-5 Every new or changed screen is designed in Stitch project `7509627548686012595` (Nordic Ledger) **before** it is built: Vault home, set-up, accounts, entry forms, transfer, reversal, lenders list and detail, statement export, the Account picker in the four loan/payment flows, the dashboard card and the XIRR explainer. Prompts state terracotta `#C2410C`.
- [ ] J-6 `flutter analyze` is clean. All existing Flutter, rules and Storage tests pass. Loan, payment, report and dashboard figures are unchanged when no Vault exists.

**Scope:**

In scope:
- Owner-only Vault: set-up, Cash plus named bank accounts, transfers, all Vault entry types, expense categories (preset and custom), and reversal entries.
- Capital lenders with monthly-on-outstanding or flat-on-original interest, derived dues, and local interest reminders.
- An optional `accountId` on new disbursement and payment transactions, the Account picker in New loan, Rollover, Record payment and Combined payment, and the fallback rules for records without one.
- Derived cash in hand per account and FY, with automatic carry-forward, mid-year start and the start-date cut-off.
- XIRR in the lending and net-of-funding views, with an explainer.
- CSV and PDF year statement, and the dashboard Vault card.
- Firestore rules and rules tests, new activity types, and Stitch designs.

Out of scope:
- Any collector access to the Vault, or a collector Account picker.
- Backfilling `accountId` onto existing transactions (they are immutable; fallback applies).
- Bank feeds or bank-statement reconciliation, GST or tax computation, and double-entry accounting or a chart of accounts.
- Lender-facing features: lender logins, or SMS or WhatsApp to lenders. Reminders are local notifications to the owner.
- Compounding, daily-rate or tiered lender interest. Only the two interest types are supported.
- A manual year close or locking of past years.
- Excel export of the Vault statement (CSV and PDF only).
- Cloud Functions or any server-side computation.
- Charts beyond the existing ones (no new Vault chart in this run).

**Risks & Dependencies:**
- **Open question 1 (default for disbursements):** Section 0 does not say which account an older disbursement with no `accountId` belongs to, because disbursements never have a mode. This document assumes **Cash** (E-1, E-3), because doorstep payouts are usually cash and Cash always exists. Confirm at Gate 1.
- **Open question 2 (lender interest maths):** Section 0 names the two interest types but not how a part-period is handled. This document assumes:
  - daily proration within a period, with due dates on a chosen day of the month;
  - for flat interest, the "original amount" is the opening amount plus all money received (D-3, D-4).
  
  Confirm at Gate 1.
- **Open question 3 (XIRR scope):** this document assumes:
  - expenses and withdrawals are excluded from both XIRR views (G-3);
  - net of funding means lending plus lender flows only;
  - loans open at the window start enter as an outflow of their outstanding principal.
  
  Confirm at Gate 1.
- **Fallback drift:** collector payments never carry an account (collectors are denied the Vault), so UPI and Bank collections by collectors always follow the *current* default bank. Changing the default re-attributes them (E-3). Per-account balances can drift from the real bank balances when there are several banks. Total cash is unaffected.
- **Account accuracy depends on the opening figures:** a wrong start date or opening capital skews every later figure. A-3 makes correction possible, but it is manual.
- **Rules deployment:** the `accountId` on transactions and the new collections need rules changes deployed before the app build. Collector writes must stay unchanged, or field payments will fail. Use the drift check against the live ruleset (from the 2026-12-14 run).
- **Batch ordering:** set-up with many accounts, or reversals, must respect the known prod behaviour where later batches are evaluated before batch 1 lands. Keep each action in one batch.
- **Size:** about 6–7 sprints across six areas plus Stitch (Section 0). XIRR and export are planned for the later sprints.
- **Performance:** cash in hand and XIRR scan all transactions since the start on every change. Large books need the derivation to stay fast on low-end phones; measure it, as with the 120-row PDF chunking.

**Gate 1 decisions (user, 2026-12-17). Approved. These override any conflicting text above:**
- Old disbursements with no account count against **Cash**.
- **Collector payments stamp the default bank at save time:**
  - The default bank id is stored on the company doc, which collectors can read; it is not stored only inside the owner-only Vault.
  - Every UPI or bank payment that a collector (or an owner) records stores that account id.
  - Changing the default bank later never moves money that was already recorded. Only transactions with no account (from before this run) fall back to the current default.
  - The "Collectors / default bank" risk is resolved by this.
- **Lender interest:** part months are prorated by days. A flat lender's "original amount" = opening + all money received. Accepted as written.
- **XIRR:** both views exclude expenses and withdrawals. "Net of funding" = lending + lender money. Loans open at FY start count as an outflow at their outstanding principal. Accepted as written.

---

## 2. Technical Design
> Filled by: Tech Lead

**Tech Stack Detected:**
- Flutter (Android phones + tablets), Dart 3, `flutter_lints` with strict analysis.
- State: Riverpod with code generation (`@riverpod`). Navigation: `go_router` with role redirects (`lib/core/routing/app_router.dart`).
- Models: `freezed` + `json_serializable`, with enums serialised as lowercase strings.
- Firebase: Auth (Google) + Cloud Firestore with offline persistence, `WriteBatch` via `ChunkedBatch` (`lib/core/firebase/chunked_batch.dart`), and `ActivityWriter`. Rules are in `firebase/firestore.rules`, with JS rules tests in `firebase/test/*.test.js` (emulator).
- Export: `pdf` + `PdfReportTheme` (`lib/core/export/pdf_theme.dart`), `PdfReportRenderer` / `ReportExporter` (`lib/features/reports/`), with `share_plus` for sharing and `compute` isolates.
- Notifications: `flutter_local_notifications` behind `LocalNotificationGateway`. The plan is a pure function in `lib/domain/ledger/notification_plan.dart`, and `CollectionNotificationScheduler` replaces the whole plan on every change.
- Tests: `flutter_test` and `fake_cloud_firestore`, plus `test/architecture/` (domain purity, no hard-coded style).

**Architecture Decision:**

*1. Feature layout.*
The new feature `lib/features/vault/` follows the house layering:
- `data/`: `vault_repository.dart`, `lender_repository.dart`, `vault_ledger_repository.dart` (a one-shot FY load, as in `ReportRepository.load`), and `vault_statement_csv.dart` / `vault_statement_pdf.dart`.
- `application/`: the providers, `vault_exporter.dart` and `account_stamp.dart`.
- `presentation/`: screens and widgets.

All maths is pure Dart:
- `lib/domain/models/`: `vault_settings.dart`, `vault_account.dart`, `vault_entry.dart`, `vault_lender.dart`, `vault_category.dart`.
- `lib/domain/ledger/`: `financial_year.dart`, `vault_accounts.dart`, `vault_ledger.dart`, `lender_interest.dart`, `xirr.dart`, `vault_xirr.dart`, `vault_statement.dart`, `lender_notification_plan.dart`.

Nothing is stored that can be derived: balances, carry-forward, lender dues and XIRR are all computed on the device.

*2. Firestore layout (all under `companies/{cid}/`).* These are flat sibling collections, which matches the existing `contractEvents` / `promises` style.

| Path | Mutability | Purpose |
|---|---|---|
| `companies/{cid}` (existing doc) | owner update | New fields `vaultEnabled: bool` (false→true once, never back) and `defaultBankAccountId: string?`. They live on the company doc because collectors can read it, which they need for the Gate 1 stamping. Collectors learn only that a Vault exists and an opaque bank id, never names or amounts. |
| `vaultSettings/main` | owner create + update (`startOn` and stamps only) | `startOn`. A fixed id gives one settings doc per company. |
| `vaultAccounts/{accountId}` | owner create; update only `name`, `nameLower`, `last4`, `archived`, `updatedAt*` | The Cash account has the fixed id **`cash`**, so every client knows it without a read. Banks get uuid v4 ids. Accounts are never deleted. |
| `vaultEntries/{entryId}` | owner create only; **no update or delete** | Every money entry, including transfers and reversals. |
| `vaultLenders/{lenderId}` | owner create; update only `name`, `nameLower`, `phoneE164`, `rates` (append-only), `updatedAt*` | Capital lenders. |
| `vaultCategories/{categoryId}` | owner create only | Custom expense categories. The presets are code constants with fixed ids (`fuel`, `salary`, `rent`, `phone`, `travel`, `bankCharges`, `stationery`, `other`) and are never stored. |

*3. `accountId` on loan transactions (Gate 1).*
- `LedgerTransaction` gains `@JsonKey(includeIfNull: false) String? accountId`. It is written **only** on `disbursement` and `payment` txs, at creation, and never on `reversal`, `waiver`, `reschedule` or `rolloverSettlement`. Docs without the field are byte-identical to today's, so E-2 tests stay green.
- A pure `defaultAccountFor({required bool vaultEnabled, required String? defaultBankId, required TxType type, PaymentMode? mode})` in `lib/domain/ledger/vault_accounts.dart` returns:
  - `null` when the Vault is not enabled;
  - `'cash'` for a disbursement, or for mode cash or null;
  - otherwise `defaultBankId ?? 'cash'`.
- `account_stamp.dart` (`accountStampProvider`) reads `activeCompany` (`vaultEnabled`, `defaultBankAccountId`) and the role. Owners see an `AccountPickerField` pre-filled with this default. Collectors get the default silently, with no picker. Both stamp at save time.

Where the field is set in each flow:

| Flow | File(s) | Rule |
|---|---|---|
| New loan (upfront + interest) | `contract_repository.dart` `CreateContractCommand` / `CreateInterestLoanCommand` → `buildNewContractPlan` / interest plan | `accountId` on the disbursement tx. Picker on `create_contract_screen.dart`, default Cash. |
| Rollover | `rollover_repository.dart` `RolloverCommand` → the new contract's disbursement | Only when net cash > 0 (when net cash is 0 there is no disbursement tx and no picker). `rolloverSettlement` carries none. |
| Record payment | `payment_repository.dart` `RecordPaymentCommand` | Picker for owners, defaulting by mode. It re-defaults when the mode changes, unless the owner has picked an account. |
| Combined payment | `RecordCombinedPaymentCommand`, `pay_all_loans.dart` | One `accountId` copied onto every part tx of the `groupId`. |
| Onboarding (`onboardContract`, `resumeOnboarding`, `addOnboardingPayment`, `onboarding_plan.dart`) | auto-stamp, **no picker** | The disbursement gets `'cash'` and payments get `defaultAccountFor(mode)`, computed once at plan time so resumed chunks match. History before the Vault start is still excluded by date. |
| Reversals / cancel / opening-balance reversal / waiver | unchanged | No `accountId`. The Vault resolves a reversal through the original. |

- **Fallback for txs with no account (E-3, Gate 1).** `resolveTxAccount(tx, {defaultBankId, accountIds})` maps:
  - a disbursement to `cash`;
  - a payment with mode cash or null to `cash`;
  - upi or bank to the current default, or `cash`.
  
  An `accountId` naming an unknown account falls back the same way. Because new txs are stamped at save, only pre-run txs follow the current default (Gate 1).

*4. Counting rule (Section 1 definition).* A loan tx counts when **all** of these hold:
- its type is disbursement, payment or reversal;
- `paidOn >= startOn`;
- its contract's `status != cancelled`. Use `Contract.status`, **not** `tx.contractActive`, because `contractActive` is false on closed and rolled-over loans too; see `rollover_repository.dart:203`;
- for a reversal, the reversed tx is in the counting set. Its account and an opposite sign come from the original, and it is dated on the reversal's own `paidOn`.

Loan txs are read with a live query `transactions where paidOn >= startOn` (an automatic single-field index). The originals of reversals therefore come from the same set: an original that is absent was dated before the start, so its reversal does not count (F-3).

*5. Vault entry semantics.*
- `VaultEntryType` = `openingCapital`, `capitalAdded`, `lenderReceived`, `lenderPrincipalRepaid`, `lenderInterestPaid`, `withdrawal`, `expense`, `transfer`, `reversal`.
- `openingCapital` entries are always treated as dated at the **current** `startOn`, whatever their stored `on`. So a start-date change (A-3) recomputes without rewriting anything.
  - A start-date change is blocked in the client if any non-opening entry is dated before the new start. The message names the earliest such entry.
- An opening amount is corrected by reversing that opening entry and recording a new `openingCapital` entry from Vault settings ("Correct opening capital").
- A **reversal** is a `vaultEntries` doc with the deterministic id **`rev-<originalId>`**. This is a deliberate exception to "uuid v4": since `set` on an existing doc is an update and updates are denied, two owners reversing the same entry offline cannot both land. That enforces "at most once" without a transaction.
  - It copies `amountPaise`, `accountId` and `toAccountId` from the original, requires `reason` (1–200 characters), and is dated on its own `on`.
  - A reversal of a reversal is denied.
  - Its effect is the negation of the original's legs, booked on the reversal's date. This gives C-4: closed years are never restated.
- **Lender figures** treat a reversed lender entry as if it never happened (both the original and its reversal are dropped from the interest replay). **Cash** books the reversal on its own date. This difference is intentional and is documented in code.

*6. Domain functions (all pure, int paise, `CivilDate`, no clock).*
- `financial_year.dart`: `FinancialYear(startYear)` with `from` = 1 Apr and `to` = 31 Mar; `FinancialYear.of(CivilDate)`; `label` (`FY 2026-27`); `yearsBetween(startOn, today)` for the picker; `window(fy, startOn, today)` = [max(fy.from, startOn), min(fy.to, today)].
- `vault_accounts.dart`: `defaultAccountFor`, `resolveTxAccount`, `cashAccountId = 'cash'`, and `presetExpenseCategories`.
- `vault_ledger.dart`:
  - `vaultFlows({settings, accounts, entries, loanTxs, contractsById, defaultBankId})` → `List<VaultFlow>` (`date`, `accountId`, `signedPaise`, `kind`, `sourceId`, `counterparty`, `reversedBy` / `reverses` markers). This is the single source for the balances, statement and XIRR.
  - `balancesAsOf(flows, accountIds, CivilDate asOf)` → `Map<accountId, Money>` + total.
  - `vaultYear(flows, fy, startOn, today)` → `VaultYearSummary` with, per account and in total: `opening` (= the balance as of `window.from − 1 day`, which is the carry-forward with no stored close), `inByKind`, `outByKind` and `closing` (as of `window.to`).
  - `negativeBalanceWarning(flows, accountId, date, outflow)` (B-3).
  - `startDateChangeBlocker(entries, newStart)`.
- `lender_interest.dart`: `replayLender(lender, entries, {asOf})` → `LenderState`:
  - Fields: `periods` (`from`, `to`, `dueOn`, `rateBps`, `accruedPaise`), `outstandingPrincipal`, `accruedDue` (Σ accrued where `dueOn <= asOf`), `interestPaid` (total, plus `paidInFy(fy)`), `interestDue = max(0, accruedDue − paid)`, `paidInAdvance = max(0, paid − accruedDue)`, `nextDue` (date + projected amount), and `maxRepayable(on)`.
  - Periods are `[due(k−1), due(k))`, where due dates are `dueDay` clamped to the month length. Accrual starts at `startOn` for the opening principal and on the receipt date for money received.
  - Period interest = roundHalfUp(Σ over the days d in the period of `base(d) × rateBps`, ÷ (10000 × periodDays)), in **integer** arithmetic and rounded once per period.
  - `base(d)` for **monthly on outstanding** = the outstanding principal at the end of day d (a repayment on 16 Jun counts at the new principal from 16 Jun, which matches D-3).
  - For **flat** = opening original + Σ received to day d, while the outstanding principal is > 0, else 0 (D-4).
  - `rateBps` is hundredths of a percent per month (1.5% → 150; max 1000). The rate for a period is the last `rates[]` entry with `from <= period.from`.
- `xirr.dart`: `xirr(List<DatedFlow>)` → `XirrResult { double? rate; XirrStatus status (ok | notEnoughData | noConvergence) }`.
  - Flows are summed per date. Time is `(d − d0) / 365` (actual/365). Money stays int paise until the solver boundary; only the rate is a `double`.
  - It needs at least one flow < 0 and one > 0, else `notEnoughData`.
  - Newton starts from 0.1, with at most 50 iterations, and stops when |Δr| < 1e-9 and r > −1.
  - Otherwise it falls back to bisection on [−0.999999, hi], where hi doubles from 1 up to 1e6 until the sign changes, with at most 200 iterations and a bracket width < 1e-9.
  - If no bracket is found the result is `noConvergence`. The UI shows both non-ok statuses as "Not enough data".
- `vault_xirr.dart`: `vaultXirrFlows(...)` → `XirrInputs { lending, netOfFunding, excludedOverdueLoans, explainerRows }` for `window(fy, startOn, today)`:
  - **Lending flows:**
    - the counting loan flows inside the window (all accounts summed; reversals net);
    - each loan disbursed before `window.from` and open at `window.from − 1` contributes −value at `window.from`;
    - each loan open at `window.to` contributes +value at `window.to`.
  - **Value** = `projectAny(contract, installments, txs paidOn ≤ date, events, today: date).outstanding` for upfront loans, or `projectInterestLoan(...).principalAfter` for interest loans.
  - A loan whose oldest `effectiveOverdueRows` row (with the `PromiseView` built from promises recorded ≤ `window.to`) is ≥ 90 days old at `window.to` is valued at ₹0 and listed in `excludedOverdueLoans`.
  - **Net of funding** = lending plus, for each lender:
    - received (+), principal repaid (−) and interest paid (−) inside the window;
    - + outstanding at `window.from`;
    - −(outstanding + `interestDue`) at `window.to`.
  - Capital added, withdrawals, expenses and transfers are never included.
- `vault_statement.dart`: `buildVaultStatement({company, fy, summary, flows, accounts, lenders, categories, xirr, namesByUid})` → `VaultStatement`:
  - `header` (company, FY label, period from/to), `openingByAccount`, `rows` (`date`, `typeLabel`, `accountName`, `counterparty`, `note`, `inPaise`, `outPaise`, `recordedByName`, `marker`: none / reversed / reversal), `totalsByType`, `closingByAccount`, `lenderSummary` (outstanding, interest paid this FY, interest due), and `xirrLending` / `xirrNet`.
  - A transfer is two rows (the out leg and the in leg). The totals are built from the same `VaultYearSummary`, so they equal the screen exactly.
- `lender_notification_plan.dart`: `planLenderNotifications({prefs, today, nowMinuteOfDay, lenders: List<LenderState>, companyId, companyName})` → `PlannedNotification`s with the new `NotificationKind.lenderInterest`, id base **3000+n**, firing at the digest time on each lender's due date within the window. A lender with no outstanding principal and no due interest gets none.

*7. Data, application and UI.*
- `FirestorePaths` gains `vaultSettings`, `vaultAccounts`, `vaultEntries`, `vaultLenders` and `vaultCategories`.
- **Repositories.** Each method is **one `WriteBatch`** (through `ChunkedBatch` with an empty spill, so it asserts ≤ 450 ops) plus exactly one `ActivityWriter` doc. Every doc carries an `activityId`, `recordedBy`, `recordedByName`, `recordedAt` (serverTimestamp), `clientRecordedAt`, `deviceId` and `schemaVersion`.
  - `VaultRepository`: `setUp` (settings + Cash + banks + opening entries + company `vaultEnabled` / `defaultBankAccountId` + activity; at most 20 banks at set-up), `addAccount`, `editAccount`, `archiveAccount` (guard: balance == ₹0, from the caller's derived balance), `setDefaultBank` (company doc + activity), `recordEntry`, `recordTransfer`, `reverseEntry`, `addCategory`, `changeStartDate` and `correctOpening`.
  - `LenderRepository`: `addLender` and `editLender` (a rate change appends `{from: next period start after today, rateBps}`).
- **Providers** (`vault_providers.dart`):
  - live owner-only streams `vaultSettings`, `vaultAccounts`, `vaultEntries`, `vaultLenders` and `vaultCategories` (they are **not** subscribed when `currentRole != owner`, so collectors never issue a denied listener);
  - `vaultLoanTransactions` (`paidOn >= startOn`);
  - `vaultFlowsProvider` and `vaultYearSummaryProvider(fy)`;
  - `lenderStatesProvider`.
  
  For XIRR, `VaultLedgerRepository.load(cid, fy)` does one fetch (server first, cache when offline, mirroring `ReportRepository`) of the contracts open in or flowing into the window, with their installments, txs, events and promises. `vaultXirrProvider(fy)` runs `vaultXirrFlows` + `xirr` in `compute` and re-runs when `vaultLoanTransactions` / `vaultEntries` change (debounced, as in the notification scheduler).
- **ActivityType** gains 12 types, all primary category `money` and all owner-only, each added to both `activity_event.dart` and the `firestore.rules` `activityTypes()` / `primaryCategory()`: `vaultSetUp`, `vaultStartChanged`, `vaultAccountAdded`, `vaultAccountEdited`, `vaultAccountArchived`, `vaultDefaultBankChanged`, `vaultEntryRecorded` (`meta.entryType`, `meta.accountId`), `vaultTransferRecorded`, `vaultEntryReversed`, `lenderAdded`, `lenderEdited` and `vaultCategoryAdded`. `ActivitySubjectKind` gains `vault` and `lender`. Builders go in `activity_builder.dart`; labels and icons go in `activity_visuals.dart`.
- **Routes** (all behind a pure `vaultRedirect(role)` → home for collectors): `/vault`, `/vault/setup`, `/vault/settings`, `/vault/lenders`, `/vault/lenders/:id` and `/vault/lenders/:id/interest` (the notification deep link).
  - Entry points: the dashboard `VaultCard` and a Settings `vault_settings_group.dart` tile, both owner-only.
  - Compact uses full screens + `AdaptiveSheet`. Expanded uses `ListDetailLayout` (the Vault summary / itemised list; the lenders list / detail) and dialogs or side sheets (max 560) for forms.
  - Every form uses `FormGate`.
- **Notifications.** `NotificationPrefs` gains `@Default(true) bool lenderReminderEnabled`, shown only to owners with a Vault. `CollectionNotificationScheduler` also listens to `lenderStatesProvider` and the role, and **merges** `planLenderNotifications` into the single `replaceAll` (the gateway replaces everything, so the plans must not be scheduled separately). Collectors and companies without a Vault plan none.
- **Export.** `VaultExporter` reuses `ReportExporter`'s share and isolate pattern (`ShareFileFn`, `loadBundledPdfFonts`, `compute`). The PDF uses `PdfReportTheme`, with tables in 120-row chunks and wrapping cells. The CSV uses a new `lib/core/export/csv_writer.dart` (RFC 4180 quoting, UTF-8 with BOM, CRLF, one header row, amounts as `12345.67`, dates as `yyyy-MM-dd`). File names are `NordicLedger_Vault_<company>_FY2026-27.{csv,pdf}`.

**Component Breakdown:**

| Component | Responsibility | Owner (skill) | Depends On |
|-----------|---------------|-------|------------|
| Stitch Vault designs | All Vault screens + Account picker + dashboard card + XIRR explainer, compact + expanded, in project 7509627548686012595 | `kani-orchestrator:role-ui-team` | none |
| Vault domain models + FY + account resolution | freezed models, `LedgerTransaction.accountId`, `Company` fields, `financial_year.dart`, `vault_accounts.dart` | `kani-orchestrator:role-ui-team` | none |
| Cash-in-hand engine | `vault_ledger.dart`: counting, flows, balances as of a date, FY summary + carry-forward, warnings | `kani-orchestrator:role-ui-team` | Vault domain models |
| Firestore rules | Vault collections, company fields, tx `accountId`, activity types, rules tests | `kani-orchestrator:role-database-admin` | Vault domain models |
| Vault data + application | `FirestorePaths`, `VaultRepository`, activity types/builders, providers | `kani-orchestrator:role-ui-team` | Rules, Cash-in-hand engine |
| Vault UI | routes, set-up, home, entry / transfer / reversal forms, accounts + settings | `kani-orchestrator:role-ui-team` | Stitch, Vault data |
| Account picker in loan/payment flows | `accountId` through create, rollover, record, combined payment and onboarding | `kani-orchestrator:role-ui-team` | Vault data, Rules |
| Lender engine | `lender_interest.dart` | `kani-orchestrator:role-ui-team` | Vault domain models |
| Lender data + UI + reminders | `LenderRepository`, lender screens, `lender_notification_plan.dart`, scheduler merge | `kani-orchestrator:role-ui-team` | Lender engine, Vault UI |
| XIRR engine + views | `xirr.dart`, `vault_xirr.dart`, `VaultLedgerRepository`, XIRR panel + explainer, dashboard card | `kani-orchestrator:role-ui-team` | Cash-in-hand engine, Lender engine |
| Statement export | `vault_statement.dart`, `csv_writer.dart`, CSV/PDF renderers, `VaultExporter` | `kani-orchestrator:role-ui-team` | XIRR, Lender engine |
| Release hygiene | CLAUDE.md, rules deploy, full test suite, performance check | `kani-orchestrator:role-database-admin` | all |

**API Contracts (if applicable):** No HTTP API (no Cloud Functions). The contracts are the Firestore document shapes below, plus the pure-Dart signatures in the Architecture Decision.

**Data Models (if applicable):**

Collection: `companies/{cid}` (existing; new fields)
- `vaultEnabled`: bool (absent = false) — set to true in the set-up batch only; the rules forbid true→false.
- `defaultBankAccountId`: string | null — must name an existing, unarchived `vaultAccounts` doc with `kind == 'bank'` (checked with `getAfter`); owner-write only (the existing owner branch, plus the new constraint).

Collection: `companies/{cid}/vaultSettings` (doc id `main`)
- `startOn`: string `yyyy-MM-dd` — the Vault start, ≤ IST today.
- `activityId`, `recordedBy`, `recordedByName`, `recordedAt`, `clientRecordedAt`, `deviceId`, `schemaVersion`.

Collection: `companies/{cid}/vaultAccounts` (id `cash` or uuid v4)
- `kind`: `'cash' | 'bank'` — `cash` only for id `cash`.
- `name`: string 1–40; `nameLower`: string — uniqueness (ignoring case) is checked in the client and repository.
- `last4`: string? `^[0-9]{4}$`.
- `archived`: bool — banks only; the client checks that the balance is ₹0.
- stamps + `activityId` (create), `updatedAt` / `updatedBy` (edit).

Collection: `companies/{cid}/vaultEntries` (uuid v4; a reversal uses `rev-<originalId>`)
- `type`: `openingCapital | capitalAdded | lenderReceived | lenderPrincipalRepaid | lenderInterestPaid | withdrawal | expense | transfer | reversal`
- `amountPaise`: int > 0
- `on`: string `yyyy-MM-dd` — ≥ `vaultSettings.startOn` (`getAfter`) and not after IST tomorrow. For `openingCapital`, it must equal `startOn`.
- `accountId`: string — exists in `vaultAccounts` (`existsAfter`). The source account for a transfer.
- `toAccountId`: string? — transfer only; it exists and is not `accountId`.
- `lenderId`: string? — required for the three lender types (`existsAfter`).
- `categoryId`: string? — required for `expense`: a preset id or `existsAfter vaultCategories`. `other` requires a `note`.
- `note`: string? ≤ 200
- `reversesEntryId`: string? — reversal only. The doc id must be `'rev-' + reversesEntryId`, the original must exist and must not be a reversal, and `amountPaise`, `accountId` and `toAccountId` must equal the original's.
- `reason`: string? 1–200 — required for a reversal.
- `activityId`: string — the activity created in the same batch with the matching type (`getAfter`, the `contractEvents` pattern).
- `recordedBy`, `recordedByName`, `recordedAt` (== `request.time`), `clientRecordedAt`, `deviceId`, `schemaVersion`.

Collection: `companies/{cid}/vaultLenders` (uuid v4)
- `name`: string 1–60; `nameLower`; `phoneE164`: string? `^[+]91[6-9][0-9]{9}$`.
- `interestType`: `monthlyOnOutstanding | flatOnOriginal` — **fixed at creation**.
- `dueDay`: int 1–31 — **fixed at creation**.
- `rates`: list of `{from: 'yyyy-MM-dd', rateBps: int 1..1000}`, size 1–60. On update, the old list must be a prefix of the new list and exactly one entry may be added (append-only).
- `openingPrincipalPaise`: int ≥ 0; `openingOriginalPaise`: int ≥ 0 (flat only; must be ≥ the opening principal).
- stamps + `activityId`; `updatedAt` / `updatedBy` on edit.

Collection: `companies/{cid}/vaultCategories` (uuid v4)
- `name`: 1–30; `nameLower`; stamps + `activityId`. Immutable.

Collection: `companies/{cid}/transactions` (existing; new optional field)
- `accountId`: string? — allowed only when `type in ['disbursement','payment']`. It must be `'cash'` or `exists(vaultAccounts/$(accountId))`, which may be archived. This check applies to **owners and collectors alike**. Collectors are deliberately **not** required to match the *current* `defaultBankAccountId`: a collector working offline with a stale cached company doc must never have a payment rejected at sync. The `exists()` check runs with rule privileges, so collectors still cannot read Vault docs.

Collection: `companies/{cid}/activity` (existing)
- 12 new `type` values (listed above), `subjectKind` gains `vault` and `lender`, and every new type goes through the owner-only branch.

**Non-Functional Requirements:**
- **Security:**
  - Every `vault*` collection allows `read` and `create` only for `owner(cid)`, with the update rules above. Collectors and non-members are denied every read and write, including `get` on `vaultSettings/main` (rules tests for each collection × owner / collector / non-member × get / list / create / update / delete).
  - Company doc: `vaultEnabled` cannot go true→false, and `defaultBankAccountId` is validated.
  - Tx rules: `accountId` is type-limited and must exist. A collector payment with `'cash'` or the default bank passes. A collector reversal or waiver with `accountId` is denied. A tx with an unknown id is denied.
  - Router: `vaultRedirect` sends collectors to the dashboard. Vault providers are not watched for collectors.
- **Error handling:**
  - Repository guards throw `AppFailure` with user messages: "Name already used", "Archive only when the balance is ₹0", "More than the ₹X outstanding to <lender>", "Entries exist before <date>: reverse them first", "Already reversed".
  - A negative balance is a non-blocking warning naming the account and its balance (B-3).
  - Offline writes return `WriteOutcome.queued` → "Saved · will sync". A reversal that loses the `rev-` race surfaces through the existing failure mapping on reconnect.
  - XIRR with no data shows "Not enough data". A loan whose docs are missing from the FY load is skipped and logged, not thrown.
- **Performance:**
  - `vaultFlows` + `vaultYear` run synchronously, are memoised per input identity, and must take < 150 ms for 5,000 txs on a mid-range device.
  - XIRR valuation (two projections per loan open at a window edge) and the statement run in `compute`, with a progress indicator. The budget is < 3 s for 500 loans / 20,000 txs.
  - The PDF is chunked at 120 rows.
  - No Firestore `count()` / `sum()`. Only the automatic single-field indexes are needed (`paidOn`, `on`); `firestore.indexes.json` does not change unless the emulator says otherwise.
- **Quality:**
  - int paise, the IST clock only, `MoneyText` with tabular figures, tokens only, status shown as colour + label + icon, ≥ 48dp targets, 1.3× text scale.
  - 100% branch coverage on `financial_year.dart`, `vault_accounts.dart`, `vault_ledger.dart`, `lender_interest.dart`, `xirr.dart`, `vault_xirr.dart`, `vault_statement.dart` and `lender_notification_plan.dart`, with every worked example in B-2, C-3, C-4, D-3, D-4, E-4, F-2 to F-6 and G-4 as a named test.
  - Existing loan, payment, report and dashboard tests pass **unmodified** (E-2, J-6).

**Assignable Tasks:**

| # | Task Name | Owner (skill) | Depends On |
|---|-----------|-------|------------|
| 1 | **Stitch design first** (project 7509627548686012595, Nordic Ledger design system; every prompt states terracotta `#C2410C` and "no ALL CAPS, tabular figures"). Screens, compact + expanded tablet variant of each: Vault home (account balance cards + Cash in hand total + FY switcher + in/out by type + itemised list with account/type filters); Set-up (start date + opening per account + add bank); Add entry (type chips, account, lender/category, note) and Transfer; Reversal sheet; Accounts & Vault settings (default bank dialog with the re-attribution note, archive, start date, categories); Lender list + Lender detail (outstanding, due, paid, periods, Record interest/principal); XIRR / year summary panel + "How is this calculated?" explainer; Statement export bar; dashboard Vault card (incl. "Set up Vault" state); the Account picker as it appears in New loan, Rollover, Record payment and Combined payment. Load the `dataviz` skill for the summary panel. Verify each screen by downloading its HTML (an `edit_screens` call that returns no new ID did not persist). Record the screen IDs in Section 4 | `kani-orchestrator:role-ui-team` | none |
| 2 | Domain models + resolution: freezed `VaultSettings`, `VaultAccount` (`VaultAccountKind`), `VaultEntry` (`VaultEntryType`), `VaultLender` (`LenderInterestType`, `LenderRate`), `VaultCategory`; lowercase enum JSON; `LedgerTransaction.accountId` (`includeIfNull: false`); `Company.vaultEnabled` / `defaultBankAccountId`; `financial_year.dart`; `vault_accounts.dart` (`cashAccountId`, presets, `defaultAccountFor`, `resolveTxAccount`). 100% branch tests, including the E-3 fallback table, and a JSON round-trip proving a tx without an account serialises exactly as before | `kani-orchestrator:role-ui-team` | none |
| 3 | Cash-in-hand engine `vault_ledger.dart`: counting rule (`Contract.status`, not `contractActive`), `vaultFlows`, `balancesAsOf`, `vaultYear` (opening = carry-forward as of window.from − 1, in/out by kind, closing), opening entries at the current `startOn`, Vault reversal legs on the reversal date, transfer legs, `negativeBalanceWarning`, `startDateChangeBlocker`. 100% branch tests with B-2, C-3, C-4, E-4, F-2, F-3, F-4, F-5, F-6 as named tests | `kani-orchestrator:role-ui-team` | Task 2 |
| 4 | Firestore rules: the five `vault*` collections (shapes, owner-only read/create, update allow-lists, `rev-` reversal id + original checks, `activityId` `getAfter` pairing, `startOn` bound), company `vaultEnabled` / `defaultBankAccountId` constraints, tx `accountId` validation (type-limited, `cash` or existing account, both roles), 12 activity types + `vault` / `lender` subject kinds. Rules tests for every collection × owner / collector / non-member × read / write; collector stamped payment allowed; collector reversal with `accountId` denied; replay the exact Dart maps from Task 2 as fixtures | `kani-orchestrator:role-database-admin` | Task 2 |
| 5 | Vault data layer: `FirestorePaths` additions, converters, `VaultRepository` (setUp, addAccount, editAccount, archiveAccount, setDefaultBank, recordEntry, recordTransfer, reverseEntry, addCategory, changeStartDate, correctOpening); each one `WriteBatch` + one `ActivityWriter` doc + full stamps; `ActivityType` / `ActivitySubjectKind` additions, builders in `activity_builder.dart`, feed labels/icons. `fake_cloud_firestore` tests: one activity per action, guards, offline-queued outcome | `kani-orchestrator:role-ui-team` | Tasks 3, 4 |
| 6 | Vault application layer: owner-gated providers (`vaultSettings`, `vaultAccounts`, `vaultEntries`, `vaultCategories`, `vaultLoanTransactions` since `startOn`, `vaultFlowsProvider`, `vaultYearSummaryProvider(fy)`, `vaultYearsProvider`), `accountStampProvider` (role + company fields → default / picker visibility). Tests: collectors never subscribe; balances update from a cached write before the server ack | `kani-orchestrator:role-ui-team` | Task 5 |
| 7 | Vault UI 1: routes + `vaultRedirect` (unit-tested), Settings tile + dashboard entry stub, Set-up screen (FormGate, ≥ 1 amount > 0), Vault home (FY switcher, per-account + total opening / in / out / closing, itemised list with filters, Reversed / Reversal markers, pending-sync marks), `ListDetailLayout` on expanded. Widget tests at 360 / 1024 widths and 1.3× | `kani-orchestrator:role-ui-team` | Tasks 1, 6 |
| 8 | Vault UI 2: Add entry sheet (every type except lender types; categories + "Other" requires note), Transfer sheet, Reversal sheet (reason), Vault settings (accounts add/edit/archive, default-bank change dialog with the re-attribution note, start-date change with blocker, correct opening capital, add category). Every form uses FormGate with an "error visible ⇔ save blocked" test, plus a B-3 warning test; dialogs or side sheets ≤ 560 on expanded | `kani-orchestrator:role-ui-team` | Task 7 |
| 9 | Account picker in loan/payment flows: `accountId` through `CreateContractCommand`, `CreateInterestLoanCommand`, `RolloverCommand` (net cash > 0 only), `RecordPaymentCommand`, `RecordCombinedPaymentCommand` (copied to every part), onboarding auto-stamp (computed once at plan time); `AccountPickerField` for owners (lists unarchived accounts, re-defaults on mode change until touched); collectors stamp silently. Tests: E-1, E-2 (no field before set-up; existing tests unchanged), the collector stamp, the combined parts sharing one account | `kani-orchestrator:role-ui-team` | Tasks 1, 4, 6 |
| 10 | Lender engine `lender_interest.dart`: period calendar with due-day clamping, integer day-prorated accrual rounded half-up once per period, both interest types, rate schedule effective from the next period, opening principal/original, reversed entries dropped, `interestDue` / `paidInAdvance` / `paidInFy` / `nextDue` / `maxRepayable`. 100% branch tests with D-3 and D-4 as named tests plus 31st-of-month, leap-year and full-repayment cases | `kani-orchestrator:role-ui-team` | Task 2 |
| 11 | Lenders data + UI: `LenderRepository` (add, edit with rate append; one batch + activity), `lenderStatesProvider`, Lenders list + Lender detail (`ListDetailLayout`), Add / Edit lender form, Record money received / principal repaid (blocked above `maxRepayable`) / interest paid forms via `VaultRepository.recordEntry`, lender summary on the Vault home. FormGate tests, widget tests at compact / expanded / 1.3× | `kani-orchestrator:role-ui-team` | Tasks 8, 10 |
| 12 | Lender reminders: `NotificationKind.lenderInterest`, `lender_notification_plan.dart` (id base 3000, digest time, no reminder when nothing is outstanding or due), `NotificationPrefs.lenderReminderEnabled` + an owner-only settings toggle, scheduler merges both plans into one `replaceAll`, deep link `/vault/lenders/:id/interest`. Tests: plan unit tests (100%), collector / no-Vault schedules none, tapping opens the Record interest form | `kani-orchestrator:role-ui-team` | Task 11 |
| 13 | XIRR engine: `xirr.dart` (per-date aggregation, actual/365, Newton + bisection fallback, statuses) and `vault_xirr.dart` (lending + net-of-funding flows for the window, edge valuations via `projectAny` / `principalAfter`, 90+ day exclusion via `PromiseView.effectiveOverdue`, explainer rows). 100% branch tests with all four G-4 figures (±0.1) and G-5 | `kani-orchestrator:role-ui-team` | Tasks 3, 10 |
| 14 | XIRR in the app: `VaultLedgerRepository.load(cid, fy)` (server first, cache offline), `vaultXirrProvider(fy)` in `compute` with debounced refresh, XIRR panel on the Vault home + "How is this calculated?" explainer (flows used, excluded loans listed separately), dashboard `VaultCard` (owner only; cash in hand, Cash vs bank split, both XIRRs or "Not enough data", "Set up Vault" state). Widget tests at compact / expanded / 1.3×, with the collector dashboard unchanged | `kani-orchestrator:role-ui-team` | Tasks 7, 11, 13 |
| 15 | Statement domain + CSV: `vault_statement.dart` (header, opening, rows with markers and counterparties, transfer as two legs, totals by type, closing, lender summary, both XIRRs) and `lib/core/export/csv_writer.dart`; `vault_statement_csv.dart`. Tests: H-2 / H-3 content; totals equal `vaultYear` exactly; mid-year start header | `kani-orchestrator:role-ui-team` | Tasks 3, 10, 13 |
| 16 | Statement PDF + share: `vault_statement_pdf.dart` on `PdfReportTheme` (₹ Indian grouping, tabular figures, 120-row chunks, wrapping, no truncation), `VaultExporter` (share_plus, isolate, file names), export bar on the Vault home for the selected FY, working offline. Tests: PDF renders large books; totals match the screen | `kani-orchestrator:role-ui-team` | Tasks 14, 15 |
| 17 | Release hygiene: add the Vault rules to CLAUDE.md (collections, `cash` id, `rev-` reversal id, `accountId` stamping + fallback, owner-only, derived-never-stored); measure `vaultFlows` / XIRR on a 5,000-tx / 500-loan fixture against the budgets; run the full `flutter analyze`, `flutter test`, `cd firebase && npm test`; run the drift check against the live ruleset; deploy `firestore:rules` **before** any build containing Task 9 (with the user's go-ahead) | `kani-orchestrator:role-database-admin` | Tasks 1–16 |

---

## 3. Sprint Plan
> Filled by: Scrum Master

**Sprint Breakdown:**

| Sprint | Tasks (# from Section 2) | Owner(s) | Depends On (Sprint #) | Status | Sprint Goal |
|--------|---------------------------|----------|------------------------|--------|-------------|
| 1 | 1 Stitch design first · 2 Domain models + resolution · 3 Cash-in-hand engine `vault_ledger.dart` | ui-team | none | passed | Every Vault / lender / XIRR / statement screen exists in Stitch (compact + expanded) for review, and `flutter test` proves the models, FY maths, account fallback (E-3) and the cash-in-hand worked examples (B-2, C-3, C-4, E-4, F-2 to F-6) at 100% branch coverage. |
| 2 | 4 Firestore rules + rules tests · 5 Vault data layer (`VaultRepository`, activity types) · 6 Vault application layer (owner-gated providers, `accountStampProvider`) | database-admin, ui-team | 1 | passed (rules deployed 2026-12-18) | `cd firebase && npm test` passes every vault collection × owner / collector / non-member case and the tx `accountId` checks, and repository / provider tests show one batch + one activity per action, collectors never subscribing, and balances updating from a cached write; the rules are ready for this sprint's deploy approval. |
| 3 | 7 Vault UI 1 (routes, set-up, Vault home) · 8 Vault UI 2 (add entry, transfer, reversal, Vault settings) | ui-team | 2 | passed | On the emulator an owner can set up the Vault, add entries, transfer, reverse, manage accounts / default bank / start date / categories, and see per-account and total opening / in / out / closing per FY; a collector sees no Vault. |
| 4 | 9 Account picker in New loan / Rollover / Record payment / combined payment / onboarding | ui-team | 2, 3 | passed | On the emulator an owner picks an account when lending or collecting (collectors stamp silently), the money shows in that account's balance on the Vault home, and with no Vault set up the loan flows look and test exactly as before (E-1, E-2). |
| 5 | 10 Lender engine `lender_interest.dart` · 11 Lenders data + UI · 12 Lender reminders | ui-team | 3 | passed | On the emulator an owner adds a lender, records money received / interest paid / principal repaid (blocked above `maxRepayable`), sees interest due and next due (D-3, D-4 as named tests), and gets a lender-interest reminder that deep-links to the Record interest form. |
| 6 | 13 XIRR engine (`xirr.dart`, `vault_xirr.dart`) · 14 XIRR in the app (panel, explainer, dashboard `VaultCard`) | ui-team | 4, 5 | passed | Unit tests hit all four G-4 figures (±0.1) and G-5, and on the emulator the owner sees both XIRRs (or "Not enough data") with the "How is this calculated?" explainer and the dashboard Vault card, while the collector dashboard is unchanged. |
| 7 | 15 Statement domain + CSV · 16 Statement PDF + share · 17 Release hygiene (CLAUDE.md rules, performance fixture, full analyze / test / rules suite, drift check) | ui-team, database-admin | 6 | passed | On the emulator the owner exports the selected FY's statement as CSV and PDF (offline too) with totals equal to the screen, and the full `flutter analyze`, `flutter test`, rules tests, performance budgets and live-ruleset drift check all pass. |

**Total sprints:** 7

**Testing Strategy:** per-sprint

**Chunking notes:**
Task 1 leads Sprint 1 alongside the pure-Dart foundations, so the UI sprints build against approved designs. All Firestore rules (Task 4, which also covers lenders and the tx `accountId`) sit in Sprint 2 with the repository and rules tests that exercise them, so the one rules deploy is approved there, before any sprint whose emulator test needs it. This brings forward Task 17's "deploy before Task 9" step; Task 17 keeps the final drift check. Sprint 2 has no UI and is verified with `flutter test` + `npm test`. Every later sprint adds an owner flow you can see on the emulator, and the lender, XIRR and statement slices each pair the engine with its UI, so no sprint ships an engine with no screen or a screen with no data.

---

## 4. Implementation Log
> Filled by: Team Members + Module Lead, one `### Sprint N` subsection appended per sprint — never overwritten

### Sprint 1
**Sprint Goal:** Every Vault / lender / XIRR / statement screen exists in Stitch (compact + expanded) for review, and `flutter test` proves the models, FY maths, account fallback (E-3) and the cash-in-hand worked examples (B-2, C-3, C-4, E-4, F-2 to F-6) at 100% branch coverage.

**kani-orchestrator:role-ui-team — Vault models + cash-in-hand engine:**

Files created/modified:
- `lib/domain/models/vault_settings.dart` — `VaultSettings` (id defaults to `main`, `startOn`, stamps).
- `lib/domain/models/vault_account.dart` — `VaultAccount` + `VaultAccountKind` (cash | bank), `archived`, `last4`, `isCash`.
- `lib/domain/models/vault_entry.dart` — `VaultEntry` + `VaultEntryType` (9 types, `isLender`), `amountPaise`, `on`, `reversalIdFor(id)` = `rev-<id>`.
- `lib/domain/models/vault_lender.dart` — `VaultLender`, `LenderInterestType`, `LenderRate {from, rateBps}`, `openingPrincipalPaise` / `openingOriginalPaise`.
- `lib/domain/models/vault_category.dart` — `VaultCategory` (custom categories only).
- `lib/domain/models/ledger_transaction.dart` — `@JsonKey(includeIfNull: false) String? accountId`.
- `lib/domain/models/company.dart` — `vaultEnabled` (default false) and `defaultBankAccountId`, both `includeToJson: false`.
- `lib/domain/models/models.dart`, `lib/domain/ledger/ledger.dart` — barrel exports.
- `lib/domain/ledger/financial_year.dart` — `FinancialYear` (`of`, `from`/`to`, `label`, `compactLabel`, `contains`, `yearsBetween`), `DateWindow`, `vaultWindow(fy, startOn, today)`.
- `lib/domain/ledger/vault_accounts.dart` — `cashAccountId`, `otherCategoryId`, `presetExpenseCategories` / `presetExpenseCategory(id)`, `defaultAccountFor`, `resolveTxAccount`.
- `lib/domain/ledger/vault_ledger.dart` — `VaultFlowKind`, `VaultFlow`, `vaultFlows`, `balancesAsOf` → `VaultBalances`, `vaultYear` → `VaultYearSummary` / `VaultYearFigures`, `negativeBalanceWarning`, `startDateChangeBlocker`.
- `test/domain/vault/` — `vault_fixtures.dart`, `vault_models_test.dart`, `financial_year_test.dart`, `vault_accounts_test.dart` (E-3 table), `vault_ledger_test.dart` (B-2, C-3, C-4, E-4, F-2…F-6 named). 73 new tests; 100% line + branch coverage on every new hand-written file (and their `.g.dart`).

Key decisions:
- Enums serialise as their Dart name (lowerCamel), like every other enum in the app (`openingCapital`, `monthlyOnOutstanding`).
- `Company.vaultEnabled` / `defaultBankAccountId` are read-only in the model (`includeToJson: false`), so company create docs keep their exact shape. Task 5's set-up / default-bank methods must write them as explicit field updates.
- A tx without `accountId` serialises to exactly the old key set (asserted against a literal map).
- `defaultAccountFor` also returns null for any type other than disbursement / payment, so a careless call on a reversal or waiver can never stamp one.
- `resolveTxAccount` treats `cash` as always known, and an unknown *default bank* id falls back to Cash, like an unknown stamped id.
- **Opening in `vaultYear`:** opening = every flow before the window **plus** `openingCapital` flows dated on `window.from`. With only "balance as of from − 1", the start's FY would open at ₹0 and list the set-up capital as an inflow, which contradicts F-5 ("its opening balances are the set-up amounts"). `openingCapital` therefore never appears in `inByKind`. The invariant opening + in − out = closing is tested.
- In / out buckets are by sign per kind: a transfer appears in both `inByKind[transfer]` and `outByKind[transfer]`. Reversals have their own kinds (`vaultReversal`, `loanReversal`) and are not netted into the original's kind, so a closed year is never restated (C-4).
- Non-opening Vault entries dated before `startOn` are ignored (they can only arrive from a stale device), and a Vault reversal counts only when its original counts, mirroring F-3 for loan txs.
- A loan tx whose contract is missing from `contractsById` is counted (the cash moved); only an explicit `status == cancelled` excludes it.
- A loan reversal takes the original's amount, account and opposite sign. Only the first reversal of a tx or entry counts (defensive; the `rev-` id already prevents doubles).
- `startDateChangeBlocker` exempts reversed entries and reversals of ordinary entries (both drop out together, so reversing really clears the block), but a reversal of opening capital dated before the new start still blocks.
- Flow order is date → opening first → `clientRecordedAt` → id → insertion (transfer out-leg before in-leg), so the itemised list is deterministic.
- Each `VaultFlow` carries its source `entry` or `tx`, so the statement (Task 15) gets counterparty, note and recorder without a second lookup.

Known limitations:
- Section 2 names the window function `window(fy, startOn, today)`. It is `vaultWindow(...)` here, to avoid a bare `window` identifier.
- `vaultYear` takes an optional `accountIds:` so accounts with no flows still get a row. That parameter is not in the Section 2 signature.
- Memoisation per input identity (NFR) is left to the providers (Task 6); the engine is a plain pure function.
- An empty window (a FY wholly before the start or after today) reports opening = closing = the balance at the window's end, with no in / out. The year picker never offers such a year.

**Stitch — Vault design (Task 1):**

How it was done: the first ui-team attempt was stopped. 10 of its 13 `generate_screen_from_text` calls hit the client timeout, and a timed-out screen never appears in `list_screens` / project `screenInstances`, so it could not be found or verified (the project already holds duplicate P5 / P6 screens from older retries; this attempt may have added unseen ones). The user chose "retry one screen at a time": each screen was generated by the orchestrator, one call at a time, with `modelId: GEMINI_3_5_FLASH_LITE`, which finishes inside the timeout and returns the screen ID. **Phone (compact) only**; the tablet layouts follow the existing `AdaptiveScaffold` / `ListDetailLayout` / side-sheet patterns (T2 / T5 / P1x) instead of separate mocks.

Screenshots: `docs/kani/stitch/vault/*.png`. Screen IDs (project 7509627548686012595):

| # | Screen | ID |
|---|---|---|
| V1 | Vault home | `eefb3e6d184e4c0fb6cb44b31a459b82` |
| V2 | Set up Vault | `8e747ddf0325428ea3a80f93ec056b25` |
| V3 | Add entry | `b2cfd66e12644f55bca5029df36fe2c8` |
| V4 | Transfer | `1c3e2db5f4d3432d83e5c7f969d01fa1` |
| V5 | Reverse entry | `643db0cc758e48528d5a3668a610dddb` |
| V6 | Accounts & Vault settings | `0a28ce40b6c146119efaf7b4250c34ff` |
| V7 | Lenders list | `b8b735818d8e4a728248c285ee94d008` |
| V8 | Lender detail | `aabc008ec69c47d5aa374a3549e29c1d` |
| V9 | Year summary & returns (XIRR) | `b8fe96f7b7ec4858a86a9d2a96b6aac3` |
| V10 | How is this calculated? | `65e1a1b8c5e14beda2aa96c71ad5db9c` |
| V11 | Statement export | `9acd47f476bd4139a11a0a4c676b29ff` |
| V12 | Dashboard Vault card (set up + "Set up Vault") | `67fc697398264a54a7c53b01299d9986` |
| V13 | Account picker (Record payment + New loan) | `05a0b9c5b0714e84acfe82a406eb2b98` |

Stitch mock errors — do **not** reproduce when building (Sprints 3–7):
- Outgoing amounts in red (V1): outflows render in `textPrimary`; terracotta only for a negative account balance or a destructive action. Keep a signed amount on one line (V1 wrapped "−₹15,000").
- ALL CAPS labels (V7 "OWED TO LENDERS", V12 "BEFORE SET-UP"): sentence case.
- Wrong bottom navigation (V6–V9 show Home / Ledger / Vault or Ledger / Loans / Activity / Profile): Vault screens are pushed routes; the app's nav stays Dashboard · Calendar · Borrowers · Settings.
- V9's "Collected by month" chart has no columns: build it per the chart rules (due = neutral bar, collected = sage inside it, semantics summary).
- Stitch's design-md still lists overdue `#DC2626`; the app uses `overdue` `#C2410C` (V5 and V7 already show terracotta).

**Module Lead — Sprint 1 Review (attempt 1):**
Date: 2026-12-17

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- Tasks 2–3 match Section 2 apart from the three documented deviations (`vaultWindow` name, optional `accountIds:`, opening = carry-forward + opening capital dated on the window's first day); none changes a contract a later task relies on. `flutter analyze` clean; `flutter test test/domain/vault` 73/73 (full suite 3,128 earlier, no code change since).
- Task 1 delivered 13 phone screens, not "compact + expanded" for each: a scope cut forced by Stitch timeouts and agreed by the user. The tablet layouts reuse the existing adaptive patterns.
- Stitch mock errors are listed above so Sprints 3–7 do not copy them.
- The stopped first Stitch attempt (and one timed-out direct call for V1) may have left unseen screens in the Stitch project. Harmless; can be deleted in the Stitch web app.

**Tester — Sprint 1 Results (attempt 1):**
Date: 2026-12-17. No Stitch generation, Firestore, emulator or live data was touched. Nothing was committed.

Commands and exact output:
- `flutter analyze` → `No issues found! (ran in 15.1s)`
- `flutter test test/domain/vault` → `00:01 +73: All tests passed!`
- `flutter test --coverage --branch-coverage test/domain/vault` → `00:02 +73: All tests passed!`. `coverage/lcov.info` for the hand-written files (generated `.freezed` / `.g` files are excluded here, although every `.g.dart` was also 100%):

| File | Lines hit / found | Branches hit / found |
|---|---|---|
| `lib/domain/ledger/vault_ledger.dart` | 162 / 162 | 67 / 67 |
| `lib/domain/ledger/financial_year.dart` | 39 / 39 | 22 / 22 |
| `lib/domain/ledger/vault_accounts.dart` | 18 / 18 | 14 / 14 |
| `lib/domain/models/vault_account.dart` | 4 / 4 | 3 / 3 |
| `lib/domain/models/vault_entry.dart` | 10 / 10 | 6 / 6 |
| `lib/domain/models/vault_lender.dart` | 4 / 4 | 2 / 2 |
| `lib/domain/models/vault_settings.dart` | 2 / 2 | 1 / 1 |
| `lib/domain/models/vault_category.dart` | 2 / 2 | 1 / 1 |

(Without `--branch-coverage`, Flutter's lcov has no `BRDA` records, so the flag is needed to check the 100%-branch goal.)
- Domain purity: `grep` for `DateTime.now`, `package:flutter`, `cloud_firestore`, `firebase`, `double` in the new hand-written domain files → no matches.
- Tester probes: 7 extra cases (P1–P7 below) in a temporary `test/domain/vault/zz_tester_probe_test.dart` → `00:00 +7: All tests passed!`. The file was then deleted, so the suite is still the developer's 73 tests.
- Stitch: all 13 PNGs exist in `docs/kani/stitch/vault/` (v1…v13, 106–207 KB each, 780 px wide PNG). The table above lists all 13 screen IDs (V1–V13), and the mock-error list is present. I opened V1 and V12 and they show the listed errors: red outflows, "−₹15,000" wrapped onto two lines, "BEFORE SET-UP" in caps.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Task 1: 13 phone screenshots exist and Section 4 lists V1–V13 with IDs | happy | 13 PNGs + 13 rows | 13 PNGs, 13 rows | pass |
| 2 | Task 1: expanded (tablet) mocks | edge | Sprint goal says "compact + expanded" | Phone only. This scope cut was agreed by the user and is documented; tablet uses the existing adaptive patterns | pass (scope note) |
| 3 | Task 1: known mock errors are listed so they are not built | failure | red outflows, ALL CAPS, wrong nav, empty chart, #DC2626 listed | all 5 listed; V1 / V12 confirm them visually | pass |
| 4 | Task 2: models JSON round-trip, enum names, tx without `accountId` serialises to the old key set, `Company` Vault fields read-only | happy | round-trip equal; old shape unchanged | `vault_models_test.dart` green | pass |
| 5 | Task 2 / E-3: fallback table (disbursement → Cash; cash / no mode → Cash; UPI / bank → default bank or Cash; unknown stamped id and unknown default → same fallback) | edge | per row | 16 table rows + "Cash known before accounts load" green | pass |
| 6 | P4 E-3: UPI payment stamped with a deleted account and no default bank | failure | Cash | Cash | pass |
| 7 | Task 2: FY maths: 31 Mar → FY 2026-27, 1 Apr → FY 2027-28; label "FY 2026-27"; `vaultWindow` mid-year start | happy | as in F-5 / F-6 | `financial_year_test.dart` green | pass |
| 8 | P5 F-6: today = 31 Mar 2027, FY 2027-28 (empty window) | edge | opening = closing = FY 2026-27 closing ₹25,00,000 | ₹25,00,000 / ₹25,00,000 | pass |
| 9 | F-2 worked example | happy | ₹25,00,000 → ₹24,00,000 → Cash ₹4,66,000 / HDFC ₹20,44,000 / total ₹25,10,000 | as expected | pass |
| 10 | B-2 (developer test plus P1 with the exact Section 1 balances) | happy | Cash ₹2,66,000, HDFC ₹22,44,000, total ₹25,10,000 before and after | as expected | pass |
| 11 | C-3: ₹3,000 Fuel reversed; transfer reversal cancels both legs; rows marked `reversedBy` / `reverses` | happy | Cash back to ₹5,00,000; 2 reversal legs | as expected | pass |
| 12 | P2 C-3: a second reversal of the same entry and a reversal of a reversal | failure | ignored; Cash ₹5,00,000 | ignored; ₹5,00,000 | pass |
| 13 | C-4: entry 30 Mar 2027 reversed 2 Apr 2027 | edge | FY 26-27 closing ₹4,97,000, no reversal in FY 26-27; FY 27-28 opening ₹4,97,000, +₹3,000 reversal | as expected | pass |
| 14 | E-4: waiver / reschedule / rollover settlement not counted; cancelled loan's payout not counted; closed loan (`contractActive` false) still counts | happy | ₹25,00,000 after the cancelled loan | as expected | pass |
| 15 | P7 E-4: a reversal of a cancelled loan's disbursement | edge | no effect; total ₹25,00,000 | ₹25,00,000 | pass |
| 16 | F-3: reversing a ₹11,000 cash collection on 15 Mar 2027 | happy | total ₹24,99,000, Cash ₹4,55,000 from the reversal date | as expected | pass |
| 17 | F-3: a reversal (after the start) of a payment dated before the start | edge | no effect | no loan flows; total ₹25,00,000 | pass |
| 18 | P3 F-3: a loan reversal with no `reversesTxId`, or one naming an unknown tx | failure | ignored | Cash ₹5,11,000 (only the payment) | pass |
| 19 | F-4: start 15 Sep 2026; payment 14 Sep excluded, 15 Sep counts; pre-start loan's later payments count; onboarding history before the start excluded; stale entry before the start ignored | edge | Cash ₹5,11,000 on 15 Sep, ₹5,22,000 on 1 Dec | as expected | pass |
| 20 | F-5: mid-year start, one FY in the picker, opening = set-up amounts, capital added is an inflow | happy | opening ₹25,00,000, in ₹10,000, closing ₹25,10,000 | as expected | pass |
| 21 | P6 F-5: start on 1 Apr; reversal of opening capital on the start day | edge | opening ₹25,00,000 (never an inflow); out ₹5,00,000 `vaultReversal`; closing ₹20,00,000 | as expected | pass |
| 22 | F-6: carry-forward Cash ₹2,66,000 / HDFC ₹22,44,000; 31 Mar / 1 Apr boundary; a late back-dated record changes later openings; opening + in − out = closing | happy | as in F-6 | as expected | pass |
| 23 | 100% line and branch coverage on the new domain files | happy | 100% | 100% / 100% (table above) | pass |
| 24 | `flutter analyze` clean | happy | No issues | No issues found | pass |

**Bugs Found:**
None.

Observations (not bugs, no change needed for Sprint 1):
- V1 (Vault home, a pushed route with a back arrow) still shows the bottom navigation bar. When it is built in Sprint 3, check that this matches how the app's other pushed routes behave on compact.
- If the device clock is before the Vault start (a skewed clock), `vaultYear` reports ₹0 for the start's FY, because the window is empty and the opening capital is dated after "today". The picker still lists the year. This is low impact, but worth a look in the Sprint 3 Vault home.

How a human can check this (positive and negative):
- Positive: run `flutter test test/domain/vault --name "B-2"` (and likewise `"F-2"`, `"C-4"`, `"F-6"`). Each passes, and its body asserts the exact rupee figures from Section 1.
- Positive: run `flutter test --coverage --branch-coverage test/domain/vault`. In `coverage/lcov.info`, no `BRDA` line under `vault_ledger.dart`, `financial_year.dart` or `vault_accounts.dart` ends in `,0` or `,-`.
- Negative: in `vault_ledger.dart`, temporarily change `!= ContractStatus.cancelled` to `!= ContractStatus.closed`. The E-4 test fails (the cancelled ₹1,00,000 payout is counted). Revert the change.
- Negative: in `vault_ledger.dart`, temporarily change `date: reversal.on` to `date: e.on` in the Vault reversal leg. The C-4 test fails (FY 2026-27 is restated). Revert the change.
- Negative: in `vault_accounts.dart`, temporarily return `defaultBankId ?? cashAccountId` for a disbursement. The E-3 table row "disbursement / no mode / stamped null / default hdfc → cash" fails. Revert the change.

**Sprint Test Summary:** 24 passed, 0 failed.

**Human gate — Sprint 1:** approved by the user 2026-12-17 ("look good proceed further").

### Sprint 2
**Sprint Goal:** `cd firebase && npm test` passes every vault collection × owner / collector / non-member case and the tx `accountId` checks, and repository / provider tests show one batch + one activity per action, collectors never subscribing, and balances updating from a cached write; the rules are ready for this sprint's deploy approval.

**kani-orchestrator:role-database-admin — Vault Firestore rules:**

Files created/modified:
- `firebase/firestore.rules`: company `vaultEnabled` / `defaultBankAccountId` constraints (`vaultCompanyOk`, and a new company cannot start with a Vault); a new "Vault" block with `vaultSettings`, `vaultAccounts`, `vaultEntries`, `vaultLenders` and `vaultCategories`; tx `accountId` (`txAccountOk` inside `validNewTx`); 12 activity types (all `money`, owner only) and the `vault` / `lender` subject kinds.
- `firebase/test/vault_rules.test.js` (new, 98 tests) covers:
  - every collection × owner / collector / non-member × get / list / create / update / delete;
  - set-up and company fields;
  - settings, account, entry, reversal, lender and category shapes;
  - tx `accountId` for both roles;
  - each of the 12 activity types.
- `firebase/test/vault_fixture.test.js` (new, 24 tests): replays the exact Dart maps in order. Each step is denied for a non-member, denied for a collector (re-stamped, for owner-only steps) and allowed for the step's own uid. It also proves that replaying a create, or reversing an entry a second time, is denied.
- `test/core/firebase/vault_rules_fixture_test.dart` (new): builds the maps with the Task 2 models' `toJson` through a `ModelCodec` (`recordedAt` → `serverTimestamp()`, other dates → `Timestamp`) and `ModelCodecs.transaction`, and writes `firebase/test/fixtures/vault_maps.json`.
- `firebase/test/fixtures/vault_maps.json` (generated): 21 steps:
  - set-up (settings + company flags + Cash + HDFC + 2 opening entries + `vaultSetUp`);
  - add a bank, add a category, two lenders (monthly, and flat with opening amounts);
  - all 7 regular entry types, a transfer and 2 reversals;
  - "correct opening" (a reversal and a new opening entry under one activity);
  - an owner disbursement and an owner payment, each stamped with an account;
  - a collector UPI payment stamped with the default bank, and a collector cash payment stamped `cash`.

Key decisions:
- **Reads:** all five collections are `read: owner(cid)`, so collectors and non-members are denied every get and list. Nothing in the five collections can be deleted. Entries and categories have no update rule.
- **Activity pairing** follows the `contractEvents` pattern: the activity is absent before the batch and present after it, and it must have the allowed type:
  - settings: `vaultSetUp` on create, `vaultStartChanged` on update (the update must name a new `activityId`);
  - accounts: `vaultSetUp` or `vaultAccountAdded`;
  - lenders: `lenderAdded`; categories: `vaultCategoryAdded`;
  - entries: `vaultEntryRecorded`. A transfer uses `vaultTransferRecorded`. Opening capital may also use `vaultSetUp`. A reversal uses `vaultEntryReversed`, or `vaultEntryRecorded` when it reverses an opening entry ("correct opening": one activity for the reversal plus the new opening entry).
- **Account and lender edits** carry no activity id on the doc, because the design gives them only `updatedAt` / `updatedBy`. The rules require `updatedBy == uid` and `updatedAt == request.time`. **Task 5 must use `update()` with only the allow-listed keys.** A whole-model `set()` re-stamps `recordedAt` and is denied.
- **Entry date:** `on` must be ≥ `getAfter(vaultSettings/main).startOn` and no later than IST tomorrow (`notFutureIst`). `openingCapital` must be on exactly `startOn`. The settings `startOn` must also be no later than IST tomorrow.
- **Reversal:**
  - the doc id must equal `'rev-' + reversesEntryId`;
  - the original must exist and must not itself be a reversal;
  - `amountPaise`, `accountId` and `toAccountId` must equal the original's;
  - `reason` (1–200 characters) is required, and `lenderId` / `categoryId` must be absent.
  
  No regular entry may use a `rev-` id, so nobody can block an entry's reversal by taking its id first.
- **Entry links:**
  - every account named must exist (`existsAfter`, archived allowed);
  - a transfer's `toAccountId` must exist and differ from `accountId`;
  - the three lender types need an existing lender;
  - an expense needs a preset id or a stored category, and `other` also needs a note;
  - every other type carries none of these fields.
- **Company:**
  - `vaultEnabled` can only go false → true, and only once `vaultSettings/main` and `vaultAccounts/cash` exist after the batch. It can never be removed.
  - `defaultBankAccountId` can be null, or an existing, unarchived `bank` account after the batch.
  - A bank that is the current default cannot be archived unless the same batch moves the default to another bank. This is an addition that follows from "must name an unarchived bank".
- **Lenders:**
  - `interestType`, `dueDay` and the opening amounts are frozen;
  - a lender is created with exactly one rate;
  - an edit may append exactly one rate, which must keep the old list as its prefix, be valid (`rateBps` 1–1000) and have a strictly later `from`;
  - for a flat lender, the opening original must be ≥ the opening principal.
- **Categories:** a preset id (`fuel`, …, `other`) can never be stored as a category doc.
- **Tx `accountId`** (Gate 1):
  - allowed only on `disbursement` and `payment`, for both roles;
  - it must be `cash` or an existing account (archived allowed), checked with rule privileges;
  - it is **not** held to the current default bank, so a payment stamped from a stale cached company doc still syncs;
  - an explicit `null` is treated as absent;
  - a reversal, waiver, reschedule or rollover settlement that carries it is denied, for both roles;
  - txs without it behave exactly as before.
- Name uniqueness ignoring case is not enforced in the rules; it stays in the client and repository, as the design says. `nameLower` is only checked to be a string of the right length.

Known limitations:
- Set-up with Cash + 20 banks passed in the emulator, but production's lookup limit per batch is not proven at that size. In Task 17, smoke-test set-up with the most banks it allows against the live project (or lower the set-up cap) before release.
- The fixture's activity maps are written by hand in the `ActivityWriter` shape, because the Vault `ActivityBuilder` factories arrive in Task 5. Once Task 5 lands, switch the Dart generator to the real `VaultRepository` (as in the s12 promise fixture), so the activity maps are exact too.
- Edits to accounts and lenders, and default-bank changes, are not tied to their activity doc in the rules: the design has no `activityId` on edits. "One activity per action" is enforced by the repository for those edits.
- Rules not deployed (deployment needs the user's approval).

`cd firebase && npm test`: **Test Files 35 passed (35) · Tests 1226 passed (1226)**. `flutter test test/core/firebase/vault_rules_fixture_test.dart` passed, and `flutter analyze` on it is clean.

**kani-orchestrator:role-ui-team — Vault data layer:**

Files created/modified:
- `lib/core/firebase/firestore_paths.dart` — `vaultSettings` (`main`), `vaultAccounts`, `vaultEntries`, `vaultLenders`, `vaultCategories` paths.
- `lib/core/firebase/converters.dart` — `ModelCodecs.vaultSettings / vaultAccount / vaultEntry / vaultLender / vaultCategory` (`recordedAt` = server time; `updatedAt` converted on read) and the matching `TypedRefs`.
- `lib/domain/models/activity_event.dart` (+ `.g.dart`) — 12 `ActivityType`s (all `money`, owner only) and `ActivitySubjectKind.vault` / `lender`.
- `lib/domain/activity/activity_builder.dart` — builders `vaultSetUp`, `vaultStartChanged`, `vaultAccountAdded`, `vaultAccountEdited` (null when unchanged), `vaultAccountArchived`, `vaultDefaultBankChanged`, `vaultEntryRecorded`, `vaultOpeningCorrected` (type `vaultEntryRecorded`), `vaultTransferRecorded`, `vaultEntryReversed`, `lenderAdded`, `lenderEdited` (null when unchanged), `vaultCategoryAdded`; helpers `vaultAccountLabel`, `vaultEntryTypeLabel`; one-line summaries.
- `lib/domain/activity/activity_feed.dart`, `lib/features/activity/presentation/activity_visuals.dart` — feed labels, tones (a Vault reversal is terracotta) and icons.
- `lib/domain/ledger/vault_validation.dart` (new, exported from `ledger.dart`) — pure validators returning `List<ValidationError>` for set-up, account name / last 4, entry, transfer, reversal, category name, date window and start date (`VaultFields`, `maxSetUpBanks`), for the repository now and the FormGate forms in Task 8.
- `lib/features/vault/data/vault_repository.dart` (new) — `VaultSnapshot` (company + settings + accounts + entries + categories) and `VaultRepository`: `setUp`, `addAccount`, `editAccount`, `archiveAccount`, `setDefaultBank`, `recordEntry`, `recordTransfer`, `reverseEntry`, `correctOpening`, `addCategory`, `changeStartDate`, plus `watchSettings / watchAccounts / watchEntries / watchCategories` for Task 6.
- `test/features/vault/vault_test_support.dart`, `test/features/vault/vault_repository_test.dart` (23 tests), `test/domain/activity/activity_vault_test.dart` (7), `test/domain/vault/vault_validation_test.dart` (9).
- `test/core/firebase/vault_rules_fixture_test.dart` — rewritten: every Vault step now runs through the real `VaultRepository` (lenders through the real `VaultLender` codec + `lenderAdded` / `lenderEdited` builders) and dumps each committed batch exactly; 28 steps (adds account edits incl. a cleared last 4, Cash rename, default change, archiving the default with the move in the same batch, a lender edit appending a rate, and a start-date change).
- `firebase/test/vault_fixture.test.js` — decodes `{"__delete": true}` as `deleteField()`; header updated. `firebase/test/fixtures/vault_maps.json` regenerated.

Key decisions:
- Every action is one `ChunkedBatch` (no spill) with exactly one `ActivityWriter` doc, committed through `awaitServerAck` (offline → `WriteOutcome.queued`). Every create names that activity in `activityId` and carries the full stamps. Edits (`editAccount`, `archiveAccount`) are `update()`s of only `name` / `nameLower` / `last4` (cleared with `FieldValue.delete()`) / `archived` plus `updatedAt` (`serverTimestamp()`) and `updatedBy`; company changes are `update()`s of `vaultEnabled` / `defaultBankAccountId` only. No `runTransaction`.
- Guards run before any write and throw `ValidationFailure` / `PermissionDeniedFailure` (collector) / `NotFoundFailure`; nothing is written when one fails. Messages follow Section 2: "Name already used", "Archive only when the balance is ₹0", "More than the ₹X outstanding to <lender>", "Entries exist before <date>: reverse them first" (plus the earliest blocker from `startDateChangeBlocker`), "Already reversed".
- **Set-up batch budget:** capped at `maxSetUpBanks = 10` banks. Each bank adds an `existsAfter` lookup, and the batch also reads the company, settings, Cash and the activity doc; 10 keeps it well under production's 20 lookups per batch, so set-up stays ONE offline-capable batch (no sequenced batches needed). More banks are added afterwards with `addAccount` (one batch each). This lowers Section 2's "at most 20".
- Set-up writes no category docs: the presets are code constants ("as designed"). An opening entry is written only for amounts > ₹0 (rules: `amountPaise > 0`). The first bank becomes the default (B-1); `addAccount` makes the new bank the default when the company has none usable.
- `archiveAccount` takes the caller's derived balance (must be ₹0). Archiving the default bank requires `newDefaultBankId` naming another unarchived bank when one exists, else the default moves to none; the move is in the same batch.
- `correctOpening` dates both the reversal and the new opening at the **current Vault start** (the opening is corrected as at the start, A-3), same account, one `vaultEntryRecorded` with `meta.corrected` / `previousPaise`. A ₹0 or unchanged amount is refused (use Reverse to remove an opening).
- `reverseEntry` copies amount and account(s), id `rev-<originalId>`, reason required; refuses a reversal and an already-reversed entry (checked against `VaultSnapshot.entries`).
- Entries and transfers refuse archived or unknown accounts (pickers hide archived accounts); the negative-balance warning (B-3) is left to the UI, never blocking.
- Activity subjects: `vault` / `main` for set-up and start date; the account, entry or category for the rest (transfer label "Cash → HDFC Current ··4521"); `lender` for lender entries, their reversals and lender add / edit.

Known limitations:
- Lender add / edit are only builders here (used by the fixture); `LenderRepository` is Task 11.
- `correctOpening` books the reversal at the start, so a later forward start-date change stays blocked by it (`startDateChangeBlocker` treats a reversal of opening capital as a blocker). The Vault home will also show the start's FY opening including the old amount with the reversal as an outflow on the start day (engine behaviour from Sprint 1). Worth a look in Sprint 3.
- Production's lookup budget at 10 banks is reasoned, not proven on the live project (Task 17 smoke test).
- Providers (`VaultSnapshot` from live streams) are Task 6.

Test results: `flutter analyze` → No issues found. `flutter test` → **+3168: All tests passed!** (3,128 + the fixture test + 39 new). `cd firebase && npm test` → **Test Files 35 passed (35) · Tests 1233 passed (1233)** (the fixture replay now has 31 cases). Branch coverage: `vault_validation.dart` 47/47, `vault_repository.dart` 99/102.

**kani-orchestrator:role-ui-team — Vault providers:**

Files created/modified:
- `lib/features/vault/application/vault_providers.dart` (new, + `.g.dart`) — `vaultRepository`, `vaultReadable` (role == owner), live owner-gated `vaultSettings` / `vaultAccounts` / `vaultEntries` / `vaultCategories`, `vaultLoanTransactions` (`paidOn >= startOn`), `vaultCancelledContracts`, `vaultFlows`, `vaultBalances` (as of IST today), `vaultYears`, `vaultYearSummary(fy)` (family, auto-dispose), `vaultSnapshot` (the `VaultSnapshot` the write paths take), and `VaultMemo` / `vaultMemo`.
- `lib/features/vault/application/account_stamp.dart` (new, + `.g.dart`) — `AccountStampMode` (none / picker / silent), `AccountStamp` (`stamps`, `showPicker`, `defaultFor(type, paymentMode:)`), pure `accountStampFor({company, role})`, and `accountStampProvider`.
- `lib/features/vault/data/vault_repository.dart` — adds `watchLoanTransactionsSince(cid, startOn)` (one `paidOn` range filter, automatic index) and `watchCancelledContracts(cid)` (`status == cancelled`).
- `test/features/vault/vault_providers_test.dart` (new, 15 tests) — collectors and an unknown role never attach a listener; an owner → collector switch empties the figures with no new attach; the collector still gets the silent default-bank stamp; the owner attaches each listener once; balances move from cached, un-acked writes (a Vault expense and a collector-stamped UPI payment while `VaultDb.offline`); loan money from the start only, cancelled loans excluded, unstamped UPI → current default, disbursement → Cash; a default-bank change re-resolves only unstamped txs; memo identity (unrelated company-doc change, new day, new snapshot); `accountStampFor` table.

Key decisions:
- **Gate before watch.** Every Vault listener (and the loan-money and cancelled-contracts listeners) checks `vaultReadableProvider` first and returns a constant empty stream for anyone but an owner, including while the role is still unknown, so a collector never issues a denied listener. Owners attach through `watchCompanyScoped` (pending-registration hold + resilient re-attach), like the other company-scoped listeners.
- **Loan money is a dedicated listener**, not the existing cached sets: `activeTransactions` holds only active contracts and the history listener only the chart window, while the Vault counts closed and rolled-over loans since the start. It is the single `paidOn >= startOn` query from Section 2 §4 (no composite index, no count/sum). Types are filtered by the engine. It stays loading until the settings arrive, is empty before set-up, and re-attaches only when `startOn` changes (`select`).
- **Cancelled status.** `vaultFlows` needs only `Contract.status == cancelled` (a missing contract is counted), so `contractsById` is built from a `status == cancelled` listener instead of loading every contract.
- **Memoisation per input identity (NFR).** `VaultMemo` (one per company and role) re-runs `vaultFlows` only when a snapshot list instance, the settings instance or the default bank changes. It re-runs `vaultYear` per FY and `balancesAsOf` only when the flows / accounts instance, the start or today changes, and otherwise returns the same instance, so dependants do not rebuild. The company doc is watched through a `select` of `(ready, defaultBankAccountId)`, so `nextLoanNo` bumps do not recompute anything (tested).
- **Loading semantics** mirror `activeProjections`: any input loading (a company switch included) → `AsyncLoading`; the first error is surfaced. Non-owners get `AsyncData` empty / null at once.
- **`accountStampProvider`** reads only `activeCompany` and `currentRole`. With no Vault it returns `off` (no picker, no `accountId`, E-2). An owner gets `picker`. A collector, or a role not yet known, gets `silent` (no picker, stamp `defaultAccountFor`). It is `off` while the company doc loads. `accountStampFor` is public so Task 9's save path can recompute it from an awaited company doc at save time.

Known limitations:
- `vaultLenders` / `lenderStatesProvider` are not here (Task 11; the repository has no lender watch yet).
- `accountStampProvider` is `off` until the company doc first delivers. Task 9 should await `activeCompanyProvider.future` (or use `accountStampFor`) at save time, so a payment saved in that instant still gets stamped.
- Test note: `fake_cloud_firestore` does not re-emit a *converted* (`withConverter`) doc reference on `update()`. The provider test therefore listens to the raw company doc and re-reads it through the codec. Collection queries with converters emit normally.

Test results: `flutter analyze` → No issues found! `flutter test` → **+3183: All tests passed!** (3,168 + 15 new). Nothing was deployed or committed, and `firestore.rules` is unchanged.


**Module Lead — Sprint 2 Review (attempt 1):**
Date: 2026-12-17

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- Rules (Task 4), repository (Task 5) and providers (Task 6) agree: the fixture generator now drives the real `VaultRepository` + activity builders and `npm test` accepts every map (1,233 pass); edits are `update()` with allow-listed keys; reversals use `rev-<id>`; one batch + one activity per action; no `runTransaction`, no count()/sum().
- Verified by the Module Lead: `flutter analyze` clean; `flutter test` +3183 all passed.
- Deviations accepted for now: set-up capped at 10 banks (Section 2 said 20) to stay inside the production per-batch rules lookup budget, needs a live smoke test in Task 17; `correctOpening` dates the reversal on the current start, which blocks a later forward start-date change — revisit with the Vault settings UI in Sprint 3 (Task 8).
- Carry to Task 9: `accountStampProvider` is `off` until the company doc first loads; the payment save path must read the company doc (or call `accountStampFor`) so an early save still stamps the default bank.
- Collectors attach no Vault listener (tested for collector, unknown role and owner→collector switch); `accountStampProvider` reads only the company doc.
- Open: the rules are not deployed. Deploy needs the user's approval and must happen before any build that writes Vault data or `accountId`.

**Tester — Sprint 2 Results (attempt 1):**
Date: 2026-12-17. Local Firestore emulator only (`demo-` project ids); nothing deployed, committed, or changed in production code.

Command output:
- `flutter analyze` → `No issues found! (ran in 10.9s)`
- `flutter test` → `02:50 +3183: All tests passed!` (exit 0)
- `cd firebase && npm test` → `Test Files  35 passed (35)` · `Tests  1233 passed (1233)` (exit 0)
- `flutter test test/core/firebase/vault_rules_fixture_test.dart` → `00:00 +1: All tests passed!`. The regenerated `firebase/test/fixtures/vault_maps.json` is byte-identical (md5 `7d8ca3b1…0557` before and after), so the generator is deterministic. Running `npm test` again gave `Test Files  35 passed (35)` · `Tests  1233 passed (1233)`.
- Temporary probes: 12 rules probes (`firebase/test/zz_tester_probe.test.js`) and 3 Dart probes (`test/features/vault/zz_tester_probe_test.dart`). All ran, then both files were deleted. `git status` matches the state at the start of the run.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Rules matrix: 5 vault collections × owner / collector / non-member × get / list / create / update / delete (`vault_rules.test.js` "Vault collections × role × operation") | happy | Owner can get, list and create. Owner can update only settings, accounts and lenders. Nobody can delete. Collectors and non-members are denied every operation. | As expected (in the 1,233 passing tests) | pass |
| 2 | Collector payment stamped with the default bank, `cash`, an archived bank, or a non-default bank (stale cached company doc) | happy | Allowed | Allowed (`transactions accountId (Gate 1)`) | pass |
| 3 | Reversal with `accountId`: collector (r1), owner reversal / waiver / rollover settlement, and owner reschedule (probe P4) | failure | Denied | Denied. The collector reversal case (r1) is denied by the existing role gate (collectors cannot create reversals at all). The owner cases o1–o3 and P4 prove that `txAccountOk` itself denies it. | pass |
| 4 | Tx `accountId` only on disbursement / payment; unknown id, non-string id, a lender id (P1), a non-member (P2), a collector disbursement (P3) | failure | Denied | Denied | pass |
| 5 | `accountId` added to an existing tx | failure | Denied | Denied | pass |
| 6 | Fixture replay: the exact Dart maps from the real `VaultRepository` (28 steps) are accepted for the owner and denied for a collector and a non-member. Replaying a create, or a second reversal, is denied | happy | All accepted / denied as listed | 31 cases pass; the regenerated maps pass too | pass |
| 7 | One batch + one activity per repository action (`oneAction` helper used for every method in `vault_repository_test.dart`) | happy | Exactly 1 `WriteBatch` and 1 `/activity/` doc per action | As expected. No `runTransaction` in `vault_repository.dart` | pass |
| 8 | Collector calls each of the 11 write methods (setUp, addAccount, editAccount, archiveAccount, setDefaultBank, recordEntry, recordTransfer, reverseEntry, correctOpening, addCategory, changeStartDate) (probe D2) | failure | `PermissionDeniedFailure` and no batch created | All 11 refused; batch count unchanged | pass |
| 9 | Collectors never attach a vault listener: collector, unknown role, owner → collector switch | edge | Zero `watch*` attaches; empty state | `attaches` is empty; figures are empty or null | pass |
| 10 | `accountStampProvider` never reads vault collections: an owner container listening only to `accountStampProvider` (probe D1), plus code review (it watches only `activeCompany` and `currentRole`) | edge | No vault attach; mode `picker`; UPI default = HDFC | `attaches=[]`, `picker`, `setup-1` | pass |
| 11 | A cached, unacknowledged write moves balances (`VaultDb.offline`: a Vault expense and a collector-stamped UPI payment) | edge | Balances change before any server ack | As expected ("balances move from a cached write before any server ack") | pass |
| 12 | Company fields: a collector cannot change `vaultEnabled` or `defaultBankAccountId` (P8). The default bank cannot be archived on its own (P9). Nothing can be deleted (P10). A collector cannot get or list vault docs (P11). An entry with a null `accountId` is denied (P12) | failure | Denied | Denied | pass |
| 13 | A Vault reversal dated **before** the original entry (probe P6 on the rules; probe D3 on `VaultRepository.reverseEntry`) | edge | Refused: a reversal cannot take effect before the entry it cancels exists (C-3 / C-4: "a closed year is never restated") | **Accepted by both** the repository and the rules | fail |

Observations (not failures; they match the design as written):
- O1 (probe P5): on a company with **no Vault**, a collector payment stamped `accountId: 'cash'` is allowed, because `txAccountOk` accepts `cash` without checking `vaultEnabled`. This is harmless: the client stamps nothing while `AccountStamp.off` is in effect (E-2), and the engine maps `cash` correctly once a Vault exists. The rules test "denied unless `cash`" documents it.
- O2 (probe P7): the rules allow an owner entry on an **archived** account; `VaultRepository` refuses it ("Choose an account"). This was intentional ("archived allowed"), so a stale offline write still syncs.
- O3: the rules let several regular entries share one activity in one batch, which `correctOpening` needs. "One activity per action" for entries and edits is enforced by the repository, as the Section 4 notes say.

**Bugs Found:**
- Bug 1: A Vault reversal can be dated before the entry it reverses
  - Steps to reproduce:
    1. Set up the Vault (start 1 Apr 2026).
    2. As owner, call `recordEntry` for a withdrawal of ₹3,000 from Cash on 16 Jun 2026.
    3. Call `reverseEntry(original: that entry, on: 1 May 2026, reason: 'Wrong')`.
    4. Or, in the rules emulator, create `vaultEntries/rev-e1` (original `e1` on 2026-06-01) with `on: '2026-05-01'`.
  - Expected: the request is refused ("The reversal date can't be before the entry's date"). `validateVaultReversal` should require `on >= original.on`, and the rules' `reversalMatches` should require `d.on >= o.on`.
  - Actual: both writes succeed. Cash shows −₹3,000 between 1 May and 16 Jun, before the withdrawal existed. If the original falls in the next FY, a backdated reversal changes an earlier year's closing, which breaks C-4's "a closed year is never restated".
  - Severity: medium. It is reachable from the Task 8 reversal form, which lets the owner pick the date. Fix it before the rules deploy, so the rule ships in the same deploy.

**Sprint Test Summary:** 12 passed, 1 failed.

**Fix — Sprint 2 Bug 1 (attempt 2, orchestrator):** a Vault reversal could be dated before the entry it reverses (could restate a closed year, breaking C-4).
- `lib/domain/ledger/vault_validation.dart`: `validateVaultReversal` now refuses `on` before `original.on` ("A reversal can't be dated before the entry it reverses."); the same day is allowed, so `correctOpening` (reversal dated on the start) still works.
- `firebase/firestore.rules`: `reversalMatches` adds `d.on >= o.on`.
- Tests: `test/domain/vault/vault_validation_test.dart` (before → refused, same day → ok; the before-start case now reports both errors); `firebase/test/vault_rules.test.js` new case (31 May / 1 May denied, 1 Jun allowed for the 1 Jun entry).
- Retest 2026-12-18: `flutter analyze` No issues found; `flutter test` +3183 all passed (twice in a row; one earlier run under critically low memory showed 2 transient failures that did not reproduce); `cd firebase && npm test` Test Files 35 passed (35), Tests 1234 passed (1234).

**Sprint 2 result:** passed after fix (13/13).

**Human gate — Sprint 2:** the user approved the rules deploy 2026-12-18 ("go ahead"). `firebase deploy --only firestore:rules --project microfinance-loan-mgr` → "released rules firestore.rules … Deploy complete!". The live ruleset was read back and is byte-identical to `firebase/firestore.rules` (includes `d.on >= o.on`). No index or Storage changes.

### Sprint 3
**Sprint Goal:** On the emulator an owner can set up the Vault, add entries, transfer, reverse, manage accounts / default bank / start date / categories, and see per-account and total opening / in / out / closing per FY; a collector sees no Vault.

**kani-orchestrator:role-ui-team — Vault UI 1:**

Files created/modified:
- `lib/core/routing/app_router.dart` (+ `.g.dart`) — `AppRoutes.vault` (`/vault`) and `vaultSetup` (`/vault/setup`), both in the company shell; pure `vaultRedirect(Role?)` (anyone but an owner → `/home`, unknown role included) on both routes.
- `lib/features/vault/application/vault_home_view.dart` (+ `.g.dart`) — `VaultItemFilter` (type filter), `VaultItem` / `VaultItemMarker`, pure `vaultItems(...)` (itemised rows from `vaultFlows`: newest first, titles with category / borrower + loan no, Reversed / Reversal markers, `pending` = `recordedAt` still null), `vaultAccountsShown`, `vaultFlowKindLabel`, `vaultAccountName`, and `vaultItemsListProvider(VaultItemsQuery)`.
- `lib/features/vault/application/vault_actions.dart` (+ `.g.dart`) — `VaultActions.setUp` (reads the company doc and actor at save time → `VaultRepository.setUp`). Task 8 adds its use-cases here.
- `lib/features/vault/presentation/screens/vault_home_screen.dart` — Vault home (V1).
- `lib/features/vault/presentation/screens/vault_set_up_screen.dart` — Set up Vault (V2).
- `lib/features/vault/presentation/vault_entry_points.dart` — `VaultEntryPoints.addEntry / transfer / reverse(item) / settings`: **the Task 8 hooks** (currently a "Coming in the next update" snack bar).
- `lib/features/vault/presentation/widgets/` — `vault_cash_card.dart`, `vault_accounts_card.dart`, `vault_year_card.dart`, `vault_entries_section.dart`, `vault_item_tile.dart`, `vault_fy_switcher.dart`, `vault_amount_text.dart`, `vault_dashboard_entry.dart`.
- `lib/features/settings/presentation/widgets/vault_settings_group.dart` + `settings_screen.dart` — owner-only "Vault" / "Set up Vault" tile → `/vault`.
- `lib/features/dashboard/presentation/screens/dashboard_screen.dart` — owner-only `VaultDashboardEntry` stub (compact: after the alert / promise cards; expanded: bottom of the right column, so existing layout assertions hold).
- Tests: `test/features/vault/vault_ui_support.dart` (scenario + provider overrides + router pump), `vault_home_view_test.dart` (9), `vault_home_screen_test.dart` (21: 3 tests × 360 / 1024 × 1.0 / 1.3, plus filters, FY switcher / F-6, B-3 negative account, clock-before-start, pre-set-up, collector), `vault_set_up_screen_test.dart` (7: FormGate "error visible ⇔ save blocked" + one batch at 360 / 1024 × 1.0 / 1.3, banks / default / 10-bank cap, already set up), `vault_access_test.dart` (5: `vaultRedirect`, routes in shell, owner via dashboard + Settings, collector at 400 / 1024 dp has no tile / entry and both deep links go home).

Key decisions:
- **Pushed-screen convention:** Vault screens are plain `Scaffold` + `AppBar` (back arrow / close), no bottom navigation, with the breakpoint margin and 1280 cap applied by the screen (as `ActivityScreen`). Stitch V1's bottom nav is not reproduced.
- **Layout:** compact / medium: one scrolling column (cash card, Add entry / Transfer, Accounts, This year, Entries). Expanded: `ListDetailLayout` with the summary on the left (40) and the itemised list on the right (60). Accounts are a vertical list card (opening + today / closing per account) rather than V1's horizontal cards, so it survives 1.3× at 360 dp; tapping an account scopes the year card and the list to it (per-account in / out), tapping again shows all.
- **Figures only from providers:** cash in hand = `vaultBalances.total` for the current FY, `summary.total.closing` for a past FY ("Closing balance … as of 31 Mar"); per-account and total opening / in by kind / out by kind / closing from `vaultYearSummary(fy)`; list from `vaultItemsList`. In / out by type are separate labelled rows (no stacked colours).
- **Colour rules:** money in is sage with "+"; outflows are `textPrimary` with "−"; terracotta only for a balance below ₹0, always with a "Below ₹0" label + icon. Amounts are single-line (`softWrap: false`), tabular. A transfer across all accounts is one unsigned row "Cash → HDFC", signed per leg when an account is selected.
- **Pending sync:** the existing amber `cloud_upload_outlined` "waiting to sync" pattern, per row: "Waiting to sync" pill when the entry's / tx's `recordedAt` server timestamp has not resolved (it is null until the server acks).
- **Skewed clock:** when today (IST clock) is before `startOn`, the home shows a banner naming both dates instead of a ₹0 year. **Mid-year start:** the first FY shows "This year starts on the Vault start, …".
- **Set-up:** `validateVaultSetUp` is the single FormGate error list (start date, ≥ 1 amount > ₹0, names / last 4 / bank cap); bank-level messages are shown under the bank list (the validator's errors are not per row). Start date defaults to today, picker capped at today. Add bank is disabled at `maxSetUpBanks` (10) with a note. The first bank is the default; "Make default" moves a bank to the top (the repository makes the first bank the default). If the company is already set up, a note + "Open Vault" replaces the form. After a save: `pop(true)` (back to the Vault home), or `go('/vault')` when there is no back stack.
- **Before set-up:** `/vault` shows "Set up Vault" → pushes `/vault/setup`; the dashboard and Settings always open `/vault` (one consistent route). If the company says `vaultEnabled` but the settings doc has not arrived, it shows a spinner, never a second set-up.
- **Collectors:** the dashboard entry and Settings tile read only `activeCompany.vaultEnabled` + role (no Vault listener for anyone until `/vault` opens); both are hidden for collectors and an unknown role; both routes redirect; the screens also render an owner-only message as a second guard.
- Loan rows in the list open their loan; reversible Vault entries call `VaultEntryPoints.reverse`.

**Entry points for Task 8 (replace the bodies in `vault_entry_points.dart`):** `VaultEntryPoints.addEntry(context)` (button `vault_add_entry`), `.transfer(context)` (`vault_transfer`), `.reverse(context, VaultItem)` (tap on a row where `item.reversible`; `item.entry` is the original), `.settings(context)` (Accounts "Manage", `vault_manage`). Add `/vault/settings` to the router under `/vault` with `vaultRedirect`. Add use-cases to `VaultActions`.

Known limitations:
- The dashboard entry is a stub (no figures) until Task 14; it says "Vault" / "Set up Vault" only.
- Lender entries show the type label without the lender name (lenders arrive in Task 11).
- Bank-name / last-4 errors at set-up are shown once under the bank list, not on the offending row.
- The four Task 8 buttons show a placeholder snack bar until Task 8 lands.

Test results: `flutter analyze` → No issues found! `flutter test` → **+3225: All tests passed!** (3,183 + 42 new). `flutter test test/features/vault/` → +80. Nothing deployed or committed; `firestore.rules` unchanged.

**kani-orchestrator:role-ui-team — Vault UI 2:**

Files created/modified:
- `lib/features/vault/presentation/vault_entry_points.dart` — the Task 7 hooks now open the real sheets: `addEntry` → Add entry, `transfer` → Transfer, `reverse(item)` → Reversal (does nothing unless `item.reversible`), `settings` → `context.push('/vault/settings')`.
- `lib/core/routing/app_router.dart` (+ `.g.dart`) — `AppRoutes.vaultSettings` (`/vault/settings`), a child of `/vault` with `vaultRedirect`.
- `lib/features/vault/application/vault_actions.dart` — new use-cases `recordEntry`, `recordTransfer`, `reverseEntry`, `correctOpening`, `addAccount`, `editAccount`, `archiveAccount` (the ₹0 balance is derived from `vaultBalancesProvider` at save time), `setDefaultBank`, `changeStartDate`, `addCategory`. Each reads `vaultSnapshotProvider` and the actor at save time, then calls the repository: one batch with one activity entry.
- `lib/features/vault/presentation/vault_form_support.dart` (new) — shared form plumbing:
  - `VaultFormView` (snapshot + settings + flows + today, frozen by FormGate while a save is in flight) and `watchVaultFormView`;
  - `vaultPickableAccounts` (unarchived accounts, Cash first) and `vaultBalancesOn`;
  - the `VaultFormSave` mixin (FormGate submit → write → "Saved · will sync" / done snack bar → close; a failure keeps the form open and shows a banner);
  - `VaultSheetHeader` and `VaultSheetLoading`.
- `lib/features/vault/presentation/widgets/` (new, one public widget each):
  - `vault_entry_sheet.dart`: Add entry (V3). Types: Expense, Capital added, Owner withdrawal; no lender types. Category picker: presets, then custom categories, then "Other".
  - `vault_transfer_sheet.dart`: Transfer (V4). Defaults from Cash to the default bank. Has a swap button, the balance under each picker, and a "Transfer ₹X" button.
  - `vault_reversal_sheet.dart`: Reverse entry (V5). An entry card, the effect sentence, the reversal date (from the later of the entry's date and the start, up to today) and a required reason. Cancel, plus a terracotta destructive "Reverse entry" button.
  - `vault_account_field.dart`: the account dropdown (archived accounts hidden), with the balance as helper text.
  - `vault_negative_warning.dart`: the B-3 amber warning (icon + text naming the account, its balance on the date and the balance after the outflow).
  - `vault_account_sheet.dart`: add or edit an account. Cash can only be renamed (no last-4 field).
  - `vault_archive_sheet.dart`: archive an account. Asks for the new default bank when archiving the default bank, or says there will be none.
  - `vault_default_bank_sheet.dart`: change the default bank, with the re-attribution note (`vaultDefaultBankNote`).
  - `vault_start_date_sheet.dart`: change the start date, with the blocker.
  - `vault_correct_opening_sheet.dart`: correct opening capital, with the start-date note (`vaultCorrectionStartNote`).
  - `vault_category_sheet.dart`: add an expense category.
- `lib/features/vault/presentation/screens/vault_settings_screen.dart` (new) — Vault settings (V6). It is a pushed screen with no bottom nav, capped at 560 wide. Sections:
  - Accounts: balance today, Default / Archived pills, and a menu per row (Edit / Make default / Archive), plus Add bank account;
  - Default bank;
  - Vault start;
  - Opening capital: each unreversed opening entry, with Correct;
  - Expense categories: chips, plus Add category.
- `lib/domain/ledger/vault_validation.dart` — two new pure validators, used by both the forms and the repository:
  - `validateVaultStartChange`: future date, same date, or the blocker message naming the earliest entry. A reversal of opening capital gets its own message, since telling the owner to "reverse them first" is impossible there.
  - `validateVaultOpeningCorrection`.
- `lib/features/vault/data/vault_repository.dart` — `changeStartDate` / `correctOpening` now call those validators. Behaviour and the ordinary blocker message are unchanged, and the fixture maps are byte-identical (md5 `7d8ca3b1…0557`).
- Tests:
  - `test/domain/vault/vault_settings_validation_test.dart` (7);
  - `test/features/vault/vault_forms_support.dart` (helpers);
  - `vault_entry_forms_test.dart` (12): Add entry at 360/1024 × 1.0/1.3; B-3; archived account hidden; Transfer ×2 widths + same-account/swap/B-3; Reverse ×2 widths + B-3 on reversing an inflow;
  - `vault_settings_screen_test.dart` (16): Manage → settings + add account at 360/1024 × 1.0/1.3; edit Cash / unchanged edit; default bank note; row Make default; archive blocked by balance; archive default ×2 widths; archive the only bank; start date ×2 widths; correct opening ×2 widths (360/1024 at 1.3); add category;
  - `vault_access_test.dart`: `/vault/settings` is in the shell and redirects collectors;
  - `vault_home_screen_test.dart`: the placeholder snack-bar test now checks that the real sheets open and that Manage opens settings;
  - `vault_ui_support.dart`: router gains `/vault/settings`.

Key decisions:
- **FormGate everywhere, with the repository's own validators as the single error list.** Entry, Transfer, Reverse, Account and Category forms use touch-based `FormGate`: Save stays tappable, a blocked tap reveals every error and writes nothing. Archive and Start date use `FormGate.immediate()`: their blockers are facts, not typos, so the error shows at once and Save is disabled while it applies. Both modes keep "error visible ⇔ save blocked". The frozen view includes the flows, so the B-3 warning and the "Already reversed" / "Name already used" checks never react to the form's own cached write.
- **B-3:** the warning is amber (`StatusKind.upcoming`) with icon and text, not a terracotta error, so it reads as a non-blocking warning. Terracotta stays for blocking errors and for the home's "Below ₹0". It covers expense and withdrawal, the transfer's source account, and reversals that take money out (reversing an inflow, or a transfer's destination).
- **Presentation:** everything opens through `showAdaptiveSheet`: a bottom sheet below 600 dp, a dialog capped at 560 above (tests assert the `Dialog` ancestor and width ≤ 560). Not reproduced from Stitch: V5's terracotta amount (outflows use `MoneyText` in text colour), V6's bottom nav, and ALL CAPS.
- **Default bank:** the note says only new UPI / bank payments go to the new default and payments already recorded keep their account. It also says that older payments saved without an account (from before the Vault) follow the current default, which is E-3 and Gate 1. A row's "Make default" pre-selects that bank.
- **Archiving the default bank** asks which unarchived bank becomes the default (radio list, required). With no other bank it says the default becomes none (UPI / bank payments then go to Cash). The move happens in the same batch, as the repository requires.
- **Correct opening capital (known Sprint 2 issue):** I chose the smallest safe option, a UI note, and left the domain unchanged.
  - Exempting the reversed-opening + replacement pair only in `startDateChangeBlocker` would not be sound. `vaultFlows` drops a reversal dated before the start while the opening follows the start, so after a forward move the old opening would count again (cash overstated).
  - A sound fix would mean re-dating opening-capital reversals to the start inside `vaultFlows`, which changes engine semantics and the home's FY figures. That belongs to a planned domain change, not a UI task.
  - What the UI does now: the correction sheet says the correction is dated on the start and can't be undone, so the start can then move earlier but not later ("change it first"). The start-date blocker for this case also has its own clear message instead of the impossible "reverse them first" (tested end to end).
- The correction list shows only current (unreversed) opening entries. An account opened at ₹0 has no opening entry to correct, and "Capital added" covers it.

Known limitations:
- The opening-correction start-date limit remains by design (explained above). A domain change to `vaultFlows` could lift it later if the owner needs it.
- Moving the start **earlier** after a correction is allowed by the domain. Between the new and the old start, the balance includes both the old and the new opening until the reversal date (the old start). Total and later figures are correct. This is existing engine behaviour, now surfaced only by the wording "can still move earlier".
- Lender entry types and their reversal labels wait for Task 11. The Reversal sheet passes no lender.
- Archived accounts cannot be unarchived (not in scope or in the rules).

Test results: `flutter analyze` → No issues found! `flutter test` → **+3260: All tests passed!** (3,225 + 35 new). `flutter test test/features/vault/` → +108. Nothing deployed or committed. `firestore.rules` is unchanged by this task, and no emulator or Stitch was used.


**Module Lead — Sprint 3 Review (attempt 1):**
Date: 2026-12-18

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- Task 7 entry points are wired by Task 8; `/vault`, `/vault/setup`, `/vault/settings` all use `vaultRedirect`; forms use the repository's own validators as the FormGate error source (form and repository cannot disagree); the rules fixture is byte-identical, so no rules change was needed.
- Accepted deviations: accounts as a vertical list (fits 1.3× at 360dp); set-up bank-row errors shown once under the list; Vault home and settings are pushed screens without bottom nav (V1/V6 mock nav not copied).
- Correct opening capital: Task 8 chose a UI note instead of a domain change (exempting the pair in the blocker alone would overstate cash). Afterwards the start can move earlier but not later.
- **Open question for the Tester:** Task 8 reports that moving the start *earlier* after a correction makes the balance count both the old and the new opening between the new and the old start. Confirm whether this is a real overstatement (a bug to fix before the emulator gate) or only an artefact of opening entries staying dated on the old start.
- Long-running test hang in Task 7 (≈4 h idle) traced to leftover `flutter_tester.exe` processes from 16–17 Dec; those were stopped.

**Tester — Sprint 3 Results (attempt 1):**
Date: 2026-12-18. Nothing deployed or committed. No production code changed. No emulator, live Firebase or Stitch was used. One temporary probe (`test/domain/vault/zz_probe_correct_opening_test.dart`) was run and then deleted, so the suite is unchanged.

Commands:
- `flutter analyze` → `No issues found! (ran in 14.5s)`
- `flutter test` → `03:13 +3260: All tests passed!`
- `flutter test test/features/vault test/domain/vault` → `00:24 +197: All tests passed!`

**Priority probe: correct opening, then move the start earlier.** It calls `vaultFlows` → `balancesAsOf` / `vaultYear` with the `vault_fixtures.dart` helpers and runs on 2026-12-18.
- Set-up: start S = 1 Jun 2026, Cash opening X = ₹1,00,000.
- Correction to Y = ₹80,000, as `correctOpening` writes it: a reversal of X dated S, plus a new opening Y dated S.

| Scenario | Balance between S′ and S | Balance on S (1 Jun) and today | FY figures (total) |
|---|---|---|---|
| Corrected, start not moved (S = 1 Jun) | n/a | ₹80,000 / ₹80,000 | FY 2026-27: opening **₹1,80,000**, out ₹1,00,000 (Reversal), closing ₹80,000 |
| Corrected, start moved to S′ = 1 May 2026 (`validateVaultStartChange` → no error, allowed) | 15 May: **₹1,80,000**. 31 May: **₹1,80,000** | ₹80,000 / ₹80,000 | FY 2026-27: opening **₹1,80,000**, out ₹1,00,000, closing ₹80,000 |
| Corrected, start moved to S′ = 15 Mar 2026 (allowed) | 20 Mar: **₹1,80,000**. 31 Mar: **₹1,80,000**. 15 May: **₹1,80,000** | ₹80,000 / ₹80,000 | FY 2025-26: opening ₹1,80,000, closing **₹1,80,000**. FY 2026-27: opening ₹1,80,000, out ₹1,00,000, closing ₹80,000 |
| Plain (no correction), moved to 1 May | ₹1,00,000 | ₹1,00,000 / ₹1,00,000 | FY 2026-27: opening ₹1,00,000, closing ₹1,00,000 (correct) |
| Plain (no correction), moved to 15 Mar | ₹1,00,000 | ₹1,00,000 / ₹1,00,000 | FY 2025-26 and FY 2026-27: opening = closing = ₹1,00,000 (correct) |
| Corrected, start moved later to 1 Jul | n/a | n/a | Blocked: "An opening capital correction or reversal is dated 1 Jun 2026 and can't be undone, so the start can't move after 1 Jun 2026. It can still move to 1 Jun 2026 or earlier." (correct) |

**Verdict: a real overstatement, not an artefact.** `vaultFlows` moves both opening entries (X and Y) to the new start S′. The reversal of X keeps its own date S. So from S′ up to the day before S, cash is overstated by exactly X (₹1,00,000). When S′ is in an earlier FY, that FY's closing balance is wrong too: FY 2025-26 closes at ₹1,80,000 instead of ₹80,000, and FY 2026-27 then opens at ₹1,80,000 (A-3 "every figure is recomputed", F-6). Today's cash in hand, and every figure from S onwards, is correct. The plain case (no correction) is correct.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Task 7: owner opens `/vault` from the dashboard and Settings. Home shows cash, accounts, the year card and entries at 360 / 1024 dp × 1.0 / 1.3 | happy | Renders, no overflow | `vault_home_screen_test` and `vault_access_test` pass | pass |
| 2 | Task 7: the phone date is before the Vault start | edge | A banner naming both dates, not a ₹0 year | `vault_clock_before_start` test passes | pass |
| 3 | Task 7: a collector (or an unknown role) deep-links to `/vault`, `/vault/setup` or `/vault/settings` | failure | Sent to `/home`. No tile, no dashboard entry, no Vault listener | `vaultRedirect` is on all three routes (`app_router.dart` 481/488/495). The entry and the tile read only the role and `activeCompany.vaultEnabled`. The collector tests at 400 / 1024 pass, as does "owner → collector: nothing attaches" | pass |
| 4 | Task 7: Set up form, with no amount above ₹0 or a future date | failure | Error visible ⇔ Save blocked, and no write | FormGate tests pass at 360 / 1024 × 1.0 / 1.3 | pass |
| 5 | Task 7: a row whose `recordedAt` is still null | edge | "Waiting to sync" pill | Test at `vault_home_screen_test.dart:90` passes | pass |
| 6 | Task 8: Add entry, Transfer and Reverse at 360 / 1024 | happy | A bottom sheet on compact. A `Dialog` no wider than 560 on expanded. One batch | `vault_entry_forms_test` (12) passes. `vault_forms_support.dart:137` asserts the `Dialog` ancestor | pass |
| 7 | Task 8: B-3, an outflow (or the reversal of an inflow) that takes an account below ₹0 | edge | An amber warning naming the account and balances; Save still writes | The B-3 tests pass. The warning uses `StatusKind.upcoming` | pass |
| 8 | Task 8: archive the default bank | edge | Asks for the new default. The archive and the `defaultBankAccountId` update go in the same batch | `vault_repository.dart` 412-425: both `primary` writes go in one `ChunkedBatch`, and the tests pass at both widths | pass |
| 9 | Task 8: a start date blocked by an earlier entry | failure | The blocker message shows at once and Save is disabled | `FormGate.immediate()` with `onPressed: gate.canSave(errors)`; tests pass | pass |
| 10 | Styling: outflows not red, no ALL CAPS, amounts on one line | edge | Outflows in `textPrimary`; no `toUpperCase`; `maxLines: 1` / `softWrap: false` | grep: no `toUpperCase` or hex colours in `lib/features/vault`. `VaultAmountText` and `MoneyText` are single-line. Terracotta only for a balance below ₹0 | pass |
| 11 | Priority probe: correct the opening (X → Y), then move the start earlier (S′ < S) | failure | Balance from S′ = Y (₹80,000), with every FY recomputed | ₹1,80,000 from S′ to S−1 day. With S′ in FY 2025-26, that year closes at ₹1,80,000 | **fail** |
| 12 | Plain case: move the start earlier with only the original opening | edge | ₹1,00,000 throughout | ₹1,00,000 throughout | pass |
| 13 | Start FY year card after a correction (start not moved) | edge | Opening = the corrected set-up amount (F-5: "its opening balances are the set-up amounts") | Opening ₹1,80,000, Out "Reversal" ₹1,00,000, closing ₹80,000 | **fail** |

**Bugs Found:**
- Bug 1: Cash overstated after "Correct opening capital" when the start then moves earlier.
  - Steps to reproduce (emulator, owner):
    1. Set up the Vault with start 1 Jun 2026 and Cash ₹1,00,000.
    2. Vault settings → Opening capital → Correct → ₹80,000, with a reason.
    3. Vault settings → Vault start → 15 Mar 2026. It saves, because there is no blocker.
    4. On the Vault home, switch to FY 2025-26. Also add an expense dated 20 May 2026 for ₹1,50,000.
  - Expected: FY 2025-26 opening = closing = ₹80,000. The expense shows the B-3 warning (Cash ₹80,000 → −₹70,000).
  - Actual: FY 2025-26 opening and closing are ₹1,80,000. FY 2026-27 opens at ₹1,80,000 with a ₹1,00,000 "Reversal" out. The balance on any day from 15 Mar to 31 May is ₹1,80,000, so the B-3 warning for the ₹1,50,000 expense is not shown (balance ₹1,80,000 → ₹30,000). Cash today is correct (₹80,000).
  - Root cause: `vaultFlows` (`lib/domain/ledger/vault_ledger.dart`) moves every `openingCapital` entry to the current `startOn`, but a reversal of an opening entry keeps its own `on`. Once the start moves before that date, the reversed opening counts from S′ until the reversal date. A possible fix, for the Module Lead to decide: in `vaultFlows`, date a reversal of an `openingCapital` entry at `startOn` as well, which makes the pair always cancel. Another option is to block moving the start earlier once an opening reversal exists.
  - Severity: **high**. A financial figure and a past FY closing are wrong with no warning, the B-3 warnings in that window are suppressed, and the Sprint 6 XIRR / Sprint 7 statement would inherit the error. It is reachable through ordinary owner actions, and the sheet's own wording ("can still move earlier") invites them.
- Bug 2: The start FY shows a phantom opening after a correction, even without moving the start.
  - Steps to reproduce: steps 1 and 2 above, then look at the "This year" card for FY 2026-27.
  - Expected: Opening ₹80,000 (F-5: the set-up amounts, as corrected per A-3), with no reversal outflow.
  - Actual: Opening ₹1,80,000, Out: Reversal ₹1,00,000, Closing ₹80,000. The closing and today's balance are correct. `vaultYear` puts only `openingCapital` flows dated on `window.from` into opening. The opening's reversal is dated on the same day, but it counts as an in-window "out".
  - Severity: **medium**. It is a presentation and statement-figure error, and the totals stay correct. The same fix as Bug 1 resolves it if `vaultYear` also treats a reversal of an opening entry dated on `window.from` as part of the opening.

**Human emulator checks (Sprint 3)**

Positive cases:
- Owner flows:
  - The owner sees the Vault tile in Settings and the Vault entry on the dashboard.
  - Set up with Cash ₹50,000 and HDFC ₹2,00,000 → the home shows ₹2,50,000 and the FY opening per account.
- Add entry and Transfer:
  - Add entry → Expense, Fuel, ₹500 → Cash drops by ₹500. The row shows "−₹500" in text colour (not red) and a "Waiting to sync" pill in aeroplane mode.
  - Transfer Cash → HDFC ₹10,000 → the total is unchanged.
- Reverse and Settings:
  - Tap the expense → Reverse with a reason → Cash goes back up, and the rows show Reversed / Reversal markers.
  - Settings → archive the default bank (balance ₹0) → you are asked for the new default, and afterwards the Default pill has moved.
- Layout:
  - On a tablet (≥ 840 dp) the sheets open as dialogs no wider than 560.
  - At font scale 1.3× on a 360 dp phone nothing overflows and amounts don't wrap.

Negative cases:
- Collector access:
  - A collector sees no Vault tile or entry.
  - Deep links to `/vault`, `/vault/setup` and `/vault/settings` land on the dashboard.
- Blocked saves:
  - Set up with every amount ₹0 → the error shows and Save writes nothing.
  - Add entry with "Other" and no note → the error shows and nothing is written.
  - Start date → pick a date after an existing expense → the blocker names the earliest entry and Save is disabled.
- B-3 and the phone clock:
  - An expense larger than the account balance → the amber warning names the account and the balance after, and Save still works.
  - Set the phone date before the Vault start → a banner names both dates (not ₹0).
- Opening correction:
  - Correct the opening, then try a later start → blocked with the "correction … can't be undone" message.
  - Correct the opening, then move the start earlier → see Bug 1 (currently wrong).

**Sprint Test Summary:** 11 passed, 2 failed (Bug 1 high, Bug 2 medium; both in `vault_ledger.dart`, Sprint 1 engine semantics, surfaced by the Sprint 3 correction flow).

**Fix — Sprint 3 Bugs 1 and 2 (attempt 2, orchestrator):** one cause: `vaultFlows` moved opening capital to the current start but booked its reversal on the reversal's own date, and `vaultYear` counted that reversal as an out.
- `lib/domain/ledger/vault_ledger.dart`: a reversal of opening capital now follows the opening to the current start (counted on the start whatever its stored date, and never dropped for being before the start); `vaultYear` counts a same-day reversal of an opening as part of the opening; `startDateChangeBlocker` no longer blocks on any reversal (an opening reversal follows the start).
- `lib/domain/ledger/vault_validation.dart`: start-change message simplified (no "can't move after" branch); new `openingCorrectionOn(original, startOn)` = the later of the start and the original's date, used by `validateVaultOpeningCorrection` and `VaultRepository.correctOpening`, so a correction made after the start moved earlier still satisfies the deployed rule `d.on >= o.on`.
- `lib/features/vault/presentation/widgets/vault_correct_opening_sheet.dart`: note now reads "The correction counts on the Vault start, …, and can't be undone. If the start date changes later, the corrected opening moves with it."
- Effect: the "start can't move later after a correction" limit is gone, too.
- No rules change: `vault_maps.json` md5 unchanged (`7d8ca3b16d89484fee6e696021bb0557`).
- Tests: new group "opening capital correction follows the start" in `test/domain/vault/vault_ledger_test.dart` reproduces the Tester's probes as permanent tests (original start → FY opens ₹80,000, out ₹0; start 1 May → ₹80,000 on 15 / 31 May; start 15 Mar → FY 2025-26 closes ₹80,000, FY 2026-27 opens ₹80,000 with no Reversal out; start 1 Jul → ₹80,000; ordinary reversal keeps its own date). Updated: blocker test, early-opening-reversal edge case, start-change message test, `openingCorrectionOn` test, settings screen test (later start now allowed after a correction).

**Retest (attempt 2), 2026-12-18:**
- `flutter analyze` → No issues found!
- `flutter test` → `02:32 +3266: All tests passed!`
- `cd firebase && npm test` → Test Files 35 passed (35), Tests 1234 passed (1234)
- Bug 1: pass (no overstatement in any window). Bug 2: pass (start FY opens at the corrected amount). The other 11 Sprint 3 checks are unaffected (all Vault UI tests green).

**Sprint 3 result:** passed after fix (13/13), pending the human emulator check.

**Emulator check — Sprint 3 (orchestrator, Pixel 9 Pro emulator, live `microfinance-loan-mgr`, Kani & Co owner), 2026-12-18.** User unlocked the MPIN; everything else driven by adb. Screenshots in `docs/kani/qa/sprint3/`. Run log: no exceptions, no overflow.

| # | Check | Result |
|---|---|---|
| 1 | Dashboard shows owner-only "Set up Vault" card; opens `/vault` (pushed screen, no bottom nav) | pass |
| 2 | Set-up with all ₹0 → "Enter an opening amount above ₹0 for at least one account."; nothing saved | pass |
| 3 | Bank row without name → "Give every bank account a name of 1–40 characters." | pass |
| 4 | Set-up: start 18 Dec 2026, Cash ₹1,00,000, HDFC Bank ··4321 ₹50,000 (default) → cash in hand ₹1,50,000, FY 2026-27 opens ₹1,50,000 | pass |
| 5 | Add entry offers only Expense / Capital added / Owner withdrawal; "Other" without note → "Add a note for "Other"." | pass |
| 6 | Expense ₹2,000 (Cash) → out shown as −₹2,000 in text colour, not red; Today ₹1,48,000 | pass |
| 7 | Transfer of ₹1,20,000 from Cash (₹98,000) → amber B-3 warning, save still enabled; ₹10,000 saved → Cash ₹88,000, HDFC ₹60,000, total unchanged | pass |
| 8 | Reverse without reason → "Add a reason."; with reason → Cash back to ₹90,000; "Reversed" / "Reversal" markers | pass |
| 9 | Add ICICI Bank ··8765; change default to it; note names the selected bank and explains old payments | pass |
| 10 | Correct Cash opening ₹1,00,000 → ₹80,000 (note: "counts on the Vault start … moves with it") → FY opens ₹1,30,000, out excludes the ₹1,00,000 reversal (**Bug 2 fixed live**) | pass |
| 11 | Start → same date: "Pick a different date.", save disabled; start → 1 Dec 2026: opening stays ₹1,30,000 (**Bug 1 fixed live**); loan money since 1 Dec counts (paid out ₹1,49,400 to Cash fallback, collections ₹11,459 to default ICICI); −₹7,941 shown terracotta with "Below ₹0" | pass |
| 12 | Start back to 18 Dec (later, after a correction) allowed; all figures back to ₹1,30,000 / Cash ₹70,000 | pass |
| 13 | 1.3× text: home and year card fit, amounts on one line | pass |

Not checked on device: collector access (needs a collector sign-in; covered by `vault_access_test.dart` and the rules tests), tablet layout (covered by 1024dp widget tests; not run to save memory), offline "Waiting to sync" (covered by widget tests).

QA data now in Kani & Co's Vault (append-only): set-up, the expense and its reversal, the transfer, ICICI account, default bank change, opening correction, two start-date changes.

**Human gate — Sprint 3:** approved by the user 2026-12-18 ("Sure move to next sprint").

### Sprint 4
**Sprint Goal:** On the emulator an owner picks an account when lending or collecting (collectors stamp silently), the money shows in that account's balance on the Vault home, and with no Vault set up the loan flows look and test exactly as before (E-1, E-2).

**kani-orchestrator:role-ui-team — Account picker:**

Files created/modified:
- `lib/features/vault/application/account_stamp.dart` — `AccountStamp.stampFor(type, {paymentMode, picked})` (null without a Vault; an owner's pick wins; otherwise `defaultFor`) and `readAccountStamp(ref)`, the save-time stamp that waits for the company doc (up to `accountStampWait` = 3 s) instead of reading `accountStampProvider` (`off` while loading).
- `lib/features/vault/presentation/widgets/account_picker_field.dart` (new) — `AccountPickerField` (Stitch v13): "Paid out from" (disbursement) / "Into account" (payment), unarchived accounts (Cash first), a "Default" pill on the default bank, and helper text. It renders nothing unless `accountStamp.showPicker` (owner + Vault), so a collector or a company without a Vault opens no Vault listener.
- `lib/features/contracts/data/contract_repository.dart` — `accountId` on `CreateContractCommand` / `CreateInterestLoanCommand`; `planNewContract(disbursementAccountId:)`; onboarding passes `stampAccounts` / `defaultBankAccountId`; the resumer copies the queued `accountId`.
- `lib/features/contracts/data/onboarding_plan.dart` — `OnboardContractCommand.stampAccounts` / `defaultBankAccountId`; `planOnboarding` computes every account once (disbursement → Cash, payments → `defaultAccountFor(mode)`); `onboardingPaymentTx(accountId:)`; queue entries carry it.
- `lib/features/contracts/data/onboarding_queue.dart` — `QueuedPayment.accountId` (compact key `k`, written only when set).
- `lib/features/rollover/data/rollover_repository.dart` — `RolloverCommand.accountId` → the new loan's disbursement only (dropped with ₹0 net cash; the `rolloverSettlement` never carries one).
- `lib/features/payments/data/payment_repository.dart` — `accountId` on `RecordPaymentCommand`, `RecordCombinedPaymentCommand` (copied by `_planPayment` onto every part) and `AddOnboardingPaymentCommand`.
- `lib/features/contracts/application/contract_providers.dart`, `lib/features/payments/application/payment_providers.dart`, `lib/features/rollover/application/rollover_providers.dart` — the use-cases take an optional `accountId` (the owner's pick) and stamp `readAccountStamp(...).stampFor(...)`. Onboarding and the onboarding repair auto-stamp by mode, with no picker.
- `lib/features/contracts/presentation/screens/create_contract_screen.dart` (both loan kinds, under the amounts), `lib/features/rollover/presentation/screens/rollover_screen.dart` (under the settlement, only while net cash > 0), `lib/features/payments/presentation/screens/record_payment_sheet.dart` (under the mode, hidden on a waiver close), `lib/features/payments/presentation/screens/combined_payment_sheet.dart` (one picker) — the picker wired in.
- Tests: `test/features/vault/account_stamp_flows_test.dart` (20; real use-cases over fake Firestore) and `test/features/vault/account_picker_field_test.dart` (14 widget tests: record payment at 400 / 1200, rollover, new loan at 400 / 1200, combined). Test harnesses `contract_test_support.dart` (`contractOverrides(company:)`), `contract_widget_harness.dart` and `payment_widget_harness.dart` gained an optional `company` parameter. No existing test body changed.

Key decisions:
- **The form keeps only the pick.** `picked` stays null until the owner touches the field, and the field shows `defaultFor(type, mode)`. So a mode change re-defaults it (cash → Cash; UPI / bank → default bank, or Cash) until it is touched. The save passes the same `picked`, and `stampFor` resolves it. A collector's pick (none is possible) and any pick without a Vault are ignored, so E-2 cannot leak an `accountId`.
- **Save time, not build time.** Every write path calls `readAccountStamp`: it uses the company doc if it is already loaded, else listens until the first value arrives. A plain `ref.read(...future)` never resolves on a paused (unlistened) Riverpod 3 provider; that showed up in two onboarding-repair tests and is fixed by listening. This closes the Sprint 2 "off until the company doc loads" limitation for the save path (tested: a collector UPI payment saved before the company doc arrives is still stamped with the default bank).
- **Collector without a default bank:** follows `defaultAccountFor`, so UPI / bank → `cash`, rather than leaving the payment unstamped.
- **Onboarding** stamps are computed once in `planOnboarding` and stored in the queue entry (`k`), so resumed chunks write exactly what batch 1 planned, even if the default bank changes in between. The rules check only the queue's size and count, not the keys of each entry, and an onboarding tx with `accountId` passes `txAccountOk`. No rules change was needed. Payments dated before the Vault start are still excluded by the engine (by date).
- **Not stamped (out of scope / per contract):** a waiver close's cash payment (falls back by mode, E-3), reversals, waivers, reschedules and rollover settlements.
- Rollover and the dialogs keep their existing ≤ 560 width (`AppSizes.dialogMaxWidth` / the adaptive sheet); the picker is a normal 56dp field inside them.

Known limitations:
- If the company doc has not arrived within 3 s at save time (a cold start, offline, with no cache), the write stamps nothing, so it falls back per E-3 (UPI → the current default). This is rare, because the doc is normally cached.
- The picker hides itself while the Vault accounts are still loading. A save in that instant stamps the mode default, which is the same value the field would show.
- Not checked on a device: the emulator was not used, as instructed.

Test results: `flutter analyze` → No issues found! `flutter test` → **+3300: All tests passed!** (3,266 + 34 new). `cd firebase && npm test` → **Test Files 35 passed (35) · Tests 1234 passed (1234)**. `firestore.rules` is unchanged; nothing was deployed or committed.


**Module Lead — Sprint 4 Review (attempt 1):**
Date: 2026-12-19

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- `accountId` is set only on disbursement / payment txs, never on reversal / waiver / reschedule / rollover settlement, matching the deployed rules (`firestore.rules` unchanged; 1,234 rules tests green).
- E-2: no Vault → no key and no picker; existing test bodies unchanged (only optional `company` params added to three harnesses).
- Save-time stamp waits up to 3 s for the company doc instead of silently writing nothing; accepted, with the fallback (E-3) for an offline cold start with no cache.
- Onboarding plans the stamp once (queue key `k`) so resumed chunks match batch 1.
- Accepted limitation: the cash part of a waiver close is unstamped (falls back by mode per E-3).
- For the Tester: verify the 3 s wait can't double-submit or leave the Save button frozen; collector combined payment; rollover net-cash 0 vs > 0; archived accounts hidden; onboarding resume writes the planned accounts.

**Tester — Sprint 4 Results (attempt 1):**
Date: 2026-12-19. Probes ran as temporary tests (`test/features/vault/zz_tester_probe_sprint4_test.dart`, `..._widget_test.dart`) and were deleted afterwards. Production code, rules, Firebase and the emulator were not touched.

Runs:
- `flutter analyze` → `No issues found! (ran in 9.0s)`
- `flutter test` → `02:32 +3300: All tests passed!`
- `flutter test test/features/vault test/features/payments test/features/contracts test/features/rollover` → `00:56 +799: All tests passed!`
- `cd firebase && npm test` → `Test Files  35 passed (35)` · `Tests  1234 passed (1234)`

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | E-2, no Vault: owner + collector record, combined payment (both roles, with a pick passed in), interest loan, rollover with net cash, reversal | happy | No `accountId` key on any tx, and no picker | Probe P1: the disbursement, payment, reversal and rolloverSettlement docs have no `accountId` key. The suite's E-2 tests (new loan, payment, widgets at 400 / 1200) pass | pass |
| 2 | E-1 owner defaults: cash → `cash`, UPI / bank → default bank, re-default on mode change until touched, a pick wins, archived ICICI never offered | happy | Per E-1 | `account_picker_field_test` "defaults by mode, re-defaults until touched, archived hidden, pick saved" passes at 400 and 1200. `account_stamp_flows_test` E-1 group passes | pass |
| 3 | Owner, no default bank, UPI / bank | edge | `cash` (`defaultAccountFor`) | `cash` (flows test "UPI with no bank account goes to Cash") | pass |
| 4 | Collector: no picker; UPI → default bank even when a pick is passed; cash → `cash`; bank with no default → `cash`; combined payment puts the same account on every part | happy | Silent stamp | All pass (flows + widget tests; combined collector parts `[hdfc, hdfc]`) | pass |
| 5 | Rollover: net cash > 0 vs ₹0 | edge | The pick goes on the new disbursement only; the settlement never has one; at ₹0 there is no picker and no key anywhere | Pass (flows tests; widget test "gone at ₹0 net") | pass |
| 6 | Vault on: waiver close (UPI cash part + waiver), reversal of a stamped payment, reschedule | failure | None carries `accountId` (the live rules would deny it) | Probe P5: the reversal, the waiver and the waiver's cash payment have no key. Reschedule: `contract_repository.dart` builds its `TxType.reschedule` tx without `accountId` (code trace) | pass |
| 7 | Onboarding: plan-time stamp kept in queue key `k`; resumed chunks write the same accounts; no Vault → no `k` and no key | happy/edge | Per notes | Flows onboarding group passes (`batchMaxItems: 2`, resumer replays the queue; 6 txs all as planned) | pass |
| 8 | Rule shape: every tx written by the flows with a Vault (record, combined, new loan, interest loan, rollover, waiver, reversal) | failure | `accountId` only on disbursement / payment, and only `cash` or an existing account | Probe P5 mirrors `txAccountOk`: every doc passes. The rules suite (1234) is green, with `firestore.rules` unchanged | pass |
| 9 | `vaultFlows` balances: new loan picked SBI ₹30,000, bank payment picked HDFC ₹1,000, untouched cash payment ₹500 | happy | SBI −₹30,000, HDFC +₹1,000, Cash +₹500 | Probe P9: exactly that | pass |
| 10 | 3 s wait: the company doc never arrives (collector, UPI) | failure | Save finishes in about 3 s and writes no `accountId` (E-3 fallback) | Probe P7a: finished in 3–5 s, with no key | pass |
| 11 | 3 s wait: double-submit or a frozen button | edge | One write; the button is re-enabled or the sheet closes | Code trace: `FormGate.trySubmit` sets `_saving` synchronously and returns false while it is set. Save is `onPressed: null` with a spinner while saving. `readAccountStamp` always resolves (the `onTimeout` never throws), then `_done` or `_gate.failed()`. A widget probe could not be built, because the harness cannot override `activeCompanyProvider` twice | pass (by trace) |
| 12 | 3 s wait while the active company switches (the new company's doc is still loading and Riverpod keeps the previous company's value) | failure | Nothing is stamped, or only the new company's values | Probe P7b: after switching, the state is `AsyncLoading<Company?>` with `defaultBank=bank-of-A`, and `accountStampProvider` = `silent, bank-of-A`. The new company's UPI payment was written with **`accountId: bank-of-A`** | **fail** |

**Bugs Found:**
- Bug 1: A save in a company whose doc is still loading stamps the **previous** company's default bank and Vault state.
  - Steps to reproduce:
    1. Company A has the Vault set up, with HDFC as the default bank.
    2. Offline, create company B (no Vault). Its register batch is pending, so `watchCompanyScoped` returns `neverStream` and `activeCompanyProvider` stays `AsyncLoading`. A slow first load after "Switch company" without a cache does the same.
    3. In B, add a borrower and a loan, then record a UPI payment.
  - Expected: no `accountId` on either tx. B has no Vault (E-2); the Module Lead accepted "an unloaded doc stamps nothing".
  - Actual: Riverpod 3 keeps A's value on `AsyncLoading`. `readAccountStamp` fails its `is AsyncData` check, waits 3 s, then `onTimeout: () => current.value` returns **A's** company doc. B's disbursement gets `accountId: 'cash'`, which violates E-2 but is allowed by the rules (O1). B's UPI payment gets `accountId: 'hdfc'`. `txAccountOk` denies it at sync, because `companies/B/vaultAccounts/hdfc` does not exist. The whole batch is rejected, so the queued payment and its activity entry are lost.
  - Also: `accountStampProvider` uses `.select((a) => a.value)`, so it shows A's stamp (picker or silent) while B is loading. The picker stays hidden only because B's `vaultAccountsProvider` is empty.
  - Suggested fix (Module Lead to decide), in `lib/features/vault/application/account_stamp.dart`:
    - `onTimeout` should return `null`.
    - The listener should complete only on a value that is not loading.
    - `accountStampProvider` should use `a is AsyncData ? a.value : null`, or check `company.id == activeCid` in both places.
  - Severity: **medium**. The path is rare (offline new company, or a switch with no cache plus a save within that window), but it loses a payment silently at sync and breaks E-2.

Observation (not a bug): a pick of an account that another device archives while the form is open shows Cash in the field, but the save still writes the archived id. The rules allow archived accounts and `resolveTxAccount` keeps them, so no money is lost. The default bank cannot be archived (rules line 1118), so the untouched default is never affected.

**Human emulator checks (Sprint 4)**

Positive cases:
- Owner, Vault set up (Cash, HDFC default, SBI, an archived ICICI):
  - New loan (upfront, then interest): "Paid out from" shows Cash. Save → Vault home: Cash drops by the net payout.
  - Pick SBI on another loan: SBI drops instead.
  - Record payment: UPI shows HDFC with the "Default" pill. Switch to Cash → shows Cash. Switch to Bank → HDFC. Pick SBI, then switch to Cash → stays SBI. Save → SBI rises. ICICI is never in the list.
  - Combined payment over two loans: one "Into account" picker. Pick SBI → SBI rises by the full amount, and both loans' activity shows the payment.
  - Rollover with net cash > 0: "Paid out from" (Cash) under the settlement. Pick HDFC → HDFC drops by the net cash only.
  - Onboard an existing loan with past cash and UPI payments: Cash and HDFC reflect them (the ones dated on or after the Vault start).
- Collector (same company): no picker anywhere. A UPI payment → HDFC rises on the owner's Vault home. A cash payment → Cash rises. A combined UPI payment → HDFC rises by the full amount.

Negative cases:
- A company with no Vault: no "Paid out from" or "Into account" field on New loan, Rollover, Record payment or Combined payment. Payments save as before.
- Rollover with net cash ₹0: no picker, and no Vault balance moves.
- Record payment → Close with waiver: no picker. The Vault moves by the cash part only (by mode).
- Reverse a payment stamped SBI: SBI drops back. Reschedule an installment: no Vault balance moves.
- Aeroplane mode, owner, record a UPI payment: it saves ("will sync") within about 3 s, and Save cannot be tapped twice.
- Bug 1 (currently wrong): with company A's Vault set up, create a new company B in aeroplane mode, add a loan and record a UPI payment, then go online. The payment is rejected at sync and disappears.

**Sprint Test Summary:** 11 passed, 1 failed (Bug 1, medium: a stale company doc is used by the save-time stamp during a company switch or a pending registration).


**Fix — Sprint 4 Bug 1 (attempt 2, orchestrator):** a save while a switched-to company's doc was loading used the previous company's doc (Riverpod keeps the old value during `AsyncLoading`).
- `lib/features/vault/application/account_stamp.dart`: `accountStampProvider` uses only a delivered doc (`a is AsyncData ? a.value : null`, so `AccountStamp.off` while loading); `readAccountStamp` completes only on `AsyncData` (an `AsyncError` → no stamp) and its 3 s timeout returns null, never the stale value. No doc → no `accountId`, so the E-3 fallback applies and the live rules never see a foreign account id.
- Test: `test/features/vault/account_stamp_flows_test.dart` "after a switch, the previous company's bank is never stamped" ×2 (new doc arrives without a Vault / never arrives). Both fail on the old code (`+0 -2`) and pass with the fix.
- The Tester's minor observation (an account archived on another device while the form is open) is accepted as is: rules allow it and the Vault resolves it.

**Retest (attempt 2), 2026-12-19:**
- `flutter analyze` → No issues found!
- `flutter test` → `02:10 +3302: All tests passed!`
- `cd firebase && npm test` → Test Files 35 passed (35), Tests 1234 passed (1234). (A first run during a >2 h machine stall reported 1 failure with no rules or rules-test change since the last green run; the rerun was green.)
- `firebase/firestore.rules` is still byte-identical to the live ruleset.

**Sprint 4 result:** passed after fix (12/12), pending the human emulator check.

**Emulator check — Sprint 4 (orchestrator, Pixel 9 Pro emulator, live `microfinance-loan-mgr`, Kani & Co owner), 2026-12-19.** Approved by the user ("FIRE EMULATOR AND VERIFY"). Screenshots in `docs/kani/qa/sprint4/`. Run log: no exceptions, no overflow.

| # | Check | Result |
|---|---|---|
| 1 | New loan (not saved): "Paid out from: Cash" with "Loans are paid out from Cash unless you choose."; list = Cash, HDFC ··4321, ICICI ··8765 "Default" | pass |
| 2 | Record payment, Loan #06 (QA Test Borrower): UPI → "Into account: ICICI ··8765 · Default"; Cash → Cash ("Cash payments go to Cash."); Bank → ICICI; back to UPI → ICICI (re-defaults until touched) | pass |
| 3 | Owner picks HDFC ··4321, records ₹198 UPI (interest due) → "Recorded ₹198" | pass |
| 4 | Vault home: HDFC ₹60,000 → ₹60,198; cash in hand ₹1,30,198; ICICI (default) unchanged ₹0; entry "Collection · QA Test Borrower · Loan #06, HDFC Bank ··4321, in ₹198" | pass |
| 5 | Background colour check: Vault and loan screens both `#F8F9FA` (Sprint 3 screenshots looked grey because the emulator display was dimmed then) | pass |

Not checked on device: collector silent stamp and combined payment (covered by `account_stamp_flows_test.dart` / `account_picker_field_test.dart`), rollover picker (no rollover was made, to avoid more live data).

QA data added: one ₹198 UPI payment on Loan #06 (QA Test Borrower, Kani & Co), stamped HDFC ··4321.

Recheck (read-only), 2026-12-19: the live server holds the payment (`transactions/8a152cc5-…`, `type: payment`, `mode: upi`, `amountPaise: 19800`, `accountId: e4f131b9-…` = HDFC Bank ··4321, created 04:40:03Z), so the deployed rules accepted the stamped `accountId`. Vault home still shows it under HDFC after the app restart.

### Sprint 5
**Sprint Goal:** On the emulator an owner adds a lender, records money received / interest paid / principal repaid (blocked above `maxRepayable`), sees interest due and next due (D-3, D-4 as named tests), and gets a lender-interest reminder that deep-links to the Record interest form.

**kani-orchestrator:role-ui-team — Lender engine:**

Files created/modified:
- `lib/domain/ledger/lender_interest.dart` — pure-Dart `replayLender(lender, entries, {required asOf, required startOn})` → `LenderState` (`periods`, `outstandingPrincipal`, `originalAmount`, `totalReceived`, `totalPrincipalRepaid`, `accruedDue`, `interestPaid`, `interestDue`, `paidInAdvance`, `paidInFy(fy)`, `nextDue`, `maxRepayable(on)`), plus `LenderPeriod` and `LenderDue`. Plain final classes, no freezed, no model change (`vault_maps.json` md5 unchanged `7d8ca3b1…0557`).
- `test/domain/vault/lender_interest_test.dart` — 26 tests: D-3 and D-4 named, 31st-of-month, leap year (Feb 2028), half-up rounding, full repayment (monthly and flat), rate schedule, opening principal/original, reversal drop, filtering, invalid pre-start data. 100% lines (123/123) and 100% branches (49/49 BRDA) for `lender_interest.dart` (`flutter test --branch-coverage`).

Key decisions:
- **`startOn` is a required named parameter** (the Vault start): Section 2 says opening principal accrues from `startOn`, which the lender doc does not carry. Callers pass `VaultSettings.startOn`.
- The first period is the due-date period that contains the accrual start (opening principal → `startOn`, else the first receipt), so a receipt on 15 Apr with due day 1 accrues 16/30 of April's interest, payable 1 May.
- A day's base is taken at the end of the day: a receipt counts from its own date, a repayment lowers the base from its own date (D-3), and a full repayment accrues nothing on that day.
- Periods with no principal at work (base 0 every day) are left out of `periods`. The last period may be the current one (`dueOn > asOf`); its accrual is a projection assuming no further entries, and is also returned as `nextDue`.
- `nextDue` = the first due date strictly after `asOf` (a due date equal to `asOf` is already in `accruedDue` / `interestDue`). `nextDue.accrued` is that period's interest; `nextDue.payable` = max(0, accruedDue + accrued − paid), i.e. arrears plus the period less any advance. `null` when no principal is at work in the current period. Task 12 should use `interestDue` on a due date and `nextDue` for the upcoming one.
- Reversed lender entries are dropped **whatever the reversal date** ("as if it never happened"), even for a historic `asOf`. Entries dated after `asOf` are otherwise ignored.
- `maxRepayable(on)` uses all live entries (also after `asOf`): the outstanding at the end of `on`, lowered by any later repayment so no later day goes negative, floored at 0. It equals "outstanding as of its date" when nothing later exists.
- Rate: the last `rates[]` step (list order) with `from <= period.from`; if none, the first step (so a lender whose first rate is dated mid-period still accrues in that period); 0 for an empty list.
- Flat: base = max(openingOriginal, openingPrincipal) + received to day d while outstanding > 0. An opening original with zero opening principal still adds to later receipts' base (literal reading of "opening + all received").
- Integer maths: `(2·Σbase·rateBps + D) ~/ (2D)` with `D = 10000 × periodDays`; 64-bit ints (Android VM) give ample headroom.

Known limitations:
- No lender-specific validation messages here (`maxRepayable` only returns the amount); the "blocked with a message" copy belongs to Task 11's form.
- Day-by-day loop from the first period to `asOf`: O(days); fine for years of data, not measured on a low-end phone.


**kani-orchestrator:role-ui-team — Lenders data + UI:**

Files created/modified:
- `lib/domain/ledger/lender_validation.dart` (new) — pure validators shared by the form and the repository: `validateNewLender`, `validateLenderEdit`, `parseLenderRateBps`, `lenderNextPeriodStart(dueDay, today)` (first due date strictly after today), `lenderRateOn`, `lenderScheduledRate`, `LenderFields`.
- `lib/domain/ledger/lender_interest.dart` — adds `LenderPeriodStatus` / `LenderPeriodRow`, `LenderState.periodRows` (interest paid applied oldest period first: paid / part paid / due / accruing) and `oldestUnpaidDueOn`. The replay itself is unchanged.
- `lib/domain/ledger/ledger.dart` — exports `lender_interest.dart` and `lender_validation.dart`.
- `lib/features/vault/data/lender_repository.dart` (new) — `LenderRepository`: `watchLenders`, `addLender` (one batch: the lender doc with a single rate step from the Vault start, plus one `lenderAdded` activity) and `editLender` (an `update()` of the allow-listed keys only, plus one `lenderEdited` activity; a new rate appends `{from: next period start, rateBps}`; returns null when nothing changed; removing the phone uses `FieldValue.delete()`).
- `lib/features/vault/application/vault_providers.dart` — `lenderRepositoryProvider`, `vaultLendersProvider` (owner only: no listener for anyone else) and `lenderStatesProvider` (`AsyncValue<List<LenderState>>`, from `replayLender(asOf: today, startOn: Vault start)`, sorted by name).
- `lib/features/vault/application/vault_actions.dart` — `addLender`, `editLender`, `recordLenderEntry` (through `VaultRepository.recordEntry`, passing `lenderOutstanding = replayLender(...).maxRepayable(on)` for a principal repayment). `reverseEntry` now passes the lender, so a reversed lender entry's activity is logged on the lender.
- `lib/features/vault/application/lender_view.dart` (new) — labels over the figures (`lenderTermsLine`, `lenderBadge`, `lenderPeriodStatusLabel`, `ordinalDay`), `lenderTotals`, `lenderItems` and `lenderHistoryProvider` (the lender's rows of `vaultFlows`).
- `lib/features/vault/application/vault_home_view.dart` — `vaultItems(lenderNames:)`: Vault home lender rows read "Lender interest paid · Ramesh Capital".
- `lib/features/vault/presentation/screens/lenders_screen.dart` (new) — `/vault/lenders` and `/vault/lenders/:id`. Compact and medium: list → full-screen detail. Expanded: `ListDetailLayout` 40/60 with in-place selection.
- `lib/features/vault/presentation/widgets/` (new, one public widget each): `lender_list_tile.dart`, `lender_status_pill.dart`, `lender_summary_card.dart` ("Owed to lenders", interest due, interest paid in the FY), `lender_detail_view.dart` (outstanding, terms, status, Record interest / Repay principal / Money received, totals, periods, history), `lender_edit_button.dart`, `lender_form_sheet.dart` (Add / Edit lender), `lender_entry_sheet.dart` (the three lender entries, plus `lenderInterestPage` for the deep link).
- `lib/features/vault/presentation/screens/vault_home_screen.dart`, `vault_entry_points.dart` — the lender summary on the Vault home with "View N lenders" → `/vault/lenders`.
- `lib/core/routing/app_router.dart` — `AppRoutes.vaultLenders`, `vaultLender(id)` and `vaultLenderInterest(id)`, and the nested routes `/vault/lenders`, `/vault/lenders/:id` and `/vault/lenders/:id/interest` (an `AdaptiveSheetPage` over the lender), each behind `vaultRedirect`.
- Tests:
  - `test/domain/vault/lender_validation_test.dart` (21): validators, next period start incl. 31st / February, rate lookup, period rows (paid / part paid / due / accruing, advance, due today). `lender_interest.dart` and `lender_validation.dart` are at 100% lines and branches.
  - `test/features/vault/lender_repository_test.dart` (10): one batch + one activity, the rules' create keys and update allow-list, rate append from the next period start, phone removal, no-op edit, second rate change refused, collector refused.
  - `test/features/vault/lender_view_test.dart` (7): labels, every badge branch, totals.
  - `test/features/vault/lender_screens_test.dart` (17): list → detail at 360 / 1024 × 1.0 / 1.3; empty and unknown id; Add lender FormGate "error visible ⇔ save blocked" at 360 / 1024 × 1.3 (flat lender needs the original; one batch; no cash entry); Edit (rate from 1 Jan 2027, unchanged closes, second change blocked); Record interest prefilled at 360 / 1024 × 1.3; Repay principal blocked above the outstanding plus B-3 on Cash (never blocks); Money received; deep link at 360 / 1024; Vault home summary → list; collectors attach no lender listener.
  - Support: `vault_test_support.dart` (`lenderRepo`, `readLenders`), `vault_forms_support.dart` (lender repo override), `vault_ui_support.dart` (lender routes, `VaultScenario.lenders`).

Key decisions:
- **The first rate step starts at the Vault start.** The replay falls back to the first step anyway. Dating it at the start keeps every later step (always the next due date after today) strictly later, which the rules require.
- **A rate change applies from `lenderNextPeriodStart`**, the first due date strictly after today. On the due date itself, the period that starts today has already begun, so the change applies from the next one. Because the schedule is append-only and each step must be later than the last, a second change before a saved step starts is **blocked** with "A new rate from <date> is already saved. You can change it again after that date." It is never silently moved to a later period.
- **No uniqueness rule on lender names.** The spec asks for none (it does for accounts and categories), and two people may share a name.
- **Phone in a FormGate form:** a `TextField` that reuses `IndianMobileInputFormatter` and the `+91` prefix. `PhoneField` reports errors through a `Form` validator, which FormGate cannot drive. The domain validator checks the E.164 pattern itself, because `core/phone` imports Flutter and the domain must stay pure.
- **Status pill:**
  - unpaid interest from an earlier due date → terracotta "Interest overdue · ₹X";
  - only today's interest unpaid → amber "Interest due today · ₹X";
  - interest overpaid → sage "Paid in advance ₹X" (D-2);
  - otherwise → amber "Interest due 20 Dec · ₹X" (the next due's payable);
  - nothing outstanding → neutral "No principal outstanding".
  
  Each pill has an icon and a label.
- **Periods** come from `LenderState.periodRows` (domain), with payments applied oldest first. Each row is labelled "Due <date>" with its date range and rate, instead of Stitch's month name, because a period with due day 20 spans two months.
- **Record interest** is pre-filled with `interestDue` when it is above ₹0. Accounts default to the default bank (unarchived), else Cash.
- **Repay principal** is validated against `maxRepayable(on)` for the chosen date, both in the form (frozen view) and again at save time in `VaultActions`. The message is "More than the ₹X outstanding to <lender>." (`validateVaultEntry`).
- **B-3** (amber, never blocking) applies to principal repaid and interest paid, not to money received.
- **History** reuses `VaultItemTile` in an edge-to-edge bordered list, as on the Vault home. A padded card made the tile's amount overflow at 360 dp × 1.3. A reversible row opens the existing Reversal sheet.
- **Not reproduced from Stitch:** "18% a year" (rates are per month only), the bottom navigation on pushed screens, and ALL CAPS labels.
- The rules were not changed. The writes conform to the deployed `vaultLenders` create keys, the update allow-list and the append-only `rates` check, and lender entries go through the existing `vaultEntries` rules. No `firebase` npm run was needed.

Known limitations:
- Reversing a "money received" entry that a later principal repayment depends on is not blocked (the reversal sheet does not consult the lender replay), so that lender's outstanding can then show below ₹0. Worth a guard in the reversal flow later.
- The expanded list-detail selection is local state: tapping a lender on a tablet does not change the URL, so back leaves the Lenders screen.


**Module Lead — fix during Task 11 review (orchestrator), 2026-12-19:** reversing a lender "money received" entry that later principal repayments rely on could leave the lender's outstanding below ₹0 (the developer's known limitation 1).
- `lender_interest.dart`: `LenderState.overRepaid` is true when, at the end of any date, repaid principal exceeds opening plus received principal. It covers all live entries, including those after `asOf`.
- `vault_validation.dart`: `validateVaultReversal` takes an optional `lenders`. Reversing `lenderReceived` is blocked when the replay without it is over-repaid: "Later principal repayments to {name} would be more than was borrowed. Reverse those repayments first."
- `VaultRepository.reverseEntry` passes the entry's lender, and `vault_reversal_sheet.dart` passes `vaultLendersProvider`, so the error and the blocked save agree (FormGate).
- `test/domain/vault/lender_reversal_guard_test.dart` has 9 tests.
- Results: `flutter analyze` clean; `flutter test` → `03:06 +3392: All tests passed!`. The developer's 2 timeouts in an earlier 24-minute run did not recur.


**kani-orchestrator:role-ui-team — Lender reminders:**

Files created/modified:
- `lib/domain/ledger/lender_notification_plan.dart` (new): pure `planLenderNotifications({prefs, today, nowMinuteOfDay, lenders, companyName, companyId, windowDays, maxReminders})` → `PlannedNotification`s of kind `lenderInterest`, ids `3000 + n`, at the digest time. The body reads "Interest due to Ramesh Capital: ₹15,000 today". `maxLenderReminders = 100`.
- `lib/domain/ledger/notification_plan.dart`: adds `NotificationKind.lenderInterest`, `lenderInterestIdBase = 3000`, and `PlannedNotification.lenderId` (part of equality and hashCode). The loan plan is unchanged.
- `lib/domain/ledger/ledger.dart`: exports the new plan.
- `lib/domain/models/user_settings.dart` (+ regenerated `.freezed` / `.g`): `NotificationPrefs.lenderReminderEnabled`, `@Default(true)`.
- `lib/features/notifications/application/notification_providers.dart`:
  - `notificationPayload` maps `lenderInterest` to `AppRoutes.vaultLenderInterest(id)`, tagged `c=`.
  - `CollectionNotificationScheduler` also listens to `lenderStatesProvider` and `vaultReadableProvider`.
  - `_plan` merges both plans into the single `replaceAll`.
  - `_lenders()` returns none unless the user is an owner. It also returns none before the Vault is set up, while the lender figures load, and on an error.
- `lib/features/notifications/data/local_notification_gateway.dart`: new Android channel `vault_lender_interest` ("Lender interest reminders").
- `lib/core/routing/app_router.dart`: `isNotificationTarget` also accepts `/vault/lenders/<id>/interest` with no query other than `c=`. `vaultRedirect` still guards the route.
- `lib/features/settings/presentation/widgets/notification_settings_group.dart`: new switch `notif_lender`, "Lender interest reminders". Its subtitle reads "A reminder on this phone on each lender's interest due date, at the digest time. Lenders are never messaged." It shows only when the role is owner and `company.vaultEnabled` is true, so the Settings screen attaches no Vault listener.
- `lib/features/settings/application/settings_providers.dart`: turning the lender switch on also triggers the OS permission check, as the other kinds do.
- Tests:
  - `test/domain/vault/lender_notification_plan_test.dart` (18): D-5 named; arrears included; digest-time cut-off and custom time; setting off; the other collection settings do not affect it; next due inside and outside the window (edge day); due-date-only rule; nothing unpaid or paid in advance → none; nothing outstanding and nothing due → none; fully repaid with interest still due → reminded; stale `asOf` skipped; ordering by date then lender order with ids 3000+n; cap; no id collision; unmodifiable.
  - `test/features/notifications/lender_reminder_scheduler_test.dart` (9), real providers on a fake Firestore Vault: the owner gets the reminder with the deep-link payload, merged into the scheduler's plan; a loan-side re-plan keeps it; recording the interest removes it; the setting off removes it; past the digest time → none; a collector → none (no lender listener); an owner with no Vault → none; payload mapping and `isNotificationTarget` accept and reject cases.
  - `test/features/notifications/lender_deep_link_test.dart` (1): the real `App` (MPIN unlock), with the reminder taken from the in-memory gateway and tapped. It opens `lender_entry_sheet` "Record interest" with "Interest due ₹15,000".
  - `test/features/settings/lender_reminder_setting_test.dart` (4): hidden for an owner with no Vault and for a collector. For an owner with a Vault at 360 and 1024 dp × 1.3, it is shown and on by default, and turning it off writes `notifications.lenderReminderEnabled: false`.
  - Changed: `test/domain/models/models_round_trip_test.dart` (the new key in the nested map) and `test/features/settings/settings_test_support.dart` (an optional `vaultEnabled` on `pumpSettingsApp`).
- Coverage: `lender_notification_plan.dart` has 100% lines (28/28) and 100% branches (9/9 BRDA hit, `flutter test --branch-coverage`).

Key decisions:
- **When a reminder fires:**
  - On a due date equal to today (digest time still ahead), the reminder is for `interestDue`, arrears included, so the figure matches the Record interest form's "Interest due".
  - On `nextDue.dueOn` inside the 14-day window, it is for `nextDue.payable`, assuming nothing more is paid before then (as the loan plan does). Any lender entry or reversal re-plans.
  - With monthly due dates, a lender has at most one reminder per window.
- **Nothing to pay means no reminder.** The spec's rule (no outstanding principal and no interest due) is checked explicitly. A ₹0 amount (paid in advance, or nothing unpaid on the due date) also gets no reminder.
- **No reminder between due dates.** Arrears on a day that is not a due date do not get a daily reminder. D-5 says "on each lender's interest due date", and the lender status pill already shows overdue interest.
- **Settings:** the reminder follows the digest time and its own switch. It does not depend on the digest or overdue-nudge switches, which belong to the loan side.
- **The collection plan never waits for lenders.** If the lender figures are loading or have an error, the loan plan is scheduled without them, and the listener re-plans when they arrive. A Vault fault can never stop collection reminders.
- **A lender replayed for a different day than the portfolio is skipped** (the plan checks `LenderState.asOf == today`). This happens around midnight, when `todayProvider` and the portfolio tick apart; the next re-plan adds the reminder back. Because `nextDue` is strictly after `asOf`, today's reminder is never doubled.
- **Owner gate in two places.** `lenderStatesProvider` is already owner-only, and the scheduler also checks `vaultReadableProvider`. The route keeps `vaultRedirect`, so a stale payload on a device that became a collector's goes home.
- **No rules change.** Prefs live in `user_settings/{uid}`, which the rules allow as `read, write: if isSelf(uid)` with no key allow-list. `firebase/firestore.rules` was not touched.

Known limitations:
- No reminder for arrears between due dates, and none for a fully repaid lender with leftover unpaid interest after that due date (see Key decisions).
- Results: `flutter analyze` clean. The new and affected suites pass. One full `flutter test` run, on a loaded machine, took more than 18 minutes and timed out 1 test. A second full run, also slow, timed out 7 tests in `test/features/form_gate/loan_forms_gate_test.dart` at the 10-minute per-test limit. On its own that file passes, 14 tests in 11 s. None of the timed-out tests touch notifications. Running `test/domain`, `test/features/{notifications,settings,vault,form_gate,dashboard}` together gives `+1626: All tests passed!`. The full suite should be re-run once the machine is idle.

**Module Lead — Sprint 5 Review (attempt 1):**
Date: 2026-12-19

Checklist:
- [x] Component alignment with tech design (`lender_interest.dart` `replayLender` with an added `startOn`; `LenderRepository` add / edit with rate append; `lenderStatesProvider` owner-only; Lenders list and detail with `ListDetailLayout`; entry forms through `VaultRepository.recordEntry`; `lender_notification_plan.dart` with id base 3000 and the digest time; `lenderReminderEnabled`; one merged `replaceAll`; deep link `/vault/lenders/:id/interest`)
- [x] Interface consistency (Task 12 uses Task 10's `interestDue` / `nextDue.payable` and Task 11's route; Task 11 passes the Vault start as `startOn`)
- [x] No hardcoded secrets
- [x] Input validation present (`lender_validation.dart` shared by the forms and the repository; repayments capped at `maxRepayable(on)`, rechecked at save; reversal of money received guarded by `overRepaid`)
- [x] Error handling at integration points (the scheduler plans no lender reminders on load or error and never delays the loan plan; collectors and no-Vault companies subscribe to nothing)

**Findings:**
- One issue was found and fixed in review: reversing lender money received could take a lender's outstanding below ₹0 (see the fix above).
- No rules change was needed. Lender writes fit the deployed `vaultLenders` and entry rules, and the reminder pref lives in `user_settings/{uid}` (self-only, no key list).
- The `dart format` side effect was checked: no file outside the sprint's scope changed beyond those already modified at the start of the session.
- Accepted for now: on an expanded layout, choosing a lender does not change the URL, so Back leaves the Lenders screen.
- Accepted for now: no reminder repeats between due dates for arrears; the status pill shows them, as D-5 specifies "on each due date".
- Verification: `flutter analyze` is clean, and `flutter test` → `02:41 +3424: All tests passed!` (32 new reminder tests). The rules suite was not rerun because no rules or rules tests changed.

**Tester — Sprint 5 Results (attempt 1):**

Method: code trace of `lender_interest.dart`, `lender_validation.dart`, `lender_notification_plan.dart`, `vault_validation.dart` (reversal guard), `lender_entry_sheet.dart`, `notification_providers.dart`, `app_router.dart` and `app.dart`, plus probe tests. Domain probes P1–P19 were in `test/domain/vault/lender_sprint5_probe_test.dart`. A widget probe for collector route access was in `test/features/vault/lender_access_probe_test.dart`. The passing probes were deleted. Only the failing P14 is left in place (Bug 1). No emulator and no live Firebase were used, and no production code or rules were changed.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | T10: D-3 and D-4 named tests; P1 receipt on 15 Apr, due day 1, 1.5% | happy | D-3 ₹15,000 / ₹12,000 / ₹9,000; D-4 ₹10,000 / ₹10,000 / ₹12,000; P1 ₹8,000 due 1 May (16/30 days) | All as expected | pass |
| 2 | T10: due day 29 / 30 / 31 through Feb 2027 (P5, P6) | edge | 31 Jan → 28 Feb → 31 Mar → 30 Apr, and 29/30 → 28 Feb → 29/30 Mar. Periods are contiguous and each is ₹15,000. `lenderNextPeriodStart(31, 28 Feb 2027)` = 31 Mar | As expected. A 3% step from 31 Mar prices the period due 30 Apr at ₹30,000 | pass |
| 3 | T10: rate change saved on a due date (P4) | edge | Saved on 10 Jun (due day 10), it applies from 10 Jul. The period due 10 Jul stays at ₹15,000 and the one due 10 Aug is ₹20,000 | As expected | pass |
| 4 | T10: repayment on a due date (P2 monthly ₹4L on 1 Jun; P3 flat full repayment on 10 Jul) | edge | P2: ₹15,000 due 1 Jun, then ₹9,000 due 1 Jul. P3: ₹10,000 due 10 Jul, then nothing, `nextDue` null and outstanding ₹0 | As expected | pass |
| 5 | T10: back-dated receipt dated before the first one (P7), and opening principal with a flat opening original (P8) | edge | P7: ₹3,000 due 1 May (₹2L), then ₹18,000 due 1 Jul. P8: ₹10,000 on a ₹5L original | As expected | pass |
| 6 | T10: flat lender borrows again after a full repayment (P14): ₹5L on 10 Apr, ₹5L repaid on 10 Jul, then ₹1L received on 10 Sep | failure | ₹2,000 due 10 Oct (2% of the ₹1L now borrowed) | **₹12,000**: 2% of ₹6L, because the old ₹5L stays in the flat base | **fail** (Bug 1) |
| 7 | T11: `maxRepayable` with back-dated repayments (P9): ₹10L on 1 Apr, ₹6L repaid on 16 Jun | happy | Most repayable on 1 May = ₹4L (capped by the later repayment); on 16 Jun = ₹4L; on 31 Mar = ₹0 | As expected | pass |
| 8 | T11: the shared validator `validateVaultEntry` at the limit (P10) | failure | ₹4,00,000 → no error. ₹4,00,000.01 → one amount error, "More than the ₹4,00,000 outstanding to Ramesh Capital." | As expected. The form (frozen view) and `VaultActions.recordLenderEntry` both pass `maxRepayable(on)` into this same validator | pass |
| 9 | T11: receipt and repayment on the same day (P11) | edge | End-of-day net 0: nothing accrues, `maxRepayable` is ₹0 and the lender is not over-repaid | As expected | pass |
| 10 | T11: reversal guard (P12, P13) | failure | Reversing a receipt that a later repayment depends on is blocked. A later receipt that nothing depends on can be reversed. After the repayment is reversed, the receipt can be reversed. An opening principal that covers the repayment does not block | As expected, with the message "…Reverse those repayments first." | pass |
| 11 | T11: form error shown ⇔ save blocked (Repay principal and Record interest) | edge | One error list feeds both the field errors and `runVaultSave` | By trace: `_errors(f, on, account)` feeds both `errorFor` and `runVaultSave(errors:)`, against the frozen `(view, lender)`. The existing FormGate widget tests pass | pass |
| 12 | T11 / T12: collector isolation on routes (widget probe at 400 and 1024 dp): `go()` to `/vault/lenders`, `/vault/lenders/l1` and `/vault/lenders/l1/interest` | failure | All three redirect home. No `LendersScreen` or `LenderEntrySheet` is shown | As expected (2/2). No lender listener and no reminders are covered by the existing `lender_screens_test` and `lender_reminder_scheduler_test` | pass |
| 13 | T12: reminder amount and time around a due date (P15, P16) | happy | On 30 Apr: one reminder for 1 May at 08:00, id 3000, "Interest due to Ramesh Capital: ₹15,000 today". On 1 May at 07:59: ₹15,000 today. At 08:00 exactly: none | As expected | pass |
| 14 | T12: part paid, arrears, and full repayment on the due date (P17, P18, P19) | edge | ₹5,000 paid on 1 May → ₹10,000. Nothing paid by 1 Jun → ₹30,000. Fully repaid on 1 Jun with that day's interest unpaid → ₹15,000, and no next due. Interest paid in advance → no reminder | As expected | pass |
| 15 | T12: id collisions with loan reminders | edge | Lender ids 3000–3099 never overlap the loan ids | By trace: digest 100–113, overdue 200–213, installments 1000–1299 (capped at 300). Promise ids start at 2000 with **no cap**, so they reach 3000 only with more than 1,000 promise reminders in one 14-day window (see note 2) | pass |
| 16 | T12: deep link after a company switch | failure | A lender reminder planned for company A never opens inside company B | By trace: the payload carries `c=<cid>`. `_openDeepLink` drops a link whose `c=` differs from the active company and shows the notice. `_onCompanyChanged` cancels every alarm and every delivered notification on a switch. The lender providers are rebuilt per company (they are loading until B arrives), so A's lenders are never planned under B's id. The existing `deep_link_test` and `lender_deep_link_test` pass | pass |
| 17 | Regression: `flutter analyze` and the full `flutter test` | happy | Analyze clean. Baseline 3424 pass, and only the kept probe fails | Analyze: no issues. `03:03 +3424 -1`: the only failure is P14 | pass |

**Bugs Found:**
- Bug 1: Flat-on-original interest keeps charging on principal that was already fully repaid, once the same lender lends again.
  - Steps to reproduce:
    1. Vault start 1 Apr 2026. Add a lender with flat 2% a month, due day 10, and no opening principal.
    2. Record money received ₹5,00,000 on 10 Apr 2026.
    3. Repay principal ₹5,00,000 on 10 Jul 2026. Outstanding is ₹0 and accrual stops, as D-4 requires.
    4. Record money received ₹1,00,000 on 10 Sep 2026.
    5. View the lender as of 10 Oct 2026, or run `test/domain/vault/lender_sprint5_probe_test.dart`.
  - Expected: ₹2,000 interest due on 10 Oct (2% of the ₹1,00,000 now borrowed).
  - Actual: ₹12,000 (2% of ₹6,00,000). In `replayLender`, `original` (opening original plus all money received) is never reset when the outstanding reaches ₹0. The same root cause applies when an opening original is entered with a ₹0 opening principal: the form accepts it, and later receipts are then charged on it. The developer's own test `flat: an opening original with no opening principal adds to later receipts' base` asserts this "literal reading".
  - Severity: **medium**. The reminder, the Record interest prefill and the "Interest due" pill all overstate what is owed (6× here), so an owner who trusts the figure would overpay. It needs a re-borrow after a full repayment, which is plausible for a repeat lender. The spec (D-4: "original = opening + all money received") does not cover this case, so the BA / owner should confirm the rule. The suggested rule: the flat base restarts from the receipts made after the outstanding last reached ₹0, and an opening original is ignored (or refused) when the opening principal is ₹0.
  - Probe left in place (failing): `test/domain/vault/lender_sprint5_probe_test.dart`. Remove it, or flip its assertion, once the BA / owner decides the rule.

**Notes (not failures):**
1. Low: the reversal guard runs only when the lender is in `vaultLendersProvider`. If that list has not loaded when the Reversal sheet opens or saves, `lenders` is empty and a dependent receipt could be reversed. This is unlikely, because the Vault home's lender summary already holds the listener. Worth checking in the combined review.
2. Low, pre-existing and outside this sprint: `promiseIdBase + promiseReminders` has no cap, unlike installments (capped at 300). Ids 2000+ would only collide with the lender ids 3000+ at more than 1,000 promise reminders in one window. Adding a cap (for example 900) would make the id bands provably disjoint.
3. As accepted by the Module Lead: there is no reminder between due dates for arrears. A fully repaid lender with unpaid interest is reminded only on the due date whose period was still active.

**Sprint Test Summary:** 16 passed, 1 failed.

**Owner decision (2026-12-19), Sprint 5 Bug 1:** a flat lender's base restarts once the lender is fully repaid. Money received again is charged on the new amount only. An original amount with ₹0 opening principal is refused on the Add lender form. This supersedes the literal "opening + all money received" in Section 1 for this case.

**Fix — Sprint 5 Bug 1 and low note 1 (attempt 2, orchestrator), 2026-12-20:**
- `lender_interest.dart`:
  - receipts and repayments are tracked separately per day by `_applyDay`. Repayments land first; when they clear what was owed, the flat base resets to 0, then the day's receipts are added (so a full repayment and new money on the same day charges the new money only);
  - `_openingOriginal` is ₹0 when there is no opening principal;
  - `originalAmount` is now the current flat base (`_flatBaseAt`), not the lifetime total;
  - an unreachable pre-period branch was removed.
- `lender_validation.dart`: `validateNewLender` refuses a flat original with no opening principal: "Enter the principal still outstanding first, or leave the original amount empty."
- `vault_validation.dart` (low note 1): reversing lender money received while the lender list has not loaded is blocked with "Lender details are still loading. Try again in a moment." Previously the over-repayment check was skipped.
- Tests:
  - `lender_interest_test.dart`: the old-rule test now expects ₹2,000, and three new tests cover re-borrowing after full repayment (10 Jul ₹10,000, 10 Oct ₹2,000), full repayment plus new money on the same day, and a partial repayment keeping the base;
  - `lender_validation_test.dart`: one new test;
  - `lender_reversal_guard_test.dart`: the not-loaded case;
  - the Tester's probe `lender_sprint5_probe_test.dart` is removed (its case is now a named test).
- Low note 2 (promise reminder ids have no cap; this predates the sprint) is left for Sprint 7 release hygiene.

**Retest (attempt 2):**
- `flutter analyze` → No issues found!
- `flutter test --branch-coverage test/domain/vault/` → +173; `lender_interest.dart` 163/163 lines and 62/62 branches; `lender_validation.dart` 67/67 lines and 28/28 branches.
- `flutter test` → `02:16 +3428: All tests passed!`
- No rules or rules-test change, so the rules suite was not rerun.

**Sprint 5 result:** passed after fix (17/17), pending the human emulator check.

**Emulator check — Sprint 5 (orchestrator, Pixel 9 Pro emulator, live `microfinance-loan-mgr`, Kani & Co owner), 2026-12-20.** Approved by the user ("can you fire the emulator and test"). Screenshots in `docs/kani/qa/sprint5/`. Run log: no exceptions, no overflow.

| # | Check | Result |
|---|---|---|
| 1 | Vault home → Lenders card ("Owed to lenders ₹0", "Add a lender") → Lenders list (empty state) → Add lender form matches Stitch: name, phone, interest type (Monthly on outstanding / Flat on original, with hint), rate "% a month", due day ("Short months use their last day."), outstanding at the Vault start with the info note | pass |
| 2 | Add "QA Test Lender", monthly on outstanding, 1.5% a month, due on the 20th → list shows "Outstanding ₹0. No principal outstanding" | pass |
| 3 | Money received ₹10,000 into HDFC ··4321 (account picker; balance ₹60,198 shown), dated 19 Dec → outstanding ₹10,000 | pass |
| 4 | D-2 figures: "Interest due today · ₹5" (₹150/month × 1 of 30 days), "Next due 20 Jan 2027 ₹155" (₹150 + ₹5 arrears); periods "Due 20 Dec 2026 ₹5 · 20 Nov – 19 Dec · Due" and "Due 20 Jan 2027 ₹150 · Accruing" | pass |
| 5 | Repay principal ₹10,001 → "More than the ₹10,000 outstanding to QA Test Lender."; tapping save does nothing; history shows only the receipt. The B-3 warning also shows for the default ICICI ("takes it below ₹0 … You can still save") | pass |
| 6 | Vault home: HDFC ₹60,198 → ₹70,198; cash in hand ₹1,40,198 (₹1,30,000 + ₹22,198 in − ₹12,000 out); entry "Lender money received · QA Test Lender"; Lenders card owed ₹10,000, interest due ₹5 (terracotta), "View 1 lender" | pass |
| 7 | Settings: "Lender interest reminders" switch (on) with "Lenders are never messaged."; the app had scheduled reminders for 08:00 (the digest time) | pass |
| 8 | Reverse the receipt (reason "QA test entry reversed"): the guard allowed it (no later repayments); HDFC back to ₹60,198, cash in hand ₹1,30,198, owed to lenders ₹0, entry marked "Reversed" | pass |

Not checked on device: the reminder itself firing and its tap. The user asked to reverse the receipt and move on before 08:00, and the reversal removes today's interest so no reminder is due. This is covered by `lender_deep_link_test.dart` (full app: tap the reminder → Record interest sheet with the amount due) and `lender_reminder_scheduler_test.dart`.

QA data added (live Kani & Co): lender "QA Test Lender" (lenders cannot be deleted), a ₹10,000 lender receipt into HDFC on 19 Dec and its reversal on 20 Dec (net ₹0).

**Sprint 5 result:** passed; approved by the user 2026-12-20 ("reverse the 10000 and move to next sprint").

### Sprint 6
**Sprint Goal:** Unit tests hit all four G-4 figures (±0.1) and G-5, and on the emulator the owner sees both XIRRs (or "Not enough data") with the "How is this calculated?" explainer and the dashboard Vault card, while the collector dashboard is unchanged.

**kani-orchestrator:role-ui-team — XIRR engine:**

Files created/modified:
- `lib/domain/ledger/xirr.dart` — `DatedFlow`, `XirrStatus` (ok / notEnoughData / noConvergence), `XirrResult`, `xirr(flows)`: per-date sums in int paise, actual/365 from the earliest non-zero date, Newton from 0.1 (≤ 50 steps, |Δr| < 1e-9, r > −1), then bisection on [−0.999999, hi] with hi doubling from 1 while ≤ 1e6 (≤ 200 steps).
- `lib/domain/ledger/vault_xirr.dart` — `vaultXirrFlows({fy, startOn, today, flows, contracts, installments, loanTxs, events, promises, lenders, entries})` → `XirrInputs { window, explainerRows, excludedOverdueLoans, lending, netOfFunding }`; `XirrExplainerRow` (date, `XirrFlowKind`, signed, sourceId, loan no / borrower or lender id / name); `ExcludedOverdueLoan` (edge, date, days overdue, value left out); `vaultXirr(inputs)` → `VaultXirr { lending, netOfFunding }` (for Task 14's `compute`); `xirrOverdueExclusionDays = 90`.
- `lib/domain/ledger/ledger.dart` — exports both files.
- `test/domain/vault/xirr_test.dart` (16 tests), `test/domain/vault/vault_xirr_test.dart` (21 tests).

G-4 results: lending 14.096% (14.1 expected), net of funding 15.052% (15.1), 90+ overdue −63.899% (−63.9), sanity 10.000% (10.0). All four are asserted at the `xirr` level, and the first three also end to end through `vaultFlows` → `vaultXirrFlows` → `vaultXirr`. Coverage: 100% branch and line on both files (xirr.dart 30/30 BRDA, vault_xirr.dart 57/57).

Key decisions:
- In-window flows come from `vaultFlows` (the single source), so the counting rules, reversal netting and cancelled-loan exclusion match the cash ledger exactly. Lender reversals are recognised by the kind of the entry they reverse; reversals of non-lender entries are dropped with the rest.
- Edge valuation replays the loan with txs `paidOn ≤ date` and `today = date`. Interest loans use the replay's `principalOutstanding` (sanctioned + capitalised − repaid − waived). This is the `principalAfter` of the last item, and it also stays right after a capitalisation. Upfront loans use `outstanding`. Period actions (waive / capitalise / defer) on periods due after the date are left out; rate changes and event reversals are always passed.
- **Spec ambiguity 1 (90+ day rule at the start edge):** G-2 states the ₹0 rule only for the window end. It is applied at **both** edges, so a loan written off at one FY's close starts the next FY at ₹0, not at −outstanding. Otherwise its loss would be counted twice and any recovery would read as a loss. Start-edge exclusions are listed with `edge: start`.
- **Spec ambiguity 2 (lender start balance):** G-3 says "principal outstanding at the window start (+)". When the window starts on the Vault start, this is the lender's opening principal (nothing has accrued yet). For a later FY it is principal **+ interest due** at the end of the day before. This mirrors the end edge, so the previous FY's closing liability equals this FY's opening one. Paid-in-advance interest is ignored at both edges.
- Lender reversals dated after a valuation date are left out of that valuation's replay. `replayLender` drops a reversed entry whatever the reversal's date, so without this filter a receipt in FY N reversed in FY N+1 would vanish from N+1's opening while its reversal still counted as cash out.
- Loans are valued at the start only if disbursed before `window.from`, and at the end only if disbursed ≤ `window.to`. A value of ₹0 (repaid or closed) gives no row. Cancelled loans are never valued.
- Excluded loans are not flows. They appear only in `excludedOverdueLoans` (G-5 "listed separately").

Known limitations:
- No performance measurement yet. The budget (< 3 s for 500 loans / 20,000 txs) belongs to Task 17. Each open loan costs up to two projections plus a promise overlay.
- A loan whose docs are missing from the load is valued from what is present (no installments means outstanding = receivable). The "skipped and logged" handling of incomplete loads belongs to `VaultLedgerRepository` in Task 14.

**kani-orchestrator:role-ui-team — XIRR in the app:**

Files created/modified:
- `lib/features/vault/data/vault_ledger_repository.dart` — new `VaultLedgerRepository.load(cid, fy, {startOn, today})` → `VaultLedgerData` (contracts, installments, txs, events, promises, `skippedContractIds`, `complete`). Server first, cache on any `FirebaseException` except `permission-denied` (mirrors `ReportRepository.load`). Queries: txs `paidOn >= window.from`, contracts `status == active`, the other touched contracts by `documentId in`, then installments / txs / promises by `contractId in` (30 per query), plus the whole `contractEvents` collection. Skips (and `developer.log`s) a tx whose contract doc is missing and an upfront loan with no installments. An empty window makes no query.
- `lib/features/vault/application/vault_xirr_providers.dart` (+ `.g.dart`) — `vaultLedgerRepositoryProvider`, `vaultXirrDebounceProvider` (2 s; zero = one microtask in tests), `vaultXirrRunnerProvider` (`compute(runVaultXirrJob, job)`), `VaultXirrJob`, `VaultXirrFigures` (both results, `window`, `excluded`, `excludedLoanCount`, `complete`, `skippedLoans`), the `VaultXirrNotifier` family (`vaultXirrProvider(fy)`), `formatXirrRate` ("14.1%", "−63.9%", null → "Not enough data") and `xirrFlowLabel`.
- `lib/features/vault/presentation/widgets/vault_xirr_rate.dart` — one XIRR figure, or "Not enough data" with an info icon.
- `lib/features/vault/presentation/widgets/vault_xirr_panel.dart` — the Vault home panel (Stitch V9): "Return on lending" / "Return after funding costs" tiles, the "How is this calculated?" link (≥ 48dp), a "Not counted" note when loans 90+ days overdue were left out, an offline "may be incomplete" note, a loading row, and a neutral error banner.
- `lib/features/vault/presentation/widgets/vault_xirr_explainer.dart` — `showVaultXirrExplainer` (bottom sheet on compact, dialog max 560 on wider windows; Stitch V10). It shows the two views' rules, what is left out, "Loan money used (n)" and "Lender money used (n)" (date, label, signed amount), and "Loans left out, 90+ days overdue (n)" with an overdue pill (days, date, edge) and the value left out. "Got it" closes it.
- `lib/features/vault/presentation/widgets/vault_card.dart` — new dashboard `VaultCard` (Stitch V12), **replacing** `vault_dashboard_entry.dart` (deleted). Owner only. Before set-up it shows "Set up Vault" (reads only `vaultEnabled`). After set-up it shows the FY pill, cash in hand today, Cash and Bank, and "Return on lending" / "After funding costs", or "Not enough data". Tapping it opens `/vault`, and it has one semantics label that covers every figure.
- `lib/features/vault/presentation/screens/vault_home_screen.dart` — a "Return this year" / "Return in FY …" section with `VaultXirrPanel(fy)` after the year card.
- `lib/features/dashboard/presentation/screens/dashboard_screen.dart` — uses `VaultCard` (same `dashboard_vault` slot, still `isOwner`-gated).
- Tests: `test/features/vault/vault_ledger_repository_test.dart` (6 tests: the loan selection, skipped docs, >30-loan chunking, empty window, server/cache parity, cache fallback marks the load incomplete, and permission-denied is rethrown) and `test/features/vault/vault_xirr_ui_test.dart` (32 tests: `formatXirrRate`; the provider gives G-4 14.1% / 15.1%, a debounced reload on a Vault change, a collector gets null with no load and no Vault listener, before set-up gives null, and a load error is an error. Vault home panel and explainer at 360 / 1024 × 1.0 / 1.3 for G-4, 90+ overdue (−63.9%, listed separately), and no flows ("Not enough data", never 0%). `VaultCard` with figures, "Not enough data" and "Set up Vault" at the same 4 sizes. The collector dashboard at 400 / 1024 has no card and no Vault provider created). `test/features/vault/vault_ui_support.dart`: `VaultScenario` gains `ledger` / `entriesStream`, `xirrOverrides`, `FakeVaultLedgerRepository`. `test/features/vault/vault_access_test.dart`: key `vault_dashboard_entry` → `vault_card_set_up` / `vault_card`.

Verification: `build_runner` run; `flutter analyze` clean; full `flutter test` **3503 passed** (3465 + 38 new), 0 failed.

Key decisions:
- **The live data is merged into the one-shot load.** The in-window flows come from the live `vaultFlowsProvider` (the single source), and the live `vaultLoanTransactions` are merged by id into the loaded loans' txs. A payment recorded offline therefore moves the edge valuation at once (J-3), even before the next load sees it.
- **Which loans are loaded:** a loan is valued if it is open today, or if it has any tx dated on or after `window.from`. A loan that was open at either edge and is closed now must have closed through a tx dated on or after the window start (a payment, waiver, rollover settlement or reversal). So this covers every loan the engine can value, with no scan of all contracts. The engine drops loans disbursed after `window.to` and cancelled loans; the repository also skips them, so their children are never read.
- **Refresh:** the provider listens to `vaultFlows`, `vaultLenders` and `vaultLoanTransactions`. A change re-loads and re-solves after the 2 s debounce, the same as `CollectionNotificationScheduler`, and does nothing if the snapshots are the same instances used last. The old figures stay on screen meanwhile, and a failed refresh keeps them. A change of company, role, start date or IST day rebuilds the provider from scratch. A generation counter drops stale runs.
- **Owner gating:** `vaultXirrProvider` checks `vaultReadableProvider` first and returns null for anyone else, attaching nothing. `VaultCard` returns nothing for non-owners and watches only `vaultEnabled` before set-up. A test asserts that `vaultEntries`, `vaultBalances`, `vaultFlows` and `vaultLedgerRepository` are never created on a collector dashboard.
- **"Not enough data":** both `notEnoughData` and `noConvergence` show "Not enough data" with an info icon (label + icon). It is never "0%" and never an error. A real load failure (not "no data") shows a neutral "Couldn't work out the return" banner. A rate that rounds to −0.0 prints "0.0%".
- **Copy:** this follows Stitch V9/V10/V12 ("Return on lending", "Return after funding costs", "XIRR on loan money", "After lender interest", "Not counted", "Got it"). The explainer replaces Stitch's static worked example with the year's actual flows, which is what G-5 asks for. "Owed to lenders" and the lender-interest banner on the V12 card were left out because I-1 asks only for cash, the split and the two XIRRs, and the lender figures are already on the Vault home.
- The XIRR covers every account. The Vault home's account filter does not apply to it, because a return per account has no meaning when loans are paid out of one account and collected into another.

Known limitations:
- The 2 s debounce Timer path runs only in the app; the tests use the zero-debounce microtask path. The `compute` isolate path runs only in the app (the tests run the job inline). The < 3 s budget for 500 loans / 20,000 txs is still Task 17's to measure.
- Every refresh is a new server-first load. Offline, the server read fails and falls back to the cache, so each refresh waits for the SDK's server failure first. The live-tx merge keeps the figures current in the meantime.


**Module Lead — Sprint 6 Review (attempt 1):**
Date: 2026-12-20

Checklist:
- [x] Component alignment with tech design:
  - `xirr.dart`: per-date paise aggregation, actual/365, Newton with a bisection fallback, three statuses.
  - `vault_xirr.dart`: lending and net-of-funding flows, edge valuations, 90+ day exclusion through `effectiveOverdue`, explainer rows.
  - `VaultLedgerRepository.load`: server first, cache fallback with `complete: false`.
  - `vaultXirrProvider(fy)`: `compute` with a 2 s debounce.
  - The Vault home panel and explainer, and the dashboard `VaultCard`.
- [x] Interface consistency: Task 14 consumes `vaultXirrFlows` / `vaultXirr` / `XirrInputs.excludedOverdueLoans` as Task 13 built them; in-window flows come from the same `vaultFlows` as the cash ledger.
- [x] No hardcoded secrets.
- [x] Input validation present: no user input in this sprint. Missing loan docs are skipped and logged, never thrown.
- [x] Error handling at integration points:
  - `permission-denied` is rethrown, as in `ReportRepository`.
  - Offline uses the cache and shows a "may be incomplete" note.
  - A load failure shows a neutral banner, and no-convergence shows "Not enough data".
  - Collectors never create any vault provider (tests at 400 and 1024).

**Findings:**
- No blocking issues.
- The engine's resolutions are accepted and were reported to the user:
  - the 90+ day ₹0 rule applies at both window edges;
  - the lender balance at a later year's start includes interest due;
  - lender reversals after a valuation date are ignored in that valuation;
  - an interest loan is valued at the replay's `principalOutstanding`.
- The UI's resolutions are accepted:
  - the dashboard card omits Stitch V12's lender rows (I-1 scope);
  - the explainer lists actual flows rather than the static example (G-5);
  - XIRR ignores the account filter.
- `vault_dashboard_entry.dart` (Sprint 3) was replaced by `VaultCard`, not duplicated.
- Performance (under 3 s for 500 loans / 20k txs) is deferred to Task 17 as planned.
- Verification: `flutter analyze` clean; `flutter test` → `02:17 +3503: All tests passed!` (75 new). No rules change.
---

**Tester — Sprint 6 Results (attempt 1):**

Scope: G-1 to G-5, I-1, and the J-3 / J-4 parts this sprint touches. Method: code trace plus temporary probes (20 domain probes and 7 provider/widget probes), run alongside the existing 75 Sprint 6 tests. Passing probes were deleted. The one failing probe is kept at `test/features/vault/vault_xirr_error_retry_probe_test.dart`. The emulator check is left to the human.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Task 13: the four G-4 figures (existing tests, re-run) | happy | 14.1 / 15.1 / −63.9 / 10.0, each ±0.1 | 14.096 / 15.052 / −63.899 / 10.000 | pass |
| 2 | Task 13 (`xirr`): edge flows. 1-day span (0.1% a day gives 44.0%); 1,000 flows of ₹2,000 Cr on two dates; break-even gives 0% with status ok; all flows on one date | edge | Correct rate, no overflow; 0% is a real rate; one date gives notEnoughData | As expected | pass |
| 3 | Task 13 (`xirr`): extreme returns. −₹1,00,000 then +₹1,000 after 30 days (true rate ≈ −100%); doubling in 1 day (≈ 2^365) | failure | No NaN, no infinity, no crash; a non-ok status shows "Not enough data" (G-5) | Both give `noConvergence`, so "Not enough data" | pass (see note 1) |
| 4 | Task 13 (`xirr`): several sign changes (−100 / +230 / −132, roots 10% and 20%) | edge | Returns a valid root | 10.0% (the root Newton reaches from 0.1) | pass |
| 5 | Task 13: window edges. Vault start 1 Jul 2026 (mid-FY): loans opened earlier enter at −outstanding on 1 Jul and the lender's opening principal is + on 1 Jul. Current FY with today 15 Nov: the end edge is today and a later tx is ignored. Past FY with today in Dec 2027: valued at the FY end. Today before the start: empty window. Single-day window: notEnoughData | edge | Flows as G-1 / G-2 state | As expected, flow for flow | pass |
| 6 | Task 13: rollover inside the window. Old loan open at the start, settlement 1 Oct, new loan with ₹50,000 net cash | edge | Old loan at −outstanding at the start, with no end value and no settlement flow; the new loan's net disbursement −, its receivable + at the end | `[opening −50,000 (c1), disbursement −50,000, closing +1,20,000 (c2)]` | pass |
| 7 | Task 13: loan payment in FY 26-27 reversed in FY 27-28 | edge | FY 26-27 close = −(FY 27-28 open); the reversal is a − flow on its own date; the reopened row is 90+ days overdue, so the end value is ₹0 and the loan is listed apart | As expected | pass |
| 8 | Task 13: the 90-day boundary with promises: 89 days counts, 90 days is excluded; a broken promise (promised 10 Jan, unpaid) and a withdrawn promise do not protect the loan | edge | Excluded at ≥ 90 unless an open promise covers the row | As expected (a broken promise gives −63.9%) | pass |
| 9 | Task 13: lenders across FYs. Monthly lender: FY close = next FY open (₹53,500). Flat lender repaid in full on 1 Oct, then ₹20,000 more on 1 Jan: restarts on ₹20,000 (owed ₹20,400 at 31 Mar), close = next open. A receipt in FY 26-27 reversed in FY 27-28: the opening still includes it and the reversal is − | edge | Continuity across FYs; the 2026-12-19 flat restart; lender reversals across FYs | As expected | pass |
| 10 | Task 14 (`VaultLedgerRepository`): loan selection. Open at the start and closed inside the window; closed before the window; cancelled; disbursed after the window; missing docs; more than 30 loans; cache fallback; permission denied (existing tests plus a code trace). Also traced: rollover settlement txs, interest-loan closure by a contract event (it needs principal = 0, so the value is ₹0 either way), and reopen (status becomes active, so Q2 loads it) | happy | Every loan the engine can value is loaded | Complete. No loan with a non-zero edge value can be missed by Q1 ∪ Q2 | pass |
| 11 | Task 14 UI: G-4 panel, explainer (flows plus a separate 90+ list), and the Vault card at 360 / 1024 × 1.0 / 1.3 (existing). Probes at 360 / 1024 × 1.3: a cache load shows the "may be incomplete" note and no error banner; a load error on the card shows "Couldn't work out the return." and never a rate | happy / edge | As in I-1, G-5 and J-4 | As expected, with no layout exceptions | pass |
| 12 | Task 14: collector isolation and an owner before set-up. Collector dashboard at 400 / 1024: no card and no Vault provider (existing). Probe on an owner with no Vault: "Set up Vault" is shown, and `vaultFlows`, `vaultLoanTransactions`, `vaultBalances`, `vaultLenders`, `vaultSettings` and `vaultLedgerRepository` are never created | auth / edge | Nothing subscribed | As expected | pass |
| 13 | Task 14: recovery after a failed first load. The load throws, the cause clears, then the owner records a Vault entry | failure | The panel banner says "It will try again when the Vault changes", so the next Vault change should reload | No reload (`loads` stays 1) and the error stays | **fail** |

**Bugs Found:**
- Bug 1: an XIRR error from the first load never retries on a Vault change, although the banner says it will.
  - Steps to reproduce:
    1. `flutter test test/features/vault/vault_xirr_error_retry_probe_test.dart`.
    2. The probe sets `FakeVaultLedgerRepository.failWith`, so the first `vaultXirrProvider(fy)` build ends in `AsyncError`.
    3. It clears `failWith` and pushes a new Vault entry list.
  - Expected: a second load and a value, because `VaultXirrPanel`'s banner says "Couldn't work out the return. It will try again when the Vault changes."
  - Actual: `VaultXirrNotifier._changed()` returns early on `if (!state.hasValue) return;`, so no refresh is scheduled. The error stays until the provider is rebuilt (leaving the screen, or a company / role / start-date / day change). The `_refresh` catch has the same `!state.hasValue` assumption, but there it is harmless.
  - Severity: low. This needs a non-offline failure (permission-denied or a cache read error), and leaving the screen clears it. The copy makes a promise the code does not keep. Fix either the copy, or let `_changed` schedule a refresh when `state.hasError`.

**Notes (not failures):**
1. Extreme returns (≈ −100% over a short window, for example a loan that crosses 90 days overdue early in the current FY, or > 10⁶ × gains) give `noConvergence`, so they show "Not enough data" rather than "−100.0%". G-5 allows this. To show −100% instead, clamp the result when npv(lower bound) < 0 throughout.
2. Promises and contract events have no live listener in `vaultXirrProvider`. Recording a promise that shields a 90+ loan, or capitalising interest on an interest loan, does not refresh the XIRR until the next loan-money, Vault-entry or lender change, the next day, or a rebuild. This is minor against J-3 ("XIRR update immediately"). Worth a look in Task 17.
3. A period action recorded after a valuation date on a period due on or before it (for example a capitalise in FY N+1 on a period due in FY N) is applied to FY N's closing value in retrospect. The two edges stay consistent (FY N close = FY N+1 open). This is per the accepted design.
4. `formatXirrRate` has no grouping for very large rates (for example "123456.7%"). This is cosmetic.

**Verification:**
- `flutter analyze`: clean, with the probe included.
- Full `flutter test`: 3503 passed and 1 failed (the kept probe, Bug 1). That is 3504 tests in total, and the 3503 baseline is unchanged.


**Fix — Sprint 6 Bug 1 (attempt 2, orchestrator), 2026-12-20:** `VaultXirrNotifier._changed()` now schedules a refresh after a first-load error, as well as after a result (`if (!state.hasValue && !state.hasError) return;`), so the banner's "It will try again when the Vault changes" holds. The Tester's probe is kept as the regression test `test/features/vault/vault_xirr_error_retry_test.dart`. It failed before the fix and passes now.

Deferred to Task 17 (release hygiene): the XIRR refresh on promise and contract-event changes (a J-3 gap; the next loan, entry or lender change refreshes it today), and grouping digits of very large rates (cosmetic).

**Retest (attempt 2):** `flutter analyze` → No issues found!; `flutter test` → `02:17 +3504: All tests passed!`. No rules change.

**Sprint 6 result:** passed after fix (13/13), pending the human emulator check.

**Emulator check — Sprint 6 (orchestrator, Pixel 9 Pro emulator, live `microfinance-loan-mgr`, Kani & Co owner), 2026-12-20.** This check was read-only: nothing was saved. Screenshots are in `docs/kani/qa/sprint6/`. Run log: no exceptions, no overflow.

| # | Check | Result |
|---|---|---|
| 1 | Dashboard `VaultCard`: FY 2026-27 pill, cash in hand ₹1,30,198, Cash ₹70,000 / Bank ₹60,198, "Return on lending 29.5%", "After funding costs 30.7%", with one semantics label; tap opens `/vault` | pass |
| 2 | Vault home "Return this year": "Return on lending 29.5% · XIRR on loan money", "Return after funding costs 30.7% · After lender interest" | pass |
| 3 | Explainer ("18 Dec 2026 to 20 Dec 2026"): the definitions of both views, "Left out" (90+ day loans, cancelled loans, capital / expenses / withdrawals, transfers), "Loan money used (7)", "Lender money used (2)", "Loans left out, 90+ days overdue (0) None.", and "Got it" | pass |
| 4 | Hand check of the figures. **Lending:** −₹1,39,901 on 18 Dec (#5 ₹1,00,000, #1 ₹30,000, #6 ₹9,901 open at the start), +₹198 on 19 Dec, +₹1,39,901 on 20 Dec. That is a daily rate d ≈ 198 / (2 × 1,39,901) ≈ 0.0708%, so (1+d)^365 − 1 ≈ **29.5%**. **Net of funding:** adds +₹10,000 on 19 Dec and −₹10,000 on 20 Dec (the lender receipt and its reversal), giving d ≈ 0.0733%, so **30.7%** | pass |

Note: the window is only 2 days (the Vault start was 18 Dec), so these annualised returns move a lot with small amounts. They settle as the year fills. The collector dashboard and 1.3× text are covered by widget tests (`vault_access_test.dart`, `vault_xirr_ui_test.dart`).

**Sprint 6 result:** passed (13/13 after fix, emulator 4/4), pending the user's approval.
**Sprint Test Summary:** 12 passed, 1 failed.

**Emulator check — Sprint 6, Test Company (orchestrator, Pixel 9 Pro emulator, live `microfinance-loan-mgr`, "Test Company" owner, a company made only for QA), 2026-12-20.** Data written: a Vault set up on 20 Dec 2026 with Cash opening ₹50,000; borrower "Overdue Test" (+91 90000 00003); and an existing loan, #01, ₹50,000 weekly × ₹5,000, disbursed 1 Aug 2026, nothing collected, 134 days late. Screenshots are in `docs/kani/qa/sprint6/` (`s6t_*`).

| # | Check | Result |
|---|---|---|
| 1 | Before set-up, the dashboard shows "Set up Vault — See cash in hand, lender money and your yearly return in one place." | pass |
| 2 | Vault set up with Cash only and no loan money: both views show "Not enough data" with an info icon (never 0% or an error), and the card's semantics read "not enough data" | pass |
| 3 | A loan 90+ days overdue is valued at ₹0, so there are still no flows and both views show "Not enough data". The panel note reads "Not counted: 1 loan 90 or more days overdue is left out of the return." | pass |
| 3a | Explainer list: **failed.** It showed "Loans left out, 90+ days overdue (2)" with #1 Overdue Test listed twice, once for the start edge (19 Dec, 133 days) and once for the end (20 Dec, 134 days), which contradicts the panel's "1 loan" | **bug, fixed** |
| 4 | Text at 1.3× (`font_scale 1.3`): the Vault home, the return panel, the note and the explainer wrap cleanly, with no overflow or clipping. Font scale is restored to 1.0 | pass |

**Sprint 6 Bug 2 (found on the device), fixed by the orchestrator:**
- Problem: `_ExcludedGroup` in `vault_xirr_explainer.dart` drew one row per `ExcludedOverdueLoan`. The domain gives one entry per edge, so a loan overdue at both edges was listed twice and the header counted edges, not loans.
- Fix:
  - Rows are now grouped by `contractId`, in first-seen order, with one row per loan and one status pill per edge.
  - The amount shown is the latest (end) valuation.
  - The header counts distinct loans, matching `VaultXirrFigures.excludedLoanCount`.
  - The domain is unchanged.
- Regression test: `test/features/vault/vault_xirr_explainer_excluded_test.dart` covers both edges listed once, the pills, the latest amount, the count of 2 with a second loan, and the empty case.
- Results: these tests and `vault_xirr_ui_test.dart` pass (34/34), `flutter analyze` is clean, and the full `flutter test` run passed 3506 (3504 + 2 new). The fixed explainer has not yet been seen on the device: `flutter attach` could not connect to the running debug app, and a fresh launch needs the user's MPIN.

**Sprint 6 result:** passed (Tester 13/13 after fix; emulator: Kani & Co 4/4, Test Company 4/4 plus Bug 2 fixed), pending the user's approval.

### Sprint 7
**Sprint Goal:** On the emulator the owner exports the selected FY's statement as CSV and PDF (offline too) with totals equal to the screen, and the full `flutter analyze`, `flutter test`, rules tests, performance budgets and live-ruleset drift check all pass.

**kani-orchestrator:role-ui-team — Statement domain + CSV:**

Files created/modified:
- `lib/domain/ledger/vault_statement.dart` — new, pure Dart: `buildVaultStatement(...)` → `VaultStatement` (header, opening/closing per account, rows with markers and counterparties, transfer as two legs, totals by type, lender summary, both XIRRs); also now home of `vaultFlowKindLabel`, `vaultAccountName`, `vaultAccountsShown`.
- `lib/core/export/csv_writer.dart` — new RFC 4180 writer: `encodeCsv` (CRLF, quoting only when needed), `encodeCsvBytes` (UTF-8 + BOM), `csvField`, `csvText` (formula-injection guard for free text), `csvRupees` (`12345.67`, ASCII minus), `csvDate`, `csvMimeType`.
- `lib/features/vault/data/vault_statement_csv.dart` — new: `vaultStatementCsvRows`, `encodeVaultStatementCsv`, `vaultStatementCsvHeader`, `VaultCsvSection`, `csvXirr`, `vaultStatementFileName(company, fy, ext)` (`NordicLedger_Vault_<company>_FY2026-27.<ext>`, for Task 16 too).
- `lib/features/vault/application/vault_home_view.dart` — the three label/order helpers moved to the domain; re-exported (`export ... show vaultAccountName, vaultAccountsShown, vaultFlowKindLabel`) so every existing import keeps working unchanged.
- `test/domain/vault/vault_statement_fixtures.dart`, `test/domain/vault/vault_statement_test.dart` (21 tests), `test/features/vault/vault_statement_csv_test.dart` (11 tests), `test/core/export/csv_writer_test.dart` (6 tests) — new.

Key decisions:
- The builder calls `vaultYear(flows, fy, startOn, today, accountIds: accounts)` itself, with exactly the arguments `vaultYearSummaryProvider` uses, and keeps the result on `VaultStatement.summary`; every total getter reads it. Tests assert opening / closing per account, every totals line, Σ in / Σ out of the rows and opening + in − out = closing per account against `vaultYear`.
- Opening capital (and a reversal of it, which `vaultFlows` books on the start) is **not** a row: it is the opening balance, as on the screen. This keeps the rows reconciling with the totals (an accountant summing the In column gets "Total money in").
- Rows are oldest first in `vaultFlows` order. A reversal row's type is "Reversal · <original type>" and its counterparty is the original's (seen from the reversal leg's account, so a reversed transfer leg says "From HDFC" / "To Cash"); its note is the reason. Recorded-by uses an optional `namesByUid` override, else the stored `recordedByName`.
- Lenders are replayed inside the builder (`replayLender(asOf: window.to)`), so a past FY shows its 31 March dues and the current FY today's (equal to `lenderStatesProvider`). Interest paid this FY = `paidInFy(fy)`.
- XIRR is passed in as two `XirrResult`s (from `vaultXirrProvider(fy)`), not recomputed: the statement only needs the cached flows and stays cheap enough for `compute`.
- CSV: one table, one header row (`Section, Date, Type, Account, Counterparty, Note, In, Out, Amount, Recorded by, Marker`); the Section column carries Statement / Opening balance / Entry / Total / Closing balance / Lender / XIRR, so the header facts, balances, lender figures and XIRR fit the same columns. Mid-year start: "Period from" is the start date with note "Vault start (mid-year)"; a current FY's "Period to" says "To date". XIRR is text in Note ("14.1%", "-5.0%", "Not enough data"), ASCII minus. User free text (account, counterparty, note, recorder) goes through `csvText`, which prefixes `'` to values starting `= + - @ \t \r`. Amounts never do.
- The labels moved rather than duplicated, so the statement totals and the Vault year card cannot word things differently.

For Task 16 (public API): `buildVaultStatement({companyName, fy, startOn, today, flows, accounts, entries, lenders, categories, xirrLending, xirrNet, namesByUid})` → `VaultStatement { header (companyName, fy, fyLabel, window, periodFrom, periodTo, vaultStartOn, startsMidYear, endsBeforeFyEnd), summary, opening / closing: List<VaultStatementBalance{accountId, accountName, amount}>, rows: List<VaultStatementRow{date, kind, typeLabel, accountId, accountName, counterparty, note, inAmount, outAmount, recordedByName, marker, sourceId}>, totals: List<VaultStatementTotal{kind, isInflow, label, amount}>, lenders: List<VaultStatementLender{lenderId, name, outstanding, interestPaidInFy, interestDue}>, xirrLending, xirrNet, openingTotal, closingTotal, totalIn, totalOut, lendersOutstanding, lendersInterestPaidInFy, lendersInterestDue }`; `VaultStatementMarker.label` gives "" / "Reversed" / "Reversal". All plain Dart objects, so it can be built and rendered in `compute`.

Verification:
- `flutter analyze`: No issues found.
- Targeted: 38/38 passed (statement 21, CSV 11, writer 6); `vault_home_view_test.dart` 9/9 still passes after the move.
- Coverage (lcov, the three new test files): `vault_statement.dart` 177/177 lines, `vault_statement_csv.dart` 98/98, `csv_writer.dart` 23/23.
- Full `flutter test`: 3544 passed, 0 failed.

Known limitations:
- No generated-at / generated-by line in the model (that needs the clock and the member). Task 16 can add it in the exporter, as `ReportExporter` does.
- The CSV says "To date" for a current-FY period but does not mark an offline / incomplete XIRR (`VaultXirrFigures.complete == false`). Task 16 can pass "Not enough data" or add a note if it wants that shown.

**kani-orchestrator:role-ui-team — Statement PDF + share:**

Files created/modified:
- `lib/features/vault/data/vault_statement_pdf.dart` — new: `vaultStatementPdfContent(statement, [meta])` (everything the PDF prints, as text: header, period, generated line, offline-XIRR note, six figure boxes, balances by account, totals by type, entries, lenders), `VaultPdfTable.chunks()` (120-row chunks, `vaultPdfChunkRows`), `vaultPdfNotePieces` (long notes onto continuation rows), `vaultPdfXirr`, `vaultPdfTypeCell`, and `renderVaultStatementPdf` / `renderVaultStatementPdfJob` (A4 on `PdfReportTheme`, `maxPages` 5000).
- `lib/features/vault/data/vault_statement_meta.dart` — new: `VaultStatementMeta` (generated at / by, `xirrComplete`) and `vaultXirrOfflineNote`; kept out of the domain model (clock + member).
- `lib/features/vault/data/vault_statement_csv.dart` — `vaultStatementCsvRows` / `encodeVaultStatementCsv` take an optional `meta`: a `Statement, Generated` line after the period and, for an offline XIRR, an `XIRR, Note` line. Without meta the output is exactly Task 15's.
- `lib/features/vault/application/vault_exporter.dart` (+ `.g.dart`) — new: `VaultExportFormat` (csv / pdf), `VaultStatementSource` (plain inputs + meta, `build()`, `fileName()` = `vaultStatementFileName`), `VaultExportJob` + top-level `runVaultExportJob` (builds the statement AND renders the file in one `compute`), `VaultExporter` (share_plus, `loadBundledPdfFonts`, injectable runner; fonts loaded for the PDF only), `vaultExporterProvider`, `vaultExportXirrWaitProvider` (30 s), `vaultStatementExportProvider` → `VaultStatementExport.export(fy, format)` (owner check, cached Vault listeners, `vaultXirrProvider(fy)`, member names, `ledgerActorName`, IST clock), `VaultStatementNotReady`.
- `lib/features/vault/presentation/widgets/vault_export_bar.dart` — new: sticky footer (Stitch V11) "Share CSV" (outlined) / "Share PDF" (filled), "FY 2026-27 statement · opens the share sheet", `LinearProgressIndicator` + button spinner while busy, both disabled while busy.
- `lib/features/vault/presentation/screens/vault_home_screen.dart` — the bar as `bottomNavigationBar` for the FY shown (loaded owner state only; capped at 560 on expanded); `_export` with snackbars ("Couldn't create the PDF. Try again." / "The Vault is still loading…").
- `test/features/vault/vault_statement_pdf_test.dart` (13 tests), `test/features/vault/vault_export_bar_test.dart` (11 tests) — new.

Key decisions:
- Like the Reports PDF, the content is a pure text model and the renderer only draws it, so the tests read exactly what is printed. The vault renderer has its own small table drawer (the Reports one is private to `PdfReportRenderer`) with the same look: repeating header row, shaded semibold totals, every cell wrapping, amounts right-aligned with `PdfReportTheme.tabular`; dates, the period, the generated line and page numbers are tabular too.
- Totals come only from `VaultStatement` getters (= `vaultYear`, what `vaultYearSummaryProvider` shows), never re-summed in the renderer. The entries table ends with a total row equal to Σ rows = the screen's Money in / Money out.
- Reversed / reversal rows: the marker is printed as a second line in the Type cell ("Expense\nReversed"), keeping the A4 portrait table at 8 columns. Zero sides print blank, not ₹0.
- A `pw.Table` row cannot break across pages (a 700-character note made `MultiPage` throw `TooManyPagesException`), so a note over 200 characters goes onto continuation rows below its entry (split after a space, hard split for an unbroken word). Nothing is lost or cut; every row fits a page at 1.3×. Vault notes are capped at 200 anyway; this protects loan-payment notes.
- Statement build + render run in ONE `compute` (the source is plain freezed data, as the XIRR job already sends), so the UI thread does neither; the bar shows a progress bar meanwhile.
- XIRR: the export awaits `vaultXirrProvider(fy).future` (via a listen subscription, up to 30 s). A cache-only load (`complete == false`), an error or a timeout prints "Not enough data" / the rates with `vaultXirrOfflineNote` in both files, closing Task 15's limitation. Member names are read with a 2 s cap and fall back to the stored `recordedByName`.
- Owner only: the bar exists only in the Vault home's loaded owner state; `VaultStatementExport` also refuses when `vaultReadableProvider` is false. Collectors never build the bar or call any Vault provider from it (widget-tested).

Verification:
- `flutter analyze`: No issues found.
- Targeted: `vault_statement_pdf_test.dart` 13/13, `vault_export_bar_test.dart` 11/11; `test/features/vault test/domain/vault test/features/reports test/core/export` 599/599.
- Full `flutter test`: 3568 passed, 0 failed.
- Performance (dev machine, test runner, JIT): statement build + PDF text model + CSV for 500 loans / 20,000+ flows well under the 3 s budget (asserted in the test). Rendering the full 20,000-row PDF (≈4 MB) took 7.6 s in a one-off measurement (not a committed test), off the UI thread with the progress bar.

Known limitations:
- The full 20,000-row PDF render (~7.6 s here) is over 3 s; the 3 s budget is met for the statement build, and the render runs in the isolate with a progress bar. The tester should time it on the emulator; if it must be faster, drawing the date column without per-digit tabular slots is the cheapest saving.
- Not checked on a device: the share sheet itself and airplane-mode export (the orchestrator's emulator check). Offline works by design: every input is a cache-first listener or the XIRR's cache fallback, and nothing is uploaded.
- The bar has no confirmation of what was shared (the share sheet is the confirmation), as in Reports.

**kani-orchestrator:role-database-admin — Release hygiene:**

Files created/modified:
- `CLAUDE.md` — new "Vault" bullet group under "Firestore & offline rules": the five collections + company fields, owner only, `cash` id, `rev-<originalId>` reversal id, one batch + activity, `maxSetUpBanks` 10, `accountId` stamping + `resolveTxAccount` fallback, derived-never-stored, performance budgets. Facts taken from `firestore.rules`, `vault_accounts.dart`, `vault_ledger.dart`, `account_stamp.dart`, `VaultRepository`.
- `lib/features/vault/application/vault_xirr_providers.dart` — `VaultXirrNotifier` also listens to `companyPromisesProvider` and `companyContractEventsProvider` (attached only after the `vaultReadableProvider` owner gate). A later delivery that differs from the previous one re-solves through the same debounce (2 s; zero in tests). The live promises and events are merged by id into the FY load for the loaded loans, as the live loan txs already were. `formatXirrRate` groups the whole part en_IN style.
- `lib/core/money/inr_format.dart` — new `groupIndianDecimal("123456.7")` → `"1,23,456.7"` (left as is when not a plain int, for example exponent form).
- `lib/features/vault/data/vault_statement_pdf.dart` — `vaultPdfXirr` groups the same way, so the PDF prints what the screen shows. The CSV (`csvXirr`) stays ungrouped (machine-readable).
- `lib/domain/ledger/notification_plan.dart` — `maxPromiseReminders = 900` (ids 2000–2899, asserted below `lenderInterestIdBase`). Promise reminders are numbered by promised date, then contract id, whatever the input order. Past the cap the latest-due are dropped. New `maxPromises` parameter.
- `test/features/vault/vault_ui_support.dart` — `VaultScenario` overrides `companyPromisesProvider` / `companyContractEventsProvider` (optional streams; default empty, no Firestore).
- `test/features/vault/vault_xirr_refresh_test.dart` — new (5 tests): a recorded promise re-solves (the 90+ loan is shielded, so excluded 1 → 0 and the rate moves); a contract event re-loads; the same list again does not re-solve; the first delivery does not re-load; a collector attaches neither listener; en_IN grouping on screen and in the PDF.
- `test/domain/ledger/notification_promise_cap_test.dart` — new (5 tests): 1,204 promised loans → 900 reminders, ids 2000..2899, the earliest kept; numbering independent of input order; a smaller cap drops the latest; a cap past the lender range asserts.
- `test/domain/vault/vault_perf_test.dart` — new (2 tests): budget fixtures (500 weekly loans; 5,000 and 20,000 txs, payouts before and inside the FY, every 10th payment reversed, 3 accounts, 14 entries). One warm-up, then the median of 5; asserts the budgets and prints the times.

Key decisions:
- Promise / event refresh: the first delivery of each listener is ignored, because the FY load (server first) already has those docs. Re-solving on it would double the start-up load. A promise recorded offline is in the live list but maybe not in the load, so it is merged in. `companyPromises` covers 400 days, and the union by id keeps older loaded promises.
- The promise cap is 900, which keeps the ids below 3000 as asked. With 300 installments + 28 digests/nudges + 100 lenders, Android's 500-alarm budget still leaves at most 72 promise reminders in the worst case. See limitations.
- Perf numbers come from the test VM (JIT) on the dev machine, the same method as the existing `benchmark_test.dart` and the Task 16 budget test.

Verification:
- `flutter analyze`: No issues found.
- Full `flutter test`: **3580 passed, 0 failed** (3568 before + 12 new).
- `cd firebase && npm test`: **35/35 files, 1234/1234 tests passed**. The first run, made while `flutter test` was running, had 2 vitest worker forks exit unexpectedly (1210/1234 run, all passed). A clean rerun alone passed in full.
- Performance (dev machine, test VM, median of 5):
  - `vaultFlows` + `vaultYear`, 5,000 txs: **4.4 ms** (budget 150 ms).
  - XIRR valuation (`vaultXirrFlows` + `vaultXirr`), 500 loans / 20,000 txs: **27.3 ms**. 250 loans were valued at the start, 250 at the end and 250 excluded as 90+ days overdue, so every loan went through at least one projection.
  - Statement build: **13.9 ms**. Valuation + statement together: **41.1 ms** (budget 3 s).
  - Task 16's one-off full 20,000-row PDF render: ~7.6 s. That is over 3 s, but the budget covers valuation + statement build, and the render runs in `compute` with a progress bar. Recommend timing the full export on a mid-range device or the emulator.
- Drift check (read-only, Firebase MCP `firebase_get_security_rules`, project `microfinance-loan-mgr`):
  - Live Firestore ruleset (1,435 lines) vs `firebase/firestore.rules`: **identical**. No difference even byte for byte once CRLF is stripped.
  - Live Storage rules vs `firebase/storage.rules`: **identical** (whitespace ignored).
  - Copies saved in the scratchpad (`live_firestore.rules`, `live_storage.rules`).
- Deploy: **already done 2026-12-18** (`firestore:rules`, before any build containing Task 9). Not redeployed.

Known limitations:
- Not done: the live smoke test of Vault set-up with the max bank count (10). No writes to live Firestore were allowed. It needs the user / orchestrator, in the Test Company.
- Perf was measured in the test VM on the dev machine, not on a mid-range phone. The margins are large (35× and 70×), but a device timing of the export (PDF render included) is still recommended.
- Android alarm budget: in the worst case (300 installment + 28 digest/nudge + 100 lender + 900 promise) the plan can exceed Android's ~500 pending-alarm limit. Lowering `maxPromiseReminders` to ≤ 72 (or one shared cap across kinds) would guarantee it. Left for a decision, because it drops real reminders.
- `dart format --set-exit-if-changed` flags 8 files edited in earlier sprints (`vault_validation.dart`, `vault_exporter.dart`, `borrower_form.dart`, and 5 test files). They were left as is; analyze is clean.

**Module Lead — Sprint 7 Review (attempt 1):**
Date: 2026-12-20

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- **Task 15:** `buildVaultStatement` calls `vaultYear` with the provider's arguments, so the statement totals are the screen totals by construction. Tests check that the rows add up to the totals per account. `csvRupees` uses integer paise maths (no `double`). The CSV guards formula injection, and there is one header row with a Section column. `vault_statement.dart` is pure Dart (no Flutter or Firebase imports).
- **Task 16:**
  - The PDF and exporter consume Task 15's model unchanged, and the same `vaultStatementFileName` is used for both files.
  - The export is owner-gated twice (the bar is hidden for collectors, and `vaultReadableProvider` guards the use-case). The XIRR wait has a timeout and shows an offline note.
  - Failures show a user message. Long notes go on extra rows, so nothing is truncated.
  - No `DateTime.now`, raw hex colours, font sizes, paddings or radii in the new files.
- **Task 17:**
  - CLAUDE.md has the Vault rules (8 lines).
  - Extra items done, each with tests: (1) the XIRR refreshes on promise and contract-event changes, with the 2 s debounce and owner-gated listeners; (2) en_IN grouping in `formatXirrRate` and the PDF (the CSV stays ungrouped on purpose); (3) promise reminder ids capped at 900 (2000–2899), with deterministic ordering and an assert below the lender base.
  - Drift check: the live Firestore and Storage rules are identical to the repo. Deploy: already done 2026-12-18.
- **Non-blocking, needs a decision (not a sprint defect):** the worst case of the reminder plan (300 + digest + 100 + 900) can go past Android's ~500 pending-alarm limit. This risk existed before, because promises had no cap at all. A single shared cap across all kinds is the robust fix. Raised with the user.
- **Non-blocking, needs a device timing:** the full 20,000-row PDF render took about 7.6 s on this machine, above 3 s. The 3 s budget covers valuation and the statement build (41 ms measured). The render runs in an isolate with a progress bar.
- **Not done (needs live writes):** the set-up smoke test with 10 banks against the live project. Leave it for the orchestrator or user, in Test Company.
- **Minor:** `dart format` flags 8 files from earlier sprints. Analyze is clean.

Verification: `flutter analyze` → No issues found. Full `flutter test` → 3580 passed, 0 failed. `cd firebase && npm test` → 35/35 files, 1234/1234 tests (clean rerun; the first run, alongside `flutter test`, lost 2 vitest workers).

Module Lead: Sprint 7 review complete. Ready for Tester.

**Tester — Sprint 7 Results (attempt 1):**

Method: I read the code (Tasks 15–17 files) and ran probe tests under `test/` with `flutter test`. Every passing probe was deleted. The one probe that exposes a bug is kept: `test/features/vault/probe_sprint7_pdf_multiline_note_test.dart`.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | T15: statement vs `vaultYear` on the fixture book. Checks opening / in / out / closing per account and in total, Σ row in/out, opening + in − out = closing per account, and Σ inflow totals by type | happy | Every figure is equal | Equal | pass |
| 2 | T15: a FY with no entries (FY 2026-27 after a FY 2025-26 start) | edge | No rows and no totals; opening = closing = carry-forward; the CSV still has the closing lines | As expected (₹900 / ₹900) | pass |
| 3 | T15: mid-year start (15 Jun) with a loan payout and a cash collection on the start day | edge | The opening is the set-up capital only; both loan rows are rows; `startsMidYear` is set | As expected | pass |
| 4 | T15: a transfer on 30 Mar 2027 that is reversed on 2 Apr 2027 (across FYs) | edge | FY 26-27 has 2 legs marked Reversed; FY 27-28 has 2 legs marked Reversal; closing is back to ₹1,000; both FYs reconcile | As expected | pass |
| 5 | T15: a FY wholly before the Vault start (empty window) | failure | Does not throw; no rows | As expected | pass |
| 6 | T15 CSV: free text in every column, with formula-like starts and quoting. Inputs: account `=HYPERLINK("x")`; borrower `+Evil, "Co"\nLine`; note `\t@SUM(1)`; note `-1+2`; company `@Company, "A"` | edge | No cell starts with `= + @ \t \r`, or with `-` unless it is a number / XIRR %; quotes doubled; an RFC 4180 parse round-trips to the rows | All guarded with a leading `'`; the round-trip is exact; amounts are never prefixed | pass |
| 7 | T15 `csvRupees`: −1 paise, −₹1, 9,999,999,999.99 and ₹1,00,000 | edge | `-0.01`, `-1.00`, `9999999999.99`, `100000.00` (integer maths, ASCII minus, no grouping) | As expected | pass |
| 8 | T16 file name: `a/b\c:d*e?f"g<h>i\|j`, `..` and `""` | edge | Only `[A-Za-z0-9_]`; empty → `Company`; company + FY in the name | `NordicLedger_Vault_a_b_c_d_e_f_g_h_i_j_FY2026-27.pdf`; `..` and `""` → `…_Company_FY2026-27.csv` | pass |
| 9 | T16 PDF: the bundled regular, semibold and headline fonts have glyphs for ₹ U+20B9, − U+2212, · U+00B7 and … U+2026 (`TtfParser.charToGlyphIndexMap`) | happy | All present | All present | pass |
| 10 | T16 PDF: entry rows at 119 / 120 / 121 / 240 (plus the total row) | edge | ceil((n+1)/120) chunks, each ≤ 120 rows | As expected | pass |
| 11 | T16 PDF at 1.3×: an unbroken 120-char borrower name, a 60-char account name and a 200-char note | edge | Renders | Renders | pass |
| 12 | T16 PDF: a 200-char tx note made of 100 short lines (`a\na\n…`), at 1.3× | failure | Renders, nothing cut | Throws `TooManyPagesException` (see Bug 1) | **fail** |
| 13 | T16 exporter: a collector calls `vaultStatementExportProvider.export` directly | failure | Refused with `VaultStatementNotReady`; no render job | Refused; no job | pass |
| 14 | T16 exporter: the owner exports a CSV | happy | `…_FY2026-27.csv`; `meta.xirrComplete` true | As expected | pass |
| 15 | T16 exporter offline: (a) the XIRR runner never completes (wait set to 50 ms); (b) the FY load has `complete: false`; (c) the FY load throws | failure | The export still succeeds; `xirrComplete` false; the CSV holds `vaultXirrOfflineNote`; the PDF content `xirrNote` is set; the timed-out rate prints "Not enough data" | As expected in all three | pass |
| 16 | T16 exporter: the font loader throws | failure | The error reaches the caller (the screen's snackbar path, already widget-tested: "Couldn't create the PDF. Try again.") | Propagates `StateError` | pass |
| 17 | T17 XIRR refresh with a real 80 ms debounce: promise, then event, then promise in a burst | happy | No reload during the debounce, then exactly one reload (loads 1 → 2); the 90+ loan is shielded (excluded 1 → 0); no further reloads | As expected | pass |
| 18 | T17 collector: no promise / event listener (code read plus the existing `vault_xirr_refresh_test`) | auth | `build` returns before any `listen` | `vaultReadableProvider` is checked first | pass |
| 19 | T17 `groupIndianDecimal`: `0.0`, `999.9`, `1000.0`, `100000.0`, `99999`, `-123456.7`, `1e+21`, `""`, `.5` | edge | `0.0`, `999.9`, `1,000.0`, `1,00,000.0`, `99,999`; negative, exponent, empty and `.5` are returned unchanged | As expected | pass |
| 20 | T17 `formatXirrRate` / `vaultPdfXirr` / `csvXirr`: −1234.5678, 999.99951, −0.0004, 1e20 | edge | `−1,23,456.8%` (U+2212 kept) on screen and in the PDF; `-123456.8%` ungrouped in the CSV; `1,00,000.0%`; `0.0%` with no minus; 1e20 gives no crash | As expected. Note: 999.9995 gives `99,999.9%` because the binary float is 99999.94999…, which is expected double behaviour, not a bug | pass |
| 21 | T17 promise cap: ids 2000–2899, deterministic order, no overlap with 1000–1299 (installments) or 3000+ (lenders) | edge | As stated | Code read: (date, contractId) sort, `break` at the cap, ids `promiseIdBase + n`, n < 900; the existing 5 tests cover 1,204 loans, input-order independence and the assert | pass |
| 22 | T17 CLAUDE.md Vault rules (collections, `cash`, `rev-`, `accountId` fallback, owner only, derived never stored, budgets) | happy | Present and matching the code | Present (lines 129–136) | pass |

**Bugs Found:**
- Bug 1: The Vault PDF export throws on a note with many line breaks.
  - Steps to reproduce:
    1. Build a statement whose loan tx `note` is 200 characters made of 100 short lines (`List.filled(100, 'a').join('\n')`).
    2. Call `renderVaultStatementPdf(statement, fonts, textScale: 1.3)`. The kept probe `test/features/vault/probe_sprint7_pdf_multiline_note_test.dart` does exactly this.
  - Expected: The PDF renders and nothing is cut (H-3). Task 16 notes say "every row fits a page at 1.3×" and that the splitting "protects loan-payment notes".
  - Actual: `TooManyPagesException` from `MultiPage` (`vault_statement_pdf.dart:437`). `vaultPdfNotePieces` splits by character count (200) only. One 200-char piece with 100 `\n` makes a single table row taller than an A4 page, and a `pw.Table` row cannot break.
  - Severity: **low**. I found no UI path that writes a newline into a tx or Vault note: every note and reason `TextField` is single-line, and Flutter strips `\n` there. The rules (`text200`) do not forbid newlines, though, so data from another client, a script or a future multi-line field would make the whole FY's PDF export fail for that company. The error does surface as "Couldn't create the PDF. Try again.", and the CSV still works. Fix idea: split pieces on `\n` as well (or cap the lines per piece), or replace newlines with spaces in `_entryRows`.

**Observations (not bugs):**
- `VaultStatementExport.source` reads the Vault stream providers with `ref.read(...future)`. Under Riverpod 3, a provider with no listener is paused. A direct call with no Vault home mounted therefore hangs until the 30 s XIRR wait and the lender future time out. In the app the export bar exists only on the mounted Vault home, which listens to every input, so this is not reachable today. It is fragile if the use-case is ever called from somewhere else.
- The CSV writes the XIRR ungrouped (`-123456.8%`), while the screen and PDF group it (`−1,23,456.8%`). This is intentional (machine-readable) and documented.
- Re-solve on promises / events compares list identity, so any new snapshot (for example a `recordedAt` serverTimestamp resolving after sync) causes one extra debounced reload. Cost only; the figures are correct.

**Final verification:**
- `flutter analyze`: No issues found.
- Full `flutter test` (600 s timeout, single run): **3580 passed, 1 failed**. The one failure is the kept Bug 1 probe. Baseline 3580 is unchanged.

**Sprint Test Summary:** 21 passed, 1 failed.


**Fix — Sprint 7 Bug 1 (orchestrator), 2026-12-20:** `vaultPdfNotePieces` (`vault_statement_pdf.dart`) now collapses every run of whitespace (line breaks, tabs) into one space before splitting by length. A row's height is then bounded and always fits a page. The Tester's probe is kept as the regression test `test/features/vault/vault_statement_pdf_multiline_note_test.dart`: it failed before the fix and passes now. Also, `dart format` was applied to 8 files (whitespace only).

**Retest:** `flutter analyze` → No issues found!; `flutter test` → `02:18 +3581: All tests passed!`.

**Sprint 7 result:** passed after fix (22/22), pending the emulator check and the user's approval. Open decision: a shared Android alarm cap across all reminder kinds (the worst case is about 1,328 against a limit of about 500).

**Emulator check — Sprint 7, Test Company (orchestrator, Pixel 9 Pro emulator, live `microfinance-loan-mgr`, Test Company owner), 2026-12-20.** Files are in `docs/kani/qa/sprint7/`. Data written:
- one capital entry of ₹10,000, Cash, note "QA capital, sprint 7" (saved online);
- one Fuel expense of ₹1,234, Cash, note "Offline fuel expense" (saved in airplane mode);
- banks "QA Bank 1" to "QA Bank 11", added one at a time in Vault settings.

| # | Check | Result |
|---|---|---|
| 1 | The export bar on the Vault home: "FY 2026-27 statement · opens the share sheet", with Share CSV and Share PDF | pass |
| 2 | Share CSV opens the Android share sheet with `NordicLedger_Vault_Test_Company_FY2026-27.csv`. The file has a BOM, the header rows, opening ₹50,000, in 0, out 0, closing 50000.00, and both XIRRs "Not enough data", all matching the screen | pass |
| 3 | Share PDF: the share sheet opens about 6 s after the tap, including the time taken by uiautomator polling. The PDF has the ₹ glyph, figures equal to the screen, and 1 page | pass |
| 4 | Airplane mode: the ₹1,234 expense saves offline (cash in hand ₹58,766). The CSV and PDF both export offline. Rows are oldest first; "QA capital, sprint 7" is quoted in the CSV. Totals are in ₹10,000, out ₹1,234, closing ₹58,766, and both files carry "XIRR worked out offline from data saved on this phone…" | pass |
| 5 | PDF layout: the Date column wrapped "20 Dec 202 / 6", and at 1.3× amounts split mid-figure ("₹26,87,499.5 / 0", "₹1,44,750 / .50") | **bug, fixed** |
| 6 | Banks: 10 then an 11th added one at a time from Vault settings, all saved. This is by design: the 10-bank cap (`maxSetUpBanks`) applies only to the first set-up batch | pass |

**Sprint 7 Bug 2 (found on the device), fixed by the orchestrator** (`vault_statement_pdf.dart`):
- Amount cells, the summary-card figures and the table headers are now laid out on one line and scaled down to fit their column (`_oneLine`: `Align` + `FittedBox(scaleDown)`), so a figure is never split. Empty cells render as `SizedBox` (`FittedBox` rejects zero width).
- The entries columns are rebalanced to `[3.4, 2.6, 2.2, 2.8, 2.6, 3.2, 3.3, 3]`, so the date stays on one line at 1.0× and 1.3×.
- Checked by rendering the statement fixture at 1.0×, 1.3× and 1.6× (`docs/kani/qa/sprint7/s7_fixture_1.3x.pdf`). No figure splits even at 1.6×.

**Shared reminder cap (user decision, 2026-12-20):**
- `maxScheduledNotifications = 450` and `capNotificationPlan` in `notification_plan.dart` keep the soonest notifications across all kinds (by date, then time, then id), with ids and order unchanged.
- `CollectionNotificationScheduler._plan` applies the cap to the merged loan and lender plan.
- Tests: `test/domain/ledger/notification_shared_cap_test.dart` (3).

**10-bank set-up in one batch:**
- New rules test: "the largest set-up (Cash + maxSetUpBanks = 10 banks, each with an opening) is ONE allowed batch". It passes.
- The emulator does **not** enforce production's per-batch lookup budget (a 25-bank batch passed as well), so the budget itself still needs one live first-time set-up with 10 banks, in a company that has no Vault yet.

**Retest:**
- `flutter analyze`: No issues found!
- `flutter test`: `02:40 +3584: All tests passed!`
- `cd firebase && npm test`: 35 files, `1235 passed`.

**Live set-up check with 10 banks (Test Company 2, created by the user for this check), 2026-12-20:**
- Set-up form: Cash ₹10,000 plus "QA Bank 1" to "QA Bank 10" at ₹1,000 to ₹10,000. "Add bank account" is disabled at 10, with "Up to 10 bank accounts now. Add more later in Vault settings." Opening capital is ₹65,000.
- Start Vault: the Vault home shows cash in hand ₹65,000 across 11 accounts.
- **Production accepted the batch.** Read back from the server, all 11 `vaultAccounts` and 11 `openingCapital` `vaultEntries` carry the same `createTime` (12:26:47.945782Z), meaning one committed batch. The company now has `vaultEnabled: true` and `defaultBankAccountId` set to QA Bank 1.
- This closes the open item: `maxSetUpBanks = 10` fits production's per-batch lookup budget.

**Sprint 7 result:** passed (Tester 22/22 after fix; emulator 6/6 with Bug 2 fixed; live 10-bank set-up accepted), pending the user's approval.

## 5. Final Review & Full Regression
> Filled by: Module Lead (combined review) + Tester (full feature regression)

**Module Lead — Combined Review:**
Date: 2026-12-20
Sprints reviewed: 7
Sprints skipped: none

**Cross-Sprint Integration Checklist:**
- [x] Interfaces between dependent sprints match as designed
- [x] Non-functional requirements (security/error handling/performance) hold across the full feature
- [x] No gaps left by skipped sprints, or gaps are explicitly acceptable

**Findings:**
No blocking integration issues. All sprints connect as designed. Checked against the code, not only the sprint notes. `flutter analyze` → No issues found (67.5 s).

Interfaces (Section 3 Depends On):
- S1 → S2/S4: `defaultAccountFor` / `resolveTxAccount` (`vault_accounts.dart`) are the only stamping and fallback rules. `AccountStamp.defaultFor` / `stampFor` (`account_stamp.dart`) wrap `defaultAccountFor`, and `vaultFlows` (`vault_ledger.dart:275`) resolves every counting tx through `resolveTxAccount`. A loan reversal takes its original's resolved account (`vault_ledger.dart:299-313`). This matches the rules: `txAccountOk` (`firestore.rules` ~1380) allows `accountId` only on disbursement / payment, naming `cash` or an existing account.
- S2 → S4: every save path awaits `readAccountStamp` (it waits up to 3 s for the company doc) and passes `stampFor(..., picked:)`. Covered: create upfront loan, create interest loan, rollover (`rollover_providers.dart:66`), record payment, combined payment (one `cmd.accountId` copied to every part, `payment_repository.dart:997`) and onboarding (planned once). A rollover with ₹0 net cash writes no disbursement (`contract_repository.dart:409`). The net disbursement carries the stamp. No reversal, waiver, reschedule or settlement carries one.
- S2 → S3/S5/S6/S7: the providers built in S2 (`vaultFlowsProvider`, `vaultYearSummaryProvider`, `vaultEntriesProvider`, `vaultLendersProvider`, `lenderStatesProvider`) are the only inputs. XIRR (`vault_xirr_providers.dart`) reuses the same `vaultFlows`, and the statement calls `vaultYear` with the same arguments, so screen, statement and XIRR share one cash ledger.
- S5 → S6: the lender replay (`replayLender` with `startOn`) feeds the net-of-funding XIRR. The lender reminder plan reads `lenderStatesProvider`, and its deep link `/vault/lenders/:id/interest` is accepted by `isNotificationTarget` and guarded by `vaultRedirect`. A cold-start link waits for `CompanyGate.ready`. The role comes from the membership doc that gate depends on, so the owner is not bounced home.

Non-functional requirements:
- Owner only:
  - Every Vault stream provider and every derived provider checks `vaultReadableProvider` first and attaches nothing otherwise. This covers settings, accounts, entries, categories, loan money, cancelled contracts, lenders, flows, snapshot, lender states and the XIRR notifier (gated before its promise / event listeners).
  - The scheduler's `_lenders()` and the exporter are gated too.
  - Every `vault*` match block is `read/create: owner(cid)`, with `delete: false` and, for entries and categories, `update: false`.
  - The 12 activity types are owner only.
  - Every `/vault/**` route has `vaultRedirect`.
- Writes:
  - Every `VaultRepository` / `LenderRepository` method ends in `_commit` (one `WriteBatch` plus one `ActivityWriter` op).
  - There is no `runTransaction`.
  - A reversal uses `rev-<originalId>`, and the rules forbid any other `rev-` id.
- Stored data: no derived figure is stored. The models hold inputs only; lender opening amounts are inputs.
- Money, dates and design tokens:
  - Money is int paise. The only `double`s are PDF column flex and layout widths.
  - There is no `DateTime.now()` in the Vault domain, features or UI. The repository takes time from the injected `Clock`.
  - There are no hard-coded hex colours, font sizes or radii in the Vault widgets.
- Performance: XIRR and the statement export run in `compute`. Task 17 measured `vaultFlows` + `vaultYear` at 4.4 ms for 5,000 txs (budget 150 ms) and valuation + statement at 41 ms (budget 3 s).
- Domain purity: the domain files import neither Flutter nor Firebase.

Open items (non-blocking; already raised, decisions for the user):
1. Android alarm budget: **resolved in Sprint 7** (orchestrator correction, 2026-12-20). The worst-case plan (about 1,328 alarms) is now cut by one shared cap: `capNotificationPlan` keeps the soonest `maxScheduledNotifications` = 450 (`notification_plan.dart:27`, applied in `notification_providers.dart:340`; tested in `notification_shared_cap_test.dart`), which is under Android's ~500 limit. The user approved this cap.
2. Rendering the full 20,000-row PDF took about 7.6 s on the dev machine. The 3 s budget covers valuation and the statement build, which are met. The render runs in an isolate with a progress bar. A timing on a mid-range device is still recommended.
3. Scope cuts accepted earlier:
   - Stitch has phone layouts only (the user agreed).
   - XIRR ignores the account filter.
   - On expanded, choosing a lender does not change the URL.
   - The cash part of a waiver close is unstamped and falls back by mode (E-3).
4. Resolved, confirmed in the code: Sprint 3 Bug 1 found that cash was overstated after an opening correction followed by an earlier start date. A reversal of opening capital is now dated at the current `startOn` (`vault_ledger.dart:210-211, 238-240`), so the pair always cancels. The statement and XIRR inherit this through `vaultFlows`.

**Tester — Full Feature Regression:**
Date: 2026-12-20. Mode: full regression after all 7 sprints passed. Method: the three suites re-run from the working tree, domain coverage measured, each criterion mapped to its named tests and to the device checks already recorded in Section 4, and the code traced across sprint seams. No emulator, live Firestore or app was used. Nothing was deployed or committed, and no production code was changed. No probe files were added.

Command results (this run):
- `flutter analyze`: **No issues found!**
- `flutter test`: **+3584: All tests passed!** (03:02)
- `cd firebase && npm test`: **35 files, 1235 tests passed**
- Coverage (`flutter test --coverage --branch-coverage` on `test/domain/vault`, the notification plan and CSV tests: 258 tests). **Line coverage is 100%** on `financial_year`, `vault_accounts`, `vault_ledger`, `vault_validation`, `lender_interest`, `lender_validation`, `lender_notification_plan`, `xirr`, `vault_xirr`, `vault_statement` and `csv_writer`. The Dart toolchain wrote no BRDA (branch) records, so the 100% *branch* figure in F-1 / Section 2 rests on the developers' per-sprint claims and the line figure. It was not independently measured.

Device evidence used (not re-run): Section 4 emulator checks. Sprint 3 (Kani & Co): 13/13. Sprint 4: 5/5, with a server read-back of the stamped `accountId`. Sprint 5: 8/8. Sprint 6: Kani & Co 4/4 and Test Company 4/4 (Bug 2 fixed). Sprint 7 (Test Company): 6/6 (Bug 2 fixed). Live 10-bank set-up on Test Company 2: accepted as one batch.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | A-1 Owner only: `vaultRedirect` for owner / collector / null role; collector at 360 / 1024 dp sees no card, tile, picker or route; collector reaching the screen sees no Vault | happy/edge/auth | Collectors redirected home, no entry point | `vault_access_test.dart` (vaultRedirect group, collector per width), `vault_home_screen_test.dart` "a collector who reaches the screen", `vault_xirr_ui_test.dart` collector dashboard; all `/vault/**` routes call `vaultRedirect` (`app_router.dart:495-533`); dashboard `isOwner` gate (`dashboard_screen.dart:163`); Settings group returns nothing for non-owners (`vault_settings_group.dart:21`). Device S3#1 | pass |
| 2 | A-2 Set-up: "Set up Vault" state; start ≤ today; all ₹0 refused; nameless bank refused; one batch + one activity | happy/edge/failure | Errors shown and save blocked; one batch | `vault_set_up_screen_test.dart` (FormGate at 360/1024 × 1.0/1.3, nameless bank, one batch), `vault_repository_test.dart`; rules "largest set-up is ONE allowed batch". Device S3#1-4, S6-TC#1, live TC2 10-bank batch (one `createTime`) | pass |
| 3 | A-3 Opening at the current start; correction by reversal + new entry; start change recomputes; blocker names the earliest entry | happy/edge/failure | Figures follow the new start, no double count | `vault_ledger_test.dart` "opening capital always sits at the current start (A-3)", `startDateChangeBlocker (A-3)`; `vault_settings_validation_test.dart` (A-3 groups); `vault_settings_screen_test.dart` blocker test. Sprint 3 Bugs 1 and 2 fixed (`vault_ledger.dart:210-240`). Device S3#10-12 | pass |
| 4 | B-1 Accounts: Cash fixed, bank name 1–40 unique ignoring case, last4, first bank becomes default, change default, archive only at ₹0 | happy/edge/failure | Duplicate / long name refused; archive above ₹0 blocked | `vault_validation_test.dart`, `vault_settings_screen_test.dart` ("archive: a balance above ₹0 is shown and blocks Save", default bank), rules tests (account update allow-list, `kind cash` only for id `cash`). Device S3#9, S7#6 | pass |
| 5 | B-2 Transfer ₹2,00,000 Cash → HDFC: total stays ₹25,10,000; same account refused | happy/edge/failure | Cash ₹2,66,000 / HDFC ₹22,44,000; same-account error | `vault_ledger_test.dart` "B-2: a transfer moves money …", `vault_entry_forms_test.dart` (same account blocked, swap). Device S3#7 | pass |
| 6 | B-3 Negative-balance warning on Vault outflows (expense, withdrawal, transfer source, lender repay / interest, reversal of an inflow) | happy/edge | Amber warning naming the account and balances; save allowed | `vault_ledger_test.dart` `negativeBalanceWarning (B-3)`, `vault_entry_forms_test.dart` two B-3 tests, `lender_screens_test.dart`. Device S3#7, S5#5 | pass |
| 7 | B-3 Negative-balance warning on a **loan payout** (New loan, Rollover net cash) | edge | Same non-blocking warning when the payout takes the picked account below ₹0 | No warning. `AccountPickerField` (`account_picker_field.dart`) renders only the dropdown; `create_contract_screen.dart` and `rollover_screen.dart` never call `negativeBalanceWarning`. Its only callers are the four Vault sheets (`vault_entry_sheet.dart:104`, `vault_transfer_sheet.dart:106`, `vault_reversal_sheet.dart:113`, `lender_entry_sheet.dart:172`). Not descoped anywhere in Sections 1–5 | **fail** (Bug 1) |
| 8 | B-3 Loan and payment flows never blocked by the Vault | failure | Saves never refused for Vault reasons | No Vault guard in the contract / payment / rollover save paths. The rules allow `cash` or any existing (even archived) account for both roles (`firestore.rules` `txAccountOk`; rules test "collector payment stamped … archived bank: allowed") | pass |
| 9 | C-1 Each entry type: amount > 0, start ≤ date ≤ today, account, note ≤ 200, lender required for lender types | happy/edge/failure | Invalid input refused with a message | `vault_validation_test.dart`, `vault_entry_forms_test.dart` (360/1024 × 1.0/1.3), `lender_screens_test.dart`; rules entry-shape tests (`on` ≥ `startOn`, ≤ IST tomorrow, `lenderId` exists). Device S3#5-6, S5#3 | pass |
| 10 | C-2 Preset categories; custom 1–30 unique ignoring case; "Other" needs a note | happy/edge/failure | Presets present; duplicates and an empty "Other" note refused | `vault_accounts_test.dart` "cash id and presets (C-2)", `vault_settings_screen_test.dart` "add category: error visible ⇔ save blocked", `vault_validation_test.dart`. Device S3#5 | pass |
| 11 | C-3 Reversal: reason required, own date, both transfer legs, once only, no reversal of a reversal | happy/edge/failure/auth | Second reversal and reversal-of-reversal denied | `vault_ledger_test.dart` "C-3: reversing a transfer reverses both legs"; `vault_entry_forms_test.dart` reason test; rules: `rev-` id required, original must exist and not be a reversal, amounts must match, a regular entry cannot squat a `rev-` id, update denied. Sprint 2 Bug 1 fixed (reversal not dated before its original). Device S3#8 | pass |
| 12 | C-4 Entry on 30 Mar 2027 reversed 2 Apr 2027 | edge | FY 2026-27 closing kept; reversal in FY 2027-28 | `vault_ledger_test.dart` "C-4: a reversal across the year boundary never restates …" | pass |
| 13 | C-5 FormGate on every Vault form, with "error visible ⇔ save blocked" | validation | One test per form | Set-up, Add entry, Transfer, Reverse, Default bank, Archive, Start date, Correct opening, Add category, Add/Edit lender, lender entry sheets: the tests in `vault_set_up_screen_test.dart`, `vault_entry_forms_test.dart`, `vault_settings_screen_test.dart` and `lender_screens_test.dart` | pass |
| 14 | D-1 Lender fields: rate > 0 and ≤ 10 with 2 decimals, due day 1–31, phone +91, flat needs the original; a rate change applies from the next period | happy/edge/failure | Invalid input refused; rate appended from the next period | `lender_validation_test.dart`, `lender_screens_test.dart` (Add FormGate; Edit "rate from 1 Jan 2027, unchanged closes, second change blocked"), `lender_repository_test.dart`; rules: `rates` append-only, `interestType` / `dueDay` fixed. Device S5#1-2 | pass |
| 15 | D-2 Derived outstanding, accrued / due, paid (FY and total), next due, paid in advance; repayment above the outstanding blocked | happy/edge/failure | Figures derived; ₹10,001 against ₹10,000 refused | `lender_interest_test.dart`, `lender_view_test.dart`, `lender_screens_test.dart` "Repay principal: above the outstanding is blocked", `lender_reversal_guard_test.dart`. Device S5#4-5 | pass |
| 16 | D-3 Monthly example: ₹15,000 / ₹12,000 / ₹9,000 | happy | Exact paise | `lender_interest_test.dart` "D-3: ₹15,000 due 1 May, ₹12,000 due 1 Jul, then ₹9,000"; 31st and leap-year cases | pass |
| 17 | D-4 Flat example: ₹10,000 → ₹10,000 → ₹12,000; nothing after full repayment; base restarts after full repayment (owner decision, Sprint 5) | happy/edge | As specified | `lender_interest_test.dart` D-4 group, including the Sprint 5 Bug 1 regression | pass |
| 18 | D-5 Reminder "Interest due to … today"; none with nothing outstanding or due; collectors / no Vault get none; the tap opens Record interest; settings toggle | happy/edge/auth | As specified | `lender_notification_plan_test.dart` (D-5), `lender_reminder_scheduler_test.dart`, `lender_deep_link_test.dart`, `lender_reminder_setting_test.dart`, `notification_shared_cap_test.dart` (450 cap). Device S5#7 (scheduled for 08:00; the firing itself not seen on the device) | pass |
| 19 | E-1 Picker in New loan (Cash), Rollover (net cash > 0 only), Record payment (by mode, re-defaults until touched), Combined (one account on every part) | happy/edge/integration | Defaults and stamp as listed | `account_picker_field_test.dart` (owner defaults, rollover route), `account_stamp_flows_test.dart` (E-1 group, combined parts, TypedRefs read keeps the stamp); `rollover_screen.dart:244` picker only when `netCash.isPositive`; rules "a combined payment: one accountId on every part". Device S4#1-4 (server read-back) | pass |
| 20 | E-2 No Vault / collector: no picker; no `accountId` key; old tests unchanged | edge/auth | Byte-identical docs | `vault_models_test.dart` "LedgerTransaction.accountId (E-2)", `account_picker_field_test.dart` E-2 at widths, `account_stamp_flows_test.dart` E-2 group, `vault_providers_test.dart`. Gate 1: collectors stamp silently (rules test). The pre-existing loan / payment suites pass in the full run | pass |
| 21 | E-3 Fallback table; unknown id; default change re-attributes old records only; dialog says so | happy/edge/failure | As specified | `vault_accounts_test.dart` "resolveTxAccount: the E-3 fallback table", `vault_settings_screen_test.dart` default-bank note. Device S3#9, S3#11 (collections to the default ICICI) | pass |
| 22 | E-4 Waivers, reschedules and settlements never count; a rollover counts only its net cash; a cancelled loan leaves ₹25,00,000 | happy/edge | As specified | `vault_ledger_test.dart` "E-4: …"; counting by `Contract.status`, not `contractActive` (`vault_ledger.dart` `counts`); ₹0 net rollover writes no disbursement (`contract_repository.dart:409`) | pass |
| 23 | F-1 Derived cash in hand, domain only, no `count()` / `sum()` | happy | Pure Dart, tested | `vault_ledger.dart` (line coverage 100%, measured above); no aggregate queries in `lib/features/vault` | pass (branch figure not independently measurable, see note) |
| 24 | F-2 Worked example ₹25,00,000 → ₹24,00,000 → ₹25,10,000 | happy | Exact | `vault_ledger_test.dart` "F-2: opening, a loan from Cash, and 10 collections" | pass |
| 25 | F-3 Reversal of an ₹11,000 cash collection; a reversal of a pre-start payment has no effect | happy/edge | ₹24,99,000; no effect | `vault_ledger_test.dart` "F-3: …"; code: the reversal counts only if its original is in `countingTxs` | pass |
| 26 | F-4 Start 15 Sep: the 14 Sep payment excluded, 15 Sep counted, onboarded history excluded | edge | As specified | `vault_ledger_test.dart` "F-4: …", rules `on ≥ startOn` | pass |
| 27 | F-5 Mid-year start: the window starts on the start date; no earlier FY | edge | As specified | `financial_year_test.dart` (2 F-5 tests), `vault_ledger_test.dart` "F-5: …" | pass |
| 28 | F-6 Carry-forward, 31 Mar / 1 Apr, back-dated record changes later openings | edge/integration | As specified | `financial_year_test.dart` "of(): 31 Mar …", `vault_ledger_test.dart` "F-6: …", `vault_home_screen_test.dart` FY switcher / F-6 | pass |
| 29 | F-7 Vault screen: year picker, opening / in / out / closing per account and total, lender summary, itemised list with filters, `MoneyText` | happy/integration | As specified | `vault_home_screen_test.dart` (360 / 1024 × 1.0 / 1.3, filters, ListDetailLayout), `vault_home_view_test.dart`. Device S3#4-13, S5#6 | pass |
| 30 | G-1 Actual/365, window = max(FY start, Vault start) to min(FY end, today) | happy/edge | As specified | `xirr_test.dart`, `vault_xirr_test.dart`, `financial_year_test.dart` window tests. Device S6#3 (window "18 Dec 2026 to 20 Dec 2026") | pass |
| 31 | G-2 Lending flows; edge valuations; 90+ days overdue at ₹0 via `effectiveOverdue` | happy/edge | As specified | `vault_xirr_test.dart`, `vault_xirr_explainer_excluded_test.dart`. Device S6#4 (hand-checked 29.5%), S6-TC#3 | pass |
| 32 | G-3 Net of funding adds lender flows; capital / withdrawals / expenses / transfers excluded | happy/edge | As specified | `vault_xirr_test.dart`. Device S6#4 (30.7%), explainer "Left out" list S6#3 | pass |
| 33 | G-4 14.1% / 15.1% / −63.9% / 10.0% (±0.1) | happy | All four within ±0.1 | `xirr_test.dart` "G-4 figures", `vault_xirr_test.dart` "G-4 worked example", `vault_xirr_ui_test.dart` "G-4: both views …" | pass |
| 34 | G-5 No outflow / no inflow / no convergence → "Not enough data"; explainer lists flows and excluded loans separately; error retries | failure | Never 0% or an error | `xirr_test.dart` "G-5 not enough data", `vault_xirr_ui_test.dart`, `vault_xirr_error_retry_test.dart` (Sprint 6 Bug 1), `vault_xirr_refresh_test.dart`. Device S6-TC#2-3a | pass |
| 35 | H-1 CSV and PDF for a chosen FY, shared, offline | happy/integration | Share sheet opens, offline too | `vault_export_bar_test.dart`. Device S7#1-4 (airplane-mode export of both) | pass |
| 36 | H-2 Contents: header with mid-year period, opening, rows with counterparty / recorder / markers, totals, closing, lender summary, both XIRRs | happy/edge | All present; totals = `vaultYear` | `vault_statement_test.dart` (H-2 groups, "totals equal vaultYear exactly"), `vault_statement_csv_test.dart` H-2 tests, `vault_statement_pdf_test.dart`. Device S7#2, S7#4 | pass |
| 37 | H-3 CSV: 2-decimal rupees, `yyyy-MM-dd`, UTF-8 BOM, one header row, formula injection defused. PDF: ₹ grouping, 120-row chunks, no truncation, multi-line note | edge/failure | As specified | `vault_statement_csv_test.dart` H-3 tests, `csv_writer_test.dart`, `vault_statement_pdf_test.dart`, `vault_statement_pdf_multiline_note_test.dart` (Sprint 7 Bug 1). Device S7#5 (Bug 2 fixed; checked at 1.0 / 1.3 / 1.6× fixture renders) | pass |
| 38 | I-1 Dashboard card: total, Cash vs bank, both XIRRs or "Not enough data", "Set up Vault", tap opens the Vault; compact / expanded / 1.3×; collector dashboard unchanged | happy/edge/auth | As specified | `vault_xirr_ui_test.dart` (card at widths × 1.3, collector dashboard per width), `vault_access_test.dart`. Device S6#1, S6-TC#1-2 | pass |
| 39 | J-1 Rules: every `vault*` collection × owner / collector / non-member × get / list / create / update / delete; entries never updated or deleted; tx `accountId` limited (Gate 1 replaces "collector cannot write `accountId`" with "collector may stamp cash or an existing account") | auth | All denials hold | `firebase/test/vault_rules.test.js` (per-collection role matrix, collector default-bank change denied, collector reversal with `accountId` denied, unknown id denied, `accountId` cannot be added later), `vault_fixture.test.js` + `vault_rules_fixture_test.dart` (Dart maps replayed). 1235/1235 pass. Rules deployed 2026-12-18 (Sprint 2); live stamped write accepted (S4 read-back) | pass |
| 40 | J-2 One `WriteBatch` + one activity per action, 12 types in `ActivityType` and the rules, stamps, uuid v4 (except `cash` and `rev-`) | integration | As specified | `vault_repository_test.dart`, `lender_repository_test.dart`, `activity_vault_test.dart`; rules activity-type tests (owner creates, collector denied, collectors cannot read the feed) | pass |
| 41 | J-3 Offline: set up, entries, reversals and picks offline; balances update from the cache; pending marked; no duplicates; no `runTransaction` | integration/failure | As specified | `vault_providers_test.dart` (balance from a cached write before the ack), `vault_repository_test.dart` (queued outcome), `vault_home_screen_test.dart` ("Waiting to sync"); `rev-` deterministic id stops double reversal; no `runTransaction` in `lib/features/vault`. Device S7#4 (airplane-mode expense + export). Two-owner concurrent offline not device-tested (by design via client ids) | pass |
| 42 | J-4 int paise, IST clock, colour + label + icon, ≥ 48dp, tokens, 1.3×, compact sheets / expanded list-detail and dialogs ≤ 560 | edge | As specified | `test/architecture/` (domain purity, no hard-coded style) green in the full run; widget tests at 360 / 1024 × 1.3; `vault_home_screen_test.dart` ListDetailLayout. Module Lead confirmed no `DateTime.now()` and no `double` money. Device S3#13, S6-TC#4 | pass |
| 43 | J-5 Stitch designs before build for every listed screen | happy | Compact + expanded in project 7509627548686012595 | Phone layouts exist (Sprint 1, screen IDs in Section 4). Expanded variants were not made; the user accepted this (Section 5 open item 3) | pass (accepted deviation) |
| 44 | J-6 Analyze clean; all existing Flutter, rules and Storage tests pass; figures unchanged with no Vault | happy/integration | Clean / green | analyze clean; 3584/3584; 1235/1235 (the Storage rules suite is part of the 35 files); E-2 suites unchanged | pass |
| 45 | Integration S1→S4→S3: a stamped payment lands in its picked account on the Vault home, not in the default | integration | HDFC +₹198, ICICI (default) unchanged | `resolveTxAccount` honours a known `accountId`. Device S4#4 | pass |
| 46 | Integration S2→S6→S7: the screen, XIRR and statement share one `vaultFlows` / `vaultYear` | integration | Identical totals | `vault_statement_test.dart` totals = `vaultYear`; `vault_xirr_providers.dart` reuses `vaultFlows`; Device S7#2/#4 figures match the screen | pass |
| 47 | Integration S5→S6: the lender replay feeds net of funding, and its reversal drops out of the interest | integration | As specified | `vault_xirr_test.dart`, `lender_interest_test.dart`. Device S6#4 (the lender receipt and its reversal in the net flows) | pass |
| 48 | Integration S5 reminders + shared cap with loan reminders | integration | One `replaceAll`; ≤ 450 alarms | `lender_reminder_scheduler_test.dart`, `notification_shared_cap_test.dart` | pass |
| 49 | Leftover tester probes from the sprints | hygiene | None left failing | No `zz_*` probe files in `test/`; kept probes are now regression tests and pass | pass |

**Bugs Found:**
- Bug 1: No negative-balance (B-3) warning on a loan payout
  - Steps to reproduce:
    1. As an owner with a Vault, have Cash at ₹50,000 today.
    2. Open New loan and enter a loan with net disbursed ₹1,00,000. "Paid out from" defaults to Cash.
    3. Look for a warning next to the Account picker, then save.
    4. The same applies to Rollover with net cash above the Cash (or picked bank) balance.
  - Expected (B-3): "Any outflow (…, or a loan payout) that would take an account below ₹0 on its date shows a warning naming the account and its balance, but does not block the save." An amber `VaultNegativeWarning` should show under the picker, and the save should still go ahead.
  - Actual: no warning is shown. The save goes ahead (correct), and Cash goes to −₹50,000. The Vault home flags it as "Below ₹0" only after the fact. Code: `lib/features/vault/presentation/widgets/account_picker_field.dart` renders only the dropdown. `lib/features/contracts/presentation/screens/create_contract_screen.dart` (picker at ~318 / ~344) and `lib/features/rollover/presentation/screens/rollover_screen.dart:244-250` never call `negativeBalanceWarning` (`lib/domain/ledger/vault_ledger.dart`). The only callers are `vault_entry_sheet.dart:104`, `vault_transfer_sheet.dart:106`, `vault_reversal_sheet.dart:113` and `lender_entry_sheet.dart:172`. No sprint note or user decision descopes the loan-payout case, and no test covers it.
  - Severity: **low**. It is advisory only. No figure is wrong, no save is blocked, and the home shows "Below ₹0" afterwards. It is an unmet clause of B-3. A likely fix is to have `AccountPickerField` (disbursement only, owners with a Vault) take the outflow amount and the date, and show `VaultNegativeWarning` from `negativeBalanceWarning(vaultFlows, picked ?? default, date, amount)`.

Notes (not failures):
- F-1 / Section 2 require 100% *branch* coverage. Line coverage is 100% on every Vault domain file, but this toolchain produced no branch records, so the branch figure was not independently confirmed.
- Not checked on a device and covered only by tests: collector sessions, tablet (1024 dp) layouts, a lender reminder actually firing, the Rollover picker, and two owners recording offline at once.
- Open items carried from the Module Lead: a full 20,000-row PDF render (~7.6 s on the dev machine) still needs timing on a mid-range device; the accepted scope cuts in item 3.

**Test Summary:**
- Total tests: 49 (one row per criterion, each covering its happy, edge and failure cases, plus integration and hygiene rows)
- Passed: 48
- Failed: 1 (Bug 1, low: no B-3 warning on loan payouts)
- Acceptance criteria coverage: 42 of 42 criteria tested (41 fully met, B-3 partly met)

---
**Full regression, Bug 1 fix (orchestrator, 2026-12-20):**
- The problem: a loan payout that would take its account below ₹0 showed no warning (B-3).
- `AccountPickerField` (`lib/features/vault/presentation/widgets/account_picker_field.dart`) takes optional `outflow` and `outflowOn`. On a disbursement it runs `negativeBalanceWarning(vaultFlows, shownAccount, outflowOn, outflow)`. A hit shows `VaultNegativeWarning` (amber, with an icon, naming the account, its balance and the balance after, ending "You can still save.") under the field.
- The warning is advisory only: it never enters the form's errors, so the save is never blocked.
- Wired in New loan (upfront: `draft.netDisbursed` / `draft.disbursedOn`; interest: `interest.netDisbursed` / `interest.disbursedOn`) and Rollover (`quote.netCash` / `draft.disbursedOn`). The payment picker passes nothing, so it shows no warning.
- Regression tests: 3 new tests in `test/features/vault/account_picker_field_test.dart`, under "B-3 payout warning":
  - Rollover: a payout from Cash (₹10,000) warns "to −₹26,000", and picking SBI clears it.
  - New loan: no warning at ₹5,000; a warning at ₹1,00,000.
  - No Vault: no picker and no warning.
- Re-run: `flutter analyze` clean; `flutter test` 3,587 passed (3,584 + 3); rules unchanged (1,235 passed earlier in this pass).
- **B-3: now met.** Full regression: **49/49 rows pass**.
- Not yet checked on the device: the payout warning (tests only).
- Android alarm budget (Module Lead open item 1): resolved in Sprint 7 by the shared cap of 450 scheduled notifications across all reminder kinds (`capNotificationPlan`), approved by the user on 2026-12-20. Nothing is left open on it.


## 6. Project Update
> Filled by: Business Analyst (final pass)

**Delivery Summary:**
Owners now have a **Vault**: a record of the business's own money for each financial year (April to March), visible only to owners.
- **Set-up and accounts:** the owner picks a start date (it can fall mid-year) and enters opening money for Cash and up to 10 named bank accounts. More banks can be added later. One bank is the default. A bank can be archived once its balance is ₹0. Money can be moved between accounts, and the total does not change.
- **Entries:** capital added, lender money received, lender principal repaid, lender interest paid, owner withdrawals and expenses. Expenses have preset categories and the owner can add more. Nothing can be edited or deleted. A mistake is fixed with a reversal, which keeps both rows visible and never changes a year that has already closed.
- **Loan money in the right account:** New loan, Rollover, Record payment and Combined payment show an Account picker for owners. It defaults to Cash for a payout or a cash payment, and to the default bank for UPI or bank. Collectors see no picker, and their payments are filed under the default bank in the background. Older records with no account fall back by the same rules.
- **Cash in hand:** worked out live on the phone for each account and each year. Each year opens with the previous year's closing balances, with no manual year-end. Only loan money dated on or after the Vault start counts. Owners get a non-blocking warning when an outflow, including a loan payout, would take an account below ₹0.
- **Capital lenders:** each lender has a rate and one of two interest types: monthly on the outstanding principal, or flat on the original amount. The app shows what is outstanding, the interest due, what has been paid and the next due date. The owner's phone shows a reminder on each interest due date.
- **XIRR:** this year's return, shown two ways: on lending, and after lender funding costs. A "How is this calculated?" explainer lists the money flows used and the loans left out because they are 90 or more days overdue. When there is too little data the app says "Not enough data".
- **Export and dashboard:** a CSV and a PDF statement for the year can be shared from the phone, offline too. The owner dashboard has a Vault card showing cash in hand, the Cash and bank split, and both XIRR figures.
- **Everything works offline** and syncs later. The new security rules are deployed (2026-12-18).

Testing: all 7 sprints passed. The full regression passed 49 of 49 rows, after the one bug it found (no below-₹0 warning on a loan payout) was fixed. Results: `flutter analyze` clean, 3,587 Flutter tests and 1,235 rules tests passing, and a live 10-bank set-up accepted by production as one write. The work is not committed.

**Acceptance Criteria Status:**

*A. Access and set-up*
- [x] A-1 Owner only. The Vault opens from the dashboard card and Settings. Collectors see no entry point at any width, and a deep link sends them to the dashboard.
- [x] A-2 "Set up Vault" before set-up. Start date ≤ today, an opening amount per account, at least one above ₹0, banks added in the same flow. One offline-capable write with one activity entry. (Set-up allows up to 10 banks; see Deviations.)
- [x] A-3 Opening capital counts as at the Vault start. It is corrected by a reversal plus a new entry. The start date can be changed and every figure is recomputed.

*B. Accounts and transfers*
- [x] B-1 One fixed Cash account. Bank names are 1–40 characters and unique ignoring case, with an optional last 4 digits. The first bank becomes the default, and the default can be changed. A bank is archived only at ₹0.
- [x] B-2 A transfer changes the two account balances and never the total (₹25,10,000 example).
- [x] B-3 An outflow that would take an account below ₹0 shows a warning naming the account and its balance and never blocks the save. This now includes New loan and Rollover payouts (Bug 1 fixed in the full regression). Loan and payment flows are never blocked by the Vault.

*C. Vault entries and reversal*
- [x] C-1 Every entry type, with amount > ₹0, start ≤ date ≤ today, an account, a note of up to 200 characters, and a lender or category where one is required.
- [x] C-2 Preset expense categories, and custom ones of 1–30 characters, unique ignoring case. "Other" needs a note.
- [x] C-3 Entries are immutable. A reversal links to the original, needs a reason, reverses both legs of a transfer, can happen only once, and cannot itself be reversed.
- [x] C-4 A reversal across a year boundary never restates the closed year.
- [x] C-5 Every Vault form uses `FormGate`, with an "error visible ⇔ save blocked" test per form.

*D. Capital lenders*
- [x] D-1 Lender fields: name, optional +91 phone, rate above 0 and up to 10% a month, interest type, due day 1–31, optional opening principal and original amount. Edits write one activity entry each, and a rate change applies from the next period.
- [x] D-2 Derived outstanding principal, interest accrued and due, interest paid (this year and in total), next due date and amount, and "Paid in advance". A repayment above the outstanding is blocked.
- [x] D-3 Monthly example: ₹15,000, then ₹12,000, then ₹9,000.
- [x] D-4 Flat example: ₹10,000, ₹10,000, then ₹12,000, and nothing after full repayment. (After a full repayment the base restarts, by owner decision; see Deviations.)
- [x] D-5 A local reminder on each interest due date, following the notification settings and opening Record interest. No reminder when nothing is owed, and none on collectors' devices. (A reminder actually firing has not been seen on a device; see What to Watch.)

*E. Loan money attributed to accounts*
- [x] E-1 The Account picker in New loan, Rollover (only when net cash is above ₹0), Record payment and Combined payment, with the listed defaults. The stamp is set only at creation, and a reversal uses its original's account.
- [x] E-2 With no Vault, there is no picker and no `accountId`, and the existing tests pass unchanged. For collectors there is no picker; their stamp is silent (Gate 1).
- [x] E-3 The fallback table for records with no account or an unknown account. Changing the default bank re-files only those records, and the dialog says so.
- [x] E-4 Waivers, reschedules and rollover settlements never count. A rollover counts only its net cash, and a cancelled loan leaves cash unchanged.

*F. Cash in hand and the financial year*
- [x] F-1 Cash in hand is derived in `lib/domain/`, never stored, and uses no `count()`/`sum()`. Line coverage is 100%; the toolchain could not confirm branch coverage (see What to Watch).
- [x] F-2 Worked example: ₹25,00,000, then ₹24,00,000, then ₹25,10,000.
- [x] F-3 Reversing an ₹11,000 cash collection gives ₹24,99,000. A reversal of a payment from before the start has no effect.
- [x] F-4 Records before the start are excluded, and records on or after it count, including onboarded loans.
- [x] F-5 A mid-year start: the first year runs from the start date, with no earlier year offered.
- [x] F-6 Each year opens with the previous year's closing balances, with correct 31 Mar / 1 Apr boundaries and back-dated records.
- [x] F-7 The Vault screen: year picker, per-account and total opening, money in, money out and closing, the lender summary, and the itemised list with filters, all in tabular `MoneyText`.

*G. XIRR*
- [x] G-1 Actual/365, over the window max(FY start, Vault start) to min(FY end, today).
- [x] G-2 Lending-view flows, edge valuations, and loans 90+ days overdue valued at ₹0 via `effectiveOverdue`.
- [x] G-3 The net-of-funding view adds lender flows. Capital added, withdrawals, expenses and transfers are excluded.
- [x] G-4 14.1%, 15.1%, −63.9% and 10.0%, all within ±0.1.
- [x] G-5 "Not enough data" (never 0% or an error), and an explainer listing the flows, with overdue loans listed separately.

*H. Export*
- [x] H-1 CSV and PDF statements for a chosen year, shared through the share sheet, offline too.
- [x] H-2 Header with the period, opening and closing per account, every row with counterparty and recorder, reversal markers, totals, the lender summary and both XIRRs.
- [x] H-3 CSV format (2-decimal rupees, `yyyy-MM-dd`, UTF-8, one header row). PDF with ₹ Indian grouping, 120-row chunks and nothing cut off. The totals equal the screen. (A full 20,000-row render has not been timed on a mid-range phone; see What to Watch.)

*I. Dashboard*
- [x] I-1 Owner Vault card: cash in hand, Cash and bank split, both XIRRs or "Not enough data", and "Set up Vault" before set-up. Tested at compact and expanded widths and at 1.3×. Collectors' dashboards are unchanged.

*J. Platform, security and quality*
- [x] J-1 Rules: owners read and create, entries are never updated or deleted, and collectors and non-members are denied all Vault reads and writes. There are rules tests for every collection × role, and the rules are deployed. As agreed at Gate 1, collectors may stamp Cash or an existing account on a payment, in place of "never write `accountId`".
- [x] J-2 Each action is one `WriteBatch` with one activity entry through `ActivityWriter`. The 12 new activity types are in `ActivityType` and the rules. Every write is stamped and uses uuid v4 ids (except `cash` and `rev-`).
- [x] J-3 Offline set-up, entries, reversals and account picks, with balances updated from the cache, pending writes marked and no `runTransaction`. (Two owners recording offline at once is covered by design and tests, not on a device.)
- [x] J-4 Money in paise, the IST clock, status shown with colour plus label plus icon, ≥ 48dp targets, tokens only, and 1.3× text scale. Compact uses sheets; expanded uses list-detail and dialogs up to 560.
- [x] J-5 Stitch designs made before the build for every listed screen. These are phone layouts only, which the user accepted.
- [x] J-6 `flutter analyze` is clean, all Flutter, rules and Storage tests pass, and the figures are unchanged when no Vault exists.

**42 of 42 criteria met.** J-1, J-5, D-4 and A-2 are met as amended by the user decisions listed below.

**Deviations from Original Requirements:**
No sprint was skipped. These changes were agreed with the user during the run:
- **Collectors stamp the default bank silently (Gate 1, changes J-1 and E-2).** The default bank id lives on the company doc, which collectors can read. Collector UPI and bank payments store that account at save time. The rules allow a collector to stamp Cash or an existing account, in place of "a collector cannot write `accountId`". Changing the default bank later moves only records that have no account.
- **Stitch designs are phone layouts only (J-5).** No expanded or tablet variants were made. The tablet layouts follow the house list-detail and dialog patterns.
- **XIRR ignores the Vault home's account filter.** A return per account has no meaning when a loan is paid out of one account and collected into another.
- **On a tablet (expanded), choosing a lender does not change the URL.**
- **The cash part of a waiver close is not stamped** with an account. It falls back by mode (E-3).
- **The flat-interest base restarts after a full repayment** (owner decision, 2026-12-19, Sprint 5 Bug 1). Money lent again by the same lender is charged only on the new amount. An original amount with ₹0 opening principal is refused. This replaces the literal "opening + all money received" for that case.
- **Set-up takes at most 10 banks** (`maxSetUpBanks`) so it stays one write within production's per-batch rules budget. More banks are added afterwards in Vault settings. A live 10-bank set-up was accepted by production.
- **Reminders share one cap of 450** scheduled notifications across loan, promise and lender reminders, the soonest first (user decision, 2026-12-20).

**What to Watch:**
- **PDF render time on a real phone:** a full 20,000-row statement took about 7.6 s to render on the dev machine. It runs in the background with a progress bar, but it has not been timed on a mid-range phone.
- **Checked only by tests, never on a device:**
  - collector sessions;
  - 1024 dp tablet layouts;
  - a lender interest reminder actually firing (it was seen scheduled, not firing);
  - the Rollover Account picker;
  - two owners recording offline at the same time;
  - the new below-₹0 warning on loan payouts.

  A short device pass is recommended before release.
- **Branch coverage not confirmed:** line coverage is 100% on every Vault domain file, but the Dart toolchain wrote no branch records. The 100% branch figure in F-1 rests on the developers' sprint claims.
- **Account balances depend on the opening figures.** A wrong start date or opening amount skews every later figure. Correction is possible but manual.
- **Lender reminders fire only on due dates.** Interest left unpaid after a due date gets no further reminder; the lender's status pill shows it as overdue instead.
- **A save with no company doc within 3 s** (a cold start offline with no cache) stamps no account and falls back by mode. This should be rare.
- **The work is not committed.** The rules were deployed on 2026-12-18. Check them against the live ruleset before the release build.

---

## Post-run checks (2026-12-21, emulator-5554, at the user's request)

| # | Item from "What to Watch" | Result |
|---|---|---|
| 1 | Live rules drift | **Pass.** The live `cloud.firestore` release (ruleset `43dc3e66…`, released 2026-12-18 03:12 UTC) is byte-identical to `firebase/firestore.rules`. |
| 2 | B-3 payout warning, New loan (Test Company 2, not saved) | **Pass.** ₹50,000 from Cash (₹10,000): "Cash has ₹10,000 on 21 Dec 2026. This takes it below ₹0, to −₹40,000. You can still save." Picking QA Bank 10 renames the account in the warning. ₹8,000 from QA Bank 10 (₹10,000): no warning. Save stays enabled. `qa/postrun/b3_warn50k_b.png` |
| 3 | Rollover picker + warning (Test Company Loan #01, not saved) | **Pass.** At ₹0 net there is no picker. At a new sanctioned amount of ₹1,20,000 (net ₹70,000), "Paid out from" shows Cash with the warning "₹58,766 … to −₹11,234". Picking QA Bank 11 moves the warning ("₹0 … to −₹70,000"). Left without confirming; the loan is unchanged. `qa/postrun/b3_roll.png` |
| 4 | A lender reminder actually firing (Test Company 2) | **Pass.** Vault start moved to 1 Nov 2026. Added "QA Lender": ₹20,000 owed at the start, 2% a month, due on the 21st. Reminder time set to 7:30 AM; the alarm was scheduled for 07:30. Notification "Test Company 2 · Interest due to QA Lender: ₹658.06 today" arrived at 07:33. Tapping it opens Record interest for QA Lender, prefilled with ₹658.06 (closed without recording). Reminder time put back to 8:00 AM. `qa/postrun/b3_notif.png` |
| 5 | 1024 dp layout (`wm density 200` on the phone emulator, then reset) | **Pass.** Navigation rail; Vault home in two panes (accounts, year, return and lenders on the left, entries on the right) with the export bar; Lenders list and detail side by side. `qa/postrun/b3_tab_vault.png` |
| 6 | Collector session | Not run: needs a second Google account added as a collector. |
| 7 | Two owners offline at once | Not run: needs a second signed-in device. |
| 8 | 20,000-row PDF on a mid-range phone | Not run: needs a physical phone. The emulator runs on the PC's CPU, so its timing would not stand in for a phone. |

**Findings (new, not fixed):**
- **F-1, misleading "Return after funding costs".**
  - What happens: in a company with no loans but a lender, the net-of-funding XIRR shows a positive return equal to the lender's cost. Test Company 2 showed 26.7%: +₹20,000 at the start and −₹20,658 at the end, so (1.02)¹² ≈ 26.8%.
  - Meanwhile the lending view reads "Not enough data".
  - This follows G-3 as written, but it presents a borrowing cost as a return.
  - Suggested fix: show "Not enough data" for the net view whenever the lending view has none.
- **F-2, cosmetic: first lender period label.**
  - What happens: the first period after the Vault start is labelled "21 Oct – 20 Nov", though interest correctly accrues only from 1 Nov (₹258.06 = 20/31 of ₹400).
  - Suggested fix: label the period from the Vault start.

**QA data added (Test Company 2):** Vault start moved from 20 Dec to 1 Nov 2026; lender "QA Lender" (₹20,000 owed at the start). Nothing was saved in Test Company.

**Post-run fixes (2026-12-21, approved by the user):**
- **F-1 fixed.**
  - `vaultXirr` (`lib/domain/ledger/vault_xirr.dart`) now returns `notEnoughData` for the net-of-funding view whenever the lending view has not enough data. The two cards agree, and lender money alone never reads as a return.
  - Test: an assertion added to the "opening principal enters on the Vault start" test in `vault_xirr_test.dart`.
- **F-2 fixed.**
  - `LenderPeriod.accruesFrom` (`lender_interest.dart`) is the first day of the period with money owed; it defaults to `from`. The lender detail label uses it, so the first period after a 1 Nov start reads "1 Nov – 20 Nov".
  - `from`, `days` and `accrued` are unchanged.
  - 2 new tests in `lender_interest_test.dart`: a mid-period receipt, and an opening owed at the Vault start (₹258.06).
- Re-run: `flutter analyze` clean; `flutter test` 3,589 passed. No rules change.
- **Emulator check of both fixes (2026-12-21 08:24, Test Company 2): pass.**
  - Dashboard and Vault home: "Return on lending: Not enough data" and "Return after funding costs: Not enough data" (was 26.7%). `qa/postrun/f12_ret.png`
  - QA Lender periods: "Due 21 Nov 2026 · ₹258.06 · 1 Nov – 20 Nov" (was "21 Oct – 20 Nov"); later periods unchanged ("21 Nov – 20 Dec", "21 Dec – 20 Jan"). `qa/postrun/f12_period.png`
