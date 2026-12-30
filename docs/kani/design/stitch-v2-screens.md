# Stitch v2: master screen index

Project `486838724538681405` ("Nordic Ledger v2 — Redesign"), design system asset `760211735611704357` ("Nordic Ledger v2"). This is the single index of the **current accepted** screen IDs. It merges these three files, including their "Gap fill" tables, and keeps only the latest accepted ID wherever a screen was replaced:
- `stitch-v2-sprint2-screens.md`
- `stitch-v2-sprint3-part-a.md`
- `stitch-v2-sprint3-part-b.md`

For guard results and the IDs each screen replaced, see those files. The IA is in `ia-redesign.md`, and the function IDs (GS-, TC-, LO-, …) are in `functionality-inventory.md`.

- **Phone** = MOBILE, 360dp.
- **Tablet** = DESKTOP at 1280px, the expanded (≥ 840dp) layout. No medium (600–839dp) variant was generated.
- **Flutter paths** are relative to `lib/features/`.
- **Rebuild in this run:** "yes" for Today/Dashboard, Loan detail, Record payment, Borrower profile, Vault home and the More hub shell. Every other screen is "later run".

**Totals: 56 screens, 46 phone and 10 tablet** (including 1 from the Sprint 6 owner feedback: the compact Borrower profile). That is 15 from Sprint 2 (10 phone, 5 tablet), 20 from Sprint 3 part A (18 phone, 2 tablet) and 19 from Sprint 3 part B (16 phone, 3 tablet), plus 1 new screen from the Sprint 3 user-feedback fix (the collector Borrower profile). That fix also replaced 3 IDs in place (Borrower profile phone, Borrowers list phone, Borrowers tablet). One screen has no ID: Calendar phone (see Coverage).

**Verified 2026-12-21:** every ID below was checked with `mcp__stitch__get_screen` (`projects/486838724538681405/screens/<id>`), and all 54 resolved; the 4 IDs from the Sprint 3 fix were checked the same way after it. `list_screens` returns only the `DESIGN.md` document for this project, so it cannot be used to check screen IDs.

## Screens

| Area | Screen | Device | Stitch screen ID | Flutter screen file | Rebuild in this run? | Notes |
|---|---|---|---|---|---|---|
| Today | Today, owner | phone | `3689d490a4574b44ab2c188c20334cc4` | `dashboard/presentation/screens/dashboard_screen.dart` | yes | S2 #1. Stitch title "Today — Owner View". |
| Today | Today, collector (no Business overview, no New loan) | phone | `5ea6b74a419c442e8ce0e91cd2e86d9c` | `dashboard/presentation/screens/dashboard_screen.dart` | yes | S2 #2. Owner-only business figures (ia-redesign §9). |
| Today | Today, owner (today 8 / Business overview 4) | tablet | `0c5216d243db49588b29c89c7ee03ee0` | `dashboard/presentation/screens/dashboard_screen.dart` | yes | S2 #3. ia-redesign §7.1 expanded. |
| Loans | Loan detail, upfront | phone | `4e12f4868d534d44836a5f446d499b97` | `contracts/presentation/screens/contract_detail_screen.dart` | yes | S2 #4. Weekly-Monday Loan 3 story. |
| Loans | Loan detail, upfront, timeline side pane | tablet | `b37744d90a0c4be6b2ae9518500d3431` | `contracts/presentation/screens/contract_detail_screen.dart` | yes | S2 #5. |
| Loans | Loan detail, interest loan | phone | `404c2ac0dcc64b7da26920508ef4c77c` | `contracts/presentation/screens/contract_detail_screen.dart` | yes | S2 #6. Loan 7. No Reschedule for interest loans. |
| Payments | Record payment, upfront (bottom sheet) | phone | `c208cd028455447b9de5dce6af46bb8f` | `payments/presentation/screens/record_payment_sheet.dart` | yes | S2 #7. Weekly-Friday story; differs from the Loan detail Monday story. |
| Payments | Record payment, upfront (side sheet, max 560) | tablet | `ee94b3b1a1af423991550d4587b4521f` | `payments/presentation/screens/record_payment_sheet.dart` | yes | S2 #8. |
| Payments | Record payment, interest loan (one-line split that opens) | phone | `914a3f8e06bf43e7aebe93b3adbded45` | `payments/presentation/screens/record_payment_sheet.dart` | yes | S2 #9. |
| Borrowers | Borrower profile — compact (Owner): header card with round Call / WhatsApp icons, phone, Total outstanding beside Active loans + standing pill, and a Reliability row; compact loan card; Closed loans + Ledger as slim rows in one card; extended "New loan" FAB only | phone | `407544ab90f34736975bcd6d29c2fd16` | `borrowers/presentation/widgets/borrower_profile_view.dart` (+ `active_contract_card.dart`, `borrower_loans_tab.dart`) | yes | **S6 owner feedback.** Supersedes the profile parts of `ebc4ca18…` and `7f9210b1…` (header, reliability card, FAB, loan card). Collectors: same header icons, no FAB. |
| Borrowers | Borrower profile, owner (reliability score card; speed-dial FAB open: New loan, Call, WhatsApp) | phone | `ebc4ca18bb5947e6b0fafa281a75ebfc` | `borrowers/presentation/widgets/borrower_profile_view.dart` (hosted by `borrowers/presentation/screens/borrower_profile_screen.dart`) | yes | S3 fix (user feedback). Replaces `5877b58f…` (S2 #10) via `e525d4fa…`. No Call / WhatsApp in the header; New loan left the overflow. |
| Borrowers | Borrower profile, collector (speed-dial FAB open: Call, WhatsApp only) | phone | `7f9210b18c21492eb7022628a72ccdff` | `borrowers/presentation/widgets/borrower_profile_view.dart` | yes | S3 fix, new. Derived from the owner screen; gate with `currentRoleProvider`. |
| Borrowers | Borrowers list-detail 40/60 (score pills in the list; reliability card + pane-anchored FAB in the detail) | tablet | `9ebe2008b66941f283de1c9f8d0fbef3` | `borrowers/presentation/screens/borrowers_screen.dart` (`borrower_list_pane.dart` + `borrower_profile_view.dart`) | later run | S3 fix. Replaces `4ebbd13f…` (S2 #11) via `af136e66…`. The FAB is drawn closed at the bottom-right of the detail pane; the rail New-loan FAB stays. The detail pane is `borrower_profile_view.dart`, rebuilt in this run; the list pane is later. |
| Borrowers | Borrowers list, owner (small reliability score pill per row) | phone | `6e4ecba9ccb44aa487fafa07fe11c459` | `borrowers/presentation/screens/borrowers_screen.dart` | later run | S3 fix. Replaces `d7d60aee…` (3A #7) via `3688c235…`. |
| Borrowers | Borrower form: add/edit, other phones, contact picker, location | phone (bottom sheet) | `749e124103ac4e56917d276e5440e9ec` | `borrowers/presentation/widgets/borrower_form.dart` | later run | 3A #8. The same sheet is titled "Edit borrower" for BO-09. |
| Vault | Vault home | phone | `0e158ef9a217405082d96c418697de45` | `vault/presentation/screens/vault_home_screen.dart` | yes | S2 #12. The Year card reconciles to ₹6,80,000. |
| Vault | Vault home (4 / 8 grid) | tablet | `91b9cd02f57f445087461426cfa0fdcf` | `vault/presentation/screens/vault_home_screen.dart` | yes | S2 #13. |
| Vault | Year summary and returns (XIRR), "How is this calculated?" | phone | `d284362ae187468db5dd416887a9cb15` | `vault/presentation/widgets/vault_year_card.dart` + `vault_xirr_panel.dart` (hosted by `vault_home_screen.dart`) | yes (as the Vault home Year / Returns tabs) | 3B #10. Stitch title "Vault home — Returns". XIRR runs in `compute` with a loading state. |
| Vault | Vault set-up | phone | `276f2742b8ba443cbae24ed039c7972a` | `vault/presentation/screens/vault_set_up_screen.dart` | later run | 3B #3. Max 10 banks. |
| Vault | Vault add entry (sheet) | phone | `6761d5ec64584a63a9575546ae9e6025` | `vault/presentation/widgets/vault_entry_sheet.dart` | later run | 3B #4. Amount and date fields are drawn 48 tall; build them 56. |
| Vault | Vault transfer (sheet) | phone | `a642adf9524f4a33a5f365cddedf7d27` | `vault/presentation/widgets/vault_transfer_sheet.dart` | later run | 3B #5. |
| Vault | Vault reverse entry (sheet) | phone | `55fa1718839043ce9f2db7e214ea50cc` | `vault/presentation/widgets/vault_reversal_sheet.dart` | later run | 3B #6. Destructive terracotta CTA. |
| Vault | Vault settings | phone | `1bc7bf7af3514e189c80d94f2ba41980` | `vault/presentation/screens/vault_settings_screen.dart` | later run | 3B #7. Do not build the "Restore" button (see Build notes). |
| Vault | Vault statement export | phone | `5a89ea0f3f1446e4a79adc1a5af5a6d6` | `vault/presentation/widgets/vault_export_bar.dart` (on `vault_home_screen.dart`) | later run | 3B #11. In the redesign it moves into the Vault overflow. |
| Vault | Lenders list | phone | `3ce9fc242deb4849a750f48f65ec226d` | `vault/presentation/screens/lenders_screen.dart` | later run | 3B #8. |
| Vault | Lenders list-detail 40/60 (Meena selected) | tablet | `47bdeef63aec496799afdf8fc52fb1a3` | `vault/presentation/screens/lenders_screen.dart` (+ `lender_detail_view.dart`) | later run | 3B #8t. The FAB is drawn at 48; build it 56. |
| Vault | Lender detail (interest schedule, reminders) | phone | `47c791227f4f40c0a3ec10596464a6f3` | `vault/presentation/widgets/lender_detail_view.dart` (hosted by `lenders_screen.dart`) | later run | 3B #9. Do not build the per-lender reminder switch (see Build notes). |
| More | More hub, owner (profile card + sync row; Business = Vault, Reports, Activity) | phone | `bf487b74cb2b473eafb1cd5d26c8fe52` | new: `more_hub_screen.dart` (a destination of the `dashboard/presentation/screens/home_screen.dart` shell) | yes (the More hub shell) | S2 #14. |
| More | More hub, collector (no Business; Members read-only + Switch company) | phone | `af99bad5c7db4182baa105b4440518d4` | new: `more_hub_screen.dart` | yes (the More hub shell) | S2 #15. |
| More | App settings `/settings/app` | phone | `762c88418ee34881bf7ea6ef0bb2fecf` | `settings/presentation/screens/settings_screen.dart` (moves to `/settings/app`) | later run | 3B #12. Security, Notifications, Sync and About only. |
| More | Members and invites, owner | phone | `7dc1b75aee9f49cc85e5ffd9c89620a6` | `company/presentation/members_screen.dart` | later run | 3B #13. The collector variant is drawn from this screen (see Build notes). |
| More | Change MPIN (step 2 of 3) | phone | `07bced6135814d5593b6fb5c7a825de3` | `settings/presentation/screens/change_mpin_screen.dart` | later run | 3B #14. |
| More | Delete account | phone | `45a30b1a528d494d851fdd2f30a42b97` | `settings/presentation/screens/delete_account_screen.dart` | later run | 3B #15. Single destructive CTA. |
| More | Legal: privacy policy (Privacy / Terms toggle) | phone | `be11023a99ff40ce957e473ce7e49691` | `settings/presentation/screens/legal_screen.dart` | later run | 3B #16. |
| Reports & activity | Reports (range, sections, preview, export) | phone | `80f70e1a11f14248ac971cd3e7bfbd66` | `reports/presentation/screens/reports_screen.dart` | later run | 3B #1. |
| Reports & activity | Reports: range and sections (5) / preview, chart and export bar (7) | tablet | `dd5d03d4d3be41f1a6a494b497dffab6` | `reports/presentation/screens/reports_screen.dart` | later run | 3B gap fill 1t. The chart needs a tooltip and semantics summary. |
| Reports & activity | Activity feed | phone | `b6912ef4e7134307b1355ff84a879672` | `activity/presentation/screens/activity_screen.dart` | later run | 3B #2. |
| Reports & activity | Activity feed, list 40 / detail 60 ("Payment recorded" selected) | tablet | `14d9bcd715f24e1d947e5feb341c992a` | `activity/presentation/screens/activity_screen.dart` (+ `activity_detail_pane.dart`) | later run | 3B gap fill 2t. Take the missing groups and pickers from the phone screen. |
| Sign-in & set-up | Splash | phone | `11aa92af35ff48aeb64a7dd73bd503c7` | `splash/presentation/splash_screen.dart` | later run | 3A #1. Not in `presentation/screens/`. |
| Sign-in & set-up | Sign-in (Google) | phone | `11c905048c17419db173cd4aa1d79d45` | `auth/presentation/screens/sign_in_screen.dart` | later run | 3A #2. |
| Sign-in & set-up | MPIN set-up, confirm step (Step 1 of 2) | phone | `06e27dcfb2224c8a9d5fd6db491679e4` | `auth/presentation/screens/mpin_setup_screen.dart` | later run | 3A #3a. |
| Sign-in & set-up | MPIN set-up, fingerprint step (Step 2 of 2) | phone | `e5ac38ea70a7430db6b6b8262b18a107` | `auth/presentation/screens/mpin_setup_screen.dart` | later run | 3A #3b. |
| Sign-in & set-up | MPIN unlock | phone | `b3207dc21f26405aa428e5ce129c5609` | `auth/presentation/screens/mpin_unlock_screen.dart` | later run | 3A #4. "Forgot MPIN?" is 48dp. |
| Sign-in & set-up | Register company | phone | `d12119b62cc04669b88e81690f9a3bd2` | `onboarding/presentation/screens/register_company_screen.dart` | later run | 3A #5. |
| Sign-in & set-up | Join company with invite code | phone | `92c7504b0d7447feb5ade1394e38b0d5` | `onboarding/presentation/screens/join_company_screen.dart` | later run | 3A #6. The GS-12 deep link prefills this screen. |
| Loans | Create loan, upfront: reliability gauge, tenure | phone | `969dae700ae84750863bfb835cd61f2d` | `contracts/presentation/screens/create_contract_screen.dart` | later run | 3A #9a. Build LO-08 / LO-09 from the inventory (see Build notes). |
| Loans | Create loan, interest per period: reducing balance, preview rows | phone | `eeb19b408563450ca820b42115ff46e7` | `contracts/presentation/screens/create_contract_screen.dart` | later run | 3A #9b. |
| Loans | Onboard an existing loan | phone | `cac237ffd9fa4cd98b912de19cad5d76` | `contracts/presentation/screens/onboard_contract_screen.dart` | later run | 3A #10. |
| Loans | Rollover | phone | `2ad6476fbf774123b34b4ebdcfa78192` | `rollover/presentation/screens/rollover_screen.dart` | later run | 3A #13. On expanded it opens as a dialog or side sheet (max 560); no tablet mock. |
| Loans | Loan timeline (Ravi Kumar, Loan 3) | phone | `05025e24e29f4421a251c9025b04beae` | `timeline/presentation/screens/contract_timeline_screen.dart` (+ `loan_timeline_view.dart`) | later run | 3A gap fill G1. |
| Loans | Add loan · page 1: New or existing? | phone | `2aa3dab382d548b68945e9e848dd2be5` | `contracts/presentation/screens/create_contract_screen.dart + onboard_contract_screen.dart (loan_type_choice.dart)` | built (step flow, 2026-12-30) | One Add loan entry (2026-12-30). Switching asks first when values were typed. |
| Loans | New loan · Upfront or interest? | phone | `8f3c18919a4347a2bb2a277c0d2291cf` | `contracts/presentation/screens/create_contract_screen.dart (contract_kind_choice.dart)` | built (step flow, 2026-12-30) | Replaces the segmented toggle; drafts of both kinds are kept. |
| Loans | New loan · Amount (upfront) | phone | `e48a59fb516846fe9d145020031d343f` | `contracts/presentation/screens/create_contract_screen.dart` | built (step flow, 2026-12-30) | With "Paid out from" (Vault owners) and the outflow line. |
| Loans | New loan · Principal & rate (interest) | phone | `167cf2ddfcaf4aefa9a62df3bc3a48a6` | `contracts/presentation/screens/create_contract_screen.dart` | built (step flow, 2026-12-30) | The principal is shared with the upfront page. |
| Loans | New loan · Schedule | phone | `64773d52841e42f38633204fd9ce3f75` | `contracts/presentation/screens/create_contract_screen.dart` | built (step flow, 2026-12-30) | Built with "Loan start date" (back to today − 30 days) and the number of installments. |
| Loans | New loan · Details (optional) | phone | `cb7e8b4b7f4948409360200014356b59` | `contracts/presentation/screens/create_contract_screen.dart` | built (step flow, 2026-12-30) | Skip replaces Next while empty. |
| Loans | New loan · Review | phone | `45a45343e0cb40bbaeb2493c4c6935c1` | `contracts/presentation/screens/create_contract_screen.dart (loan_review_card.dart)` | built (step flow, 2026-12-30) | Edit returns to Review; Save jumps to the first page with an error. |
| Loans | Existing loan · Collected so far | phone | `4599e0542ab64f8087bcb25a8f24c191` | `contracts/presentation/screens/onboard_contract_screen.dart` | built (step flow, 2026-12-30) | Expanded: the As of today preview stays beside the form (that page is skipped). Schedule page has the number of installments. |
| Loans | Rollover · New terms | phone | `c7430a86e88d4abfbf8cf4626f10b08e` | `rollover/presentation/screens/rollover_screen.dart` | built (step flow, 2026-12-30) | Pages: old loan closes / amount / schedule / review, at the dialog width (560). |
| Loans | Loan timeline (refresh) | phone | `c0691b4d0124483cb08b3ee4812ead86` | `timeline/presentation/widgets/loan_timeline_view.dart (+ timeline_entry_tile.dart, timeline_month_header.dart)` | built (step flow, 2026-12-30) | Month cards on a rail of status dots; Bal ₹… on balance rows; the kind icon stays beside the label. |
| Payments | Combined payment (split across loans) | phone (bottom sheet) | `e6213ebd42a34ade936258a587362273` | `payments/presentation/screens/combined_payment_sheet.dart` | later run | 3A #11. |
| Payments | Promise to pay sheet | phone (bottom sheet) | `6ad607fa3776467db0bba34927e91d52` | `promises/presentation/widgets/promise_sheet.dart` | later run | 3A #12. One sheet for all entry points. |
| Payments | Attachment viewer, with the ⋮ menu open | phone | `0de9d4a8527a4ef9b96e2aa331f7f063` | `attachments/presentation/screens/attachment_viewer_screen.dart` | later run | 3A #17. Only the "Uploaded" state is drawn. |
| Calendar & overdue | Calendar list-detail (grid 5 / agenda 7) | tablet | `8fb4083b4684473aad00806a5263a290` | `calendar/presentation/screens/calendar_screen.dart` | later run | 3A gap fill G3. A failed mobile-conversion edit briefly made `get_screen` report `deviceType` MOBILE; it reports DESKTOP (width 2560) again. |
| Calendar & overdue | Overdue tracker, with the "Promised · 2" group | phone | `831812407c0349aebca9b5eb51e5a88f` | `overdue/presentation/screens/overdue_screen.dart` | later run | 3A gap fill G4. The Record button and icon buttons are drawn under 48dp. |
| Calendar & overdue | Overdue list-detail (Govind Rao selected) | tablet | `7727a872933742bbb17e618c3282792e` | `overdue/presentation/screens/overdue_screen.dart` (+ `overdue_detail_pane.dart`) | later run | 3A gap fill G5. |

## Coverage

These are the 30 files in `lib/features/*/presentation/screens/`, plus `company/presentation/members_screen.dart`.

| # | Flutter screen file | v2 screen(s) | Status |
|---|---|---|---|
| 1 | `activity/presentation/screens/activity_screen.dart` | Activity feed (phone), Activity list-detail (tablet) | covered |
| 2 | `attachments/presentation/screens/attachment_viewer_screen.dart` | Attachment viewer (phone) | covered (the AT-09 Retry state is not drawn) |
| 3 | `auth/presentation/screens/mpin_setup_screen.dart` | MPIN set-up confirm + fingerprint (phone) | covered |
| 4 | `auth/presentation/screens/mpin_unlock_screen.dart` | MPIN unlock (phone) | covered |
| 5 | `auth/presentation/screens/sign_in_screen.dart` | Sign-in (phone) | covered |
| 6 | `borrowers/presentation/screens/borrower_profile_screen.dart` | Borrower profile owner + collector (phone), the detail pane of Borrowers list-detail (tablet), Borrower form sheet | covered |
| 7 | `borrowers/presentation/screens/borrowers_screen.dart` | Borrowers list (phone), Borrowers list-detail (tablet) | covered |
| 8 | `calendar/presentation/screens/calendar_screen.dart` | Calendar list-detail (tablet) | **phone gap**: no Stitch screen. Build it from the Calendar tablet left pane (Monday-first grid, dots plus legend, Month / List, "Overdue tracker" link), with the agenda below it and the Today · Calendar · Borrowers · More bar. |
| 9 | `contracts/presentation/screens/contract_detail_screen.dart` | Loan detail upfront (phone, tablet), Loan detail interest (phone) | covered |
| 10 | `contracts/presentation/screens/contract_placeholder_screen.dart` | none | no design: dead code (inventory §4.8). Recommend deleting it in the build run. |
| 11 | `contracts/presentation/screens/create_contract_screen.dart` | Create loan upfront + interest (phone) | covered |
| 12 | `contracts/presentation/screens/onboard_contract_screen.dart` | Onboard an existing loan (phone) | covered |
| 13 | `dashboard/presentation/screens/dashboard_screen.dart` | Today owner (phone, tablet), Today collector (phone) | covered |
| 14 | `dashboard/presentation/screens/home_screen.dart` (shell) | The bar and rail in every Today / tablet screen, plus the More hubs (owner, collector) | covered |
| 15 | `onboarding/presentation/screens/join_company_screen.dart` | Join company (phone) | covered |
| 16 | `onboarding/presentation/screens/register_company_screen.dart` | Register company (phone) | covered |
| 17 | `overdue/presentation/screens/overdue_screen.dart` | Overdue tracker (phone), Overdue list-detail (tablet) | covered |
| 18 | `payments/presentation/screens/combined_payment_sheet.dart` | Combined payment (phone) | covered |
| 19 | `payments/presentation/screens/record_payment_sheet.dart` | Record payment upfront (phone, tablet side sheet), interest (phone) | covered |
| 20 | `reports/presentation/screens/reports_screen.dart` | Reports (phone, tablet) | covered |
| 21 | `rollover/presentation/screens/rollover_screen.dart` | Rollover (phone) | covered |
| 22 | `settings/presentation/screens/change_mpin_screen.dart` | Change MPIN (phone) | covered |
| 23 | `settings/presentation/screens/delete_account_screen.dart` | Delete account (phone) | covered (the offline / "Try again" error states are not drawn) |
| 24 | `settings/presentation/screens/legal_screen.dart` | Legal (phone) | covered |
| 25 | `settings/presentation/screens/settings_screen.dart` | App settings `/settings/app` (phone). The old Vault, Reports and Company groups move to the More hub. | covered |
| 26 | `timeline/presentation/screens/contract_timeline_screen.dart` | Loan timeline (phone) | covered |
| 27 | `vault/presentation/screens/lenders_screen.dart` | Lenders list (phone), Lender detail (phone), Lenders list-detail (tablet) | covered |
| 28 | `vault/presentation/screens/vault_home_screen.dart` | Vault home (phone, tablet), Year summary and returns (phone), Statement export (phone), plus the Add entry / Transfer / Reverse sheets | covered |
| 29 | `vault/presentation/screens/vault_set_up_screen.dart` | Vault set-up (phone) | covered |
| 30 | `vault/presentation/screens/vault_settings_screen.dart` | Vault settings (phone) | covered |
| 31 | `company/presentation/members_screen.dart` | Members and invites, owner (phone) | covered (the collector variant is derived; see Build notes) |

Screens outside these files are also covered:
- the new More hub;
- the Splash (`splash/presentation/splash_screen.dart`);
- the sheets: Borrower form, Promise, Vault entry, Transfer and Reverse.

**Phone coverage:** 29 of the 30 designed files have a phone screen. The gap is Calendar phone; `contract_placeholder_screen.dart` is excluded as dead code. **Final review (26 Dec 2026): the owner deferred the Calendar phone screen to a later run (C2 known gap).**

**Tablet coverage required by C2:**

| Screen | Tablet ID | Status |
|---|---|---|
| Dashboard (Today) | `0c5216d243db49588b29c89c7ee03ee0` | covered |
| Borrowers | `9ebe2008b66941f283de1c9f8d0fbef3` | covered |
| Loan detail | `b37744d90a0c4be6b2ae9518500d3431` | covered |
| Calendar | `8fb4083b4684473aad00806a5263a290` | covered |
| Overdue | `7727a872933742bbb17e618c3282792e` | covered |
| Vault home | `91b9cd02f57f445087461426cfa0fdcf` | covered |
| Lenders | `47bdeef63aec496799afdf8fc52fb1a3` | covered |
| Reports | `dd5d03d4d3be41f1a6a494b497dffab6` | covered |
| Activity | `14d9bcd715f24e1d947e5feb341c992a` | covered |

All 9 required tablet screens are covered. The 10th tablet screen is the Record payment side sheet.

## Build notes carried from design

These are notes for the build, not guard failures. Flutter takes every value from `AppColors` / `AppSpacing` / `AppRadii` / `AppTextStyles`, never from the Stitch Tailwind configs.

- **One navy fill per screen.**
  - Selected segments and chips use `primarySubtle` (`#EDF2F7`), not a navy fill.
  - This applies to Create loan and Onboard ("New loan", "Upfront"), the Reports and Activity filter chips (including the Activity tablet "All" chip), and Calendar's Month / List.
  - The only navy fill is the screen's primary button (plus the rail FAB on expanded).
- **Touch targets ≥ 48dp.** Several mocks draw controls smaller than this. Build them all at 48dp:
  - the footer links on Register and Join;
  - "View details" in Create loan;
  - the location "Try again" / "Clear" buttons;
  - the Overdue phone Record button (drawn 40) and the Call / WhatsApp / Promise icon buttons (drawn 36).
- **Inputs are 56 tall.** The Vault Add entry sheet draws the amount and date fields 48 tall. The Lenders tablet FAB is drawn at 48; build it 56.
- **Not in the inventory, so do not build these without approval:**
  - the Vault settings "Restore" button on archived accounts (VA-21 archives only);
  - the per-lender reminder switch on Lender detail. The app has only the global NO-05 toggle, so build a status row that links to App settings, as the Lenders tablet does.
- **Error and retry states that are not drawn:**
  - RA-06, the Reports "Try again";
  - the SA-11 Delete account offline / "Try again" states;
  - the AT-09 attachment "Retry" state (amber pill + Retry).

  Build them from the inventory, using the existing patterns.
- **Charts.** The Reports tablet "Collections by week" chart, like every other chart, needs a tooltip on tap and a semantics summary, as CLAUDE.md requires. The mocks draw neither. Due bars are neutral `#E5E7EB` with the sage collected bar inside; there is a single y-axis.
- **Create loan, step 5 "Account & notes".** The upfront mock's hidden markup mislabels the payout account as "Cash · Shop stock" and has no purpose chips. Build LO-08 / LO-09 from the inventory.
- **Activity tablet.** The mock leaves out the "Yesterday · Sun, 20 Dec" group, the date and person pickers, and the Account and Attachments rows. Take these from the Activity phone screen and RA-07–13.
- **Collector Members (TM-07).** No separate screen was drawn. Use the owner screen with these changes:
  - no "Invite someone" card;
  - no Resend / Revoke actions;
  - no ⋯ menus on member rows;
  - the title "Members";
  - the role pills and phones kept, plus the caption "Only owners can invite or change members."
- **Calendar day dots** are illustrative in the mock (Mon 7 Dec shows collected although Govind Rao missed it). In the build they come from the projection.
- **The figures are illustrative across screens.**
  - Loan detail tells a weekly-Monday Loan 3 story, and Record payment tells a weekly-Friday one.
  - Today and Borrowers show Ravi's Loan 3 as "Overdue · 3 days".
  - Every figure in the build comes from the domain projections, not from the mocks.
- **Borrower profile speed-dial FAB (S3 fix).**
  - Navy `primary`, 56dp, at the bottom-right above the sticky PrimaryActionBar (on expanded: the bottom-right of the detail pane). Mini-actions are 48dp, each with an icon and a text label; the scrim never covers the PrimaryActionBar.
  - Owner: New loan, Call, WhatsApp. Collector: Call, WhatsApp. Call and WhatsApp open `borrower_number_picker.dart` when there are other phones. Give the scroll content bottom padding so the last row is never hidden.
  - The mocks draw the mini-action buttons white with a 1px border and the labels as small white chips; keep that (only the main FAB is navy). The phone mock also keeps a ⋮ next to Record payment as well as in the app bar: build one overflow only (the app bar ⋮).
  - The tablet mock dropped Loan 5's "On track" pill in the last edit; build it from the projection like Loan 3's.
- **Reliability score card (S3 fix).** Score /100, band pill (icon + label), the caption "Advisory, based on this company's payments", the last 5 outcomes as labelled chips, and "How is this calculated?" → `reliability_explainer.dart`. The list rows carry only the small score pill (with an `aria-label` / semantics label "Reliability score 72"). The Borrowers phone mock's chip-click script still toggles a navy fill; the selected chip is `primarySubtle`.
- **The Members caption mentions SMS.** This is allowed, because the message goes to staff, not to a borrower. Per-installment reminders stay local notifications to the app user.

## Known Stitch tooling limits

- **Material roles are derived from the seed.** Stitch normalises every design system into Material colour roles, so configs carry unused roles such as `secondary`, `tertiary #3b1c00` and `on-primary-container #8aa4cf`. No status or action uses them.
- **First generations come back with the default config.** Even when the prompt asks for pinned colours, the first generation carries the default Material config: primary `#022448`, error `#ba1a1a`, secondary `#176b4b`.
  - Each such screen needs a **config-only** `edit_screens` ("replace all keys in colors with exactly …"), and only the returned new ID is accepted.
  - An edit that combines content fixes with the config change keeps the old config, so send config and content fixes as separate edits.
- **Long prompts time out.** Dense prompts of more than about 150 words timed out, often twice. Short prompts, sent one screen at a time and never in parallel, succeeded.
  - Calendar phone failed four times, including a 60-word prompt and an edit converting the tablet screen to mobile.
  - A timed-out job returns no ID, and `list_screens` returns only `DESIGN.md`, so a job that finished on the server cannot be found.
- **The editing edge cases above change some IDs and device types.**
  - Every `edit_screens` returns a new ID; the old one stays in the project but is superseded.
  - A device-conversion edit can change a screen's reported `deviceType` without changing its layout (Calendar tablet briefly reported MOBILE at width 2560, then DESKTOP again).
- **The guard checks ran on extracts.** MCP output cannot be piped to disk, so the guard checks ran on extracts of `download_file` output, not on the full HTML.

## Guard-check exemption (owner decision, final review 26 Dec 2026)

- **Borrower profile, compact (Owner)** (the Sprint 6 owner-feedback screen `407544ab…`) is **exempt from the guard check**.
- The owner authorised it as the density reference. It still shows 3 filled navy buttons: the in-card "Record ₹7,000", the New loan FAB and the sticky Record payment. It also keeps Stitch's default colour config (`#022448` / `#ba1a1a`).
- The built app follows the one-primary-action rule (C3) and the Nordic Ledger tokens, not this mock. Do not copy those three filled buttons or its colours.
