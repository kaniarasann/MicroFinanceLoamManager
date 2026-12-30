# Nordic Ledger: functionality inventory

Run: `2026-12-21-nordic-ledger-ux-redesign-functionality-mind-map-and-decluttered-screens` · Sprint 1, Task 1.
Built by reading code only: `lib/core/routing/app_router.dart`, the 30 screens under `lib/features/*/presentation/screens/`, the widgets they compose under `presentation/widgets/` that carry buttons, menus or sheets, `lib/features/company/presentation/members_screen.dart` (the Members screen lives outside `screens/`) and `firebase/firestore.rules`.

This is the single input for the mind map (Task 2), the IA doc (Task 3) and the Stitch prompts. It is also the cross-check table (function → current screen → new home) required by A3.

## How to read this

- **Paths.** `feature › file.dart` means `lib/features/<feature>/presentation/screens/<file>.dart` for a screen, or `.../presentation/widgets/<file>.dart` for a widget (marked *w*). `L123` is a line in that file.
- **Roles.** `owner`, `collector` or `both`. They come from the `currentRoleProvider` / `isOwner` check in code. For owner-only writes, the rule in `firebase/firestore.rules` is cited as `rules L…`. `verify` means the gate is unclear or the planned home would change it. See the list at the end.
- **Proposed home.** This uses the planned navigation:
  - bottom nav **Today · Calendar · Borrowers · More**;
  - the More hub has the sections **Business** (owner), **Team & company** and **Account**;
  - the existing Settings content moves to the pushed route **`/settings/app`**;
  - Loan detail has the tabs **Overview / Schedule / History / Files**;
  - Borrower profile has the tabs **Loans / Promises / Files / Details**;
  - Vault home has the tabs **Year / Returns / Lenders**;
  - Record payment becomes **amount first + sticky Save + "More options"**.

  "Unchanged" means the route and screen stay as they are, reached from the new place named.

  **Source of truth:** the Section 2 "Proposed new home" column is copied from `ia-redesign.md` §5 (synced 2026-12-21, Sprint 1 attempt 2). Where §5 gives one home for an ID range, every row in the range carries that text. If the two ever disagree, §5 wins. Role tags were not changed by the sync.
- **Current tabs.** The home shell is `dashboard › home_screen.dart`, with `/home?tab=dashboard|today|calendar|borrowers|settings` (L35–41). Its destinations are Dashboard · Calendar · Borrowers · Settings (L43–62).

## Summary

**There are 212 functions** in 13 task groups, plus 31 route rows (R1–R31) in Section 1. Each function is one row in Section 2, with a unique ID. The counts were made by script from the role column of the Section 2 rows.

| Task group | Functions | owner | collector | both | verify |
|---|---:|---:|---:|---:|---:|
| Get started / access | 17 | 0 | 0 | 17 | 0 |
| Today's collections | 15 | 1 | 0 | 10 | 4 |
| Borrowers | 21 | 7 | 0 | 14 | 0 |
| Loans (upfront & interest) | 36 | 22 | 0 | 14 | 0 |
| Payments | 19 | 3 | 0 | 16 | 0 |
| Promises | 8 | 0 | 0 | 8 | 0 |
| Overdue & calendar | 14 | 0 | 0 | 14 | 0 |
| Vault (owner) | 26 | 26 | 0 | 0 | 0 |
| Reports & activity (owner) | 13 | 12 | 0 | 0 | 1 |
| Team & company | 12 | 6 | 0 | 6 | 0 |
| Settings & account | 12 | 0 | 0 | 12 | 0 |
| Notifications | 10 | 2 | 0 | 8 | 0 |
| Attachments | 9 | 1 | 0 | 8 | 0 |
| **Total** | **212** | **80** | **0** | **127** | **5** |

The 5 `verify` rows are TC-03, TC-12, TC-13 and TC-14, which are visible to both roles today but planned for the owner-only Business overview, and RA-01, which is owner-only by app gate with no rule. Section 4 lists them with 6 other items to check. If a row is added, re-count.

No function is collector-only. Every collector action is shared with owners.

---

## 1. Route inventory (`app_router.dart`)

Every `GoRoute` in `app_router.dart` (L372–576), with its guard.

| # | Route | Screen | Guard (code) | Roles | Proposed home |
|---|---|---|---|---|---|
| R1 | `/splash` | `splash/presentation/splash_screen.dart` | `appRedirect` auth / company loading (L251–269) | both | Unchanged |
| R2 | `/sign-in` | `auth › sign_in_screen.dart` | `AuthStage.signedOut` (L253) | both | Unchanged |
| R3 | `/mpin/setup` | `auth › mpin_setup_screen.dart` | `AuthStage.needsMpinSetup` (L254) | both | Unchanged |
| R4 | `/mpin` | `auth › mpin_unlock_screen.dart` | `AuthStage.locked` (L255) | both | Unchanged |
| R5 | `/onboarding/register` | `onboarding › register_company_screen.dart` | no company → here (L274); `companyArrivedRedirect` (L291) | both | Unchanged route. Reached by the no-company redirect, the Switch company sheet "Register new" (both roles) and, for owners, More › Team & company › Company settings sheet |
| R6 | `/onboarding/join` (`?code=`) | `onboarding › join_company_screen.dart` | reachable once unlocked | both | Unchanged route. Reached from Register, the Switch company sheet "Join another" (both roles) and, for owners, More › Team & company › Company settings sheet |
| R7 | `/join?code=` | (redirect only) | always → `/onboarding/join?code=` (L404–408, L260) | both | Unchanged |
| R8 | `/home?tab=` | `dashboard › home_screen.dart` (shell) | company ready | both | Shell becomes **Today · Calendar · Borrowers · More**. New `tab=more` (`AppRoutes.more`); `tab=dashboard` → Today; `tab=today` (`AppRoutes.dueToday`) keeps the digest scroll; `tab=settings` (`AppRoutes.settings`) stays as an alias → More |
| R9 | `/borrowers/:id` | `borrowers › borrower_profile_screen.dart` (wraps *w* `borrower_profile_view.dart`) | none (member) | both | Unchanged route; new tabbed profile |
| R10 | `/contracts/new` (`?borrowerId=`) | `contracts › create_contract_screen.dart` | redirect collector → home (L423–426); screen gate L238–239; rules L784 | owner | Unchanged; from the Today header **New loan** (owner, compact / medium), the expanded rail **FAB** (owner) and the Borrower profile **speed-dial FAB** › New loan (owner) |
| R11 | `/contracts/onboard` (`?borrowerId=`) | `contracts › onboard_contract_screen.dart` | no redirect; screen gate L322–323 ("Only owners can onboard loans."); rules L784 / L1303 | owner | Unchanged; from the Borrower profile overflow and the loan-kind toggle |
| R12 | `/contracts/:id` | `contracts › contract_detail_screen.dart` | none (member) | both | Unchanged route; SummaryHeader + NoticeStack + PrimaryActionBar + overflow + tabs **Overview / Schedule / History / Files** |
| R13 | `/contracts/:id/pay` | `payments › record_payment_sheet.dart` (`recordPaymentPage`, adaptive sheet / dialog) | none (member) | both | Unchanged route; amount first + sticky Save + **More options**; from the Loan detail PrimaryActionBar, Today / Calendar due row "Record", Overdue row and Borrower profile primary; dialog / side sheet (max 560) on expanded |
| R14 | `/contracts/:id/rollover` | `rollover › rollover_screen.dart` | redirect collector → loan (L453–457); screen gate L153 | owner | Unchanged; from Loan overflow › Roll over and Record payment › More options › "Roll over this loan" (owner); dialog / side sheet on expanded |
| R15 | `/contracts/:id/timeline` | `timeline › contract_timeline_screen.dart` | none (C-3, both) | both | Loan detail › **History** tab (timeline view); right pane on expanded; route kept for deep links |
| R16 | `/overdue` | `overdue › overdue_screen.dart` | none | both | Unchanged route; from the Today KPI tile **Overdue** and the Calendar header "Overdue tracker" link (the alert card is gone); list-detail on expanded |
| R17 | `/reports` | `reports › reports_screen.dart` | `reportsRedirect` owner only (L303, L478); screen gate L83–84; **no Firestore rule** (app gate) | owner | More › Business › **Reports** (owner; `reportsRedirect` kept) |
| R18 | `/activity` | `activity › activity_screen.dart` | redirect collector → home (L487–490); screen gate L115; rules activity read owner (rules L340) | owner | Today header bell (owner) and More › Business › **Activity**; list-detail on expanded |
| R19 | `/vault` | `vault › vault_home_screen.dart` | `vaultRedirect` (L309, L497); screen gate L107–108; rules owner (L1075–1265) | owner | More › Business › **Vault**; Today › Business overview › Vault card |
| R20 | `/vault/setup` | `vault › vault_set_up_screen.dart` | `vaultRedirect` (L504); screen L196 | owner | Unchanged; from the Vault home empty state "Set up Vault" and the Vault card "Set up" |
| R21 | `/vault/settings` | `vault › vault_settings_screen.dart` | `vaultRedirect` (L511); screen L64 | owner | Vault overflow › Vault settings |
| R22 | `/vault/lenders` | `vault › lenders_screen.dart` | `vaultRedirect` (L518); screen L61 | owner | Vault home › **Lenders** tab › "All lenders" |
| R23 | `/vault/lenders/:id` | `vault › lenders_screen.dart` (`lenderId`) | `vaultRedirect` (L525) | owner | Unchanged route; from the Vault home **Lenders** tab (lender list inline, tap a lender) and the lenders list |
| R24 | `/vault/lenders/:id/interest` | *w* `vault › lender_entry_sheet.dart` (`lenderInterestPage`) | `vaultRedirect` (L532) | owner | Unchanged; Lender detail and the lender-interest notification target |
| R25 | `/settings/members` | `company/presentation/members_screen.dart` | none (collectors read-only) | both | More › Team & company › **Members & invites** (collectors see "Members", read-only) |
| R26 | `/settings/mpin` | `settings › change_mpin_screen.dart` | none | both | More › Account › **Change MPIN** |
| R27 | `/settings/delete-account` | `settings › delete_account_screen.dart` | reachable without a company (L273) | both | More › Account › **Delete account** |
| R28 | `/legal/privacy` | `settings › legal_screen.dart` | every auth stage (L250) | both | More › Account › **Legal** sheet (Privacy policy · Terms of service, app version in the footer); the pre-auth sign-in and onboarding links are unchanged |
| R29 | `/legal/terms` | `settings › legal_screen.dart` | every auth stage (L250) | both | More › Account › **Legal** sheet (Privacy policy · Terms of service, app version in the footer); the pre-auth sign-in and onboarding links are unchanged |
| R30 | ~~`/dev/gallery`~~ | removed | — | — | **Removed** (2026-12-21): temporary Sprint-1 theme gallery and its debug-only app-bar icon deleted |
| R31 | *(new)* `/settings/app` | the existing `settings › settings_screen.dart` content | n/a | both | New pushed route from More › Account › **App settings** (also "Notifications & reminders" via a `section=` anchor, and the More header sync row). Hosts the existing Security, Notifications, Sync and About groups; the Vault, Reports and Company groups move to More |

Screens with no route:
- `attachments › attachment_viewer_screen.dart` is pushed with `Navigator` from *w* `attachment_tile.dart`.
- `payments › combined_payment_sheet.dart` opens through `showCombinedPaymentSheet`.
- `dashboard › dashboard_screen.dart`, `calendar › calendar_screen.dart`, `borrowers › borrowers_screen.dart` and `settings › settings_screen.dart` are shell tab bodies.
- `contracts › contract_placeholder_screen.dart` is **not referenced anywhere** (dead code; see Verify).

---

## 2. Function inventory

### 2.1 Get started / access (17)

| # | Function | Roles | Gate evidence | Current screen · route | Proposed new home |
|---|---|---|---|---|---|
| GS-01 | Sign in with Google ("Continue with Google") | both | pre-auth | `auth › sign_in_screen.dart` L59 · `/sign-in` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-02 | Open Privacy / Terms from the sign-in footer | both | pre-auth | *w* `auth › device_only_note.dart` L21 (`showLinks`) · `/sign-in` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-03 | Create a 4-digit MPIN (enter + confirm) | both | `needsMpinSetup` | `auth › mpin_setup_screen.dart` · `/mpin/setup` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-04 | Turn on fingerprint unlock at set-up ("Use fingerprint" / "Not now") | both | — | `mpin_setup_screen.dart` L201, L210 · `/mpin/setup` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-05 | Unlock the app with the MPIN | both | `locked` | `auth › mpin_unlock_screen.dart` (`PinPad`) · `/mpin` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-06 | Unlock with a fingerprint (pin-pad biometric key) | both | — | `mpin_unlock_screen.dart` · core `pin_pad.dart` L69 · `/mpin` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-07 | Forgot MPIN: sign in with Google again | both | — | `mpin_unlock_screen.dart` L147 · `/mpin` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-08 | Register a new company ("Create company & continue") | both | any signed-in user (becomes owner) | `onboarding › register_company_screen.dart` L117 · `/onboarding/register` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-09 | Go from Register to Join with a code | both | — | `register_company_screen.dart` L223 · `/onboarding/register` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-10 | Join a company with an invite code (enter, preview, Join) | both | invite accept is a transaction (online only) | `onboarding › join_company_screen.dart` L185 · *w* `invite_preview_card.dart` · `/onboarding/join` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-11 | Paste the invite code from the clipboard | both | — | `join_company_screen.dart` L250 · `/onboarding/join` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-12 | Open an invite deep link (`/join?code=`, also kept while locked) | both | `pendingInviteCodeProvider` (router L354–358) | router · `/join` → `/onboarding/join` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-13 | "Register a new company instead" from Join | both | — | `join_company_screen.dart` L202 · `/onboarding/join` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-14 | Switch Google account during onboarding (account chip "Switch" = sign out) | both | — | *w* `onboarding › account_chip.dart` L74 · register / join | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-15 | Open Privacy / Terms / Delete account from onboarding | both | — | *w* `onboarding › onboarding_account_links.dart` L24 · register / join | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-16 | Wait on the splash while the session and company load | both | `appRedirect` | `splash_screen.dart` · `/splash` | Unchanged (reached by the auth / company redirects R1–R7, not from the nav) |
| GS-17 | ~~Open the theme gallery (debug builds only)~~ **Removed** in Sprint 4 (route R30 and `theme_gallery_screen.dart` deleted) | both (debug) | `kDebugMode` (home L160) | `home_screen.dart` L161 app-bar icon · `/dev/gallery` | Unchanged: debug-only app-bar icon on Today |

### 2.2 Today's collections (15)

| # | Function | Roles | Gate evidence | Current screen · route | Proposed new home |
|---|---|---|---|---|---|
| TC-01 | Open the home dashboard (bottom-nav / rail destination) | both | — | `dashboard › home_screen.dart` L113–117 · `/home?tab=dashboard` | Nav **Today** |
| TC-02 | See the date header and the company / role line | both | — | `dashboard_screen.dart` `_Header` L266 · `home_screen.dart` L120–156 | Today header (date; company name, which opens the switcher) |
| TC-03 | See the headline KPIs (Net disbursed, Sanctioned receivable, Total collected, Total overdue) | **verify** | no role check (`KpiGrid`, dashboard L131) | *w* `dashboard › kpi_grid.dart` L32–58 · `/home` | Total overdue → KPI tile **Overdue** (both). Net disbursed / Sanctioned receivable / Total collected → **Business overview** (owner) |
| TC-04 | Tap the Total overdue KPI to open the Overdue tracker | both | — | `kpi_grid.dart` L58 → `/overdue` | KPI tile **Overdue** → `/overdue` (the alert card is merged into the tile) |
| TC-05 | Open the Overdue tracker from the overdue alert card (when total overdue > 0) | both | — | *w* `overdue_alert_card.dart` L36 (dashboard L134) → `/overdue` | KPI tile **Overdue** → `/overdue` (the alert card is merged into the tile) |
| TC-06 | See today's due and received amounts (Today due card) | both | — | *w* `today_due_card.dart` (dashboard L176) | KPI tiles **Due today**, **Collected today** |
| TC-07 | Filter the due-today list (All / Pending / Collected) | both | — | *w* `due_today_list.dart` L58–64 | Due-today list: filter chips, row tap opens the loan, row Call icon |
| TC-08 | Open a loan from a due-today row | both | — | *w* `due_row_card.dart` L63 → `/contracts/:id` | Due-today list: filter chips, row tap opens the loan, row Call icon |
| TC-09 | Call the borrower from a due row (number picker when several) | both | — | `due_row_card.dart` L129 | Due-today list: filter chips, row tap opens the loan, row Call icon |
| TC-10 | "View schedule": open the Calendar tab from the due list | both | — | `due_today_list.dart` L48 (dashboard L189) | Due-list header "View calendar" → the Calendar tab |
| TC-11 | Review loans with excess collected (Excess to review card → loan) | both | owner / collector copy differs (*w* `excess_review_card.dart` L54) | `excess_review_card.dart` L61 → `/contracts/:id` | **Excess-review row** above the KPI strip (both roles, role-specific copy; tap → loan, or a list when there are several) |
| TC-12 | See interest earned / principal recovered this month (interest companies only) | **verify** | no role check (`m.showsInterestEarned`, dashboard L156) | *w* `interest_earned_card.dart` | **Business overview** (owner) |
| TC-13 | View the collections chart (8W / 6M / 12M, 12M not on compact; tap for a tooltip) | **verify** | no role check (dashboard L167) | *w* `collections_chart.dart` L25–39 | **Business overview** (owner) |
| TC-14 | View the receivable breakdown and "View overdue tracker →" | **verify** | no role check (dashboard L168) | *w* `receivable_breakdown_card.dart` L72 | **Business overview** (owner) |
| TC-15 | Open the Vault from the dashboard Vault card (cash in hand, XIRR) or "Set up Vault" | owner | dashboard L163 `isOwner`; *w* `vault_card.dart` L39 | `vault_card.dart` L48, L81 → `/vault` or `/vault/setup` | Business overview › Vault card (owner, one `isOwner` check) |


### 2.3 Borrowers (21)

| # | Function | Roles | Gate evidence | Current screen · route | Proposed new home |
|---|---|---|---|---|---|
| BO-01 | Browse the borrower list | both | — | `borrowers › borrowers_screen.dart` · *w* `borrower_list_pane.dart` · `/home?tab=borrowers` | Nav **Borrowers** list (search, filter chips); each row carries only a small reliability score pill |
| BO-02 | Search borrowers by name or phone (any of their numbers), or by a phone-book contact (contacts button; no contacts permission; a pick that outlasts the auto-lock is kept); clear the search | both | — | `borrower_list_pane.dart` L71 (`_searchByContact`), `borrower_providers.dart` L102 (`matchesBorrowerQuery`) | Nav **Borrowers** list (search, filter chips); each row carries only a small reliability score pill |
| BO-03 | Filter borrowers (All / Active only / Due this week / Overdue) | both | — | `borrower_list_pane.dart` L190 | Nav **Borrowers** list (search, filter chips); each row carries only a small reliability score pill |
| BO-04 | Open a borrower profile (pushed on compact; 40/60 split on expanded) | both | — | `borrowers_screen.dart` L30–36 → `/borrowers/:id` | List → profile (pushed on compact / medium, 40/60 split on expanded) |
| BO-05 | Add a borrower ("Add borrower"; empty-state action) | owner | `borrower_list_pane.dart` L49, L66, L134; rules L496 | `borrower_list_pane.dart` L69, L137 → *w* `borrower_form.dart` sheet | Borrowers list header primary **Add borrower** (owner) and the empty state |
| BO-06 | Add / remove extra phone numbers and pick from contacts in the borrower form | owner | form opened by owner-only entries; rules L496, L501 | `borrower_form.dart` L373, L486 · core `phone_field.dart` L81 | Borrower form sheet |
| BO-07 | Capture the location while adding a borrower ("Use current location", try again, clear) | owner | owner-only form | *w* `location_capture_field.dart` L95–136 | Borrower form sheet |
| BO-08 | Save / cancel the borrower form | owner | `FormGate` L537 | `borrower_form.dart` L537, L552 | Borrower form sheet |
| BO-09 | Edit borrower details (profile overflow) | owner | `borrower_profile_view.dart` L407; rules L501 | `borrower_profile_view.dart` L415 · `/borrowers/:id` | Profile overflow › Edit details / Archive (owner) |
| BO-10 | Archive a borrower (overflow + confirm; blocked while loans are active) | owner | L407; rules L501 | `borrower_profile_view.dart` L420, L288 · `/borrowers/:id` | Profile overflow › Edit details / Archive (owner) |
| BO-11 | Call the borrower (number picker when several) | both | — | `borrower_profile_view.dart` L536 · *w* `borrower_number_picker.dart` | Profile **speed-dial FAB** › Call / WhatsApp (both roles; the "which number?" picker when the borrower has other phones) |
| BO-12 | WhatsApp the borrower a reminder message | both | — | `borrower_profile_view.dart` L542 | Profile **speed-dial FAB** › Call / WhatsApp (both roles; the "which number?" picker when the borrower has other phones) |
| BO-13 | See the borrower's stat tiles and standing pill | both | — | `borrower_profile_view.dart` `_StatTiles`, `StandingPill` L397 | SummaryHeader: total outstanding, standing pill |
| BO-14 | View the reliability score (expand the card; "How is it calculated?" explainer) | both | — | *w* `reliability_card.dart` L48, L158 · *w* `reliability_explainer.dart` | Profile **reliability score card** below the SummaryHeader (score, band, last 5 payment outcomes) → "How is this calculated?" explainer |
| BO-15 | Switch profile lists (Active / Ledger / Closed / Cancelled) | both | — | `borrower_profile_view.dart` L152–178 | **Loans** tab (Active list, closed / cancelled collapsed under "Closed loans (n)", a "Ledger" segment) |
| BO-16 | Open a loan from an active / closed / cancelled loan card | both | — | *w* `active_contract_card.dart` L47 · *w* `closed_contract_card.dart` L38 | **Loans** tab (Active list, closed / cancelled collapsed under "Closed loans (n)", a "Ledger" segment) |
| BO-17 | Open the successor loan from a rolled-over closed card | both | — | `closed_contract_card.dart` L89 | **Loans** tab (Active list, closed / cancelled collapsed under "Closed loans (n)", a "Ledger" segment) |
| BO-18 | See recent receipts | both | — | `borrower_profile_view.dart` `_Receipts` L182 | Loans tab footer "Recent receipts" |
| BO-19 | Set or update the borrower's location from the profile (permission / app settings / location settings) | both | `borrower_location_row.dart` L102 `isMember`; rules L508–511 (any member, location only) | *w* `borrower_location_row.dart` L82–90, L170 | **Details** tab › Location (set or update, Directions); Directions also in the overflow |
| BO-20 | Get directions to the borrower | both | — | `borrower_location_row.dart` L163 | **Details** tab › Location (set or update, Directions); Directions also in the overflow |
| BO-21 | See reliability in the loan form ("View details" → profile) | owner | inside the owner-only create / onboard forms | *w* `reliability_summary_card.dart` L38, L101 (create L292–304) | Loan form (unchanged) |

### 2.4 Loans (upfront & interest) (36)

| # | Function | Roles | Gate evidence | Current screen · route | Proposed new home |
|---|---|---|---|---|---|
| LO-01 | Add a loan (one entry for new and existing loans: dashboard "Add loan", expanded rail FAB, borrower profile "Add loan"); a step-by-step flow, page 1 asks New loan or Existing loan | owner | dashboard L129; home L170; profile L559; router L423; rules L784 | `dashboard_screen.dart` · `home_screen.dart` · `borrower_profile_view.dart` → `/contracts/new` (`create_contract_screen.dart`, `StepFlow`) | Today header **Add loan** (owner, compact / medium), the expanded rail **FAB** "Add loan" (owner), Borrower profile **FAB** › Add loan (owner) |
| LO-02 | Choose "New loan" or "Existing loan" on page 1 of Add loan (asks first when switching would drop typed values) | owner | owner-only screens | `loan_type_choice.dart` · `create_contract_screen.dart` · `onboard_contract_screen.dart` | Add loan › page 1 "What are you adding?" |
| LO-03 | Choose Upfront or Interest loan (contract-kind toggle) | owner | — | `create_contract_screen.dart` ContractKindToggle | Create / Onboard loan screens (unchanged) |
| LO-04 | Choose / change / create the borrower in the loan form (picker sheet, "New borrower") | owner | — | *w* `contracts › borrower_card.dart` L82, L88 · *w* `borrower_picker_sheet.dart` | Create / Onboard loan screens (unchanged) |
| LO-05 | Enter the upfront terms (amount presets, upfront interest, summary) | owner | — | *w* `loan_amount_fields.dart` L70 · *w* `loan_summary_card.dart` | Create / Onboard loan screens (unchanged) |
| LO-06 | Set the schedule (frequency, collection day / pair days, start date, tenure) | owner | — | *w* `frequency_picker.dart` L48 · *w* `collection_day_picker.dart` L85–263 · *w* `date_field.dart` L54 | Create / Onboard loan screens (unchanged) |
| LO-07 | Enter the interest-loan terms (rate, repayment style, principal per period, schedule) | owner | — | `create_contract_screen.dart` `InterestTermsFields`, `InterestScheduleFields` | Create / Onboard loan screens (unchanged) |
| LO-08 | Pick the "Paid out from" Vault account on a disbursement | owner | *w* `vault › account_picker_field.dart` L24–26 (owners with a Vault) | `create_contract_screen.dart` `AccountPickerField` | Create / Onboard loan screens (unchanged) |
| LO-09 | Name the loan, choose a purpose chip, add notes | owner | — | `create_contract_screen.dart` L393 · `LoanNameField` | Create / Onboard loan screens (unchanged) |
| LO-10 | Create and disburse the loan | owner | `FormGate`; rules L784 | `create_contract_screen.dart` L506 · `/contracts/new` | Create / Onboard loan screens (unchanged) |
| LO-11 | Onboard an existing loan (step pages: original loan, schedule with the number of installments, collected so far, as of today, details, review) | owner | screen L323; rules L784, L1303 | `onboard_contract_screen.dart` · `/contracts/onboard` | Add loan › page 1 › Existing loan (the profile ⋮ item was removed, 2026-12-30) |
| LO-12 | Add / edit / remove past payments while onboarding; "Fill from schedule"; confirm "Replace the payments?" | owner | rules `onboardingTx` L1394 | *w* `past_payments_section.dart` L152–260 · *w* `past_payment_sheet.dart` · `onboard_contract_screen.dart` L199 | Create / Onboard loan screens (unchanged) |
| LO-13 | Open a loan's detail (header, status, figures) | both | — | `contracts › contract_detail_screen.dart` · *w* `contract_header_card.dart` · `/contracts/:id` | Loan detail **SummaryHeader** + **Overview** tab |
| LO-14 | Filter schedule rows (All / Missed / Upcoming / Paid) | both | — | `contract_detail_screen.dart` L649–664 | **Schedule** tab filter chips |
| LO-15 | Open the loan timeline (app-bar icon; full screen on compact / medium; right pane on expanded; close) | both | router L462 (C-3) | `contract_detail_screen.dart` L211–216, L110 · `/contracts/:id/timeline` | **History** tab (timeline view); on expanded the timeline stays the right pane; `/contracts/:id/timeline` is kept for deep links |
| LO-16 | Explore the timeline (tap a balance marker or an entry; follow a linked entry) | both | — | *w* `timeline › loan_timeline_view.dart` L110, L145 · *w* `timeline_entry_tile.dart` L152 | **History** tab (timeline view); on expanded the timeline stays the right pane; `/contracts/:id/timeline` is kept for deep links |
| LO-17 | Reschedule an overdue installment (upfront loans) | both | detail L344 (active and has an installment doc); rules installments L1337 member, tx `reschedule` L1416 | *w* `installment_row_card.dart` L197 → *w* `reschedule_sheet.dart` | Schedule tab › overdue row "Reschedule" (upfront); also overflow › Reschedule (upfront only), which opens the Schedule tab filtered to Missed |
| LO-18 | Rename a loan | owner | `canRename` L189–193; rules L790 | `contract_detail_screen.dart` L246 → *w* `rename_loan_dialog.dart` | Loan overflow › Rename / Reverse opening balance / Cancel loan (owner, current `can…` gates) |
| LO-19 | Change the interest rate (overflow, and "Change rate" on Rate history) | owner | `canChangeRate` L180–186; L859; rules contractEvents L918 | `contract_detail_screen.dart` L252, L860 · *w* `interest_rate_history_card.dart` L48 → *w* `interest_rate_change_sheet.dart` | Overflow › Change rate (owner, interest, active); Overview › Rate history "Change rate" |
| LO-20 | Act on an overdue interest period: Keep as overdue / Waive / Add to principal / Defer to closing | owner | detail L904–908; rules L918 | *w* `interest_period_card.dart` L186 → *w* `interest_owner_action_sheet.dart` L182–204 | Schedule tab (interest periods) › overdue period "Actions" (owner); also overflow › Interest actions |
| LO-21 | Undo an interest event (writes an `eventReversal`) | owner | `canUndo` L744–747; rules L918 | *w* `interest_events_card.dart` L90 → *w* `undo_interest_event_dialog.dart` | History tab › Interest events › Undo (owner) |
| LO-22 | View the rate history and interest events | both | — | `interest_rate_history_card.dart` · `interest_events_card.dart` (detail L857–873) | Overview › Rate history; History › Interest events |
| LO-23 | Reverse the opening balance (onboarded loans) | owner | `canReverseOpening` L156–160; rules tx L1416 (owner unless payment / reschedule) | `contract_detail_screen.dart` L258 → *w* `payments › reverse_opening_dialog.dart` | Loan overflow › Rename / Reverse opening balance / Cancel loan (owner, current `can…` gates) |
| LO-24 | Cancel a standard loan (the dialog explains when it is blocked) | owner | `canCancelLoan` L175–179; rules L790 | `contract_detail_screen.dart` L274 → *w* `payments › cancel_loan_dialog.dart` | Loan overflow › Rename / Reverse opening balance / Cancel loan (owner, current `can…` gates) |
| LO-25 | Cancel an onboarded loan / "Finish cancelling" | owner | `canCancel` L164–170; banner button L512; rules L790 | `contract_detail_screen.dart` L264, L514 → *w* `cancel_onboarded_dialog.dart` | Overflow › Cancel onboarded loan; NoticeStack N3 "Finish cancelling" (owner) |
| LO-26 | Add the missing onboarding payment (enabled once the snapshot is server-confirmed) | owner | L592 (owner, active, `cap > 0`); rules L1394 | `contract_detail_screen.dart` L594 → *w* `payments › add_onboarding_payment_sheet.dart` | NoticeStack N6 action "Add missing payment" (owner) |
| LO-27 | Open Rollover from Record payment (the "Rollover" tab toggle and the "Roll over this loan" tile) | owner | record_payment_sheet L446, L619 | `record_payment_sheet.dart` L447–461, L632 → `/contracts/:id/rollover` | Overflow › Roll over (owner); Record payment › More options › "Roll over this loan" (owner); `/contracts/:id/rollover` (dialog / side sheet on expanded) |
| LO-28 | Roll over a loan (review the settlement, "Confirm rollover") | owner | router L453; screen L153; rules L784 | `rollover › rollover_screen.dart` L312 · *w* `rollover_settlement_card.dart` · `/contracts/:id/rollover` | Overflow › Roll over (owner); Record payment › More options › "Roll over this loan" (owner); `/contracts/:id/rollover` (dialog / side sheet on expanded) |
| LO-29 | Open the linked loan from a rollover banner ("Rolled over → / from") | both | — | *w* `rollover › rollover_link_banner.dart` L39 | NoticeStack N1 / N2 / I1 |
| LO-30 | See the interest-loan summary tiles and the "Next due" card | both | — | `contract_detail_screen.dart` L770, L817–833 | SummaryHeader (balance, next due, status line, onboarded pill, previous ref, waived line) |
| LO-31 | See the footer status ("Immediate action · Collect", "Next due", "Overdue", "Promised", "Outstanding") | both | — | `contract_detail_screen.dart` L666–726, L983–1011 | SummaryHeader (balance, next due, status line, onboarded pill, previous ref, waived line) |
| LO-32 | See the auto-extension / interest explainer notes | both | — | detail L316, L846 | Overview › "How this loan works" (collapsed): N11 / I9 |
| LO-33 | See the cancelled / closed state notes | both | — | detail L305, L774, L811 | NoticeStack |
| LO-34 | See the onboarding-sync status (finishing / incomplete / overshoot / cancel unfinished) | both | detail L497–610 | `contract_detail_screen.dart` | NoticeStack |
| LO-35 | See overdue / excess banners on the loan | both | detail L614–647, L784–807 | `contract_detail_screen.dart` | NoticeStack |
| LO-36 | See the onboarded pill, previous ref and waived line in the header | both | *w* `contract_header_card.dart` L76–96, L140 | `contract_header_card.dart` | SummaryHeader (balance, next due, status line, onboarded pill, previous ref, waived line) |

### 2.5 Payments (19)

| # | Function | Roles | Gate evidence | Current screen · route | Proposed new home |
|---|---|---|---|---|---|
| PA-01 | Record a payment on one loan | both | rules tx L1413–1416 (`payment` by any member), contracts L807 collector branch | `payments › record_payment_sheet.dart` · `/contracts/:id/pay`. Entry points: loan footer "Record repayment" (detail L719), due row "Record" (*w* `due_row_card.dart` L117), active card "Record ₹X" (*w* `active_contract_card.dart` L102), overdue "Record" (*w* `overdue_actions.dart` L70) | Loan detail **PrimaryActionBar**; Today / Calendar due row "Record"; Borrower profile primary; Overdue row primary |
| PA-02 | Collect on a specific overdue installment ("Collect ₹X") | both | detail L343 (active) | *w* `installment_row_card.dart` L191 → `/contracts/:id/pay` | Schedule tab › overdue row "Collect ₹X" |
| PA-03 | Pick a quick amount: Full due / Partial / Advance / Close loan (upfront) | both | — | `record_payment_sheet.dart` L507–550 | Record payment quick-fill chips (**Due**, **Full balance**, plus the kind-specific chips: Partial / Advance for upfront; Interest only / Interest + principal for interest) |
| PA-04 | Pick a quick amount: Interest only / Interest + principal / Close loan (interest) | both | — | `record_payment_sheet.dart` L886–915 | Record payment quick-fill chips (**Due**, **Full balance**, plus the kind-specific chips: Partial / Advance for upfront; Interest only / Interest + principal for interest) |
| PA-05 | Settle for less and waive the rest on a close | owner | `showWaive` L393, L798; rules tx (waiver owner) L1416 | `record_payment_sheet.dart` L554–568, L919–933 → `_confirmWaiver` | Record payment › More options › Settle and waive the rest (owner) |
| PA-06 | Back-date the collection date (up to `maxBackdateDays`) | both | — | `record_payment_sheet.dart` L702 · combined L415 | Record payment › **More options** (Date, Mode, Account (owner), Reference + note) |
| PA-07 | Choose the payment mode (Cash / UPI / Bank) | both | — | *w* `payment_mode_selector.dart` L56 (record L716, combined L429) | Record payment › **More options** (Date, Mode, Account (owner), Reference + note) |
| PA-08 | Choose the "Into account" Vault account | owner | *w* `account_picker_field.dart` L24–26 (owners with a Vault; collectors stamp silently) | record L722 · combined L434 | Record payment › **More options** (Date, Mode, Account (owner), Reference + note) |
| PA-09 | Add a reference and an internal note | both | — | `record_payment_sheet.dart` pay_reference, pay_note | Record payment › **More options** (Date, Mode, Account (owner), Reference + note) |
| PA-10 | See the live split / after-payment preview (interest split; "After this: …") | both | — | `record_payment_sheet.dart` L610 · *w* `interest_split_card.dart` | Record payment one-line split summary (it expands to the full split card) |
| PA-11 | See the late-payment note on a rolled-over loan | both | — | `record_payment_sheet.dart` L466 | Record payment notice line under the loan line |
| PA-12 | Save the payment (sticky Save; `FormGate`) | both | — | `record_payment_sheet.dart` L647, L984 | Sticky Save bar / close |
| PA-13 | Share the receipt after saving (WhatsApp / SMS / Done) | both | — | *w* `receipt_share_panel.dart` L125–151 | Success state with Share receipt (WhatsApp / SMS / Done) |
| PA-14 | Record one combined payment split across 2+ active loans | both | `combinedEligible` (≥ 2 active), profile L546 comment "Owners and collectors" | `borrower_profile_view.dart` L553 · `due_row_card.dart` L166 ("Pay all N loans") → `payments › combined_payment_sheet.dart` | Borrower profile primary "Record payment", which becomes **"Record payment · n loans"** when there are ≥ 2 active loans; Today / Calendar due row "Pay all n loans" |
| PA-15 | Use the suggested split or edit the per-loan amounts | both | — | `combined_payment_sheet.dart` L491, L709 | Combined payment sheet |
| PA-16 | Share the combined receipt from the snackbar | both | — | `combined_payment_sheet.dart` L293–299 | Success state with Share receipt (WhatsApp / SMS / Done) |
| PA-17 | View the loan's payment ledger | both | — | *w* `payment_ledger_list.dart` (detail L356) | Loan detail **History** tab › Payments |
| PA-18 | Reverse a payment or a waiver (with a reason) | owner | `canReverse` detail L359; dialog L126–190; rules tx L1416 | `payment_ledger_list.dart` L227 → *w* `reverse_payment_dialog.dart` | History tab › payment row "Reverse" (owner); overflow › Reverse a payment (owner), which opens the History tab with the Reverse buttons in view |
| PA-19 | Close the Record payment sheet / dialog | both | — | `record_payment_sheet.dart` L431, L845 · combined L399 | Sticky Save bar / close |

### 2.6 Promises (8)

| # | Function | Roles | Gate evidence | Current screen · route | Proposed new home |
|---|---|---|---|---|---|
| PR-01 | Record a promise to pay from the loan detail | both | *w* `contract_promise_section.dart` L69–80 (active, something promisable); rules promises L1011 member | `contract_promise_section.dart` L76 → *w* `promise_sheet.dart` | Loan overflow › Promise to pay (when promisable) |
| PR-02 | Record a promise from a due-today / calendar row (handshake icon) | both | `showPromise` flag | `due_row_card.dart` L149 | Today / Calendar due row handshake icon; Overdue row |
| PR-03 | Record a promise from the overdue tracker | both | — | *w* `overdue_actions.dart` L83 | Today / Calendar due row handshake icon; Overdue row |
| PR-04 | Fill in the promise (amount, date within 7 days, reason chips) and save | both | 7-day window and one-open rule enforced client-side | `promise_sheet.dart` L315–432 | Promise sheet |
| PR-05 | View the open promise on a loan (amount, date, reason, recorder, collected) | both | — | *w* `promise_card.dart` (section L52) | Loan NoticeStack (open promise card with Withdraw); Borrower profile **Promises** tab (with Withdraw) |
| PR-06 | Withdraw a promise | both (owner, or the member who recorded it) | `canWithdraw = isOwner || uid == open.recordedBy` (section L49); mirrored in `firestore.rules` (promise `withdrawal` create: recorder or owner, L982–998) | `promise_card.dart` L109 → *w* `withdraw_promise_dialog.dart` | Loan NoticeStack (open promise card with Withdraw); Borrower profile **Promises** tab (with Withdraw) |
| PR-07 | Open promises due today from the dashboard Promises card (1 → loan; several → list sheet) | both | dashboard L139 (both roles) | *w* `dashboard › promises_card.dart` L133–156 · *w* `due_today_promises_list.dart` | KPI tile **Promised today** → 1 promise opens the loan; several open a list sheet |
| PR-08 | Open a promised loan from the overdue tracker's "Promised · N" group | both | — | `overdue_screen.dart` L159–178 · *w* `promised_loan_card.dart` | Overdue tracker "Promised · N" group |

### 2.7 Overdue & calendar (14)

| # | Function | Roles | Gate evidence | Current screen · route | Proposed new home |
|---|---|---|---|---|---|
| OC-01 | Open the Overdue tracker | both | — | `overdue › overdue_screen.dart` · `/overdue` | Today KPI tile **Overdue**; Calendar header "Overdue tracker" link (the alert card is gone) |
| OC-02 | See the overdue summary (counts, amount, risk) | both | — | *w* `overdue_summary_cards.dart` | Overdue tracker (unchanged; list-detail on expanded) |
| OC-03 | Filter overdue loans (All / Critical >3 days / Recent 1–3 days) | both | — | `overdue_screen.dart` L121–124 | Overdue tracker (unchanged; list-detail on expanded) |
| OC-04 | Open an overdue loan (pushed, or the split detail pane on expanded) | both | — | `overdue_screen.dart` L150 · *w* `overdue_loan_card.dart` L36 · *w* `overdue_detail_pane.dart` | Overdue tracker (unchanged; list-detail on expanded) |
| OC-05 | Call the borrower from an overdue loan | both | — | `overdue_actions.dart` L35 | Overdue tracker (unchanged; list-detail on expanded) |
| OC-06 | WhatsApp the borrower from an overdue loan | both | — | `overdue_actions.dart` L51 | Overdue tracker (unchanged; list-detail on expanded) |
| OC-07 | Record a payment from an overdue loan | both | — | `overdue_actions.dart` L70 → `/contracts/:id/pay` | Overdue tracker (unchanged; list-detail on expanded) |
| OC-08 | "Open loan schedule" from the overdue detail pane | both | — | `overdue_detail_pane.dart` L101 | Overdue tracker (unchanged; list-detail on expanded) |
| OC-09 | Open the Calendar (month grid, legend) | both | — | `calendar › calendar_screen.dart` · `/home?tab=calendar` | Nav **Calendar** (unchanged) |
| OC-10 | Select a day and see its agenda | both | — | *w* `month_grid.dart` L40 · *w* `day_agenda.dart` | Nav **Calendar** (unchanged) |
| OC-11 | Go to the previous / next month | both | — | `calendar_screen.dart` L215, L235 | Nav **Calendar** (unchanged) |
| OC-12 | Switch Month / List mode | both | — | `calendar_screen.dart` L245–249 | Nav **Calendar** (unchanged) |
| OC-13 | Select a day from the list header (expanded) | both | — | `calendar_screen.dart` L141, `day_agenda.dart` L51 | Nav **Calendar** (unchanged) |
| OC-14 | Act on an agenda row (Record, Call, Promise, Pay all, open loan; same as `DueRowCard`) | both | — | `day_agenda.dart` L100 → `due_row_card.dart` | Nav **Calendar** (unchanged) |

### 2.8 Vault (owner) (26)

All rows: owner. Gates: `vaultRedirect` (router L309), screen guards (vault home L107, settings L63, set-up L196, lenders L60), `vault_card.dart` L39, `vault_settings_group.dart` L21; rules owner-only on every `vault*` collection (L1069–1275).

| # | Function | Roles | Current screen · route | Proposed new home |
|---|---|---|---|---|
| VA-01 | Open the Vault (Settings › Vault tile; dashboard Vault card) | owner | *w* `settings › vault_settings_group.dart` L39 · `vault_card.dart` L48 → `/vault` | More › Business › Vault; Today › Business overview › Vault card |
| VA-02 | Start Vault set-up ("Set up Vault" prompt / tile / card) | owner | `vault_home_screen.dart` L426 · `vault_card.dart` L81 → `/vault/setup` | Vault home empty state "Set up Vault"; Vault card "Set up" |
| VA-03 | Set up: start date, opening cash and capital | owner | `vault › vault_set_up_screen.dart` | `/vault/setup` (unchanged) |
| VA-04 | Set up: add / remove a bank account (max 10), make it the default | owner | `vault_set_up_screen.dart` L373, L492, L497 | `/vault/setup` (unchanged) |
| VA-05 | Set up: "Start Vault" (save) / close | owner | `vault_set_up_screen.dart` L317, L172 | `/vault/setup` (unchanged) |
| VA-06 | See cash in hand and every account balance | owner | *w* `vault_cash_card.dart` · *w* `vault_accounts_card.dart` | Vault home hero (cash in hand + total) and the Accounts card (tap an account to scope) |
| VA-07 | Select an account to scope the year figures | owner | `vault_accounts_card.dart` L84 | Vault home hero (cash in hand + total) and the Accounts card (tap an account to scope) |
| VA-08 | Switch the financial year | owner | *w* `vault_fy_switcher.dart` L62 (app bar) | Vault home header FY picker |
| VA-09 | View the year figures (by type, labelled rows) | owner | *w* `vault_year_card.dart` | **Year** tab (labelled rows, entries list with filters, loan rows → loan) |
| VA-10 | View the XIRR returns and "How is this calculated?" | owner | *w* `vault_xirr_panel.dart` L75 · *w* `vault_xirr_explainer.dart` | **Returns** tab (XIRR + explainer) |
| VA-11 | View the lenders summary → "View" all lenders | owner | *w* `lender_summary_card.dart` L92 → `/vault/lenders` | **Lenders** tab: the lender list inline (tap → `/vault/lenders/:id`), "Add lender", "All lenders" → `/vault/lenders` |
| VA-12 | Add an entry (Expense / Capital added / Owner withdrawal; category) | owner | `vault_home_screen.dart` L359 → *w* `vault_entry_sheet.dart` | Vault home primary **Add entry** |
| VA-13 | Transfer between accounts (swap from / to) | owner | `vault_home_screen.dart` L368 → *w* `vault_transfer_sheet.dart` L145 | Vault overflow › Transfer / Reverse an entry / Export statement / Vault settings. VA-14 also on a Year-tab entry row tap |
| VA-14 | Reverse a Vault entry (tap a reversible entry → reversal sheet) | owner | `vault_home_screen.dart` L185 · *w* `vault_reversal_sheet.dart` | Vault overflow › Transfer / Reverse an entry / Export statement / Vault settings. VA-14 also on a Year-tab entry row tap |
| VA-15 | Open a loan from a Vault loan row | owner | `vault_home_screen.dart` L381 → `/contracts/:id` | **Year** tab (labelled rows, entries list with filters, loan rows → loan) |
| VA-16 | Filter entries by account / type | owner | *w* `vault_entries_section.dart` L53–72 | **Year** tab (labelled rows, entries list with filters, loan rows → loan) |
| VA-17 | Export the FY statement (Share CSV / Share PDF) | owner | *w* `vault_export_bar.dart` L90–103 | Vault overflow › Transfer / Reverse an entry / Export statement / Vault settings. VA-14 also on a Year-tab entry row tap |
| VA-18 | Open Vault settings ("Manage") | owner | `vault_home_screen.dart` L234 → `/vault/settings` | Vault overflow › Transfer / Reverse an entry / Export statement / Vault settings. VA-14 also on a Year-tab entry row tap |
| VA-19 | Add a bank account / edit an account | owner | `vault_settings_screen.dart` L208, L278 → *w* `vault_account_sheet.dart` | `/vault/settings` (unchanged) |
| VA-20 | Make a bank the default / pick the default bank | owner | `vault_settings_screen.dart` L282, L328 → *w* `vault_default_bank_sheet.dart` | `/vault/settings` (unchanged) |
| VA-21 | Archive a bank account | owner | `vault_settings_screen.dart` L286 → *w* `vault_archive_sheet.dart` | `/vault/settings` (unchanged) |
| VA-22 | Change the Vault start date | owner | `vault_settings_screen.dart` L382 → *w* `vault_start_date_sheet.dart` | `/vault/settings` (unchanged) |
| VA-23 | Correct the opening capital | owner | `vault_settings_screen.dart` L446 → *w* `vault_correct_opening_sheet.dart` | `/vault/settings` (unchanged) |
| VA-24 | Add an expense category | owner | `vault_settings_screen.dart` L491 → *w* `vault_category_sheet.dart` | `/vault/settings` (unchanged) |
| VA-25 | Lenders: list, "Add lender", open a lender, edit a lender | owner | `lenders_screen.dart` L233, L240 · *w* `lender_edit_button.dart` L19 → *w* `lender_form_sheet.dart` · `/vault/lenders`, `/vault/lenders/:id` | **Lenders** tab: the lender list inline (tap → `/vault/lenders/:id`), "Add lender", "All lenders" → `/vault/lenders` |
| VA-26 | Lender entries: Record interest, Repay principal, Money received; reverse a lender entry | owner | *w* `lender_detail_view.dart` L215, L244–265 → *w* `lender_entry_sheet.dart` · `/vault/lenders/:id/interest` | Lender detail (unchanged) |

### 2.9 Reports & activity (owner) (13)

| # | Function | Roles | Gate evidence | Current screen · route | Proposed new home |
|---|---|---|---|---|---|
| RA-01 | Open Reports (Settings › Reports) | **verify** (owner by app gate only) | `reportsRedirect` router L303; screen L84; *w* `reports_settings_group.dart` L19; **no Firestore rule** (router comment L476–477) | `reports_settings_group.dart` L30 → `/reports` | More › Business › **Reports** (owner; the screen is unchanged) |
| RA-02 | Pick the report range (Today / This month / Last month / Custom From–To) | owner | screen gate | *w* `report_range_card.dart` L65–102 | More › Business › **Reports** (owner; the screen is unchanged) |
| RA-03 | Choose report sections | owner | — | *w* `report_sections_card.dart` L47 | More › Business › **Reports** (owner; the screen is unchanged) |
| RA-04 | Preview the report | owner | — | *w* `report_preview_card.dart` | More › Business › **Reports** (owner; the screen is unchanged) |
| RA-05 | Export Excel / Export PDF (share sheet, nothing uploaded) | owner | — | *w* `report_export_bar.dart` L85, L99 | More › Business › **Reports** (owner; the screen is unchanged) |
| RA-06 | Retry when Reports cannot load ("Try again") | owner | — | `reports_screen.dart` L112 | More › Business › **Reports** (owner; the screen is unchanged) |
| RA-07 | Open Activity from the header bell (unread badge) | owner | *w* `activity_bell.dart` L23; home L159, L180; router L487; rules L340 | `activity_bell.dart` L45 → `/activity` | Today header bell (owner); More › Business › **Activity** |
| RA-08 | Filter activity by category | owner | — | *w* `activity_filter_bar.dart` L77–80 | Activity screen (unchanged; list-detail on expanded) |
| RA-09 | Filter activity by date range / person | owner | — | `activity_filter_bar.dart` L94–135 | Activity screen (unchanged; list-detail on expanded) |
| RA-10 | Open an activity entry (detail pane on expanded, pushed page otherwise) | owner | — | `activity_screen.dart` L278 · *w* `activity_detail_pane.dart` | Activity screen (unchanged; list-detail on expanded) |
| RA-11 | Open the loan / borrower from an activity entry | owner | — | `activity_detail_pane.dart` L168, L181 | Activity screen (unchanged; list-detail on expanded) |
| RA-12 | Mark all read | owner | screen L50, L115 | `activity_screen.dart` L180 | Activity screen (unchanged; list-detail on expanded) |
| RA-13 | Load more activity | owner | — | `activity_screen.dart` L304 | Activity screen (unchanged; list-detail on expanded) |

### 2.10 Team & company (12)

| # | Function | Roles | Gate evidence | Current screen · route | Proposed new home |
|---|---|---|---|---|---|
| TM-01 | Switch the active company (header company name; Settings company tile) | both | — | `home_screen.dart` L126 · *w* `company_settings_group.dart` L58 → *w* `company_switcher_sheet.dart` L47 | More › Switch company; the Today header company name |
| TM-02 | Join another company from the switcher | both | — | `company_switcher_sheet.dart` L61 → `/onboarding/join` | Switch company sheet |
| TM-03 | Register a new company from the switcher | both | — | `company_switcher_sheet.dart` L71 → `/onboarding/register` | Switch company sheet |
| TM-04 | Join another company with a code (Settings tile) | both | — | `company_settings_group.dart` L80 → `/onboarding/join` | Owner: More › Company settings sheet. Collector: the Switch company sheet (Join another / Register new) |
| TM-05 | Register a new company (Settings tile) | both | — | `company_settings_group.dart` L86 → `/onboarding/register` | Owner: More › Company settings sheet. Collector: the Switch company sheet (Join another / Register new) |
| TM-06 | Rename the company | owner | `company_settings_group.dart` L60; rules companies update owner L216 | `company_settings_group.dart` L66 → *w* `company_name_dialog.dart` | More › Company settings › Rename (owner) |
| TM-07 | View members ("Members" for collectors, read-only) | both | `company_settings_group.dart` L71; `members_screen.dart` L298 note; rules members read L394 | `company_settings_group.dart` L74 → `members_screen.dart` · `/settings/members` | More › Members & invites (`/settings/members`, unchanged) |
| TM-08 | Invite a staff member (name, mobile, role; send via WhatsApp / SMS / Share link / Copy code; "Invite someone else") | owner | `members_screen.dart` L204; rules invites L126 | *w* `company › invite_form_card.dart` · *w* `invite_send_buttons.dart` L42–66 | More › Members & invites (`/settings/members`, unchanged) |
| TM-09 | Resend / revoke a pending invite (share sheet on resend) | owner | `members_screen.dart` L279; rules invites L137 | *w* `pending_invite_tile.dart` L106, L114 · `invite_sender.dart` L58 | More › Members & invites (`/settings/members`, unchanged) |
| TM-10 | Make a member an owner / a collector | owner | `member_tile.dart` L80 (`canManage`), L167–177; last-owner guard; rules members L416 | *w* `company › member_tile.dart` L168–177 | More › Members & invites (`/settings/members`, unchanged) |
| TM-11 | Remove a member | owner | `member_tile.dart` L179; rules members L429 | `member_tile.dart` L179 | More › Members & invites (`/settings/members`, unchanged) |
| TM-12 | Leave the company (owner removing themselves; disabled for the last owner) | owner | the member menu is owner-only (`canManage`), `isSelf` copy `members_screen.dart` L148–156; rules L429 `isSelf` | `member_tile.dart` L179 | More › Members & invites (`/settings/members`, unchanged) |

### 2.11 Settings & account (12)

| # | Function | Roles | Gate evidence | Current screen · route | Proposed new home |
|---|---|---|---|---|---|
| SA-01 | Open Settings (bottom-nav tab) | both | — | `settings › settings_screen.dart` · `/home?tab=settings` | Nav **More**; the old content → `/settings/app` |
| SA-02 | See the profile card (name, role pill, phone, email) | both | *w* `profile_card.dart` L23 | `profile_card.dart` | More header profile card |
| SA-03 | See the sync status (queued writes, failed uploads) | both | — | *w* `sync_status_card.dart` | More header sync row → `/settings/app` Sync |
| SA-04 | Change the MPIN | both | — | *w* `security_settings_group.dart` L55 → `change_mpin_screen.dart` · `/settings/mpin` | More › Change MPIN → `/settings/mpin` |
| SA-05 | Turn biometric unlock on / off | both | — | `security_settings_group.dart` L57 | `/settings/app` › Security |
| SA-06 | Set the auto-lock timeout (picker sheet) | both | — | `security_settings_group.dart` L78, L89 | `/settings/app` › Security |
| SA-07 | Read the privacy policy | both | — | *w* `about_settings_group.dart` L27 → `/legal/privacy` | More › Legal sheet (Privacy, Terms, version) |
| SA-08 | Read the terms of service | both | — | `about_settings_group.dart` L33 → `/legal/terms` | More › Legal sheet (Privacy, Terms, version) |
| SA-09 | See the app version | both | — | `about_settings_group.dart` L35 | More › Legal sheet (Privacy, Terms, version) |
| SA-10 | Sign out (confirm) | both | — | *w* `account_settings_group.dart` L51, L19–36 | More › Sign out |
| SA-11 | Delete account & data (plan, "Open Members & invites", "I understand", "Delete my account", "Try again") | both | sole owner must hand over first; reachable without a company (router L273) | `account_settings_group.dart` L59 → `delete_account_screen.dart` L81, L151, L178 · `/settings/delete-account` | More › Delete account |
| SA-12 | Change MPIN screen: enter the current and new MPIN | both | — | `change_mpin_screen.dart` | More › Change MPIN → `/settings/mpin` |

### 2.12 Notifications (10)

| # | Function | Roles | Gate evidence | Current screen · route | Proposed new home |
|---|---|---|---|---|---|
| NO-01 | Allow notifications when they are off ("Allow") | both | — | *w* `notification_settings_group.dart` L72–83 | More › **Notifications & reminders** → `/settings/app` Notifications group |
| NO-02 | Turn the daily collection digest on / off and set its time | both | — | `notification_settings_group.dart` L86–93 | More › **Notifications & reminders** → `/settings/app` Notifications group |
| NO-03 | Turn per-installment reminders on / off (local reminders on this phone) | both | — | `notification_settings_group.dart` L95–103 | More › **Notifications & reminders** → `/settings/app` Notifications group |
| NO-04 | Turn overdue nudges on / off | both | — | `notification_settings_group.dart` L105 | More › **Notifications & reminders** → `/settings/app` Notifications group |
| NO-05 | Turn lender interest reminders on / off | owner | `showLender` = owner and `vaultEnabled` (L33–38) | `notification_settings_group.dart` L115 | More › **Notifications & reminders** → `/settings/app` Notifications group (owner + `vaultEnabled`) |
| NO-06 | Tap the digest → dashboard scrolled to Due today | both | `notification_providers.dart` L46 | `/home?tab=today` (home L102; dashboard L101) | The digest opens **Today** scrolled to the due list |
| NO-07 | Tap an overdue nudge → Overdue tracker | both | L47 | `/overdue` | Unchanged deep-link target (entered from the system notification, not the nav) |
| NO-08 | Tap a per-installment reminder → Record payment | both | L48 | `/contracts/:id/pay` | Unchanged deep-link target (entered from the system notification, not the nav) |
| NO-09 | Tap a promise reminder → Record payment | both | L49 | `/contracts/:id/pay` | Unchanged deep-link target (entered from the system notification, not the nav) |
| NO-10 | Tap a lender interest reminder → Record interest | owner | L50; `vaultRedirect` | `/vault/lenders/:id/interest` | Unchanged deep-link target (entered from the system notification, not the nav) |

### 2.13 Attachments (9)

| # | Function | Roles | Gate evidence | Current screen · route | Proposed new home |
|---|---|---|---|---|---|
| AT-01 | Add an attachment to a loan | both | *w* `attachment_strip.dart` (add not role-gated, L72–86); rules attachments create member L581 | detail L375 `AttachmentStrip` | Loan detail **Files** tab "Add file" |
| AT-02 | Add an attachment to a borrower | both | same | `borrower_profile_view.dart` L185 | Borrower profile **Files** tab "Add file"; also the profile overflow › Add attachment |
| AT-03 | Attach files while recording a payment / combined payment | both | — | *w* `pending_attachments_field.dart` L147, L135 (record L755, combined L535) | Record payment › More options › Attachments |
| AT-04 | View / add a past payment's attachments ("Payment options › Attachments") | both | — | `payment_ledger_list.dart` L176–196 → *w* `payment_attachments_sheet.dart` | History tab › payment row paperclip chip → payment attachments sheet; the loan Files tab also lists payment files |
| AT-05 | Pick a file (camera / gallery / file), add a caption, "Attach" | both | — | *w* `attachment_picker_sheet.dart` L121–260 | Picker sheet (unchanged) |
| AT-06 | Open an attachment in the viewer | both | — | *w* `attachment_tile.dart` L55, L121 → `attachments › attachment_viewer_screen.dart` (Navigator push) | Files tabs → tile tap → viewer |
| AT-07 | Share an attachment | both | — | `attachment_tile.dart` L129 · viewer L96 | Files-tab tile: inline **Share** icon and the owner's inline **Remove** icon (48dp each); also in the viewer |
| AT-08 | Remove an attachment (soft remove, with a reason) | owner | `attachment_strip.dart` L133 `canRemove: isOwner`; viewer L100; rules L590 owner | `attachment_tile.dart` L138 · viewer L103 → *w* `remove_attachment_dialog.dart` | Files-tab tile: inline **Share** icon and the owner's inline **Remove** icon (48dp each); also in the viewer |
| AT-09 | Retry a failed upload | both | — | *w* `attachment_status_pill.dart` L113 | Files-tab tile status pill "Retry"; More sync row |

---

## 3. Loan detail conditional notices (`contract_detail_screen.dart`)

For the Sprint 4 table test. The order is the current render order. Line numbers are in `lib/features/contracts/presentation/screens/contract_detail_screen.dart` unless another file is named.

The **upfront body** `_body` builds `summary` (L296–325) in this order: header → rollover links → onboarding sync → (if not cancelled) overdue + excess → promise section → cancelled note **or** extension note.

The **interest body** `_interestBody` builds its own `summary` (L753–874). It does **not** call `_onboardingSync`.

### 3.1 Upfront loans (`_body`)

| # | Key / widget | Line | Kind | Condition | Action inside |
|---|---|---|---|---|---|
| N1 | `RolloverLinkBanner` `rolled_over_to` | L485 (via `_links` L479–492, called L298) | info (`primarySubtle`) | `contract.rolledOverToContractId != null` | Tap → successor loan (`rollover_link_banner.dart` L39) |
| N2 | `RolloverLinkBanner` `rolled_over_from` | L489 | info | `contract.rolledOverFromContractId != null` | Tap → predecessor loan |
| N3 | `LedgerBanner` `cancel_unfinished_banner` | L504–511 | overdue | `status == cancelled` **and** `isCancelUnfinished(snapshot)` (L499–500) | Owner: `finish_cancelling` button L514–525 → `showCancelOnboardedDialog` |
| N4 | `LedgerBanner` `onboarding_finishing_banner` | L542–550 | info | not cancelled, `OnboardingSync.of(snapshot) != null`, `queue.isPending && sync.isIncomplete && contract.isActive` (L534–537) | none |
| N5 | `LedgerBanner` `onboarding_overshoot_banner` | L561–568 | overdue | not cancelled, sync present, not N4, `sync.isOvershoot` (L553) | none |
| N6 | `LedgerBanner` `onboarding_incomplete_banner` | L581–591 | upcoming | not cancelled, sync present, not N4 / N5, `sync.isIncomplete` (L571) | Owner, `isActive`, `cap.isPositive` (L592): `add_missing_onboarding_payment` L594–607, enabled only when `contractTransactionsConfirmedProvider` is true ("Waiting for sync…" otherwise) |
| N7 | `LedgerBanner` `overdue_banner` | L621–629 (`_banners` L614, called L300) | overdue | `!cancelled` and `(promise?.effectiveOverdue ?? p.overdueAmount).isPositive` (L616, L619) | none (text: count · amount · days late, promise-adjusted) |
| N8 | `LedgerBanner` `excess_banner` | L638–645 (`_excessBanner` L635) | upcoming | `!cancelled` and `p.hasExcess` (L636) | none |
| N9 | `ContractPromiseSection` | L302 → `promises/.../contract_promise_section.dart` | — | Renders nothing if `promise == null` or `status == cancelled` (section L42) | see N9a / N9b |
| N9a | └ `PromiseCard` | section L50–67 | — | an open promise (`pv.open != null`, L46) | "Withdraw promise" if `isOwner || uid == open.recordedBy` (L49) |
| N9b | └ `promise_to_pay` button | section L72–80 | — | no open promise, `c.isActive`, `promisableAmount(projection).isPositive` (L69) | Opens `showPromiseSheet` |
| N10 | `LedgerBanner` `cancelled_note` | L305–313 | neutral | `status == cancelled` (L303) | none |
| N11 | `LedgerBanner` `extension_note` | L316–323 | info | `!cancelled` (always on non-cancelled upfront loans) | none |

Related, not banners:
- The `ContractHeaderCard` `onboarded_pill` (`contract_header_card.dart` L76–96) shows when `onboarded != null`.
- The `waived_line` (L140) shows when `p.totalWaived.isPositive`.
- The footer (L666–694) is hidden when `!isActive || p.isSettled`. Its label is "Immediate action · Collect …" when `immediate > 0`, else "Outstanding …" when there is no next due, else "Next due …". It turns terracotta only when the immediate amount is positive and `hasEffectiveOverdue`.
- The `InstallmentRowCard` Collect / Reschedule buttons show only on `RowStatus.overdue` rows (`installment_row_card.dart` L62–79).

### 3.2 Interest loans (`_interestBody`)

| # | Key / widget | Line | Kind | Condition | Action inside |
|---|---|---|---|---|---|
| I1 | `RolloverLinkBanner` (to / from) | L771 (`_links`) | info | as N1 / N2 | Tap → linked loan |
| I2 | `LedgerBanner` `cancelled_note` | L774–782 | neutral | `status == cancelled` (L772) | none |
| I3 | `LedgerBanner` `overdue_banner` | L786–793 | overdue | `!cancelled` and `hold?.hasEffectiveOverdue ?? ip.hasOverdue` (L784; `hold` = promise only when `isHolding`, L751) | none. Text is `interestOverdueLabel(ip)`, or `_heldInterestOverdueLabel` L1016 when held |
| I4 | `ContractPromiseSection` | L796 | — | `!cancelled`; then as N9 / N9a / N9b | Withdraw / Promise to pay |
| I5 | `LedgerBanner` `excess_banner` | L799–806 | upcoming | `!cancelled` and `p.hasExcess` (L797) | none |
| I6 | `LedgerBanner` `interest_closed_note` | L811–815 | collected | `!cancelled` and `ip.isClosed` (L808) | none |
| I7 | `AppCard` `interest_next_due` | L819–832 | card | `!cancelled`, `active` (`c.isActive && !ip.isClosed`, L743) and `next != null` (L817) | none |
| I8 | `LedgerBanner` `deferred_note` | L836–843 | info | `!cancelled` and `ip.deferredOutstanding.isPositive` (L834) | none |
| I9 | `LedgerBanner` `interest_note` | L846–854 | info | `!cancelled` (always) | none |
| I10 | `InterestRateHistoryCard` "Change rate" | L857–862 | card | always; the button only when `isOwner && active` | Change rate sheet |
| I11 | `InterestEventsCard` "Undo" | L863–873 | card | `view.events.isNotEmpty`; Undo only when `canUndo` (owner, active or closed; L744) | Undo dialog |

The interest footer (L983–1011) is hidden when `!isActive || ip.isClosed`. Its label is, in order of precedence:
1. "Overdue … · Nd late", in terracotta;
2. "Promised … · date", in amber, when a promise holds;
3. "Principal outstanding …", when there is no next due;
4. "Next due …".

Also in the Record payment sheet (not on the detail): `late_payment_note` (`record_payment_sheet.dart` L464–470) shows when the loan was rolled over (`late`).

**Count:** 14 `LedgerBanner`s (N3–N8, N10, N11, I2, I3, I5, I6, I8, I9), 2 `RolloverLinkBanner`s (each rendered on both bodies) and 1 promise slot (rendered on both bodies, 2 variants).

---

## 4. Unclear / verify

> **Resolved, 2026-12-21 (user decision):** TC-03 (Net disbursed, Sanctioned receivable, Total collected), TC-12, TC-13 and TC-14 become **owner-only** in the redesign, in the Today › Business overview section. **Total overdue** stays visible to both roles as the Today Overdue KPI. The excess-review row (TC-11) stays visible to both roles, with each role's current copy. RA-01 (Reports) stays owner-only by app gate. See `ia-redesign.md` § Role-visibility changes and living doc Section 1 B2.

1. **TC-03 dashboard KPIs (Net disbursed, Sanctioned receivable, Total collected).** Today they show to **both** roles: `KpiGrid` has no role check (dashboard L131). The planned KPI strip (Due today, Collected today, Overdue, Promised) leaves them out, so they would only live in the owner-only Business overview. That would take them away from collectors, which conflicts with B2 / D7 ("role gating unchanged"). Task 3 must choose one: keep a collector-visible copy, or have the user approve the change.
2. **TC-12 Interest earned card.** Today it shows to both roles (gated only by `m.showsInterestEarned`, dashboard L156). The plan moves it into the owner-only Business overview. The question is the same as item 1.
3. **TC-13 Collections chart.** Today it shows to both roles (dashboard L167, no role check). The plan moves it into the owner-only Business overview. The question is the same as item 1.
4. **TC-14 Receivable breakdown.** Today it shows to both roles (dashboard L168). The plan moves it into the owner-only Business overview. The question is the same as item 1.
5. **RA-01 Reports.** It is owner-only **by app gate only** (`reportsRedirect`, screen guard, Settings group). By design there is no Firestore rule: collectors can read the ledger the report is built from (router L476–477). This is not a bug, but the inventory cannot cross-check it against `firestore.rules`. Keep the gate in the More › Business section.
6. **PR-06 Withdraw promise.** The gate is "owner **or** the member who recorded it". It is enforced in the client and repository, and `firestore.rules` mirrors it for withdrawal docs (recorder or owner, L982–998); any member may create a promise. It is tagged `both`, and the mind map should label it "owner or recorder".
7. **R11 `/contracts/onboard` has no router redirect.** A collector who deep-links there sees "Only owners can onboard loans." (screen L323) instead of being redirected. The rules still deny the write. It is tagged owner. The new IA should keep it out of collector menus.
8. **`contract_placeholder_screen.dart` is dead code.** It is not referenced by the router or any widget. It has no function, so it is not in the inventory. It counts toward the 30 screens, so Stitch C2 may skip it. Confirm with the Tech Lead.
9. **The Members screen is outside `screens/`** (`lib/features/company/presentation/members_screen.dart`), so it is not one of the 30 swept screen files. It is included here (R25, TM-07 to TM-12) because it is a routed screen.
10. **TM-12 Leave company.** Only owners see the member menu (`canManage`), so a **collector cannot leave a company from the app** except through Delete account. The rules would allow it (`isSelf`, L429). This is a gap to record as a follow-up, not to build.
11. **TC-15 / VA-01 dashboard Vault card.** It is owner-gated twice (dashboard L163 and `vault_card.dart` L39). Fine. It is listed so Task 3 keeps one owner check on the new Business overview.
