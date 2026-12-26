# Stitch v2: Sprint 3 screens, part A (Task 6A)

Project `486838724538681405` ("Nordic Ledger v2 — Redesign"). Every screen uses design system `assets/760211735611704357`. Generated 2026-12-21. Phone = MOBILE (360dp). Tablet = DESKTOP at 1280px, which is the expanded layout.

**How the guard check worked.** I fetched each screen's HTML through `download_file` (Stitch MCP) only, then ran `guard.js` in node. The script lives in the scratchpad, `s3a/scripts/`. It checks:
- banned copy;
- `#DC2626 | #ba1a1a | #022448 | #176b4b` in the markup, plus the configured `primary` (must be `#1E3A5F`) and `error` (must be `#C2410C`);
- that `#1E3A5F` is present;
- every "Ddd, D Mon" weekday against the 2026/27 calendar;
- no zero-padded days;
- `₹` with no space and Indian grouping;
- no `uppercase` CSS and no Tailwind `red-*` classes.

The node script did not read the full HTML. It read an extract of each file: the config colour roles, the visible text, input values, and any inline hex or SVG strokes. Writing every full file to disk would have cost too much.

I checked these by hand:
- one filled primary button per screen, not counting segmented or selected chips;
- every status shown as a colour plus a label or icon;
- the figures within each screen agree with each other.

## Accepted screens

| # | Screen | Device | Stitch screen ID | Guard | Functions covered (inventory IDs) |
|---|---|---|---|---|---|
| 1 | Splash | phone | `11aa92af35ff48aeb64a7dd73bd503c7` | PASS | GS-16 |
| 2 | Sign-in (Google) | phone | `11c905048c17419db173cd4aa1d79d45` | PASS | GS-01, GS-02 |
| 3a | MPIN set-up, confirm step (Step 1 of 2) | phone | `06e27dcfb2224c8a9d5fd6db491679e4` | PASS | GS-03 |
| 3b | MPIN set-up, fingerprint step (Step 2 of 2) | phone | `e5ac38ea70a7430db6b6b8262b18a107` | PASS | GS-04 |
| 4 | MPIN unlock | phone | `b3207dc21f26405aa428e5ce129c5609` | PASS. This is an `edit_screens` of `1903ce82cc5b41528477d3e9ecae4fd3`, which FAILED: its config had primary `#022448`, error `#ba1a1a` and secondary `#176b4b`, and the error line used `text-tertiary`. The edit also made "Forgot MPIN?" 48dp. | GS-05, GS-06, GS-07 |
| 5 | Register company | phone | `d12119b62cc04669b88e81690f9a3bd2` | PASS (first attempt timed out) | GS-08, GS-09, GS-14, GS-15 |
| 6 | Join company with invite code | phone | `92c7504b0d7447feb5ade1394e38b0d5` | PASS | GS-10, GS-11, GS-13, GS-14, GS-15 (GS-12, the deep link, prefills the same screen) |
| 7 | Borrowers list (owner) | phone | `d7d60aeecb044da48d69b951dd7bbcad` | PASS (first attempt timed out) | BO-01, BO-02, BO-03, BO-04, BO-05 |
| 8 | Borrower form: add/edit, other phones, contact picker, location | phone (bottom sheet) | `749e124103ac4e56917d276e5440e9ec` | PASS | BO-06, BO-07, BO-08 (BO-09 reuses the same sheet titled "Edit borrower") |
| 9a | Create loan, upfront: reliability gauge, tenure | phone | `969dae700ae84750863bfb835cd61f2d` | PASS | LO-02, LO-03, LO-04, LO-05, LO-06, LO-08 and LO-09 (collapsed "Account & notes"), LO-10, BO-21 |
| 9b | Create loan, interest per period: reducing balance, preview rows | phone | `eeb19b408563450ca820b42115ff46e7` | PASS (first attempt timed out) | LO-02, LO-03, LO-04, LO-06, LO-07, LO-08 and LO-09 (collapsed), LO-10, BO-21 |
| 10 | Onboard an existing loan | phone | `cac237ffd9fa4cd98b912de19cad5d76` | PASS | LO-11, LO-12, LO-02 |
| 11 | Combined payment (split across loans) | phone (bottom sheet) | `e6213ebd42a34ade936258a587362273` | PASS | PA-14, PA-15, PA-12, PA-19; PA-06 to PA-09 and AT-03 sit in the collapsed "More options" |
| 12 | Promise to pay sheet | phone (bottom sheet) | `6ad607fa3776467db0bba34927e91d52` | PASS | PR-01 to PR-04 (one sheet for all entry points) |
| 13 | Rollover | phone | `2ad6476fbf774123b34b4ebdcfa78192` | PASS | LO-28, LO-29 (the link note), LO-08 (Paid out from) |
| 17 | Attachment viewer, with the ⋮ menu open | phone | `0de9d4a8527a4ef9b96e2aa331f7f063` | PASS | AT-06, AT-07, AT-08 |

There are 16 accepted screens, all phone. Every one passes the guard: no banned copy, no banned hex in the markup, `primary #1E3A5F` and `error #C2410C` in every config, and every weekday correct. That last check covered 2 to 10 dates per screen, for example "Mon, 15 Mar 2027", "Mon, 1 Nov 2027" and "Thu, 1 Apr".

## Missing: generation timed out twice (first attempt plus the single retry)

| Screen | Device | Notes for the retry |
|---|---|---|
| Borrowers list-detail 40/60 | tablet | 2 timeouts. Sprint 2's `4ebbd13f47074b049992e3daaaecb3d5` already covers this layout and can stand in. |
| Loan timeline | phone | 2 timeouts |
| Calendar | phone | 2 timeouts |
| Calendar list-detail | tablet | 2 timeouts |
| Overdue tracker, with a separate Promised group | phone | 2 timeouts |
| Overdue list-detail | tablet | 2 timeouts |

These were not quota errors. A short prompt (the Attachment viewer) succeeded between the timeouts, so the long, dense prompts are probably what timed out. Generating them one at a time, with shorter prompts and the same figures, is likely to work. The prompts, with all their figures, are in this run's transcript.

The figures for each prompt:
- **Overdue:** ₹42,000 across 7 loans. Critical: 4 loans, ₹31,500. Recent: 3 loans, ₹10,500. Promised (not counted in the overdue total): 2 loans, ₹3,000.
- **Govind Rao:** ₹6,000 every Monday, missed Mon, 7 Dec and Mon, 14 Dec, balance ₹48,000.
- **Calendar:** 12 due on Mon, 21 Dec, ₹18,400 in total.

A timed-out job may still have finished on the server. `list_screens` only returns the DESIGN.md document, so I could not check.

## Story and consistency notes

- **Ravi Kumar** has two loans: Loan 3 (balance ₹24,500) and Loan 5 (balance ₹13,500), ₹38,000 in total.
  - Loan 3 is upfront, ₹2,000 every Monday. ₹500 has been overdue since Mon, 14 Dec, and ₹2,000 is due today. This matches the Sprint 2 Loan detail screens.
  - Loan 5 is ₹800 every Thursday, with the next due on Thu, 24 Dec.
  - Combined payment, Promise and Rollover all use these figures:
    - Combined payment: ₹3,300 split as ₹2,500 + ₹800. Afterwards, Loan 3 has ₹22,000 left, next due Mon, 28 Dec, and Loan 5 has ₹12,700 left, next due Thu, 31 Dec.
    - Rollover: ₹60,000 − ₹24,500 carried − ₹7,500 interest = ₹28,000 cash to the borrower, repaid as ₹3,000 × 20 Mondays from Mon, 28 Dec to Mon, 10 May 2027.
- **Create loan, upfront:** ₹50,000 − ₹5,000 = ₹45,000 paid out, repaid as ₹2,500 × 20 Mondays, ending Mon, 10 May 2027.
- **Create loan, interest:** 2% per month on the reducing principal: ₹2,000 / ₹1,800 / ₹1,600 interest plus ₹10,000 principal on 1 Feb, 1 Mar and 1 Apr, with the last payment on Mon, 1 Nov 2027.
- **Onboard:** 7 × ₹1,500 = ₹10,500 received, ₹19,500 balance, ₹30,000 total.
- **SMS:** I left SMS out of every prompt, because it is on the banned list. Receipt sharing (PA-13) is not one of these screens.

## Notes for implementation (not guard failures)

- **Tailwind configs.** Stitch now writes pinned configs on most screens (primary `#1E3A5F`, error `#C2410C`, secondary `#2E7D5B`). Only the first MPIN unlock came back with the old Material roles. Flutter still takes its values from `AppColors`.
- **Segmented controls.** Create loan and Onboard draw their selected segment ("New loan", "Upfront") as a navy fill, beside the one filled primary button in the sticky bar. I treated these as selected tabs, not as primary buttons, as Sprint 2 did for filter chips. In Flutter they should use `primarySubtle` for the selected segment, so that only one navy fill remains.
- **Create loan, step 5 "Account & notes".** On the upfront screen, the hidden content mislabels the payout account as "Cash · Shop stock", and it has no purpose chips. Build LO-08 and LO-09 from the inventory, not from that hidden markup.
- **Small touch targets.** The footer links on Register and Join, the "View details" link in Create loan, and the location "Try again" / "Clear" buttons are under 48dp. Make them 48dp in Flutter.
- **Attachment viewer.** It shows the "Uploaded" state only. The AT-09 "Retry" state (amber pill + Retry) is not drawn.

## Gap fill (Task 6 retry, 2026-12-21)

The timed-out screens were generated again one at a time, with short prompts (about 150 words of layout plus the compact guard line). Each HTML file was fetched through `download_file` (Stitch MCP) only. The same `guard.js` ran on an extract of each file (the config colours verbatim, the visible text, and the colour-bearing classes); the extracts are in the scratchpad under `s3c/ex/`.

Every generation in this run came back with the design system's default Material config (primary `#022448`, error `#ba1a1a`, secondary `#176b4b`), even when the prompt asked for pinned colours. None of those roles was used in the markup, but the guard fails on the config, so each screen got a config-only `edit_screens` ("replace all keys in colors with exactly …"). Only the new ID was accepted. An edit that combined content fixes with the config change kept the old config (Calendar tablet), so config and content fixes are now sent as separate edits.

| # | Screen | Device | Stitch screen ID | Guard | Notes |
|---|---|---|---|---|---|
| G1 | Loan timeline (Ravi Kumar, Loan 3) | phone | `05025e24e29f4421a251c9025b04beae` | PASS (5 dates) | This is an edit of `8571200122d0484eaed36d21ab58aa9a`, which was itself an edit of `fc5508f757f944b18783d6ccbb83c396`. Both earlier screens FAILED on the config. The chart was also fixed so the story adds up: it starts at ₹36,000 on Mon, 2 Nov, falls ₹2,000 each Monday to ₹26,000 on Mon, 7 Dec, falls ₹1,500 on Mon, 14 Dec to ₹24,500, then stays flat to today. The first entry reads "Loan started · ₹36,000 to repay". The pills show ₹500 overdue since Mon, 14 Dec and ₹2,000 due today. "Record payment" is the only primary. |
| G2 | Calendar | phone | — | MISSING | Timed out twice: the first short prompt and the shorter retry, which was layout only. Build it from G3's left pane (Monday-first grid, dots plus legend, Month / List, "Overdue tracker" link) with the agenda below it, and the Today · Calendar · Borrowers · More bar. |
| G3 | Calendar list-detail (grid 5 / agenda 7) | tablet | `8fb4083b4684473aad00806a5263a290` | PASS | Edit of `1f6c5b84dd0e4d279531cf0aa41b99f8`, which was a content edit of `674ecafc062d4b18830dc987de088b45`. Both earlier screens FAILED on the config. The content edit gave the Month segment the `#EDF2F7` tint instead of a navy fill, removed "Record" from the Paid row (which now shows a sage check), and changed the rail subtitle to "Sharma Finance". The grid is Monday first, with 30 Nov in the leading cell, 1 Dec on Tue and 31 Dec on Thu. The agenda reads "Mon, 21 Dec · 12 due · ₹18,400". |
| G4 | Overdue tracker, with the "Promised · 2" group | phone | `831812407c0349aebca9b5eb51e5a88f` | PASS (4 dates) | Edit of `4db623a6541b46d285850af6a5e5c616`, which FAILED on the config. The first edit timed out and the shorter retry returned this ID. Figures: ₹42,000 across 7 loans; Critical 4 loans, ₹31,500, and Recent 3 loans, ₹10,500, as labelled rows rather than a bar; Govind Rao ₹12,000 since Mon, 7 Dec; Ravi Kumar ₹500 since Mon, 14 Dec; Promised (not counted in the total) Meera Iyer ₹1,800 for Wed, 23 Dec and Arjun Nair ₹1,200 for Thu, 24 Dec, which makes ₹3,000. |
| G5 | Overdue list-detail (Govind Rao selected) | tablet | `7727a872933742bbb17e618c3282792e` | PASS (5 dates) | Content edit of `cc51e07f9391423c94ccb682563a12bc`, which was the config fix of `9bc9769e30ae4ba0a8bbb3b332c79434` (FAILED on the config). The content edit made the list amounts neutral and added labelled Critical (terracotta) and Recent (amber) pills, because colour had been the only signal. It also changed the rail subtitle to "Sharma Finance" and replaced an unset `border-surface-container` with `#E5E7EB`. The detail shows ₹6,000 every Monday, the misses on Mon, 7 Dec and Mon, 14 Dec, a balance of ₹48,000 and next due Mon, 21 Dec. "Record payment" is the only filled button besides the rail FAB. |

Notes for implementation:
- **G4 touch targets:** the Record button is 40 tall and the Call / WhatsApp / Promise icon buttons are 36. Make them 48dp in Flutter. The edit that would have fixed this timed out.
- **G3 day dots:** Wed 9 Dec and Thu 17 Dec show overdue dots, but Mon 7 Dec shows a collected dot even though Govind Rao missed that day. The dots are illustrative; in the build they come from the projection.
- **Calendar phone (G2):** this is still the one screen without an ID.

**Calendar phone, final attempt:** two more tries, (a) an `edit_screens` of `8fb4083b4684473aad00806a5263a290` converting it to a 390px mobile layout, and (b) a minimal prompt of about 60 words plus the guard line. Both timed out. Calendar phone: build from the tablet left pane.
