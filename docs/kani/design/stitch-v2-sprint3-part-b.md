# Stitch v2: Sprint 3 screens, part B (Task 6)

Project `486838724538681405` ("Nordic Ledger v2 — Redesign"). Every screen uses design system `assets/760211735611704357`. Generated 2026-12-21. Part A's screens are listed separately.

Phone = MOBILE (360dp). Tablet = DESKTOP at 1280px expanded, with the rail (New-loan FAB, Today · Calendar · Borrowers · More, More selected).

**Shared data story.** Sharma Finance. Owners: Anil Sharma (you) and Kavitha Sharma. Collector: Priya Menon. Pending invite: Sunita Rao.
- **Vault:** started Wed, 1 Apr 2026, FY 2026–27.
- **Accounts:** Cash ₹1,24,500 + HDFC ••1234 (default) ₹4,10,000 + SBI ••8890 ₹1,45,500 = ₹6,80,000.
- **Year:** ₹5,00,000 + in ₹10,43,200 (collected ₹7,93,200 + lenders ₹2,50,000) − out ₹8,63,200 (disbursed ₹8,40,000 + expenses ₹14,200 + lender interest ₹9,000) = ₹6,80,000.
- **Lenders:** Meena Raghavan ₹1,50,000 at 1% a month (the 1 Dec ₹1,500 is overdue) and Arvind Pillai ₹1,00,000 at 1.5% (paid to date). Owed ₹2,51,500.
- **XIRR:** 24.6% on lending, 21.3% after funding costs.

**Guard check.** The HTML for each screen came from `download_file` through the Stitch MCP only. A node script checked:
- **Banned copy:** daily interest accruals, SQLite, encrypt*, credit score, UPI Verified, UTR, auto-mandate, crypto, hash, and SMS to the borrower.
- **Banned hex:** `#DC2626`, `#ba1a1a`, `#022448` and `#176b4b`, in the markup and the config.
- **Required hex:** `#1E3A5F` must be present.
- **Dates:** the weekday is correct and nothing is zero-padded.
- **Copy:** no ALL CAPS, and no space after ₹.
- **Layout:** the number of filled primary buttons. Selected chips, segments and switches also count, so the counts were reviewed by hand.

| # | Screen | Device | Stitch screen ID | Guard | Functions covered |
|---|---|---|---|---|---|
| 1 | Reports (range, sections, preview, export) | phone | `80f70e1a11f14248ac971cd3e7bfbd66` | PASS (filled: selected chip + Export Excel) | RA-01–05 |
| 2 | Activity feed | phone | `b6912ef4e7134307b1355ff84a879672` | PASS (no CTA; selected filter chip only) | RA-07, RA-08, RA-09, RA-10, RA-12, RA-13 |
| 3 | Vault set-up | phone | `276f2742b8ba443cbae24ed039c7972a` | PASS. Edit of `aaaf0a9bab504862b776be6e5265f671`, which FAILED (config primary `#022448`, error `#ba1a1a`, secondary `#176b4b`) | VA-02–05 |
| 4 | Vault add entry (sheet) | phone | `6761d5ec64584a63a9575546ae9e6025` | PASS. Edit of `ccfd9c03f5cc443fa8ae0690f10317ff` (background showed an unknown "Bank ••4821 ₹5,55,500") | VA-12, VA-24 (category pick) |
| 5 | Vault transfer (sheet) | phone | `a642adf9524f4a33a5f365cddedf7d27` | PASS | VA-13 |
| 6 | Vault reverse entry (sheet) | phone | `55fa1718839043ce9f2db7e214ea50cc` | PASS (destructive terracotta CTA). Edit of `b25431e8c2f745d7a0931fd36cc829bc` (background tabs read Month/Year/All) | VA-14 |
| 7 | Vault settings | phone | `1bc7bf7af3514e189c80d94f2ba41980` | PASS (no CTA) | VA-18–24 |
| 8 | Lenders list | phone | `3ce9fc242deb4849a750f48f65ec226d` | PASS | VA-11, VA-25 |
| 8t | Lenders list-detail 40/60 (Meena selected) | tablet | `47bdeef63aec496799afdf8fc52fb1a3` | PASS (one filled CTA, "Record interest paid", plus the rail FAB) | VA-25, VA-26, NO-05 (status row) |
| 9 | Lender detail (interest schedule, reminders) | phone | `47c791227f4f40c0a3ec10596464a6f3` | PASS (switch + "Record interest") | VA-26, NO-05, NO-10 (target) |
| 10 | Year summary and returns (XIRR), "How is this calculated?" | phone | `d284362ae187468db5dd416887a9cb15` | PASS | VA-06–10 |
| 11 | Vault statement export | phone | `5a89ea0f3f1446e4a79adc1a5af5a6d6` | PASS | VA-16, VA-17 |
| 12 | App settings `/settings/app` | phone | `762c88418ee34881bf7ea6ef0bb2fecf` | PASS (no filled button) | NO-01–05, SA-03, SA-05, SA-06, SA-09 |
| 13 | Members and invites, owner | phone | `7dc1b75aee9f49cc85e5ffd9c89620a6` | PASS ("Create invite") | TM-07–12 (TM-10/11/12 via the row ⋯ menu) |
| 14 | Change MPIN (step 2 of 3) | phone | `07bced6135814d5593b6fb5c7a825de3` | PASS. Edit of `0e708e85c98c47ea807b17d19d31a040`, which had an unsupported "Forgot current MPIN?" button and copy that did not match `change_mpin_screen.dart` | SA-04, SA-12 |
| 15 | Delete account | phone | `45a30b1a528d494d851fdd2f30a42b97` | PASS (single destructive terracotta CTA) | SA-11 |
| 16 | Legal: privacy policy (Privacy / Terms toggle) | phone | `be11023a99ff40ce957e473ce7e49691` | PASS (no CTA) | SA-07, SA-08, SA-09 |

There are **17 accepted screens (16 phone, 1 tablet)**, and all pass.
- 1 guard failure (`aaaf0a9b…`) and 3 content fixes, each fixed with `edit_screens`, which returned a new ID.

**Missing (2 tablet screens).** Both timed out on generation and again on the single allowed retry. Neither returned an ID.
- **Reports, tablet:** 5/7 split (range + sections | preview + "Collections by week" chart + export bar).
- **Activity, tablet:** list 40 / detail 60 ("Payment recorded" detail with Open loan / Open borrower).

Both prompts are ready to rerun (the shorter, compact prompt style that worked for the Lenders tablet). Until they exist, build them from the phone screens plus `ListDetailLayout`, as ia-redesign §5.8–5.9 describes.

**Collector variant of Members (TM-07).** No separate screen was drawn. Use screen 13 with:
- the "Invite someone" card and the pending-invite Resend / Revoke actions removed;
- no ⋯ menus on member rows;
- the title "Members";
- the role pills and phones kept, plus the caption "Only owners can invite or change members.".

## Notes for implementation (not guard failures)

- **Vault settings "Restore" (screen 7):** the archived account shows a "Restore" button. Restore is not in the inventory (VA-21 archives only), so drop it or treat it as a new function.
- **Lender reminders (screens 8t and 9):** screen 9 shows a per-lender reminder switch, but the app has only the global NO-05 toggle. Build it as a status row that links to App settings, as the tablet already does.
- **Error states not drawn:** RA-06 (Reports "Try again") and the SA-11 offline / "Try again" error states.
- **Add entry (screen 4):** the amount and date fields are 48 tall, not 56.
- **Lenders tablet FAB:** it is 48px, not 56.
- **Members caption (screen 13):** it mentions "SMS to the staff member". This is allowed, because the message is to staff and not to the borrower.
- **Leftover Material roles:** as in Sprint 2, some configs carry unused roles. None is banned, and Flutter takes its colours from `AppColors`.
- **Guard inputs are excerpts:** MCP output cannot be piped to disk, so the guard ran on excerpts of each `download_file` result: the Tailwind colours verbatim, plus the body text and colour-bearing classes. The excerpts are in the session scratchpad.

## Gap fill (Task 6 retry, 2026-12-21)

The two missing tablet screens were generated one at a time with short prompts, mirroring phone screens 1 and 2. The guard method is the same; the extracts are in the scratchpad under `s3c/ex/`. Both first generations came back with the default Material config (`#022448` / `#ba1a1a` / `#176b4b`) and FAILED, so each got a config-only `edit_screens` and only the new ID was accepted.

| # | Screen | Device | Stitch screen ID | Guard | Notes |
|---|---|---|---|---|---|
| 1t | Reports: range and sections (5) / preview, "Collections by week" chart and sticky export bar (7) | tablet | `dd5d03d4d3be41f1a6a494b497dffab6` | PASS (8 dates) | Copy edit of `d9cd37982dff4303a062004fdbb79f0f`, which was the config fix of `216e1d14829744f5b555d1895294f137` (FAILED on the config). The copy edit set the rail subtitle to "Sharma Finance" and the footer to "Anil Sharma · Owner", and changed the note to "Files are made on this device…". The preview figures match the phone screen (₹1,20,000 disbursed, ₹86,400 collected, ₹18,500 overdue across 4 loans). The chart has grey due bars with sage collected bars inside and a single y-axis from ₹0 to ₹40k; the weekly bars add up to ₹86,400. There is one filled button, "Export Excel" (plus the rail FAB). |
| 2t | Activity feed, list 40 / detail 60 ("Payment recorded" selected) | tablet | `14d9bcd715f24e1d947e5feb341c992a` | PASS (3 dates) | Config fix of `896728ff12aa4c078373c9d6bf5d5ffb` (FAILED on the config). The first, longer prompt timed out and the shorter retry worked. The first config edit also timed out, and its retry returned this ID. The detail shows Ravi Kumar · Loan 3 · Cash · Priya Menon · Mon, 21 Dec, 10:42 am, with "Open loan" (outlined) and "Open borrower" (ghost). There is no filled button except the selected "All" chip and the rail FAB. |

Notes for implementation:
- **Chart accessibility (1t):** the chart has no tooltip or semantics summary in the mock. Add both in Flutter, as CLAUDE.md requires for every chart.
- **Activity list (2t):** the mock leaves out the "Yesterday · Sun, 20 Dec" group, the date and person pickers, and the Account and Attachments rows. Take these from phone screen 2 and the inventory (RA-07–13).
- **Selected "All" chip (2t):** it is a navy fill, as on the phone. Use `primarySubtle` in Flutter.

With these two, part B has no missing screens.
