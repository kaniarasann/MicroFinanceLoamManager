# Nordic Ledger: information architecture and navigation redesign

Run: `2026-12-21-nordic-ledger-ux-redesign-functionality-mind-map-and-decluttered-screens` · Sprint 1, Task 3.
Input: `docs/kani/design/functionality-inventory.md`. It has 212 functions (IDs GS, TC, BO, LO, PA, PR, OC, VA, RA, TM, SA, NO, AT), route rows R1–R31 and the Loan detail notices N1–N11 / I1–I11. This doc uses those IDs throughout.
Covers acceptance criteria B1–B5, and is the layout input for C2/C3 (Stitch, Sprint 3) and D1–D5 (Flutter rebuild).
This is a design doc only. It makes no Dart, domain, rules or schema change.

---

## 1. Problem statement

Each feature run added its own card, banner or entry point to a screen that already existed. Nothing was taken away, so the four busiest screens now make every user scroll past content that is not for the task they opened the screen for.

- **Dashboard** (`dashboard_screen.dart`) stacks about 9 blocks in a single column:
  - the header with New loan;
  - `ExcessReviewCard`, `KpiGrid`, `OverdueAlertCard` and `PromisesCard`;
  - `InterestEarnedCard`, `VaultCard`, `CollectionsChart` and `ReceivableBreakdownCard`;
  - `TodayDueCard` and `DueTodayList`.

  On a 360dp phone a collector reaches the due-today list, which is their actual work, only after scrolling past business-wide finance cards.
- **Loan detail** (`contract_detail_screen.dart`, 1,027 lines) can show 14 `LedgerBanner`s, 2 rollover link banners and a promise slot (inventory §3). It also shows the header card, the interest rate history, interest events, the schedule, the payment ledger and attachments, all in one scroll. Two always-on info notes (N11 / I9) sit above the schedule on every loan.
- **Record payment** (`record_payment_sheet.dart`, 1,086 lines) shows every input at once: the upfront/rollover toggle, quick-amount chips, waive, date, mode, account, reference, note, attachments, the split preview and the late note. On a 360×640 phone, Save sits below the fold.
- **Vault home** (`vault_home_screen.dart`) stacks 5 cards: Cash, Accounts, Year, the XIRR panel and the Lender summary. It also carries the entries list and an export bar. The owner's most common question, "how much cash do I have", competes with FY analytics.

The root cause is that screens are organised by *data that exists* rather than by *the task the user came to do*.

## 2. Principles

1. **Task-first by role.** A collector opens the app to collect, so the home screen shows today's work. An owner gets the same work view first, with business oversight one tap away.
2. **One primary action per screen.** Each screen has one filled navy button (or FAB), for example Record payment, Add entry or New loan. Secondary actions go in the overflow menu (⋮), secondary buttons or tabs.
3. **Progressive disclosure.** The summary comes first and the detail opens on tap. Use tabs for parallel detail (Schedule / History / Files), a collapsible section for optional detail (More options, Business overview), and "n more" for stacked notices.
4. **Owner oversight is separate from field work.** Vault, Reports, Activity, Members and company settings live in More › Business / Team & company. Today's business figures sit in one labelled, collapsible "Business overview" section for owners only.
5. **Status is never shown by colour alone.** Every status (overdue, upcoming, collected, promised) pairs its tint with a label and an icon or dot. Amber and terracotta are never adjacent unlabelled segments.
6. **Touch targets ≥ 48dp.** This includes the icon buttons on rows (Call, WhatsApp, Promise, Share, Remove).
7. **Must survive 1.3× text.** Use no fixed heights on text containers. KPI tiles wrap from 4-up to 2×2. Headers wrap and do not truncate figures. Sticky bars grow upwards.
8. **Role gates are unchanged** except for the single user decision in §9. Every gate in the inventory stays with the same check (`currentRoleProvider` / `isOwner`, router redirects, `firestore.rules`).

## 3. Navigation per breakpoint and role

### 3.1 Top-level destinations (all breakpoints, both roles)

| # | Destination | Route | Replaces |
|---|---|---|---|
| 1 | **Today** | `/home?tab=today` (also `tab=dashboard`) | Dashboard |
| 2 | **Calendar** | `/home?tab=calendar` | Calendar (unchanged) |
| 3 | **Borrowers** | `/home?tab=borrowers` | Borrowers (unchanged) |
| 4 | **More** | `/home?tab=more` (new `AppRoutes.more`) | Settings |

**Route compatibility:**
- `AppRoutes.settings` (`/home?tab=settings`) stays as an alias and resolves to **More**.
- `AppRoutes.dueToday` (`/home?tab=today`) keeps its digest behaviour (NO-06): Today, scrolled to the due list.
- `tab=dashboard` resolves to Today.
- All pushed routes (R9–R31) keep their paths. The old Settings body moves to the new pushed route `/settings/app` (R31).

### 3.2 Breakpoints

| Breakpoint | Shell | Margins / grid | Extra |
|---|---|---|---|
| **compact** < 600dp | bottom `NavigationBar`: Today · Calendar · Borrowers · More | 16, single column | New loan sits in the Today header (owner). Sheets are bottom sheets. |
| **medium** 600–839dp | `NavigationRail` (icons, selected label), the same 4 | 24, 2-column grids | Sheets are bottom sheets, except **Record payment** (and Combined payment), which already open as a dialog (max 560) from 600dp up. The KPI strip shows 4-up. |
| **expanded** ≥ 840dp | `NavigationRail` with labels + a **New-loan FAB** at the top of the rail (owner only) | 32, 12-column grid, max content width 1280 | List-detail panes: **Borrowers 40/60**, **Calendar** (month or list + day agenda), **Overdue** (list + detail pane), Activity (list + detail). **Record payment, Combined payment and Rollover** open as a dialog or side sheet (max width 560). The loan timeline stays a right pane on Loan detail. |

All breakpoint logic goes through `AdaptiveScaffold` / `ListDetailLayout`, with no per-screen `MediaQuery` maths.

### 3.3 What each role sees per destination

| Destination | Owner | Collector |
|---|---|---|
| **Today** | Header: date, company name (tap opens the switcher), Activity bell with badge, **New loan** (compact / medium; the rail FAB on expanded). Excess-review row when there is excess. KPI strip. Due-today list. **Business overview** section (collapsed on compact and medium, open on expanded). | Header: date, company name (tap opens the switcher), no bell, no New loan. Excess-review row when there is excess (collector copy: "Ask an owner to review…", as today). KPI strip. Due-today list. **No Business overview** (see §9). |
| **Calendar** | Month / List, day agenda, the same row actions as Today, and an "Overdue tracker" link in the header. | Identical. |
| **Borrowers** | List, search, filters, the **Add borrower** primary action, and the profile (split on expanded). | List, search, filters and the profile. No Add borrower. |
| **More** | Business (Vault, Reports, Activity), Team & company (Members & invites, Company settings, Switch company), Account (all). | Team & company (Members, read-only; Switch company) and Account (all). There is no Business section and no Company settings. |

## 4. More hub

`/home?tab=more`. One scrolling list in grouped `AppCard`s, with rows 56 tall. On expanded the list is centred at a max width of 840, and the rows push full pages as today.

**Header:** a profile card (SA-02: name, role pill, phone, email), with a **sync status row** under it (SA-03: "All changes synced", or "3 changes waiting · 1 upload failed"). Tapping the sync row opens `/settings/app` at the Sync section.

| Section | Row | Roles | Opens | Inventory |
|---|---|---|---|---|
| **Business** (owner only; the whole section is hidden for collectors) | Vault | owner | `/vault` (or the Vault home empty state that offers set-up) | VA-01, VA-02 |
| | Reports | owner | `/reports` (`reportsRedirect` kept) | RA-01 |
| | Activity | owner | `/activity` (unread count shown in the row) | RA-07 |
| **Team & company** | Members & invites (collectors see the label "Members", read-only) | both | `/settings/members` | TM-07–TM-12 |
| | Company settings | owner | A sheet: Rename company · Join with a code · Register a new company | TM-06, TM-04, TM-05 |
| | Switch company (shows the current company name) | both | `company_switcher_sheet` (switch, Join another, Register new) | TM-01–TM-03 (and TM-04 / TM-05 for collectors) |
| **Account** | Notifications & reminders | both | `/settings/app` at the Notifications section | NO-01–NO-05 (NO-05 owner with a Vault) |
| | App settings | both | `/settings/app` (Security: biometric, auto-lock; Sync status; Notifications) | SA-05, SA-06, SA-03 |
| | Change MPIN | both | `/settings/mpin` | SA-04, SA-12 |
| | Legal | both | A sheet: Privacy policy · Terms of service, with the app version in the footer | SA-07, SA-08, SA-09 |
| | Sign out | both | Confirm dialog | SA-10 |
| | Delete account | both | `/settings/delete-account` (terracotta label + icon) | SA-11 |

**Route compatibility, restated:**
- `AppRoutes.more = '/home?tab=more'` is new.
- `AppRoutes.settings` stays defined (deep links, notification payloads, existing `context.go` calls) and resolves to the More tab.
- `/settings/app` (R31) hosts the existing `settings_screen.dart` content. The Vault, Reports and Company groups are dropped from it because More now carries them. Security, Notifications, Sync and About stay.
- "Notifications & reminders" opens `/settings/app` scrolled to the Notifications group (a `section=` query parameter), so no second new route is needed.

## 5. Where every function lives now

Grouped as in the inventory. ID ranges whose home is a single place are compressed. **Changed** marks a home that differs from today's screen. Role tags are unchanged from the inventory, except the four rows marked **§9**.

### 5.1 Get started / access: GS-01 – GS-17 (both)
These are reached automatically by the auth / company redirects (R1–R7), not from the nav. Their homes are **unchanged**. GS-17 (theme gallery) was removed in Sprint 4 (R30 deleted).

### 5.2 Today's collections
| ID | New home | Changed |
|---|---|---|
| TC-01 | Nav **Today** | renamed from Dashboard |
| TC-02 | Today header (date; company name, which opens the switcher) | — |
| TC-03 | Total overdue → KPI tile **Overdue** (both). Net disbursed / Sanctioned receivable / Total collected → **Business overview** (owner) | **Changed**, **§9** |
| TC-04, TC-05 | KPI tile **Overdue** → `/overdue` (the alert card is merged into the tile) | **Changed** (card removed, the tile carries the action) |
| TC-06 | KPI tiles **Due today**, **Collected today** | **Changed** (from the Today due card) |
| TC-07, TC-08, TC-09 | Due-today list: filter chips, row tap opens the loan, row Call icon | — |
| TC-10 | Due-list header "View calendar" → the Calendar tab | — |
| TC-11 | **Excess-review row** above the KPI strip (both roles, role-specific copy; tap → loan, or a list when there are several) | **Changed** (card → one row) |
| TC-12, TC-13, TC-14 | **Business overview** (owner) | **Changed**, **§9** |
| TC-15 | Business overview › Vault card (owner, one `isOwner` check) | **Changed** (inside the section) |

### 5.3 Borrowers
| ID | New home | Changed |
|---|---|---|
| BO-01 – BO-03 | Nav **Borrowers** list (search, filter chips); each row carries only a small reliability score pill | — |
| BO-04 | List → profile (pushed on compact / medium, 40/60 split on expanded) | — |
| BO-05 | Borrowers list header primary **Add borrower** (owner) and the empty state | — |
| BO-06 – BO-08 | Borrower form sheet | — |
| BO-09, BO-10 | Profile overflow › Edit details / Archive (owner) | — |
| BO-11, BO-12 | Profile **speed-dial FAB** › Call / WhatsApp (both roles; the "which number?" picker when the borrower has other phones) | **Changed** (header buttons → FAB, Sprint 3 user feedback) |
| BO-13 | SummaryHeader: total outstanding, standing pill | **Changed** (the stat tiles fold into the header) |
| BO-14 | Profile **reliability score card** below the SummaryHeader (score, band, last 5 payment outcomes) → "How is this calculated?" explainer | **Changed** (pill / Details tab → card near the top, Sprint 3 user feedback) |
| BO-15, BO-16, BO-17 | **Loans** tab (Active list, closed / cancelled collapsed under "Closed loans (n)", a "Ledger" segment) | **Changed** (lists → tab) |
| BO-18 | Loans tab footer "Recent receipts" | **Changed** |
| BO-19, BO-20 | **Details** tab › Location (set or update, Directions); Directions also in the overflow | **Changed** |
| BO-21 | Loan form (unchanged) | — |

### 5.4 Loans (upfront & interest)
| ID | New home | Changed |
|---|---|---|
| LO-01 | Today header **New loan** (owner, compact / medium), the expanded rail **FAB** (owner), Borrower profile **speed-dial FAB** › New loan (owner) | **Changed** (profile: primary → speed-dial FAB, because Record payment is now the profile's primary; Sprint 3 user feedback moved it out of the overflow) |
| LO-02 – LO-10, LO-12 | Create / Onboard loan screens (unchanged) | — |
| LO-11 | Borrower profile overflow › Onboard existing loan (owner); also the New loan › "Existing loan" toggle | — |
| LO-13 | Loan detail **SummaryHeader** + **Overview** tab | **Changed** |
| LO-14 | **Schedule** tab filter chips | **Changed** |
| LO-15, LO-16 | **History** tab (timeline view); on expanded the timeline stays the right pane; `/contracts/:id/timeline` is kept for deep links | **Changed** |
| LO-17 | Schedule tab › overdue row "Reschedule" (upfront); also overflow › Reschedule (upfront only), which opens the Schedule tab filtered to Missed | **Changed** |
| LO-18, LO-23, LO-24 | Loan overflow › Rename / Reverse opening balance / Cancel loan (owner, current `can…` gates) | — |
| LO-19 | Overflow › Change rate (owner, interest, active); Overview › Rate history "Change rate" | — |
| LO-20 | Schedule tab (interest periods) › overdue period "Actions" (owner); also overflow › Interest actions | **Changed** |
| LO-21 | History tab › Interest events › Undo (owner) | **Changed** |
| LO-22 | Overview › Rate history; History › Interest events | **Changed** |
| LO-25 | Overflow › Cancel onboarded loan; NoticeStack N3 "Finish cancelling" (owner) | — |
| LO-26 | NoticeStack N6 action "Add missing payment" (owner) | — |
| LO-27, LO-28 | Overflow › Roll over (owner); Record payment › More options › "Roll over this loan" (owner); `/contracts/:id/rollover` (dialog / side sheet on expanded) | **Changed** (the toggle tab in Record payment becomes a row) |
| LO-29 | NoticeStack N1 / N2 / I1 | — |
| LO-30, LO-31, LO-36 | SummaryHeader (balance, next due, status line, onboarded pill, previous ref, waived line) | **Changed** (footer → header) |
| LO-32 | Overview › "How this loan works" (collapsed): N11 / I9 | **Changed** (always-on banners → collapsed) |
| LO-33, LO-34, LO-35 | NoticeStack | **Changed** |

### 5.5 Payments
| ID | New home | Changed |
|---|---|---|
| PA-01 | Loan detail **PrimaryActionBar**; Today / Calendar due row "Record"; Borrower profile primary; Overdue row primary | — |
| PA-02 | Schedule tab › overdue row "Collect ₹X" | — |
| PA-03, PA-04 | Record payment quick-fill chips (**Due**, **Full balance**, plus the kind-specific chips: Partial / Advance for upfront; Interest only / Interest + principal for interest) | **Changed** (chips sit under the amount) |
| PA-05 | Record payment › More options › Settle and waive the rest (owner) | **Changed** |
| PA-06 – PA-09 | Record payment › **More options** (Date, Mode, Account (owner), Reference + note) | **Changed** |
| PA-10 | Record payment one-line split summary (it expands to the full split card) | **Changed** |
| PA-11 | Record payment notice line under the loan line | — |
| PA-12, PA-19 | Sticky Save bar / close | — |
| PA-13, PA-16 | Success state with Share receipt (WhatsApp / SMS / Done) | — |
| PA-14 | Borrower profile primary "Record payment", which becomes **"Record payment · n loans"** when there are ≥ 2 active loans; Today / Calendar due row "Pay all n loans" | **Changed** (profile: secondary → primary when combined-eligible) |
| PA-15 | Combined payment sheet | — |
| PA-17 | Loan detail **History** tab › Payments | **Changed** |
| PA-18 | History tab › payment row "Reverse" (owner); overflow › Reverse a payment (owner), which opens the History tab with the Reverse buttons in view | **Changed** |

### 5.6 Promises
| ID | New home | Changed |
|---|---|---|
| PR-01 | Loan overflow › Promise to pay (when promisable) | **Changed** (inline button → overflow) |
| PR-02, PR-03 | Today / Calendar due row handshake icon; Overdue row | — |
| PR-04 | Promise sheet | — |
| PR-05, PR-06 | Loan NoticeStack (open promise card with Withdraw); Borrower profile **Promises** tab (with Withdraw) | **Changed** |
| PR-07 | KPI tile **Promised today** → 1 promise opens the loan; several open a list sheet | **Changed** (card → tile) |
| PR-08 | Overdue tracker "Promised · N" group | — |

### 5.7 Overdue & calendar: OC-01 – OC-14 (both)
OC-01 is reached from the Today KPI tile "Overdue" and from the Calendar header link (**Changed**: the alert card is gone). OC-02 – OC-08 stay on the Overdue tracker (list-detail on expanded). OC-09 – OC-14 stay on the Calendar destination. Homes are otherwise unchanged.

### 5.8 Vault (owner): VA-01 – VA-26
| ID | New home | Changed |
|---|---|---|
| VA-01 | More › Business › Vault; Today › Business overview › Vault card | **Changed** (Settings tile → More) |
| VA-02 | Vault home empty state "Set up Vault"; Vault card "Set up" | — |
| VA-03 – VA-05 | `/vault/setup` (unchanged) | — |
| VA-06, VA-07 | Vault home hero (cash in hand + total) and the Accounts card (tap an account to scope) | **Changed** |
| VA-08 | Vault home header FY picker | — |
| VA-09, VA-15, VA-16 | **Year** tab (labelled rows, entries list with filters, loan rows → loan) | **Changed** |
| VA-10 | **Returns** tab (XIRR + explainer) | **Changed** |
| VA-11, VA-25 | **Lenders** tab: the lender list inline (tap → `/vault/lenders/:id`), "Add lender", "All lenders" → `/vault/lenders` | **Changed** |
| VA-12 | Vault home primary **Add entry** | — |
| VA-13, VA-14, VA-17, VA-18 | Vault overflow › Transfer / Reverse an entry / Export statement / Vault settings. VA-14 also on a Year-tab entry row tap | **Changed** (header buttons and export bar → overflow) |
| VA-19 – VA-24 | `/vault/settings` (unchanged) | — |
| VA-26 | Lender detail (unchanged) | — |

### 5.9 Reports & activity (owner)
RA-01 – RA-06: More › Business › Reports (**Changed** from Settings). The screen is unchanged.
RA-07: the Today header bell (owner) and More › Business › Activity (**Changed**: Activity is added to More).
RA-08 – RA-13: the Activity screen (unchanged, list-detail on expanded).

### 5.10 Team & company
| ID | New home | Changed |
|---|---|---|
| TM-01 | More › Switch company; the Today header company name | **Changed** |
| TM-02, TM-03 | Switch company sheet | — |
| TM-04, TM-05 | Owner: More › Company settings sheet. Collector: the Switch company sheet (Join another / Register new) | **Changed**. The inventory said "Company settings" for both roles, but Company settings is owner-only in this IA, so collectors reach the same two actions through Switch company. The gate is unchanged (both) |
| TM-06 | More › Company settings › Rename (owner) | **Changed** |
| TM-07 – TM-12 | More › Members & invites (`/settings/members`, unchanged) | **Changed** (entry point only) |

### 5.11 Settings & account
| ID | New home | Changed |
|---|---|---|
| SA-01 | Nav **More**; the old content → `/settings/app` | **Changed** |
| SA-02 | More header profile card | **Changed** |
| SA-03 | More header sync row → `/settings/app` Sync | **Changed** |
| SA-04, SA-12 | More › Change MPIN → `/settings/mpin` | **Changed** (entry point) |
| SA-05, SA-06 | `/settings/app` › Security | **Changed** |
| SA-07 – SA-09 | More › Legal sheet (Privacy, Terms, version) | **Changed** |
| SA-10 | More › Sign out | **Changed** |
| SA-11 | More › Delete account | **Changed** (entry point) |

### 5.12 Notifications
NO-01 – NO-05: More › Notifications & reminders → `/settings/app` Notifications group (**Changed**: entry point). NO-05 stays owner + `vaultEnabled`.
NO-06: the digest opens Today scrolled to the due list. NO-07 – NO-10: the deep-link targets are unchanged. These are entered from the system notification, not the nav.

### 5.13 Attachments
| ID | New home | Changed |
|---|---|---|
| AT-01 | Loan detail **Files** tab "Add file" | **Changed** |
| AT-02 | Borrower profile **Files** tab "Add file"; also the profile overflow › Add attachment | **Changed** |
| AT-03 | Record payment › More options › Attachments | **Changed** |
| AT-04 | History tab › payment row paperclip chip → payment attachments sheet; the loan Files tab also lists payment files | **Changed** |
| AT-05 | Picker sheet (unchanged) | — |
| AT-06 | Files tabs → tile tap → viewer | — |
| AT-07, AT-08 | Files-tab tile: inline **Share** icon and the owner's inline **Remove** icon (48dp each); also in the viewer | **Changed** (from the tile menu to inline icons, which keeps them within 3 taps) |
| AT-09 | Files-tab tile status pill "Retry"; More sync row | — |

**B2 result:** all 212 functions have a home in the new IA. No function was dropped, and no role gate changes other than the §9 decision.

## 6. Tap-depth table (B3)

**How depth is counted.** Count starts at 0 on a top-level destination (Today, Calendar, Borrowers, More) that is already selected.
- **Depth** is the number of taps until the function's own control is **visible on screen**. That control is the button, toggle, chip, field, row or menu item that performs or starts the function.
- Scrolling, typing (search, amounts) and the function's own final tap are not counted.
- For a loan, the generic path is used: **Borrowers → borrower → loan** = 2. A loan that is due today is reached in 1 tap from Today.
- Functions entered only through the auth flow (GS-*) or a system notification (NO-06 – NO-10) have no nav depth. They are listed for completeness.

| Function(s) | Path from the destination | Depth |
|---|---|---|
| **PA-01 Record payment, due-today borrower** | Today: due row "Record" is visible (0) → the sheet opens (1) | **0 (opens in 1 tap)** ✓ ≤ 2 |
| PA-01 from a loan not due today | Borrowers → borrower (1): the primary "Record payment" is visible | 1 |
| PA-14 Combined payment | Today: due row "Pay all n loans" (0); or Borrowers → borrower: the primary (1) | 0–1 |
| TC-01 – TC-11, PR-02, PR-07 (tiles) | Today, on screen | 0 |
| TC-03 (owner figures), TC-12 – TC-15 | Today → expand Business overview (compact / medium) | 1 (0 on expanded) |
| OC-01 – OC-03, OC-05 – OC-07, PR-03, PR-08 | Today → KPI "Overdue" | 1 |
| OC-04, OC-08 | Overdue → a loan (detail pane / pushed) | 2 |
| OC-09 – OC-14 | Calendar, on screen (agenda row actions after a day tap: 1) | 0–1 |
| BO-01 – BO-03, BO-05 | Borrowers, on screen | 0 |
| BO-06 – BO-08 | Borrowers → Add borrower → form | 1 |
| BO-04, BO-13, BO-14 (card), BO-15 – BO-18 | Borrowers → borrower (Loans is the default tab; the reliability card is below the header) | 1 |
| BO-11, BO-12, LO-01 (profile) | Borrowers → borrower → speed-dial FAB → Call / WhatsApp / New loan (owner) | 2 (number picker when several phones: 3) |
| BO-09, BO-10, LO-11, AT-02 (overflow) | Borrowers → borrower → ⋮ | 2 |
| BO-19, BO-20, PR-05, PR-06 (profile), AT-02 (tab) | Borrowers → borrower → Details / Promises / Files tab | 2 |
| BO-14 explainer | Borrowers → borrower → reliability card "How is this calculated?" | 2 |
| LO-01 – LO-10 | Today → New loan (owner) → form | 1 |
| LO-04 picker sheet, LO-12 | Today → New loan → borrower card / "Existing loan" toggle | 2 |
| LO-12 past-payment sheet | Today → New loan → Existing → "Add past payment" | 3 |
| BO-21 | Today → New loan → borrower card "View details" visible | 2 |
| LO-13, LO-19 (Rate history), LO-22 (rate), LO-25 / LO-26 / LO-29 / LO-33 – LO-36 (top notice), LO-30 – LO-32, PR-05 (notice) | Borrowers → borrower → loan (header, NoticeStack, Overview) | 2 |
| Notices under "n more" (LO-25, LO-26, LO-29, LO-33 – LO-35, PR-05 / PR-06) | … loan → "n more" | 3 |
| LO-18, LO-19, LO-20, LO-23, LO-24, LO-25, LO-27, PR-01, PA-18 (overflow) | … loan → ⋮ | 3 |
| LO-14, LO-17, LO-20 (row), PA-02 | … loan → Schedule tab | 3 |
| LO-15, LO-16, LO-21, LO-22 (events), PA-17, PA-18 (row), AT-04 | … loan → History tab | 3 |
| AT-01, AT-06, AT-07, AT-08, AT-09 | … loan → Files tab (inline Share / Remove) | 3 |
| AT-05 | … Files tab → Add file → picker | 3 from a borrower (Borrowers → borrower → Files → Add); 4 from a loan's Files tab. See the note below |
| PA-03 – PA-05, PA-10 – PA-13, PA-19 | Today → due row Record → sheet | 1 |
| PA-06 – PA-09, AT-03, LO-27 (Record payment row) | Today → Record → More options | 2 |
| LO-28 | … loan → ⋮ → Roll over (rollover screen) | 3 (from a due-today loan: Today → row → ⋮ = 2) |
| PA-15, PA-16 | Today → "Pay all" → sheet | 1 |
| PR-04 | Today → due row handshake → sheet | 1 |
| VA-01, VA-02 | More → Vault row visible | 0 |
| VA-06 – VA-09, VA-12, VA-14 (row), VA-15, VA-16 | More → Vault (Year is the default tab) | 1 |
| VA-03 – VA-05 | More → Vault → Set up Vault | 2 |
| VA-10, VA-11, VA-13, VA-14, VA-17, VA-18, VA-25 (Add lender, list) | More → Vault → Returns / Lenders tab, or ⋮ | 2 |
| VA-19 – VA-24 | More → Vault → ⋮ → Vault settings | 3 |
| VA-25 (lender detail, edit), VA-26 | More → Vault → Lenders tab → a lender | 3 |
| RA-01 – RA-06 | More → Reports | 1 |
| RA-07 | Today bell (0); More → Activity | 0–1 |
| RA-08, RA-09, RA-12, RA-13 | More → Activity | 1 |
| RA-10, RA-11 | More → Activity → an entry | 2 |
| TM-01 – TM-03 | More → Switch company sheet | 1 |
| TM-04 – TM-06 | More → Company settings (owner) or Switch company | 1 |
| TM-07 – TM-09 | More → Members & invites | 1 |
| TM-10 – TM-12 | More → Members → member ⋮ | 2 |
| SA-02, SA-03 | More, on screen | 0 |
| SA-04, SA-12, SA-05, SA-06, SA-11, NO-01 – NO-05 | More → a row | 1 |
| SA-07 – SA-09 | More → Legal sheet | 1 |
| SA-07 / SA-08 content | More → Legal → Privacy / Terms | 2 |
| SA-10 | More → Sign out (confirm) | 1 |
| GS-01 – GS-16, NO-06 – NO-10 | auth flow / system notification | n/a |
| GS-17 | Removed (R30 deleted) | — |

**Result:**
- **Maximum depth is 3** for every function, which satisfies B3. The deepest are the Loan-detail overflow and tab content on a loan reached through Borrowers, Vault settings, lender detail and notices under "n more". The reliability explainer is now 2 (the card sits on the profile).
- Record payment for a due-today borrower is visible on Today and opens in **1 tap**, which satisfies B3 (≤ 2).
- **Strict count, for transparency.** If the function's own final tap is counted as well, the overflow and tab items above become 4. The AT-05 picker from a loan's Files tab is 4 by the visible-control count too (Borrowers → borrower → loan → Files → Add file), but the same picker is 3 from the borrower's Files tab and from Record payment › More options (Today → Record → More options → Attachments). So AT-05 still has a ≤ 3 path.

## 7. Screen layouts: the 5 rebuild targets

Shared building blocks (new presentation widgets in Sprint 4; tokens only):
- **SummaryHeader**: an `AppCard` with padding 24 holding a headline figure (`currencyDisplay`), up to 3 labelled secondary figures, and a status pill (tint, label and icon).
- **NoticeStack**: shows the highest-priority notice inline, plus a "n more" ghost row that expands the rest in place.
- **PrimaryActionBar**: one primary button (48 tall, full width on compact) with a ⋮ overflow beside it. It is sticky at the bottom on compact and inline under the header on expanded.
- **DetailTabs**: a `TabBar` with a lazy body per tab. The selected tab is kept per screen for the session.

### 7.1 Today (Dashboard)

Ordered content:
1. **Header.** The date ("Mon, 21 Dec", tabular), the company name with a ▾ (opens the switcher), the Activity bell (owner) and **New loan** (owner, compact / medium; on expanded the rail FAB replaces it).
2. **Excess-review row** (both roles, only when `excessToReview` is not empty). A single row: icon, "2 loans have excess to review", the total, and a chevron. Tap opens the loan, or a list sheet when there are several. Status `upcoming` tint + icon + label.
3. **KPI strip**, 4 tiles. Each tile is labelled, tabular, ≥ 48 tall and taps through:
   - **Due today** → scrolls to the due list;
   - **Collected today** → the due list filtered to Collected;
   - **Overdue** (`PromiseView.effectiveOverdue`, terracotta tint + icon + label) → `/overdue`;
   - **Promised today** → the loan or the list sheet.

   The strip is 4-up on medium and expanded, and 2×2 on compact and at 1.3× text.
4. **Due-today list** (main content). The heading "Due today · n" has the All / Pending / Collected chips and "View calendar". Each row shows the borrower, loan, amount and status pill, with Call, Promise and **Record** (primary text button), and "Pay all n loans" when the borrower has 2 or more loans due.
5. **Business overview** (owner only; not built at all for collectors). A collapsible section with the header "Business overview" and a chevron, collapsed on compact and medium and open on expanded. In order:
   - the KPIs Net disbursed · Sanctioned receivable · Total collected;
   - CollectionsChart;
   - ReceivableBreakdownCard;
   - InterestEarnedCard (interest companies);
   - VaultCard (or "Set up Vault").

   The expanded state is remembered per session.

```
compact 360dp
┌──────────────────────────────┐
│ Mon, 21 Dec      🔔  [+ New loan]│
│ Sharma Finance ▾             │
├──────────────────────────────┤
│ ⚠ 2 loans have excess  ₹1,200 ›│
├──────────────┬───────────────┤
│ Due today    │ Collected     │
│ ₹18,400 · 12 │ ₹6,200 · 4    │
├──────────────┼───────────────┤
│ ● Overdue    │ 🤝 Promised    │
│ ₹42,000 · 7  │ ₹3,000 · 2    │
├──────────────┴───────────────┤
│ Due today · 12   View calendar│
│ [All][Pending][Collected]    │
│ Ravi K · Loan 3   ₹1,500     │
│  ◔ Due   📞  🤝   [Record]     │
│ …                            │
├──────────────────────────────┤
│ Business overview          ▸ │  (owner only)
└──────────────────────────────┘
 Today · Calendar · Borrowers · More
```

**Expanded:** a 12-column grid. Columns 1–8 hold the header, excess row, KPI strip and due list. Columns 9–12 hold Business overview, open, with the chart, breakdown, interest and Vault card stacked. For a collector the today column spans all 12 (max 1280).

### 7.2 Loan detail

Ordered content (upfront and interest share one skeleton):
1. **App bar.** "Loan 3 · Ravi Kumar" and ⋮ (the overflow also opens from the PrimaryActionBar).
2. **SummaryHeader**:
   - Upfront: **Balance** (headline), Next due (date + amount), Paid / Total, and the status pill (Active · On track / Overdue · n days / Promised / Closed / Cancelled). It also carries the onboarded pill, previous ref and waived line (LO-36), and the status line that replaces the old footer (LO-31).
   - Interest: **Principal outstanding** (headline), Interest due / next due (from I7), the rate, the deferred amount when positive, and the status pill. The interest footer precedence is kept for the status line (Overdue → Promised → Principal outstanding → Next due).
3. **NoticeStack**. The single top notice is shown inline, then "n more". The priority order is:
   1. N3 cancel unfinished (owner: Finish cancelling);
   2. N7 / I3 overdue;
   3. N6 onboarding incomplete (owner: Add missing payment);
   4. N5 overshoot;
   5. N9a / I4 open promise card (Withdraw when owner or recorder);
   6. N8 / I5 excess;
   7. N4 onboarding finishing;
   8. N1 / N2 / I1 rollover links;
   9. N10 / I2 cancelled;
   10. I6 interest closed;
   11. I8 deferred.

   N11 / I9 (always-on explainers) move to Overview › "How this loan works" (collapsed). I7 moves to the SummaryHeader. N9b "Promise to pay" moves to the overflow.
4. **PrimaryActionBar.** **Record payment** (hidden when closed or cancelled, as today). The overflow keeps the current gates:
   - Promise to pay (when promisable);
   - Reschedule (upfront only);
   - Roll over (owner);
   - Reverse a payment (owner);
   - Settle & waive (owner, opens Record payment with waive);
   - Interest actions (owner, interest);
   - Change rate (owner, interest, active);
   - Rename (owner, `canRename`);
   - Reverse opening balance (owner, onboarded);
   - Cancel loan / Cancel onboarded loan (owner);
   - Share receipt (the last payment);
   - Add attachment;
   - View timeline (compact / medium).
5. **DetailTabs**:
   - **Overview**: key terms (amount, interest, frequency, tenure, start, purpose, name), Rate history (interest, with "Change rate"), and "How this loan works" (collapsed).
   - **Schedule**: the All / Missed / Upcoming / Paid chips (LO-14). Upfront installment rows with "Collect ₹X" and "Reschedule" on overdue rows. Interest period rows with "Actions" on overdue periods (owner).
   - **History**: the timeline view (balance chart + entries), Payments (with a paperclip chip, and Reverse for the owner), and Interest events (with Undo for the owner).
   - **Files**: the attachment strip with "Add file", and tiles with inline Share and Remove (owner).

```
compact 360dp
┌──────────────────────────────┐
│ ← Loan 3 · Ravi Kumar      ⋮ │
├──────────────────────────────┤
│ Balance                      │
│ ₹24,500                      │
│ Next due 24 Dec · ₹1,500     │
│ Paid ₹15,500 of ₹40,000      │
│ (● Overdue · 3 days)         │
├──────────────────────────────┤
│ ● 2 installments overdue ·   │
│   ₹3,000 · 3 days late       │
│   2 more ▾                   │
├──────────────────────────────┤
│ Overview│Schedule│History│Files│
│ …tab body…                   │
├──────────────────────────────┤
│ [   Record payment   ]   ⋮   │  sticky
└──────────────────────────────┘
```

**Expanded:**
- Left 8 columns: the SummaryHeader, the NoticeStack (all notices expanded inline), the PrimaryActionBar inline, and the tabs.
- Right 4 columns: the existing **timeline pane** (LO-15), kept, with a close control.
- When the timeline pane is open, the History tab shows only Payments and Interest events.
- Record payment opens as a dialog or side sheet (max 560).

### 7.3 Record payment

Ordered content:
1. **Title bar.** "Record payment" and Close (PA-19).
2. **Borrower and loan line.** "Ravi Kumar · Loan 3", with the late-payment note (PA-11) as a single info line when applicable.
3. **Due figure.** "Due now ₹3,000" (upfront: immediate due; interest: interest due + principal due), tabular.
4. **Amount field** (`₹` prefix, 56 tall, autofocus) with **quick-fill chips**:
   - **Due** and **Full balance**;
   - upfront: Partial and Advance;
   - interest: Interest only and Interest + principal.

   The chips wrap at 1.3×.
5. **Split summary line**, one line: upfront "After this: ₹21,500 left · next due 31 Dec"; interest "₹800 interest · ₹2,200 principal". Tapping it expands the full split card (PA-10).
6. **More options** (collapsed; the header shows a summary such as "Today · Cash · Cash account"):
   - Date (back-date, up to `maxBackdateDays`);
   - Mode (Cash / UPI / Bank);
   - Into account (owners with a Vault only; collectors stamp silently);
   - Reference and Note;
   - Attachments;
   - Settle and waive the rest (owner, closing only);
   - Roll over this loan (owner, a row that opens `/contracts/:id/rollover`).
7. **Sticky Save bar**: the primary "Save ₹3,000". It is disabled through `FormGate` and shows the first error inline above the button.

**Rules:**
- Any collapsed section that holds an invalid field (date out of range, missing account, waive reason) **auto-expands** and scrolls that field into view. The FormGate error list drives both the error display and this expansion.
- On **360×640dp at 1.0× text**, items 1–5 and the Save bar fit without scrolling: the title bar is about 56, the loan line 24, the due figure 40, the amount field 56, the chips 40–88, the split line 24 and the Save bar 80. At 1.3×, Save is still visible because the bar is sticky. The body scrolls under it.
- The success state is the existing receipt share panel (PA-13).

```
compact 360×640
┌──────────────────────────────┐
│ Record payment             ✕ │
│ Ravi Kumar · Loan 3          │
│ Due now  ₹3,000              │
│ ┌──────────────────────────┐ │
│ │ ₹ 3,000                  │ │
│ └──────────────────────────┘ │
│ (Due) (Full balance) (Partial)│
│ After this: ₹21,500 left  ▾  │
│ More options · Today · Cash ▸│
│                              │
├──────────────────────────────┤
│ [       Save ₹3,000       ]  │  sticky
└──────────────────────────────┘
```

**Expanded:** a dialog or side sheet, max width 560. More options starts **expanded** when the height allows it (≥ 720dp). Save stays pinned at the sheet bottom. Combined payment uses the same frame, with a per-loan split list in place of the split line.

### 7.4 Borrower profile

Ordered content (revised 2026-12-21 from the Sprint 3 user feedback: speed-dial FAB + reliability score card):
1. **App bar.** The borrower name and ⋮.
2. **SummaryHeader**:
   - the name;
   - the phones (primary + "n more"), formatted `+91 98450 12890`, tabular. **No Call or WhatsApp buttons in the header**: they live in the speed-dial FAB (item 5);
   - the standing pill;
   - **Total outstanding** (headline) and the active loan count.
3. **Reliability score card** (BO-14), directly below the header, both roles:
   - the score (`72` /100, PJS, tabular) and its band pill (e.g. "Fairly reliable", band tint + icon + label);
   - the caption "Advisory, based on this company's payments" (advisory only; never "credit score");
   - **Last 5 payments**: labelled outcome chips ("On time" sage, "Late 2 days" amber, "Missed · Mon, 30 Nov" terracotta), each chip carries its label so colour is never the only signal;
   - the ghost link **"How is this calculated?"**, which opens the existing explainer (`reliability_explainer.dart`).
   - A borrower with too little history shows "New" and the explainer link only. The score is computed on the device and never stored.
4. **PrimaryActionBar.** **Record payment** stays the one filled action. It becomes **"Record payment · n loans"** (the combined sheet) when there are 2 or more active loans. With one active loan it opens that loan's sheet. With none it is replaced by **New loan** for owners, or hidden for collectors. The overflow (⋮) has:
   - Onboard existing loan (owner);
   - Promise to pay (when one loan is promisable; it asks which loan when there are several);
   - Edit details (owner);
   - Archive (owner);
   - Directions (when a location is set);
   - Add attachment.

   **New loan is no longer in the overflow**: it moved to the speed-dial FAB.
5. **Speed-dial FAB** (new):
   - navy `primary` (#1E3A5F), 56dp, round, white icon; it sits above the sticky PrimaryActionBar at the bottom-right and never covers Record payment;
   - tap opens a scrim (`textPrimary` at 40%) and labelled mini-actions stacked above it, each ≥ 48dp, icon + text label: **New loan** (owner only), **Call**, **WhatsApp**. Collectors see Call and WhatsApp only (gate with `currentRoleProvider`; mirrors the owner-only contract create rule);
   - **Call** and **WhatsApp** open the existing "which number?" picker (`borrower_number_picker.dart`) when the borrower has other phones; with one number they act at once;
   - the FAB turns into a close (×) button while open; tapping the scrim or × closes it; back closes it first;
   - the scroll content gets bottom padding (FAB height + spacing + the PrimaryActionBar) so the last list row is never hidden.
6. **DetailTabs**:
   - **Loans**: active loan cards (each with "Record ₹X" and a tap to open), a "Ledger" segment, **Closed loans (n)** collapsed (closed / cancelled, with the successor link), and Recent receipts at the bottom.
   - **Promises**: the open promise with Withdraw (owner or recorder), then past promises with derived outcomes.
   - **Files**: the borrower's attachments with Add file, and inline Share / Remove (owner).
   - **Details**: Location (set or update, Directions), the address and the extra phones. (The reliability card moved out of this tab to item 3.)

```
compact 360dp, owner, FAB open
┌──────────────────────────────┐
│ ← Ravi Kumar               ⋮ │
├──────────────────────────────┤
│ Ravi Kumar                   │
│ +91 98450 12890 · 1 more     │
│ Outstanding  ₹38,000 · 2 loans│
│ (● Overdue · 3 days)         │
├──────────────────────────────┤
│ Reliability score            │
│ 72 /100   (◷ Fairly reliable)│
│ Advisory, based on this      │
│ company's payments           │
│ Last 5 payments              │
│ (On time)(On time)(Late 2 days)│
│ (Missed · Mon, 30 Nov)(On time)│
│ How is this calculated?      │
├──────────────────────────────┤
│ Loans │Promises│ Files │Details│
│ Loan 3  ₹24,500  [Record ₹1,500]│
│ ░░░░░░░ scrim ░░ [New loan] (+)│
│ ░░░░░░░░░░░░░░░░ [Call]     (☎)│
│ ░░░░░░░░░░░░░░░ [WhatsApp]  (✉)│
│ ░░░░░░░░░░░░░░░░░░░░░░░░░  (×)│  56dp navy
├──────────────────────────────┤
│ [ Record payment · 2 loans ] ⋮│  sticky, not under the scrim
└──────────────────────────────┘
collector: the same, the FAB opens Call and WhatsApp only.
```

**Expanded:** the 60% right pane of the Borrowers 40/60 split. The header, the reliability card and the PrimaryActionBar sit inline at the top of the pane, and the tabs fill the rest. The speed-dial FAB is anchored to the **bottom-right of the detail pane** (not the window), and the pane gets matching bottom padding. The rail's **New loan** FAB stays as the global new loan; the pane FAB's New loan pre-fills this borrower. The 40% list pane shows only a small reliability score pill on each row. A pushed `/borrowers/:id` on expanded uses the same layout with max width 1280.


### 7.5 Vault home

Ordered content:
1. **App bar.** "Vault" with the **FY picker** (e.g. "FY 2026–27 ▾", VA-08) and ⋮.
2. **Hero** (`currencyDisplay`): **Cash in hand** and the **Total across accounts**, each labelled and tabular.
3. **Accounts card.** Cash plus each bank, with balances. Tapping an account scopes the Year tab (VA-07). The selected account shows a check and the label "Showing: HDFC".
4. **PrimaryActionBar.** **Add entry** (VA-12). The overflow has Transfer, Reverse an entry, Export statement (PDF / Excel) and Vault settings.
5. **DetailTabs**:
   - **Year**: the FY figures as labelled rows by type (VA-09; no stacked status bars), then the entries list with account and type filters (VA-16). Loan rows open the loan, and reversible rows open the reversal sheet.
   - **Returns**: XIRR with "How is this calculated?" (VA-10). It runs in `compute` with a loading state.
   - **Lenders**: the lender list inline (dues from `replayLender`), "Add lender", and "All lenders" → `/vault/lenders`.

Empty state (no Vault yet): a single card with an explanation and the primary **Set up Vault** (VA-02).

```
compact 360dp
┌──────────────────────────────┐
│ ← Vault   FY 2026–27 ▾     ⋮ │
├──────────────────────────────┤
│ Cash in hand                 │
│ ₹1,24,500                    │
│ Total across accounts ₹6,80,000│
├──────────────────────────────┤
│ Cash          ₹1,24,500    ✓ │
│ HDFC ••1234   ₹4,10,000      │
│ SBI ••8890    ₹1,45,500      │
├──────────────────────────────┤
│  Year  │ Returns │ Lenders    │
│ Interest collected  ₹82,000  │
│ Expenses            ₹14,200  │
│ …entries…                    │
├──────────────────────────────┤
│ [      Add entry      ]    ⋮ │  sticky
└──────────────────────────────┘
```

**Expanded:**
- Columns 1–4 hold the hero, the Accounts card and the inline PrimaryActionBar.
- Columns 5–12 hold the DetailTabs.
- The Add entry and Transfer sheets open as a side sheet (max 560).

## 8. Layout direction for the other 25 screens (Stitch input, Sprint 3)

Each screen keeps one primary action and uses tokens only. The screens below are the 25 non-rebuilt files in `presentation/screens/`. The Members screen, the splash screen and the new More hub are added at the end.

| Screen | Direction |
|---|---|
| `home_screen` (shell) | The Today · Calendar · Borrowers · More bar or rail. On expanded the rail has labels and the owner's New-loan FAB. The header widgets (company switcher, bell) move into each destination's app bar. |
| `calendar_screen` | Month / List toggle and the month arrows in the header, plus an "Overdue tracker" link. Each day cell shows a count and a status dot with its label in the legend. On expanded: the grid or list on the left 5 columns, the day agenda on the right 7. Agenda rows reuse the Today due row. |
| `borrowers_screen` | Search + filter chips, list rows (name, outstanding, standing pill, and a small reliability score pill only), and the owner's **Add borrower** primary. On expanded: the 40/60 list-detail. |
| `overdue_screen` | Summary tiles (labelled rows, not a stacked bar), the All / Critical / Recent chips, and rows with **Record** as the primary and Call / WhatsApp / Promise icons. A "Promised · N" group. On expanded: list + detail pane. |
| `create_contract_screen` | A single-column form in steps (Borrower → Kind → Terms → Schedule → Account & notes) with a sticky "Create & disburse" bar. On expanded the summary card is in the right 4 columns. |
| `onboard_contract_screen` | The same frame as Create, with a "Past payments" section and a sticky "Onboard loan". |
| `contract_placeholder_screen` | Dead code (inventory §4.8). No design. Recommend deleting it in the build run. |
| `combined_payment_sheet` | The Record payment frame: the borrower line, the total amount with the "Suggested split" chip, per-loan amount rows, a collapsed More options and a sticky Save. |
| `rollover_screen` | The settlement card first (old balance, carried amount, new terms), then the new-loan terms, with a sticky "Confirm rollover". On expanded a dialog / side sheet (max 560). |
| `contract_timeline_screen` | A full-screen version of the History tab timeline (balance chart + entry list), kept for deep links. |
| `activity_screen` | Filter bar (category chips, date and person pickers), a day-grouped list, "Mark all read" in the header and "Load more" in the footer. On expanded: list + detail pane. |
| `reports_screen` | Range card → sections card → preview, with a sticky export bar (Excel primary, PDF secondary). |
| `vault_set_up_screen` | A three-step form (start date → opening cash and capital → banks, max 10, with a default) and a sticky "Start Vault". |
| `vault_settings_screen` | Grouped lists: Accounts (add, edit, default, archive), Start date, Opening capital, Categories. Each row opens its existing sheet. |
| `lenders_screen` | A list with dues (tabular) and an "Add lender" primary. The detail shows a lender summary header, "Record interest" as the primary, Repay / Money received in the overflow, and an entries list with Reverse. On expanded: list-detail. |
| `attachment_viewer_screen` | A full-bleed preview with the caption and metadata below, Share in the app bar, and Remove (owner, terracotta + icon) in the overflow. |
| `sign_in_screen` | The brand mark, a one-line value statement, "Continue with Google" as the single primary, and the Privacy / Terms footer. |
| `mpin_setup_screen` | A step title, 4 PIN dots, the pin pad, then the fingerprint opt-in step (primary "Use fingerprint", ghost "Not now"). |
| `mpin_unlock_screen` | The greeting, PIN dots, the pin pad with the biometric key, and a "Forgot MPIN?" ghost button. |
| `register_company_screen` | The account chip, the company name field, the primary "Create company & continue", the "Join with a code" ghost button, and the account links footer. |
| `join_company_screen` | A code field with Paste, the invite preview card, the primary "Join", the "Register a new company instead" ghost button, and the account links footer. |
| `settings_screen` → `/settings/app` | A pushed page of grouped lists: Security (biometric, auto-lock), Notifications (digest time, installment reminders on this phone, overdue nudges, lender reminders), Sync status, About. |
| `change_mpin_screen` | Current → new → confirm PIN steps on the pin pad, with an inline error line. |
| `delete_account_screen` | A plan card (what is deleted and what is kept), the hand-over note with "Open Members & invites", the "I understand" checkbox and the terracotta "Delete my account" with an icon. |
| `legal_screen` | A readable text page (max width 720) with a section index on expanded. |
| *Members* (`company/presentation/members_screen.dart`) | The invite form card at the top (owner), pending invites (Resend / Revoke), then members with role pills and the owner's ⋮ (Make owner / collector, Remove, Leave). Collectors see a read-only list with a note. |
| *Splash* | The brand mark and a progress indicator, no copy beyond "Loading your ledger". |
| *More hub* (new) | As §4: profile card + sync row, then the Business / Team & company / Account groups. Sign out is a plain row and Delete account is a terracotta row with an icon. |

## 9. Role-visibility changes

**USER DECISION 2026-12-21 (deliberate change to B2 / D1 / D7):** the business-wide Dashboard figures become **owner-only**. Before this run collectors could see them, because `KpiGrid`, `InterestEarnedCard`, `CollectionsChart` and `ReceivableBreakdownCard` had no role check.

| Figure | Inventory | Before | After |
|---|---|---|---|
| Net disbursed KPI | TC-03 | both | **owner** (Business overview) |
| Sanctioned receivable KPI | TC-03 | both | **owner** |
| Total collected KPI | TC-03 | both | **owner** |
| Interest earned / principal recovered | TC-12 | both | **owner** |
| Collections chart | TC-13 | both | **owner** |
| Receivable breakdown (incl. "View overdue tracker →") | TC-14 | both | **owner** (collectors still reach `/overdue` through the Overdue KPI tile) |

- **Collectors see only today's work:** Due today, Collected today, Overdue (`effectiveOverdue`), Promised today, the due-today list, and the excess-review row (with collector copy).
- The TC-03 **Total overdue** figure stays visible to both roles as the Overdue tile.
- This is an app-level visibility gate (`currentRoleProvider`). Collectors can still read the underlying ledger under `firestore.rules`, so no rules change is needed. The same applies to Reports today (RA-01).
- **No other role gate changes.** TC-11 (excess review) stays visible to both roles, and every owner-only action stays owner-only.

## 10. CLAUDE.md impact

The "Responsive layout" section currently says `compact < 600dp: bottom NavigationBar (Dashboard · Calendar · Borrowers · Settings)`. It must become **Today · Calendar · Borrowers · More**. Also mention the More hub and that `/home?tab=settings` is an alias of More.

This edit is applied in **Sprint 3 Task 7** together with the Stitch project pointer (C8). **CLAUDE.md is not edited by this task.**
