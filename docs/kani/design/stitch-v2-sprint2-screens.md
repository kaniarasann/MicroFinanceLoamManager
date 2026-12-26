# Stitch v2: Sprint 2 screens (Task 5)

Project `486838724538681405` ("Nordic Ledger v2 — Redesign"). Every screen uses design system `assets/760211735611704357`. Generated 2026-12-21.

Phone = MOBILE (360dp). Tablet = DESKTOP at 1280px expanded.

**Guard check.** I read the HTML from `download_file` for each screen and checked these things:
- **Banned copy:** daily interest accruals, SQLite, encrypted or encryption, credit score, UPI Verified, UTR, auto-mandate, crypto, hash, and SMS to the borrower.
- **Banned hex:** `#DC2626`, `#ba1a1a` and `#022448` must not appear in the Tailwind config or the markup.
- **Required hex:** `#1E3A5F` and `#C2410C` must be present.
- **Layout:** one filled primary button, and every status shown as a colour plus a label or icon.

| # | Screen | Device | Stitch screen ID | Guard |
|---|---|---|---|---|
| 1 | Today, owner | phone | `3689d490a4574b44ab2c188c20334cc4` | PASS (attempt 3 edit of `74fbdb51…`: the "Collected today" dot and label used `secondary #176b4b`; the dot is now `collected #2E7D5B` and the label is `#6B7280`. `74fbdb51…` was itself an edit of `ccf5e05c5cd849f99b33aad1e6c7f47e`, which FAILED: `#ba1a1a` and `#022448` in config, overdue shown in brown) |
| 2 | Today, collector (no Business overview, no New loan) | phone | `5ea6b74a419c442e8ce0e91cd2e86d9c` | PASS |
| 3 | Today, owner (12-col: today 8 / Business overview 4, open) | tablet | `0c5216d243db49588b29c89c7ee03ee0` | PASS (attempt 2 regeneration to ia-redesign §7.1 Expanded: 4-up KPI strip with the phone figures, due list with phone chips, overview KPIs, Collections chart, Receivable breakdown rows, Interest earned, Vault card; paid row is a sage "Collected" pill with no actions. Replaces `ba667508…`; the first attempt-2 generation timed out) |
| 4 | Loan detail, upfront | phone | `4e12f4868d534d44836a5f446d499b97` | PASS (schedule-consistency edit of `e0a85afe…`, which showed "Next due Thu, 24 Dec" and "Overdue · 3 days" on a weekly Monday schedule) |
| 5 | Loan detail, upfront, timeline side pane | tablet | `b37744d90a0c4be6b2ae9518500d3431` | PASS (schedule-consistency edit of `3ceed895…`: same Thu 24 Dec / 3 days mismatch, and its schedule rows broke FIFO) |
| 6 | Loan detail, interest loan | phone | `404c2ac0dcc64b7da26920508ef4c77c` | PASS (schedule-consistency edit of `4ebf369a…`: the Dec period showed a partial payment before it was due, and the deferral fell on the same 1 Jan due) |
| 7 | Record payment, upfront (bottom sheet) | phone | `c208cd028455447b9de5dce6af46bb8f` | PASS (attempt 3 edit of `688cd4bf…`: the chip "after" lines said next due Thu, 31 Dec / Sun, 31 Jan; now Fri, 25 Dec / Fri, 1 Jan on the weekly Friday schedule, balance ₹24,000) |
| 8 | Record payment, upfront (side sheet, max 560) | tablet | `ee94b3b1a1af423991550d4587b4521f` | PASS (attempt 3 edit of `acc0503e…`: "next due Thu, 31 Dec" became "Fri, 25 Dec"; the figures now reconcile with the schedule behind the sheet) |
| 9 | Record payment, interest loan (one-line split that opens) | phone | `914a3f8e06bf43e7aebe93b3adbded45` | PASS (attempt 2 edit of `a0f1d6f1…`: "Fri, 1 Feb" became "Mon, 1 Feb") |
| 10 | Borrower profile | phone | `5877b58fda4849b783067bd4b4ab84a3` | PASS (second attempt; the first timed out with no ID) |
| 11 | Borrowers list-detail 40/60 | tablet | `4ebbd13f47074b049992e3daaaecb3d5` | PASS (attempt 2 edit of `8996be3b…`: "02 Oct" became "2 Oct"; earlier fixed from `d04d62c6…`, whose Files tab said "stored in Vault") |
| 12 | Vault home | phone | `0e158ef9a217405082d96c418697de45` | PASS (edit of `af25128e…`, whose FY figures did not reconcile) |
| 13 | Vault home (4 / 8 grid) | tablet | `91b9cd02f57f445087461426cfa0fdcf` | PASS (edit of `e63414dd…`, whose FY figures did not reconcile) |
| 14 | More hub, owner (§4: profile card + sync row; Business = Vault, Reports, Activity) | phone | `bf487b74cb2b473eafb1cd5d26c8fe52` | PASS (attempt 2 edit of `f95858d1…`, which had Overdue in Business and no Legal or Delete account) |
| 15 | More hub, collector (§4: no Business; Members read-only + Switch company; same Account rows) | phone | `af99bad5c7db4182baa105b4440518d4` | PASS (attempt 2 edit of `45889528…`, which had "My work", no Members, no Legal or Delete account) |

There are 15 accepted screens (10 phone, 5 tablet), and all pass. Across all attempts:
- 1 guard failure (`ccf5e05c…`), fixed by `edit_screens`, which returned a new ID.
- 2 timeouts (Today owner tablet, Borrower profile phone). Both succeeded on their single retry.
- Nothing is missing.
- Module Lead review: 4 screens (Borrowers tablet, Today owner tablet, Vault phone and tablet) were fixed with `edit_screens`. Each returned a new ID and passed the guard check again. The Vault Year card now reconciles: ₹5,00,000 + ₹7,93,200 + ₹2,50,000 − ₹8,40,000 − ₹14,200 − ₹9,000 = ₹6,80,000, which equals the accounts total (₹1,24,500 + ₹4,10,000 + ₹1,45,500).
- Sprint 2 retry (attempt 2): 5 screens replaced (rows 3, 9, 11, 14, 15), each with a new ID and a fresh guard PASS. Date scan of all 15 screens: only "Fri, 1 Feb" (now "Mon, 1 Feb") and "02 Oct" (now "2 Oct") were wrong; every other weekday matches the 2026/27 calendar. The More hubs have no filled button (no primary action there); the Borrowers tablet has the rail New loan FAB plus one filled button in content.

## Notes for implementation (not guard failures)

- **Leftover Material roles:** most screens still carry unused Material roles from Stitch's normalisation, such as `secondary #176b4b`, `tertiary #3b1c00` and `on-primary-container #8aa4cf`. They are not on the banned list, and no status or action uses them. Flutter takes its values from `AppColors`, not from these configs.
- **Tablet device type:** tablet screens were generated as DESKTOP at 1280px, which is the expanded ≥ 840dp layout. No medium (600–839dp) rail-without-labels variant was generated.
- Schedule consistency (rows 4–6): each Loan detail screen now tells one consistent story; all three pass the guard check again.
  - Upfront (Loan 3, phone and tablet): weekly ₹2,000 every Monday from Mon, 26 Oct; #1–#7 paid; #8 Mon, 14 Dec has ₹500 left and is overdue 7 days; #9 is due today (Mon, 21 Dec); #10 is Mon, 28 Dec. Balance ₹24,500 and Paid ₹15,500 reconcile with this schedule. The header pill, "Due today … then Mon, 28 Dec", the notice, the promise (₹2,500), the schedule rows and the timeline all agree.
  - Interest (Loan 7): the loan starts Mon, 2 Nov, and each month's interest is due on the 1st of the next month. Nov (due Tue, 1 Dec) is paid ₹3,300 with ₹1,200 deferred to Mon, 1 Feb. Dec is due Fri, 1 Jan, which matches Record payment's "Next interest Mon, 1 Feb".
  - Still open across screens: the Today screens and both Borrowers screens still show Ravi's Loan 3 as "Overdue · 3 days" with ₹1,500 to record. A 3-day overdue can't happen on a Monday-only schedule. The loan detail now shows 7 days, ₹500 overdue and ₹2,000 due today.
- Attempt 3: 3 screens replaced (rows 1, 7, 8), each with a new ID and a fresh guard PASS.
  - Record payment (tablet and phone), Loan 3: ₹30,000 in 10 weekly installments of ₹3,000, every Friday. #1 Fri, 4 Dec and #2 Fri, 11 Dec are paid (₹6,000). #3 Fri, 18 Dec is overdue 3 days, which is the ₹3,000 due now. Balance ₹24,000; after paying the due amount, ₹21,000 is left and the next due is Fri, 25 Dec.
  - The old figures were "Collected ₹5,500 / Balance ₹24,500" next to two paid ₹3,000 installments, which did not add up.
  - #176b4b grep across all 15 current screens: only the Today owner phone used it in markup (the Collected today tile), and that is now fixed. Every other screen has `secondary #176b4b` only as an unused leftover config role; on the Today owner phone it also stays unused in the config after the edit.
  - Still open across screens: these Record payment screens tell a weekly-Friday Loan 3 story, while the Loan detail screens (rows 4–5) tell a weekly-Monday one.
