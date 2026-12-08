# Kani Orchestrator Run
**Title:** Nordic Ledger — multi-company money-lending app (architecture, schema, CLAUDE.md)
**Type:** feature
**Date:** 2026-11-20
**Status:** In Progress
**Run ID:** 2026-11-20-nordic-ledger-multi-company-money-lending-app-architecture-schema-claudemd

---

## 0. Feasibility & Approach Review
> Filled by: Principal Architect

**Final Description:** Greenfield Flutter mobile app for money-lending management on Firebase Auth (Google Sign-In) + Cloud Firestore + **Cloud Functions (TypeScript, callable) for all ledger mutations**, on a new Firebase project `microfinance-loan-mgr` (Blaze plan required). **Multi-company:** a user can create/belong to multiple companies; per-company membership roles **owner** (full access, create contracts/rollovers, invite staff by Google email, manage roles) and **collector** (views borrowers and dues **only of the company/companies they are a member of**; records payments, reschedules; cannot create/rollover/delete contracts); company switcher. Local 4-digit MPIN (flutter_secure_storage) + optional biometric unlock (local_auth); MPIN reset = Google re-auth. Borrowers hold multiple concurrent contracts (optional guarantor + notes). Upfront interest flat ₹ or % of sanctioned; net disbursed = sanctioned − upfront. Auto-generated Daily/Weekly/Monthly schedule on preferred weekday/date. Partial & advance payments allocated FIFO across installments. Missed installments surface with days overdue, Pay Now and reschedule/carry-forward. Rollover closes remaining balance into a new contract with fresh upfront interest, audit preserved (bidirectional links). Dashboard: Total Net Disbursed / Sanctioned Receivable / Collected / Overdue. Call/WhatsApp/SMS launch via url_launcher. Every transaction stamps `recordedBy` + timestamp. UI faithful to Stitch project 7509627548686012595 (8 screens; inventory below), tokens locked in `lib/core/theme/app_theme.dart` and CLAUDE.md (overdue = terracotta #C2410C overriding design.md red). **This run = plan only** (folder architecture, Firestore schema + rules outline, Functions API, CLAUDE.md); no app code until user confirms.

**Approach Assessed:** Single-lender Flutter + Firebase lending app with client-side WriteBatch/transaction ledger writes, planned against existing Stitch screens.

**Completeness Check:** Flagged: Firebase project choice, Stitch extras (biometric, contact launch, partial/advance payments, guarantor/notes), user model, MPIN reset, audit. User confirmed: new project `microfinance-loan-mgr`; all four extras in scope; **multi-company with owner/collector roles**; MPIN reset via Google re-auth; credit scores / UPI verification / auto-mandate / batch UPI links out of scope; invite by Google email; `recordedBy` audit on every transaction.

**Concerns Raised:**
- With multiple staff writing, client-only ledger math (balance updates, FIFO payment allocation, rollover settlement) can be bypassed by a modified client; Firestore rules cannot re-verify multi-document ledger arithmetic.
- Multi-company tenancy needs a company→members→role model and company-scoped rules; a flat `users/{uid}` layout won't support it.
- "Total overdue" is time-dependent; a stored counter goes stale without a scheduler.

**Alternative(s) Proposed:**
- Callable Cloud Functions performing each ledger write as a server-side Firestore transaction (`createContract`, `recordPayment`, `rescheduleInstallment`, `rolloverContract`); clients read-only on ledger collections.
- `companies/{companyId}/{borrowers|contracts|installments|transactions}` + `companies/{companyId}/members/{uid}` with role; rules check membership/role.
- Overdue & dashboard totals via Firestore `sum()`/`count()` aggregation queries over a stored per-installment `outstanding` field filtered by `dueDate < today` — no stale stored totals, no scheduler.

**Gate 1 revision (user, 2026-11-20). This supersedes the Cloud Functions decision below.**
- **Android / Google Play only.** No iOS and no Sign in with Apple. Publishing to Play is the final step of the project.
- **Offline-first with Firebase sync.** Every action works with no internet, including payments, contract creation, reschedule and rollover, and syncs to Firestore when the device is back online.
- **Consequences:**
  - **No Cloud Functions.** Callables need a network, and Firestore *transactions* fail offline. Ledger writes are atomic **WriteBatch**es that queue offline.
  - Security rules enforce membership, role and field shape.
  - The Spark (free) plan is sufficient.
- **Accepted trade-off:** ledger maths runs on the device, so the app trusts staff devices.
- **New concern: concurrent offline edits.** Two collectors offline at the same time on the same contract would overwrite each other's stored balances, because Firestore resolves conflicts as last-write-wins.
- **Mitigation (adopted):**
  - The transaction log is **append-only and immutable** (client-generated IDs).
  - Contract aggregates use `FieldValue.increment()`, which merges correctly across devices.
  - Installment paid/status is **derived by replaying payments oldest-first (FIFO) against the schedule**. It is not stored as mutable truth.
  - A double collection made while offline appears as an "excess / credit" flag for the owner and is never silently lost.

**Outcome (original):** User chose Cloud Functions (accepts Blaze plan; billing must be linked manually). Multi-company owner/collector model adopted. Toolchain: Flutter 3.41.9 / Dart 3.11.5, Node 24, Firebase CLI 15.37; FlutterFire CLI not installed (needed for `flutterfire configure`). Repo empty — greenfield.

### Stitch screen inventory (source of truth for UI)
Project "Micro-Finance Loan Manager UI", design system "Nordic Ledger". Fonts: Plus Jakarta Sans (headlines, currency-display), Inter (body/labels). Bottom nav: Dashboard · Calendar · Borrowers · Settings.
1. **Auth & MPIN** — brand header, "Session Active" pill, "Welcome back, {name}", 4 PIN dots, circular keypad (biometric key, 0, backspace), "Forgot MPIN?", OR, "Continue with Google".
2. **Executive Dashboard** — greeting/date, "+ New Loan"; KPI cards (to become 2×2: Net Disbursed / Sanctioned Receivable / Collected / Overdue); recovery-rate bar; Overdue alert card → tracker; Today's Due card (amount, received-today progress); "Due Today" list with All/Pending/Collected chips, Record buttons.
3. **Collection Calendar** — month nav, Month/List toggle, grid with status dots (sage/amber/terracotta), legend totals, selected-day list cards with status pills, Call + Record.
4. **Create New Loan Contract** — borrower picker/new; sanctioned ₹ input + quick chips; Flat ₹ / % segmented; upfront interest + "x% effective"; Sanctioned − Upfront = Net Cash Handover; frequency segmented; installment ₹ + auto tenor; preferred weekday/date chips; first collection + maturity dates; guarantor, notes; sticky footer "Create & Disburse Loan".
5. **Borrower Search & Profile** — search + filter chips; profile card (phone, locality), tiles Active Exposure / Lifetime Lent / Collected; Call / WhatsApp / + New Loan; tabs Active / Ledger / Closed; contract cards (Sanctioned/Paid/Remaining, cleared % bar, next due, cycles n/N); Recent Receipts.
6. **Record Payment & Rollover** — sheet; Outstanding chip; segmented Record Installment / Rollover; amount + chips Full Due / 2× / Advance; collection date; mode UPI / Cash / Bank; reference; note; rollover eligibility card → breakdown; "Confirm & Record ₹X".
7. **Contract Installment Schedule** — header tiles Sanctioned / Disbursed / Upfront Fee, principal-cleared bar, overdue banner; chips All/Missed/Upcoming/Paid; timeline cards: paid (mode, cleared date, ref), overdue (terracotta rail, "Overdue by N days", Collect + Reschedule), upcoming, planned, maturity.
8. **Overdue Tracker** — Total Overdue card (n loans, highest delay), risk % card; chips All / Critical >3d / Recent 1–3d; cards with "N days late", scheduled date, phone, overdue ₹, Call / WhatsApp / Record.

Interest loans (added 2026-12-08, Sprint 11d; details in the 2026-12-03 (b) Technical Design addendum, §2):

| Screen | Stitch screen ID |
|---|---|
| 11a. New loan — Interest per period | `2d9cc47a8f944016843c342887799316` |
| 11b. Record payment — Interest loan | `46e617bffeed4b999d03329d9f1fe6da` |
| 11c. Interest loan detail | `dff0d78e12a54b659d5b52cf6b82485f` |
| 11d. Owner actions — overdue interest | `27b273c7069d4f4ea2783ad6a1d9e3f8` |
| 11e. Change interest rate | `005e2b31858c4c71800e784d44fd109f` |
| 11f. Dashboard — Interest earned | `186c22c3f1ad4949b8ab4a82b0b16dbd` |

### Addendum 2026-12-02: Contact picker, attachments and borrower location (Feasibility)

**Approach Assessed:** Pick a borrower's phone number from the contact book, attach images and PDFs to transactions, and record the borrower's geo-location.

**Completeness Check:** The user confirmed:
- **Contacts:** manual typing remains the fallback when the person is not in the contact book.
- **Attachment scope:** payments (while recording **and** later), borrower profile, and loan contract.
- **Sources:** camera, gallery and PDF.
- **Actions:** view in the app, share, owner-only remove (soft-hide), and a "has attachment" column in Reports.
- **Contact picker and location:** available on borrower add **and** edit.
- **Roles:** owners and collectors may add attachments and set a location.
- Nothing else to add.

**Concerns Raised:**
- Firebase Cloud Storage uploads do **not** queue offline the way Firestore writes do. An upload started offline is lost if the app is killed or the phone restarts.
- Full Aadhaar copies should not be stored by an unlicensed lender (UIDAI guidance). ID images also add privacy-policy and Play Data-safety obligations.
- The repo has no `storage.rules` and no Storage emulator in the rules tests, and the default bucket (`microfinance-loan-mgr.firebasestorage.app`) may not be provisioned yet.

**Alternatives Proposed:**
- **Upload outbox:**
  - copy the file into app-private storage;
  - write its Firestore metadata doc (`status: pending`) in the action's `WriteBatch`;
  - a persistent outbox uploads it when online, with retries across restarts;
  - other members see "Waiting for upload from {name}'s phone".
- **Masked-Aadhaar hint** on borrower attachments.

**Outcome:**
- **Upload outbox:** adopted. Accepted residual risk: a phone lost or wiped before it syncs loses the files.
- **Masked-Aadhaar hint:** adopted.
- **Contacts:** the Android system contact picker, which needs no READ_CONTACTS permission, with manual entry still available.
- **Location:** a GPS capture button that works offline and stores the accuracy, plus a Directions link that opens Google Maps. There is no in-app map and no Maps API key.

### Addendum 2026-12-03 (b): Interest loans, interest per period on a reducing balance (Feasibility)

**Approach Assessed:** add a loan type where a % rate is charged per chosen period on the outstanding principal. It also adds semi-monthly and custom frequencies, negotiated rate changes and foreclosure. The new screens are to be designed in Stitch.

**Completeness Check:** the user confirmed each of these.
- **Repayment style:** both styles, chosen per loan:
  - **open-ended:** at least the period's interest is due, extra reduces principal, there is no maturity, and the loan closes when principal reaches ₹0;
  - **fixed principal + interest:** a set principal part per period plus interest on the balance.
- **Missed or short interest:** case by case. By default it stays as overdue interest, never interest-on-interest. Per period, the owner may keep it overdue, **waive** it (with a reason), **add it to principal**, or **defer it to closing**.
- **Foreclosure:** settles principal, all unpaid interest and the **full** current-period interest. The owner can still waive part.
- **Upfront:** an optional processing fee (flat ₹ or %) can be deducted at disbursal. Periodic interest is charged on the full principal.
- **Permissions:** owners only may change the rate or apply waive, capitalise or defer actions.
- **Also in scope:** rate change on negotiation, onboarding existing interest loans, an interest vs principal split in reports, and rollover/top-up.
- Nothing else to add.

**Concerns Raised:**
- The current engine (`lib/domain/ledger/*`, about 3,000 lines) is schedule-based with upfront interest only. Fixed installments and oldest-first allocation can't express interest on a reducing balance. `Frequency` is limited to daily, weekly and monthly.
- **The scope is large.**
- With offline collectors, a split stored on each payment goes wrong when a back-dated payment syncs later.
- Interest rounding and the meaning of "semi-monthly" were undefined.

**Alternatives Proposed:**
- A separate, pure-Dart period-replay engine (`interest_projection`) behind a contract `kind` discriminator, leaving the existing engine untouched.
- Delivery in two phases.
- The interest/principal split always derived from a deterministic replay, never stored.
- Rounding to the nearest rupee per period.
- Semi-monthly defined as two fixed dates a month.

**Outcome:** all of these were accepted.
- **Phase 1:**
  - interest loans in both styles;
  - semi-monthly and custom frequencies (every N weeks on a weekday) for **both** loan types;
  - payment allocation, overdue, the missed-interest actions, rate change and foreclosure;
  - the interest vs principal split in reports, the dashboard and receipts;
  - Stitch designs.
- **Phase 2 (a later run):** onboarding existing interest loans, and rollover/top-up.

---

## 1. Business Requirements
> Filled by: Business Analyst

**Knowledge Sources Consulted:**
- `docs/kani/knowledge/KNOWLEDGE_BASE.md` — newly created, no prior runs
- `docs/kani/knowledge/**/*` — only `.gitkeep`
- `README.md` — does not exist (greenfield repo, no commits)
- `docs/**/*.md` (excluding runs) — none
- Source files — none exist
- Section 0 of this living doc (vetted scope + Stitch screen inventory)
- Stitch project 7509627548686012595: design.md ("Nordic Ledger" tokens) and screenshots of all 8 screens
- Firebase environment: CLI authenticated, no project linked to this directory

**Request Summary:**
Build "Nordic Ledger", a Flutter mobile app that lets small lending businesses (companies with an owner and field collectors) issue upfront-interest loans, auto-schedule repayments, record collections, chase overdue installments and roll contracts over, all with exact, tamper-resistant balances. A book that is accurate and auditable is the core business value: a wrong balance in money lending is a dispute with a borrower.

**Delivery gating (user instruction):** The user's "Step 1" deliverables are the folder architecture, the Firestore schema and the CLAUDE.md design/convention lock. They are produced in Section 2 and reviewed at Gate 2. No application code is written until the user approves Gate 2.

**Stakeholder Impact:**
- **Company owner (lender):** creates companies, invites staff, creates and disburses contracts, runs rollovers, and sees portfolio metrics (Net Disbursed, Sanctioned Receivable, Collected, Overdue).
- **Collector (staff):** sees due and overdue lists and the calendar **only for the company or companies they have joined**, records payments (full, partial or advance), and reschedules missed installments. Cannot create, roll over or delete contracts.
- **Borrowers (not app users):** receive accurate balances. Their contact is via call, WhatsApp or SMS launched from the app.
- **Downstream:** Firebase project `microfinance-loan-mgr` (Auth, Firestore, Cloud Functions on the Blaze plan).

**Acceptance Criteria:**

*Planning deliverables (Gate 2)*
- [ ] Section 2 gives the Flutter folder architecture, the exact Firestore schema (companies, members, borrowers, contracts, installments, transactions, user_settings), a security-rules outline, the Cloud Functions API, and the full text of the root `CLAUDE.md`.
- [ ] `CLAUDE.md` locks the Stitch tokens and the user overrides: bg #F8F9FA, card #FFFFFF with 1px #E5E7EB borders, primary #1E3A5F, collected #2E7D5B, upcoming #D97706, overdue #C2410C, Plus Jakarta Sans/Inter, radii and spacing. It also requires all tokens to come from `lib/core/theme/app_theme.dart`.

*Auth & companies*
- [ ] A user can sign in with Google (Firebase Auth). On first launch after sign-in they set a 4-digit MPIN, stored only in `flutter_secure_storage` and never in Firestore.
- [ ] On later launches, the app unlocks with the MPIN or with biometrics (if the device supports them and the user has enabled them). After 5 wrong MPIN attempts the app forces a Google re-auth. "Forgot MPIN" re-authenticates with Google and then sets a new MPIN.
- [ ] **Registration creates the company.** A first-time user who signs in and has no company membership and no pending invite sees a "Register your company" step. It asks for the company name (required, 2–80 chars) and the owner's display name and phone, and it creates the company atomically with that user as its **owner**. A user cannot reach the app without a company, either created or joined.
- [ ] **Owner invites staff via SMS / WhatsApp from their own phone.**
  - The owner enters the staff member's name, mobile number and role (owner or collector). The app creates an invite with a unique 6-character code.
  - The owner picks **Send via WhatsApp** or **Send via SMS**. The app opens WhatsApp (`wa.me/<number>`) or the SMS app with a pre-filled message: company name, role, code, and the Play Store link carrying the code as an install referrer / deep-link parameter. Example: "Join *Sri Lakshmi Finance* on Nordic Ledger as Collector. Install: <play link> · Invite code: K7Q2MD". The message goes from the owner's own phone; there is no SMS gateway or server cost. A generic **Share** option and **Copy code** are also available.
  - The staff member installs the app and signs in with Google. Then they enter the code, or it fills in automatically when they open the link with the app already installed. They join the company with the assigned role, and their name and phone are pre-filled from the invite.
  - Each code is single-use, expires after 7 days, and can be resent or revoked. Pending invites are listed under Settings → Members.
- [ ] An owner can change a member's role and remove a member. The last remaining owner cannot be demoted or removed.
- [ ] A user who belongs to several companies (for example, owner of their own company and collector in another) can switch the active company. All screens show only the active company's data.

*Google Play readiness (final step: publish to Play)*
- [ ] **In-app account deletion** (required by Google Play's account-deletion policy). From Settings a user can delete their account:
  - their Auth user and profile data are removed;
  - if they are the sole owner of a company, they must first transfer ownership or delete the company;
  - ledger records they created are kept for the company, with `recordedBy` retained as a uid and display name.
- [ ] A Privacy Policy screen/link and a Terms link appear in Settings and on the sign-in screen. The app shows the app version.
- [ ] The Android release build is Play-ready:
  - applicationId, app icon, splash;
  - release signing via `key.properties`, release SHA-1/SHA-256 registered in Firebase;
  - target SDK meets the current Play requirement;
  - an `.aab` builds, and Google Sign-In works in the release build.
- [ ] The final sprint produces a Play publishing checklist: the store listing positioned as a lender's bookkeeping tool, Data Safety answers, the privacy-policy URL, and an internal-testing track upload.
- [ ] **Company data isolation.** A user, owner or collector, can read and write data only for companies where they have an active membership doc. A collector of Company A cannot see Company B's borrowers, contracts, installments, transactions, members, invites or dashboard totals:
  - not in any list, search, notification or offline cache;
  - not even by guessing a document ID.
  
  Firestore security rules enforce this on every collection path `companies/{companyId}/**`, and it is verified by emulator rules tests. A user who belongs to several companies sees only the **active** company's data at a time. Notifications are scheduled only for companies they belong to.
- [ ] When a member is removed or their invite is revoked, they lose access to that company on their next sync. If it was their active company, the app switches them out. Cached data for that company is cleared from their device.
- [ ] Within their company, a collector cannot create, roll over, edit terms of or delete contracts, and cannot manage members or invites. This is enforced by Firestore security rules (role check on the member doc), not only by hiding UI.

*Borrowers & contracts*
- [ ] An owner can create borrowers (name, phone, locality, notes). One borrower can hold several active contracts at the same time.
- [ ] Creating a contract captures: sanctioned amount, upfront interest as flat ₹ or % of sanctioned, frequency (Daily/Weekly/Monthly), installment amount, preferred weekday (weekly) or day of month (monthly), first collection date, optional guarantor and notes. The app shows Net Cash Handover = sanctioned − upfront and the effective % live. Example: ₹1,00,000, flat ₹7,000 → net ₹93,000, effective 7.0%.
- [ ] Creating a contract generates the full installment schedule atomically:
  - tenor = ceil(sanctioned ÷ installment);
  - the last installment absorbs the remainder (₹1,00,000 at ₹30,000 → 30k, 30k, 30k, 10k);
  - monthly dates on the 29th–31st clamp to the month's last day;
  - the maturity date equals the last due date.
- [ ] Validation rejects: sanctioned ≤ 0; upfront < 0 or ≥ sanctioned; % > 100; installment ≤ 0 or > sanctioned; missing preferred day or date for weekly/monthly.

*Payments*
- [ ] Recording a payment (amount, date, mode UPI/Cash/Bank, optional reference and note) **works offline**. It is one atomic Firestore WriteBatch that:
  - appends one immutable transaction doc (client-generated ID, `recordedBy`, `recordedAt`, `deviceId`);
  - increments the contract's `totalPaid` with `FieldValue.increment`.
  
  Installment paid amounts and statuses are derived by applying all of the contract's payments oldest-first (FIFO), partially paying the last one touched. Balances never drift, even when two collectors record payments offline at the same time.
- [ ] Advance payments beyond the current due are allowed. On the device, amounts above the contract's known outstanding balance are rejected. If payments recorded on separate offline devices push the total over the sanctioned amount after sync, the contract is flagged **Excess collected ₹X** for owner review. Nothing is silently dropped.
- [ ] While offline, the app shows a clear "Offline: changes will sync" indicator and a pending-sync count. Queued writes survive an app restart.
- [ ] When the outstanding balance reaches ₹0, the contract automatically becomes `closed`.

*Full settlement & early-closure discount (added 2026-11-23, user request)*
- [ ] The Record Payment sheet has a 4th quick chip, **"Close loan ₹X"**, that fills the exact outstanding. When the amount equals the outstanding, the confirm button reads **"Confirm & close loan"**.
- [ ] **Early-closure discount (owner only).** When closing a loan, the owner may settle for less than the outstanding by entering a **waiver**: "Waive ₹W · reason (required)". The cash received C plus the waiver W must equal the outstanding exactly. The app records both in one atomic batch:
  - a `payment` transaction of C (if C > 0);
  - a `waiver` transaction of W.
  
  The contract then closes.
  - Example: outstanding ₹64,000, borrower pays ₹62,000 → waive ₹2,000 → contract closed.
- [ ] **Waivers are not cash.** They reduce the outstanding and settle installments like a payment, but they are **excluded** from Total Collected, the collections chart, received-today and receipts. The contract header and the borrower ledger show "Waived ₹W" with the reason. Dashboard metrics may later show "Waived" separately.
- [ ] A waiver is only allowed as part of closing (C + W == outstanding), never as a standalone partial write-off. It is owner only (enforced in rules), immutable, and can be undone only by an owner reversal, which reopens the loan like a payment reversal.
- [ ] A collector cannot see the waiver option, and the rules deny a collector writing a `waiver`.

*Overdue & reschedule*
- [ ] An installment that is unpaid (or partly paid) with a due date before today shows as Missed/Overdue with days overdue (today − dueDate). This is derived at read time, with no scheduler needed.
- [ ] The Overdue Tracker lists all overdue installments of the active company with total overdue ₹, loan count, highest delay, and filters Critical (>3 days) and Recent (1–3 days). Each item has Call, WhatsApp and Record (Pay Now).
- [ ] **Automatic schedule recalculation for missed and partial payments.** Once an installment's due date has ended (after 23:59 IST that day) and it is not fully paid, the app does two things:
  1. The installment **stays visible as Overdue / Partially paid**, showing the shortfall ₹ and days late. It keeps appearing in the Overdue Tracker, dashboard Total Overdue and the overdue notification.
  2. The schedule is **auto-extended at the end**. The total shortfall of all past-due installments is appended after the last regular due date as new installments at the contract's frequency and preferred day/date, in chunks of the regular installment amount with any remainder last.
     - Example: ₹10,000 weekly, pays ₹6,000 → a ₹4,000 installment is added one week after the current final date.
     - Example: misses two full weeks → two ₹10,000 installments are added.
     
     Maturity date and tenor ("cycles n/N") update to match.
- [ ] **Late payments shrink the extension automatically.** Payments are applied oldest-first, so a late payment clears the overdue shortfall first, and the matching extension installments disappear or shrink.
  - Example: the ₹4,000 is paid in the next week → the extra end installment is removed.
- [ ] The extension is **computed, not stored**: the schedule is base installments + derived extension, recalculated on the device from the payment log and today's IST date. It works offline, needs no scheduler, and cannot drift or conflict when two devices sync.
  - Extension rows are labelled "Added · missed/partial on {date}" in the contract timeline and calendar.
  - Notifications are scheduled for them like any other installment.
  - Totals never double-count: Sanctioned Receivable = sanctioned − paid. Extension rows re-plan the same overdue money; they are not new debt.
- [ ] **Manual reschedule is still available** to the owner and collector as an override. It moves a specific overdue installment's unpaid amount to a chosen date. Rescheduled amounts are excluded from the auto-extension, so nothing is counted twice. The original installment is kept, marked `rescheduled` and linked to its target, and the action is logged with `recordedBy`.

*Rollover*
- [ ] An owner can roll over an active contract. The old contract's outstanding balance is settled and the old contract is closed with status `rolledOver`. A new contract is created with new sanctioned amount, fresh upfront interest and new terms, and its schedule is generated. Net cash handed over = new sanctioned − new upfront − old outstanding (it may be ₹0, and the app blocks a negative value). All of this happens in one atomic WriteBatch, which works offline.
- [ ] The two contracts link both ways (`rolledOverFromContractId` / `rolledOverToContractId`), the settlement is recorded as a `rolloverSettlement` transaction, and the old contract's full history stays readable.

*Collection notifications (per schedule)*
- [ ] The app schedules **local notifications on the device** (flutter_local_notifications + timezone, Asia/Kolkata) from the active company's installment schedule. They need no server or internet. Three kinds:
  - **Daily collection digest** at a user-set time (default 08:00): "5 collections due today · ₹42,500". Tapping opens Dashboard → Due Today.
  - **Per-installment reminder** at the user-set time on the due date (optional, off by default): "Suresh Verma · Loan #04 · ₹3,500 due today". Tapping opens that contract's Record Payment sheet.
  - **Overdue nudge** at the digest time, when overdue items exist: "3 overdue · ₹25,500 · highest 5 days". Tapping opens the Overdue Tracker.
- [ ] Notifications are rescheduled whenever the schedule changes: a contract is created, a payment is recorded, an installment is rescheduled or carried forward, a rollover happens, the company is switched, data syncs from other devices, or the app starts. A fully paid installment never triggers a reminder. Because Android limits pending alarms, at most the next 14 days are scheduled at any time.
- [ ] Settings → Notifications lets each user turn each kind on or off and set the time. These preferences are stored in `user_settings`.
- [ ] On Android 13+ the app asks for POST_NOTIFICATIONS permission at first use and keeps working if it's denied. It uses inexact alarms (no SCHEDULE_EXACT_ALARM, which Play restricts). Notifications survive a device reboot.

*Dashboard, calendar, borrower profile*
- [ ] The dashboard shows four metrics for the active company:
  - Total Net Disbursed (Σ net disbursed);
  - Total Sanctioned Receivable (Σ outstanding of active contracts);
  - Total Collected (Σ payments);
  - Total Overdue (Σ outstanding of overdue installments).
  
  It also shows Today's Due (total, received today, progress) and a Due Today list with All/Pending/Collected filters.
- [ ] The calendar shows a month grid with status dots per day (collected, upcoming, overdue), legend totals, and a list for the selected day with Record and Call.
- [ ] The borrower list is searchable by name or phone. The borrower profile shows Active Exposure, Lifetime Lent and Collected, Active/Closed contract tabs (each with sanctioned/paid/remaining, cleared %, next due, cycles n/N), and recent receipts.
- [ ] The contract detail shows the Sanctioned/Disbursed/Upfront tiles, a principal-cleared bar, the overdue banner, and the installment timeline with All/Missed/Upcoming/Paid filters, plus Collect and Reschedule on overdue rows.
- [ ] Call, WhatsApp and SMS buttons open the dialer, WhatsApp or the SMS app with a pre-filled polite reminder (borrower name, ₹ due, date).

*New Stitch screens (added 2026-11-21 in project 7509627548686012595)*
- [ ] **0. Register Your Company** (screen `cb1122c4566f41ccb6b713271eef0ba6`), shown after first Google sign-in:
  - signed-in account chip with Switch;
  - Company details: name (required), city (optional), business phone (+91);
  - Your profile: display name, mobile (+91);
  - an Owner-rights info card and a "Have an invite code? Join an existing company →" link;
  - sticky "Create company & continue", with a Terms/Privacy note.
  
  Implementation notes:
  - Inputs follow CLAUDE.md (white fill, 1px border), not the mock's tinted fill.
  - The owner-rights copy must read "Create loans, rollovers and manage the ledger". The mock's "daily interest accruals" is wrong for the upfront-interest model.
- [ ] **9. Members & Invite Staff**: an invite form (name, +91 mobile, Collector/Owner segmented), Send via WhatsApp / Send via SMS / Share / Copy code, message preview, pending invites with Resend/Revoke, and a member list with role pills and change-role/remove. The last owner is protected.
- [ ] **00. Splash** (`eea24dd1c2484b52b2aea0f13fc4ea73`):
  - alabaster background, centered 96px navy rounded tile with a white ledger glyph (3 lines + sage dot);
  - "Nordic Ledger" wordmark and the tagline "Calm, accurate lending books";
  - a slim sage progress bar with "Syncing your ledger…".
  
  Implemented with `flutter_native_splash` (static mark on #F8F9FA) and then an in-app splash route while auth, MPIN state and the Firestore cache initialise. The same mark is used as the **Android adaptive launcher icon** (`flutter_launcher_icons`: navy background layer, white glyph foreground).
- [ ] **0b. Join with Invite Code** (`1478643836644e65b3796adc94671420`): signed-in chip, 6-box code entry + paste, an invite preview card (company, invited-by, role pill, permissions with ✓/🔒, expiry), "Join {company}", and "Register a new company instead". Needs internet.
- [ ] **10. Settings** (`98bc6b4703484fc5a0adfde7706c81e0`): profile + role pill, sync status card, Company group (active-company switcher sheet, Members & invites [owner only], Join another, Register new), Collection notifications toggles + time, Security (Change MPIN, fingerprint, auto-lock), About (Privacy, Terms, version), Sign out, and Delete account (terracotta). Copy fixes:
  - no "Local SQLite encrypted" line (we use Firestore offline persistence);
  - per-installment reminders are **device notifications to the user**, not borrower SMS.
- [ ] **6b. Rollover Breakdown** (`db36f4e34ed541d98368e13354e6b4be`), owner only:
  - closing-contract card (Sanctioned / Paid / Outstanding);
  - new-contract inputs (sanctioned + chips, Flat/% toggle, upfront, frequency, installment → cycles, weekday, first date);
  - settlement card: new sanctioned − upfront − old outstanding = **Net cash handover**;
  - schedule preview, and a footer "Confirm rollover · Works offline".
- **Existing screens updated in Stitch (2026-11-21):**
  - **Dashboard:** company switcher + Synced chip in the header, a **2×2 KPI grid** (Net disbursed / Sanctioned receivable / Total collected / Total overdue), overdue in terracotta.
  - **Contract schedule:** terracotta overdue, a **Partially paid** state, **auto-extension rows** "Installment 11/12 · Added" (dashed border) with maturity moved, an explanatory note, and the auto-mandate and hash copy removed.
  - **Record Payment:**
    - "Verified" / UTR check / score / crypto copy removed;
    - chips Full due / Partial / Advance with the "Short amounts are added to the end" helper;
    - an owner-only "Roll over this loan" card;
    - "Send receipt to borrower" via WhatsApp/SMS from the user's phone;
    - "Works offline · syncs automatically" footer.
  - **MPIN:** brand mark, "Lending ledger for your business", company · role line, "Forgot MPIN? Sign in with Google again", and the "Your MPIN stays on this device · Privacy · Terms" footer.

*Dashboard charts (added 2026-11-21)*
- [ ] **Collections chart.** The dashboard has a bar chart, "Collections · last 8 weeks", with an 8W / 6M (/12M on tablet) toggle:
  - Each period shows a wide neutral `#E5E7EB` bar for the **amount due**, with a narrower sage bar inside it, anchored to the baseline, for the **amount collected**. Bars have 4dp rounded tops.
  - There is one y-axis only, in ₹ short Indian format (₹50k, ₹1L, ₹1.5L).
  - The current, incomplete period uses a lighter sage.
  - Tapping (phone) or hovering (tablet) a period shows a tooltip, e.g. "16 Nov week · Due ₹1,50,000 · Collected ₹1,45,000 (97%)", with a crosshair on tablet.
  - The legend reads Collected / Due, with a summary line below: "8-week collection rate 92% · ₹X of ₹Y".
  - "Due" per period = Σ amountDue of installments (including auto-extension rows) whose due date falls in the period. "Collected" = Σ payment transactions whose date falls in the period.
- [ ] **Receivable breakdown.** The dashboard has a "Receivable breakdown" card (₹ total sanctioned receivable). It shows **three separate labelled rows, never a stacked bar**: Collected this month (sage), Upcoming next 30 days (amber), Overdue (terracotta + warning icon). Each row has a ₹ amount, a %, and a thin 6dp bar on a `#F1F3F5` track, plus a "View overdue tracker →" link.
  - **Why rows:** palette validation showed amber `#D97706` vs terracotta `#C2410C` at ΔE 12.7, below the 15 normal-vision floor. The two must never be adjacent unlabeled segments in any chart. Status colors always appear with text labels (and an icon for overdue).
- [ ] **Chart styling.** Charts are built with `fl_chart`, styled only from `app_theme.dart` tokens: 1dp `#F1F3F5` gridlines, 11–12sp Inter `#6B7280` tabular axis labels, ≥ 44dp tap targets per bar. Each chart has an accessible semantics label summarising its values, and the summary line doubles as the text alternative.
- [ ] **Chart layout.** Mobile: both charts stack below the KPI grid, replacing the old recovery-rate bar. Tablet: Collections takes 8 columns and the Receivable breakdown 4 columns. Stitch refs: `2. Executive Dashboard` (`895c6b841da34e6ea907fc8e63352e13`) and **T2. Dashboard (Tablet with Charts)** (`71bb3c8616154c70bfc88147df57332a`), which supersedes `68380b60…`.
- [ ] **Chart data offline.** Chart data comes from the same offline cache (installments + transactions), so it works offline and updates live after a payment.

*Responsive layout: mobile + tablet*
- [ ] The app supports **Android phones and tablets**, portrait and landscape, using width breakpoints in `lib/core/theme/app_breakpoints.dart`:
  - **compact** < 600dp: single column, bottom NavigationBar (Dashboard · Calendar · Borrowers · Settings), 16dp margins.
  - **medium** 600–839dp: NavigationRail, 2-column grids (KPI 2×2), 24dp margins.
  - **expanded** ≥ 840dp: NavigationRail with labels + "+ New loan" FAB in the rail, a 12-column content grid, 32dp margins, max content width 1280dp, and **list-detail split panes** for Borrowers (40/60), Calendar (month grid | day list) and Overdue (list | contract schedule). Record Payment and Rollover open as a centered dialog / side sheet (max 560dp) instead of a full-screen bottom sheet.
- [ ] Reference tablet designs: **T2. Dashboard (Tablet)** (`68380b601259475faa0812e1f572b876`; rail, 4 KPIs in one row, Due today 8 cols + Today's collections/Overdue 4 cols, recovery bar) and **T5. Borrowers (Tablet split view)** (`cb13c4fec99c4152ab07070cbd9d364b`; master list 40% + profile/contracts/receipts detail 60%). Other screens on tablet follow the same rail + grid rules.
- [ ] All screens are built from shared responsive scaffolds (`AdaptiveScaffold`, `ListDetailLayout`), with no per-screen breakpoint maths. Text scales up to 1.3× without overflow, touch targets are ≥ 48dp, and widget tests cover compact and expanded widths for Dashboard and Borrowers.

*UI & formatting*
- [ ] Every currency value uses ₹ with Indian grouping (₹1,00,000; ₹12,34,567). Every amount and date renders with tabular figures.
- [ ] Screens match the 8 Stitch screens in layout, color and typography. No widget contains a hard-coded hex color, font size or radius; everything comes from `app_theme.dart`. Overdue uses terracotta #C2410C, collected sage, upcoming amber, and primary actions slate.
- [ ] **Offline-first:** every screen and action works without internet, using Firestore persistence and queued writes. Only sign-in, accepting an invite and account deletion need a connection, and the app says so plainly.

**Scope:**

In scope:
- Everything in the acceptance criteria above, **Android only**. Publishing to Google Play is the final step.
- Company registration during sign-up (the creator becomes owner), member invites by email or code, role management.
- Offline-first operation with Firestore sync. Play-compliance features: in-app account deletion, privacy/terms links, a release `.aab`.
- A new Firebase project `microfinance-loan-mgr` with Auth (Google), Firestore, Functions and rules, plus Firestore emulator/unit tests for the ledger maths.

Out of scope:
- Credit scores/tiers, UPI payment verification, auto-mandate, batch UPI payment links.
- Server-sent push (FCM) and automatic SMS/WhatsApp to **borrowers**. Borrower reminders are launched by the user only. Collection notifications go to the app user's own device as local notifications.
- Late fees or penalties of any kind (Stitch: "Zero Hidden Penalties"). Interest beyond the upfront deduction.
- PDF/CSV statements and export, web/desktop builds, collector-to-borrower assignment, multi-currency.
- iOS, the App Store and Sign in with Apple.
- Cloud Functions / server-side enforcement. Spark plan only.
- The privacy-policy web page content, and Play Console account creation ($25 one-time). The user does these. The Play checklist and internal-track upload are in scope.
- Subscriptions, paid plans or in-app purchases.
- Hard deletes of financial records. Contracts can only be cancelled by an owner if no payment exists.

**Risks & Dependencies:**
- **Trusted devices:** with no Cloud Functions, ledger maths runs on the device. A tampered APK could write bad amounts within what the rules allow. This was accepted for offline-first. Rules still validate role, field types and amount > 0, and treat transactions as immutable.
- **Offline conflicts:**
  - Two staff offline at the same time can both collect the same installment, and the result appears as "Excess collected" after sync.
  - An owner editing or rolling over a contract while a collector records a payment on it offline is a harder case: the payment can land on a contract already marked `rolledOver`. The design must handle a late payment on a closed contract by flagging it and carrying it into the successor contract.
  - The Tech Lead must specify both cases.
- **Invites need a connection** (reading the invite doc by code). Invite acceptance is online-only.
- **Google Sign-In on Android** needs the debug and release SHA-1/SHA-256 fingerprints registered in Firebase. The FlutterFire CLI is not installed yet.
- **Ledger correctness** (FIFO replay, rollover, reschedule) is the highest-risk logic. It must live in a pure-Dart domain layer with exhaustive unit tests, plus Firestore-emulator rules tests.
- **Money precision:** amounts must be stored as integer paise or whole rupees, never as floating-point.
- **Timezone:** due dates and "today" must use IST (Asia/Kolkata) consistently on both client and server, or overdue day counts will be off by one.
- **Invite flow:** invites are code-based and sent from the owner's phone by WhatsApp or SMS. There is no email matching. Code guessing is limited by 6 characters from a 31-character unambiguous alphabet (~887M combinations), single use, 7-day expiry, and rules that only allow reading an invite by its exact code doc ID (no listing). The Play-referrer auto-fill only works once the app is published to Play; before that, the code is entered by hand.
- **Google Play review:** Play's *Personal Loan* app policy (stricter in India, where it requires an RBI-licensed lender or partner declaration) applies only to apps that *offer loans to users*. Position and declare this app as a **lender's bookkeeping / business ledger tool**. A misclassified listing risks rejection.
- **Play Console:** needs a privacy policy URL and Data Safety form answers (financial info and contacts are stored).
- **Scope size:** this is a full app, so the Scrum Master will need several sprints.
- **Stitch mocks** contain decorative elements (scores, UTR verification, hashing copy) that are out of scope. The UI team must omit them rather than fake them.

### Addendum 2026-11-24: Onboard an existing loan
> Filled by: Business Analyst (feature request from the user, 2026-11-24)

**Knowledge Sources Consulted:**
- `docs/kani/knowledge/KNOWLEDGE_BASE.md`: no completed runs indexed yet (marker only).
- `README.md`: Flutter template text, nothing relevant.
- This living doc: Section 0, Section 1 (contract, payment, overdue, auto-extension, waiver and dashboard criteria), Section 2 (schema, rules outline, write paths), Section 3 and the Section 4 logs of Sprints 5–7.
- `CLAUDE.md` (project rules).
- Code: `lib/features/contracts/` (`create_contract_screen.dart`, `loan_terms_controller.dart`, `loan_schedule_fields.dart`, `date_field.dart`, `contract_draft.dart`, `contract_repository.dart`), `lib/features/payments/` (`payment_repository.dart`, `payment_providers.dart`, `record_payment_sheet.dart`), `lib/domain/ledger/` (`validators.dart`, `schedule_generator.dart`, `contract_projection.dart`, `portfolio_metrics.dart`), `lib/core/firebase/chunked_batch.dart`, `firebase/firestore.rules`, and the borrower profile "New loan" action.

**Request Summary:**
A lender moving to Nordic Ledger already has loans running on paper or in another system. Many of them are part-way through repayment. The owner needs a screen to **onboard an existing, in-progress loan**: enter the original terms and dates plus what the borrower has already paid. The app then shows that loan exactly as if it had been run in the app from day one: what is paid, partly paid and overdue today, and what is still to come. Without this, a lender cannot move their existing book into the app, and the dashboard would show only part of the business.

**Where backdating is blocked today (verified in code, 2026-11-24):**
- **UI (the only real block for contracts).**
  - `LoanTermsController.draft()` always sets `disbursedOn: today`. The form has no disbursement-date field.
  - The "First collection date" `DateField` in `loan_schedule_fields.dart` is limited to `first: today`, `last: today + 366`.
  - The rollover screen reuses the same controller, so it has the same limits.
- **UI (payments).** The Record Payment date picker allows `today − maxBackdateDays` (30, in `payment_providers.dart`) up to today. No future dates are allowed.
- **Domain validators.** `validateContractTerms` checks only `firstDueDate ≥ disbursedOn`. It has no check against today in either direction. `validatePaymentAmount` does not look at dates at all. `validateReschedule` blocks a new date before today; that rule is unrelated to this feature.
- **Repositories.** `createContract` and `recordPayment` pass the command's dates through unchanged. Reversals and reschedule audits are dated `today`.
- **Firestore rules.** Contract create checks only that `firstDueDate` and `disbursedOn` are `yyyy-MM-dd` strings, and that `totalPaidPaise == 0`. Transaction create checks only that `paidOn` is a `yyyy-MM-dd` string. **The rules have no date window.** A past or future `disbursedOn`, `firstDueDate` or `paidOn` is accepted today. The only server-side obstacle to onboarding is `totalPaidPaise == 0` on contract create.

**User decisions (fixed; not to be changed downstream):**
1. **How past payments are entered: BOTH.**
   - **Opening total (quick):** one "Already collected ₹X" figure.
   - **Itemised (optional, detailed):** a list of individual past payments, each with a date, an amount and a mode (UPI / Cash / Bank).
2. **Past cash counts everywhere**, as real payments on their dates: Total collected, the collections chart, the calendar, collected this month and the borrower's receipts and Collected tile.
3. **Shortfall is shown as overdue**, like any loan. Unpaid past installments show as Overdue with days late, and they auto-extend at the end through the existing projection. There is no special roll-forward.
4. **Owner only**, enforced in the UI and in `firestore.rules`.

**BA decision: the date of an opening total (recommendation, pending user confirmation; see open question 1).**
- **Option A: one payment dated on the onboarding day (today).** This creates a one-day spike:
  - Received today, the "Today's due" progress, collected this month and the current chart bar all jump by the whole historic amount. For example, ₹60,000 shows as "received today" when nothing was collected today.
  - Past chart periods show that loan's installments as *due* with ₹0 collected, so past collection rates look poor. The current period can go far above 100%.
  - The daily digest and any handover reconciliation for today would be wrong.
- **Option B (recommended): spread across the covered installments' due dates.** The opening total is allocated oldest-first over the schedule rows due on or before today. Each covered row gets one payment dated on its due date, for its amount; the last covered row may be partial.
  - Any amount beyond the dues up to today is an advance. It is dated on the latest of (disbursedOn, last past due date), so it never lands on today.
  - The chart, calendar and monthly figures then look as they would have if the loan had been run in the app. Received today is untouched.
  - **Cost:** the spread payments are reconstructed dates, not dates the lender actually recorded. They are labelled "Opening balance" in the contract ledger and receipts so nobody mistakes them for real collections. A daily loan can produce hundreds of payment docs. The Tech Lead handles that with chunking.
- If the lender knows the real dates, they use the itemised mode, which records exactly what they enter.

**Stakeholder Impact:**
- **Owner:** can bring the existing book into the app, loan by loan, offline, and sees an "as of today" preview before saving. Onboarding mistakes are corrected with the existing owner reversal.
- **Collector:** cannot onboard (the screen and entry points are hidden, and the rules deny it). After sync, collectors see onboarded loans like any other loan: due today, overdue and calendar. They can record new payments on them.
- **Dashboard and reports:** Total net disbursed rises by the onboarded loan's net cash. Total collected, the chart, the calendar and collected-this-month include the historic cash on its dates. Sanctioned receivable and Total overdue include the loan's balance and its overdue shortfall.
- **Notifications:** an onboarded loan with past shortfall triggers the overdue nudge from the next scheduling run.
- **Borrowers (not app users):** their outstanding balance and overdue days match the paper record, provided the owner enters it correctly.

**Acceptance Criteria:**

*Entry and access*
- [ ] An owner can start "Onboard existing loan" from two places:
  - the New loan screen, through a "New loan · Existing loan" toggle at the top;
  - the borrower profile, through an "Existing loan" action beside "+ New loan".
  
  Both open the same onboarding screen, preselecting the borrower when started from the profile.
- [ ] A collector never sees either entry point. Opening the onboarding route directly as a collector shows "Only owners can onboard loans." and leaves the screen. Firestore rules deny a collector creating an onboarded contract or an onboarding payment (verified by rules tests).

*Original terms and dates*
- [ ] The screen captures the same terms as a new loan: borrower, sanctioned amount, upfront interest (flat ₹ or %), frequency, installment amount and preferred weekday or month day. It also captures an optional previous reference number (the paper or old-system loan number), guarantor, purpose and notes. Net cash handover and effective % update live as on the New loan screen.
- [ ] **Disbursed on** is a required date from **today − 3 years to today**. Future dates cannot be picked.
- [ ] **First collection date** is a required date from **disbursedOn to disbursedOn + 366 days**. It may be in the past, today or the future.
- [ ] The full base schedule is generated from the original first collection date with the existing rules: tenor, remainder on the last row, month-end clamping and the 366-installment limit. Some or all rows may fall in the past.

*Past payments*
- [ ] A "Collected so far" section has a segmented control: **Opening total** (default) and **Itemised payments**. Either mode may be left at ₹0, which onboards a backdated loan with nothing collected.
- [ ] **Opening total mode:** one ₹ amount and one payment mode (default Cash). A helper line explains how it will be dated, for example "Spread across 7 installments due up to today", per the confirmed option for open question 1.
- [ ] **Itemised mode:** the owner adds, edits and removes payment rows (date, amount, mode, optional reference). Rows are listed newest first with a running total.
  - A **"Fill from schedule"** helper pre-fills one row per installment due up to a chosen date, at its due date and amount. The owner then edits the rows.
  - At most 1,100 rows are allowed.
- [ ] **Validation, blocking save with an inline message:**
  - every amount > ₹0;
  - every payment date within **[disbursedOn, today]**, so no future dates and nothing before disbursement;
  - total collected **< sanctioned** (see open question 2 for the fully repaid case);
  - Disbursed on and First collection date within the limits above;
  - all existing new-loan term validations.
- [ ] Past payments are stored as ordinary, immutable `payment` transactions with their past dates, marked as recorded at onboarding. The contract's running paid total starts at the total collected. Paid, partial and overdue rows are derived by the existing FIFO projection and are never stored.

*"As of today" preview*
- [ ] Before saving, the screen shows a live preview computed by the same projection the app uses after saving:
  - tiles for Collected, Outstanding and Overdue (₹, number of installments, highest days late);
  - the schedule timeline with paid, partially paid, overdue (with "N days late"), due today, upcoming and auto-extension ("Added") rows;
  - the maturity date and cycles n/N.
  
  The preview matches what the contract detail shows after saving, to the paisa.
- [ ] The save button reads **"Onboard loan"** with a summary line ("Outstanding ₹X · N overdue"). Saving **works offline** and confirms with "Saved · will sync". After saving, the app opens the contract detail.

*After onboarding*
- [ ] The contract detail and borrower profile show an "Onboarded {date}" marker and the previous reference, if one was given. Onboarding payments are labelled "Recorded at onboarding" (itemised) or "Opening balance" (opening total) in the ledger and recent receipts. The receipt-share action is not offered for them.
- [ ] Unpaid past installments show as Overdue with days late, in the Overdue tracker, Total overdue, the calendar and the overdue nudge. The shortfall auto-extends at the end, exactly like a loan created in the app.
- [ ] The onboarding payments count as cash on their own dates in Total collected, the collections chart (8W / 6M / 12M), the calendar, collected this month and the borrower's Collected tile. They do **not** add to "Received today" unless a payment is actually dated today.
- [ ] Total net disbursed includes the onboarded loan's net cash. Its disbursement is dated on the original Disbursed on date.
- [ ] New payments, reschedules, rollover, the close-loan chip and the early-closure waiver work on an onboarded loan exactly as on any other loan.
- [ ] An owner can reverse any single onboarding payment with the existing reversal (reason required). The reversal is dated on the original payment's date, so history is corrected in place and today's figures do not go negative. An owner can also reverse a whole opening total in one action ("Reverse opening balance").
- [ ] Every document written stamps `recordedBy`, `recordedByName`, `recordedAt` and `clientRecordedAt`. Every amount and date renders with tabular figures and ₹ Indian grouping. The screen follows the Nordic Ledger tokens and adaptive layout rules on phone and tablet, and survives text scale 1.3×.

**Scope:**

In scope:
- One onboarding screen, two owner entry points, a past-payments section with both modes, the "as of today" preview, and the offline write path.
- Labels and markers on the contract detail, the ledger and receipts.
- Reversal dating for onboarding payments, and the bulk opening-balance reversal.
- Rules and rules tests, plus domain and widget tests.

Out of scope:
- Bulk import from a spreadsheet or CSV. Onboarding is one loan at a time.
- Onboarding a loan that is already fully repaid or closed (see open question 2), and onboarding a past waiver, rollover or reschedule. A past reschedule is entered by choosing the schedule that is actually in force.
- Editing an onboarded loan's terms after saving. As with any loan, corrections are reversals.
- Cancelling or deleting an onboarded contract. No hard deletes; see open question 4.
- Late fees or interest beyond the upfront deduction (unchanged).

**Risks & Dependencies:**
- **Data-entry errors** are the main business risk. A wrong first date or total makes a borrower look overdue when they are not. Mitigations: the preview is shown before saving, payments can be reversed, and there is an onboarded marker for audits.
- **Write size:** a daily loan can have up to 366 installments plus hundreds of past payments, which is more than one Firestore batch. The write must stay consistent if it is split. This is for the Tech Lead.
- **History window:** the dashboard and calendar load closed-loan history for 12 months only. Past payments of an **active** onboarded loan are all loaded and counted in Total collected. The chart and calendar show only the last 12 months, so older onboarding payments appear only in the contract ledger.
- **Trusted devices:** as elsewhere, rules can check role, dates and bounds, but not that the payment amounts add up to the contract total.
- **Depends on** Sprints 5–7 (create contract, payments and reversal, dashboard and calendar). All are passed.

**Open questions for the user** (each with the BA recommendation):
1. **Date of an opening total:** (A) one payment dated on the onboarding day, which spikes Received today, this month and the current chart bar; or (B) spread across the covered installments' due dates? **Recommend B.** It keeps today's figures and past collection rates truthful, and it is labelled "Opening balance".
2. **Fully repaid loans:** if the past payments equal the sanctioned amount, should the app block the save, or onboard the loan and close it immediately (for borrower history and lifetime figures)? **Recommend blocking in this sprint** ("This loan is already fully repaid"). The goal is moving *active* loans, and closing on create adds a second write path. Importing closed loans can be a later request.
3. **How far back:** is **3 years** for Disbursed on enough? **Recommend 3 years.** That covers any running daily, weekly or monthly loan within the 366-installment limit.
4. **Undo a wrong onboarding:** today a mistaken onboarded loan can only be corrected by reversals, and it stays in the books. Should there be an owner "Cancel onboarded loan" (status `cancelled`, excluded from all totals, audit kept), for example within 7 days? **Recommend deferring** and relying on the preview plus reversals. Raise it as a follow-up if owners hit it in practice.
5. **Upfront interest on old loans:** owners may not know the exact upfront figure. Is entering ₹0 acceptable when unknown? Net disbursed then equals sanctioned and inflates Total net disbursed. **Recommend allowing ₹0** with a helper line, "Enter what was deducted at disbursement; ₹0 if none".

**User answers (2026-11-24), first approval gate: plan APPROVED, start Sprint 7b.**
1. Opening total: **spread over the covered installments' due dates**, labelled "Opening balance".
2. Fully repaid loans: **blocked for now**. Collected must be less than sanctioned.
3. How far back: **3 years** (accepted as recommended).
4. Undo a wrong onboarding: **deferred**. Corrections are made by reversals.
5. Upfront ₹0 when unknown: **allowed**, with a helper note.

### Addendum 2026-11-29: Cancel a loan entered by mistake

**User request:** "Delete a loan entered by mistake." It is implemented as **Cancel**: nothing is ever hard-deleted, and the history stays.

**User decisions (final):**
1. **When it is allowed.** Only on an **active standard (new) loan** with **no money recorded against it**: no unreversed `payment`, `rolloverSettlement` or `waiver`.
   - If any exists, the app says: "Reverse the recorded payments first, then cancel."
   - Once every payment is reversed, Cancel is allowed again.
   - **Owner only**, and a **reason is required**.
   - Onboarded loans keep their Sprint 7c "Cancel onboarded loan", which reverses their onboarding payments.
2. **Rolled-over loans cannot be cancelled.** This covers both sides: the old loan (status `rolledOver`) and the new one (`rolledOverFromContractId` set).
3. **After cancelling**, the loan is hidden from:
   - the dashboard, its KPIs, calendar and overdue tracker;
   - the reminders;
   - the borrower's Active and Closed tabs;
   - the borrower list counts and badges.

   A new **"Cancelled (N)"** tab on the borrower profile lists it. A cancelled loan opens the neutral cancelled-loan detail page, which shows who cancelled it and why.


### Addendum 2026-11-30: Recent activity & Reports

**Knowledge sources consulted:**
- `CLAUDE.md`, `.claude/CLAUDE.md`, and project memory (`nordic-ledger-project`, `firestore-batch-ordering`).
- `docs/kani/knowledge/KNOWLEDGE_BASE.md`: empty index, no prior runs.
- This living doc: Sections 0–3, the onboarding (2026-11-24) and cancel-loan (2026-11-29) addenda, and the Sprint 9 log.
- `docs/play-publishing-checklist.md`: §4 store listing and §8a Data safety.
- `firebase/hosting/public/privacy/index.html` and `lib/features/settings/presentation/screens/legal_screen.dart`. The in-app `privacySections` mirror the hosted policy.
- `firebase/firestore.rules` and `firebase/firestore.indexes.json`.
- Every write path:
  - `contract_repository.dart`, `payment_repository.dart` and `rollover_repository.dart`;
  - `borrower_repository.dart`, `members_repository.dart` and `company_repository.dart`;
  - `invite_repository.dart`, `account_repository.dart` and `user_settings_repository.dart`;
  - `chunked_batch.dart` and `balanced_chunks.dart`.
- `pubspec.yaml` and `pubspec.lock`, plus pub.dev metadata for `pdf`, `excel`, `excel_community` and `syncfusion_flutter_xlsio`.

**Request summary.** A company can have several owners. For transparency, each owner needs to see what everyone in the company did:
- an owner-only **Recent activity** feed, opened from a header bell with an unread badge;
- owner-only **Reports** over any date range, exported as **PDF and Excel**, covering:
  - loans created, new and onboarded;
  - amounts disbursed;
  - amounts collected;
  - rollovers;
  - cancellations with their reasons.

The Play listing, the privacy policy and the publishing checklist must describe both features.

**Stakeholder impact.**
- **Owners** get an audit trail of every action by every member. Each entry shows who did it, when, what changed (before → after for edits) and why (for cancellations and reversals). They also get shareable period reports for partners and accountants.
- **Collectors:** nothing visible changes. Their payment and reschedule actions now also write an activity entry, which they cannot read.
- **Data / ops:** a new append-only collection, `companies/{cid}/activity`. Expect roughly one document per user action, about 1 KB each, which comes to tens of MB a year for a busy company. Report exports run server reads proportional to the transactions in the chosen range. The project is on Blaze, so this is cheap, but it is not free.
- **Play / legal:** the Data safety form gains **App activity → Other actions**. The privacy policy explains that owners see members' actions and that exported files leave the app through the share sheet.

**User decisions (final, 2026-11-30):**
1. The activity feed is **owners only**. Collectors don't see it, and the **rules enforce** this: collectors may create entries but never read them.
2. **Feed contents:**
   - **Loans:** created, onboarded, rolled over, cancelled (with reason), closed.
   - **Money:** payment recorded, payment reversed (with reason), waiver, opening balance reversed, onboarding repair.
   - **Borrowers & schedule:** borrower added, borrower edited, installment rescheduled.
   - **Team & company:** member joined, role changed, member removed, invite sent, invite revoked, company settings changed.
3. "Content update" means both of these:
   - edits appear in the feed with **before → after** values;
   - the Play listing, `firebase/hosting/public/privacy/index.html` (not deployed yet) and `docs/play-publishing-checklist.md` describe the new features.
4. **Reports:**
   - **owners only**;
   - **any date range**: this month, last month or custom;
   - older ranges need internet, because they use server queries;
   - shared through the **Android share sheet**;
   - both **PDF** and **Excel (.xlsx)**.

**Constraints carried in (CLAUDE.md and memory):**
- There are no Cloud Functions, so every activity entry is written **client-side, in the same `WriteBatch` as the action it describes**. That keeps it atomic and offline-safe.
- The entry is **immutable**, and `actorUid == request.auth.uid` is stamped.
- Respect the 450-op batch cap and the production batch-ordering finding.
- **Push notifications to other owners' phones are not possible without Functions.** Their badge updates when their app next syncs.
- Money is int paise formatted with `inr_format`. Dates are IST.

**Acceptance criteria:**

*Activity: write side*
- [ ] Each of these user actions writes **exactly one** `activity` doc in the **same batch or transaction** as the action:
  - loan created, loan onboarded, rollover;
  - cancel loan, cancel onboarded loan;
  - payment, payment that closes a loan, reversal, waiver;
  - opening-balance reversal, onboarding repair;
  - reschedule;
  - borrower add, edit and archive;
  - invite send, resend and revoke;
  - invite accept;
  - role change, member removal, leaving a company at account deletion;
  - company registration.

  Onboarding resume batches, `contractActive` flips and follow-up chunks write **none**.
- [ ] An action done **offline** queues its activity doc with it. Both land together on reconnect: never one without the other.
- [ ] An activity doc cannot be updated or deleted by anyone (rules).
- [ ] `actorUid` always equals the signed-in user (rules).
- [ ] An activity doc that claims an owner-only event type is rejected when the writer is a collector.
- [ ] A borrower edit stores before → after for each changed field: name, phone, locality, notes. Values are capped at 120 characters. An edit that changes nothing writes no activity.
- [ ] A role change stores role before → after.
- [ ] A reschedule stores the due date before → after and the amount moved.
- [ ] Cancellations, reversals and waivers store the reason.
- [ ] Every money field is int paise, and every civil date is `yyyy-MM-dd` IST.
- [ ] The largest existing batches stay ≤ 450 ops with the extra activity op:
  - daily-loan create or rollover (≤ 372);
  - onboarding batch 1 (the budget reserves 1 op);
  - cancel-loan batch 1.

  Tests prove each.

*Activity: read side*
- [ ] **Owners** see a bell with an unread badge in the app header: the Dashboard header on phones, the top of the NavigationRail on tablets.
  - The badge counts activity by **other** members recorded after this owner's `lastSeenActivityAt` for the active company.
  - It shows "99+" above 99.
  - **Collectors never see the bell**, and the `/activity` route redirects them away.
- [ ] A collector's query of `activity` is **denied by the rules**. A collector's create is allowed.
- [ ] The Activity screen lists entries newest first:
  - grouped by IST day (Today / Yesterday / date);
  - each entry shows the actor's initials avatar, a per-type icon with a text label, a one-line summary with tabular amounts, and the time;
  - a "Recorded offline · synced HH:mm" pill appears when sync came more than 5 minutes after the action.
- [ ] Filters:
  - category (All / Loans / Money / Borrowers & schedule / Team & company);
  - date range (Today / 7 days / 30 days / This month / Custom);
  - person (Everyone / one member).

  Filters combine, and results are paginated 30 per page with "Load older activity".
- [ ] Opening the screen, or tapping "Mark all read", sets `lastSeenActivityAt[cid]` and clears the badge on this device. Other devices clear it after they sync.
- [ ] Phone: a single list, and tapping an entry opens its detail (before → after table, reason, "Open loan / borrower" link).
- [ ] Tablet (≥ 840 dp): a 40/60 list-detail split.
- [ ] Both layouts survive 1.3× text scale.
- [ ] The end of the feed says that activity is recorded from the date of the oldest entry and points to **Reports** for older history.

*Reports*
- [ ] Owners open **Reports** from Settings, and on tablets from the rail. Collectors cannot reach the route.
- [ ] Range picker: This month / Last month / Custom (from ≤ to, at most 366 days, IST civil dates).
- [ ] Section toggles: Summary (always on), Loans created, Disbursements, Collections by mode, Rollovers, Cancelled loans, and Overdue snapshot (as of today, off by default).
- [ ] The on-screen preview shows the totals before export:
  - loans created: new vs onboarded;
  - disbursed;
  - collected net of reversals, by mode;
  - rolled over;
  - cancelled.
- [ ] Data comes from **server** queries scoped to the active company and the range.
  - **Offline:** the app falls back to the cache with a visible "may be incomplete" banner.
  - **Report files:** the banner text is also printed in the report.
- [ ] Money rules:
  - **Collections:** payments in range minus reversals of payments in range. This includes onboarding-origin cash dated in the range. Rollover settlements and waivers are excluded from cash and shown in their own lines.
  - **Disbursed:** disbursement transactions dated in range on loans that are not cancelled.
  - **Cancelled loans** appear only in the Cancelled section, with reason, who cancelled and the date.
- [ ] **Export PDF:**
  - an A4 multi-page report: header with company, range, generated-at (IST) and generated-by;
  - the summary;
  - tables per section;
  - page x of y.
  - Amounts use `₹` Indian grouping and tabular figures, in the bundled Inter font so the `₹` glyph renders.
- [ ] **Export Excel:**
  - an `.xlsx` with one sheet per section, plus an itemised Collections sheet that lists every payment and reversal;
  - amounts are numeric cells in rupees with an Indian-grouped `₹` number format;
  - dates are real date cells.
- [ ] Both files open the Android share sheet. They are named `NordicLedger_<company>_<from>_<to>.pdf|xlsx`, and nothing is uploaded anywhere.
- [ ] The totals in the PDF, the Excel file and the on-screen preview match exactly. This is tested from one shared `ReportModel`.

*Content*
- [ ] The Play short and full description (checklist §4) mention the owner activity feed and the PDF/Excel reports. The positioning stays: bookkeeping only, with no lending, credit or SMS wording.
- [ ] The privacy policy (hosted page **and** in-app `privacySections`) covers four points:
  - owners can see a log of every member's actions in their company;
  - exported reports are created on the device and shared only where the user chooses;
  - the activity log is kept like other company records;
  - deleting your account leaves your past entries, attributed by name.
- [ ] The checklist's §8a Data safety table adds **App activity → Other actions**, and removes "app activity" from the "Not collected" line.
- [ ] Screenshots include the Activity and Reports screens, with sample data only.

**Scope.**

In scope:
- the activity schema, rules, indexes and the writes in every existing flow listed above;
- the bell and badge, the Activity screen (phone and tablet), filters and pagination;
- the Reports builder, the PDF and XLSX generators and share;
- the content and policy updates.

Out of scope:
- push notifications to other owners: impossible without Functions;
- activity **backfill** of history from before this feature (start fresh; see below);
- a company-settings edit screen: none exists today, so the `companySettingsChanged` type is reserved for when one is added;
- scheduled or emailed reports;
- collector-visible activity;
- deleting or retention-trimming activity docs: they are immutable and kept like ledger records.

**Risks & dependencies:**
- **Package compatibility (verified 2026-11-30 with `flutter pub add --dry-run`):**
  - `pdf` 3.13.x needs Dart ≥ 3.12, and we are on 3.11.5. **`pdf ^3.12.0` resolves**, downgrading the transitive `archive` 4.7.1 → 4.0.9 and `image` 4.13.1 → 4.11.0.
  - **No maintained xlsx package resolves.** `excel` 4.0.6 needs `archive ^3` / `xml <7`. `excel_community` and `syncfusion_flutter_xlsio` need `xml ^7`, which is blocked by `flutter_native_splash` 2.4.7 (`xml ^6.6.1`; 2.4.8+ needs `meta 1.18`, above Flutter's pin).
  - Syncfusion also needs a commercial licence above $1M revenue.
  - **Decision:** a small in-house XLSX writer on `archive`. See Section 2.
- **Fonts:** the bundled fonts are **variable** TTFs, which the `pdf` package does not interpolate. Static Inter Regular/SemiBold and Plus Jakarta Sans Bold instances (OFL) must be added for PDF only. The `₹` glyph must be verified in each.
- **Batch ordering (memory):** the activity op must not depend on any other doc in the batch. It doesn't: its rules read only the member and company docs.
- **Cost:** a 12-month report on a busy company can be tens of thousands of reads. The 366-day cap and the preview-then-export flow keep this bounded.
- **Rules deploy:** the new rules and indexes must be deployed before the 9b on-device test. Without that, every action's batch is rejected at sync, because the activity doc is denied. **This makes the deploy order critical:** deploy the rules before shipping a build that writes activity.

**Open questions for the user (with recommendations):**
1. **Backfill or start fresh?**
   - **Recommendation: start fresh.**
   - The rules require `actorUid == auth.uid`, so a backfill would have to fake other members' authorship or weaken that rule. It would also cost one write per historical transaction.
   - Reports already read the full ledger, so history is not lost. It is just not in the feed.
   - The feed's end says "Activity is recorded from {date}. Use Reports for earlier loans and payments."
2. **Local notification when new activity arrives?**
   - **Recommendation: no, badge only for v1.**
   - Android stops Firestore listeners when the app is backgrounded or killed. A notification would fire only sometimes, which reads as broken push.
   - Revisit with an opt-in "notify me while the app is open" toggle if owners ask.
3. **Report access for collectors.** Collectors can already read all company ledger data, because their dashboard needs it. "Owners only" for Reports is therefore a **UI and route gate**, and no rule can stop a collector's queries without breaking their own screens.
   - **Recommendation:** accept this. The activity feed is the one place where the rules enforce owner-only.
4. **Custom range cap.** **Recommendation:** 366 days per export, to bound reads and PDF size. Use several exports for longer periods.
5. **Do onboarded loans count as "Disbursed" in a range?** **Recommendation:** count them only when their **original disbursement date** is inside the range, which is cash basis. They are always listed under "Loans created" when they were *entered* in the range, marked "Onboarded".
6. **Company settings.** No company-edit screen exists today; the company name is set at registration. **Recommendation:** reserve the event type now, and add "Edit company name" (owner, with before → after) only if you want it in this release.

**User answers to the open questions (final, 2026-11-30):**
1. **Backfill:** start fresh, no backfill. Accepted as recommended.
2. **Local notification:** none for activity in v1; badge only. Accepted as recommended.
3. **Reports access:** gated in the app only (UI and route). Accepted. The activity feed remains the only rules-enforced owner-only read.
4. **Custom range cap:** 366 days per export. The plan is approved.
5. **Onboarded loans in Disbursed:** they count by their **original disbursement date** (cash basis). Accepted as recommended.
6. **Company settings:** **add an owner-only "Edit company name" in this release.** The feed shows it as `companySettingsChanged`, with before → after for the name. This is now in scope, and the scope line that excluded a company-settings edit screen is superseded.
   - **Write side (Sprint 9b):** one `WriteBatch` updates the company `name` and adds the activity doc. The rules require an owner, a non-empty `changes` list, and a company doc changed in the same batch. A name that is unchanged after trimming writes nothing.
   - **UI (Sprint 9c):** an owner-only "Company name" row in Settings → Company opens an edit dialog. The name is validated at 2–80 characters. Collectors see the name read-only.
   - Denormalised copies (`users/{uid}/memberships/{cid}.companyName`) are refreshed **only for the editor's own membership** in the same batch. Other members see the new name from the company doc. See Section 2, Task 31.

*Added acceptance criteria (company name):*
- [ ] An owner renames the company. The company doc and **exactly one** `companySettingsChanged` activity doc, with `changes: [{field: 'Company name', before, after}]`, land in one batch, including offline.
- [ ] A collector cannot rename the company (rules), and a collector's `companySettingsChanged` activity doc is denied.
- [ ] A rename to the same name after trimming writes nothing. A name shorter than 2 or longer than 80 characters is rejected in the UI and by the rules.
- [ ] Every screen that shows the company name shows the new name after sync.

### Addendum 2026-12-02: Contact picker, attachments and borrower location

**Knowledge Sources Consulted:**
- `CLAUDE.md`, `.claude/CLAUDE.md`, and project memory (`nordic-ledger-project`, `firestore-batch-ordering`).
- `docs/kani/knowledge/KNOWLEDGE_BASE.md`: an empty index with no completed runs.
- `README.md`: the Flutter template, nothing relevant.
- `docs/play-publishing-checklist.md`, §8a Data safety. It currently declares location, contacts and photos/files as **not collected**.
- This living doc: Section 0 (including today's feasibility addendum) and the 2026-11-30 addendum.
- `pubspec.yaml`: no Storage, picker, location or image packages yet.
- `lib/firebase_options.dart`: the bucket `microfinance-loan-mgr.firebasestorage.app` is configured.
- `firebase/firebase.json`: no `storage` section and no Storage emulator.
- `firebase/firestore.rules`: borrower create and update are **owner-only** today; transactions are immutable.
- `android/app/src/main/AndroidManifest.xml`: no location permission.
- `lib/domain/models/borrower.dart` and `ledger_transaction.dart`.
- `lib/features/borrowers/presentation/widgets/borrower_form.dart`: `PhoneField`, the duplicate-phone check.
- `lib/features/payments/presentation/screens/record_payment_sheet.dart`.
- `lib/features/reports/**`.

**Request Summary:** Staff in the field don't remember borrower phone numbers, have paper or UPI-screenshot receipts with nowhere to keep them, and need to find a borrower's house again. The feature makes borrower entry faster and less error-prone, keeps proof documents with the records they belong to, and lets any member navigate to a borrower.

**Stakeholder Impact:**
- **Owners and collectors** can fill the phone number from contacts, attach receipts and documents, and capture or navigate to a borrower's location.
- **Collectors gain one new write on borrowers:** setting the location. They gain nothing else, because borrower create and edit stay owner-only.
- **Owners alone** can remove attachments, and each removal is audited in Recent activity.
- **Data and ops:**
  - a new Firebase Cloud Storage bucket holding company files;
  - new Firestore attachment metadata;
  - new `storage.rules` with their own test suite;
  - storage costs a few rupees a month at expected volume.
- **Play and legal:** the Data safety form gains **Photos**, **Files and docs** and **Precise location**. The privacy policy (hosted page and in-app `privacySections`) and the Play listing are updated.

**Acceptance Criteria:**

*Contact picker*
- [ ] The borrower add and edit form shows a contacts icon button (≥ 48 dp, with a tooltip and semantics label) in the phone field. Tapping it opens Android's system contact picker, and the app requests **no** contacts permission (no READ_CONTACTS in the merged manifest).
- [ ] Picking a contact fills the phone field with the selected number, normalised to Indian 10-digit national display and stored as +91 E.164. These forms are all accepted: `+91 98450 12890`, `098450 12890`, `9845012890`, and numbers with spaces or dashes.
- [ ] If the contact has several numbers, the user picks one, either in the system picker or in an in-app chooser listing the numbers.
- [ ] A picked number that isn't a valid Indian mobile number fills the field and shows the existing validation error, so the user can correct it.
- [ ] The name field is filled from the contact **only if it is empty**. A typed name is never overwritten.
- [ ] The existing duplicate-phone warning fires for picked numbers exactly as for typed ones.
- [ ] Cancelling the picker changes nothing.
- [ ] Manual typing works unchanged, and the form never requires the picker.

*Borrower location*
- [ ] The borrower add and edit form has a "Use my current location" action. The first time, it asks for location permission (while-in-use only, never background).
- [ ] The location is captured from GPS with **no internet**. The form shows "Location captured · ±N m" and the capture time.
- [ ] Accuracy worse than 100 m shows a warning with a "Try again" option, but can still be saved.
- [ ] Permission denied, permanently denied, or location services off each show a plain message. Permanently denied offers "Open settings". The borrower can always be saved without a location.
- [ ] The stored fields are lat/lng (degrees, 6 decimals), accuracy in metres, captured-at time, and captured-by (uid and name). Location is optional, and the user can clear or recapture it.
- [ ] The borrower profile shows a Location row: the captured date, the accuracy, who captured it, and a **Directions** button that opens Google Maps (any maps app as fallback) at those coordinates. With no location set, it shows "No location saved" and, to members allowed to set one, a "Set location" action.
- [ ] **Collectors** can set or replace a borrower's location from the profile, and the rules permit a collector update that changes **only** the location fields. Every other borrower field stays owner-only, enforced by the rules.
- [ ] Setting, replacing or clearing a location writes one `borrowerEdited` activity entry in the same batch, showing before → after as "Location: none → set (±N m)". Raw coordinates never appear in the feed text.

*Attachments: adding*
- [ ] Attachments can be added in these places:
  - in the **Record Payment** sheet, before confirming (the dialog or side sheet on tablets);
  - on an **existing payment** in the ledger;
  - on the **borrower profile**;
  - on a **loan contract**.
- [ ] Three sources: **Take photo** (system camera), **Choose from gallery**, **Choose PDF**. None of them adds a CAMERA or storage permission.
- [ ] Photos are resized to ≤ 1600 px on the long edge and re-encoded as JPEG (quality about 80) before saving, which typically gives 150–400 KB. PDFs are stored as-is.
- [ ] A PDF over **10 MB**, or a file that isn't a JPEG, PNG, HEIC, WebP or PDF, is rejected with a clear message.
- [ ] Each item holds at most **10** attachments (active ones).
- [ ] An optional caption is allowed (≤ 80 characters).
- [ ] **Offline:**
  - adding an attachment succeeds with no internet;
  - the record (payment, borrower or contract) saves immediately;
  - the attachment shows "Waiting to upload" on this device;
  - the file uploads automatically once online, including after an app restart or phone reboot, with retries.
- [ ] Until the upload completes, other members see the attachment as "Waiting for upload from {name}'s phone". They see it as available once it has uploaded.
- [ ] Recording a payment never fails or blocks because an attachment hasn't uploaded. The payment's ledger transaction stays **immutable**: attachments are separate linked records, never a field edit of the transaction.
- [ ] Adding an attachment writes one activity entry (`attachmentAdded`) naming the parent (payment, loan or borrower) in the same batch as the attachment record.
- [ ] Owners and collectors of the company can add attachments. Non-members cannot read or write any file or attachment record (Firestore **and** Storage rules, both tested).

*Attachments: viewing, sharing, removing*
- [ ] A paperclip count shows on each payment row in the ledger, and an Attachments section on the borrower profile and the contract screen lists thumbnails (photos) or a PDF tile with the file name, size, who added it and when.
- [ ] Tapping a photo opens a full-screen viewer with pinch-zoom. Tapping a PDF opens it in the device's PDF viewer.
- [ ] Opened files are cached on the device, so files viewed once and files added on this device open offline.
- [ ] **Share** sends the file through the Android share sheet.
- [ ] **Remove** (owner only) asks for confirmation with an optional reason. The attachment then disappears from the app for everyone, and one `attachmentRemoved` activity entry is written.
- [ ] Removal is a soft-hide: the file and the record are kept and never hard-deleted.
- [ ] Collectors see no Remove action, and the rules reject a removal by a collector.
- [ ] A reversed payment keeps its attachments visible, and the reversal can carry its own attachments.

*Borrower document guidance*
- [ ] The borrower attachment picker shows the hint "For Aadhaar, upload only the masked Aadhaar (first 8 digits hidden)."

*Reports*
- [ ] The Excel Collections sheet (itemised payments and reversals) has an **Attachments** column with the count of active attachments, 0 if none. The PDF collections table shows a paperclip marker or count.
- [ ] Report totals are unchanged.

*Content and compliance*
- [ ] Privacy policy (hosted page **and** in-app `privacySections`):
  - photos and PDFs that members attach are stored in Firebase Cloud Storage for the company;
  - borrower locations are captured only when a member taps the button;
  - the app does not read the contact book: the user picks one contact in Android's picker;
  - attachments are kept like other company records.
- [ ] Checklist §8a gains **Photos and videos → Photos**, **Files and docs**, and **Location → Precise location** (collected, not shared, required, purpose App functionality). The "Not collected" line is updated to match.
- [ ] The Play listing mentions receipt and document attachments and borrower directions, and keeps the bookkeeping-only positioning.

*Quality bar (CLAUDE.md)*
- [ ] Layouts work at compact and expanded widths and survive 1.3× text scale.
- [ ] Every status (Waiting to upload, Uploaded, Failed, retrying) pairs a colour with an icon and a label.
- [ ] All numbers use tabular figures.
- [ ] `flutter analyze` is clean.
- [ ] Domain logic (phone normalisation, attachment validation, outbox retry state) is unit-tested.
- [ ] Firestore and Storage rules tests cover every new path × role.

**Scope:**

In scope:
- the system contact picker and phone normalisation on borrower add and edit;
- GPS capture, display and Directions on borrower add, edit and profile;
- a collector location-only update rule;
- attachments (camera, gallery, PDF) on payments (while recording and later), borrowers and contracts;
- the offline upload outbox, viewer, share and owner soft-remove;
- Storage bucket rules, rules tests and emulator setup;
- activity events (`attachmentAdded`, `attachmentRemoved`, location within `borrowerEdited`);
- the Reports attachment column;
- the privacy policy, Data safety and listing updates.

Out of scope:
- reading or syncing the whole contact book, and contact suggestions while typing;
- an in-app map, map pins, a Google Maps SDK or API key, geofencing, background or continuous location tracking, and a route planner across borrowers;
- OCR or auto-reading of receipt amounts, editing or annotating photos, and video or audio attachments;
- attachments on activity entries, installments or members;
- hard-deleting files, retention trimming, and recovering files from a lost phone before they sync;
- verifying documents (no KYC or Aadhaar verification).

**Risks & Dependencies:**
- **Firebase setup (user action):**
  - provision the default Cloud Storage bucket (the region is an open question below);
  - deploy `storage.rules` **before** shipping a build that uploads.
  - The Firestore rules changes (attachments, collector location update, new activity types) must also be deployed before the build, or the batches are rejected at sync. The deploy order is the same lesson as in 9b.
- **Storage rules depend on Firestore:** the cross-service `firestore.get()` membership check. Each upload or download costs one extra Firestore read.
- **Package compatibility:** this project is pinned to Dart 3.11.5, and xml/archive/meta constraints have already blocked packages (Sprint 9d). The Tech Lead must confirm with `flutter pub add --dry-run` that these resolve:
  - `firebase_storage`;
  - a contact picker that needs no permission;
  - `geolocator`;
  - `image_picker`;
  - `file_picker`;
  - an image compressor;
  - a background or retry mechanism for the outbox.
- **Batch ordering (memory):** an attachment doc plus its activity doc must not depend on another doc landing first. A "record payment with attachment" batch must stay a single batch.
- **APK size:** the new native plugins add to the current 69.7 MB.
- **Residual offline risk:** files on a phone that is lost or wiped before syncing are gone (accepted at Gate 0).
- **Play review:** precise location plus photos increases the Data safety scope. The declaration must match the app's behaviour, or the release is rejected.

**Open questions for the user (with recommendations):**
1. **Storage bucket region.**
   - Firestore runs in `asia-south1` (Mumbai).
   - **Recommendation:** put the bucket in `asia-south1` too, which keeps borrower documents in India and makes access faster.
   - Trade-off: Firebase's always-free Storage tier (5 GB) applies only to some US regions. In Mumbai, the expected volume (around 1–2 GB a year per active company) costs only a few rupees a month.
2. **Upload over mobile data.** **Recommendation:** upload on any connection by default. Files are compressed to a few hundred KB, and collectors may rarely be on Wi-Fi.
3. **Who sees borrower documents.** **Recommendation:** all company members, like the rest of the borrower record. An owner-only variant would need rules on both Firestore and Storage, and collectors could no longer show documents in the field.

**User answers (final, Gate 1 approved 2026-12-02):**
1. **Bucket region:** `asia-south1` (Mumbai), accepted as recommended. **Superseded 2026-12-02 (user):**
   - the default bucket was created in **`us-east1`**, to use the no-cost Storage tier;
   - attachment files are therefore stored in the US, while Firestore data (including attachment metadata) stays in `asia-south1`;
   - the privacy policy (Task 39) must say that.

**Added 2026-12-02 (user, during Sprint 10 verification): landscape camera cutout.**

In landscape, the app leaves a blank strip beside the camera notch or punch-hole. The app background must fill that strip, while text and controls stay clear of the cutout.

*Acceptance criteria:*
- [ ] On a device with a display cutout, in landscape (cutout on the left or the right), the app background extends into the cutout area. No black or blank letterbox strip remains on any screen: the splash, sign-in and MPIN, the Dashboard with the NavigationRail, the sheets and dialogs, and the full-screen attachment viewer from 10c.
- [ ] No tappable control, text or number sits under the cutout. The NavigationRail, app bars, FABs and list content are inset by the safe-area padding.
- [ ] Portrait behaviour is unchanged, and so are the status and navigation bar colours.
2. **Upload connection:** any connection, including mobile data. Accepted as recommended.
3. **Borrower document visibility:** all company members. Accepted as recommended.

### Addendum 2026-12-03 (b): Interest loans, Phase 1

**Knowledge Sources Consulted:**
- `CLAUDE.md` and project memory (`nordic-ledger-project`, `firestore-batch-ordering`).
- `docs/kani/knowledge/KNOWLEDGE_BASE.md`: one entry, the 2026-12-02 attachments run. Nothing on interest.
- `README.md`: the Flutter template, nothing relevant.
- `docs/play-publishing-checklist.md`: §4 positioning, "bookkeeping only; does not lend or move money".
- This living doc: Section 0, including addendum (b); Section 1's base requirements on upfront interest, auto-extension and waiver; the 2026-11-30 Reports addendum.
- `lib/domain/models/enums.dart`: `Frequency { daily, weekly, monthly }`, `TxType` including the owner waiver.
- `lib/domain/models/contract.dart`: the fields `sanctioned`, `upfront*`, `netDisbursed`, `installmentAmount`, `baseInstallmentCount`, `firstDueDate`, `totalPaid`, `totalWaived`.
- `lib/domain/ledger/` (schedule_generator, contract_projection, portfolio_metrics, overdue_tracker, rollover_calculator, row_settlement, upfront).
- The payments receipt panel.

**Request Summary:** lenders commonly charge interest per period on whatever principal is still outstanding, for example 2% a week. Each payment covers that period's interest first, and anything extra brings the principal down, so next period's interest is lower. Today the app only supports interest taken upfront with fixed installments. This feature adds **interest loans**, two more ways to set the collection days, and the everyday negotiations around them: rate cuts, forgiving or rolling over a missed period's interest, and closing a loan early.

**Stakeholder Impact:**
- **Owners** can lend on per-period interest and see interest earned separately from principal recovered. They can negotiate rate cuts and missed interest, with an audit trail.
- **Collectors** record payments as today. The app tells them exactly how much is interest due now, how much is overdue, and how much clears principal. They cannot change rates or forgive interest.
- **Borrowers** (indirectly) get receipts that show the split and the new outstanding principal.
- **Existing upfront-interest loans** gain the semi-monthly and custom frequencies. Nothing else about them changes, and existing loans and reports must produce identical figures.
- **Data and ops:** new contract fields, new immutable owner-action records (rate change, waive, capitalise, defer), a Firestore rules change and deploy, and a new pure-Dart engine with full branch coverage.
- **Play and legal:** the listing must stay "bookkeeping only". The app records interest the lender charges; it does not offer credit.

**Worked example (the reference test case):** ₹10,000, open-ended, 2% weekly, first due Mon 7 Dec.
| Week | Opening principal | Interest due | Paid | Applied to interest / principal | Closing principal |
|---|---|---|---|---|---|
| 1 (7 Dec) | ₹10,000 | ₹200 | ₹200 | 200 / 0 | ₹10,000 |
| 2 (14 Dec) | ₹10,000 | ₹200 | ₹400 | 200 / 200 | ₹9,800 |
| 3 (21 Dec) | ₹9,800 | ₹196 | ₹0 (missed) | n/a, ₹196 overdue | ₹9,800 |
| 4 (28 Dec) | ₹9,800 | ₹196 | ₹500 | 196 overdue + 196 current / 108 | ₹9,692 |

**Acceptance Criteria:**

*Creating an interest loan*
- [ ] The New loan screen offers a choice of loan type: **Upfront interest** (today's) or **Interest per period** (new). Today's flow is unchanged when Upfront is chosen.
- [ ] An interest loan captures:
  - the principal;
  - the **rate per period** (%, two decimals, greater than 0 and at most 50);
  - the frequency;
  - the repayment style;
  - an optional **processing fee** (flat ₹ or %, deducted at disbursal, so net cash = principal − fee);
  - the first due date;
  - guarantor, notes and attachments, as today.
- [ ] **Open-ended:** each period's due is the interest only. The screen shows "₹200 interest due every week · principal repaid any time".
- [ ] **Fixed principal + interest:** the owner enters a principal part per period (or a number of periods). Each period's due is the principal part plus interest on the opening principal. A preview lists the first periods and the projected last due date. The last period clears any remainder.
- [ ] Before saving, a preview shows the rate per period, the first 3 periods (date, interest, principal part, total due) and the processing fee, all with tabular figures.
- [ ] The loan saves offline in one batch, like today's create, and writes one `loanCreated` activity entry showing the kind and rate. Loan numbers continue the company sequence.

*Frequencies (both loan types)*
- [ ] **Semi-monthly:** the owner picks two fixed day-of-month dates (default the 1st and 16th). A day missing from a month, such as the 30th or 31st, falls on that month's last day.
- [ ] **Custom:** every **N weeks** (N from 1 to 8) on a chosen weekday. Example: every 2 weeks on Monday.
- [ ] Daily, weekly and monthly behave as today for upfront loans. For interest loans, the rate applies per that period.
- [ ] Upfront loans can use semi-monthly and custom, with the schedule preview, calendar, notifications and overdue all correct.

*Interest and payment allocation (interest loans)*
- [ ] Interest for each period = rate × principal outstanding at the start of that period, **rounded to the nearest rupee** (half rounds up). It is charged in full on the period's due date.
- [ ] Each payment is applied in this order:
  1. overdue interest, oldest first;
  2. current-period interest;
  3. (fixed style) the period's principal part, then any overdue principal parts;
  4. remaining principal.

  Principal never goes below ₹0. An amount above the payoff is refused with the payoff figure shown.
- [ ] A principal reduction applies to the **next** period's interest. The reference table above must reproduce exactly.
- [ ] The interest/principal split is **always recalculated** from the full history: payments ordered by paid-on date, then recorded time. A back-dated payment synced late by another device re-splits correctly. Nothing about the split is stored on the payment.
- [ ] A payment reversal (existing owner action) removes the payment from the replay, and every later period recalculates.
- [ ] The Record Payment sheet for an interest loan shows:
  - the interest due now (overdue plus current);
  - the principal outstanding;
  - quick chips: **Interest only ₹X**, **Interest + ₹Y principal** (fixed style), and **Close loan ₹Z** (foreclosure).

  After entry, it shows the split: "₹200 interest · ₹200 principal · principal after ₹9,800".
- [ ] The receipt text includes the split and the new principal: "Received ₹400 (₹200 interest, ₹200 principal). Principal outstanding ₹9,800."

*Overdue and missed interest*
- [ ] Interest not fully paid by its due date becomes **overdue interest**: an Overdue status, days late counted from the oldest unpaid period, and shown in the Overdue tracker, Calendar and Dashboard.
- [ ] Overdue interest **never earns interest** unless the owner capitalises it.
- [ ] On an overdue period the owner (only) can choose one of these, each with an optional note (a reason is required for waive):
  - **Waive:** that period's unpaid interest becomes ₹0 and is recorded as an interest waiver;
  - **Add to principal:** the unpaid interest is added to principal from the next period, and future interest is charged on it;
  - **Defer to closing:** it stays owed but stops counting as overdue, and is due with the final payoff;
  - **Keep overdue:** the default; nothing is recorded.
- [ ] Each action is an **immutable record** written in one batch with exactly one activity entry. A mistaken action is corrected with a new reversal record, never an edit or delete.
- [ ] Collectors cannot see these actions, and the rules deny them.

*Rate change on negotiation*
- [ ] The owner can change the rate (for example 2% → 1.5%) effective from a chosen **future period start**, by default the next period. Past and current periods keep their rate.
- [ ] The loan screen shows a rate history (date, old → new, who, note). The change is an immutable record plus one activity entry with before → after. Collectors cannot change rates (UI and rules).

*Foreclosure*
- [ ] **Close loan** (any member records the payment; it is a payment) shows the payoff = principal outstanding + all unpaid and deferred interest + the **full current-period interest**, where the current period is the one containing today.
- [ ] Paying the payoff closes the loan.
- [ ] The owner can settle for less using the existing early-closure waiver: the shortfall is recorded as a waiver, split into interest waived and principal waived.

*Loan screens, dashboard and reports*
- [ ] The interest-loan detail shows:
  - principal outstanding and the rate;
  - next due (date and amount) and overdue interest;
  - interest collected to date and principal repaid to date;
  - a period timeline in the style of the existing installment timeline (opening principal, interest, paid, split, status: Paid, Partial, Overdue, Waived, Capitalised, Deferred, Upcoming);
  - the rate history and owner actions.
- [ ] The **dashboard** KPIs include interest loans:
  - **Net disbursed** = principal − fee;
  - **Receivable** = principal outstanding + interest due to date (unpaid, not waived); future interest is not counted;
  - **Collected** = cash in;
  - **Overdue** = overdue interest, plus overdue principal parts for fixed style.

  A new **"Interest earned"** line shows the period's collected interest, split from principal.
- [ ] **Reports (PDF/Excel)** add interest collected and principal collected columns and totals, by mode and itemised. Interest waived and capitalised get their own lines. Upfront-loan totals are unchanged, and the PDF == Excel == preview parity tests still pass.
- [ ] The **Activity** feed shows the new types: rate changed, interest waived, interest capitalised, interest deferred.

*Quality bar (CLAUDE.md)*
- [ ] Money is int paise in storage. The engine computes in paise and rounds interest to whole rupees per period.
- [ ] Civil dates are IST. "Today" comes only from the injectable clock.
- [ ] The new engine has **100% branch coverage**, including:
  - the reference table;
  - missed periods, reversals, rate changes mid-loan, capitalise, waive and defer;
  - semi-monthly month-end handling;
  - custom N-week steps;
  - a 366-day daily loan;
  - late back-dated payments.
- [ ] Rules tests cover every new field and record × role (owner, collector, non-member).
- [ ] Widget tests run at compact and expanded widths and at 1.3× text.
- [ ] Every status pairs colour with a label or icon.
- [ ] **Stitch:** the new and changed screens (loan type choice and interest form, Record Payment for interest, interest loan detail and timeline, owner action sheet, rate change dialog, dashboard interest line) are designed in Stitch project `7509627548686012595` (design system "Nordic Ledger") before UI work, and the UI follows them.
- [ ] Existing upfront loans: every existing test still passes, and figures are unchanged.

**Scope:**

In scope (Phase 1):
- interest loans (open-ended and fixed principal + interest), with an optional processing fee;
- semi-monthly and custom (every N weeks on a weekday) frequencies for both loan types;
- the replay engine and payment allocation;
- overdue, and the waive, capitalise and defer actions;
- rate changes and foreclosure;
- the receipt split;
- the dashboard, calendar, overdue tracker, notifications and reports integration;
- rules and tests;
- Stitch designs.

Out of scope:
- **Phase 2:** onboarding existing interest loans; rollover and top-up of interest loans.
- Interest-on-interest (compounding) except through the explicit "Add to principal" action.
- Day-count or pro-rata interest within a period (always full-period).
- Penalty or late fees.
- Converting an existing loan between types.
- APR or regulatory disclosures.
- Borrower-facing statements beyond the receipt text.

**Risks & Dependencies:**
- **A new engine on money-critical paths.** Must be pure Dart, deterministic and fully covered. A bug here misstates what borrowers owe.
- **Replay ordering.** Payments with the same paid-on date are ordered by recorded time, then id. Two devices offline can produce different interim splits until sync, which is expected and converges after sync.
- **Firestore rules:** new contract fields (kind, rate, style, fee, frequency config) and the immutable owner-action records need rules and tests. The deploy must come **before** the build, as in earlier sprints, and the cross-service Storage IAM fix is unaffected.
- **Performance:** a daily open-ended loan replays one period per day (≤ 366 a year). This is fine on-device, but the dashboard replays every active loan, so it must be benchmarked (target < 50 ms for 200 loans).
- **Stitch dependency:** the MCP is available, but designs must exist before UI tasks start.
- **Wording:** keep the Play positioning as bookkeeping only, with no "we lend" copy. The privacy policy is unaffected (no new data types).

**Open questions for the user (with recommendations):**
1. **Due date of a period's interest:** charge it **on the period's due date** (recommended; matches "each week he should pay ₹200"), or accrue it from disbursal to the first due date?
   - With a first due 3 days after disbursal, the first period is still a full period's interest.
   - **Recommendation:** full interest on each due date, the first included.
2. **Fixed principal + interest, how is the principal part entered?**
   - **Recommendation:** the owner types the principal per period (for example ₹1,000), and the app shows the number of periods and the last date.
   - The alternative is to type the number of periods and let the app divide.
3. **Paying more than the payoff:** refuse it (recommended), or record the excess as "excess / credit" as the app does today for upfront loans?
4. **Dashboard "Receivable" for interest loans:** principal plus interest due **to date** (recommended), or include the interest projected to the next due date?

**User answers (final, Gate 1 approved 2026-12-03):**
1. **Interest due date:** full interest on each due date, the first included. Accepted as recommended.
2. **Fixed style:** the owner enters the principal per period, and the app shows the period count and the last date. Accepted.
3. **Overpayment above payoff:** refused, with the payoff figure shown. Accepted.
4. **Receivable:** principal + interest due to date. Accepted.

---

## 2. Technical Design
> Filled by: Tech Lead

**Tech Stack Detected:**
This is a greenfield repo: no `pubspec.yaml`, `lib/` or source files exist (verified by glob). Only `docs/kani/**` and the new root `CLAUDE.md` exist. Toolchain on the machine: Flutter 3.41.9 / Dart 3.11.5, Node 24.15, Firebase CLI 15.37. The FlutterFire CLI is **not installed** (`dart pub global activate flutterfire_cli` is part of Task 1).

Chosen stack. Versions are pinned to the latest stable when Task 2 runs; caret ranges go in `pubspec.yaml`.

| Concern | Package |
|---|---|
| Firebase | `firebase_core`, `firebase_auth`, `cloud_firestore` |
| Google login | `google_sign_in` (v7 API: `GoogleSignIn.instance.initialize()` / `authenticate()`) |
| State / DI | `flutter_riverpod`, `riverpod_annotation`, `riverpod_generator` |
| Routing | `go_router` |
| Models | `freezed`, `freezed_annotation`, `json_serializable`, `build_runner` |
| Secure MPIN | `flutter_secure_storage` (Android Keystore-backed) |
| Biometric | `local_auth` |
| Notifications | `flutter_local_notifications`, `timezone`, `flutter_timezone` |
| Contact / share | `url_launcher`, `share_plus` |
| Charts | `fl_chart` |
| Formatting | `intl` (en_IN) + custom Indian grouping |
| IDs | `uuid` |
| Connectivity | `connectivity_plus` |
| App info | `package_info_plus` |
| Install-referrer code | `android_play_install_referrer` |
| Splash / icon | `flutter_native_splash`, `flutter_launcher_icons` |
| Fonts | Plus Jakarta Sans + Inter bundled under `assets/fonts/` (OFL) |
| Tests | `flutter_test`, `mocktail`, `fake_cloud_firestore`, `integration_test`; rules: Node `@firebase/rules-unit-testing` + `vitest` in `firebase/` |

**Architecture Decision:**

*1. Shape.* A feature-first Flutter app with three layers per feature (`data/` → `application/` → `presentation/`). A **pure-Dart `lib/domain/`** owns every ledger rule, so the highest-risk logic is testable without Flutter or Firebase. Full rules are in the root `CLAUDE.md`.

```
lib/
├─ main.dart                      # runZonedGuarded → bootstrap()
├─ bootstrap.dart                 # Firebase.initializeApp, Firestore persistence (unlimited), tz init, ProviderScope
├─ app.dart                       # MaterialApp.router, AppTheme.light, en_IN locale
├─ firebase_options.dart          # generated by flutterfire
├─ core/
│  ├─ theme/        app_theme.dart (AppColors, AppSpacing, AppRadii, AppTextStyles, AppTheme), app_breakpoints.dart
│  ├─ money/        money.dart (int paise value type), inr_format.dart (₹1,00,000 / ₹1.5L short)
│  ├─ time/         ist_clock.dart (Clock interface, IstClock, civil-date helpers 'yyyy-MM-dd')
│  ├─ routing/      app_router.dart (guards: signedIn → hasMpin → unlocked → hasActiveCompany), routes.dart
│  ├─ firebase/     firestore_paths.dart, converters.dart (withConverter helpers), batch_writer.dart
│  ├─ sync/         sync_status_provider.dart (hasPendingWrites + connectivity → Synced / N pending / Offline)
│  ├─ errors/       app_failure.dart (sealed: offlineRequired, permissionDenied, validation, notFound, unknown)
│  └─ widgets/      app_card, status_pill, money_text, kpi_tile, segmented_toggle, currency_field, pin_pad,
│                   section_header, empty_state, adaptive_scaffold, list_detail_layout, offline_banner
├─ domain/                        # NO flutter/firebase imports (enforced by a test that greps imports)
│  ├─ models/       company, member, invite, borrower, contract, installment, ledger_transaction, user_settings,
│  │                enums (Role, Frequency, UpfrontMode, ContractStatus, TxType, PaymentMode)
│  └─ ledger/       schedule_generator.dart, contract_projection.dart, rollover_calculator.dart,
│                   portfolio_metrics.dart (dashboard KPIs + chart series), validators.dart
└─ features/
   ├─ splash/       presentation/splash_screen.dart
   ├─ auth/         data/auth_repository.dart, data/mpin_store.dart · application/session_controller.dart,
   │                lock_controller.dart · presentation/mpin_screen, set_mpin_screen
   ├─ onboarding/   register_company_screen, join_with_code_screen · data/company_repository, invite_repository
   ├─ company/      application/active_company_provider, current_role_provider · presentation/company_switcher_sheet,
   │                members_screen
   ├─ dashboard/    presentation/dashboard_screen, widgets/kpi_grid, collections_chart, receivable_breakdown, due_today_list
   ├─ calendar/     presentation/calendar_screen (month grid + day list)
   ├─ borrowers/    data/borrower_repository · presentation/borrowers_screen (list/detail), borrower_form
   ├─ contracts/    data/contract_repository · application/create_contract_controller, reschedule_controller ·
   │                presentation/create_contract_screen, contract_detail_screen, reschedule_sheet
   ├─ payments/     data/payment_repository · application/record_payment_controller · presentation/record_payment_sheet
   ├─ rollover/     application/rollover_controller · presentation/rollover_screen
   ├─ overdue/      presentation/overdue_tracker_screen
   ├─ settings/     presentation/settings_screen, notification_settings, delete_account_flow
   └─ notifications/ application/collection_notification_scheduler.dart
firebase/                          # firebase.json, firestore.rules, firestore.indexes.json, rules tests (package.json)
assets/fonts, assets/brand (logo glyph svg/png for icon + splash)
test/ (mirrors lib/), integration_test/
```

*2. Offline-first data flow.*
- **On company activation**, the app attaches snapshot listeners, all scoped to `companies/{cid}/`:
  - `contracts` where `status == 'active'`;
  - `installments` where `contractActive == true`;
  - `transactions` where `contractActive == true`;
  - `borrowers` (all, not archived);
  - `members`.
  
  Firestore persistence serves these offline.
- **On top of the snapshots:**
  - `domain/ledger` builds a `ContractProjection` per active contract;
  - `portfolio_metrics` folds the projections into the dashboard KPIs, chart series, calendar day buckets and the overdue list.
- **Recalculation triggers:** Riverpod recomputes on any snapshot change, and on a `dayTickerProvider` that fires at IST midnight and on app resume.
- **Closed contracts and their history** load on demand, per borrower or contract.
- **Firestore aggregation queries are not used**, because they don't work offline. The scaling ceiling of this approach is noted under Performance.

*3. Ledger engine: `contract_projection.dart`* (deterministic: inputs contract, installments, transactions, today).
1. **Effective schedule.** Start from base installments, sorted by `(dueDate, seq)`.
   - For each reschedule, subtract `rescheduledOutPaise` from the source and include the `rescheduled` target rows at their chosen dates.
2. **Paid pool.** P = Σ payment + Σ rolloverSettlement − Σ reversal, for this contract.
3. **FIFO allocation.** Allocate P across the effective schedule in order, regardless of date. This makes advance payments work naturally.
   - Each row gets `paid` and a status: `paid` | `partial` | `due` (dueDate == today) | `overdue` (dueDate < today and paid < due) | `upcoming` (≤ 7 days) | `planned`.
   - `daysOverdue` = today − dueDate.
4. **Shortfall.** S = Σ (due − paid) over rows with dueDate < today.
5. **Auto-extension.** If S > 0, the engine appends ⌈S / installmentPaise⌉ virtual rows after the last effective due date, stepping by frequency and preferred weekday/month-day (day 29–31 clamps to month end).
   - Every row except the last is installmentPaise; the last takes the remainder.
   - Each row has `isExtension = true` and a `sourceLabel` ("missed on 15 Oct (Inst. 5)" / "partial on 08 Oct (Inst. 4)"), attributed FIFO to the shortfall rows.
   - They are never stored. When a late payment reduces S, they shrink or disappear.
6. **Totals.**
   - paid = P; outstanding = max(sanctioned − P, 0).
   - excess = max(P − sanctioned, 0). This flags "Excess collected" for double collection on two offline devices, or a late payment that lands on an already rolled-over contract.
   - overdueAmount = S; maxDaysOverdue.
   - nextDue = first row that isn't fully paid.
   - maturityDate = last row's date (extensions included); cyclesTotal = row count.
   - clearedPct = P / sanctioned.

*`schedule_generator.dart`:*
- **Count:** n = ⌈sanctioned / installment⌉, and the last installment absorbs the remainder.
- **Dates:**
  - Daily: firstDue + i days. Sundays are not skipped; holidays are out of scope.
  - Weekly: the preferred weekday, stepping 7 days.
  - Monthly: the preferred month-day, clamped.
- **Validation:** n ≤ 366, which keeps any batch under Firestore's 500-op limit.

*`rollover_calculator.dart`:* netCash = newSanctioned − newUpfront − oldOutstanding. The result must be ≥ 0, otherwise validation fails and the UI explains why.

*4. Write paths.* Each is one atomic **WriteBatch** with client-generated uuid IDs, so it queues offline.

| Use-case | Role | Batch contents |
|---|---|---|
| Register company (online first-run, offline-tolerant) | any signed-in | `companies/{cid}` + `members/{uid}` (owner) + `users/{uid}/memberships/{cid}` + `user_settings/{uid}` (activeCompanyId) |
| Create borrower | owner | `borrowers/{bid}` |
| Create contract | owner | `contracts/{ctid}` (status active, totalPaidPaise 0, loanNo from `companies.nextLoanNo` + `increment(1)`) + N `installments` + `transactions` disbursement (netDisbursed) + company `nextLoanNo` increment |
| Record payment | owner, collector | `transactions` payment + contract `{totalPaidPaise: increment(amt), lastPaymentOn, updatedAt}`, plus `{status:'closed', closedAt}` and installments/transactions `contractActive:false` when the projection's outstanding reaches 0 |
| Reverse payment | owner | `transactions` reversal (refs original) + contract `totalPaidPaise: increment(−amt)` (+ reopen if it was closed) |
| Reschedule (manual) | owner, collector | source installment `{rescheduledOutPaise: increment(x), rescheduledToIds: arrayUnion(id)}` + new installment `{kind:'rescheduled', rescheduledFromId, dueDate, amountDuePaise:x}` + `transactions` reschedule (amount 0, audit only) |
| Rollover | owner | old contract `{status:'rolledOver', rolledOverToContractId, closedAt, totalPaidPaise: increment(outstanding)}` + `transactions` rolloverSettlement on old + new `contracts` (rolledOverFromContractId) + new `installments` + new disbursement tx (netCash) + old rows `contractActive:false` |
| Create invite | owner | `invites/{code}` (6 chars from `23456789ABCDEFGHJKMNPQRSTUVWXYZ`, collision-checked online via `get`) |
| Accept invite (**online only**) | invitee | `runTransaction`: read invite (pending, not expired) → create `members/{uid}` + `users/{uid}/memberships/{cid}` + invite `{status:'accepted', acceptedBy, acceptedAt}` |
| Change role / remove member | owner | member doc update/delete + company `ownerUids` arrayUnion/arrayRemove + delete `users/{x}/memberships/{cid}` |
| Delete account (online) | self | for each membership: block if sole owner, else delete own member doc + membership; delete `user_settings/{uid}`, `users/{uid}`; clear secure storage; `currentUser.delete()` (re-auth with Google first) |

**Known offline concurrency cases.** All are resolved by the projection; the owner sees a flag, and nothing is lost.
- Two collectors record the same installment offline. Both payments survive, and the excess shows as "Excess collected ₹X".
- A payment arrives after a rollover. It lands on the `rolledOver` contract, shows as excess there, and the owner reverses it and re-records it on the successor.
- Two owners create contracts offline at the same time. They may share a `loanNo`. Identity is the doc ID; the UI shows `#22` and appends `·b` if it detects a duplicate number.

*5. Auth and lock.* The app moves through these states: Splash → `authStateChanges`.
- **Signed out:** Google sign-in screen.
- **Signed in, no MPIN on this device:** Set MPIN.
- **Locked:** MPIN pad, with biometric if enabled.
- **No membership:** Register company or join with code.
- **Otherwise:** the shell.

MPIN storage and lockout:
- The MPIN is stored as `sha256(salt + pin + uid)` with a random salt, in `flutter_secure_storage` (`encryptedSharedPreferences: true`). It never goes to Firestore.
- 5 wrong attempts wipes it and forces Google re-auth. "Forgot MPIN" works the same way.
- Auto-lock triggers after N minutes in the background (default 1).

*6. Notifications.* `collection_notification_scheduler` subscribes to the portfolio projection and the user's `user_settings.notifications`. It cancels all and re-schedules only the next 14 days:
- the daily digest at the chosen time;
- per-installment reminders (opt-in);
- the overdue nudge.

It runs on app start, on snapshot changes (debounced 2 s), on company switch and on settings change. It uses `AndroidScheduleMode.inexactAllowWhileIdle` (no exact-alarm permission). Boot persistence comes from the plugin's boot receiver. Payload routes are `/dashboard?tab=today`, `/contracts/{id}/pay` and `/overdue`.

*7. Responsive.*
- `AdaptiveScaffold` picks `NavigationBar` (compact) or `NavigationRail` (medium/expanded).
- `ListDetailLayout(list, detail)` shows a single pane on compact (pushing the detail route) and a 40/60 split on expanded.
- `showAdaptiveSheet()` gives a bottom sheet on compact and a dialog (max 560) on expanded.

**Component Breakdown:**

| Component | Responsibility | Owner (skill) | Depends On |
|-----------|---------------|-------|------------|
| Firebase project & app config | Create `microfinance-loan-mgr`, enable Google Auth, Firestore (asia-south1), register Android app + SHA-1/256, FlutterFire config | `kani-orchestrator:role-ui-team` | none |
| Firestore rules & indexes | `firestore.rules`, `firestore.indexes.json`, emulator rules tests per collection × role | `kani-orchestrator:role-database-admin` | Data models |
| Core foundation | theme tokens, breakpoints, Money/INR formatter, IST clock, Firestore paths/converters, shared widgets, adaptive layouts | `kani-orchestrator:role-ui-team` | none |
| Domain models | freezed models + JSON converters for all collections | `kani-orchestrator:role-ui-team` | Core foundation |
| Ledger engine | schedule generator, contract projection (FIFO/overdue/extension/reschedule/excess), rollover calculator, portfolio metrics | `kani-orchestrator:role-ui-team` | Domain models |
| Auth & lock | Google sign-in, splash/bootstrap, MPIN set/verify/lockout, biometric, auto-lock, router guards | `kani-orchestrator:role-ui-team` | Core foundation, Firebase config |
| Companies & members | register company, join with code, switcher, members & invites (WhatsApp/SMS), role mgmt, removal handling | `kani-orchestrator:role-ui-team` | Auth & lock, Firestore rules |
| Borrowers | list/search/filters, profile aggregates, create/edit | `kani-orchestrator:role-ui-team` | Ledger engine |
| Contracts | create contract, detail timeline (extension rows), manual reschedule | `kani-orchestrator:role-ui-team` | Ledger engine, Borrowers |
| Payments & rollover | record payment sheet (+receipt share), reversal, rollover screen | `kani-orchestrator:role-ui-team` | Contracts |
| Dashboard, calendar, overdue | KPIs, fl_chart charts, due-today, month calendar, overdue tracker, contact launch | `kani-orchestrator:role-ui-team` | Ledger engine, Payments |
| Settings & notifications | settings screen, notification prefs, delete account, sign out, sync status, local notification scheduler | `kani-orchestrator:role-ui-team` | Dashboard |
| Release | launcher icon, native splash, signing, release SHA, `.aab`, Play checklist doc | `kani-orchestrator:role-ui-team` | all |

**API Contracts (if applicable):**
There is no REST API. The client talks to Firestore directly, protected by the security rules below. Repository interfaces (Dart) are the internal contract:

```dart
abstract interface class PaymentRepository {
  /// One WriteBatch; resolves when committed locally (not when synced).
  Future<void> recordPayment(RecordPaymentCommand cmd); // {companyId, contractId, amountPaise>0, paidOn 'yyyy-MM-dd', mode, reference?, note?}
  Future<void> reversePayment({required String companyId, required String transactionId, required String reason}); // owner
}
abstract interface class ContractRepository {
  Stream<List<Contract>> watchActive(String companyId);
  Future<String> createContract(CreateContractCommand cmd);   // returns contractId; validated by domain/ledger/validators.dart
  Future<String> rollover(RolloverCommand cmd);               // returns new contractId
  Future<void> reschedule(RescheduleCommand cmd);             // {installmentId, amountPaise, newDueDate}
}
abstract interface class InviteRepository {
  Future<Invite> create({required String companyId, required String name, required String phoneE164, required Role role}); // online
  Future<InvitePreview> lookup(String code);                  // online; throws AppFailure.offlineRequired / notFound / expired
  Future<void> accept(String code);                           // online transaction
  Future<void> revoke(String code);
}
```

**Data Models (if applicable):**
Conventions:
- Money is `int` paise.
- Civil dates are `string 'yyyy-MM-dd'` (IST).
- Timestamps are Firestore `Timestamp`.
- Every doc has `schemaVersion: int` (1), plus `createdAt`/`createdBy`, or `recordedAt`/`recordedBy`/`recordedByName`/`clientRecordedAt`/`deviceId` on ledger docs.

Collection: `users/{uid}`
- displayName: string · email: string · photoUrl: string? · phoneE164: string? · createdAt: Timestamp

Collection: `users/{uid}/memberships/{companyId}` (lets a user list their companies without collection-group queries)
- companyId: string · companyName: string · role: 'owner'|'collector' · joinedAt: Timestamp

Collection: `user_settings/{uid}`
- activeCompanyId: string?
- notifications: map `{ digestEnabled: bool (true), digestTime: 'HH:mm' ('08:00'), perInstallmentEnabled: bool (false), overdueNudgeEnabled: bool (true) }`
- autoLockMinutes: int (1) · updatedAt: Timestamp
- *(MPIN hash, salt, biometric flag and lockout counter are **device-local** in secure storage, never in Firestore.)*

Collection: `companies/{companyId}`
- name: string (2–80) · nameLower: string · city: string? · phoneE164: string?
- ownerUids: array<string> — used by rules for owner checks and the last-owner guard
- nextLoanNo: int — display counter, `increment(1)` per contract
- createdBy: string · createdAt: Timestamp

Collection: `companies/{cid}/members/{uid}`
- uid: string · role: 'owner'|'collector' · displayName: string · phoneE164: string? · status: 'active' · inviteCode: string? · invitedBy: string? · joinedAt: Timestamp

Collection: `invites/{code}` (top-level so an invitee who isn't a member yet can `get` it by exact code; `list` is denied)
- companyId: string · companyName: string · companyCity: string? · role: 'owner'|'collector'
- inviteeName: string · inviteePhoneE164: string
- createdBy: string · createdByName: string · createdAt: Timestamp · expiresAt: Timestamp (+7 d)
- status: 'pending'|'accepted'|'revoked' · acceptedBy: string? · acceptedAt: Timestamp?

Collection: `companies/{cid}/borrowers/{borrowerId}`
- name: string · nameLower: string · phoneE164: string · locality: string? · notes: string?
- archived: bool · createdBy: string · createdAt: Timestamp · updatedAt: Timestamp
- *(Exposure, lifetime lent and collected are derived from contracts and projections, not stored.)*

Collection: `companies/{cid}/contracts/{contractId}`
- **Identity:** borrowerId: string · borrowerName: string (denormalized) · borrowerPhoneE164: string · loanNo: int · purpose: string?
- **Lifecycle:** status: 'active'|'closed'|'rolledOver'|'cancelled'
- **Amounts:**
  - sanctionedPaise: int — repayable principal
  - upfrontMode: 'flat'|'percent' · upfrontInput: int (paise if flat, basis points if percent, e.g. 700 = 7.00%)
  - upfrontPaise: int — the amount actually deducted
  - netDisbursedPaise: int — sanctioned − upfront (for a rollover, the cash actually handed over = sanctioned − upfront − settledOldOutstanding)
- **Schedule terms:**
  - frequency: 'daily'|'weekly'|'monthly' · preferredWeekday: int? (1=Mon…7) · preferredMonthDay: int? (1–31)
  - installmentPaise: int · baseInstallmentCount: int
  - firstDueDate: string · disbursedOn: string
- **Optional details:** guarantor: string? · notes: string?
- **Running total:** totalPaidPaise: int — only ever `increment()`; a cache for lists, while the projection is the source of truth
- **Lifecycle dates:** lastPaymentOn: string? · closedAt: Timestamp?
- **Rollover links:** rolledOverFromContractId: string? · rolledOverToContractId: string? · rolloverSettledPaise: int?
- **Audit:** createdBy · createdAt · updatedAt

Collection: `companies/{cid}/installments/{installmentId}` (company-level, so the calendar and overdue views query across contracts)
- contractId · borrowerId · borrowerName · loanNo · contractActive: bool
- seq: int (1..n; rescheduled rows get the next seq)
- kind: 'base'|'rescheduled' · dueDate: string · amountDuePaise: int
- rescheduledOutPaise: int (0) · rescheduledToIds: array<string> · rescheduledFromId: string?
- createdBy · createdAt
- *(No stored paid/status. They are derived. Auto-extension rows are never stored.)*

Collection: `companies/{cid}/transactions/{txId}` (**append-only, immutable**)
- contractId · borrowerId · borrowerName · loanNo · contractActive: bool
- type: 'disbursement'|'payment'|'rolloverSettlement'|'reversal'|'reschedule'|'waiver' (waiver added 2026-11-23: owner only, amount > 0, note required; counts toward the paid pool P for allocation and closing, but is NOT cash: it is excluded from collected/chart/receipts. Contract gets `totalWaivedPaise: increment(W)` alongside it. A reversal of a waiver decrements `totalWaivedPaise` and reopens the loan)
- amountPaise: int (≥ 0; 0 only for reschedule audit) · paidOn: string
- mode: 'upi'|'cash'|'bank'? · reference: string? · note: string?
- reversesTxId: string? · relatedContractId: string? (rollover counterpart) · rescheduleInfo: map?
- recordedBy · recordedByName · recordedAt (serverTimestamp) · clientRecordedAt · deviceId

Indexes (`firestore.indexes.json`):
- installments (contractActive ASC, dueDate ASC)
- installments (contractId ASC, dueDate ASC)
- transactions (contractActive ASC, paidOn DESC)
- transactions (contractId ASC, paidOn DESC)
- transactions (borrowerId ASC, paidOn DESC)
- contracts (status ASC, borrowerId ASC)
- contracts (borrowerId ASC, createdAt DESC)
- borrowers (archived ASC, nameLower ASC)

Security rules outline (`firestore.rules`):
```
function signedIn() { return request.auth != null; }
function member(cid) { return signedIn() && exists(/databases/$(db)/documents/companies/$(cid)/members/$(request.auth.uid)); }
function owner(cid)  { return signedIn() && request.auth.uid in get(/databases/$(db)/documents/companies/$(cid)).data.ownerUids; }
function stampedBy() { return request.resource.data.recordedBy == request.auth.uid
                         && request.resource.data.recordedAt == request.time; }
users/{uid}, user_settings/{uid}: read,write if request.auth.uid == uid
users/{uid}/memberships/{cid}: read if self; create if self && getAfter(members/uid) exists; delete if self || owner(cid)
companies/{cid}: read if member; create if createdBy == uid && ownerUids == [uid] && getAfter(members/uid).role == 'owner';
                 update if owner (nextLoanNo may be incremented by owner only); delete: false
  members/{uid}: read if member; create if owner(cid) || (self && invite path validated via getAfter(invites/code) accepted by self, role matches);
                 update/delete if owner(cid) && !(last owner); delete if self && not last owner
  borrowers/*: read if member; create/update if owner; delete: false
  contracts/*: read if member; create if owner && valid amounts (ints, sanctioned>0, 0<=upfront<sanctioned, net==sanctioned-upfront or rollover);
               update if owner; or collector && diff().affectedKeys().hasOnly(['totalPaidPaise','lastPaymentOn','updatedAt','status','closedAt'])
                                  && status in ['active','closed']; delete: false
  installments/*: read if member; create if owner || (member && kind == 'rescheduled');
                  update if member && affectedKeys hasOnly(['rescheduledOutPaise','rescheduledToIds','contractActive']); delete: false
  transactions/*: read if member; create if member && stampedBy() && amountPaise is int && amountPaise >= 0
                  && (type in ['payment','reschedule'] || owner(cid)); update: only contractActive by member; delete: false
invites/{code}: get if signedIn; list if signedIn && owner(resource.data.companyId) [query must filter companyId == cid; added Sprint 4]; create if owner(companyId) && status=='pending';
                update if owner(companyId) (revoke) || (signedIn && pending && expiresAt > request.time && acceptedBy == uid && status=='accepted')
```

**Non-Functional Requirements:**
- **Security.**
  - Rules enforce tenant isolation and roles as above. Emulator rules tests cover every collection × {owner, collector, other-company member, signed-out} × {read, create, update, delete}.
  - Invite codes are 6 characters from a 31-character alphabet, single use, 7-day expiry, and `get` only (no list).
  - The MPIN is salted, hashed and device-only, with a 5-attempt lockout. The app sets `FLAG_SECURE` on screens showing balances, which blocks screenshots and recents thumbnails.
  - Inputs are validated in `domain/ledger/validators.dart` and again in the rules.
  - Accepted risk: a tampered APK can write arithmetically wrong but schema-valid ledger docs.
- **Error handling.**
  - Repositories map exceptions to `AppFailure`: `permission-denied` → "You don't have access to this company"; `unavailable` on online-only flows → `offlineRequired`.
  - Batches resolve locally, so the UI confirms with a "Saved · will sync" snackbar.
  - The sync status chip shows Synced / N pending / Offline.
  - A removed member is detected when their member doc is missing; the app switches company, calls `clearPersistence()` after `terminate()` on the next cold start, and explains why.
  - Validation errors show inline under the field.
- **Performance.**
  - Target scale per company is ≤ 1,000 active contracts, ≤ 40k open installments and ≤ 100k transactions in the 12-month chart window.
  - Projections are memoized per contract (recomputed only for contracts whose docs changed), and portfolio folding stays under 50 ms on a mid-range phone for 1,000 contracts, verified by a domain benchmark test.
  - Lists use `ListView.builder`.
  - Beyond the target scale, the next step is materialized summaries via Cloud Functions on the Blaze plan. Out of scope.
- **Correction to Section 0:** dashboard totals are computed client-side from the cached snapshot, **not** with Firestore `sum()`/`count()` aggregation queries, because those don't work offline.

**Assignable Tasks:**

| # | Task Name | Owner (skill) | Depends On |
|---|-----------|-------|------------|
| 1 | Provision Firebase: create project `microfinance-loan-mgr`, enable Google sign-in provider, create Firestore (asia-south1, production mode), register Android app `com.nordicledger.app`, add debug SHA-1/SHA-256, install FlutterFire CLI and run `flutterfire configure`; write `firebase/firebase.json` | `kani-orchestrator:role-ui-team` | none |
| 2 | Scaffold Flutter app (`flutter create --org com.nordicledger --platforms android`), add dependencies, analysis_options, bundled fonts, folder skeleton per CLAUDE.md, `bootstrap.dart` with persistence + timezone init, domain-purity import test | `kani-orchestrator:role-ui-team` | Task 1 |
| 3 | Core foundation: `app_theme.dart` tokens + ThemeData, `app_breakpoints.dart`, `Money` + `inr_format.dart` (full + short), `ist_clock.dart`, Firestore paths/converters, shared widgets (AppCard, StatusPill, MoneyText, KpiTile, SegmentedToggle, CurrencyField, PinPad, AdaptiveScaffold, ListDetailLayout, showAdaptiveSheet, OfflineBanner) with golden/widget tests | `kani-orchestrator:role-ui-team` | Task 2 |
| 4 | Domain models (freezed + JSON) for all collections and enums; converters round-trip tests | `kani-orchestrator:role-ui-team` | Task 3 |
| 5 | Ledger engine: `schedule_generator`, `validators`, `contract_projection` (effective schedule, FIFO, statuses, daysOverdue, auto-extension w/ source labels, reschedule handling, excess), `rollover_calculator`, `portfolio_metrics` (4 KPIs, today's due, 8W/6M/12M chart series, receivable breakdown, calendar buckets, overdue list); exhaustive unit tests + benchmark | `kani-orchestrator:role-ui-team` | Task 4 |
| 6 | Firestore security rules + indexes + Node emulator rules test suite (collection × role matrix, invite accept path, last-owner guard, immutability of transactions) | `kani-orchestrator:role-database-admin` | Task 4 |
| 7 | Auth & lock: Google sign-in (v7 API), splash route, set/verify MPIN (salted hash, secure storage, 5-try lockout), biometric unlock, auto-lock on background, go_router guards, MPIN screen per Stitch | `kani-orchestrator:role-ui-team` | Tasks 3, 1 |
| 8 | Companies & onboarding: register company batch, join-with-code (lookup preview + transactional accept, Play install-referrer prefill), memberships list, active company persistence, company switcher sheet, `currentRoleProvider`, removed-member handling | `kani-orchestrator:role-ui-team` | Tasks 5, 6, 7 |
| 9 | Members & invites screen: create invite + WhatsApp/SMS/share/copy message, pending invites resend/revoke, member list change-role/remove with last-owner guard | `kani-orchestrator:role-ui-team` | Task 8 |
| 10 | Borrowers: repository, list/search/filters, borrower form (owner), profile with derived aggregates, Active/Ledger/Closed tabs, recent receipts; tablet list-detail | `kani-orchestrator:role-ui-team` | Task 8 |
| 11 | Contracts: create-contract screen (live net/effective %, frequency/day pickers, schedule preview) + batch; contract detail timeline (paid/partial/overdue/upcoming/extension rows, filters); manual reschedule sheet + batch | `kani-orchestrator:role-ui-team` | Task 10 |
| 12 | Payments & rollover: record-payment adaptive sheet (Full/Partial/Advance, date, mode, reference, note) + batch + auto-close; receipt share via WhatsApp/SMS; owner reversal; rollover screen + batch; excess flag UI | `kani-orchestrator:role-ui-team` | Task 11 |
| 13 | Dashboard: 2×2 / 4-up KPI grid, collections chart (fl_chart, tooltip, 8W/6M/12M), receivable breakdown rows, today's due card + Due Today list with filters; tablet 8/4 layout | `kani-orchestrator:role-ui-team` | Task 12 |
| 14 | Calendar (month grid with status dots + legend totals, day list, Month/List toggle; tablet split) and Overdue tracker (totals, Critical/Recent filters, Call/WhatsApp/Record; tablet split) | `kani-orchestrator:role-ui-team` | Task 12 |
| 15 | Settings: profile, sync status, company group, notification prefs, security (change MPIN, biometric, auto-lock), privacy/terms/version, sign out, delete-account flow; local notification scheduler (digest, per-installment, overdue nudge; 14-day window; deep-link payloads; Android 13 permission) | `kani-orchestrator:role-ui-team` | Tasks 13, 14 |
| 16 | Responsive pass + widget tests at compact/expanded for all shell screens; text-scale 1.3× check | `kani-orchestrator:role-ui-team` | Task 15 |
| 17 | Release & Play readiness: launcher icon + native splash from brand mark, release signing via key.properties, release SHA in Firebase, targetSdk per Play requirement, `flutter build appbundle`, `docs/play-publishing-checklist.md` (bookkeeping positioning, Data Safety answers, account-deletion web URL, internal-testing upload) | `kani-orchestrator:role-ui-team` | Task 16 |

### Addendum 2026-11-24: Onboard an existing loan (Technical Design)
> Filled by: Tech Lead. Requirements: Section 1, "Addendum 2026-11-24: Onboard an existing loan".

**Assumed answers to the open questions** (the design is built on these; changing them changes the noted tasks):
- Q1: the opening total is **spread** across covered due dates (Task 18 `spreadOpeningTotal`).
- Q2: **block** a fully repaid onboarding, so total collected < sanctioned (Tasks 18, 19).
- Q3: **3 years** back (`maxOnboardBackdateDays = 1096`).
- Q4: no cancel.
- Q5: an upfront of ₹0 is allowed. Existing validation already permits it.

If the user picks Q1 = A, `spreadOpeningTotal` is replaced by a single payment dated `onboardedOn`. Nothing else changes.

**Tech Stack Detected:** unchanged (Flutter 3.41 / Dart 3.11, Riverpod code-gen, go_router, freezed, cloud_firestore with offline persistence, Node rules tests with `@firebase/rules-unit-testing` + vitest). No new packages.

**Architecture Decision:**

*1. The core idea: an onboarded loan is an ordinary contract plus ordinary past `payment` transactions, written by the owner in one logical write.* Nothing downstream needs a special case:
- `contract_projection.dart` already FIFO-allocates every payment regardless of date. It marks rows `dueDate < today` and short as `overdue` with `daysOverdue`, and appends auto-extension rows rolled forward to today or later (`_extensionRows`). This holds even when the whole base schedule is in the past.
- `schedule_generator.dart` accepts any `firstDueDate`; past dates are fine.
- `portfolio_metrics.dart`:
  - Net disbursed = Σ `contract.netDisbursed`. This is a lifetime figure, not windowed, so the disbursement's date has no effect on it.
  - Collected, received-today, collected-this-month and the chart all key off `tx.paidOn` of cash transactions, so past payments land on their own dates automatically.
  - The active-transactions listener (`contractActive == true`) has no date filter, so **every** past payment of an active onboarded loan is loaded and counted in Total collected. The chart and calendar show only the 12-month window (`chartWindowStart`), which is expected and documented.
- `computePortfolio`, `contract_projection`, `borrower_summary`, `overdue_tracker` and the calendar need **no formula change**. Task 22 adds regression tests that prove it.

*2. Where backdating is blocked today:* the UI only (see the Section 1 addendum). `LoanTermsController.draft()` hard-codes `disbursedOn: today`, the first-due `DateField` has `first: today`, and the pay sheet allows 30 days back. Validators and rules have no date window. The New loan and Rollover screens **keep** their current limits. Onboarding gets its own controller fields and limits, so no existing flow loosens.

*3. Marking.*
- Contract:
  - `origin: 'standard' | 'onboarded'` (missing means `standard`, via `@Default` + `unknownEnumValue`). `new` is a reserved word in Dart, so the value is `standard`.
  - `onboardedOn: 'yyyy-MM-dd'` (IST today at save).
  - `previousRef: string?` (≤ 40 chars).
- Every transaction written by onboarding (disbursement, payments) and every reversal of one carries `origin: 'onboarding'` (missing means `live`). Opening-total rows also carry `openingBalance: true`.
- Onboarding payments **must carry a `mode`**. `_cashDelta` in `portfolio_metrics.dart:879` treats a reversal with an unknown original and no mode as a waiver reversal (not cash), so a mode-less onboarding payment reversed outside the window would be miscounted. The opening total therefore takes the mode chosen on the form (default `cash`). Rules enforce this (see the rules delta).

*4. Dates and limits* (domain `onboarding.dart`, mirrored in rules with slack for the offline queue):

| Field | Device rule (UI picker + validator) | Rules |
|---|---|---|
| `disbursedOn` | today − 1096 days … today | ≥ request.time − 1275 days (3 y + 180 d slack for a long offline queue); ≤ IST tomorrow (1-day clock-skew tolerance); ≤ `onboardedOn` |
| `firstDueDate` | disbursedOn … disbursedOn + 366 | ≥ disbursedOn and ≤ disbursedOn + 366 d |
| `onboardedOn` | = IST today (not editable) | ≤ IST tomorrow |
| payment `paidOn` | disbursedOn … today | ≥ contract.disbursedOn, ≤ contract.onboardedOn, ≤ IST tomorrow |

*5. Disbursement.* The disbursement tx is dated on the **original `disbursedOn`**, with amount = sanctioned − upfront and `origin: 'onboarding'`. Its effect on Net disbursed is the full net cash, because that KPI is lifetime Σ contract.netDisbursed. No chart or cash figure uses disbursement transactions (`_cashDelta` returns 0), so a past date moves nothing else.

*6. Opening-total spread* (`spreadOpeningTotal`, pure):
- Walk the base schedule rows with `dueDate ≤ today` in `(dueDate, seq)` order. Give each row `min(remaining, amountDue)` as one payment dated on that `dueDate`, until the total is used.
- Any remainder (an advance beyond the dues up to today) is one more payment dated on `max(disbursedOn, last row dueDate ≤ today)`. If no row is due yet, it is dated on `disbursedOn`.
- Every row gets `openingBalance: true`, the chosen mode, and `note: 'Opening balance'`.
- Because FIFO allocation is date-agnostic, this produces exactly the same paid / partial / overdue projection as a single payment, but with truthful dated cash.

*7. Write path: chunk-balanced batches (offline, no transactions).* Each chunk is a `WriteBatch`, and **each chunk balances itself**: the Σ of the payment amounts in a chunk equals the `totalPaidPaise` increment applied in that same chunk.
- **Chunk 1 (always):**
  - the contract;
  - all N base installments (N ≤ 366);
  - the disbursement tx;
  - the company `nextLoanNo: increment(1)`;
  - the first k past payments.
  
  This is 3 + N + k ≤ 450 ops (`maxOpsPerBatch`). The contract is written with a raw-map `set` whose `totalPaidPaise` is `FieldValue.increment(Σk)`. On a new doc this resolves to Σk, so the aggregate is **initialised via increment**, as CLAUDE.md requires. All other fields come from `Contract.toJson()`. `lastPaymentOn` is the latest `paidOn` overall.
- **Chunks 2…m:** up to 449 payments + 1 contract `update {totalPaidPaise: increment(Σchunk), updatedAt}`.
- **Bounds:** at most 1,100 payments and 366 installments, so at most 4 batches. A typical weekly or monthly loan is 1 batch.
- **Commit:** all chunks are committed together, in order, exactly like `ChunkedBatch` (each lands in the offline cache immediately and queues in submission order). The call awaits the server ack with the existing `commitGrace` / `awaitServerAck`.
- **Failure model:** a later chunk can only be rejected if chunk 1 was, because its rules depend on `getAfter(contract)` with `origin == 'onboarded'`. If chunk 1 is rejected, the follow-up `update` fails (no doc) and the onboarding payments fail their rule, so nothing orphaned lands. Even a partial landing keeps the `totalPaidPaise` cache equal to Σ of the landed payments, because each chunk is balanced. The projection remains the source of truth either way.
- **IDs:** all IDs are client uuid v4, generated once when the plan is built. A queued batch retried by the SDK is idempotent. The screen guards against a double tap with `_busy`, as on create.
- **Fully paid:** blocked by the validator and the rules (`totalPaidPaise < sanctionedPaise` on create). That means no close path and no `contractActive` flips are needed.

*8. Reversal.*
- `PaymentRepository.reversePayment` keeps its current shape, with one change: when `original.origin == onboarding`, the reversal's `paidOn` is the **original's `paidOn`** instead of today, and it copies `origin: 'onboarding'`. History is then corrected in place, and Received today or this month do not go negative for a historic correction. Live reversals are unchanged (dated today).
- New `reverseOpeningBalance(ReverseOpeningCommand)` (owner, reason required) reverses every unreversed `openingBalance` tx of the contract. Each chunk holds ≤ 449 reversals plus `totalPaidPaise: increment(−Σchunk)`, and the chunks are balanced as in point 7.
- Double reversal is still blocked through `snapshot.reversedIds`.

*9. Preview equals the saved result.* `OnboardingDraft.preview(today)` builds the **same** `OnboardingPlan` in memory, using a deterministic placeholder id generator, and calls `projectContract(contract, installments, transactions, today)`. The preview tiles and timeline render that `ContractProjection`, the same object the contract detail renders after the save, so the two cannot disagree.

*10. UI and screens.*
- **Route:** `AppRoutes.onboardContractPath = '/contracts/onboard'` (`?borrowerId=`). It is declared **before** `'/contracts/:id'` in `app_router.dart`, like `newContractPath`. It is owner only: a collector gets `_leave('Only owners can onboard loans.')`, mirroring `CreateContractScreen`.
- **Entry points (owner only):**
  1. A `SegmentedToggle` "New loan · Existing loan" at the top of `CreateContractScreen`. "Existing loan" calls `pushReplacement` to the onboard route, carrying `borrowerId`. The onboard screen shows the same toggle with "Existing loan" selected.
  2. A secondary (white, 1px border) "Existing loan" button beside "+ New loan" on `borrower_profile_view.dart`. The dashboard and rail "New loan" entry points reach it through the toggle; no extra FAB.
- **Screen `OnboardContractScreen`** (`lib/features/contracts/presentation/screens/onboard_contract_screen.dart`). It reuses `BorrowerCard`, `LoanAmountFields`, `LoanSummaryCard`, `LoanScheduleFields` (with new `firstDueMin` / `firstDueMax` params; the defaults keep today's behaviour) and `DateField`. Sections follow the Stitch "4. Create New Loan Contract" pattern (label `Step n` + `headlineSm` title):
  1. Borrower.
  2. **Step 1 · Original loan:** sanctioned, upfront (helper "Enter what was deducted at disbursement; ₹0 if none") and the summary card.
  3. **Step 2 · Original dates & schedule:**
     - "Disbursed on" `DateField` (today−1096 … today);
     - frequency, collection day;
     - "First collection date" (disbursedOn … +366);
     - the maturity line.
  4. **Step 3 · Collected so far:**
     - A `SegmentedToggle` with **Opening total · Itemised payments**.
     - **Opening total:** a `CurrencyField` "Already collected" (₹ prefix PJS 600 textSecondary), a `PaymentModeSelector`, and a helper "Spread across N installments due up to today · ₹X advance".
     - **Itemised:** a header row with the running total `MoneyText` vs sanctioned; "+ Add payment" and "Fill from schedule"; and a `ListView.builder` of payment rows (date · mode · amount, tabular), with edit and delete.
     - **Editing a row** opens `PastPaymentSheet` (new) through `AdaptiveSheetPage` / `showAdaptiveSheet` (bottom sheet on compact, 560 dialog on expanded), with a DateField [disbursedOn, today], a CurrencyField, the mode selector and a reference.
     - **"Fill from schedule"** asks for an "up to" date and pre-fills one row per installment due up to it.
     - Switching modes keeps both inputs, but only the selected mode is saved.
  5. **Step 4 · As of today:**
     - three tiles in a `KpiTile` row: Collected (sage), Outstanding, Overdue (terracotta + warning icon + "N installments · highest D days late");
     - the existing `schedule_preview.dart`, extended to render `ProjectedRow`s with `StatusPill`s (Paid, Partially paid, Overdue · N days, Due today, Upcoming, Added with the dashed `DashedBorderCard`);
     - an info note on `primarySubtle`: "Unpaid past installments show as overdue and are added to the end of the schedule."
     
     Status colour is always paired with a label.
  6. **Optional:** previous reference no., guarantor, purpose chips, notes.
  
  - **Sticky footer:** an "Outstanding ₹X · N overdue" `labelLgTabular` line, a primary button **"Onboard loan"**, and "Works offline · syncs automatically".
  - **Layout:**
    - Compact and medium: a single column (`AppSizes.formMaxWidth`).
    - Expanded (`WindowSize.of(context)`, the breakpoint API already used by the create screen, with no raw MediaQuery maths): two columns inside the 1280 max. The form takes 7 of 12 columns, and the "As of today" preview takes 5, sticky at the top-right. On compact the preview stays inline as Step 4.
    - Touch targets ≥ 48dp. Must survive 1.3× text scale.
  - No new tokens are expected. Any that turn out to be needed go into `app_theme.dart`.
- **Stitch:** no onboarding mock exists. The screen is composed from screen 4 (form) and screen 7 (timeline). A Stitch mock is optional and not blocking.
- **After save:**
  - `contract_detail_screen.dart` / `contract_header_card.dart` show a pill "Onboarded {dd MMM yyyy}" (`primarySubtle` + `textSecondary`, history icon) and "Ref {previousRef}".
  - `payment_ledger_list.dart` and the borrower Recent receipts label rows "Opening balance" or "Recorded at onboarding". `receipt_share_panel` is not offered for `origin == onboarding`.
  - An owner-only "Reverse opening balance" overflow action appears on the contract detail when unreversed opening rows exist. It uses the reverse dialog pattern, with the reason required.

*11. Impact check: dashboard, calendar, notifications.*
- **Due vs collected:** chart "due" buckets include the onboarded loan's past installments by `dueDate`, and the spread or itemised payments fill "collected" on their dates, so past collection rates stay realistic.
- **Older history:** rows older than `chartWindowStart` are outside the chart and calendar navigation but count in Total collected. The active listener is unwindowed.
- **History window:** `historyTransactionsProvider` (inactive contracts, `paidOn ≥ since`) is unaffected, because an onboarded loan is active.
- **Overdue:** the Overdue tracker and Total overdue pick up past shortfall immediately. The notification scheduler's overdue nudge includes it on the next run; past rows are never scheduled as reminders.
- **Performance:** a 3-year daily onboarding adds ≤ 1,100 transactions to the active listener. That is within the 100k target. `ProjectionMemo` keeps the cost at one recompute per change.

**Component Breakdown:**

| Component | Responsibility | Owner (skill) | Depends On |
|-----------|---------------|-------|------------|
| Domain: onboarding | model deltas, `onboarding.dart` validators / spread / fill-from-schedule, field names | `kani-orchestrator:role-ui-team` | none |
| Rules: onboarding | contract-create onboarded branch, date helpers, immutability, onboarding-tx owner rule, rules tests | `kani-orchestrator:role-database-admin` | Domain: onboarding (field names) |
| Data: onboarding write | `OnboardContractCommand`, `planOnboarding`, `BalancedChunks`, `onboardContract`, reversal dating, `reverseOpeningBalance` | `kani-orchestrator:role-ui-team` | Domain: onboarding |
| UI: onboarding screen | route, entry points, form, past-payments section, preview, footer, adaptive layout, detail/ledger labels | `kani-orchestrator:role-ui-team` | Data: onboarding write |
| Regression | portfolio / calendar / overdue / reversal tests on onboarded loans | `kani-orchestrator:role-ui-team` | Data: onboarding write |

**API Contracts (if applicable):** no REST API. Internal Dart contracts:

```dart
// lib/domain/ledger/onboarding.dart  (pure Dart)
const int maxOnboardBackdateDays = 1096;   // ~3 years
const int maxFirstDueAfterDisbursalDays = 366;
const int maxPastPayments = 1100;

final class PastPaymentInput {              // also the spread output
  const PastPaymentInput({required this.paidOn, required this.amount,
      required this.mode, this.reference, this.openingBalance = false});
  final CivilDate paidOn; final Money amount; final PaymentMode mode;
  final String? reference; final bool openingBalance;
}

/// Empty = valid. Adds to validateContractTerms: disbursedOn window,
/// firstDue in [disbursedOn, +366], each payment amount > 0 and paidOn in
/// [disbursedOn, today], count ≤ maxPastPayments, Σ < sanctioned
/// ("This loan is already fully repaid…" when Σ == sanctioned).
List<ValidationError> validateOnboarding({
  required List<ValidationError> termErrors, required Money sanctioned,
  required CivilDate disbursedOn, required CivilDate firstDueDate,
  required CivilDate today, required List<PastPaymentInput> payments});

List<PastPaymentInput> spreadOpeningTotal({
  required List<PlannedInstallment> schedule, required Money total,
  required PaymentMode mode, required CivilDate disbursedOn, required CivilDate today});

List<PastPaymentInput> fillFromSchedule({
  required List<PlannedInstallment> schedule, required CivilDate upTo,
  required PaymentMode mode});

// lib/features/contracts/data/contract_repository.dart
final class OnboardContractCommand implements LoanTermsInput { // + cid, borrower, today,
  final List<PastPaymentInput> pastPayments;  // already spread when opening mode
  final String? previousRef;
}
Future<LedgerWriteResult> onboardContract(OnboardContractCommand cmd); // owner; returns contractId

// lib/features/payments/data/payment_repository.dart
Future<PaymentWriteResult> reverseOpeningBalance(ReverseOpeningCommand cmd); // {cid, snapshot, reason, today, actor, role}
```

`planNewContract` gains the optional `origin`, `onboardedOn` and `previousRef` parameters. With them set, the disbursement tx gets `origin: onboarding`. Create and rollover callers are unchanged.

**Data Models (delta only):**

Collection: `companies/{cid}/contracts/{contractId}`
- `origin`: `'standard' | 'onboarded'`. Absent on old docs, read as `standard`. Immutable after create.
- `onboardedOn`: `string 'yyyy-MM-dd'?`. Required when onboarded; IST date of the save; immutable.
- `previousRef`: `string?` (≤ 40). The paper or old-system loan number.
- `totalPaidPaise`: when onboarded, it starts at Σ of chunk 1's payments via `increment` (rules: 0 ≤ value < sanctioned).
- `disbursedOn` / `firstDueDate`: may be in the past when onboarded (windows above).

Collection: `companies/{cid}/transactions/{txId}`
- `origin`: `'live' | 'onboarding'`. Absent means `live`. Set on onboarding disbursement and payments, and on reversals of onboarding txs.
- `openingBalance`: `bool`. Absent means `false`. True on spread opening-total payments.
- Onboarding payments always have `mode`.

Dart: `ContractOrigin { standard, onboarded }` and `TxOrigin { live, onboarding }` in `enums.dart`, serialised lowercase. `Contract` gets `@Default(ContractOrigin.standard) origin`, `CivilDate? onboardedOn` and `String? previousRef`. `LedgerTransaction` gets `@Default(TxOrigin.live) origin` and `@Default(false) bool openingBalance`. Converter round-trip tests cover docs with and without the fields. No new indexes.

**Rules delta (`firebase/firestore.rules`):**
```
// helpers
function civilTs(s) { let p = s.split('-'); return timestamp.date(int(p[0]), int(p[1]), int(p[2])); }
function istNow() { return request.time + duration.value(330, 'm'); }
function notFutureIst(s) { return civilTs(s) <= istNow() + duration.value(1, 'd'); } // 1-day skew tolerance

// contracts: validNewContract(d): replace `d.totalPaidPaise == 0 && isInt(...)` with
   && isInt(d.totalPaidPaise)
   && ((d.get('origin', 'standard') == 'standard' && d.totalPaidPaise == 0
        && d.get('onboardedOn', null) == null)
       || validOnboarded(d))

function validOnboarded(d) {
  return d.origin == 'onboarded'
      && d.get('rolledOverFromContractId', null) == null
      && d.netDisbursedPaise == d.sanctionedPaise - d.upfrontPaise
      && d.totalPaidPaise >= 0 && d.totalPaidPaise < d.sanctionedPaise
      && isCivilDate(d.onboardedOn) && notFutureIst(d.onboardedOn)
      && notFutureIst(d.disbursedOn)
      && civilTs(d.disbursedOn) >= request.time - duration.value(1275, 'd')
      && d.disbursedOn <= d.onboardedOn
      && d.firstDueDate >= d.disbursedOn
      && civilTs(d.firstDueDate) <= civilTs(d.disbursedOn) + duration.value(366, 'd')
      && (d.get('previousRef', null) == null
          || (d.previousRef is string && d.previousRef.size() <= 40));
}
// contracts create stays `owner(cid) && validNewContract(...)`, so an onboarded create is owner only.
// contracts update (owner branch): add 'origin', 'onboardedOn', 'disbursedOn' to the
//   !affectedKeys().hasAny([...]) list. Collector branch is already hasOnly([...]), unchanged.

// transactions create: append
   && (request.resource.data.get('origin', 'live') == 'live'
       || onboardingTx(request.resource.data))
function onboardingTx(d) {
  let c = getAfter(/databases/$(database)/documents/companies/$(cid)/contracts/$(d.contractId)).data;
  return d.origin == 'onboarding'
      && owner(cid)
      && d.type in ['disbursement', 'payment', 'reversal']
      && c.get('origin', 'standard') == 'onboarded'
      && d.paidOn >= c.disbursedOn && d.paidOn <= c.onboardedOn
      && notFutureIst(d.paidOn)
      && (d.type == 'disbursement' || d.get('mode', null) in ['upi', 'cash', 'bank'])
      && d.get('openingBalance', false) is bool;
}
// transactions update stays onlyChanged(['contractActive']), so origin / openingBalance are immutable.
// installments: unchanged (past dueDate already allowed; owner creates base rows).
```
- **Not adopted:** a date window on *live* payments or new contracts. An offline batch rejected at sync is silently dropped from the cache, so tightening existing paths risks losing real collections. This known gap stays the same: live `paidOn` is limited by the UI only.
- **Rules call budget:** member + company + contract (`getAfter`) are 3 distinct docs per evaluation, and repeated lookups of the same doc are de-duplicated within a request. Task 19 must prove that a 450-op chunk-1 batch passes on the emulator.

**Rules tests** (`firebase/test/sprint7b_onboarding.test.js`, roles: owner / collector / other-company owner / signed-out):

| Case | Expected |
|---|---|
| Owner: chunk-1 batch (contract onboarded + 366 inst + disbursement + 81 payments, totalPaid = Σ) | allowed |
| Owner: chunk-2 batch (449 payments + contract increment) | allowed |
| Collector / other-company owner / signed-out: same chunk-1 batch | denied |
| Collector: an `origin: 'onboarding'` payment on an onboarded contract | denied |
| Collector: a live payment on an onboarded contract | allowed (unchanged) |
| Onboarded contract with totalPaid == sanctioned; > sanctioned; negative | denied |
| Standard contract with totalPaid > 0, or with onboardedOn set | denied (unchanged guarantee) |
| disbursedOn = IST tomorrow + 1; disbursedOn older than 1275 d; disbursedOn > onboardedOn | denied |
| firstDue < disbursedOn; firstDue > disbursedOn + 366 | denied |
| onboardedOn in the future (> tomorrow) | denied |
| Onboarding payment: paidOn < disbursedOn; > onboardedOn; future; missing mode; on a `standard` contract | denied |
| Onboarding reversal by owner dated at original paidOn | allowed; by collector, denied |
| Owner update changing `origin` / `onboardedOn` / `disbursedOn` | denied |
| Update of `origin` / `openingBalance` on a tx | denied |
| Every existing test in `rules.test.js`, `sprint5_*`, `sprint6_*`, `tester_*` | still passes |

**Non-Functional Requirements:**
- **Security.**
  - Owner only, in three places: the UI (`currentRoleProvider`), the repository (`cmd.role != owner` gives `PermissionDeniedFailure`) and the rules (above).
  - Inputs are validated in the domain and again in the rules.
  - Accepted risk, unchanged: the rules cannot prove Σ payments == totalPaid. Chunk balancing keeps honest clients consistent.
  - `FLAG_SECURE` applies to the screen, as on other balance screens.
- **Error handling.**
  - Inline field errors from `validateOnboarding`, using new `LedgerFields`: `disbursedOn`, `pastPayments`, `openingTotal`, `previousRef`. An error on an itemised row highlights that row.
  - The "fully repaid" error appears under the Collected-so-far total.
  - `permission-denied` maps to `AppFailure`. "Saved · will sync" appears when queued.
- **Performance.**
  - The preview recomputes on every edit. `projectContract` over ≤ 366 rows + ≤ 1,100 payments must stay below 16 ms on a mid-range phone; add a benchmark test, as for portfolio.
  - Itemised rows use `ListView.builder` inside a bounded height, or a sliver.
  - At most 4 batches per onboarding.
- **Data integrity.**
  - No `runTransaction`. All IDs are client uuids. Transactions are append-only.
  - `totalPaidPaise` is only ever changed through `increment`. No paid or status field is stored. Extensions are computed.
  - Every doc is stamped `recordedBy`, `recordedByName`, `recordedAt` (serverTimestamp), `clientRecordedAt` and `deviceId`. "Today" comes from `todayProvider` / `IstClock` only.

**Assignable Tasks:**

| # | Task Name | Owner (skill) | Depends On |
|---|-----------|-------|------------|
| 18 | Domain for onboarding: `ContractOrigin` / `TxOrigin` enums; the `Contract` fields `origin`, `onboardedOn`, `previousRef`; the `LedgerTransaction` fields `origin`, `openingBalance` (freezed + JSON, converter round-trip with and without the fields); `lib/domain/ledger/onboarding.dart` (`PastPaymentInput`, limits, `validateOnboarding`, `spreadOpeningTotal`, `fillFromSchedule`); the new `LedgerFields`; export from `ledger.dart`. 100% branch coverage: windows at their edges, Σ == sanctioned blocked, spread with exact / partial / advance / no row due yet, whole schedule in the past, a projection over spread payments equal to a projection over a single payment | `kani-orchestrator:role-ui-team` | none (Sprints 5–7 passed) |
| 19 | Firestore rules delta (helpers `civilTs` / `istNow` / `notFutureIst`, the `validOnboarded` branch, origin immutability on contract update, the `onboardingTx` rule) plus the `firebase/test/sprint7b_onboarding.test.js` matrix above. The full existing suite must stay green. `firebase deploy --only firestore:rules` is listed as a human step | `kani-orchestrator:role-database-admin` | Task 18 |
| 20 | Data write path: `planNewContract` optional `origin` / `onboardedOn` / `previousRef`; `OnboardingPlan` + `planOnboarding`; `lib/core/firebase/balanced_chunks.dart` (chunk-1 raw-map contract set with `totalPaidPaise: increment(Σ)`, follow-up chunks of ≤ 449 payments + a contract increment, ordered commit, `batchCount`); `ContractRepository.onboardContract` (owner check, `validateOnboarding`, company `nextLoanNo` increment); `reversePayment` dates onboarding reversals at the original `paidOn` and copies `origin`; `PaymentRepository.reverseOpeningBalance` (balanced chunks); `contractActionsProvider.onboard(...)`. Tests with `fake_cloud_firestore`: 1-, 2- and 4-batch plans, Σ chunk payments == Σ increments == totalPaid, unique ids, stamps, mode always present, collector refused | `kani-orchestrator:role-ui-team` | Task 18 |
| 21 | UI:<br>- `OnboardingDraft` (application) with a live `preview(today)` via `planOnboarding` + `projectContract`;<br>- route `/contracts/onboard` declared before `/contracts/:id`;<br>- entry points: the "New loan · Existing loan" toggle on `CreateContractScreen`, and the "Existing loan" button on `borrower_profile_view.dart`, both owner only;<br>- `OnboardContractScreen` (Steps 1–4 + optional, sticky footer, collector `_leave`);<br>- `LoanScheduleFields` first-due min/max params;<br>- `PastPaymentSheet` via `AdaptiveSheetPage`, Fill from schedule;<br>- `schedule_preview.dart` rendering `ProjectedRow` statuses;<br>- expanded 7/5 two-pane;<br>- contract header "Onboarded" pill + Ref;<br>- ledger / receipts labels, receipt share hidden for onboarding txs;<br>- owner "Reverse opening balance" action.<br>Widget tests at compact and expanded widths (form, both modes, validation messages, preview equals detail after save, collector redirect, 1.3× text scale) | `kani-orchestrator:role-ui-team` | Task 20 |
| 22 | Regression on onboarded loans (domain + provider tests). Given an onboarded loan:<br>- Total collected includes all past payments, including any older than 12 months;<br>- the chart buckets and calendar days show the cash on its own dates;<br>- the collection rate stays ≤ 100% with spread;<br>- received today and collected this month are unaffected unless a payment is dated in them;<br>- Total net disbursed includes the net;<br>- overdue tracker / Total overdue / extension rows are correct;<br>- an onboarding reversal moves cash on the original date only, and an opening-balance reversal restores the outstanding;<br>- the notification scheduler includes the overdue nudge and no past reminders.<br>Projection benchmark (≤ 16 ms, 366 rows × 1,100 payments) | `kani-orchestrator:role-ui-team` | Task 20 |

### Addendum 2026-11-29: Cancel a loan entered by mistake (Technical Design)

**Model.** `Contract` gains three nullable fields: `cancelledBy` (uid), `cancelledByName` and `cancelledReason`. They are written by both cancel flows.

**Domain guard.** `cancelLoanBlocker(snapshot)` and `entriesBlockingCancelLoan` live in `payment_repository.dart`, next to `cancelOnboardedBlocker`. The guard checks, in order:
1. onboarded loan: use the 7c flow;
2. already cancelled;
3. `rolledOver`, or `rolledOverFromContractId` set;
4. any unreversed payment, settlement or waiver, or a cached `totalPaid` / `totalWaived` above 0: show "Reverse the recorded payments first, then cancel.";
5. not active.

**Write: `PaymentRepository.cancelLoan`.** It is **ONE `WriteBatch`**:
- `status: 'cancelled'`, plus `closedAt`, `updatedAt`, `cancelledBy`, `cancelledByName` and `cancelledReason`;
- `contractActive: false` on every installment and transaction.

Batch size: the largest daily loan is 1 + 366 + 1 = 368 ops, within the 450 limit (tested). A loan with many reschedules or reversed pairs could go over. The ops are then chunked: the status stays in batch 1, and only the independent `contractActive` flips follow, sent through `commitInOrder`. No rule ties those flips to the status. The batch queues offline (`WriteOutcome.queued`).

**No reversal of the disbursement.**
- `_cashDelta` already counts a disbursement as 0 cash.
- Net disbursed folds only active and history (closed or rolled-over) contracts, so a cancelled loan is already out.
- The dashboard's `dashboardTransactions` drops inactive transactions of contracts that are not in history.

A disbursement reversal would add an entry that every metric must then ignore, and it would not match the 7c cancel, which also leaves the disbursement alone. The audit trail is the contract's cancel fields.

**Read side.**
- `watchBorrowerHistoryContracts` uses `borrowerHistoryStatuses`: closed, rolledOver and cancelled. It is served by the existing `(status, borrowerId)` index.
- The dashboard's `watchHistoryContracts` stays closed or rolled-over only.
- `BorrowerSummary.cancelled` is a separate list. Active, closed, list stats and lifetime lent all exclude cancelled loans.
- Notifications re-plan from `portfolioProvider`, which no longer sees the loan.

**UI.**
- The contract menu offers **"Cancel loan"** on every non-cancelled standard loan (owner only). A blocked loan opens the dialog with the reason it is blocked.
- Onboarded loans keep **"Cancel onboarded loan"**.
- Exactly one of the two items is ever shown. They stay separate because the flows differ: 7c reverses onboarding payments in several sequenced batches and handles the sync list.
- On the borrower profile, **"Cancelled (N)"** appears only when N > 0. With four tabs, `SegmentedToggle(scrollable: true)` sizes the segments to their labels and uses the `AppInsets.segmentDense` padding. The track scrolls sideways instead of cutting labels when they do not fit (360 dp at 1.3×).

**Rules (`contracts` update, `cancelRulesOk`).**
- `cancelled` is terminal:
  - the status never leaves `cancelled`;
  - the cancel fields are frozen;
  - `totalPaidPaise` and `totalWaivedPaise` may not grow, so no payment or waiver lands on a cancelled loan.
- Totals may still fall, so an unfinished 7c cancel can be completed.
- The collector branch also requires `resource.status != 'cancelled'`.
- Moving a **standard** loan to `cancelled` requires all of:
  - the loan was `active`;
  - no `rolledOverFromContractId`;
  - `totalPaidPaise == 0` and `totalWaivedPaise == 0`;
  - `cancelledBy == auth.uid`;
  - a reason of 1–200 characters after trimming.
- The zero totals are a cheap server-side proxy for "no unreversed payment, settlement or waiver", because each reversal decrements the total. The per-transaction check stays client-side.
- An onboarded loan still only needs status `active` or `closed`: its reversal batches land before the status batch, so a zero-total check there could fail on production ordering.
- Collectors stay denied, as before.


### Addendum 2026-11-30: Recent activity & Reports (Technical Design)

**Tech stack (unchanged):**
- Flutter 3.41.9 / Dart 3.11.5;
- Riverpod 3 code-gen, go_router 17;
- `cloud_firestore` 7.1, offline persistence;
- `share_plus` 13.3 is already a dependency.

**New packages (verified with `flutter pub add --dry-run` on 2026-11-30):**
- **`pdf: ^3.12.0`** for PDF.
  - 3.13.x needs Dart ≥ 3.12, so it is not usable yet.
  - 3.12.0 resolves cleanly. It downgrades the transitive `archive` 4.7.1 → 4.0.9 and `image` 4.13.1 → 4.11.0. `image` is only used by `tool/generate_brand_assets.dart`; re-run that once to confirm.
  - No `printing` package: we share bytes, we don't print.
- **`archive: ^4.0.9`** becomes a **direct** dependency for the in-house XLSX writer. It is already in the lock file.
- **No xlsx package.**
  - `excel` 4.0.6 needs `archive ^3.6.1` and `xml <7`.
  - `excel_community` 2.x and `syncfusion_flutter_xlsio` 35.x need `xml ^7`. That is unsatisfiable while `flutter_native_splash` 2.4.7 pins `xml ^6.6.1`, and 2.4.8+ needs `meta ^1.18` above Flutter 3.41's pin.
  - Syncfusion is also licence-gated.
  - Revisit after a Flutter upgrade; the writer sits behind an interface, so a swap is one file.
- **Fonts:** add static OFL instances for the PDF only under `assets/fonts/pdf/`: `Inter-Regular.ttf`, `Inter-SemiBold.ttf` and `PlusJakartaSans-Bold.ttf`.
  - The `pdf` package can't select weights from the bundled variable TTFs.
  - Amounts use Inter, which contains U+20B9 `₹`.
  - A test asserts the glyph is present in each font used for amounts.
- `share_plus` (existing): `SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType:, name:)]))`. No `path_provider` needed.

#### 1. Activity data model

Collection `companies/{cid}/activity/{activityId}`:
- the ID is a client `uuid v4`;
- append-only;
- written only in the same `WriteBatch` or `Transaction` as the action it records.

| Field | Type | Notes |
|---|---|---|
| `type` | string (`ActivityType`, lowerCamel) | see the enum below |
| `categories` | list<string>, 1–2 items | from `loans`, `money`, `borrowers`, `team`. The first item is the primary category, fixed per type. A closing payment is `['money','loans']`. Used by the `array-contains` filter. |
| `actorUid` | string | `== request.auth.uid` (rules) |
| `actorName` | string ≤ 80 | display name at write time, so it survives the member leaving |
| `actorRole` | `owner` \| `collector` | the role at write time |
| `occurredAt` | Timestamp | client time (`IstClock` → UTC). **The feed orders and filters by this field.** |
| `recordedAt` | Timestamp | `serverTimestamp()` (rules: `== request.time`). **The unread badge compares on this field**, so an action done offline and synced later still counts as new. |
| `deviceId` | string | same as transactions |
| `subjectKind` | `contract` \| `borrower` \| `installment` \| `member` \| `invite` \| `company` | what the entry links to |
| `subjectId` | string | contract, borrower, member uid or invite code |
| `subjectLabel` | string ≤ 80 | for example "Loan #24 · Meena S." or "Suresh (collector)". Precomputed, so the feed never joins. |
| `contractId?`, `borrowerId?`, `loanNo?` | string / string / int | deep links |
| `amountPaise?` | int ≥ 0 | the headline amount: payment, reversal, waiver, net disbursed, settled |
| `mode?` | `upi` \| `cash` \| `bank` | for payments and reversals |
| `reason?` | string, 1–200 after trim | cancel, reversal, waiver, opening-balance reversal |
| `changes?` | list ≤ 12 of `{field: string ≤ 32, before: string? ≤ 120, after: string? ≤ 120}` | edits only. Values are **display strings**, pre-formatted (`+91 98450 12890`, `₹2,500`, `09 Dec 2026`). Truncated client-side with "…". |
| `meta?` | map ≤ 12 keys, scalar values | type-specific extras, for example:<br>- `{newContractId, newLoanNo, netCashPaise, settledPaise}` for a rollover;<br>- `{paymentCount, onboardedTotalPaise}` for onboarding;<br>- `{closesLoan: true}`;<br>- `{fromDate, toDate}` for a reschedule;<br>- `{role}` for a member event;<br>- `{origin: 'onboarded'}` for a cancel |
| `schemaVersion` | int | `1` |

Typical size is 0.4–1.5 KB. Pure Dart freezed model `domain/models/activity_event.dart`, with enums `ActivityType` and `ActivityCategory` and `ActivityChange`.

**`ActivityType` enum**, grouped by primary category. "Who" means the rules require it.

| Category | Type | Who | Written by |
|---|---|---|---|
| loans | `loanCreated` | owner | `ContractRepository.createContract` |
| loans | `loanOnboarded` | owner | `onboardContract`, in batch 1 only |
| loans | `loanRolledOver` | owner | `RolloverRepository.rollover` (categories `['loans','money']`) |
| loans | `loanCancelled` | owner | `cancelLoan` and `cancelOnboardedLoan`, with `meta.origin` |
| money | `paymentRecorded` | member | `recordPayment`. `meta.closesLoan` is set, and categories gain `'loans'`, when the payment closes the loan. That is the "loan closed" event. |
| money | `paymentReversed` | owner | `reversePayment` |
| money | `waiverRecorded` | owner | `closeWithWaiver` (categories `['money','loans']`, closes the loan) |
| money | `openingBalanceReversed` | owner | `reverseOpeningBalance` |
| money | `onboardingRepaired` | owner | `addOnboardingPayment` |
| borrowers | `borrowerAdded` | owner | `BorrowerRepository.createBorrower` |
| borrowers | `borrowerEdited` | owner | `updateBorrower`, with `changes` |
| borrowers | `borrowerArchived` | owner | `archiveBorrower` |
| borrowers | `installmentRescheduled` | member | `ContractRepository.reschedule`, with `changes` (due date) and the amount |
| team | `companyCreated` | creator | `CompanyRepository.registerCompany`. This is the feed's first entry. |
| team | `memberJoined` | self | `InviteRepository.accept`, inside its transaction |
| team | `memberRoleChanged` | owner | `MembersRepository.changeRole`, with `changes` (role) |
| team | `memberRemoved` | owner | `removeMember` |
| team | `memberLeft` | self | `AccountRepository.commitExit`, for `leave` / `leaveOwner` only |
| team | `inviteSent` | owner | `createInvite` / `resendInvite` (`meta.resend`) |
| team | `inviteRevoked` | owner | `revokeInvite`. Not written by resend's internal revoke: one action, one doc. |
| team | `companySettingsChanged` | owner | `CompanyRepository.renameCompany` (Task 31, added 2026-11-30), with `changes` (company name). Other company settings reuse this type later. |

**Builder (pure, `lib/domain/activity/activity_builder.dart`).** One factory per type takes the domain objects and returns `ActivityEvent`, for example `ActivityBuilder.paymentRecorded(contract, tx, closes, actor, now)`.

`borrowerDiff(before, after)` returns `List<ActivityChange>`:
- it compares name, phone (formatted), locality and notes;
- `null` and blank count as equal;
- it truncates to 120 characters;
- an empty diff means no activity and, as before, no-op save behaviour.

Formatting goes through `inr_format` and `civil_date`. This keeps every summary string unit-testable with 100% branch coverage.

**Writer (`lib/core/firebase/activity_writer.dart`).** It is the only place that serialises `ActivityEvent`, using `FieldValue.serverTimestamp()` for `recordedAt`:
- `addTo(WriteBatch b, cid, ActivityEvent e)`;
- `addToTx(Transaction tx, …)`;
- `asOp(cid, e) → BatchOp`, for `ChunkedBatch.primary` and the balanced-chunk planners.

The repositories receive it by constructor injection (Riverpod provider), the same way they receive `_refs`.

#### 2. Write-path changes per existing flow (cost and feasibility)

| Flow (file) | Today | Change | Max ops after | Notes |
|---|---|---|---|---|
| Create loan (`contract_repository.createContract`) | 1 batch: contract + ≤ 366 inst + disb + company `nextLoanNo` = ≤ 369 | `ActivityWriter.addTo(batch)` | **370** | |
| Onboard (`onboardContract` → `plan.firstBatch`) | balanced chunk 1 ≤ 450 | pass `limit: batchLimit - 1` (reserve) and add the activity op in batch 1 | ≤ 450 | One summary doc with `meta.paymentCount` / `onboardedTotalPaise`. **`resumeOnboarding` batches write nothing.** |
| Onboarding repair (`addOnboardingPayment`) | ChunkedBatch primary 2 | `primary(asOp)` | +1 | `onboardingRepaired` |
| Payment (`recordPayment`) | primary 2 + spill flips | `primary(asOp)` | primary 3 | Collector allowed. `closesLoan` comes from the existing `closes`. |
| Reversal (`reversePayment`) | primary 2 (+ spill) | `primary(asOp)` | +1 | reason |
| Waiver (`closeWithWaiver`) | primary 3 + spill | `primary(asOp)` | +1 | |
| Opening-balance reversal (`reverseOpeningBalance`) | balanced chunks | reserve 1 in batch 1 | ≤ 450 | |
| Cancel loan (`cancelLoan`) | ChunkedBatch, status in batch 1 + spill flips | `primary(asOp)` next to the status | 368 + 1 | |
| Cancel onboarded (`cancelOnboardedLoan`) | reversal batches, then a tail with the status first | append the activity op **directly after the status op** in `tail`, so it lands in the same batch. **Not written when `finishing`** (a retry of an earlier cancel). | ≤ limit | `onboardingChunks(tail, maxItems: batchLimit)` must see the extra op. Test that the status and the activity share one batch. |
| Rollover (`rollover_repository.rollover`) | primary ≤ 371 + spill | `primary(asOp)` | **372** | |
| Reschedule (`reschedule`) | 3 | `addTo` | 4 | Collector allowed |
| Borrower add / edit / archive (`borrower_repository`) | single `set` / `update` | **convert to a 2-op `WriteBatch`** (same `_commit` / `WriteOutcome` semantics) | 2 | `updateBorrower` gains a `Borrower before` parameter, which the form already holds, for the diff |
| Invite create / resend / revoke (`invite_repository`) | single `set` / `update` (resend = revoke + create) | convert to a batch; resend writes **one** `inviteSent{resend}` in the create batch | 2–3 | |
| Invite accept (`invite_repository.accept`) | `runTransaction` (online-only, allowed) | `tx.set(activity)` via `addToTx` | +1 | Rules: `memberAfter`, not a member before |
| Role change / remove (`members_repository`) | batch 3 / 2–3 | `addTo` | 4 / 4 | |
| Register company (`company_repository.registerCompany`) | batch 4 | `addTo` (`companyCreated`) | 5 | |
| Account deletion (`account_repository.commitExit`) | 1 batch over all companies | one `memberLeft` per `leave` / `leaveOwner` company. **None** for `close` (nobody can read a closed company) or `stale`. | + number of companies left | |
| Company name (`company_repository.renameCompany`, **new**, Task 31) | none | 1 batch: company `update` + own membership `companyName` + `addTo` (`companySettingsChanged`) | 3 | No write when the trimmed name is unchanged |
| `user_settings` writes (MPIN prefs, active company, `lastSeenActivityAt`) | — | none | — | |

**Batch ordering (memory: firestore-batch-ordering).** The activity doc is independent. Its rules read only `members/{uid}` and `companies/{cid}`, which every ledger batch already reads, so they are cached. It never uses `getAfter` on a doc created in an earlier batch. It is always placed in the batch that carries the action's **commit point**:
- the contract create;
- the status flip;
- the transaction doc.

So it can't be denied by queue order, and it can't exist without its action. Rules-evaluation budget: at most 2 extra distinct docs per batch (`existsAfter` member and `getAfter` company, only on the join/create/leave branches). That is within the 20-call batch limit.

#### 3. Rules delta (`firebase/firestore.rules`)

```
match /activity/{activityId} {
  function activityTypes() { return [...21 types...]; }
  function anyMemberTypes() { return ['paymentRecorded', 'installmentRescheduled']; }
  function primaryCategory(t) { return {'loanCreated':'loans', /* … one entry per type … */}[t]; }
  function validActivity(d) {
    return d.keys().hasOnly(['type','categories','actorUid','actorName','actorRole','occurredAt',
             'recordedAt','deviceId','subjectKind','subjectId','subjectLabel','contractId','borrowerId',
             'loanNo','amountPaise','mode','reason','changes','meta','schemaVersion'])
        && d.type in activityTypes()
        && d.categories is list && d.categories.size() >= 1 && d.categories.size() <= 2
        && d.categories[0] == primaryCategory(d.type)
        && d.categories.hasOnly(['loans','money','borrowers','team'])
        && d.actorUid == request.auth.uid
        && d.recordedAt == request.time
        && d.occurredAt is timestamp
        && d.actorName is string && d.actorName.size() <= 80
        && d.actorRole in roles()
        && d.subjectLabel is string && d.subjectLabel.size() <= 80
        && (d.get('amountPaise', 0) is int && d.get('amountPaise', 0) >= 0)
        && (d.get('reason', null) == null
            || (d.reason is string && d.reason.trim().size() > 0 && d.reason.size() <= 200))
        && (d.get('changes', null) == null || (d.changes is list && d.changes.size() <= 12))
        && (d.get('meta', null) == null || (d.meta is map && d.meta.size() <= 12));
  }
  // Owners only: collectors can never read the feed (get or list).
  allow read: if owner(cid);
  allow create: if validActivity(request.resource.data) && (
       (request.resource.data.type in anyMemberTypes() && member(cid))
    || (request.resource.data.type == 'companyCreated'
          && !exists(companyPath(cid)) && memberAfter(cid))
    || (request.resource.data.type == 'memberJoined'
          && !exists(memberPath(cid, request.auth.uid)) && memberAfter(cid))
    || (request.resource.data.type == 'memberLeft'
          && member(cid) && !existsAfter(memberPath(cid, request.auth.uid)))
    || (!(request.resource.data.type in anyMemberTypes().concat(['companyCreated','memberJoined','memberLeft']))
          && owner(cid))
  );
  allow update, delete: if false;
}
```

- `actorRole` is checked loosely; the type gate above is the real check. The per-item lengths of `changes` cannot be iterated in rules. The client truncates them, and the list-size cap bounds the doc.
- **`user_settings/{uid}`:** unchanged (`isSelf` read/write). New field **`lastSeenActivityAt: map<cid, Timestamp>`**. It is per company because `user_settings` is per user. Written with `SetOptions(merge: true)` and `{'lastSeenActivityAt.$cid': serverTimestamp()}`.
- **Collections read by reports:** unchanged. Collectors already read the company's ledger, so the Reports owner gate is UI and route only (BA open question 3).
- **Deploy order:** deploy the rules and indexes **before** installing a 9b build. An old rule set denies the activity doc, and with it the whole batch.

**Rules tests** (`firebase/test/sprint9b_activity.test.js` plus a tester file):
- every type × {owner, collector, non-member, other company} for create;
- get and list as owner (allowed) and collector (denied);
- update and delete denied;
- forged `actorUid` and forged `recordedAt` denied;
- `categories[0]` mismatch denied;
- a 201-character reason denied;
- 13 changes denied;
- `memberJoined` inside an invite-accept transaction;
- `companyCreated` inside the register batch;
- `memberLeft` inside the account-exit batch;
- full-size batches: a 370-op create and a 450-op onboarding batch 1 including the activity doc.

#### 4. Indexes (`firebase/firestore.indexes.json`, add 3)

Feed queries are always under `companies/{cid}/activity`, ordered `occurredAt DESC`, `limit 30`, paginated with `startAfterDocument`. The optional date filter is a range on `occurredAt`.
1. `activity`: `categories` CONTAINS + `occurredAt` DESC (category filter)
2. `activity`: `actorUid` ASC + `occurredAt` DESC (person filter)
3. `activity`: `categories` CONTAINS + `actorUid` ASC + `occurredAt` DESC (both filters)

No index is needed for:
- the unfiltered feed (single field);
- the badge query (`where recordedAt > lastSeen orderBy recordedAt limit 100`, single field).

**Reports need no composite index**, because every report query is a single-field range or equality (see §6).

#### 5. Activity read side (application + presentation)

- `features/activity/data/activity_repository.dart`:
  - `watchPage(cid, filter, {startAfter})`, which returns `ActivityPage`;
  - `watchUnread(cid, uid, lastSeen)`, a live query that counts docs with `actorUid != uid`, capped at 99+;
  - `markSeen(uid, cid)`.
- `features/activity/application/activity_providers.dart`:
  - `activityFeedProvider(filter)`: a Notifier that accumulates pages and groups them by IST day via `ist_clock`;
  - `unreadActivityCountProvider`: returns 0 and opens **no listener** unless `currentRoleProvider == owner`;
  - `activityFilterProvider`.
- **Unread rules:**
  - `lastSeen == null` means the badge counts only the last 7 days, so the first install doesn't show 99+.
  - Entries by this owner never count.
  - Opening `/activity` calls `markSeen` once.
- **Push:** none (no Functions). The badge updates when another owner's app syncs and this device's listener receives the doc. While the app runs, that is within seconds online.
  - **No local notification** in v1: Android stops the listener in the background, so it would be unreliable. This is BA open question 2.
- **UI:**
  - `ActivityBell` (core widget, a 48 dp `IconButton` with a badge pill, `Semantics(label: 'Activity, 12 unread')`): in the Dashboard header (compact) and at the top of the `NavigationRail` (medium and expanded), owners only.
  - `/activity` route (owner guard like `/contracts/onboard`), `ActivityScreen` via `ListDetailLayout` (40/60 on expanded):
    - `ActivityFilterBar` (category chips, date chip, person chip);
    - `ActivityDayHeader`;
    - `ActivityTile`: avatar initials, per-type icon and label, summary, tabular time, unread dot, "Recorded offline · synced HH:mm" pill when `recordedAt − occurredAt > 5 min`;
    - `ActivityDetailPane`: a before/after table (`ActivityChangesTable`), the reason, and "Open loan / borrower" links.
  - All colours come from tokens:
    - icon tint: navy for neutral, sage for money in, terracotta for cancel/reversal, amber for reschedule;
    - every tint is paired with an icon and a text label.
  - End-of-feed note: "Activity is recorded from {oldest date}. Use Reports for earlier loans and payments."
- **Backfill:** **none**. Start fresh (BA open question 1).

#### 6. Reports: data and generation

`features/reports/`:
- `data/report_repository.dart`: server-first queries (`GetOptions(source: Source.server)`). On `unavailable` / offline it falls back to `Source.cache` and sets `ReportData.complete = false`.
  - **Q1** `transactions` where `paidOn >= from && paidOn <= to`: civil-date strings, single-field range, includes inactive transactions.
  - **Q2** `contracts` where `createdAt >= from00:00 IST && < (to+1)00:00 IST`: loans entered in range (new, onboarded, rollover-created).
  - **Q3** `contracts` where `status == 'cancelled'`, then filtered by `closedAt` in range on the client. Cancellations are few, so this is cheap.
  - Contracts referenced by Q1 but missing from Q2/Q3 (for old-loan numbers and borrower names): use the denormalised `loanNo` / `borrowerName` already on each transaction, so there are no extra reads.
- `domain/reports/report_builder.dart` (pure, 100% branch coverage): `buildReport(ReportData, ReportRange, sections) → ReportModel`.
  - **Collections:** Σ `payment` − Σ `reversal` (by `mode`, which reversals copy), grouped by mode and by day. Onboarding-origin cash dated in range is included and counted separately. `rolloverSettlement` and `waiver` are excluded and listed separately.
  - **Disbursed:** Σ `disbursement` tx in range, excluding contracts in the cancelled set. A rollover's disbursement is its net cash.
  - **Loans created:** Q2 rows, split into new / onboarded / rollover-created; cancelled ones are flagged and excluded from totals.
  - **Rollovers:** `rolloverSettlement` tx in range, giving old #, new # (`relatedContractId`), settled amount and net cash.
  - **Cancelled:** Q3 in range, with reason, `cancelledByName` and date.
  - **Overdue snapshot (optional):** taken from the existing `portfolioProvider` / `overdue_tracker`, as of today. Labelled as a snapshot, not a range figure.
  - All amounts are `Money`.
- `data/pdf_report_renderer.dart` (`pdf` `MultiPage`, A4):
  - built in `compute()` (an isolate), so a 3,000-row month never janks;
  - fonts loaded from `assets/fonts/pdf/`;
  - header: brand mark, company, range, "Generated {IST} by {name}";
  - summary grid;
  - one table per section;
  - footer "Page x of y" and "Amounts in Indian rupees. Dates in IST.";
  - when `complete == false`: a banner reading "Offline: may be incomplete".
  - Collections in the PDF are **by mode and by day**. Itemised rows go to Excel only, which keeps the PDF short.
- `core/export/xlsx_writer.dart` (in-house, about 250 lines): a minimal SpreadsheetML zip built with `archive`.
  - Parts: `[Content_Types].xml`, `_rels/.rels`, `xl/workbook.xml`, `xl/_rels/workbook.xml.rels`, `xl/styles.xml`, and one `xl/worksheets/sheetN.xml` per sheet.
  - Inline strings (`t="inlineStr"`), so no shared-strings table is needed. XML escaping is applied.
  - Cell types: numeric, date (serial number + date style) and bold header.
  - Indian-grouped rupee format: `[>=10000000]"₹"##\,##\,##\,##0.00;[>=100000]"₹"##\,##\,##0.00;"₹"##,##0.00`.
  - Frozen header row and column widths.
  - Sheets: Summary, Loans created, Disbursements, Collections (itemised: date, loan #, borrower, type, mode, amount, recorded by), Rollovers, Cancelled, and Overdue (optional).
  - **Tests:** unzip the output, parse it with `package:xml` (already transitive; dev-only use), and assert the cell values. Opening in Excel, Google Sheets and WPS is a manual device check.
- `application/report_providers.dart`:
  - `reportRangeProvider`: This month, Last month or Custom, computed from `today` (IST), with a 366-day cap;
  - `reportSectionsProvider`;
  - `reportPreviewProvider`: a `FutureProvider` that runs the queries once per range;
  - `exportReport(format)`, which renders and then shares via `share_plus`. The share sheet is the only exit; nothing is uploaded.
- `presentation/screens/reports_screen.dart`:
  - range card (`SegmentedToggle` + two `DateField`s);
  - sections card (switch rows);
  - preview card (KPI tiles, the mode breakdown as **labelled rows**, never a stacked bar, a separate cancelled row);
  - sticky footer with "Export PDF" (primary) and "Export Excel" (secondary);
  - offline banner.
  - Expanded layout: two columns (controls 5 / preview 7).
  - Routes: `/reports`, owner guard. Entry points: a Settings tile "Reports" (owner) and the tablet rail overflow.
- **Cost:** reads ≈ transactions in range + contracts created in range + all cancelled contracts. The preview's result is reused for export, so there is no second fetch.

#### 7. Content updates

Owner: `kani-orchestrator:role-ui-team`. Text only; no app logic.
- `docs/play-publishing-checklist.md`:
  - §4: add two full-description bullets. "Activity: owners see who recorded, edited, reversed or cancelled what, with before and after values." "Reports: export any period as PDF or Excel and share it."
  - §8a: add **App activity → Other actions** (collected, not shared, App functionality), and remove "app activity" from "Not collected".
  - §4 graphics: add Activity and Reports screenshots.
  - Deploy step: rules and indexes before the build.
- `firebase/hosting/public/privacy/index.html` **and** `legal_screen.dart` `privacySections` (kept identical; there is no parity test today, so Task 30 adds one that compares the section headings):
  - "What we collect": a log of actions inside a company (who, what, when, before/after for edits), visible to that company's owners.
  - "Sharing": reports are generated on your phone and shared only where you choose.
  - "Retention": activity entries are kept like other company records; after account deletion your past entries remain, shown with your name.
  - Bump the "Last updated" date.

#### 8. Stitch designs (project `7509627548686012595`, design system `assets/e7fe6426707748c689e5ea7af2b5e6bb`)

| Design | Screen ID | Notes for implementation |
|---|---|---|
| (a) Dashboard header bell + unread badge (phone) | `14e75abb14384182a2cd737d04efeccc`, "Executive Dashboard (Header Bell & Unread State)" | 48 dp ghost bell + navy count pill with a white ring, next to "+ New loan". Caption under the header: "12 new since you last looked · updates when the app syncs". Implement the caption as a one-time hint, not a permanent banner. |
| (b) Activity feed: tablet 40/60 split | `1e7b948e73c748919dd1e7c751c8eb00`, "T6. Recent Activity (Tablet)" | Rail bell with a badge, filter bar, day-grouped list, detail pane with a Field / Before / After table, "Open borrower" |
| (b) Activity feed: phone | **Still no ID (2026-12-01, Sprint 9c).** A fresh `generate_screen_from_text` call ("Recent activity (Phone)", derived from T6, Nordic Ledger design system) timed out again, and `list_screens` for this project still returns only the 17 original screens (it does not list T6 or the bell screen either, although `get_screen` fetches both by ID), so the new screen's ID cannot be read back through the API. **Decision:** the phone layout is **derived from T6** (`1e7b948e…`): its left pane (filter chips, day headers with event counts, avatar rows, tabular times) as a single column, plus a pushed detail page that reuses T6's right pane. If the canvas shows a generated "Recent activity (Phone)" screen, paste its ID here. | Chips row, day headers, rows with avatar + type badge, inline before → after inset, "Recorded offline" pill, "Load older activity" |
| (c) Reports builder (phone) | `bd37dec3c0cb498889aeef60cb02c867`, "Reports" | Range segmented control + From/To fields, section switches, preview tiles, sticky Export PDF / Export Excel, offline banner |
| (d) PDF report page (A4) | `19dceed28fee4d53b3d4463b8331cb24`, "Monthly Ledger Activity Report (A4 Printable)" | Header band, 3×2 summary boxes, Collections-by-mode table, Loans created table, Cancelled table, footer |

**Mock copy that must not be reproduced:**
- The PDF mock labels the cancelled box "Voided before payout / No funds disbursed". That is wrong, because a cancelled loan may have been disbursed. Use "Cancelled · {n} loan(s)" plus the reason.
- The Reports mock's "Refinanced into new terms" and "Estimated 2 pages" badge are not needed.
- Stitch's status palette is `#DC2626`. Overdue and destructive use `AppColors.overdue` `#C2410C`, per CLAUDE.md.

#### 9. Assignable tasks (next free number: 23)

| # | Task | Owner (skill) | Depends on |
|---|---|---|---|
| 23 | **Activity domain + writer.**<br>- `domain/models/activity_event.dart` (freezed, with `ActivityType` / `ActivityCategory` / `ActivityChange`, lowercase-camel JSON);<br>- `domain/activity/activity_builder.dart`: one factory per type, `borrowerDiff`, truncation, and summary strings via `inr_format` / `civil_date`;<br>- `core/firebase/activity_writer.dart` (`addTo` / `addToTx` / `asOp`);<br>- `FirestorePaths.activity(cid)` / `activityDoc`;<br>- `UserSettings.lastSeenActivityAt` (map) + `UserSettingsRepository.markActivitySeen`.<br>Tests: 100% branch on the builder and diff, and JSON round-trips. | `kani-orchestrator:role-ui-team` | none |
| 24 | **Rules + indexes + rules tests:**<br>- `match /activity/{id}` exactly as in §3;<br>- the 3 composite indexes in §4;<br>- `sprint9b_activity.test.js` and `tester_s9b.test.js` (the matrix in §3, including the full-size 370- and 450-op batches with activity).<br>Deploy: rules + indexes to `microfinance-loan-mgr` before the 9b device test. | `kani-orchestrator:role-database-admin` | Task 23 (field names) |
| 25 | **Write-path integration in every flow in the §2 table.**<br>- Add the activity op to each batch or transaction;<br>- reserve 1 op in onboarding batch 1 and opening-balance batch 1;<br>- put the activity doc beside the status in the cancel-onboarded tail;<br>- write nothing from the resumer or on `finishing`;<br>- convert borrower create/edit/archive and invite create/resend/revoke to batches;<br>- add `before` to `updateBorrower`, with no write when the diff is empty;<br>- one `memberLeft` per company left at account deletion;<br>- `companyCreated` at register.<br>Tests (`fake_cloud_firestore`): per flow, **exactly one** activity doc, sharing a commit with the action (`batch count` / same chunk), correct type, categories, amount, reason and changes; resume and flip chunks write none; largest batches ≤ 450. | `kani-orchestrator:role-ui-team` | Task 23 |
| 26 | **Activity UI:**<br>- `ActivityRepository`;<br>- `activityFeedProvider` (pagination 30, filters, IST day grouping);<br>- `unreadActivityCountProvider` (owner-only listener, 99+, 7-day default, own entries excluded);<br>- `ActivityBell` in the Dashboard header and the rail;<br>- `/activity` owner-guarded route;<br>- `ActivityScreen` (phone list → detail; expanded `ListDetailLayout` 40/60);<br>- `ActivityFilterBar` / `ActivityTile` / `ActivityDetailPane` / `ActivityChangesTable`;<br>- `markSeen` on open and "Mark all read";<br>- the offline-synced pill;<br>- the end-of-feed note.<br>Widget tests at compact and expanded widths and at 1.3× text scale: collector sees no bell and is redirected; filters combine; before → after rendering; badge clears on open. | `kani-orchestrator:role-ui-team` | Tasks 23, 24 (deployed), 25 |
| 27 | **Report data + domain:**<br>- `ReportRepository` (Q1–Q3, server-first, cache fallback with `complete=false`);<br>- `domain/reports/report_builder.dart` + `ReportModel` (all §6 rules);<br>- `reportRangeProvider` (this / last / custom, 366-day cap, IST) and `reportPreviewProvider`.<br>Tests (pure + `fake_cloud_firestore`): reversals netted by mode; onboarding cash in range; settlements and waivers excluded from cash; cancelled excluded from disbursed and created totals; rollover net cash; month boundaries in IST; offline fallback flag. | `kani-orchestrator:role-ui-team` | none (independent of 23–26) |
| 28 | **Exporters:**<br>- add `pdf: ^3.12.0` and `archive: ^4.0.9` (direct), and re-verify `tool/generate_brand_assets.dart`;<br>- static PDF fonts in `assets/fonts/pdf/` + a `₹`-glyph test;<br>- `pdf_report_renderer.dart` (MultiPage in `compute`, layout per Stitch `19dceed2…`);<br>- `core/export/xlsx_writer.dart` + `xlsx_report_renderer.dart` (the sheets in §6, numeric rupee cells with the Indian format, date cells, frozen header).<br>Tests: XLSX unzip + XML parse; cell values equal the `ReportModel`; the PDF builds with the expected page count for 0 / 1 / 3,000 rows; totals in PDF == XLSX == preview. | `kani-orchestrator:role-ui-team` | Task 27 |
| 29 | **Reports screen + share:**<br>- `/reports` owner route, a Settings "Reports" tile and a rail entry;<br>- `ReportsScreen` per Stitch `bd37dec3…` (range card, section switches, preview tiles with labelled mode rows, offline banner, sticky export footer; expanded 5/7);<br>- export → `share_plus` `XFile.fromData` with `NordicLedger_<company>_<from>_<to>.pdf|xlsx`;<br>- progress and error states.<br>Widget tests at compact and expanded widths and at 1.3×: collector redirected; custom range validation; preview equals the builder output; export invokes share with the correct MIME types. | `kani-orchestrator:role-ui-team` | Tasks 27, 28 |
| 30 | **Content:**<br>- `docs/play-publishing-checklist.md` §4 / §8a / screenshots / deploy-order note;<br>- `firebase/hosting/public/privacy/index.html` + `legal_screen.dart` `privacySections` (identical, "Last updated" 2026-11-30 or the ship date);<br>- confirm there is no mock-error copy;<br>- CLAUDE.md: add the activity rule ("every user action writes one `activity` doc in the same batch, via `ActivityWriter`").<br>Test: a **new** parity test checks that the `privacySections` headings equal the hosted page's `<h2>` headings. | `kani-orchestrator:role-ui-team` | Tasks 26, 29 (final wording) |
| 31 | **Edit company name (owner) — added 2026-11-30 (BA open question 6).**<br>**Write path (Sprint 9b, so the 9b rules deploy covers it):**<br>- `CompanyRepository.renameCompany(cid, before, after, actor)`: one `WriteBatch` holding the company `update({name, nameLower})`, the editor's own `users/{uid}/memberships/{cid}` `companyName` update, and `ActivityWriter.addTo` with `ActivityBuilder.companyRenamed` → type `companySettingsChanged`, categories `['team']`, `subjectKind: company`, `changes: [{field: 'Company name', before, after}]`;<br>- the name is trimmed, and a no-op when unchanged (no write);<br>- rules: `companySettingsChanged` is owner-only, needs `changes` of size 1–12, and needs `getAfter(company) != get(company)` (the company changed in the same batch). The company `update` rule is unchanged: owner only, name 2–80.<br>**UI (Sprint 9c):** an owner-only "Company name" row in Settings → Company, an edit dialog (2–80 characters, same-name disables Save), and read-only for collectors.<br>Tests: the builder; the repository writes exactly one activity doc in the same batch, and none for a no-op; rules for owner allowed, collector denied, and an activity without the company change denied; a widget test for the dialog. | `kani-orchestrator:role-ui-team` | Task 23 (write path); Task 26 (UI) |

### Addendum 2026-12-02: Contact picker, attachments and borrower location (Technical Design)

**Tech Stack Detected:**
- Flutter 3.41.9 / Dart 3.11.5, Android only.
- Riverpod 3 (code-gen), go_router 17, freezed 3.
- `cloud_firestore` 7.1.0 (offline persistence, `WriteBatch` + `ChunkedBatch`), `firebase_core` 5.1.0.
- `url_launcher`, `share_plus` 13, `connectivity_plus` 7.
- Firestore rules tests: vitest + `@firebase/rules-unit-testing` in `firebase/test`.

**New packages:** all resolve with `flutter pub add --dry-run`, verified 2026-12-02. No existing package changes version beyond `path_provider` becoming a direct dependency.

| Package | Version | Purpose |
|---|---|---|
| `firebase_storage` | ^14.0.1 | file upload and download |
| `image_picker` | ^1.2.4 | camera and gallery, through system intents (no CAMERA permission) |
| `file_picker` | ^13.4.1 | PDF selection (Storage Access Framework, no storage permission) |
| `flutter_image_compress` | ^2.5.1 | resize and re-encode to JPEG; converts HEIC, PNG and WebP; strips EXIF, including the photo's GPS |
| `geolocator` | ^14.0.1 | GPS fix |
| `open_filex` | ^5.0.0 | open a PDF in the device viewer |
| `path_provider` | ^2.1.6 | app-private outbox and cache directories |

**Contact picker: in-house, not a package.** `flutter_native_contact_picker` resolves at 0.0.12, but it is a pre-1.0 single-maintainer package. A ~60-line Kotlin `MethodChannel` gives a hard guarantee of no READ_CONTACTS permission and no transitive risk:
- the channel is `com.nordicledger.app/contact_picker`;
- `Intent(ACTION_PICK, ContactsContract.CommonDataKinds.Phone.CONTENT_URI)` gives a temporary read grant on the one returned row;
- the system picker lists **each number separately**, which covers the multiple-numbers case with no in-app chooser.

**Architecture Decision:**

*1. Contact picker*
- `core/platform/contact_picker.dart`: `abstract interface class ContactPicker { Future<PickedContact?> pickPhone(); }` with `PickedContact(name, rawNumber)`. `MethodChannelContactPicker` is the implementation and `contactPickerProvider` makes it injectable, so widget tests use a fake.
- Kotlin: `android/app/src/main/kotlin/.../ContactPickerHandler.kt`, registered in `MainActivity.configureFlutterEngine`. It uses `registerForActivityResult(ActivityResultContracts.PickContact)`, or an `ACTION_PICK` with a request code if `MainActivity` is a `FlutterFragmentActivity` (it is, for `local_auth`). It queries `Phone.NUMBER` and `Phone.DISPLAY_NAME` on the returned URI, and returns null on cancel.
- `core/phone/indian_phone.dart`: extend `IndianPhone.toE164` (or add `fromContact`) to strip spaces, dashes, brackets and dots, and to accept `+91`, `0091`, `91` + 10 digits and `0` + 10 digits. Anything else stays invalid and surfaces the existing message.
- `core/widgets/phone_field.dart`: an optional `onPickContact` callback renders a trailing `IconButton` (`Icons.contacts_outlined`, 48 dp, tooltip and semantics "Pick from contacts"). `borrower_form.dart` wires it: it sets `_phone.text` to the national display, and sets the name only when `_name.text.trim().isEmpty`. The existing listener runs the duplicate check.

*2. Borrower location*
- `domain/models/borrower.dart` gains `BorrowerLocation? location`.
  - Freezed `BorrowerLocation(lat: double, lng: double, accuracyM: int, capturedAt: DateTime, capturedBy: String, capturedByName: String)`.
  - Coordinates are rounded to 6 dp at capture. They are not money, so `double` is allowed here.
  - The `schemaVersion` stays 1, because the field is optional and older docs read as null.
- `core/location/location_service.dart`: an injectable `LocationService` wrapping geolocator. It returns a sealed `LocationResult` of four kinds:
  - `fix(lat, lng, accuracyM)`;
  - `denied`;
  - `deniedForever`;
  - `servicesOff`;
  - `timeout`.

  It calls `getCurrentPosition(locationSettings: AndroidSettings(accuracy: LocationAccuracy.high, timeLimit: 45s))`. GPS works offline. Accuracy over 100 m is flagged in the UI, and the domain helper is `isPoorAccuracy`.
- **`BorrowerRepository`:**
  - `createBorrower` / `updateBorrower` accept `BorrowerLocation? location` plus a `clearLocation` flag. The owner path's edit diff adds a "Location" change, `none → set (±12 m)` / `set → updated (±8 m)` / `set → removed`, through `ActivityBuilder.borrowerDiff`. Raw coordinates never go into activity text.
  - New `setBorrowerLocation({cid, borrower, BorrowerLocation? location, actor})`: one `WriteBatch` holding `update({location | FieldValue.delete(), updatedAt})` plus a new `borrowerLocationSet` activity. Any member may do this, and it is the **only** borrower write a collector can make.
- **Profile:** a `BorrowerLocationRow` widget in `borrower_profile_view.dart` shows "Saved 2 Dec · ±12 m · by Ravi", or "No location saved".
  - **Directions** goes through `core/platform/maps_launcher.dart`: `https://www.google.com/maps/dir/?api=1&destination=<lat>,<lng>` as an external application, with fallback `geo:<lat>,<lng>?q=<lat>,<lng>`. It sits next to the existing `contact_launcher.dart`.
  - "Set location" / "Update location" goes through `setBorrowerLocation`, for any member.
- **Form:** `borrower_form.dart` gets a `LocationCaptureField`, a new widget showing the state, "Use my current location", Try again, Clear and "Open settings" when permanently denied.

*3. Attachments: data and the offline outbox*
- **Firestore:** `companies/{cid}/attachments/{attachmentId}`, a new top-level company collection.
  - It is **separate from transactions**, which stay immutable.
  - It is one flat collection, so the Reports query and the rules stay simple.
  - Each doc carries `contractId` and `borrowerId`, so screens query by those.
- **Storage object:** `companies/{cid}/attachments/{attachmentId}`, with no extension. The `contentType` metadata is `image/jpeg` or `application/pdf`, plus `customMetadata {cid, attachmentId}`.
- **Write paths, all in the action's batch:**
  - **Record Payment with attachments:** `RecordPaymentCommand` gains `List<NewAttachment> attachments` (≤ 10). Each adds one `attachments` doc op in the **primary** part of the same `ChunkedBatch` as the transaction (≤ 14 ops total). The `paymentRecorded` activity gets `meta.attachments: n`, and **no separate `attachmentAdded` entry** is written for them: one action, one activity doc, per the 9b rule. The same parameter goes on `reversePayment` for the AC "a reversal can carry its own attachments".
  - **Add later** (payment, contract, borrower): `AttachmentRepository.addAttachments(...)` writes one batch of n attachment docs plus **one** `attachmentAdded` activity (`meta.count`, `meta.parentKind`).
  - **Remove** (owner): one batch with `update({removed: true, removedBy, removedByName, removedAt: serverTimestamp, removeReason?})` plus `attachmentRemoved` activity.
  - **Upload done:** the uploader updates `{status: 'uploaded', uploadedAt: serverTimestamp}`. This is not a user action, so no activity is written.
- **Outbox (`core/sync/attachment_outbox.dart`):** a persistent local queue. It is the only code that calls `FirebaseStorage.putFile`.
  - **Enqueue:**
    1. The picker output is processed: images are compressed to ≤ 1600 px long edge, JPEG q80, EXIF stripped; PDFs are size-checked.
    2. The file is copied to `getApplicationSupportDirectory()/attachment_outbox/{attachmentId}`.
    3. An entry `{cid, attachmentId, contentType, sizeBytes, attempts, nextAttemptAt, lastError}` is appended to `attachment_outbox/manifest.json`, written atomically (temp file + rename).
    4. Only then is the Firestore batch committed. If the copy fails, the action shows an error and nothing is written.
  - **Triggers:** app start (after auth and the active company resolve), connectivity regained (`connectivity_plus`), `AppLifecycleState.resumed`, and right after enqueue.
  - **Processing:**
    - One file at a time, serialised by a lock.
    - It first confirms the metadata doc is on the server, via `get(GetOptions(source: Source.server))` exists. That is needed because the Storage rule reads it; if the doc is not there yet, the entry is retried later.
    - Then `putFile(file, SettableMetadata(contentType, customMetadata))`, then the status update.
    - On success, the file **moves** to the view cache `attachment_cache/{attachmentId}`, and the manifest entry is removed.
  - **Backoff:** 30 s → 2 min → 10 min → 30 min (cap), with `nextAttemptAt` persisted. A `permission-denied` or `unauthorized` error is retried 3 times (the rules may not have propagated). After that the entry becomes `failed`, and the UI shows "Upload failed · Retry".
  - **Limit:** uploads run while the process is alive, in the foreground or recently backgrounded. A killed app resumes on its next launch. That satisfies "after an app restart or phone reboot" once the app is opened. **WorkManager background upload is out of scope**; a follow-up can add it.
  - **Sign-out and account deletion:** the outbox is per uid (`attachment_outbox/{uid}/`). Signing out keeps pending files and resumes when the same uid signs in again. Account deletion warns "n files have not uploaded yet" before proceeding.
- **Viewing:** `AttachmentFileCache.open(att)` returns the local `File`, from the outbox, the cache, or `ref.writeToFile` when online. Offline and uncached, it shows "Available when online".
  - Images open in `AttachmentViewerScreen` (`InteractiveViewer`, pinch-zoom).
  - PDFs open with `OpenFilex.open(path, type: 'application/pdf')`. If no viewer app is installed, a message is shown and Share is offered.
  - Share uses `SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType)]))`.
- **Queries** (each needs a composite index):

  | Screen | Query | Index |
  |---|---|---|
  | Contract detail and its payment rows | `attachments.where('contractId', ==).orderBy('clientCreatedAt')`, grouped client-side by `parentKind`/`parentId`, `removed` filtered client-side | (contractId ASC, clientCreatedAt ASC) |
  | Borrower profile | `where('borrowerId', ==).where('parentKind', ==, 'borrower').orderBy('clientCreatedAt')` | (borrowerId, parentKind, clientCreatedAt) |
  | Reports | `where('parentKind', ==, 'transaction').where('removed', ==, false)`, server-first, counted per `txId` in the domain | equality only, merged single-field indexes; no composite needed |

  Reports read all transaction attachments for the company: the metadata only, about 300 bytes per doc. This is acceptable now. Scoping it by `txId`-in chunks is a later optimisation if counts grow past about 10k.

*4. Security rules*
- **`firebase/firestore.rules`:**
  - **Borrowers:** the owner branch is unchanged, plus `validLocation(d.get('location', null))`. A new member branch:

    ```
    member(cid) && onlyChanged(['location', 'updatedAt']) && validLocation(request.resource.data.get('location', null))
    ```

    `validLocation(l)` is `l == null` or all of the following:
    - `keys().hasOnly(['lat', 'lng', 'accuracyM', 'capturedAt', 'capturedBy', 'capturedByName'])`;
    - lat is a number in −90..90 and lng a number in −180..180;
    - `accuracyM` is an int ≥ 0;
    - `capturedAt` is a timestamp;
    - `capturedBy == request.auth.uid` **when the location changed**;
    - `capturedByName` is a string of ≤ 80 characters.
  - **`match /attachments/{attachmentId}`:**
    - **read:** `member(cid)`.
    - **create:** `member(cid)`, and the doc is valid:
      - `parentKind` is one of `transaction`, `contract`, `borrower`;
      - `kind` is one of `image`, `pdf`;
      - `contentType` is one of `image/jpeg`, `application/pdf`, and matches `kind`;
      - `sizeBytes` is an int, 1..10 485 760, and ≤ 3 145 728 for images;
      - `fileName` has ≤ 120 characters, and `caption` is null or has ≤ 80 characters;
      - `storagePath == 'companies/' + cid + '/attachments/' + attachmentId`;
      - `status == 'pending'` and `removed == false`;
      - `createdBy == auth.uid`, `createdAt == request.time`, `clientCreatedAt` is a timestamp, and `deviceId` is present.

      The parent must exist **or** be created in this batch, as `exists() || existsAfter()` on `transactions/{parentId}`, `contracts/{parentId}` or `borrowers/{parentId}`. `contractId` and `borrowerId` must match the parent: `getAfter(parent).data.contractId` for a transaction; the doc id and `.borrowerId` for a contract; the id for a borrower.
    - **update, two branches only:**
      - the uploader marks it uploaded: `resource.data.createdBy == auth.uid`, `onlyChanged(['status', 'uploadedAt'])`, `pending → uploaded`, `uploadedAt == request.time`;
      - an **owner** removes it: `onlyChanged(['removed', 'removedBy', 'removedByName', 'removedAt', 'removeReason'])`, `false → true`, `removedBy == auth.uid`, `removedAt == request.time`, and the reason is null or 1–200 characters.
    - **delete:** `false`.
  - **Activity:**
    - `activityTypes()` adds `attachmentAdded`, `attachmentRemoved` and `borrowerLocationSet`;
    - `anyMemberTypes()` adds `attachmentAdded` and `borrowerLocationSet`;
    - `primaryCategory`: `attachmentAdded` / `attachmentRemoved` → `money` (second category `loans` or `borrowers` per parent), and `borrowerLocationSet` → `borrowers`;
    - `subjectKind` is unchanged: a payment attachment uses `contract` with `meta.txId`.
- **New `firebase/storage.rules`:**

  ```
  rules_version = '2';
  service firebase.storage {
    match /b/{bucket}/o {
      function memberDoc(cid) { return /databases/(default)/documents/companies/$(cid)/members/$(request.auth.uid); }
      function attDoc(cid, id) { return /databases/(default)/documents/companies/$(cid)/attachments/$(id); }
      match /companies/{cid}/attachments/{id} {
        allow read: if request.auth != null && firestore.exists(memberDoc(cid));
        allow create: if request.auth != null && firestore.exists(memberDoc(cid))
          && firestore.get(attDoc(cid, id)).data.createdBy == request.auth.uid
          && firestore.get(attDoc(cid, id)).data.status == 'pending'
          && request.resource.contentType == firestore.get(attDoc(cid, id)).data.contentType
          && request.resource.size <= firestore.get(attDoc(cid, id)).data.sizeBytes + 1024
          && request.resource.size <= 10 * 1024 * 1024;
        allow update, delete: if false;
      }
      match /{all=**} { allow read, write: if false; }
    }
  }
  ```

  Cross-service reads are billed as Firestore reads, about 2 per upload and 1 per download.
- **`firebase/firebase.json`:** add `"storage": {"rules": "storage.rules"}` and the emulator `"storage": {"port": 9199}`.
- **`firestore.indexes.json`:** add the 2 composite indexes from §3.

*5. Reports*
- `domain/reports/report_model.dart`: `CollectionItem.attachmentCount` (int, default 0).
- `ReportRepository` runs Q4, the transaction-attachments query, server-first with the existing cache fallback. The builder fills the counts.
- `xlsx_report_renderer.dart` adds an **Attachments** numeric column on the itemised Collections sheet, and `pdf_report_renderer.dart` adds a narrow "📎 n" column, with a text fallback "n" if the glyph isn't in the bundled font.
- Totals are untouched, and a test asserts it.

*6. UI components (feature `attachments`, new)*
- `features/attachments/data/attachment_repository.dart`
- `features/attachments/application/attachment_providers.dart`:
  - `attachmentsForContractProvider`;
  - `attachmentsForBorrowerProvider`;
  - `outboxStatusProvider(attachmentId)`, a stream from the outbox;
  - `attachmentActionsProvider`.
- `features/attachments/presentation/widgets/`:
  - `attachment_picker_sheet.dart`: Take photo / Choose from gallery / Choose PDF, an optional caption, and the masked-Aadhaar hint when the parent is a borrower;
  - `attachment_strip.dart`: thumbnails, PDF tiles, a "+ Add" tile and a 10-cap counter;
  - `attachment_tile.dart`;
  - `attachment_status_pill.dart`: Waiting to upload (amber + `cloud_upload_outlined`), Uploaded (no pill), Upload failed · Retry (terracotta + `error_outline`), and "Waiting for upload from {name}'s phone" for others' pending files;
  - `remove_attachment_dialog.dart`;
  - `attachment_count_badge.dart`: a paperclip and tabular count.
- `features/attachments/presentation/screens/attachment_viewer_screen.dart`
- **Integration points:**
  - `record_payment_sheet.dart`: an Attachments row above the confirm footer;
  - `payment_ledger_list.dart` / `past_payments_section.dart` `_PaymentRow`: a paperclip count and an "Attachments" action in the row's menu;
  - `contract_detail_screen.dart` and `borrower_profile_view.dart`: an "Attachments" section with an `AttachmentStrip`;
  - `activity_visuals.dart`: icons and labels for the 3 new types.
- **Tokens:** all from `app_theme.dart`. Add `AppSizes.attachmentThumb = 72` if no suitable token exists, and never hard-code it.

**Component Breakdown:**

| Component | Responsibility | Owner (skill) | Depends On |
|-----------|---------------|-------|------------|
| Domain + models | `BorrowerLocation`, `Attachment` + enums, new `ActivityType`s and builder factories, phone normalisation, attachment validators, outbox backoff state machine | `kani-orchestrator:role-ui-team` | none |
| Rules + indexes + config | `firestore.rules` delta, new `storage.rules`, `firebase.json` storage + emulator, 2 indexes, rules tests for both | `kani-orchestrator:role-database-admin` | Domain (field names) |
| Android platform | Kotlin contact picker channel, location permissions in the manifest, merged-manifest permission audit, package adds | `kani-orchestrator:role-ui-team` | none |
| Borrower contact + location | `ContactPicker`, `LocationService`, `MapsLauncher`, repository location writes, form field, profile row | `kani-orchestrator:role-ui-team` | Domain, Android platform, Rules |
| Attachment data + outbox | `AttachmentRepository`, `AttachmentOutbox`, `AttachmentFileCache`, payment and reversal command integration | `kani-orchestrator:role-ui-team` | Domain, Rules |
| Attachment UI | picker sheet, strip, viewer, status pill, remove dialog, 4 integration points, activity visuals | `kani-orchestrator:role-ui-team` | Attachment data + outbox |
| Reports column | `attachmentCount` in the model, repository query, XLSX and PDF columns | `kani-orchestrator:role-ui-team` | Attachment data |
| Content | privacy policy (web + in-app), checklist §8a / §4, CLAUDE.md rules | `kani-orchestrator:role-ui-team` | all |

**API Contracts:** none; there is no backend. The platform channel contract:

Channel: `com.nordicledger.app/contact_picker`, method `pickPhone`, no args.
Response (success):
```json
{ "name": "string|null", "number": "string" }
```
Response (cancelled): `null`. Error codes: `no_activity` and `query_failed` (the UI shows "Couldn't read that contact. Type the number instead.").

**Data Models:**

Collection: `companies/{cid}/borrowers/{id}`, new optional field:
- `location`: map | absent:
  - `lat`: number;
  - `lng`: number;
  - `accuracyM`: int;
  - `capturedAt`: timestamp;
  - `capturedBy`: string (uid);
  - `capturedByName`: string.

Collection: `companies/{cid}/attachments/{attachmentId}` (uuid v4, client id). Freezed `Attachment`.

| Field | Type | Notes |
|---|---|---|
| `parentKind` | string | `transaction` \| `contract` \| `borrower` |
| `parentId` | string | tx, contract or borrower id |
| `contractId` | string? | set for `transaction` and `contract` parents |
| `borrowerId` | string | always |
| `txId` | string? | `transaction` parent only; mirrors `parentId` |
| `kind` | string | `image` \| `pdf` |
| `contentType` | string | `image/jpeg` \| `application/pdf` |
| `fileName` | string | ≤ 120; original PDF name, or `Photo 2026-12-02 14:05.jpg` |
| `sizeBytes` | int | after compression |
| `caption` | string? | ≤ 80 |
| `storagePath` | string | `companies/{cid}/attachments/{id}` |
| `status` | string | `pending` \| `uploaded` (the outbox-local `failed` is never stored) |
| `uploadedAt` | timestamp? | server time |
| `removed` | bool | soft-hide |
| `removedBy`, `removedByName`, `removedAt`, `removeReason` | | owner remove only |
| `createdBy`, `createdByName` | string | the `recordedBy` equivalent per CLAUDE.md |
| `createdAt` | timestamp | serverTimestamp |
| `clientCreatedAt` | timestamp | ordering, works offline |
| `deviceId` | string | |
| `schemaVersion` | int | 1 |

Local (device only): `attachment_outbox/{uid}/manifest.json` plus files; `attachment_cache/{attachmentId}`.

Activity: new types and their payload:

| Type | Categories | Who can write | Payload |
|---|---|---|---|
| `attachmentAdded` | `money` + `loans` / `borrowers` | any member | `meta: {count, parentKind, txId?}`, subject contract or borrower |
| `attachmentRemoved` | `money` + … | owner | `reason?`, `meta: {attachmentId, fileName, parentKind}` |
| `borrowerLocationSet` | `borrowers` | any member | `changes: [{field: 'Location', before, after}]` |

**Non-Functional Requirements:**
- **Security:**
  - Storage and Firestore rules both gate on membership.
  - The Storage create is bound to a pending metadata doc by the same uid, with content type and size matching. There is no Storage update or delete.
  - Clients cannot change `storagePath`.
  - EXIF is stripped from photos.
  - The outbox files live in app-private storage (not shared/external).
  - Merged manifest audit: **must not contain** `READ_CONTACTS`, `CAMERA`, `READ_EXTERNAL_STORAGE`, `READ_MEDIA_IMAGES`, `ACCESS_BACKGROUND_LOCATION` or `REQUEST_INSTALL_PACKAGES`. Add `tools:node="remove"` for any a plugin injects, and add a CI-able test script (`tool/check_manifest_permissions.dart`) that runs on `build/app/intermediates/merged_manifests/release/AndroidManifest.xml`.
  - **Must contain** `ACCESS_FINE_LOCATION` and `ACCESS_COARSE_LOCATION`.
- **Error handling:**
  - picker cancel → no-op;
  - contact query failure → a snackbar asking the user to type the number;
  - location `denied` / `deniedForever` / `servicesOff` / `timeout`, each with its own copy and action;
  - oversize or wrong type → an inline message in the picker sheet;
  - outbox copy failure → the action is aborted with an error;
  - upload failure → a retry with backoff, then "Upload failed · Retry";
  - viewing offline and uncached → "Available when online".
  - The 10-per-item cap is enforced in the UI and repository; the rules can't count, which is accepted.
- **Performance:**
  - image compression runs on the plugin's native thread, so it's off the UI isolate;
  - uploads go one at a time to spare mobile data;
  - thumbnails are rendered with `cacheWidth: 144` from the local file;
  - contract and borrower queries are bounded by the parent;
  - the Reports query is metadata-only;
  - APK growth is estimated at +3–5 MB, and the Tester records the actual figure.
- **Batch ordering (memory):** the payment and attachment docs sit in the primary chunk of one batch. The attachment rule's `existsAfter(transaction)` reads in-batch state, so it doesn't depend on another batch landing first.
- **Deploy order (user action, before installing the build):**
  1. Firebase console → Storage → create the default bucket. **Done 2026-12-02, in `us-east1`, the no-cost tier.** The privacy policy states that files are stored in the US.
  2. Deploy with `firebase deploy --only firestore:rules,firestore:indexes,storage`.
  3. Install the build.

**Assignable Tasks (next free number: 32):**

| # | Task Name | Owner (skill) | Depends On |
|---|-----------|-------|------------|
| 32 | **Domain:**<br>- `BorrowerLocation` on `Borrower`;<br>- `Attachment` model + enums (`AttachmentParentKind`, `AttachmentKind`, `AttachmentStatus`), JSON lowercase;<br>- `ActivityType` += `attachmentAdded`, `attachmentRemoved`, `borrowerLocationSet` (category map, `anyMember`);<br>- `ActivityBuilder.attachmentAdded` / `attachmentRemoved` / `borrowerLocationSet`, and "Location" in `borrowerDiff` (no raw coordinates);<br>- `IndianPhone` contact-number normalisation (`+91`, `0091`, `91`, `0`, separators);<br>- `domain/attachments/attachment_rules.dart`: allowed types, size caps 3 MB image / 10 MB PDF, max 10 active, caption ≤ 80, file-name synthesis;<br>- `domain/attachments/outbox_backoff.dart`: next attempt and the failed-after-3-denials state.<br>Tests: 100% branch coverage on the new domain, and JSON round-trips. | `kani-orchestrator:role-ui-team` | none |
| 33 | **Rules, config and tests:**<br>- the `firestore.rules` delta (borrower member-location branch + `validLocation`; `attachments` create/update/delete; activity types);<br>- new `storage.rules`;<br>- `firebase.json` storage + emulator 9199;<br>- 2 composite indexes.<br>Tests: `sprint10_attachments.test.js` (owner/collector/non-member × create/read/upload-mark/remove/delete; parent missing; parent created in the same batch; mismatched `contractId`/`borrowerId`; wrong `storagePath`; collector remove denied; collector location-only update allowed and collector name change denied) and `sprint10_storage.test.js` (member upload with a matching pending doc allowed; non-member, no doc, other uid's doc, wrong content type, oversize, overwrite and delete denied; member read allowed, non-member denied). Update the vitest config for the storage emulator. | `kani-orchestrator:role-database-admin` | Task 32 (field names) |
| 34 | **Android platform + packages:**<br>- add the 7 packages from the table;<br>- `ContactPickerHandler.kt` + `MainActivity` registration;<br>- `core/platform/contact_picker.dart` (interface, channel impl, provider);<br>- manifest `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION`;<br>- `tool/check_manifest_permissions.dart` (forbidden/required lists above) run on a release build; `tools:node="remove"` for anything forbidden.<br>Verify `flutter build apk --release` and record the APK size delta. | `kani-orchestrator:role-ui-team` | none |
| 35 | **Borrower contact + location:**<br>- `PhoneField.onPickContact`, wired in `borrower_form.dart` (name filled only if empty; duplicate check runs);<br>- `core/location/location_service.dart` (sealed results, 45 s timeout, injectable);<br>- `LocationCaptureField`;<br>- `BorrowerRepository` create/update with location + `setBorrowerLocation` (any member, own activity);<br>- `BorrowerLocationRow` on the profile with Directions through `core/platform/maps_launcher.dart`, and Set/Update for any member.<br>Widget tests at compact and expanded widths and at 1.3×: picked number fills and normalises; name not overwritten; cancel is a no-op; invalid picked number shows the error; each location result state; poor accuracy warning; collector sees Set location but no Edit borrower. Repository tests (`fake_cloud_firestore`): exactly one activity per location write, none for a no-op. | `kani-orchestrator:role-ui-team` | Tasks 32, 33, 34 |
| 36 | **Attachment data + outbox:**<br>- `AttachmentRepository` (watch by contract / borrower, `addAttachments`, `remove`, `markUploaded`);<br>- `core/sync/attachment_outbox.dart` (atomic manifest, per-uid dir, triggers, serialised processing, server-existence precheck, backoff, failed state, `retry(id)`, `pendingCount`);<br>- `AttachmentFileCache` (outbox → cache → `writeToFile`);<br>- `ImageCompressor` wrapper (injectable);<br>- `RecordPaymentCommand.attachments` and `ReversePaymentCommand.attachments`, as ops in the primary chunk + `meta.attachments`;<br>- outbox start in bootstrap after auth/company resolve;<br>- the account-deletion pending-files warning.<br>Tests: the outbox against a fake `StorageGateway` and a fake clock (enqueue survives a "restart" by re-reading the manifest; order; backoff times; denied ×3 → failed; retry; doc-not-on-server defers); a payment with 3 attachments writes 1 tx + 3 attachment docs + 1 activity in one commit; add-later writes n docs + 1 activity; remove writes the update + 1 activity; copy failure writes nothing. | `kani-orchestrator:role-ui-team` | Tasks 32, 33 |
| 37 | **Attachment UI:**<br>- the picker sheet (3 sources, caption, Aadhaar hint for borrowers, inline validation), strip, tile, status pill, count badge, viewer screen (pinch-zoom), PDF open through `open_filex` with a share fallback, share, owner remove dialog;<br>- integration in the Record Payment sheet (dialog/side sheet on expanded), the payment rows (count + menu action), contract detail and borrower profile;<br>- `activity_visuals.dart` for the 3 new types.<br>Widget tests at compact and expanded widths and at 1.3×: add flow per source (fakes); 10-cap disables Add; collector has no Remove; others' pending shows "Waiting for upload from {name}'s phone"; failed shows Retry; offline uncached shows "Available when online"; status never colour-only. | `kani-orchestrator:role-ui-team` | Task 36 |
| 38 | **Reports attachment column:**<br>- `CollectionItem.attachmentCount`;<br>- `ReportRepository` Q4 (server-first, cache fallback flag shared);<br>- the builder;<br>- the XLSX "Attachments" column on the itemised sheet and the PDF column.<br>Tests: counts exclude removed; reversal items count their own attachments; totals unchanged (the PDF == XLSX == preview parity test still passes); XLSX cell is numeric. | `kani-orchestrator:role-ui-team` | Tasks 32, 36 |
| 39 | **Content:**<br>- privacy policy (`firebase/hosting/public/privacy/index.html` + `legal_screen.dart` `privacySections`, identical headings; covers attachments in Cloud Storage, on-tap location capture, single-contact picker, retention like company records);<br>- checklist §8a: add Photos, Files and docs, Precise location; fix the "Not collected" line;<br>- checklist §4 listing copy; deploy-order note (bucket → rules → build);<br>- CLAUDE.md: "files go through `AttachmentOutbox` only; attachment metadata is written in the action's batch; transactions stay immutable".<br>The parity test must still pass. | `kani-orchestrator:role-ui-team` | Tasks 35, 37, 38 |
| 40 | **Landscape camera cutout (added 2026-12-02).**<br>Root cause: `android/app/src/main/res/values/styles.xml` sets `android:windowLayoutInDisplayCutoutMode=shortEdges` on `LaunchTheme` only. `NormalTheme`, the theme in use after the first frame, uses the default mode, which letterboxes landscape beside the cutout.<br>- Set the mode on `NormalTheme` in every `values*` variant (`values`, `values-night`, `values-v31`, `values-night-v31`). Use `shortEdges`; if the device check still shows a strip on a long-edge cutout, use `always`.<br>- Audit the safe-area handling: `core/widgets/adaptive_scaffold.dart` (SafeArea around the rail and body, left and right insets in landscape), the adaptive sheets and dialogs, and any full-screen route. Content must use `MediaQuery.paddingOf` / `SafeArea` and never sit under the cutout.<br>- Keep the token backgrounds (`background` / `surface`) drawn into the inset area.<br>Tests: widget tests at a landscape size with `MediaQueryData(padding: EdgeInsets.only(left: 48), viewPadding: …)` for the Dashboard (compact and expanded) and the borrower list-detail. Assert the rail and first content are offset by ≥ 48 and the scaffold background fills x = 0. On a device or emulator with a cutout (Pixel 9 Pro), check both landscape rotations. | `kani-orchestrator:role-ui-team` | none |
| 41 | **Emulator findings (2026-12-03):**<br>- **F2:** `LocationService`: declining the Play-services Location Accuracy dialog must not map to `servicesOff` when device location is on. Use `Geolocator.isLocationServiceEnabled()` to tell them apart, and fall back to `forceLocationManager: true` / a GPS-only fix, or show "Couldn't get a precise fix. Try again." instead of "Turn on location".<br>- **F3:** the Activity detail route/pane has no horizontal page margin on compact (content at x = 0); restore the standard compact margin (`AppSpacing.md`) without breaking the expanded 40/60 pane or the landscape-cutout insets (Task 40).<br>- **F4:** the Settings sync card counts outbox items (`pendingUploadCountProvider`): "n files waiting to upload" (and failed count) instead of "All changes synced" while files are queued.<br>- **F5:** on outbox start (app start / sign-in), entries in the `failed` state get one automatic retry (reset the denial count), so a fixed server-side problem recovers without a manual tap; still no infinite loop.<br>Tests for each. | `kani-orchestrator:role-ui-team` | none |
| 42 | **Attachments while creating a loan (user request 2026-12-03):** an Attachments field (same `PendingAttachmentsField` / picker sheet as Record Payment, max 10) on the New loan screen and the Existing loan (onboarding) screen. Files are saved as `parentKind: contract` attachments in the **same commit** as the contract (rules allow `existsAfter(contract)`), and `loanCreated` / `loanOnboarded` activity gets `meta.attachments: n` (no separate `attachmentAdded`). Respect the batch budgets: daily-loan create ≤ 450 ops with 10 attachments, and the onboarding batch-1 budget (reserve the ops or put attachment docs in the primary chunk; prove with tests). Files go through `commitWithAttachments` / the outbox; cancelling the screen discards prepared files. Rollover is out of scope. Tests: create with 2 attachments → contract + installments + 2 attachment docs + 1 activity with `meta.attachments: 2`; onboarding with attachments within budget; rules replay of the exact maps. | `kani-orchestrator:role-ui-team` | none |


### Addendum 2026-12-03 (b): Interest loans, Phase 1 (Technical Design)

**Tech Stack Detected:**
- Flutter 3.41.9 / Dart 3.11.5 on Android.
- Riverpod 3 (code-gen), freezed 3, go_router 17.
- `cloud_firestore` 7.1 offline (`WriteBatch`, `ChunkedBatch`), with rules tests in vitest + `@firebase/rules-unit-testing`.
- The pure-Dart ledger engine in `lib/domain/ledger/` (about 3,000 lines, 100% branch coverage).
- Stitch MCP for designs (project `7509627548686012595`).

**Architecture Decision:**

*1. A second engine behind a `kind` discriminator. The existing engine is not touched.*
- `Contract.kind`: `upfront` (default; absent in existing docs means upfront) or `interest`.
- `projectContract` stays exactly as it is for upfront loans.
- New `lib/domain/ledger/interest_projection.dart`:
  - `InterestProjection projectInterestLoan({contract, transactions, events, today})`;
  - `ContractProjection toContractProjection(InterestProjection)`: an **adapter**, so the dashboard, calendar, overdue tracker, notifications and borrower summary keep consuming `ContractProjection` unchanged.
- A single router `projectAny(contract, installments, transactions, events, today)` in `ledger.dart` picks the engine by `kind`. All 4 call sites switch to it:
  - `ledger_providers.dart:98`;
  - `contract_providers.dart:161`;
  - `onboarding_draft.dart:170` (upfront only, unchanged);
  - `rollover_repository.dart:129` (upfront only in Phase 1, guarded).

*2. Periods. Generated for both loan types by `schedule_generator.dart`:*
- `Frequency` += `semiMonthly`, `custom`. Values are serialised lowercase: `semimonthly`, `custom`.
- `SchedulePrefs` += `monthDays` (exactly 2, each 1–31, distinct, sorted) and `everyNWeeks` (1–8).
- `nextDueDate`:
  - **semiMonthly:** the next date after `after` whose day is one of `monthDays`. Each day is clamped to the month length, so 31 becomes 30 or 28/29. If clamping makes both days land on the same date, they collapse into a single due date.
  - **custom:** the first due date is on `prefs.weekday`, then each step adds `7 × everyNWeeks` days.
- Upfront loans use these through the existing `generateSchedule`, so installment docs work as today.

*3. Interest replay. Deterministic and pure. Money in paise; interest rounded to whole rupees.*
- Periods `k = 1..`: due dates `d_k` from the schedule generator, starting at `firstDueOnOrAfter(firstDueDate)`. Period k covers `(d_{k-1}, d_k]`, with `d_0 = disbursedOn`.
- **Opening principal** `P_k` = principal after every timeline item dated `≤ d_{k-1}` (for k = 1, items dated `≤ disbursedOn`, so the sanctioned amount).
- **Interest** `I_k = roundHalfUpToRupee(rateBps(k) × P_k / 10000)`. It is due in full on `d_k` (Gate 1 answer 1).
- `rateBps(k)` = the latest `rateChange` event (not reversed) with `effectiveFrom ≤ d_k`; otherwise `contract.interestRateBps`.
- **Fixed style:** principal part `Q_k = min(principalPerPeriod, P_k − principal parts already scheduled and unpaid)`. The last period takes the remainder.
- **Timeline:** one merged, sorted list, ordered by `(date, clientRecordedAt, id)`:
  - transactions: `payment`, `reversal`, `waiver`, and `disbursement` (ignored for allocation), each at `paidOn`;
  - events from the new `contractEvents` collection, each at its action date (the IST date of `clientRecordedAt`).
- **Allocation of a payment of A on date t** (current period c = the first k with `d_k ≥ t`):
  1. overdue interest (periods with `d_k < t`, not waived or deferred), oldest first;
  2. `I_c`;
  3. fixed style: overdue principal parts oldest first, then `Q_c`;
  4. remaining principal;
  5. deferred interest, only once principal is 0.

  Anything left after step 5 becomes `excess` (a flag, as today; the write path refuses it, so it only happens with concurrent offline payments).
- **Reversal:** removes the reversed payment from the timeline, and the replay recomputes everything after it.
- **Waiver tx** (owner early closure): allocated like a payment but flagged non-cash. The split is reported as `interestWaived` / `principalWaived`.
- **Events:**
  - `interestWaive{periodDueDate}`: the unpaid interest of that period becomes 0 from the action date. Paid parts stay paid.
  - `interestCapitalise{periodDueDate}`: unpaid interest of that period moves into principal on the action date, so it affects the opening principal of periods starting after that date.
  - `interestDefer{periodDueDate}`: that period's unpaid interest is excluded from overdue and from allocation steps 1–2, and becomes payable only at step 5 or at payoff.
  - `rateChange{effectiveFrom, rateBpsBefore, rateBpsAfter}`: applies to periods with `d_k ≥ effectiveFrom`.
  - `eventReversal{reversesEventId}`: removes that event.

  All events are immutable. A second action on the same period is invalid in the UI; the engine applies the first non-reversed one and ignores later duplicates.
- **Period generation horizon:** continues until `max(today, last timeline date)` plus the next upcoming period. It stops at **closure**: principal 0, no unpaid or deferred interest, and no unpaid principal part. The closing date is the date of the item that cleared it.
- **Status per period:** `paid`, `partial`, `overdue` (`d_k < today` and unpaid > 0), `upcoming`, `waived`, `capitalised`, `deferred`. `daysOverdue` counts from the oldest overdue period.
- **Payoff on date t:** principal + unpaid interest of all periods with `d_k ≤ d_c`, including the full `I_c` for the current period (Gate 1 answer and foreclosure AC) + deferred interest + (fixed style) unpaid principal parts, which are already part of principal.
- **`InterestProjection` exposes:**
  - `periods` (date, opening, rateBps, interest, principalPart, paidInterest, paidPrincipal, status, daysOverdue, eventLabels);
  - `principalOutstanding`, `interestDueToDate` (unpaid, not waived; includes deferred), `overdueInterest`, `overduePrincipalParts`;
  - `interestCollected`, `principalCollected`, `interestWaived`, `principalWaived`, `interestCapitalised`;
  - `nextDue` (date + amount);
  - `payoff(t)`;
  - `previewAllocation(amount, t)` → `{interest, principal, deferred, principalAfter, refusedOver}`, used by the Record Payment sheet;
  - `rateHistory`;
  - `excess`;
  - `isClosedBy(t)`.
- **Adapter to `ContractProjection`:**

  | Field | Value |
  |---|---|
  | `rows` | one `ProjectedRow` per period: `installmentId: null`, `kind: null`, `isExtension: false`, `due = I_k + Q_k`, `paid` = allocated, status mapped (waived/capitalised → paid with 0 due; deferred → upcoming) |
  | `outstanding` | `principalOutstanding + interestDueToDate` (Gate 1 answer 4) |
  | `overdueAmount` | `overdueInterest + overduePrincipalParts` |
  | `totalPaid` | cash collected |
  | `clearedBps` | principal repaid / sanctioned |
  | `maturityDate` | open-ended: next due; fixed: projected last period |

  UI must not offer **Reschedule** on interest-loan rows (`installmentId == null`); the calendar and overdue Reschedule button is hidden for `kind == interest`.
- **Performance:** the projection is memoised per contract exactly as `ledger_providers` does today, keyed on contract + transactions + events + today. Benchmark test: 200 interest loans × 1 year daily under 50 ms in the Dart VM.

*4. Portfolio metrics.*
- The `portfolio_metrics.dart` "excess" detector (line 794: `totalPaid + totalWaived − sanctioned`) **skips interest loans**, which legitimately collect more than sanctioned, and uses `InterestProjection.excess` instead.
- New `PortfolioMetrics.interestEarned` (Σ `interestCollected` in the window) and `principalRecovered`.

*5. Writes (all `WriteBatch`, offline, one activity doc per user action).*
- **Create interest loan:** one batch: the contract doc (kind `interest`, no installment docs), the disbursement tx, the `loanCreated` activity (meta: `kind`, `rateBps`, `style`), and any attachments (Task 42 path).
  - `upfront*` fields hold the processing fee: `netDisbursed = sanctioned − fee`.
  - `installmentPaise` = the first period's due (I_1 + Q_1); `baseInstallmentCount` = the fixed-style period count, or 0 for open-ended. Both are informational only.
- **Record payment:** the existing `RecordPaymentCommand`. For `kind == interest` the repository validates `amount ≤ payoff(paidOn)` (refuses otherwise with the payoff figure) and closes the contract when `previewAllocation` reports closure. The activity entry gets `meta.interest` / `meta.principal` (an informational snapshot; reports use the replay).
- **Owner actions:** new `ContractEventRepository`:
  - `changeRate`, `waiveInterest`, `capitaliseInterest`, `deferInterest`, `reverseEvent`;
  - each is one batch: the event doc plus one activity (`interestRateChanged`, `interestWaived`, `interestCapitalised`, `interestDeferred`; a reversal writes the matching type with `meta.reversal: true`);
  - owner only, in the repository and the rules.
- **Foreclosure:** the Close loan chip pays `payoff(today)`. Settling for less uses the existing owner `waiver` tx; the replay splits it.
- **Ledger providers** load `contractEvents` for the active company with the same listener pattern as transactions (one query, `where contractId in active set` in chunks of 30, or a whole-collection listener; small collection).

**Component Breakdown:**

| Component | Responsibility | Owner (skill) | Depends On |
|-----------|---------------|-------|------------|
| Stitch designs | 6 screens in project `7509627548686012595`, built from existing screens: loan-type choice + interest form (from `f36436582a…`), interest Record Payment (from `5988bcf9…`), interest loan detail + period timeline + rate history (from `ddedee0a…`), owner action sheet, rate-change dialog, dashboard Interest earned line (from `895c6b84…`) | `kani-orchestrator:role-ui-team` | none |
| Domain models + frequencies | `ContractKind`, contract fields, `ContractEvent` model, `Frequency.semiMonthly/custom` + generator, `ActivityType` += 4 | `kani-orchestrator:role-ui-team` | none |
| Interest engine | `interest_projection.dart`, adapter, `projectAny`, metrics changes | `kani-orchestrator:role-ui-team` | Domain models |
| Rules + tests | contracts `kind` branch, `contractEvents`, activity types, indexes | `kani-orchestrator:role-database-admin` | Domain models |
| Write paths | create, payment validation/closure, `ContractEventRepository`, providers loading events | `kani-orchestrator:role-ui-team` | Engine, Rules |
| UI: create + frequencies | loan type toggle, interest form + preview, semi-monthly/custom pickers for both types | `kani-orchestrator:role-ui-team` | Stitch, Write paths |
| UI: payment + detail + owner actions | interest Record Payment sheet, receipt text, interest loan detail, timeline, rate history, action sheet, rate dialog | `kani-orchestrator:role-ui-team` | Stitch, Write paths |
| Dashboard / reports / activity | Interest earned line, Reschedule hidden for interest rows, reports split (model, builder, PDF, XLSX), activity visuals | `kani-orchestrator:role-ui-team` | Engine, Write paths |

**API Contracts:** none (no server). The engine's public Dart API is listed in §3 above.

**Data Models:**

Collection `companies/{cid}/contracts/{id}`. New and changed fields:
- `kind`: string, `upfront` | `interest`. Absent means upfront.
- `interestRateBps`: int, 1–5000 (0.01%–50.00%) per period. The initial rate; changes are events.
- `repaymentStyle`: string, `openEnded` | `fixedPrincipal` (interest only).
- `principalPerPeriodPaise`: int > 0 (fixed style only).
- `frequency`: string, gains `semimonthly` | `custom`.
- `scheduleMonthDays`: list of 2 ints (semi-monthly).
- `everyNWeeks`: int 1–8 (custom); the existing `preferredWeekday` is required for custom.
- For interest loans the existing fields mean:
  - `upfrontMode` / `upfrontInput` / `upfrontPaise`: the processing fee;
  - `installmentPaise`: the first due;
  - `baseInstallmentCount`: ≥ 0 (0 = open-ended).

Collection `companies/{cid}/contractEvents/{id}` (new, uuid v4, immutable):
- `contractId`, `borrowerId`: string.
- `type`: `rateChange` | `interestWaive` | `interestCapitalise` | `interestDefer` | `eventReversal`.
- `periodDueDate`: civil date (waive, capitalise, defer).
- `effectiveFrom`: civil date (rateChange).
- `rateBpsBefore`, `rateBpsAfter`: int (rateChange).
- `reversesEventId`: string (eventReversal).
- `reason`: string ≤ 200 (required for waive and for reversal); `note`: string ≤ 200 optional.
- `recordedBy`, `recordedByName`, `recordedAt` (serverTimestamp), `clientRecordedAt`, `deviceId`, `schemaVersion`.

Activity types (new): `interestRateChanged`, `interestWaived`, `interestCapitalised`, `interestDeferred`. Category `money`; owner only.

Index: `contractEvents (contractId ASC, clientRecordedAt ASC)`.

**Non-Functional Requirements:**
- **Security:**
  - Rules: `contractEvents` create requires owner, `recordedBy == uid`, `recordedAt == request.time`, a valid shape per type, an existing contract of `kind == 'interest'` (`get()`), and an activity doc of the matching type in the same batch (`existsAfter`, as the 9b pattern allows).
  - update and delete are false; read is member.
  - The contracts create branch for `kind == 'interest'` validates rate, style, fee, frequency config and `baseInstallmentCount ≥ 0`.
  - The upfront branch also accepts the new frequencies.
  - Payments stay any-member.
  - The rules can't check the payoff (it is replay-derived). The UI and repository enforce it, and the engine flags any excess, the same trust model as today.
- **Error handling:**
  - overpayment shows "The most this loan can take today is ₹X (payoff)";
  - a rate change dated in the past shows an inline error;
  - an action on a period that isn't overdue is unavailable;
  - offline actions queue as with other owner actions.
- **Performance:** memoised replay with a benchmark test; there are no new reads beyond the `contractEvents` listener.
- **Determinism:** the engine depends only on its inputs. The ordering key `(date, clientRecordedAt, id)` is total.
- **Compatibility:** every existing test passes unchanged, and contracts without `kind` behave exactly as today.

**Assignable Tasks (next free number: 43):**

| # | Task Name | Owner (skill) | Depends On |
|---|-----------|-------|------------|
| 43 | **Stitch designs.** In project `7509627548686012595` (design system Nordic Ledger), use the Stitch MCP (`edit_screens` / `generate_variants` from the base screens listed in the Component table, or `generate_screen_from_text` with the design-system tokens from CLAUDE.md) to create 6 mobile screens:<br>(a) New loan with a type toggle "Upfront interest / Interest per period", the interest form (rate % per period, repayment style, processing fee, frequency including semi-monthly date pair and custom every-N-weeks weekday) and the 3-period preview;<br>(b) Record Payment for an interest loan (interest due now, principal outstanding, chips, live split);<br>(c) interest loan detail (header tiles: principal outstanding, rate, interest collected, principal repaid; period timeline with statuses; rate history);<br>(d) owner action sheet on an overdue period (Waive / Add to principal / Defer / Keep);<br>(e) rate change dialog;<br>(f) dashboard with the Interest earned line.<br>Respect the locked tokens: terracotta overdue, no amber/terracotta adjacency, tabular figures, no mock-error copy. Record the screen IDs in this addendum's design table. **Do not change existing screens.** | `kani-orchestrator:role-ui-team` | none |
| 44 | **Domain models + frequencies:**<br>- `ContractKind`, `RepaymentStyle` enums and the contract fields from Data Models (freezed/JSON, backward compatible: absent `kind` = upfront);<br>- `ContractEvent` model + `ContractEventType`;<br>- `Frequency.semiMonthly` / `custom` + `SchedulePrefs.monthDays/everyNWeeks` + `nextDueDate`/`generateSchedule` support (month-end clamp, collapse duplicates);<br>- `ActivityType` += 4 (+ `primaryCategory`, `anyMember` false) and `ActivityBuilder` factories;<br>- validators (rate 1–5000 bps, monthDays, everyNWeeks, principalPerPeriod);<br>- `FirestorePaths.contractEvents`;<br>- converters.<br>Tests: 100% branch, JSON round-trips, generator cases (31st in Feb/Apr, 1 + 16, custom 2-week Monday, upfront schedule with semi-monthly). | `kani-orchestrator:role-ui-team` | none |
| 45 | **Interest engine:** `lib/domain/ledger/interest_projection.dart` implementing §3 exactly (periods, opening principal, rounding, timeline order, allocation order 1–5, events, reversal, closure, payoff, `previewAllocation`, statuses, rate history, excess) + `toContractProjection` adapter + `projectAny` router in `ledger.dart` + `portfolio_metrics` changes (skip interest loans in the excess detector; `interestEarned`, `principalRecovered`).<br>Tests (100% branch):<br>- the Section 1 reference table exactly;<br>- payment before the first due; payment on the due date;<br>- 2 missed periods, then a big payment;<br>- waive, capitalise and defer each, plus reversal of each;<br>- a rate change mid-loan (2% → 1.5%) and a reversal of it;<br>- fixed style with overdue principal parts and the last-period remainder;<br>- semi-monthly and custom periods;<br>- foreclosure payoff in mid-period; owner waiver settle-for-less split;<br>- back-dated late payment re-split; overpayment excess;<br>- closure stops periods;<br>- adapter field mapping;<br>- benchmark (200 loans × 365 daily periods < 50 ms). | `kani-orchestrator:role-ui-team` | Task 44 |
| 46 | **Rules + indexes + rules tests:**<br>- the contracts create branch for `kind == 'interest'`, and new frequencies on both branches;<br>- `match /contractEvents/{id}` as in NFR Security;<br>- activity types += 4 (owner only);<br>- index `contractEvents (contractId, clientRecordedAt)`;<br>- `firebase/test/sprint11_interest.test.js`: every event type × owner/collector/non-member, the bad shapes, the event without its activity denied, the event on an upfront contract denied, immutability, the interest contract create allowed/denied matrix, and upfront semi-monthly/custom creates allowed.<br>Deploy after Gate: rules + indexes before the first build that writes them. | `kani-orchestrator:role-database-admin` | Task 44 |
| 47 | **Write paths + providers:**<br>- `ContractRepository.createInterestLoan` (one batch: contract, disbursement, activity, attachments);<br>- upfront create accepts semi-monthly/custom;<br>- `PaymentRepository.recordPayment` for interest loans (payoff check via engine, close on clearance, `meta.interest/principal`);<br>- the foreclosure waiver path for interest loans;<br>- `ContractEventRepository` (5 operations, owner check, one activity each);<br>- `ledger_providers` loads `contractEvents` and routes through `projectAny` (memo key includes events);<br>- providers `interestProjectionProvider(contractId)` and `payoffProvider(contractId)`.<br>Tests (`fake_cloud_firestore`): one batch per action, exact maps; overpayment refused with nothing written; closure write; events + activity together; the memo invalidates on a new event. | `kani-orchestrator:role-ui-team` | Tasks 45, 46 |
| 48 | **UI: create + frequencies** per Stitch (a):<br>- the loan type toggle on New loan (upfront flow unchanged);<br>- the interest form;<br>- the processing fee using the existing Flat/% control;<br>- repayment style + principal-per-period with period count and last date;<br>- the 3-period preview;<br>- semi-monthly (two date chips) and custom (every N weeks + weekday) selectors on **both** loan types.<br>Widget tests at compact/expanded and 1.3×. | `kani-orchestrator:role-ui-team` | Tasks 43, 47 |
| 49 | **UI: payment + detail + owner actions** per Stitch (b)–(e):<br>- the interest Record Payment sheet (interest due now, principal, chips Interest only / Interest + principal / Close loan, live split from `previewAllocation`, payoff refusal message);<br>- receipt text with the split;<br>- the interest loan detail screen (tiles, period timeline with all statuses, colour + label, rate history, owner menu);<br>- the owner action sheet on overdue periods;<br>- the rate change dialog (future period start picker, validation);<br>- collectors see no owner actions.<br>Widget tests at compact/expanded and 1.3×. | `kani-orchestrator:role-ui-team` | Tasks 43, 47 |
| 50 | **Dashboard / calendar / overdue / reports / activity:**<br>- the Interest earned line per Stitch (f);<br>- verify the calendar, overdue tracker and notifications show interest-loan periods through the adapter, with Reschedule hidden for interest rows;<br>- reports: `ReportModel` gains interest/principal collected, interest waived/capitalised per item and in totals, from the replay; PDF + XLSX columns; parity tests including interest loans; upfront totals unchanged;<br>- activity visuals + detail for the 4 new types (before → after rate).<br>Tests. | `kani-orchestrator:role-ui-team` | Tasks 45, 47 |
| 51 | **Content + docs:**<br>- CLAUDE.md: the "Interest loans" rule (engine in `interest_projection.dart`; splits never stored; `contractEvents` immutable and owner only; `projectAny` is the single entry point);<br>- check that the Play listing copy stays "bookkeeping only" (mention "interest per period" tracking only if wanted, with no lending wording);<br>- update the Stitch screen table. | `kani-orchestrator:role-ui-team` | Tasks 48, 49, 50 |

**Stitch design table (filled by Task 43):**

| Screen | Stitch ID |
|---|---|
| (a) New loan: interest | `2d9cc47a8f944016843c342887799316` (11a. New loan — Interest per period) |
| (b) Record Payment: interest | `46e617bffeed4b999d03329d9f1fe6da` (11b. Record payment — Interest loan) |
| (c) Interest loan detail | `dff0d78e12a54b659d5b52cf6b82485f` (11c. Interest loan detail) |
| (d) Owner action sheet | `27b273c7069d4f4ea2783ad6a1d9e3f8` (11d. Owner actions — overdue interest) |
| (e) Rate change dialog | `005e2b31858c4c71800e784d44fd109f` (11e. Change interest rate) |
| (f) Dashboard: Interest earned | `186c22c3f1ad4949b8ab4a82b0b16dbd` (11f. Dashboard — Interest earned) |

---

## 3. Sprint Plan
> Filled by: Scrum Master

**Sprint Breakdown:**

| Sprint | Tasks (# from Section 2) | Owner(s) | Depends On (Sprint #) | Status | Sprint Goal |
|--------|---------------------------|----------|------------------------|--------|-------------|
| 1 | 1 Provision Firebase · 2 Scaffold Flutter app · 3 Core foundation (theme, money, clock, shared widgets) | `kani-orchestrator:role-ui-team` | none | passed | The app builds and launches on Android connected to Firebase project `microfinance-loan-mgr`, and renders a token-driven theme/widget gallery. `flutter analyze` is clean, and INR-format and widget tests pass. |
| 2 | 4 Domain models · 5 Ledger engine | `kani-orchestrator:role-ui-team` | 1 | passed | Schedule generation, FIFO projection, overdue/partial status, auto-extension, reschedule, rollover maths and portfolio metrics are verifiable through the unit-test suite (pure Dart, no device needed). |
| 3 | 6 Firestore rules + indexes + rules tests · 7 Auth & lock | `kani-orchestrator:role-database-admin`, `kani-orchestrator:role-ui-team` | 1, 2 | passed | Rules tests pass on the emulator for every collection × role. On a device a user can sign in with Google, set an MPIN, unlock with MPIN or fingerprint, hit the 5-try lockout, and auto-lock. |
| 4 | 8 Companies & onboarding · 9 Members & invites | `kani-orchestrator:role-ui-team` | 3 | passed | A new user registers a company and becomes owner. The owner invites a collector via WhatsApp/SMS. The collector joins with the code, sees only that company, and switches companies. Revoke, role change and the last-owner guard work. |
| 5 | 10 Borrowers · 11 Contracts (create, detail timeline, reschedule) | `kani-orchestrator:role-ui-team` | 4 | passed | An owner adds borrowers and creates contracts, including offline, with a correct net-disbursed figure and an auto-generated schedule. The owner views the timeline and reschedules an installment. Data syncs to the second device. |
| 6 | 12 Payments, reversal & rollover · 12b Close-loan chip + early-closure waiver (added 2026-11-23) | `kani-orchestrator:role-ui-team` | 5 | passed | Full, partial and advance payments update the schedule. A partial or missed installment shows as overdue and auto-extends at the end. A contract closes at ₹0, including a one-tap "Close loan" and an owner-only early-closure waiver. An owner rolls over a contract with the correct net cash. Excess is flagged after a concurrent offline collection. |
| 7 | 13 Dashboard · 14 Calendar & Overdue tracker | `kani-orchestrator:role-ui-team` | 6 | passed | The dashboard shows the 4 KPIs, the collections chart and the receivable breakdown matching the recorded data. The calendar dots and day lists are correct, and the overdue tracker filters and Call/WhatsApp/Record actions work. |
| 7b | 18 Onboarding domain (models, validators, opening-total spread) · 19 Onboarding rules + rules tests · 20 Onboarding write path (balanced chunks, reversal dating, opening-balance reversal) — added 2026-11-24 | `kani-orchestrator:role-ui-team`, `kani-orchestrator:role-database-admin` | 7 | passed | Verifiable through the automated suites alone (like Sprint 2). The domain tests show a backdated loan's validation windows and the opening-total spread, and a projection with correct paid, partial, overdue and extension rows. The emulator rules tests show an owner's onboarding batches (1 and 2 chunks, 450 ops) are allowed and collector, other-company and out-of-window writes are denied. The `fake_cloud_firestore` tests show Σ payments == Σ increments == totalPaid across 1–4 batches. |
| 7c | 21 Onboard existing loan screen, entry points, preview, labels · 22 Regression on onboarded loans — added 2026-11-24 | `kani-orchestrator:role-ui-team` | 7b | passed | On a device, as owner, onboard a weekly loan disbursed 3 months ago with an opening total, and a daily loan with itemised past payments, both while offline. The "As of today" preview matches the saved contract. Unpaid past installments show overdue with days late and auto-extend. The past cash appears on its own dates in Total collected, the chart and the calendar, without changing Received today. A collector cannot see or open onboarding. Reversing an onboarding payment corrects its original date. |
| 8 | 15 Settings & notifications · 16 Responsive pass | `kani-orchestrator:role-ui-team` | 7, 7c | passed | Settings works end to end (notification prefs, MPIN change, sign out, delete account). Digest, overdue and per-installment local notifications fire and deep-link correctly. Every screen adapts correctly on phone and tablet widths. |
| 9 | 17 Release & Play readiness | `kani-orchestrator:role-ui-team` | 8 | in-progress | A signed release `.aab` builds with the launcher icon and splash, Google sign-in works in the release build, and the Play publishing checklist is ready for internal-testing upload. |
| 9b | 23 Activity domain + writer · 24 Activity rules, indexes and rules tests · 25 Activity write path in every flow (added 2026-11-30) · plus the Task 31 company-name write path and rules (no UI), so the 9b rules deploy covers it | `kani-orchestrator:role-ui-team`, `kani-orchestrator:role-database-admin` | 9 | passed | Deploy the rules and indexes first. Then, on a device and with no new UI, every action writes exactly one correct `activity` doc, visible in the Firebase console: create, onboard, pay (incl. a closing payment), reverse, waive, reschedule, roll over, cancel, borrower add/edit (before → after), invite send/revoke, accept, role change and remove. An offline payment syncs together with its activity doc. The emulator rules tests show a collector can create but not read activity, and that docs are immutable. |
| 9c | 26 Activity UI: bell, unread badge, Activity screen phone + tablet, filters, pagination · 31 Edit company name, owner UI (added 2026-11-30; its write path and rules ship in 9b). User decision 2026-12-01: the company switcher must read the live company doc name, so other members see a rename after sync | `kani-orchestrator:role-ui-team` | 9b | passed | Owner A renames the company in Settings, and both devices show the new name. With two owners on two devices, owner B records a payment and edits a borrower. Owner A's bell shows the unread count after sync. The Activity screen lists both entries under Today, with before → after for the edit. The category, date and person filters and "Load older" work. Opening the screen clears the badge. A collector sees no bell and cannot open `/activity`. The tablet shows the 40/60 split. |
| 9d | 27 Report data + domain · 28 PDF and XLSX exporters · 29 Reports screen + share (added 2026-11-30) | `kani-orchestrator:role-ui-team` | 9 | passed | On a device, as owner:<br>- pick This month, Last month or a custom range;<br>- the preview totals match the dashboard for the same data (new vs onboarded loans, disbursed, collections by mode net of reversals, rollovers, cancellations with reason);<br>- Export PDF and Export Excel each open the Android share sheet;<br>- the PDF shows `₹` with Indian grouping, and the .xlsx opens in Sheets with numeric rupee cells and the same totals;<br>- offline shows the "may be incomplete" banner;<br>- a collector cannot reach Reports. |
| 9e | 30 Content: Play listing, privacy policy (hosted + in-app), checklist Data safety · 17 (closing step) Release rebuild + internal-testing upload (added 2026-11-30) | `kani-orchestrator:role-ui-team` | 9c, 9d | passed | The checklist and the privacy policy (web page and in-app Legal screen, identical headings) describe the activity log and the reports, and the Data safety table lists App activity. The rules, indexes and hosting are deployed. A signed release `.aab` that includes both features builds and is ready for the internal-testing upload. |
| 10 | 32 Domain (location, attachments, activity types, phone normalisation, outbox backoff) · 33 Firestore + Storage rules, config, indexes, rules tests · 34 Android platform + packages (contact-picker channel, location permissions, manifest audit). Added 2026-12-02 | `kani-orchestrator:role-ui-team`, `kani-orchestrator:role-database-admin` | 9d | passed | Verifiable through automated suites and one release build, with no new UI:<br>- the domain tests pass at 100% branch coverage;<br>- the emulator rules tests show a member can create attachment metadata and upload a matching file;<br>- they also show a non-member, a mismatched content type or size, an overwrite, a delete, or a collector removal is denied;<br>- a collector can change only a borrower's location;<br>- the release APK builds, and the manifest check script passes (no READ_CONTACTS / CAMERA / media / background-location permissions; fine and coarse location present).<br>Then create the `asia-south1` bucket and deploy the Firestore rules, indexes and Storage rules. |
| 10b | 35 Borrower contact picker + location capture, profile Location row and Directions, collector location write · 40 Landscape camera cutout (added during Sprint 10 verification). Added 2026-12-02 | `kani-orchestrator:role-ui-team` | 10 | passed | On a device, adding or editing a borrower:<br>- the contacts button opens Android's picker with no permission prompt;<br>- the picked number fills as `98450 12890` and saves as +91 E.164;<br>- a typed name is kept;<br>- cancel changes nothing;<br>- manual typing still works.<br>"Use my current location" works in airplane mode and shows ±N m. Denying permission still lets the borrower save. The profile's Directions button opens Google Maps at the point. A collector can set a location but not edit the borrower. The owner's Activity feed shows the location change, without coordinates. On a phone with a camera cutout, both landscape rotations show no blank strip, and no control sits under the cutout. |
| 10c | 36 Attachment data + offline outbox (payment/reversal integration, file cache) · 37 Attachment UI (picker sheet, strip, viewer, status pill, remove; Record Payment, payment rows, contract, borrower). Added 2026-12-02 | `kani-orchestrator:role-ui-team` | 10 | passed | On a device in airplane mode, record a payment with a camera photo and a PDF, and add a gallery photo to the borrower and the contract:<br>- each shows "Waiting to upload";<br>- force-close the app, go online and reopen: all upload and show in the Firebase Storage console;<br>- the second device shows "Waiting for upload from {name}'s phone" until then, and the files after.<br>Then:<br>- photos zoom, PDFs open in the phone's viewer, and Share works;<br>- a 12 MB PDF is rejected, and the 11th attachment is blocked;<br>- the owner removes one, which disappears on both devices and appears in Activity;<br>- a collector sees no Remove;<br>- the tablet shows the payment dialog with attachments. |
| 10d | 38 Reports attachment column · 39 Content: privacy policy (web + in-app), Data safety §8a, listing copy, CLAUDE.md rules. Added 2026-12-02 | `kani-orchestrator:role-ui-team` | 10c | passed | Exported Excel has an Attachments count on the itemised Collections sheet, and the PDF has a marker. Totals equal those before the feature. The privacy policy (web and Legal screen, same headings) and the checklist's Data safety table cover photos, files, precise location and the contact picker. |
| 10e | 41 Emulator findings F2–F5 (location accuracy copy, Activity detail margins, pending uploads in the sync card, auto-retry failed uploads on start) · 42 Attachments while creating a loan (New loan + Existing loan), added 2026-12-03 | `kani-orchestrator:role-ui-team` | 10d | passed | Declining Google's accuracy prompt no longer says "Turn on location". The Activity detail has 16 dp margins. Settings shows "n files waiting to upload". A failed upload retries once on app start. On New loan and Existing loan, attach photos/PDFs before saving: the files land on the loan's Attachments section, upload, and the loan-created activity carries the count. |
| 11 | 43 Stitch designs (6 screens) · 44 Domain models + semi-monthly/custom frequencies · 46 Rules, index and rules tests. Added 2026-12-06 | `kani-orchestrator:role-ui-team`, `kani-orchestrator:role-database-admin` | 10e | passed | The 6 Stitch screens exist in project 7509627548686012595, and their IDs are recorded for your review. The domain tests (100% branch) show semi-monthly 1st/16th with month-end clamping, custom every-2-weeks Monday, and backward-compatible contract JSON. The emulator rules tests show owner-only immutable contractEvents and the interest contract create allowed/denied matrix. Then deploy rules + index. |
| 11b | 45 Interest engine + adapter + projectAny + metrics · 47 Write paths + providers. Added 2026-12-06 | `kani-orchestrator:role-ui-team` | 11 | passed | Verifiable by automated suites, with no new UI: the engine reproduces the Section 1 reference table exactly (₹10,000 at 2% weekly → ₹9,800 → ₹9,692), plus waive, capitalise, defer, rate change, foreclosure and late back-dated payment cases, at 100% branch coverage and inside the benchmark. The repository tests show one batch per action, overpayment refused, and closure. Existing upfront tests are unchanged. |
| 11c | 48 UI create + frequencies · 49 UI payment, receipt, loan detail, owner actions. Added 2026-12-06 | `kani-orchestrator:role-ui-team` | 11b | passed | On a device: create a ₹10,000 open-ended 2% weekly interest loan; record ₹200, then ₹400, and see the split and principal ₹9,800; miss a week and the period shows overdue; the owner waives it, adds it to principal or defers it, and changes the rate to 1.5% from the next period; Close loan shows the payoff and closes it. A collector sees no owner actions. Semi-monthly and custom work on an upfront loan too. |
| 11d | 50 Dashboard / calendar / overdue / reports / activity · 51 Content + docs. Added 2026-12-06 | `kani-orchestrator:role-ui-team` | 11c | passed | The dashboard shows Interest earned. The calendar and overdue list show interest-loan periods, with no Reschedule. The PDF and Excel reports split interest from principal, with upfront totals unchanged. Activity shows the 4 new types. CLAUDE.md and the listing are updated. |

**Total sprints:** 9 (originally) + 7b and 7c (added 2026-11-24) + 9b, 9c, 9d and 9e (added 2026-11-30) + 10, 10b, 10c and 10d (added 2026-12-02) + 10e (added 2026-12-03) + 11, 11b, 11c and 11d (added 2026-12-06) = 24

**Testing Strategy:** per-sprint

**Chunking notes:**
- Ledger maths (Sprint 2) and security rules (Sprint 3) sit on their own ahead of any feature UI. They are the highest-risk logic, they are fully verifiable through automated tests alone, and every later sprint builds on them.
- Feature sprints pair each data path with its screen, so a human can exercise a real flow on a device at the end of every sprint.
- Release is isolated last, matching the user's "publish to Play is the last step".
- **Onboard an existing loan (added 2026-11-24).** The work runs next, before Sprint 8, so the Sprint 8 responsive pass and notification work also cover the new screen and onboarded overdue items.
  - **Why two sprints, not one:** there are five tasks (18–22), and the per-sprint cap is three. Rather than renumber, the sprints are named **7b** and **7c**. Sprints 8 and 9 keep their numbers, because the Section 4 logs already refer to "Sprint 8".
  - **7b** holds everything verifiable without UI: domain, rules and the write path. This mirrors how Sprints 2 and 3 isolated ledger maths and rules. Inside 7b, Task 18 lands first; Tasks 19 and 20 can then run in parallel, since both need only the field names from 18.
  - **7c** pairs the screen with the regression tests, so the on-device goal is checked against proven metrics.
  - **Sprint 8 dependency:** Sprint 8 now depends on 7c.
  - **Deploy:** the rules must be deployed (`firebase deploy --only firestore:rules`) before 7c's on-device test. Without that, the onboarding batches are rejected at sync.
- **Recent activity & Reports (added 2026-11-30).**
  - **Placement and naming:**
    - Eight tasks (23–30) with a cap of 3 per sprint gives four sprints, named **9b–9e** so that Sprint 9's number and its Section 4 log stay put.
    - Sprint 9 (Task 17 release prep) stays in progress for its remaining device checks.
    - The **final Play upload moves to 9e**, so the shipped build contains both features and the updated policy.
  - **9b (write side)** holds the domain, rules and every flow's write. It mirrors 7b: it is verifiable without new UI (Firebase console plus emulator tests).
    - It goes first because each later activity entry depends on it.
    - **Deploy the rules and indexes before installing the 9b build.** An old rule set denies the new activity doc, and with it the whole batch.
    - Inside 9b, Task 23 lands first; Tasks 24 and 25 can then run in parallel, since both need only the field names.
  - **9c (Activity UI)** was a single task, so the on-device check with two owners stays focused. On 2026-11-30 it gained **Task 31's UI** (Edit company name), which makes two tasks, within the 3-task cap. Task 31's write path and rules moved into 9b, so the single 9b rules deploy covers them and 9c needs no second deploy.
  - **9d (Reports)** has no dependency on 9b or 9c: Task 27 reads only existing collections. It can run in parallel with 9b/9c if capacity allows; otherwise it runs after 9c.
  - **9e** pairs the content update (Task 30) with the closing release step of Task 17, because the policy wording must describe the finished features and must be live before upload.
  - **Phone Activity Stitch ID:** copy it from the Stitch canvas into the Section 2 design table before 9c starts (see Section 2 §8).
- **Contact picker, attachments and location (added 2026-12-02).**
  - **Naming:** eight tasks (32–39), with a cap of 3 per sprint, give four sprints: **10, 10b, 10c, 10d**.
  - **Sprint 10 (foundation)** mirrors 7b and 9b: domain, rules and platform are all verifiable by automated suites plus a release-build manifest check. It must land first, because every later sprint writes data the new rules govern.
    - Deploy the rules and create the bucket **before** installing the 10b build. Otherwise the borrower and attachment batches are rejected at sync.
    - Inside 10, Task 32 lands first; Tasks 33 and 34 can then run in parallel.
  - **10b (borrower contact + location)** is one task, so its on-device check stays focused. It doesn't depend on attachments.
  - **10c pairs the outbox (36) with its UI (37):** the outbox has no user-visible behaviour alone, so splitting them would leave an untestable sprint. 10b and 10c both depend only on 10, so they can run in either order.
  - **10d** holds the Reports column, which needs attachment data from 10c, plus the content update, whose wording must describe the finished behaviour.
  - **Release:** Sprint 9e (content + Play upload) is still `pending`. The internal-testing upload should now come **after 10d**, so the first Play build carries the new Data safety declarations. Task 39 and Task 30 both edit the privacy policy and checklist, and 39 builds on 30's text.

- **Interest loans, Phase 1 (added 2026-12-06).**
  - **Size:** nine tasks (43–51), at most 3 per sprint, gives four sprints, **11, 11b, 11c, 11d**.
  - **11 (foundation)** pairs the Stitch designs with the domain models and the rules. All three are reviewable or testable without any engine, and each later sprint depends on them. Deploy the rules + index at the end of 11 (owner action), before any 11c build.
  - **11b (engine + writes)** mirrors 7b/9b: money-critical logic verified by automated suites alone, including the user's reference table. Task 47 rides with 45 so the engine has a real caller (repository tests) instead of being an isolated library.
  - **11c (UI)** puts the create flow and the payment, detail and owner-action screens together, because the device check needs all of them to walk the reference example end to end.
  - **11d** wraps up the cross-cutting surfaces (dashboard, reports, activity) and docs once the core flow is verified.
  - **Testing strategy:** per-sprint.
---

## 4. Implementation Log
> Filled by: Team Members + Module Lead, one `### Sprint N` subsection appended per sprint — never overwritten

### Sprint 1
**Sprint Goal:** The app builds and launches on Android connected to Firebase project `microfinance-loan-mgr`, and renders a token-driven theme/widget gallery. `flutter analyze` is clean, and INR-format and widget tests pass.

**kani-orchestrator:role-ui-team — Task 1 Provision Firebase:**

Files created/modified:
- `firebase/firebase.json` — Firestore config (rules + indexes in same folder) and emulators: auth 9099, firestore 8080, UI enabled, singleProjectMode
- `firebase/.firebaserc` — default project `microfinance-loan-mgr`
- `firebase/firestore.rules` — placeholder, rules_version '2', denies all reads/writes (not deployed)
- `firebase/firestore.indexes.json` — `{"indexes":[],"fieldOverrides":[]}`

Key decisions:
- Final project ID: `microfinance-loan-mgr` (exact ID was available), project number 38863526262, display name "MicroFinance Loan Manager".
- Firestore `(default)` database created in Native mode, `asia-south1`, Standard edition, free tier. The CLI `firestore:databases:create` returned 403 (API not enabled); the MCP `firestore_create_database` tool succeeded. No rules were deployed, so the server-side rules stay at the production-mode default (deny all) until Sprint 3.
- Android app registered: package `com.nordicledger.app`, nickname "Nordic Ledger Android", app ID `1:38863526262:android:a5c3b6338f4ccf9a76c257`.
- Debug keystore SHA-1 `15:38:D7:58:B0:48:60:D9:F0:D8:75:50:F2:21:86:5D:2E:47:49:0B` and SHA-256 `F9:9A:AD:9A:3F:96:07:20:41:62:FB:96:55:BA:45:CB:F5:C0:41:40:9D:EB:25:62:E7:AD:C4:DD:28:01:44:5B` both added to the Android app.
- FlutterFire CLI 1.5.0 installed. Its executable is at `%LOCALAPPDATA%\Pub\Cache\bin\flutterfire.bat`, which is NOT on PATH. Task 2 must run it from that path or add that folder to PATH. Command for Task 2, run from the Flutter project root:
  `flutterfire configure --project=microfinance-loan-mgr --platforms=android --android-package-name=com.nordicledger.app --out=lib/firebase_options.dart --yes`
  This reuses the existing Android app and writes `android/app/google-services.json`.

Known limitations:
- **Google sign-in provider is NOT enabled.** The MCP and CLI can't enable it, because it needs the console-created OAuth web client. Manual steps: Firebase Console → project `microfinance-loan-mgr` → Build → Authentication → Get started → Sign-in method → Google → Enable → choose a project support email → Save. Afterwards, re-download `google-services.json` (or re-run `flutterfire configure`) so it includes the OAuth client entries.
- Release SHA-1/SHA-256 are not added yet; that is the release sprint's job.

**kani-orchestrator:role-ui-team — Task 2 Scaffold Flutter app:**

Files created/modified:
- `pubspec.yaml` / `pubspec.lock` — project `nordic_ledger`; all deps; `assets/brand/` + font families `PlusJakartaSans`, `Inter`
- `analysis_options.yaml` — flutter_lints + strict-casts/inference/raw-types; excludes `**/*.g.dart`, `**/*.freezed.dart`, `build/**`
- `.gitignore` — Flutter default + `android/key.properties`, `*.jks`, `*.keystore`, `.env`, `firebase/*-debug.log`, `firebase/.firebase/`
- `android/app/build.gradle.kts` — namespace/applicationId `com.nordicledger.app`, `minSdk = maxOf(flutter.minSdkVersion, 23)` (resolves to 24), core library desugaring + `desugar_jdk_libs:2.1.5`, Kotlin `compilerOptions { jvmTarget = JVM_17 }`, google-services plugin
- `android/settings.gradle.kts` — google-services plugin 4.4.4 (FlutterFire), Kotlin Android plugin bumped 2.2.20 → 2.3.21
- `android/app/src/main/kotlin/com/nordicledger/app/MainActivity.kt` — moved from `com/nordicledger/nordic_ledger/`
- `android/app/src/main/AndroidManifest.xml` — label "Nordic Ledger"
- `android/app/google-services.json` — generated by FlutterFire (oauth_client is `[]`)
- `firebase.json` (repo root) — FlutterFire CLI's config record. It is separate from `firebase/firebase.json`; keep it so `flutterfire configure` can re-run.
- `lib/firebase_options.dart` — generated by FlutterFire (android only)
- `lib/main.dart` — `runZonedGuarded(bootstrap, …)`, logs uncaught errors via `dart:developer`
- `lib/bootstrap.dart` — binding, Firebase init, Firestore persistence (unlimited cache), tz init + `Asia/Kolkata`, `Intl.defaultLocale = 'en_IN'`, `runApp(ProviderScope(child: App()))`
- `lib/app.dart` — minimal `MaterialApp` "Nordic Ledger" + `FirebaseStatusPlaceholder` ("Nordic Ledger: Firebase connected: <projectId>"); Task 3 replaces it
- `lib/core/{theme,money,time,routing,firebase,sync,errors,widgets}/.gitkeep`, `lib/domain/{models,ledger}/.gitkeep`, `lib/features/<13 features>/{data,application,presentation}/.gitkeep` — folder skeleton
- `assets/fonts/plus_jakarta_sans/{PlusJakartaSans-Variable.ttf,OFL.txt}`, `assets/fonts/inter/{Inter-Variable.ttf,OFL.txt}`, `assets/brand/.gitkeep`
- `test/architecture/domain_purity_test.dart` — fails on `package:flutter/`, `package:cloud_firestore`, `package:firebase_` or `dart:ui` imports/exports/parts under `lib/domain/` (checked with a temporary violating file)
- `test/app_placeholder_test.dart` — widget test for the placeholder text (replaces the default `widget_test.dart`)

Key decisions:
- **Codegen toolchain is constrained by Flutter 3.41.9 pinning `meta 1.17.0`.** analyzer ≥10 needs meta ^1.18, and riverpod_annotation ≥4.0.5 / riverpod_lint ≥3.1.6 need Dart ≥3.12. Resolved set: analyzer 9.0.0, build_runner ^2.15.1, freezed ^3.2.5, freezed_annotation ^3.1.0, json_serializable ^6.13.0, json_annotation ^4.11.0, riverpod_generator ^4.0.3, riverpod_annotation ^4.0.2, flutter_riverpod ^3.3.1 (riverpod 3.2.1).
- Other key versions: firebase_core ^5.1.0, firebase_auth ^7.0.1, cloud_firestore ^7.1.0, google_sign_in ^7.2.0 (v7 API: `GoogleSignIn.instance.initialize()/authenticate()`), go_router ^17.5.0, flutter_secure_storage ^11.2.0, local_auth ^3.0.2, flutter_local_notifications ^22.3.3, timezone ^0.11.2, flutter_timezone ^5.1.1, url_launcher ^6.3.3, share_plus ^13.3.1, fl_chart ^1.3.1, intl ^0.20.3, uuid ^4.6.0, connectivity_plus ^7.3.2, package_info_plus ^10.2.2; dev: fake_cloud_firestore ^4.5.0, mocktail ^1.0.5, flutter_native_splash ^2.4.7, flutter_launcher_icons ^0.14.4, flutter_lints ^6.0.0.
- **Kotlin 2.3.21:** firebase-auth 25.0.0 (pulled in by firebase_auth 7) ships Kotlin 2.4 metadata, and the template's Kotlin 2.2.20 fails with "incompatible version of Kotlin". Kotlin 2.3 rejects `kotlinOptions.jvmTarget`, so it moved to the `kotlin { compilerOptions }` DSL.
- **Fonts are variable TTFs.** google/fonts `ofl/plusjakartasans` and `ofl/inter` ship no static files, only `[wght]` / `[opsz,wght]` variable fonts. Each family is declared with one asset. **Task 3:** alongside `fontWeight`, set `fontVariations: [FontVariation('wght', 600)]` etc. in `AppTextStyles` so weights render reliably on the variable axis.
- Debug keystore already existed, so no new debug SHA was needed; Task 1's SHAs apply.
- `FirebaseStatusPlaceholder` takes `projectId` as a parameter, so it is widget-testable without Firebase. `App` passes `Firebase.app().options.projectId`.

Known limitations:
- **riverpod_lint and custom_lint are NOT added.** No riverpod_lint version resolves with Dart 3.11.5 / meta 1.17 alongside freezed_annotation 3 and riverpod_annotation 4. Revisit when Flutter ships Dart ≥3.12.
- `google-services.json` has `oauth_client: []` because Google sign-in is not yet enabled in the console (manual step from Task 1). After enabling it, re-run the `flutterfire configure` command.
- The app has not been launched on a device or emulator; only `flutter build apk --debug` was verified.
- Release signing is still the template's debug signing (release sprint).


**kani-orchestrator:role-ui-team — Task 3 Core foundation:**

Files created/modified:
- `lib/core/theme/app_theme.dart` — `AppColors` (all CLAUDE.md hex tokens + `sheetShadow`, `transparent`, `onPrimary`), `AppSpacing`, `AppInsets`, `AppSizes`, `AppRadii`, `AppTextStyles` (base + `*Tabular` variants, `labelMdStrong`, `labelLg`, `bodySm`, `currencyPrefix`), `AppTheme.light` (M3 ThemeData with all component themes)
- `lib/core/theme/app_breakpoints.dart` — `enum WindowSize {compact, medium, expanded}` + `of(context)`, `fromWidth`, `margin` (16/24/32), `tileColumns`, `maxContentWidth` 1280
- `lib/core/money/money.dart` — immutable `Money(int paise)`: `fromRupees`, `+ - * unary-`, comparisons, `compareTo`, `isZero/isNegative/isPositive`, `percentOf` (basis points int), `sum/min/max`. Pure Dart (domain-safe)
- `lib/core/money/inr_format.dart` — `formatInr`, `formatInrPlain`, `formatInrShort`, `parseInrInput`, `groupIndianDigits` (hand-rolled grouping, U+2212 minus, no intl)
- `lib/core/time/ist_clock.dart` — `Clock` interface, `IstClock` (timezone Asia/Kolkata, self-initialises the tz DB if needed), `FixedClock`, `CivilDate` value type, `formatCivilDate` ("24 Oct 2023"), `formatCivilDateWithWeekday` ("Tue, 24 Oct")
- `lib/core/time/clock_provider.dart` (+ generated `.g.dart`) — `@Riverpod(keepAlive: true) clockProvider`
- `lib/core/firebase/firestore_paths.dart` — `FirestorePaths` static builders for every collection/doc path in the schema
- `lib/core/errors/app_failure.dart` — sealed `AppFailure` (offlineRequired, permissionDenied, validation, notFound, expired, unknown) with `userMessage`, plus `mapFirebaseException`
- `lib/core/widgets/{app_card,status_pill,money_text,kpi_tile,segmented_toggle,currency_field,pin_pad,section_header,empty_state,offline_banner,adaptive_scaffold,list_detail_layout,adaptive_sheet}.dart` — shared widgets (token-only); `StatusKind` enum lives in `status_pill.dart`; `IndianGroupingFormatter` in `currency_field.dart`
- `lib/features/splash/presentation/theme_gallery_screen.dart` — temporary Theme gallery inside `AdaptiveScaffold` (Dashboard · Calendar · Borrowers · Settings)
- `lib/app.dart` — `AppTheme.light`, locale `en_IN`, `GlobalMaterialLocalizations.delegates`, home = gallery (`FirebaseStatusPlaceholder` removed)
- `pubspec.yaml` — added `flutter_localizations` (sdk); `intl` constraint `^0.20.3` → `^0.20.2`
- `test/core/money/inr_format_test.dart`, `test/core/time/civil_date_test.dart`, `test/core/theme/theme_tokens_test.dart`, `test/core/widgets/{money_text,status_pill,pin_pad,currency_field,adaptive_scaffold}_test.dart`, `test/features/splash/theme_gallery_screen_test.dart`, `test/architecture/no_hardcoded_style_test.dart`, `test/helpers/pump_app.dart` — new tests; `test/app_placeholder_test.dart` deleted (placeholder gone)

Key decisions:
- **intl downgraded to ^0.20.2.** The Flutter 3.41.9 SDK pins intl 0.20.2 through `flutter_localizations`. Without the delegates, Material date pickers fall back to US date order, so en_IN localizations are worth the patch-level step down. The resolved intl version is 0.20.2.
- Date formatters are hand-rolled with English month and weekday names, not `DateFormat`. They are deterministic and need no `initializeDateFormatting` call. en_IN uses the same abbreviations.
- `CivilDate.addMonthsClamped(int months, {int? preferredDay})`: the target day is `preferredDay ?? day`, clamped to the length of the month. Schedules pass the anchor day, so 31 Jan → 28 Feb → 31 Mar. `a.daysBetween(b)` returns `b − a`. `CivilDate` lives in `ist_clock.dart` and is pure Dart.
- `Money.percentOf` truncates toward zero and returns 0 when the total is 0.
- `formatInrShort` rounds half up to one decimal and promotes the unit when rounding reaches 100 (for example ₹99,999 → ₹1L, not ₹100k). Crore values above 1,000 get Indian grouping.
- `parseInrInput` accepts plain digits, valid Indian grouping or valid Western grouping, an optional leading ₹, and at most 2 decimals; "1234." is allowed. It rejects negatives, misplaced commas, ".5" and more than 13 rupee digits.
- Component dimensions (48 button, 56 input, 64 PIN key, 28 pill, 560 dialog, etc.) and insets are tokens in `AppSizes`/`AppInsets`. Widgets use only these tokens and contain no numeric styling literals.
- `PinPad` clears itself immediately after `onCompleted`, so the caller decides what feedback to show (error or navigation). Keys carry `ValueKey('pin_key_N')`, `pin_backspace` and `pin_biometric` for tests. Each key has a semantic label and the dots use a live region; the PIN itself is never announced.
- `OfflineBanner` text uses textPrimary on the amber tint, because amber on amber tint has about 2.9:1 contrast. The amber icon carries the status colour.
- `AdaptiveScaffold` shows the FAB only on expanded (in the rail's leading slot). Medium uses a rail with no labels. `applyMargins: false` lets list-detail bodies manage their own padding. `ListDetailLayout` shows a single pane (`detail ?? list`) on compact and medium.
- `mapFirebaseException` never surfaces raw Firebase messages; validation failures get a fixed sentence.
- The hard-coded-style guard uses a lookbehind, so `AppColors.` is not flagged as `Colors.`.

Known limitations:
- The gallery has not been run on a device or emulator; it is verified by widget tests only, at widths 400, 700 and 1200.
- No golden tests yet (widget tests only), because bundled variable fonts render as the test font in `flutter test`.
- Firestore converters (named in the Section 2 Task 3 row) are not included: only path builders are. Converters belong with the freezed models in Task 4.

**Orchestrator note:** after the user enabled the Google provider in the console (2026-11-21), `flutterfire configure` was re-run. `android/app/google-services.json` now contains an Android OAuth client (type 1) and a web client (type 3, the `serverClientId` for google_sign_in v7).

**Module Lead — Sprint 1 Review (attempt 1):**
Date: 2026-11-21

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- Independently re-ran the checks: `flutter analyze` reports no issues, and `flutter test` passes 108/108.
- **Styling.** A grep over `lib/` outside `core/theme/` finds no `Color(0x…)`, no `fontSize:` and no `Colors.*`. All widget styling goes through `AppColors`/tokens.
- **Money.** `inr_format.dart` reviewed: the Indian grouping, the U+2212 minus sign, half-up short format and strict input regex are correct, and the 13-digit cap keeps `int` paise safe.
- **Secrets.** The only key in source is the public Firebase client config in `firebase_options.dart`, which is expected and not a secret. Signing files are git-ignored.
- **Accepted deviations:**
  1. `intl` constraint lowered to ^0.20.2, because Flutter 3.41.9's `flutter_localizations` pins it. `flutter_localizations` is kept for en_IN Material localizations.
  2. `riverpod_lint` and `custom_lint` were dropped (no version resolves on this SDK), so the riverpod rules are enforced by review instead.
  3. Fonts are the variable TTFs, with `wght` variations set.
  4. Firestore converters move to Task 4, where the models live.
  5. Kotlin was raised to 2.3.21 and core-library desugaring enabled, both required by firebase-auth 25 and flutter_local_notifications.
- **Not yet verified on a device or emulator.** That is part of the human verification for this sprint.

**Tester — Sprint 1 Results (attempt 1):**

Environment: `flutter devices` lists only Windows desktop and Edge web. No Android device or emulator is attached, so the on-device launch was not run (it is a human-verification item, not a failure). Tester added `test/core/sprint1_edge_cases_test.dart` (26 edge/failure tests, test-only; no production code changed).

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | T1: Firebase project wiring (`.firebaserc`, `firebase_options.dart`, `google-services.json`) | happy | All point to `microfinance-loan-mgr`, package `com.nordicledger.app`, OAuth clients type 1 + 3 present | Matches; client types 1 and 3 present | pass |
| 2 | T1: placeholder `firestore.rules` | edge | Denies all reads/writes until Sprint 3 | `allow read, write: if false` placeholder, not deployed | pass |
| 3 | T2: `flutter analyze` | happy | No issues | No issues found | pass |
| 4 | T2: `flutter build apk --debug` | happy | APK builds | `app-debug.apk` built (24s) | pass |
| 5 | T2: domain purity guard (`lib/domain/` has no Flutter/Firebase imports) | failure | Guard test passes on clean tree | Passes | pass |
| 6 | T2: on-device launch shows the gallery connected to Firebase | happy | Launches on Android | Not run, no device attached. Human verification needed | n/a (human) |
| 7 | T3: full suite `flutter test` (108 dev + 26 tester tests) | happy | All pass | 135/135 passed | pass |
| 8 | T3: INR extremes: ₹0, ₹0.01, −₹0.05, ₹1,00,00,000, 13-digit max `₹99,99,99,99,99,999` | edge | Indian grouping, U+2212 minus | As expected | pass |
| 9 | T3: `formatInrShort` promotion boundaries (999, 1k, 99.9k, ₹99,950→1L, ₹99,95,000→1Cr, ₹999.50→1k, negative) | edge | Half-up rounding, unit promoted at 100 | As expected | pass |
| 10 | T3: `parseInrInput` rejects `-100`, `−100`, `.5`, `1.234`, `1,00,000,000`, `10,00`, `1,,000`, `1 000`, `1e5`, 14 digits, bare `₹` | failure | `null` for each | `null` for each | pass |
| 11 | T3: `parseInrInput` accepts ` ₹ 1,00,000 `, `100,000`, `007`, `1234.`, `9999999999999.99` | happy | Correct paise | Correct | pass |
| 12 | T3: `CivilDate.addMonthsClamped`: 31 Jan→29 Feb (leap) / 28 Feb; anchor 31 restores 31 Mar; →30 Apr; Dec→Feb rollover; negative months (−1, −13) | edge | Clamped correctly | As expected | pass |
| 13 | T3: CivilDate leap rules (1900, 2000, 2100) and `tryParse` rejecting `2024-2-01`, `2024-13-01`, `2024-04-31`, ISO with time, empty; `parse('2023-02-30')` throws | failure | Rejected / FormatException | As expected | pass |
| 14 | T3: `daysBetween` across a leap day (sign), `addDays(366)`; `todayIst` at 23:59/00:00; `IstClock` offset +5:30 | edge | Correct | As expected | pass |
| 15 | T3: `IndianGroupingFormatter` live grouping, 2-decimal cap, `.`→`0.`, rejects letters, minus, second dot, 14th digit | edge/failure | Invalid edits keep the old value | As expected | pass |
| 16 | T3: `CurrencyField` initialValue `1,23,456.50`; negative initial ignored; invalid keystroke keeps ₹500; label/error render | edge | As specified | As expected | pass |
| 17 | T3: `PinPad` disabled ignores taps; backspace on empty pad is a no-op; 5th digit doesn't double-fire `onCompleted` | edge/failure | One `'1234'` completion | As expected | pass |
| 18 | T3: `mapFirebaseException` maps codes; raw Firebase messages never surface; unknown → `UnknownFailure`; AppFailure passes through | failure | Friendly messages only | As expected | pass |
| 19 | T3: CLAUDE.md tokens vs `AppColors` (bg #F8F9FA, card #FFFFFF, border #E5E7EB, primary #1E3A5F, collected #2E7D5B, upcoming #D97706, overdue #C2410C); no hard-coded styles outside theme | happy | Match; guard passes | Match; `no_hardcoded_style_test` passes | pass |

**Bugs Found:** None.

**Observations (not bugs):**
- `const CivilDate(y, m, d)` does not validate (for example `CivilDate(2023, 2, 30)` is constructible). Use `tryParse`/`parse` at boundaries, and consider an assert in Sprint 2 if the ledger constructs dates directly.
- `parseInrInput('00,000')` parses as ₹0 (a leading-zero group is accepted). Harmless.

**Human verification needed:** launch on an Android device/emulator (`flutter run`), confirm the theme gallery renders with Plus Jakarta Sans/Inter and that Firebase initialises without errors.

**Sprint Test Summary:** 18 passed, 0 failed (1 item, the on-device launch, deferred to human verification). Automated suite: 135 tests, 0 failures.

**kani-orchestrator:role-ui-team — Sprint 1 fix (attempt 2): rail overflow + copy:**

Files created/modified:
- `lib/core/theme/app_breakpoints.dart` — added a height class: `WindowSize.shortHeightMax` (480dp), `isShortHeightValue(double)` and `isShortHeight(BuildContext)`.
- `lib/core/widgets/adaptive_scaffold.dart` — the rail layout chooses the full rail (labels plus FAB) only when the window is expanded and not short. On short heights it uses the compact rail (`labelType.none`, no leading) and moves the FAB to the Scaffold's `floatingActionButton` in the content pane. The rail is wrapped in `LayoutBuilder` → `SingleChildScrollView` → `ConstrainedBox(minHeight)` → `IntrinsicHeight`, so it scrolls instead of overflowing. In rail layouts the `appBar` now sits inside the content pane, so the rail runs the full body height from the top.
- `lib/features/splash/presentation/theme_gallery_screen.dart` — the "Sanctioned receivable" caption now reads "Outstanding on active loans".
- `test/core/widgets/adaptive_scaffold_test.dart` — new group at 915×412 logical (dpr 2.625). It checks for no exception, a compact rail with no leading, the FAB present in content, and that all 4 destinations are hit-testable and tappable. It also checks that the rail starts at y=0 and spans the full 412dp, with the AppBar to the right of the rail. A 200dp-tall case confirms the rail scrolls without overflow.
- `test/features/splash/theme_gallery_screen_test.dart` — the gallery at 915×412 has no overflow, all 4 rail destinations are hit-testable, and the new caption is shown.

Key decisions:
- The FAB moves to the content pane instead of becoming `FloatingActionButton.small`. Callers pass the FAB as a widget, so the scaffold cannot resize it, and the Material bottom-right FAB is the standard placement.
- The compact (rail/bar) path is unchanged. The medium rail also gets the scroll wrapper and the app bar in the content pane, for the same placement rule.

Known limitations:
- On the medium and expanded layouts the AppBar now spans only the content pane instead of the full window width. This is intended per the Material layout, but other screens will inherit it.

**On-device verification (orchestrator on the user's emulator, Android 17 / API 37, 2026-11-21):**
- **Attempt 1:** the app launches, connected to `microfinance-loan-mgr`. Tokens, KPI tiles, status pills, Indian ₹ grouping (typing 100000 shows 1,00,000), CurrencyField rejecting `abc-1e5`, and PinPad fill and backspace all verified ✅. **Bug:** the phone-landscape NavigationRail overflowed by 49 px and Settings was clipped. **Copy bug:** the "Principal + upfront interest" caption.
- **Attempt 2 (after the fix):** `flutter analyze` is clean and 139/139 tests pass. In landscape a compact rail shows all 4 destinations with no overflow, the FAB sits in the content pane, the 4-up KPI row renders, and the caption reads "Outstanding on active loans" ✅.
- **Note:** the emulator ran out of storage on reinstall (`INSTALL_FAILED_INSUFFICIENT_STORAGE`). Resolved by uninstalling the previous debug build.

### Sprint 2
**Sprint Goal:** Schedule generation, FIFO projection, overdue/partial status, auto-extension, reschedule, rollover maths and portfolio metrics are verifiable through the unit-test suite (pure Dart, no device needed).

**kani-orchestrator:role-ui-team — Task 4 Domain models:**

Files created/modified:
- `lib/core/time/civil_date.dart` — NEW pure-Dart home of `CivilDate`, the `Clock` interface and `formatCivilDate*` (moved out of ist_clock.dart, not duplicated)
- `lib/core/time/ist_clock.dart` — now holds only `IstClock` (timezone) + `FixedClock`; imports and re-exports `civil_date.dart`, so existing imports are unchanged
- `build.yaml` — NEW; json_serializable `explicit_to_json: true` (nested `NotificationPrefs` serialises as a map)
- `lib/domain/models/enums.dart` — Role, Frequency, UpfrontMode, ContractStatus, InstallmentKind, TxType, PaymentMode, InviteStatus (wire value = Dart `name`)
- `lib/domain/models/json_converters.dart` — `MoneyPaiseConverter`, `CivilDateConverter` (+ nullable variants)
- `lib/domain/models/{app_user,membership,user_settings,company,member,invite,borrower,contract,installment,ledger_transaction}.dart` (+ generated `.freezed.dart`/`.g.dart`) — freezed models, field-for-field with Section 2
- `lib/domain/models/models.dart` — barrel export
- `lib/core/firebase/converters.dart` — `ModelCodec<T>` (Timestamp mapping, serverTimestamp, id injection), `ModelCodecs.*` per collection, `TypedRefs` (typed collection/doc refs built from `FirestorePaths`)
- `test/helpers/model_fixtures.dart` — realistic shared fixtures (₹1,00,000 = 10000000 paise)
- `test/domain/models/models_round_trip_test.dart`, `test/domain/models/json_converters_test.dart` — JSON round trip for every model, body shape, exact enum strings, defaults, `isActive`, `isExpired`
- `test/core/firebase/converters_test.dart` — fake_cloud_firestore write/read of every model, Timestamp storage, serverTimestamp, pending-null fallback, `increment`, typed queries

Key decisions:
- **Money:** Dart fields are `Money` (converter `MoneyPaiseConverter`), and the document keys keep the schema names with the `Paise` suffix via `@JsonKey(name:)`. Dart names drop the suffix: `sanctioned`, `upfront`, `netDisbursed`, `installmentAmount` (installmentPaise), `totalPaid`, `rolloverSettled` (nullable), `amountDue`, `rescheduledOut`, `amount` (amountPaise). `upfrontInput` stays `int`, because it holds paise or basis points depending on the mode.
- **CivilDate:** Dart fields are `CivilDate` (`CivilDateConverter`, stored as `'yyyy-MM-dd'`); `lastPaymentOn` is nullable. A malformed or impossible date throws `FormatException` on read.
- **Timestamps:** the domain uses `DateTime`, which is ISO-8601 in the domain JSON. The data layer converts to and from Firestore `Timestamp` using a per-model `timestampFields` set, and reads normalise to **UTC** `DateTime`. Tests use `DateTime.utc` so that equality holds.
- **Server timestamps:** `transactions.recordedAt` and `user_settings.updatedAt` are always written as `FieldValue.serverTimestamp()` (the rules require `recordedAt == request.time`). Both are nullable in the model, so a pending cached read gives `null`; `LedgerTransaction.effectiveRecordedAt` falls back to `clientRecordedAt`. Every other timestamp is written from the model value (client-stamped).
- `id` is `@JsonKey(includeToJson: false)` on every doc model and is injected from `snapshot.id` on read. Membership (`id == companyId`) and Member (`id == uid`) still store the body field the schema lists.
- Defaults applied on read when a key is missing: `schemaVersion` 1, Contract `status` active and `totalPaid` 0, Installment `kind` base, `rescheduledOut` 0 and `rescheduledToIds` [], `contractActive` true, Member `status` 'active', Borrower `archived` false, Invite `status` pending, Company `nextLoanNo` 1.
- Extra helpers beyond the brief: `Invite.validity` (7 d), `Invite.isAcceptable(now)` and `LedgerTransaction.effectiveRecordedAt`. Repositories can use `enum.name` in queries.

Known limitations:
- An unknown enum string on read throws (no `unknownEnumValue` fallback). This is deliberate for schema v1.
- `rescheduleInfo` is an untyped `Map<String, dynamic>?`, because Section 2 does not define its shape, and Timestamps nested inside maps are not converted.
- `ModelCodec.timestampFields` lists are maintained by hand next to the models. Converter tests cover every model, so drift shows up as a test failure.

**kani-orchestrator:role-ui-team — Task 5 Ledger engine:**

Files created/modified:
- `lib/domain/ledger/upfront.dart` — `computeUpfront` (percent = sanctioned × bps / 10000, half-up), `computeNetDisbursed`, `effectiveBps`
- `lib/domain/ledger/validators.dart` — `ValidationError`, `LedgerFields`, `validateContractTerms`, `validatePaymentAmount`
- `lib/domain/ledger/schedule_generator.dart` — `SchedulePrefs`, `PlannedInstallment`, `installmentCount`, shared `nextDueDate` stepper, `firstDueOnOrAfter`, `generateSchedule` (≤ 366 rows)
- `lib/domain/ledger/contract_projection.dart` — `RowStatus`, `ProjectedRow`, `ExtensionSource`, `ContractProjection`, `paidPool`, `projectContract` (effective schedule, FIFO, statuses, shortfall, auto-extension with source labels, totals)
- `lib/domain/ledger/rollover_calculator.dart` — `RolloverQuote`, `computeRollover`
- `lib/domain/ledger/portfolio_metrics.dart` — `computePortfolio` → `PortfolioMetrics` (4 KPIs, `todayDue`, `receivableBreakdown`, `overdueList`, `collectionsSeries(ChartPeriod)`, `calendarBuckets(year, month)`), `mondayOf`
- `lib/domain/ledger/ledger.dart` — barrel export
- `lib/core/time/civil_date.dart` — added `formatCivilDateDayMonth` ("8 Oct") and `civilMonthShortName` (locale-free, for labels)
- `test/domain/ledger/ledger_fixtures.dart` — contract/installment/transaction builders
- `test/domain/ledger/{upfront_validators,schedule_generator,contract_projection,rollover_calculator,portfolio_metrics,benchmark}_test.dart` — 97 tests; 100% line coverage of `lib/domain/ledger/` (464/464); benchmark about 55–65 ms for 1,000 contracts

Key decisions:
- **Extension attribution.** A late payment is allocated FIFO, so it clears the earliest shortfall first, and a smaller S shrinks the last extension row first. Shortfall sources are therefore laid across the extension rows latest-first: the tail rows carry the earliest shortfalls. This reproduces Stitch (Inst. 11 = missed Inst. 5, Inst. 12 = partial Inst. 4), and labels stay stable as late payments arrive. When one extension row spans several sources, its label joins them chronologically with " + ", and `ProjectedRow.sources` holds the exact split.
- **Extension dates.** Extensions start at `nextDueDate(lastEffectiveDue)`, the first anchor date strictly after the last non-zero row. They are then rolled forward by whole frequency steps until they are ≥ today, so an extension is never overdue, even when the whole base schedule is in the past. Status is `dueToday`, `upcoming` or `planned`; `paid` is always 0.
- **Label format.** The label uses "d MMM" without a leading zero ("missed on 8 Oct (Inst. 4)"), per the task brief. The Section 2 example shows "08 Oct".
- **Status precedence:** `rescheduled` (effective due ≤ 0) > `paid` > `overdue` (date < today) > `dueToday` > `upcoming` (1–7 days ahead) > `planned`. `isPartial` is set on any not-fully-paid row with 0 < paid < due, including an advance partial on a future row. `daysOverdue` is set only on overdue rows.
- **Rescheduled rows.** Effective due = max(amountDue − rescheduledOut, 0). A 0-due row stays in `rows` with status `rescheduled` and is excluded from allocation, shortfall, cycles, nextDue and maturity.
- **Paid pool.** P is not clamped (a reversal-heavy data error shows a negative `totalPaid`), but only max(P, 0) is allocated. Reversals subtract regardless of their target. Installments and transactions from other contracts are filtered out.
- **Excess.** Excess = max(P − sanctioned, 0) for every status. A payment on a `rolledOver` contract therefore shows as excess, because the settlement already covers the outstanding. `clearedBps` is truncated and capped at 10000.
- **Seq numbering.** Extension seq starts at max(stored seq) + 1, so rescheduled rows and extensions never collide.
- **Schedule anchors.** In `generateSchedule`, a missing preferredWeekday or preferredMonthDay defaults to the firstDueDate's own weekday or day, so the first due is the firstDueDate itself. `nextDueDate` always returns the first anchor date strictly after its input, so the same stepper serves both the base schedule and extensions after an off-anchor rescheduled date.
- **Rounding.** Percent upfront and `effectiveBps` both round half-up. The validator rejects an upfront that rounds up to the full sanctioned amount.
- **totalNetDisbursed** = Σ netDisbursed over every contract in `contractsById`: active, closed and rolled over. It is a lifetime "cash lent" figure for the loaded book. A rollover's netDisbursed is already net of the settled old outstanding, so nothing is double counted.
- **totalCollected, receivedToday, collectedThisMonth, the chart's collected series and the calendar's collected** all count payments − reversals by `paidOn`. A `rolloverSettlement` is excluded because no cash moves. A reversal of a known non-payment, such as a settlement, moves no cash. A reversal whose original is outside the window is assumed to reverse a payment. A reversal therefore lands on its own date, and a day's collected can be negative.
- **Portfolio scope.** Receivable, overdue, todayDue, upcoming30, the chart's due series and the calendar's scheduled/overdue figures use only projections whose contract `isActive`; non-active projections passed in are skipped. Due figures include extension rows and exclude 0-due rescheduled rows.
- **upcoming30** = Σ unpaid remainder of open, non-overdue rows with 0 ≤ (due − today) ≤ 30, so today's rows are included. Each breakdown share is reported in bps of sanctionedReceivable (truncated; 0 when the receivable is 0).
- **Chart buckets.** weeks8 = 8 Monday-start weeks ending with the current week. months6/12 = calendar months ending with the current month. The last bucket is `isCurrent`, and its due figure covers the whole bucket, future days included. Labels are "d MMM" for the week start and "MMM" for a month.
- **Sort order.** The overdue list sorts by daysOverdue desc, then loanNo, contractId and seq. Severity is `critical` when daysOverdue > 3, otherwise `recent`. Today's items sort by loanNo, contractId and seq.
- **Memoisation.** All functions are pure. `PortfolioMetrics.collectionsSeries` and `calendarBuckets` compute on each call from the held inputs, and the provider layer memoises them.

Known limitations:
- Dart's lcov output has no branch records (BRDA), so branch coverage cannot be measured with the stock tooling. Line coverage is 100%, and the tests target every conditional explicitly. One defensive loop guard in the extension attribution (`qi < queue.length`) cannot be false, because Σ sources == S.
- Labels are English only (locale-free by design).

**Module Lead — Sprint 2 Review (attempt 1):**
Date: 2026-11-21

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- **Re-ran independently:** `flutter analyze` is clean, `flutter test` passes 284/284, and the domain purity test passes.
- **Coverage:** `domain/ledger` line coverage is 100% (464/464). Dart lcov has no branch data, so branches are covered by targeted tests.
- **Speed:** the benchmark runs 1,000 contracts in about 55–64 ms, against a 500 ms budget.
- **Hand-verified the Stitch reproduction test.** Weekly Tuesdays from 31 Oct 2023 give Inst 4 = 21 Nov and Inst 5 = 28 Nov. On 3 Dec:
  - Inst 5 is 5 days overdue and Inst 4 is 12 days overdue (partial);
  - paid ₹36,000, shortfall ₹14,000;
  - extensions are Inst 11 ₹10,000 on 9 Jan ("missed on 28 Nov (Inst. 5)") and Inst 12 ₹4,000 on 16 Jan ("partial on 21 Nov (Inst. 4)");
  - maturity 16 Jan, 12 cycles, cleared 36%.
  
  All match the expectations. The algorithm matches Section 2 point 3.
- **Interpretations accepted** (they refine the design and do not change requirements):
  1. Extension rows are labelled latest-first, so a late payment shrinks the tail row first and labels stay stable.
  2. Extensions are rolled forward so they are never dated in the past, which means never overdue themselves.
  3. "Collected" means cash: payments − reversals. Rollover settlement is excluded because no cash moves.
  4. Net disbursed sums all contracts (active + closed + rolledOver). A rollover's netDisbursed already excludes the settled balance, so there is no double count.
  5. Labels use "8 Oct" (no leading zero).
- **Hand-off note for the provider layer (Sprint 5+):** `collectionsSeries` and `calendarBuckets` are pure and recompute on each call. Memoise them in Riverpod providers keyed on the snapshot and today.
- No user-facing input exists yet. Validation lives in `validators.dart` and is covered by tests.

**Tester — Sprint 2 Results (attempt 1):**

Independent tests: `test/domain/ledger/tester/s2_{upfront_schedule,projection,excess_rollover,portfolio}_test.dart` (44 tests). `flutter analyze` is clean, and the full `flutter test` passes 328/328 (284 existing + 44 new).

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | ₹1,00,000 flat ₹7,000 | happy | upfront 7,000, net 93,000, 700 bps | as expected | pass |
| 2 | Percent 700 bps of 1L; half-up rounding on 333 paise × 50 bps | edge | 7,000; 2 paise | as expected | pass |
| 3 | 1L at 30k schedule | happy | 30k,30k,30k,10k, tenor 4, maturity = last due | as expected | pass |
| 4 | Monthly on the 31st from 31 Jan 2024 | edge | 31 Jan, 29 Feb, 31 Mar, 30 Apr (no drift after the Feb clamp) | as expected | pass |
| 5 | Monthly on the 30th in non-leap Feb; daily across the year end | edge | 28 Feb; 2 Jan | as expected | pass |
| 6 | Validation: sanctioned 0, upfront <0 or = sanctioned, % >100, installment 0 or > sanctioned, missing weekday/month day, payment 0 or > outstanding | failure | all rejected; valid terms pass | as expected | pass |
| 7 | Due today, unpaid | edge | `dueToday`, not overdue, no extension | as expected | pass |
| 8 | Partial 6k of 10k, next day | happy | overdue partial, 1 day; one ₹4,000 extension on 9 Jan, seq 11, "partial on 31 Oct (Inst. 1)"; maturity and cycles update; outstanding 94k | as expected | pass |
| 9 | Two missed weeks | happy | two ₹10k extensions 9/16 Jan, labelled latest-first; overdue 20k, max 8 days | as expected | pass |
| 10 | Late payment clears the 4k / pays 2.5k of it | edge | extension removed / shrinks to 1.5k | as expected | pass |
| 11 | Advance payment of 30k on day one | happy | rows 1–3 paid, next due Inst 4, no overdue | as expected | pass |
| 12 | Reschedule Inst 1 (full) to 15 Nov, today 8 Nov | edge | Inst 1 `rescheduled`; only Inst 2 overdue; one 10k extension, seq 12; base + moved = 1L; outstanding 1L | as expected | pass |
| 13 | Reversal of 10k after full payment | edge | settled, then reopened with outstanding 10k | as expected | pass |
| 14 | Two offline 5k payments over a 5k balance | edge | excess 5k, outstanding 0 | as expected | pass |
| 15 | Payment after rollover (rolledOver contract) | edge | excess = late payment | as expected | pass |
| 16 | Rollover: 1.5L new, flat 15k, old outstanding 60k | happy | net ₹75,000, valid | as expected | pass |
| 17 | Rollover net exactly 0; net −15k; new sanctioned 0; % > 100 | edge/failure | 0 is valid; the others are invalid with an error | as expected | pass |
| 18 | Portfolio KPIs on a 3-contract fixture (2 active, 1 closed) | happy | net disbursed 159.5k, receivable 139k, collected 31k, overdue 14k (2 rows, max 8 days) | as expected | pass |
| 19 | Receivable = sanctioned − paid even with extension rows | edge | 94k for c1 | as expected | pass |
| 20 | Today's due, and overdue list order and severity, incl. the 3/4-day boundary | edge | 5k/5k; [8,1] days; 8 critical, 1 recent; 3 days recent, 4 days critical | as expected | pass |
| 21 | Weekly chart buckets | edge | 8 buckets starting Monday, current = 6 Nov, collected 5k / 26k | as expected | pass |
| 22 | Monthly chart, and an empty book | edge | 6 buckets Jun–Nov; empty book gives zero KPIs, 0 bps | as expected | pass |
| 23 | No `double` for money in `lib/domain` and `lib/core/money` | failure | no `double` | grep finds only a doc comment forbidding it | pass |

**Bugs Found:** None.

**Sprint Test Summary:** 23 test cases (44 automated tests) passed, 0 failed.

**Human verification:** the user approved Sprint 2's money rules (2026-11-21).

### Sprint 3
**Sprint Goal:** Rules tests pass on the emulator for every collection × role. On a device a user can sign in with Google, set an MPIN, unlock with MPIN or fingerprint, hit the 5-try lockout, and auto-lock.

**kani-orchestrator:role-database-admin — Task 6 Firestore rules + indexes + rules tests:**

Files created/modified:
- `firebase/firestore.rules` — full company-scoped rules (helpers signedIn/isSelf/member/memberAfter/owner/stamped/isInt/nonNeg/onlyKeys/affectedKeys), every path, default deny
- `firebase/firestore.indexes.json` — the 8 composite indexes from Section 2
- `firebase/package.json`, `firebase/package-lock.json`, `firebase/vitest.config.js`, `firebase/.gitignore` — Node rules-test project (`@firebase/rules-unit-testing` 6, `firebase` 13, `vitest` 4); `npm test` = `firebase emulators:exec --only firestore --project demo-nordic "npx vitest run"`
- `firebase/test/rules.test.js` — 260 tests: collection × {owner, collector, other-company owner, signed-out} × {get, list, create, update, delete} matrix + dedicated write-path tests

Key decisions:
- Role ⇔ `ownerUids` consistency is enforced via `getAfter(company)` on member create/update/delete, so a member doc with role owner always pairs with `ownerUids` containing that uid (and a removed uid can't linger in `ownerUids` with owner powers).
- Invite accept is mutually bound: member create checks `get`(invite) pending+unexpired and `getAfter`(invite) accepted by self, same company + role; invite update checks `getAfter(members/self).inviteCode == code`.
- Collector contract updates: changed keys only [totalPaidPaise, lastPaymentOn, updatedAt, status, closedAt]; totalPaidPaise may only grow; status may stay as-is or move within active↔closed.
- Transactions: `stamped()` (recordedAt must be serverTimestamp), int amounts ≥ 0, payment > 0, reversal > 0 with reversesTxId, reschedule == 0; updates only `contractActive`.
- Contract create: ints, sanctioned > 0, 0 ≤ upfront < sanctioned, net == sanctioned − upfront (or < it when `rolledOverFromContractId` is set), totalPaidPaise == 0, status active, count ≤ 366.
- Invite create requires the code to match the 6-char alphabet `[2-9A-HJKMNP-Z]`, `expiresAt > now`, createdBy == caller.

Known limitations:
- **Client contract changes (for the Companies & members task):** (1) accepting an *owner* invite must also `arrayUnion(self)` on `companies/{cid}.ownerUids` in the same transaction (rules allow exactly that, nothing else); (2) an owner leaving / deleting their account (non-last owner) must `arrayRemove(self)` from `ownerUids` in the same batch as deleting their member doc; (3) member/membership docs are key-whitelisted (member: uid, role, displayName, phoneE164, status, inviteCode, invitedBy, joinedAt, schemaVersion; membership: companyId, companyName, role, joinedAt, schemaVersion).
- Added beyond outline: owner may update `users/{x}/memberships/{cid}` (role/companyName only) to keep the role in sync on role change; members may edit their own displayName/phoneE164.
- Installment updates use the same key whitelist for owners and collectors (per outline); owners cannot edit amountDuePaise after creation.
- Rules/indexes NOT deployed to `microfinance-loan-mgr` (awaiting approval).

**kani-orchestrator:role-ui-team — Task 7 Auth & lock:**

Files created/modified:
- `lib/core/config/app_config.dart` — web OAuth client id (client_type 3) as `googleServerClientId`, MPIN length / 5-try limit / default auto-lock / biometric reason
- `lib/features/auth/data/auth_repository.dart` — `AuthRepository` + `FirebaseAuthRepository` (google_sign_in v7 `initialize(serverClientId)` → `authenticate()` → `GoogleAuthProvider.credential(idToken)` → `signInWithCredential`), `reauthenticateWithGoogle`, `signOut` (Google + Firebase), `authStateChanges`, AppFailure mapping, fire-and-forget `users/{uid}` upsert via TypedRefs; `GoogleSignInGateway` seam
- `lib/features/auth/data/secure_key_value_store.dart` — `SecureKeyValueStore` seam, flutter_secure_storage impl, in-memory fake
- `lib/features/auth/data/mpin_store.dart` — per-uid `sha256(salt + pin + uid)` hex + 16-byte random salt, failure counter, 5-try lockout (wipes), biometric flag, autoLockMinutes (default 1)
- `lib/features/auth/data/biometric_service.dart` — local_auth 3 wrapper (`canCheck`, `authenticate(reason: 'Unlock Nordic Ledger')`)
- `lib/features/auth/application/auth_providers.dart` (+ `.g.dart`) — keepAlive providers for repo / storage / MPIN store / biometric
- `lib/features/auth/application/session_controller.dart` (+ `.g.dart`) — `AuthStage` {loading, signedOut, needsMpinSetup, locked, unlocked}, `SessionState`, sign-in, MPIN setup, PIN/biometric unlock, forgot MPIN, lockout, lock, sign-out
- `lib/features/auth/application/lock_controller.dart` (+ `.g.dart`) — `AppLifecycleListener` auto-lock after ≥ autoLockMinutes in background
- `lib/core/routing/app_router.dart` (+ `.g.dart`) — go_router with pure `authRedirect(stage, location)`; `/splash`, `/sign-in`, `/mpin/setup`, `/mpin`, `/home` (theme gallery); TODO for the Sprint 4 hasActiveCompany guard
- `lib/app.dart` — `MaterialApp.router`, starts the lock listener
- `lib/core/widgets/brand_mark.dart` — navy tile + white 3-bar ledger glyph with sage dot (CustomPainter), 96dp/r24 or 64dp/r16
- `lib/features/splash/presentation/splash_screen.dart` — splash per Stitch
- `lib/features/auth/presentation/screens/sign_in_screen.dart`, `mpin_setup_screen.dart`, `mpin_unlock_screen.dart` — screens per Stitch "1. Authentication & MPIN"
- `lib/features/auth/presentation/widgets/auth_layout.dart`, `google_g_mark.dart`, `device_only_note.dart`, `inline_error.dart`, `shake.dart` — shared auth widgets (420dp max column, local 4-colour G, footer, terracotta error + icon, wrong-PIN shake)
- `lib/core/theme/app_theme.dart` — new tokens: Google brand colours, `brandTileLg/Md`, `authContentMaxWidth`, `splashProgressWidth`, `progressBarHeight`, `googleMark`, `shakeOffset`, `AppRadii.xlAll`
- `pubspec.yaml` — `crypto` added as a direct dependency
- `android/app/src/main/kotlin/com/nordicledger/app/MainActivity.kt` — `FlutterFragmentActivity`
- `android/app/src/main/AndroidManifest.xml` — `USE_BIOMETRIC` permission
- `android/app/src/main/res/values{,-night}/styles.xml`, `android/app/build.gradle.kts` — LaunchTheme/NormalTheme now AppCompat parents (+ `androidx.appcompat:appcompat:1.7.1`), as local_auth requires to avoid crashes on Android ≤ 8 (minSdk 23)
- Tests: `test/features/auth/auth_fakes.dart`, `mpin_store_test.dart`, `session_controller_test.dart`, `auth_repository_test.dart`, `auth_screens_test.dart`, `test/core/routing/app_router_test.dart` (77 new tests; suite now 405)

Key decisions:
- **flutter_secure_storage 11 has no `encryptedSharedPreferences` option** (removed in v10). Its default `AndroidOptions` is the replacement (AES-GCM data, Keystore-wrapped RSA-OAEP key), so that is what we use, with a dedicated `storageNamespace`.
- Cold start or a fresh Google sign-in with an MPIN already on the device → `locked`; no MPIN → `needsMpinSetup`. A repeat auth-stream event for the same active uid doesn't reset the stage.
- Lockout: verify() wipes the MPIN on the 5th failure; the controller sets `signedOut` + `kLockoutMessage` *before* signing out, so the sign-in screen shows the notice. Signing in again forces MPIN setup.
- Forgot MPIN uses `User.reauthenticateWithCredential`, so picking a different Google account fails with "Use the same Google account you signed in with." (`user-mismatch` → ValidationFailure) and the MPIN stays.
- `users/{uid}` upsert runs on every Google sign-in with `merge: true`, and `createdAt` = the Auth account creation time, so it is idempotent. It is never awaited, and errors (denied or pending) are only logged. Compatible with Task 6's `allow write: if isSelf(uid)`.
- Biometric opt-in at setup only shows when `canCheck()` is true. "Use fingerprint" runs one real prompt and enables only if it succeeds. Unlock auto-prompts on open when enabled. A successful biometric unlock resets the MPIN failure counter.
- Auto-lock: the first hidden/paused event records the time (IST clock). On resume it locks if away ≥ autoLockMinutes. It only arms when the stage is unlocked.
- Router: the redirect is a pure function (unit-tested per stage); a `ValueNotifier<AuthStage>` is the `refreshListenable`. Unknown paths go to `/home` when unlocked.

Known limitations:
- Needs a real device:
  - the Google account picker / Credential Manager with the debug SHA-1;
  - the fingerprint prompt (FragmentActivity + AppCompat theme);
  - the auto-lock timing after real backgrounding;
  - the secure-storage persistence across app restarts.
- The `users/{uid}` write is denied server-side until Task 6's rules are deployed. It is logged and sign-in continues.
- Privacy / Terms links are no-ops (Sprint 8). The company · role line on the MPIN screen and the hasActiveCompany guard come in Sprint 4.
- autoLockMinutes is device-local (secure storage) as the task specified. `UserSettings.autoLockMinutes` in Firestore is not read yet. Settings (Sprint 8) should pick one source.

**Module Lead — Sprint 3 Review (attempt 1):**
Date: 2026-11-21

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- **Re-ran independently:** `flutter analyze` is clean and `flutter test` passes 405/405. The rules suite reported 260/260 on the `demo-nordic` emulator, and the rules syntax validated OK. Nothing was deployed to `microfinance-loan-mgr`.
- **MPIN.** `sha256(salt+pin+uid)` with a 16-byte `Random.secure()` salt, per-uid keys, a 5-attempt lockout, and secure storage backed by the Android Keystore. There are no `print` calls in `lib/`.
  - *Accepted limitation:* a 4-digit PIN has only 10k combinations, so a fast hash would not resist offline brute force if the Keystore-encrypted storage were extracted from a rooted device. A future hardening option is PBKDF2/Argon2 with high iterations. The MPIN is a convenience lock, and real identity is Google auth, so this is acceptable for v1.
- **Secrets.** The web OAuth client id in `app_config.dart` is public by design.
- **Rules deviations accepted.** They are stricter or necessary.
- **Interface obligations for later sprints:**
  1. **Sprint 4, invite accept transaction:** when `invite.role == owner`, the transaction must also `arrayUnion(self)` into `companies/{cid}.ownerUids`, or the rules deny it and the user would join without owner powers.
  2. **Sprint 4, role change:** promoting or demoting a member must update `ownerUids` (arrayUnion/arrayRemove) and `users/{uid}/memberships/{cid}.role` in the same batch.
  3. **Sprint 8, delete account / leave company:** a non-last owner must `arrayRemove(self)` from `ownerUids` in the same batch as deleting their member doc.
  4. **Sprint 5/6:** collectors may only increase `totalPaidPaise`, so owner-only reversals do the decrement. Payment/reversal amounts must be > 0 and reschedule audit transactions exactly 0, and a reversal needs `reversesTxId`. Installment `amountDuePaise` is immutable after create. Contracts are created active with `totalPaidPaise` 0 and ≤ 366 installments.
  5. **Sprint 8:** pick one source for `autoLockMinutes`. Recommended: device-local, because the lock is per device.
- **Android changes accepted:** `FlutterFragmentActivity`, AppCompat launch themes and `androidx.appcompat` (required by local_auth). flutter_secure_storage 11 no longer has the `encryptedSharedPreferences` flag; its default options are the replacement.
- **Deploy needed before on-device sign-in can write `users/{uid}`:** `firebase deploy --only firestore:rules,firestore:indexes --project microfinance-loan-mgr`. Pending user approval.

**Tester — Sprint 3 Results (attempt 1):**

New adversarial tests:
- `firebase/test/tester.test.js`: 12 tests, run on the `demo-nordic` emulator.
- `test/features/auth/tester/mpin_store_tester_test.dart`: 7 tests.
- `test/features/auth/tester/lock_router_tester_test.dart`: 11 tests.
- `test/features/auth/tester/mpin_unlock_tester_test.dart`: 4 tests.

Full-suite results:
- Rules: `npm test` passes 272/272 (260 + 12).
- Flutter: `flutter test` passes 427/427 (405 + 22), and `flutter analyze` is clean.
- Nothing was deployed and no production code was changed.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Collector of A gets B's contract by guessed id | failure | denied | denied | pass |
| 2 | Collector of A lists B's contracts | failure | denied | denied | pass |
| 3 | Collector of A gets an A contract (control) | happy | allowed | allowed | pass |
| 4 | Collector deletes a transaction | failure | denied | denied | pass |
| 5 | Collector sets contract status `rolledOver` | failure | denied | denied | pass |
| 6 | Collector decreases `totalPaidPaise` (200000 → 100000) | failure | denied | denied | pass |
| 7 | Collector sets a non-integer `totalPaidPaise` | edge | denied | denied | pass |
| 8 | Collector increases `totalPaidPaise` (control) | happy | allowed | allowed | pass |
| 9 | Signed-in non-member gets an invite by exact code | happy | allowed | allowed | pass |
| 10 | Signed-in user lists `invites` | failure | denied | denied | pass |
| 11 | Signed-out user gets an invite | failure | denied | denied | pass |
| 12 | Signed-out user reads a contract | failure | denied | denied | pass |
| 13 | MPIN not stored in plain text (no stored value equals the PIN or its unsalted sha256; hash is 64 hex, salt is 32 hex) | happy | no plaintext | no plaintext | pass |
| 14 | Same PIN for two uids gives different hashes | edge | differ | differ | pass |
| 15 | Re-setting the same PIN rotates the salt and hash | edge | new hash | new hash | pass |
| 16 | 5 wrong tries wipe the MPIN; a 6th attempt with the right PIN fails (store) | failure | locked out, not ok | locked out, not ok | pass |
| 17 | Lockout of one uid leaves another uid's MPIN intact | edge | u2 unlocks | u2 unlocks | pass |
| 18 | Right PIN resets the failure counter | happy | counter 0 | counter 0 | pass |
| 19 | Invalid PIN formats (3 or 5 digits, letters, space, empty) are rejected at setup | failure | ArgumentError, no MPIN | ArgumentError, no MPIN | pass |
| 20 | Auto-lock: away 59.999 s with the 1-min default | edge | unlocked | unlocked | pass |
| 21 | Auto-lock: away exactly 60 s | edge | locked | locked | pass |
| 22 | Auto-lock: away 61 s | edge | locked | locked | pass |
| 23 | Auto-lock with a 5-min setting: 4:59 vs 5:01 | edge | unlocked / locked | unlocked / locked | pass |
| 24 | hidden then paused keeps the first timestamp (40 s + 30 s away) | edge | locked | locked | pass |
| 25 | Resume without a background event | edge | no-op | no-op | pass |
| 26 | Unlocked user opens /sign-in, /mpin, /mpin/setup or /splash | failure | → /home | → /home | pass |
| 27 | Unlocked user on /home | happy | no redirect | no redirect | pass |
| 28 | Unlocked user on an unknown path | edge | → /home | → /home | pass |
| 29 | Signed-out user opens /home or /mpin | failure | → /sign-in | → /sign-in | pass |
| 30 | Locked, needs-setup and loading users open /home | failure | → /mpin, /mpin/setup, /splash | as expected | pass |
| 31 | `wrongMpinMessage` pluralises the tries | happy | "4 tries" / "1 try" | as expected | pass |
| 32 | Unlock screen: each wrong PIN shows 4, 3, 2 tries left | happy | messages shown | shown | pass |
| 33 | Unlock screen: right PIN after a wrong one | happy | unlocked | unlocked | pass |
| 34 | Controller: 5 wrong PINs → signedOut and signOut called once; a 6th `unlockWithPin` with the right PIN | failure | not ok, stays signedOut, MPIN gone | as expected | pass |

Note: on its first run, test 13 failed once because of the test itself, not the app. It checked for the substring "4821" anywhere in the stored values, and a random hex salt or hash can contain that by chance. The check now uses exact equality, and 6 reruns passed.

**Needs human verification on a device** (cannot be automated here):
- Google account picker / Credential Manager with the debug SHA-1.
- Fingerprint prompt (FragmentActivity + AppCompat theme).
- Real auto-lock after the app is backgrounded.
- Secure-storage persistence across app restarts.
- The `users/{uid}` upsert stays denied until the rules are deployed.

**Bugs Found:** none.

**Sprint Test Summary:** 34 passed, 0 failed.

**Deploy:** on user approval (2026-11-21), `firestore.rules` and the 8 composite indexes were deployed to `microfinance-loan-mgr` (rules compiled and released).

**Human verification:** the orchestrator ran the build on the user's emulator: the sign-in screen rendered and the Google sign-in flow launched. The user completed Google sign-in and the MPIN flows on the emulator and reported "tested looks good". Firestore confirms a `users/{uid}` doc (schemaVersion 1) was created under the live rules. Sprint 3 approved.

### Sprint 4
**Sprint Goal:** A new user registers a company and becomes owner. The owner invites a collector via WhatsApp/SMS. The collector joins with the code, sees only that company, and switches companies. Revoke, role change and the last-owner guard work.

**kani-orchestrator:role-ui-team — Task 8 Companies & onboarding:**

Files created/modified:
- `lib/core/firebase/firebase_providers.dart` — `firestoreProvider` (tests override with FakeFirebaseFirestore); `auth_providers.dart` now uses it.
- `lib/core/phone/indian_phone.dart` — `IndianPhone.toE164 / format ("+91 98450 12890") / nationalDisplay` + `IndianMobileInputFormatter` (5+5 grouping).
- `lib/core/validation/onboarding_validators.dart` — company name 2–80 after trim, display name, `InviteCode` (alphabet `23456789ABCDEFGHJKMNPQRSTUVWXYZ`, sanitize, `fromReferrer`).
- `lib/core/errors/app_failure.dart` — new `InviteUnavailableFailure` (accepted / revoked invite).
- `lib/core/widgets/phone_field.dart` — +91 prefix input, tabular, validator.
- `lib/core/theme/app_theme.dart` — tokens `onboardingMaxWidth`, `codeBoxWidth/Height`, `avatarSm/Md`.
- `lib/features/onboarding/data/company_repository.dart` — `registerCompany` (one WriteBatch: company + owner member + membership + user_settings merge; uuid v4 cid; nextLoanNo 0), `watchMemberships`, `watchCompany`, `watchMember`, `deleteOwnMembership`.
- `lib/features/onboarding/data/invite_repository.dart` — `InvitePreview`, `lookup` (server-only get), `accept` (online `runTransaction`; owner invites `arrayUnion` ownerUids).
- `lib/features/onboarding/data/user_settings_repository.dart` — get / watch / set `activeCompanyId` (merge patch).
- `lib/features/onboarding/data/cache_reset_flag.dart` — secure-storage flag for "clearPersistence on next cold start".
- `lib/features/onboarding/data/install_referrer_source.dart` — reads Play install referrer `code=` once per install; all failures ignored.
- `lib/features/onboarding/application/onboarding_providers.dart` — repo providers, `PendingInviteCode`, `installReferrerBootstrap`.
- `lib/features/company/application/company_providers.dart` — `currentUid`, `memberships`, `userSettings`, `activeCompanyId` (settings → first membership), `companyGate`, `activeMembership`, `activeCompany`, `currentMember`, `currentRole`, `activeCompanyName`, `CompanyNotice`, `CompanyAccessGuard` (removed-member flow), `CompanyActions` (register / lookup / accept / switchTo).
- `lib/features/company/presentation/widgets/{role_pill,company_avatar,company_switcher_sheet}.dart` — role pill, initials tile, adaptive switcher sheet.
- `lib/features/onboarding/presentation/screens/{register_company_screen,join_company_screen}.dart` — Stitch 0 / 0b.
- `lib/features/onboarding/presentation/widgets/{account_chip,onboarding_layout,invite_code_boxes,invite_preview_card}.dart`.
- `lib/features/dashboard/presentation/screens/home_screen.dart` — placeholder Dashboard in AdaptiveScaffold, header "{Company} ▾ · {Role}" opens the switcher, "Dashboard coming in Sprint 7".
- `lib/core/routing/app_router.dart` — `appRedirect` (auth + company guard, `/join?code=` deep link, pending code), onboarding routes, `/dev/gallery` (debug only); `authRedirect` kept as a ready-company wrapper.
- `lib/app.dart` — watches guard + referrer bootstrap; shows `CompanyNotice` as a snackbar.
- `lib/bootstrap.dart` — `clearFirestoreCacheIfScheduled` before any Firestore read.
- `lib/features/auth/presentation/screens/mpin_unlock_screen.dart` — "{Company} · {Role}" under the greeting.
- `android/app/src/main/AndroidManifest.xml` — `nordicledger://app/join?code=…` intent filter + `flutter_deeplinking_enabled`.
- `pubspec.yaml` — `android_play_install_referrer: ^0.4.0`.
- Tests: `test/core/phone/indian_phone_test.dart`, `test/core/validation/onboarding_validators_test.dart`, `test/core/routing/onboarding_redirect_test.dart`, `test/features/onboarding/{onboarding_repositories,onboarding_screens,cache_and_referrer}_test.dart`, `test/features/onboarding/onboarding_test_support.dart`, `test/features/company/{company_providers,company_switcher}_test.dart`; `test/features/auth/auth_fakes.dart` (AuthHarness now overrides Firestore + referrer); `test/core/routing/app_router_test.dart` (sign-up now lands on Register).
- `firebase/test/sprint4_flows.test.js` — replays the exact register batch, collector + owner accept transactions, and removal cleanup against the emulator (11 tests).

Key decisions:
- **Register is offline-tolerant:** the batch is committed with an 8 s grace (`commitGrace`). A rules rejection while online surfaces as an error; with no ack in time it is treated as queued (already in the cache) and the user proceeds.
- **user_settings uses an untyped merge patch** `{activeCompanyId, updatedAt: serverTimestamp, schemaVersion}`, so a second company never resets notification prefs. Reads still decode with `ModelCodecs.userSettings`.
- **Lookup is server-only** (`Source.server`) with a 20 s deadline → `offlineRequired`. Accept is `runTransaction` (online-only, per CLAUDE.md). Member displayName/phone default to the invite's invitee details. `activeCompanyId` is a separate queued write after the transaction.
- **Removed-member detection never fires on a cache miss:** `watchMember` ignores "does not exist" snapshots that come from the cache, and treats a server not-exists or `permission-denied` as removal. The guard handles two signals: (a) the member doc is gone, so the company is hidden and the stale membership is self-deleted; (b) the active company drops out of memberships (owner deleted the index). Either way the app shows "You no longer have access to {company}" once, writes the next membership (or null → onboarding) to `user_settings`, and sets the secure-storage flag. Sign-out and normal switches are excluded. Side effects run in a microtask to avoid re-entrant provider rebuilds.
- **Router:** onboarding screens stay reachable when a company exists (Join another / Register new). `/join?code=` while locked is held in `PendingInviteCode` and opened after unlock. The install referrer feeds the same pending code.
- `currentRoleProvider` = member doc role (rules' source of truth), falling back to the membership index while the member doc is not yet loaded (offline cold start).
- Owner mobile is required on Register. The business phone and city are optional.
- The join code boxes are one invisible TextField under 6 painted boxes, so keyboard paste and autofill work. Invalid letters (0/O/1/I/L) are kept and explained, not silently dropped. "Paste from clipboard" extracts `code: XXXXXX` from a pasted WhatsApp/SMS message.

Known limitations:
- **Deep link is a custom scheme** (`nordicledger://app/join?code=`). There is no verified https App Link because there is no web domain. The invite message (Task 9) must use this scheme, or the Play referrer URL `https://play.google.com/store/apps/details?id=com.nordicledger.app&referrer=code%3DXXXXXX`.
- The Play install referrer works only for Play-installed builds. It cannot be exercised with a sideloaded debug APK (it fails quietly by design). `android_play_install_referrer` 0.4.0 is old (compileSdk 33, Kotlin 1.8) but builds with the current toolchain.
- `fake_cloud_firestore` cannot simulate `permission-denied` or cache metadata. Those branches of `watchMember` are covered only by the emulator rules test (denied read after removal) and by code review.
- `firebase/test/sprint4_flows.test.js` mirrors the Dart payloads by hand. If the models change, update both.
- Home is a placeholder: the other nav destinations show an EmptyState.
- Not verified on a device: Google sign-in → register → home on the live project, the deep link via `adb shell am start -a android.intent.action.VIEW -d "nordicledger://app/join?code=XXXXXX"`, and `clearPersistence()` on the cold start after a removal.

**kani-orchestrator:role-ui-team — Task 9 Members & invites:**

Files created/modified:
- `firebase/firestore.rules` — **RULES CHANGE (needs redeploy):** `invites` `allow list: if signedIn() && owner(resource.data.companyId)` (was `if false`). Only a query constrained by `companyId == <cid>` where the caller is an owner passes. Unconstrained or foreign-company listing is still denied for everyone. No index change: the query is two equality filters, and it is sorted on the client.
- `firebase/test/sprint4_flows.test.js` — +27 tests replaying createInvite (collision get + set), the owner pending-invites query, revoke, resend-of-expired, changeRole promote/demote/self-demote, removeMember (collector / co-owner), the last-owner denials, and collector / other-owner / non-member denials for each.
- `firebase/test/rules.test.js` — the "denies listing invites" test now covers unconstrained listing; a new test checks that only the owner can run the `companyId`-scoped query (collector, other owner and non-member are denied). The matrix row (unconstrained list denied for all) is unchanged.
- `lib/features/onboarding/data/invite_repository.dart` — `generateCode` (`Random.secure()`, injectable), `createInvite` (online: server reads of company + caller member, up to 5 collision-checked `get`s, then set with pending status and +7 d expiry), `watchPendingInvites` (`companyId` + `status == pending`, newest first), `revokeInvite` (status only, offline-tolerant), `resendInvite` (same invite if unexpired; otherwise a fresh code, then revoke the old one).
- `lib/features/company/data/members_repository.dart` — `LastOwnerGuard` (client mirror of `soleOwner`), `watchMembers` (owners first), `changeRole` and `removeMember`, each one WriteBatch (member + `ownerUids` arrayUnion/arrayRemove + membership role/delete).
- `lib/features/company/data/invite_share_service.dart` — WhatsApp (`wa.me`, external app then browser fallback), SMS, share_plus and clipboard. The platform calls are injectable.
- `lib/features/company/application/invite_message.dart` — `InviteChannel` and `InviteMessage` (exact message text, Play referrer link, deep link, wa.me / sms URIs with `Uri.encodeComponent`).
- `lib/features/company/application/members_providers.dart` (+ `.g.dart`) — repo / share-service providers, `companyMembers`, `pendingInvites` (owner only; collectors get an empty list and no query), `activeOwnerUids`, `MembersActions`.
- `lib/features/company/presentation/members_screen.dart` — Stitch 9. App bar "Members" + company subtitle. Owner: invite card, pending invites, members with kebab. Collector: read-only list. Expanded owner view is two columns (form 5 | lists 7).
- `lib/features/company/presentation/invite_sender.dart` — `sendInvite` (snackbars for unavailable WhatsApp/SMS and for "Invite code X copied") and the Resend share sheet (`showAdaptiveSheet`).
- `lib/features/company/presentation/widgets/{invite_form_card,invite_send_buttons,invite_message_card,pending_invite_tile,member_tile,member_avatar}.dart`.
- `lib/core/validation/onboarding_validators.dart` — `inviteeName`.
- `lib/core/theme/app_theme.dart` — `AppTextStyles.codeMono` token for the code chip.
- `lib/core/routing/app_router.dart` — `AppRoutes.members = '/settings/members'`, `companyShell` set (home + members) allowed when the company is ready; route added.
- `lib/features/dashboard/presentation/screens/home_screen.dart` — temporary header kebab "Members & invites" (owner) / "Members" (collector) until Settings in Sprint 8.
- `android/app/src/main/AndroidManifest.xml` — `<queries>` for https VIEW, sms SENDTO/VIEW, text/plain SEND, and the `com.whatsapp` / `com.whatsapp.w4b` packages.
- Tests: `test/features/company/members_repository_test.dart`, `invite_message_test.dart`, `members_screen_test.dart` (owner and collector at 400 and 1200, validation, WhatsApp create + preview + copy reuse, WhatsApp-unavailable snackbar, last-owner disabled, co-owner enabled, revoke and remove confirmations, route redirect); `company_switcher_test.dart` (+ Home menu → MembersScreen).

Key decisions:
- **Pending-invite listing needed a rules change.** List was `false` for everyone, and the brief forbids mirror collections, so the minimal owner-scoped list rule was added. The `get(companyPath(resource.data.companyId))` check works for queries because the `companyId` equality is in the query. Emulator tests prove an unconstrained list is still denied, even for owners. Section 2's "list: false" line is now out of date; I left it for the Tech Lead / BA to update.
- `createInvite` takes `cid` + `uid` and reads the company name/city and the caller's `displayName` (for `createdByName`) from the server. These reads double as the online check. Any timeout maps to `OfflineRequiredFailure`. Running out of collision attempts throws `UnknownFailure`.
- The form creates the invite on the first send action (WhatsApp / SMS / Share / Copy). Later actions reuse it until name, mobile or role changes, so trying several channels never mints several codes. "Invite someone else" resets the form.
- Pending invites include expired-but-pending ones, shown in terracotta as "Code X · expired" with "Resend new code". Expiry copy: "expires in N days" (ceil), or "expires today" when under 24 h.
- `changeRole` / `removeMember` read the company and member with a default `get` (cache-capable) and commit with an 8 s grace, so they queue offline like other batches. `revokeInvite` is also offline-tolerant. Only create (and resend-of-expired) needs a connection.
- Last-owner guard: in the kebab, "Make collector" and Remove are disabled, the Remove item reads "Last owner can't be removed", and a lock note appears under the row. The repository rejects these too, before the rules would.
- An owner can demote or remove themselves when another owner exists. The confirmation copy changes ("Leave {company}?"), and the existing `CompanyAccessGuard` handles the switch-out.

Known limitations:
- **Redeploy needed:** `firestore.rules` changed (invites `list`). `firestore.indexes.json` is unchanged. Until the rules are redeployed, the live project denies the owner's pending-invites query, and the section shows "Pending invites can't be loaded right now." Creating, revoking, role change and removal work under the deployed rules.
- WhatsApp / SMS / share intents, the browser fallback when WhatsApp is not installed, and the Android 11+ `<queries>` were not exercised on a device. Unit tests use a fake launcher.
- `fake_cloud_firestore` ignores rules and `Source.server`, so the offline path of `createInvite` and the rule denials are covered only by the emulator tests and code review.
- Members are listed by `displayName` from the member doc. There is no profile edit yet (Sprint 8).

**Module Lead — Sprint 4 Review (attempt 1):**
Date: 2026-11-21

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- **Re-ran independently:** `flutter analyze` is clean and `flutter test` passes 548/548. The rules suite reported 310/310, including `sprint4_flows.test.js`, which replays the exact client payloads for register, accept (owner + collector), create/revoke invite, change role and remove member. There are no `print` calls in `lib/`.
- **Sprint 3 interface obligations met:**
  - the owner-invite accept does `arrayUnion` on `ownerUids` inside the transaction (a test proves it is denied without it);
  - changeRole and removeMember keep the member doc, `ownerUids` and the membership role in one batch;
  - the last-owner guard is enforced on the client and by the rules.
- **Rules change (accepted):** `invites` `list` is now allowed only for an owner of `resource.data.companyId`, with the query constrained by `companyId == cid`. An unconstrained list is still denied for everyone, so codes can't be enumerated. Section 2's rules outline is updated to match. **This needs a redeploy of `firestore.rules`.** Indexes are unchanged.
- **Accepted decisions:**
  - register works offline with an 8 s server-ack timeout;
  - removal is detected only on server-confirmed absence or permission-denied, never on cache-only misses;
  - deep link `nordicledger://app/join?code=` plus the Play referrer `code%3D…`;
  - one invite is reused across share channels until the form changes;
  - owner mobile is required on Register.
- **Validation:** company name 2–80, +91 10-digit phones, code alphabet and length, and invitee name/phone are all covered by widget tests.
- **Known residual risks:** `android_play_install_referrer` 0.4.0 is old but builds. fake_cloud_firestore can't simulate permission-denied, so those branches are covered by the emulator rules tests plus review.

**Tester — Sprint 4 Results (attempt 1):**

New test files: `test/features/company/tester/s4_message_and_code_test.dart` (10), `s4_invite_lookup_test.dart` (8), `s4_members_widgets_test.dart` (4), `firebase/test/tester_s4.test.js` (10). Full runs: `flutter analyze` clean; `flutter test` 570/570 (was 548); `npm test` 320/320 (was 310).

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Invite message text ("Raju & Sons Finance", Collector, K7Q2MD) | happy | Company in `*…*`, role, code, Play referrer `code%3D…`, deep link | as expected | pass |
| 2 | wa.me URI for "+91 98450 12890" | edge | `wa.me/919845012890` (no `+`), `&`→`%26`, no raw spaces, `text` decodes to the exact message | as expected | pass |
| 3 | sms URI body | edge | `sms:+919845012890?body=`, body encoded, decodes back exactly | as expected | pass |
| 4 | Owner role label | happy | "as Owner." | as expected | pass |
| 5 | 5000 generated codes (seeded Random) | edge | Only the allowed alphabet, never 0/O/1/I/L; all 31 chars appear | as expected | pass |
| 6 | `InviteCode.isValid` with 0/O/1/I/L, 5 chars, lowercase | failure | rejected | rejected | pass |
| 7 | Company name of 1 char (and " A ") vs 2 chars | edge | 1 rejected, 2 ok | as expected | pass |
| 8 | Company name 80 / 81 / whitespace-only / padded 80 | edge | 80 ok, 81 rejected, blank rejected, trim before length | as expected | pass |
| 9 | Phone with spaces, +91, 91, 0 prefix, dash | edge | all normalise to +919845012890 | as expected | pass |
| 10 | Bad phones (starts with 1, 9 digits, +1, 12 digits), empty required | failure | rejected | rejected | pass |
| 11 | Lookup of an invite expired 1 minute ago | failure | ExpiredFailure | ExpiredFailure | pass |
| 12 | Accept an expired invite | failure | ExpiredFailure, no member/membership written | as expected | pass |
| 13 | Lookup + accept an already-accepted code | failure | InviteUnavailableFailure | as expected | pass |
| 14 | Accept the same code twice | failure | 2nd accept → InviteUnavailable; invite accepted by the first uid | as expected | pass |
| 15 | Revoked code lookup | failure | InviteUnavailableFailure | as expected | pass |
| 16 | Lowercase/padded code; unknown code | edge | normalised and found; unknown → NotFound | as expected | pass |
| 17 | Malformed code (has O; 3 chars) | failure | ValidationFailure | as expected | pass |
| 18 | Accept an owner invite | happy | uid in ownerUids, member role owner, name from the invite | as expected | pass |
| 19 | Collector on Members screen | auth | No invite card, send buttons, pending codes, revoke or kebab | as expected | pass |
| 20 | Last owner kebab vs a collector's kebab | edge | Own Remove disabled with "Last owner can't be removed"; Remove on the collector enabled | as expected | pass |
| 21 | Repository removeMember / changeRole(collector) for the last owner | failure | ValidationFailure, member doc unchanged | as expected | pass |
| 22 | Switcher with 2 companies | happy | Both rows; A row pill = Owner, B row pill = Collector; tap B → user_settings.activeCompanyId = b | as expected | pass |
| 23 | Rules: owner of A lists A's invites (control) | happy | allowed | allowed | pass |
| 24 | Rules: collector of A lists A's invites | auth | denied | denied | pass |
| 25 | Rules: owner of A lists B's invites | auth | denied | denied | pass |
| 26 | Rules: owner lists with no companyId filter (status only / bare collection) | auth | denied | denied | pass |
| 27 | Rules: owner lists with `companyId in [A, B]` | auth | denied | denied | pass |
| 28 | Rules: collector invite accepted as collector (control) | happy | allowed | allowed | pass |
| 29 | Rules: collector invite accepted with member role owner | auth | denied | denied | pass |
| 30 | Rules: self-create a member doc with no invite | auth | denied | denied | pass |
| 31 | Rules: removed collector reads company / members / another member afterwards | auth | allowed before, all denied after | as expected | pass |
| 32 | Rules: removed member re-creates their own member doc | auth | denied | denied | pass |

**Bugs Found:** None.

**Needs human verification on a device (not testable here):** WhatsApp launch (`wa.me`, browser fallback when WhatsApp is missing) and the SMS app opening with the pre-filled body; the `nordicledger://app/join?code=` deep link (cold and warm, locked and unlocked); the Play install-referrer pre-fill (Play-installed build only); the two-account end to end flow (owner invites → collector installs, signs in, joins, sees only that company; owner removes them → switch-out notice + cache cleared on the next cold start); and the rules redeploy for invite `list` (redeploy to the real project is not done by the tester).

**Sprint Test Summary:** 32 passed, 0 failed.

**Deploy:** on user approval (2026-11-21), the updated `firestore.rules` (owner-scoped invite list) was redeployed to `microfinance-loan-mgr`.

**Human verification:** the build was installed on the user's emulator (reinstalled after `INSTALL_FAILED_INSUFFICIENT_STORAGE`, which reset the local sign-in and MPIN). The user verified and approved Sprint 4 (2026-11-21). Sprints 1–4 committed and pushed to `main` per the user's request.

### Sprint 5
**Sprint Goal:** An owner adds borrowers and creates contracts, including offline, with a correct net-disbursed figure and an auto-generated schedule. The owner views the timeline and reschedules an installment. Data syncs to the second device.

**kani-orchestrator:role-ui-team — Task 10 Borrowers:**

Files created/modified:
- `lib/features/borrowers/data/borrower_repository.dart`: `watchBorrowers` (archived == false, orderBy nameLower), `watchBorrower`, `createBorrower` (uuid v4, nameLower, E.164, client timestamps, one doc write), `updateBorrower`, `archiveBorrower`. Also `WriteOutcome` {synced, queued} and `awaitServerAck`, which uses a 2 s ack grace.
- `lib/features/borrowers/data/contact_launcher.dart`: `tel:` dialer and `wa.me` with a browser fallback. Injectable for tests.
- `lib/features/contracts/data/ledger_snapshot_repository.dart`: the shared read side. It holds the active contracts, installments and transactions listeners, plus on-demand queries: borrower history contracts and transactions, and per-contract contract, installments and transactions.
- `lib/features/contracts/application/ledger_providers.dart`: the three live stream providers, `ProjectionMemo`, `projectionMemoProvider`, `activeProjectionsProvider` and `projectionsByBorrowerProvider`.
- `lib/features/contracts/application/loan_label.dart`: "Loan #04", and the frequency and payment-mode labels.
- `lib/features/contracts/presentation/screens/contract_placeholder_screen.dart`: placeholders for `/contracts/new?borrowerId=`, `/contracts/{id}` and `/contracts/{id}/pay`.
- `lib/features/borrowers/application/borrower_providers.dart`: `borrowersProvider`, `borrowerProvider(id)`, `BorrowerQueryState`, `borrowerItemsProvider`, `borrowerSearchProvider`, the history providers, `borrowerSummaryProvider(id)`, `BorrowerActions` and `contactLauncherProvider`.
- `lib/features/borrowers/application/reminder_message.dart`: the polite WhatsApp reminder text, naming the earliest open installment.
- `lib/domain/ledger/borrower_summary.dart` (exported from `ledger.dart`): pure `Standing`, `contractStanding`, `dueWithinWeek`, `borrowerListStats`, `LedgerEntry` (balance after) and `summarizeBorrower`.
- `lib/core/time/today_provider.dart`: the `Today` notifier (`todayProvider`, `refresh()`, `untilMidnight()`).
- `lib/core/widgets/day_ticker.dart`: refreshes `todayProvider` at IST midnight and on resume. It wraps the home shell.
- `lib/core/validation/borrower_validators.dart`: name 2–80, duplicate-phone lookup and its message.
- `lib/features/borrowers/presentation/screens/borrowers_screen.dart`: the Borrowers tab, using `ListDetailLayout` (40/60 split on expanded, push on compact/medium).
- `lib/features/borrowers/presentation/screens/borrower_profile_screen.dart`: the `/borrowers/{id}` page.
- `lib/features/borrowers/presentation/widgets/`:
  - `borrower_list_pane.dart`: search, filter chips, owner-only "Add borrower", and the empty states.
  - `borrower_row.dart`: a list row, with the selected state shown as a navy 1px border on the pressed tint.
  - `standing_pill.dart`: the status pill.
  - `borrower_profile_view.dart`: the header, tiles, Call/WhatsApp/New loan, the Active/Ledger/Closed toggle and Recent receipts. Owners also get Edit and Archive.
  - `active_contract_card.dart`, `closed_contract_card.dart` and `ledger_entry_tile.dart`.
  - `borrower_form.dart`: an adaptive sheet with the "Saved · will sync" copy.
- `lib/core/routing/app_router.dart`: `AppRoutes.borrower/newContract/contract/recordPayment` and `inCompanyShell()` prefix matching, plus the routes.
- `lib/features/dashboard/presentation/screens/home_screen.dart`: the Borrowers destination is wired, with `DayTicker` around the shell.
- `lib/core/theme/app_theme.dart`: new tokens `AppSizes.avatarLg`, `AppSizes.clearedBarHeight` and `AppInsets.listRow`.
- `android/app/src/main/AndroidManifest.xml`: a `tel` scheme in `<queries>` for Android 11+.
- Tests:
  - `test/domain/ledger/borrower_summary_test.dart` (12);
  - `test/features/borrowers/borrower_test_support.dart`;
  - `borrower_repository_test.dart` (9), `borrower_providers_test.dart` (12) and `borrowers_screen_test.dart` (14);
  - `test/core/routing/onboarding_redirect_test.dart` (+1 test, +1 assertion block);
  - `firebase/test/sprint5_borrowers.test.js` (14).

Key decisions:
- **Writes are offline-tolerant.**
  - A borrower write is one `set`/`update`. It lands in the cache at once and waits at most 2 s for the server ack.
  - On a timeout the result is `queued`, and the snackbar says "Saved · will sync". Otherwise it says "Borrower added" / "Borrower updated" / "Borrower archived".
  - Errors from the rules are mapped to `AppFailure` and shown inline.
- **Client timestamps.** `createdAt`/`updatedAt` come from the clock (`nowIst().toUtc()`), not `serverTimestamp`. The `Borrower` model needs non-null timestamps, and a pending server timestamp reads back as null from the cache.
- **Duplicate phone blocks the save.** Uniqueness within the company is checked on the client against the cached non-archived list. It shows a terracotta warning ("This mobile is already saved for {name}.") and disables Save. Rules can't enforce uniqueness, so a concurrent offline duplicate is still possible.
- **History queries need no new index.**
  - `contracts` uses `borrowerId == x && status in [closed, rolledOver]`, which is covered by the existing (status, borrowerId) index.
  - `transactions` uses `borrowerId == x && contractActive == false` (equality-only merge).
  - Active-contract transactions come from the live listener, so they are not read twice.
- **Aggregates:**
  - exposure = Σ projection outstanding;
  - lifetime lent = Σ sanctioned of all known contracts, excluding cancelled ones;
  - collected = Σ payment − Σ reversal of payments (the same rule as portfolio metrics);
  - "Bal ₹X" = sanctioned − running paid pool (payment + settlement − reversal) per contract, floored at 0;
  - reschedule audit rows are left out of the ledger, which lists newest first.
- **Status:** Overdue Nd (terracotta) beats Due today (amber), which beats On track (sage), then "No active loan". "Due this week" means an open installment due today through today + 6, not counting overdue rows.
- **Memoisation.** `ProjectionMemo` compares the contract doc, its installments and its transactions (each sorted by id, compared by value) and `today`. Unchanged inputs return the identical `ContractProjection`. There is one memo per active company. `activeProjectionsProvider` returns `AsyncLoading` while any listener `isLoading`, so a company switch never mixes data from two companies.
- **Day ticker.** The midnight timer and the resume hook live in a widget (`DayTicker`), not in the provider. Widget tests that never mount the shell then have no pending timers.
- **Archive** is owner-only. It is refused while the borrower has active loans, and it needs a confirmation.
- **Copy.** "+ New loan" is shown to owners only. Record ₹X is shown to everyone, since collectors record payments. The Record button sits under "Next ₹X" (full width) so the card survives 1.3× text at 360dp.

Known limitations:
- `firestore.rules` and `firestore.indexes.json` are **unchanged**, so no redeploy is needed. The new rules tests pass against the deployed rules file.
- The "Saved · will sync" path, the `tel:` / `wa.me` launches and the Android 11 `<queries>` were not exercised on a device. The queued path is unit-tested through `awaitServerAck`.
- `/contracts/new`, `/contracts/{id}` and `/contracts/{id}/pay` are placeholders. Task 11 replaces the first two and Sprint 6 the third.
- The closed tab shows sanctioned, paid and disbursed date. It does not show a closed date, because `closedAt` → IST civil date needs the tz database in UI code (left for Task 11's detail screen).
- `ProjectionMemo` compares each contract's lists by value on every snapshot. That is O(docs), and fine at the target scale. It has not been benchmarked separately at 1,000 contracts.
- Stitch HTML for T5 / screen 5 could not be downloaded (auth required). The layout follows the Section 0 inventory and CLAUDE.md tokens.

Verification: `dart run build_runner build` ok; `flutter analyze` no issues; `flutter test` 618/618 (was 570); `cd firebase && npm test` 334/334 (was 320); `flutter build apk --debug` built `build/app/outputs/flutter-apk/app-debug.apk`. Not deployed, not committed.

**kani-orchestrator:role-ui-team — Task 11 Contracts:**

Files created/modified:
- `lib/features/contracts/data/contract_repository.dart` — `createContract` (validate → one batch: contract + N base installments + disbursement tx + company `nextLoanNo: increment(1)`) and `reschedule` (source `rescheduledOutPaise: increment(x)` + `rescheduledToIds: arrayUnion`, new `rescheduled` installment at maxSeq + 1, 0-amount `reschedule` tx with `rescheduleInfo`). `CreateContractCommand`, `RescheduleCommand`, `LedgerActor`, `LedgerWriteResult`.
- `lib/core/firebase/write_outcome.dart` — `WriteOutcome` + `awaitServerAck` moved here from the borrower repository (re-exported there, so existing imports still work).
- `lib/features/contracts/application/contract_draft.dart` — pure `ContractDraft` (live upfront / net / effective bps / cycles / errors / schedule), `defaultFirstDue`, `parsePercentBps`, `formatBpsPercent`.
- `lib/features/contracts/application/contract_providers.dart` — `contractRepositoryProvider`, per-contract `contractDoc/Installments/Transactions` streams, `contractViewProvider(id)` (projection + docs + row settlements, any status), `TimelineFilter`, `ledgerActorNameProvider`, `ContractActions` (create / reschedule).
- `lib/features/auth/application/device_id_provider.dart` — per-install uuid in secure storage, stamped as `deviceId`.
- `lib/domain/ledger/row_settlement.dart` (exported) — `rowSettlements`: cleared date + mode of each paid row (FIFO replay, reversals un-clear). `validators.dart`: `validateReschedule` + `LedgerFields.newDueDate`.
- `lib/features/contracts/presentation/screens/create_contract_screen.dart` — `/contracts/new?borrowerId=` (owner only).
- `lib/features/contracts/presentation/screens/contract_detail_screen.dart` — `/contracts/{id}`; two panes (40/60) on expanded.
- `lib/features/contracts/presentation/widgets/` — `borrower_card.dart`, `borrower_picker_sheet.dart`, `loan_summary_card.dart`, `collection_day_picker.dart`, `date_field.dart`, `schedule_preview.dart`, `contract_header_card.dart`, `ledger_banner.dart`, `installment_row_card.dart`, `dashed_border_card.dart`, `reschedule_sheet.dart`.
- `lib/core/routing/app_router.dart` — real create/detail routes; the create route redirects collectors to `/home`. `/pay` stays a placeholder.
- `lib/core/theme/app_theme.dart` — tokens `AppSizes.formMaxWidth`, `timelineRail`, `dashLength`, `dashGap`.
- `lib/features/borrowers/data/borrower_repository.dart` — uses the moved `write_outcome.dart`.
- Tests: `test/features/contracts/` (`contract_test_support.dart`, `contract_widget_harness.dart`, `contract_repository_test.dart` 3, `contract_repository_reschedule_test.dart` 2, `contract_draft_test.dart` 6, `create_contract_screen_test.dart` 7, `contract_detail_screen_test.dart` 7, `reschedule_sheet_test.dart` 3); `test/domain/ledger/row_settlement_test.dart` (6); `firebase/test/sprint5_contracts.test.js` (15).

Key decisions:
- **loanNo** = cached `company.nextLoanNo + 1` (the company is created with 0), and the same batch increments the counter. The create screen watches `activeCompanyProvider` so the cached value is loaded before submit. Two owners offline can still share a number (known case, Section 2).
- **Stored `firstDueDate`** is the first generated row's date (the anchor-adjusted one), not the raw picker value. Weekday is stored only for weekly and month day only for monthly.
- **Timestamps:** contract / installment `createdAt` and `updatedAt` are client clock instants (same reason as borrowers). Transaction `recordedAt` is `serverTimestamp()` via the codec, and `clientRecordedAt` / `deviceId` / `recordedByName` are stamped.
- **Reschedule validation** is in the domain (`validateReschedule`): 0 < x ≤ the row's unpaid remainder (from the projection), date ≥ today. The audit tx `paidOn` is today. Any stored open row can be moved; the sheet is offered on overdue rows, to owners and collectors.
- **Detail data:** the screen projects from per-contract listeners (`where contractId ==`, single-field, no new index), so closed and rolled-over contracts render too. `activeProjectionsProvider` stays the source for lists and dashboards.
- **Copy:** following CLAUDE.md (no ALL CAPS), "NET CASH HANDOVER", "OUTFLOW" and the "ACTIVE / CLOSED / ROLLED OVER" pill read "Net cash handover", "Outflow ₹X · N × ₹Y" and "Active / Closed / Rolled over". Extension captions are the projection's `sourceLabel` capitalised ("Missed on 28 Nov (Inst. 5)"). The excess banner asks the owner to review and reverse duplicates.
- **Filters:** Missed = overdue rows (incl. partial overdue); Upcoming = due today / upcoming / planned (incl. extensions); Paid = paid. Rescheduled-away rows show only under All. "Maturity" sits on the last row that counts as a cycle.
- **Footer:** "Immediate action · Collect ₹X" uses the overdue shortfall, else what is due today, else shows the next due. Label and button are stacked so 360dp at 1.3× text fits.
- **Collector guard:** a route-level redirect in `app_router.dart` plus an in-screen guard ("Only owners can create loans." then pop / go home). The rules deny it anyway (replayed).

Known limitations:
- `firestore.rules` and `firestore.indexes.json` are **unchanged** (no redeploy). The 15 new replay tests pass against the deployed rules file.
- `/contracts/{id}/pay` is still the placeholder (Sprint 6). "Collect ₹X" and "Record repayment" route there.
- The date pickers (first collection, reschedule) aren't driven in widget tests. The defaults and the validation behind them are tested.
- The "Saved · will sync" path wasn't exercised on a device (fake Firestore acks at once). It shares `awaitServerAck` with borrowers.
- `deviceId` is per installation (secure storage), so a reinstall gets a new id.
- Notifications aren't rescheduled on create / reschedule yet (the scheduler arrives in a later sprint).

Verification: `dart run build_runner build` ok; `flutter analyze` no issues; `flutter test` 653/653 (was 618); `cd firebase && npm test` 349/349 (was 334); `flutter build apk --debug` built `build/app/outputs/flutter-apk/app-debug.apk`. Not deployed, not committed.

**Module Lead — Sprint 5 Review (attempt 1):**
Date: 2026-11-22

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- **Re-ran independently:** `flutter analyze` is clean and `flutter test` passes 653/653. The rules suite reported 349/349, including `sprint5_borrowers.test.js` and `sprint5_contracts.test.js`, which replay the exact client batches. Rules and indexes are unchanged, so there is no redeploy. There are no `print` calls in `lib/`.
- **Create-contract batch matches Section 2 write paths:** the contract (active, totalPaid 0), N base installments, the disbursement transaction (stamped, amount = netDisbursed), and `companies.nextLoanNo: increment(1)`. The reschedule batch matches too: source `rescheduledOutPaise` increment + `rescheduledToIds` arrayUnion, the new `rescheduled` installment, and a ₹0 audit transaction. Both run through `validateContractTerms` / `validateReschedule`.
- **Accepted:**
  - duplicate phone blocks Save; checked against the cached list, so an offline duplicate across two devices remains possible;
  - archive requires no active loans;
  - "Record" is visible to collectors;
  - `WriteOutcome` is shared in `core/firebase/write_outcome.dart`;
  - `deviceIdProvider` uses a per-install uuid in secure storage;
  - copy is sentence case per CLAUDE.md;
  - footer CTAs are stacked to survive 1.3× text at 360 dp.
- **Interfaces for Sprint 6:**
  - `/contracts/{id}/pay` is a placeholder, linked from Collect, Record repayment and the borrower card's Record.
  - The payment repository must reuse `WriteOutcome`, `deviceIdProvider` and `ledgerActorNameProvider`, and stamp transactions the same way.
  - The notification rescheduling hook is pending (Sprint 8).

**Tester — Sprint 5 Results (attempt 1):**

New test files (no production code changed):
- `test/features/borrowers/tester/s5_borrower_search_aggregates_test.dart` (5)
- `test/features/contracts/tester/s5_create_contract_test.dart` (8)
- `test/features/contracts/tester/s5_reschedule_test.dart` (5)
- `test/features/contracts/tester/s5_timeline_test.dart` (2)
- `test/features/contracts/tester/s5_collector_guard_test.dart` (3)
- `firebase/test/tester_s5.test.js` (11, including 3 positive controls, so each denial is shown to come from the rule under test)

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Search "98450", "+91 98450" and " +91-98450 " | happy | All three find Anita (+919845012890), not Ravi | Same borrower found for all three | pass |
| 2 | Name search "ANITA"; digits "77777" | edge | Case-insensitive match; no match on unrelated digits | As expected | pass |
| 3 | Duplicate phone: 9845012890 / +91 98450 12890 / 098450-12890 against b1 | failure | Each one detected as b1, with message "This mobile is already saved for Anita Sharma." | As expected | pass |
| 4 | Duplicate check when editing b1 itself, or for a different number | edge | null (Save not blocked) | null | pass |
| 5 | Aggregates, 2 active + 1 closed (₹20k with ₹5k paid, ₹10k with ₹2k paid and 31 Oct missed, ₹6k closed) | happy | Exposure ₹23,000; lifetime lent ₹36,000; collected ₹13,000 (disbursement excluded); 2 active, 1 closed; overdue, 7 days | As expected | pass |
| 6 | Create ₹1,00,000 monthly on the 31st from 31 Jan 2025 at ₹30,000 | happy | Stored due dates 31 Jan, 28 Feb, 31 Mar, 30 Apr; amounts 30k/30k/30k/10k; baseInstallmentCount 4; weekday null | As expected | pass |
| 7 | Monthly on the 31st from 31 Jan 2024 (leap year) | edge | 2nd row is 2024-02-29 | 2024-02-29 | pass |
| 8 | 7.5% upfront on ₹1,00,000 | happy | upfront ₹7,500; net ₹92,500 on the contract and on the disbursement tx | As expected | pass |
| 9 | Flat upfront = sanctioned | failure | ValidationFailure(upfrontInput); no contract/installment/tx written; nextLoanNo stays 3 | As expected | pass |
| 10 | 100% upfront | failure | Rejected, nothing written | As expected | pass |
| 11 | Daily ₹1 on ₹367 (367 installments) | failure | ValidationFailure(installmentCount); nothing written | As expected | pass |
| 12 | Daily ₹1 on ₹366 | edge | Allowed; 366 installments | 366 rows | pass |
| 13 | Monthly with no preferred day | failure | Rejected | Rejected | pass |
| 14 | Missed fixture (₹30k weekly ₹10k, ₹4k paid, today 14 Nov) | happy | Inst 1 unpaid ₹6,000; outstanding ₹26,000 | As expected | pass |
| 15 | Reschedule ₹6,001 of a ₹6,000 unpaid remainder | failure | ValidationFailure; source untouched; no new row | As expected | pass |
| 16 | Reschedule to yesterday, then to today | failure/edge | Past date rejected; today allowed (4th installment row) | As expected | pass |
| 17 | After rescheduling missed inst 2 (₹10k) to 25 Nov | happy | Outstanding and totalPaid unchanged; non-extension rows sum to ₹30,000; one fewer extension row; overdue ₹6,000 | As expected | pass |
| 18 | Partial reschedule of inst 1's ₹6,000 shortfall | edge | Outstanding ₹26,000; overdue ₹10,000 (inst 2 only) | As expected | pass |
| 19 | Timeline: missed fixture (nothing paid, today 14 Nov) | happy | "Installment 4 · Added" and "Installment 5 · Added" shown; no 6 | As expected | pass |
| 20 | Timeline when today = first due date | edge | No "· Added" rows | None | pass |
| 21 | Real app router: collector navigates to /contracts/new?borrowerId=b1 | failure/auth | Redirected to HomeScreen; CreateContractScreen never built | As expected | pass |
| 22 | Real app router: owner navigates to /contracts/new | happy | CreateContractScreen opens | Opens | pass |
| 23 | In-screen guard: collector on CreateContractScreen (router without redirect) | failure/auth | Leaves to /home with "Only owners can create loans." | As expected | pass |
| 24 | Rules: control, owner create batch | happy | Allowed | Allowed | pass |
| 25 | Rules: collector create batch | auth | Denied | Denied | pass |
| 26 | Rules: totalPaidPaise = 1 at create | failure | Denied | Denied | pass |
| 27 | Rules: owner updates an installment's amountDuePaise | failure | Denied | Denied | pass |
| 28 | Rules: control, reschedule batch with audit amount 0 | happy | Allowed | Allowed | pass |
| 29 | Rules: reschedule audit tx with amount 5 | failure | Denied | Denied | pass |
| 30 | Rules: owner deletes a borrower | failure | Denied | Denied | pass |
| 31 | Rules: collector deletes a borrower | failure | Denied | Denied | pass |
| 32 | Rules: control, own collector reads an installment | happy | Allowed | Allowed | pass |
| 33 | Rules: owner/collector of company B reads (get) A's installment | auth | Denied | Denied | pass |
| 34 | Rules: owner of B lists A's installments by contractId | auth | Denied | Denied | pass |

**Bugs Found:**
None.

Observations (not bugs):
- `RescheduleCommand.remaining` is supplied by the caller (the sheet, from the projection). The repository trusts it, and the rules only cap the move at the source's `amountDuePaise`. So a caller passing a stale `remaining` could move an already-paid portion. This is acceptable today because the only caller derives it live.
- Extension rows ("· Added") repeat the overdue shortfall at the end of the schedule by design. Any sum over `rows` must exclude `isExtension` rows. Sprint 7 dashboard/calendar totals should keep this in mind.

**Needs human verification on a device:**
- Offline contract and borrower create ("Saved · will sync"), then sync to a second device.
- The first-collection and reschedule date pickers.
- `tel:` and `wa.me` launches, including the Android 11+ `<queries>`.

**Verification:** `flutter analyze` no issues; `flutter test` 676/676 (was 653, +23); `cd firebase && npm test` 360/360 (was 349, +11). Not deployed, not committed.

**Sprint Test Summary:** 34 passed, 0 failed.

**kani-orchestrator:role-ui-team — Sprint 5 fix (attempt 2): false member-removal after register:**

Files created/modified:
- `lib/features/company/application/member_access_monitor.dart` — new. `watchMemberAccess()` applies the conservative removal rule, re-attaches with backoff (1/2/4/8/16/30 s), and defines `MemberWatch` (`member` + `removed`).
- `lib/features/company/application/company_providers.dart` — new providers `serverConfirmedMembers` (session set), `memberRetryBackoff` and `PendingRegistrations`. `activeMemberWatch` uses the monitor and is held back while a register is pending. `CompanyAccessGuard` rewritten: it acts only on a confirmed removal and never deletes membership docs. When the active company drops from the index it acts only if that company was server-confirmed AND a fresh server read says missing or denied. `CompanyActions.registerCompany` de-duplicates in-flight calls and pre-generates the cid.
- `lib/features/onboarding/data/company_repository.dart` — `watchMember` replaced by `watchMemberDoc` (raw `MemberDocEvent`s with `serverConfirmed = !isFromCache && !hasPendingWrites`, permission-denied becomes `MemberDocDenied`). Added `fetchMemberDocFromServer` (returns null when unknown). **`deleteOwnMembership` removed.** `registerCompany` takes an optional `companyId`.
- `lib/features/onboarding/presentation/screens/register_company_screen.dart` — `_busy` is set before validation and before any await, so a double tap is a no-op. After a success, re-submitting goes home and never creates a second company.
- `test/features/company/member_access_test.dart` — new, 14 tests: the pure rule; the guard with a fake member-doc stream (fake_cloud_firestore asserts the membership docs remain); the router with cache-only/pending memberships staying on /home; register de-dup and listener-after-ack; widget double-tap → 1 call.
- `test/features/company/company_providers_test.dart` — updated the tests that encoded the old wrong behaviour:
  - "member doc deleted…" now asserts the membership docs are KEPT;
  - "membership doc deleted by the owner also switches out" is now "owner removeMember (index + member doc)…";
  - new: "index gone but server still has member doc: not a removal".
- `test/features/onboarding/onboarding_repositories_test.dart` — "watchMember emits null…" was replaced by `watchMemberDoc` metadata and `fetchMemberDocFromServer` tests.

Key decisions:
- The repository reports facts; the decision about "removed" needs session history, so it lives in the application layer, as a pure, testable stream function.
- A snapshot carrying pending local writes never counts as server confirmation, even when `isFromCache` is false.
- On register, the member listener attaches only after the batch ack, or after the 8 s offline grace. Until then the role comes from the membership index. Pending local docs already count as memberships, so the router stays on /home.
- On a confirmed removal the app may only do three things: hide the company for the session, show the one-time message, and set the clear-cache flag. The owner's removeMember batch is the only client path that deletes a membership doc. Rules are unchanged.

Known limitations:
- Because the client no longer deletes its own membership doc, removal can go unconfirmed in one case. If a user was removed while the app was closed, the stale `users/{uid}/memberships/{cid}` doc is only deleted when the owner's removeMember batch did it. If it was not deleted, the server never confirms membership in the new session. The company then stays listed, with denied reads and listener retries capped at 30 s, until the user leaves it (Sprint 8). removeMember deletes both docs, so this only arises from manual or partial data.

**Verification (fix attempt 2):** `dart run build_runner build` OK; `flutter analyze` No issues found; `flutter test` 692/692 (was 676, +16); `cd firebase && npm test` 360/360; `flutter build apk --debug --target-platform android-x64` built `build/app/outputs/flutter-apk/app-debug.apk`. Not deployed, not committed.

**Human verification, attempt 1 (2026-11-22): FAILED.**
- **Bug:** registering a company showed "You no longer have access…" and bounced back to Register, and each retry created another company.
- **Root cause:**
  - the member-doc listener got PERMISSION_DENIED before the server had applied the register batch;
  - the removed-member handler treated that as a removal;
  - the handler then **deleted the user's membership docs**.
- **Data repair (user chose "delete all 3, start fresh"):** the orchestrator deleted the 3 duplicate companies and their member docs via admin tools. `user_settings.activeCompanyId` was already null.

**Human verification, attempt 2 (2026-11-23): PASSED** (Reschedule check deferred).
- Live data confirms one company "Kani & CO" and the owner membership is intact. `nextLoanNo` = 2 (two loans created).
- The user verified registration, borrowers, and loan creation with net/effective % and the schedule.
- **Reschedule:** the button shows only on overdue rows, and new loans can't be backdated. The user created a Daily loan to verify Reschedule on the next day.
- The user approved Sprint 5, with Reschedule to be confirmed then. If it fails, the fix is folded into Sprint 6.
- **Open question raised to the user:** should Reschedule also be offered on upcoming rows? Currently it is overdue only, per the requirements.
- **Emulator note:** storage is ~850 MB free. Use the x64-only debug APK. A full reinstall needed an uninstall, which reset the sign-in.

### Sprint 6
**Sprint Goal:** Full, partial and advance payments update the schedule. A partial or missed installment shows as overdue and auto-extends at the end. A contract closes at ₹0. An owner rolls over a contract with the correct net cash. Excess is flagged after a concurrent offline collection.

**kani-orchestrator:role-ui-team — Task 12 Payments, reversal & rollover:**

Files created/modified:
- `lib/features/payments/data/payment_repository.dart` — `ContractSnapshot` (outstanding, reversed ids), `RecordPaymentCommand`, `ReversePaymentCommand`, `PaymentWriteResult` (closed, balanceAfter), `recordPayment` (auto-close and contractActive flips) and `reversePayment` (reopens a closed contract; double reversal blocked).
- `lib/features/rollover/data/rollover_repository.dart` — `RolloverCommand` (implements `LoanTermsInput`) and `rollover`, using `computeRollover` for the quote and `planNewContract` for the new docs.
- `lib/core/firebase/chunked_batch.dart` — `ChunkedBatch`: the atomic ops plus spill ops (contractActive flips), at most 450 per batch, all committed at once.
- `lib/features/contracts/data/contract_repository.dart` — extracted `LoanTermsInput`, `validateCommandTerms`, `NewContractPlan` / `planNewContract` and `optionalText`; `createContract` uses them, with an unchanged batch shape.
- `lib/features/contracts/application/contract_providers.dart` — shared `requireActiveCid` and `readLedgerActor` (ContractActions uses them).
- `lib/features/payments/application/payment_providers.dart` — `paymentRepositoryProvider`, `ContractView.snapshot`, `QuickAmounts`, `validateRecordAmount`, `receiptMessage` and `PaymentActions` (record / reverse).
- `lib/features/rollover/application/rollover_providers.dart` — `rolloverRepositoryProvider` and `RolloverActions`.
- `lib/features/contracts/presentation/widgets/loan_terms_controller.dart`, `loan_amount_fields.dart` and `loan_schedule_fields.dart` — the create-contract term inputs, extracted with the same keys and shared by create and rollover. `create_contract_screen.dart` now uses them.
- `lib/features/payments/presentation/screens/record_payment_sheet.dart` — `RecordPaymentSheet` and `recordPaymentPage` for `/contracts/{id}/pay`.
- `lib/features/payments/presentation/widgets/` — `payment_mode_selector.dart`, `receipt_share_panel.dart`, `payment_ledger_list.dart` and `reverse_payment_dialog.dart`.
- `lib/features/rollover/presentation/screens/rollover_screen.dart` — `/contracts/{id}/rollover`.
- `lib/features/rollover/presentation/widgets/` — `closing_contract_card.dart`, `rollover_settlement_card.dart` and `rollover_link_banner.dart`.
- `lib/core/widgets/adaptive_sheet.dart` — `AdaptiveSheetPage`, a router page that opens as a bottom sheet on compact windows and a 560 dialog on wider ones.
- `lib/core/widgets/currency_field.dart` — `large` option (currencyDisplay digits).
- `lib/core/routing/app_router.dart` — the real `/pay` page and the `/rollover` route, which redirects collectors back to the contract. `AppRoutes.rollover(id)` added.
- `lib/features/contracts/presentation/screens/contract_detail_screen.dart` — the Ledger list with owner Reverse, the rollover link banners, and the excess copy "Excess collected ₹X. Review and reverse the duplicate payment."
- Tests:
  - `test/features/payments/`: `payment_test_support.dart`, `payment_widget_harness.dart`, `payment_repository_test.dart` (6), `payment_reversal_test.dart` (5), `payment_projection_test.dart` (3), `payment_helpers_test.dart` (6), `record_payment_sheet_test.dart` (8), `contract_ledger_test.dart` (5).
  - `test/features/rollover/`: `rollover_repository_test.dart` (5), `rollover_screen_test.dart` (5).
  - `test/features/contracts/contract_detail_screen_test.dart`: the ₹93,000 assertion is scoped to the header card, because the disbursement now also shows in the ledger.
  - `firebase/test/sprint6_payments.test.js` (13).

Key decisions:
- **The repository validates against the device's snapshot.** Commands carry `ContractSnapshot` (contract, installments, transactions from the per-contract listeners) rather than a bare contractId:
  - outstanding = sanctioned − paid pool (payments + settlements − reversals);
  - the docs to flip come from the same snapshot;
  - "already reversed" is checked there.
  
  No server read is needed, so all of it works offline.
- **Auto-close:**
  - only an `active` contract closes;
  - the new payment is written with `contractActive: false` when it closes the loan, and with false on any non-active contract;
  - the money ops (tx + contract update) are always in the first batch;
  - flips spill past 450 ops: a 366-installment close is 2 + 467 ops, so 2 batches.
- **Late payment on `rolledOver`:** accepted without the outstanding cap (excess path), status unchanged, tx `contractActive: false`. The sheet shows "This loan was rolled over…" and "After this: excess of ₹X to review". Closed or cancelled contracts refuse payments.
- **Reversal:**
  - owner only (UI plus rules);
  - a reason is required (stored in `note`); amount = original; `paidOn` = today; mode copied;
  - reopens only a `closed` contract that has a balance again. Reversing a duplicate on a closed contract that is still settled keeps it closed;
  - rolled-over contracts never reopen.
- **Rollover with ₹0 net cash:** no disbursement transaction is written. The rules would allow a 0 disbursement (`nonNeg`), but no cash moves; `netDisbursedPaise: 0` records it. Both variants are replayed against the rules.
- **Rollover dates:** the settlement tx and the new contract's `disbursedOn` are today (IST). The form prefills the old sanctioned, installment, frequency and collection day; the upfront starts empty.
- **Quick amounts:**
  - Full due = the next open row's remainder;
  - Advance = the remainders of the next two open non-extension rows, capped at outstanding (extension rows re-plan overdue money, so they are not double-counted);
  - the amount is prefilled with Full due.
  
  The date picker allows today back to today − 30, never the future. Mode defaults to UPI.
- **Receipt:** sent from the user's phone through the existing `InviteShareService` (`wa.me` / `sms:`), with the exact text "Received ₹X from {borrower} for Loan #N on {d MMM yyyy} via {mode}. Balance: ₹Y. — {Company}".
- **Navigation:** Rollover from the sheet pops the sheet first and then pushes `/rollover`. Replacing a popup page in place left the sheet in the overlay. A successful rollover `pushReplacement`s to the new contract.

Known limitations:
- `firestore.rules` and `firestore.indexes.json` are **unchanged** (no redeploy). The 13 new replay tests pass against the current rules.
- Two devices that both close the same loan offline both flip the docs. That is harmless: the excess shows on the closed contract. A closed contract drops out of the active listeners, so its excess is seen from the contract or borrower history, not the dashboard.
- If follow-up flip batches fail independently (very large contracts only), some old docs keep `contractActive: true`. The projections ignore them, because the contract is not active, but they stay in the active listeners until rewritten.
- The date picker and the WhatsApp / SMS hand-off were not exercised on a device. The launcher URIs are unit-tested.
- Notification rescheduling after a payment or rollover is pending (Sprint 8).

Verification: `dart run build_runner build` ok; `flutter analyze` No issues found; `flutter test` 735/735 (was 692, +43); `cd firebase && npm test` 373/373 (was 360, +13); `flutter build apk --debug --target-platform android-x64` built `build/app/outputs/flutter-apk/app-debug.apk`. Not deployed, not committed.

**Module Lead — Sprint 6 Review (attempt 1):**
Date: 2026-11-23

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- **Re-ran independently:** `flutter analyze` is clean and `flutter test` passes 735/735. The rules suite reported 373/373, with `sprint6_payments.test.js` replaying the collector payment (+ close), owner reversal, rollover and late payment on a rolledOver contract. Rules and indexes are unchanged, so there is no redeploy.
- **Write paths match Section 2:**
  - Payment: one batch with `totalPaidPaise: increment(+amt)`.
  - Reversal: owner only, `reversesTxId`, `increment(−amt)`, reopens if closed; double reversal is blocked by a check against existing `reversesTxId`s.
  - Rollover: old → rolledOver with `increment(oldOutstanding)` and a `rolloverSettlement` transaction; the new contract via the shared builder; disbursement = netCash (skipped when 0); `nextLoanNo` increment.
- **Close/reopen flips** are chunked at 450 ops in follow-up batches. The money fields stay atomic in the first batch, so a partial flip failure can't corrupt balances (projections ignore inactive contracts).
- **Accepted:**
  - net-cash-0 rollover writes no disbursement transaction;
  - payment validation runs against the cached projection (offline-safe);
  - term widgets are shared between create and rollover;
  - `AdaptiveSheetPage` renders a sheet on compact and a 560 dialog on wider screens.
- **Known gap (acceptable for v1, tracked for Sprint 7):** excess on a *closed* contract, e.g. a stale offline payment arriving after closure, shows only on the contract page and in borrower history, not on the dashboard, because closed contracts leave the live snapshot. Sprint 7 could add an "Excess to review" count from a lightweight query, `contracts where status == closed and totalPaidPaise > sanctionedPaise`. That isn't directly expressible in Firestore, so a client check over closed contracts loaded on demand is the likely route. Logged for the Tech Lead.

**Tester — Sprint 6 Results (attempt 1):**

New tests: `test/features/payments/tester/s6_partial_advance_test.dart` (3), `s6_close_reverse_test.dart` (5), `s6_ledger_roles_test.dart` (5), `test/features/rollover/tester/s6_rollover_test.dart` (3), `firebase/test/tester_s6.test.js` (9).

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | ₹1,00,000 weekly ₹10,000: pay ₹6,000 on installment 1 | happy | row 1 partial, outstanding ₹94,000 | as expected | pass |
| 2 | After the due date, then pay ₹4,000 late | edge | extension row ₹4,000 at the end; late ₹4,000 removes it, row 1 paid, no overdue, outstanding ₹90,000 | as expected | pass |
| 3 | Advance ₹30,000 | happy | rows 1–3 paid, next due #4 (21 Nov), outstanding ₹70,000 | as expected | pass |
| 4 | Pay exactly the outstanding (₹40,000 of ₹1,00,000 remaining) | happy | closed, closedAt set, contractActive false on every installment and transaction | as expected | pass |
| 5 | Pay ₹40,001 (above the outstanding) | failure | ValidationFailure, nothing written | as expected | pass |
| 6 | Pay ₹0 | failure | ValidationFailure | as expected | pass |
| 7 | Reverse the final (closing) payment | happy | reopens: active, closedAt null, docs contractActive true, outstanding ₹40,000 | as expected | pass |
| 8 | Reverse the same payment twice | failure | second is rejected ("already been reversed"), totals unchanged | as expected | pass |
| 9 | Collector on contract detail | auth | no `reverse_*` action anywhere, no Rollover | as expected | pass |
| 10 | Collector on the pay sheet | auth | no Rollover segment or card | as expected | pass |
| 11 | Two "offline" payments from devices A and B exceed the balance | edge | "Excess collected ₹6,000. Review and reverse the duplicate payment." | as expected | pass |
| 12 | Receipt text | happy | contains ₹ amount, borrower, Loan #, date, "Balance: ₹Y", company | as expected | pass |
| 13 | Receipt text with no company | edge | no dangling "—" | as expected | pass |
| 14 | Rollover: ₹18,000 outstanding, new ₹1,00,000 flat ₹7,000 | happy | net ₹75,000 disbursement; old rolledOver + rolledOverToContractId; new has rolledOverFromContractId; old docs inactive | as expected | pass |
| 15 | Rollover with negative net (₹20,000 − ₹7,000 − ₹18,000) | failure | ValidationFailure, nothing written | as expected | pass |
| 16 | Rollover of a closed loan | failure | ValidationFailure | as expected | pass |
| 17 | Rules: control collector payment / owner reversal | happy | allowed | allowed | pass |
| 18 | Rules: collector reversal | auth | denied | denied | pass |
| 19 | Rules: collector decreasing totalPaidPaise (direct update and negative-amount batch) | auth | denied | denied | pass |
| 20 | Rules: payment amount 0 (collector and owner) | validation | denied | denied | pass |
| 21 | Rules: owner reversal without reversesTxId | validation | denied | denied | pass |
| 22 | Rules: collector sets status rolledOver (direct and inside a payment batch) | auth | denied | denied | pass |
| 23 | Rules: editing a payment transaction's amount (owner and collector) | auth | denied | denied | pass |

Full runs: `flutter analyze` no issues; `flutter test` 751/751 (was 735, +16); `cd firebase && npm test` 382/382 (was 373, +9).

**Human verification (on device):** the date picker on the pay sheet (today back to −30 days, no future dates); the WhatsApp / SMS receipt hand-off; two real devices collecting offline at the same time and syncing (excess banner after reconnect).

**Bugs Found:** None.

**Sprint Test Summary:** 25 passed, 0 failed.

**kani-orchestrator:role-ui-team — Task 12b Close-loan chip + early-closure waiver:**

Files created/modified:
- `lib/domain/models/enums.dart` — `TxType.waiver`.
- `lib/domain/models/contract.dart` (+ regenerated `.freezed` / `.g`) — `Money totalWaived` (JSON `totalWaivedPaise`, `MoneyPaiseConverter`, default 0).
- `lib/domain/ledger/contract_projection.dart` — `paidPool` adds waivers (P = payment + rolloverSettlement + waiver − reversal); `waivedTotal()`; `ContractProjection.totalWaived`. `excess` / `outstanding` are unchanged (both still derive from P).
- `lib/domain/ledger/row_settlement.dart` — waivers count when replaying row clearing (a waiver-completed row has a null mode).
- `lib/domain/ledger/portfolio_metrics.dart` — `_cashDelta` returns 0 for a waiver; a reversal of a known waiver already returns 0 (same path as a rolloverSettlement reversal). Added a `totalWaived` portfolio figure (not displayed).
- `lib/domain/ledger/borrower_summary.dart` — a waiver adds to the balance pool but not to `collected`; recent receipts stay payments only.
- `lib/features/payments/data/payment_repository.dart` — `CloseWithWaiverCommand`, `WaiverWriteResult`, `closeWithWaiver` (owner only; cash ≥ 0, W > 0, cash + W == outstanding, reason required, mode required when cash > 0; one batch of payment? + waiver + contract update + chunked flips). `reversePayment` now also reverses a waiver (`totalWaivedPaise: increment(−W)`, `totalPaidPaise` untouched, reopens; the double-reversal block applies).
- `lib/features/payments/application/payment_providers.dart` — `WaiverSplit`, `PaymentActions.closeWithWaiver` (passes `currentRoleProvider`), and `receiptMessage(waived:)`: "Received ₹C from … via Cash. Loan #N closed (₹W waived). — {Company}" (the "Received" sentence is dropped when C = 0).
- `lib/features/payments/presentation/screens/record_payment_sheet.dart` — the 4th chip "Close loan ₹X"; "Confirm & close loan" whenever the amount closes the loan; owner-only "Settle for less (waive the rest)" switch under Close loan, with "Cash received", read-only "Waive ₹W", a required "Reason for waiver", and the preview "Cash ₹C + waived ₹W = closes the loan".
- `lib/features/payments/presentation/widgets/receipt_share_panel.dart` — `waived` ("Loan closed · ₹W waived").
- `lib/features/payments/presentation/widgets/payment_ledger_list.dart` — waiver rows read "Waived ₹W · {reason}" in neutral `textSecondary`, with the owner Reverse action; when reversed, the title and amount are struck through.
- `lib/features/payments/presentation/widgets/reverse_payment_dialog.dart` — "Reverse waiver?" copy.
- `lib/features/contracts/presentation/widgets/contract_header_card.dart` — "Waived ₹W" line when totalWaived > 0.
- `lib/features/borrowers/presentation/widgets/ledger_entry_tile.dart` — the "Waived" label, no sign, `textSecondary`.
- `firebase/firestore.rules` — see the **redeploy** note below.
- Tests:
  - `test/domain/ledger/waiver_ledger_test.dart` (5);
  - `test/features/payments/waiver_repository_test.dart` (8);
  - `test/features/payments/waiver_sheet_test.dart` (7);
  - `firebase/test/sprint6_waiver.test.js` (11);
  - `test/domain/models/models_round_trip_test.dart`: enum list + 'waiver'.

Key decisions:
- **The command carries the snapshot, not a bare contractId.** That matches `RecordPaymentCommand`: outstanding and the flips come from the device's snapshot, so the close works offline. It also carries `role`, so the repository rejects a collector before any write, and the rules deny it as well.
- **The Dart field is `totalWaived`** (JSON `totalWaivedPaise`), following the `totalPaid` / `totalPaidPaise` convention.
- **Waiver tx:**
  - `paidOn` is the sheet's collection date (default today), the same as the cash payment;
  - mode is null;
  - `contractActive: false` on both new docs, because the loan closes.
- **Turning the waiver switch on** clears the amount field for the cash actually received. Turning it off restores the full outstanding. Cash ₹0 (a full write-off at close) is allowed, as in the spec (C ≥ 0); no payment doc is written then.
- **Collectors** see the Close loan chip (a full payment), never the switch.

Known limitations:
- **REDEPLOY REQUIRED** (`firebase deploy --only firestore:rules`). Until then, every waiver write is denied by the live rules. Contract creation stays compatible: the app now sends `totalWaivedPaise: 0` and the old create check has no key whitelist. The changes:
  1. contract create: `totalWaivedPaise` must be absent or int 0;
  2. contract owner update: `totalWaivedPaise` must be ≥ 0. The collector branch's `onlyChanged` list is unchanged, so collectors can never touch it;
  3. `txTypes()` gains `'waiver'`. It is owner only, because the non-owner create clause still only admits payment / reschedule;
  4. `validNewTx`: a waiver needs amount > 0 and a non-empty string `note`.
- **A reversal whose original is outside the loaded transactions window counts as a payment reversal** in cash metrics (existing behaviour). A waiver reversal far from its waiver would understate cash there. Contract-level figures are unaffected.
- The "Waived" portfolio figure is computed but not shown yet, per the spec.

Verification:
- `dart run build_runner build` ok;
- `flutter analyze`: No issues found;
- `flutter test`: 771/771 (was 751, +20);
- `cd firebase && npm test`: 393/393 (was 382, +11);
- `flutter build apk --debug --target-platform android-x64` built `build/app/outputs/flutter-apk/app-debug.apk`.

Not deployed, not committed.

**Module Lead — Sprint 6 Task 12b Review (attempt 1):**
Date: 2026-11-23

- Re-ran independently: `flutter analyze` is clean, `flutter test` passes 771/771 and `npm test` passes 393/393.
- Checklist: the design aligns, the interfaces are consistent, there are no secrets or hard-coded tokens, and validation is in both the UI and the repository. Error handling: two gaps, below.
- Verified:
  - the close is offline-safe: one primary batch with only the flips spilling, and no transaction;
  - a waiver reversal decrements only `totalWaivedPaise`, and a double reversal is blocked;
  - the rules' `nonNeg(totalWaivedPaise)` rejects the double-reversal race;
  - there is no collector bypass;
  - waivers are excluded from cash, the calendar, borrower `collected` and receipts.
- **F1 (Major):**
  - The bug: a waiver reversal whose waiver is outside the loaded window is counted as a cash reversal, at `portfolio_metrics.dart:499` and `borrower_summary.dart:222`.
  - The fix: an unknown original with `mode == null` is a waiver reversal, so its cash delta is 0. Payments always carry a mode and reversals copy it.
  - Add a unit test.
- **F2 (Minor):** the payment and the waiver from one close tie on every sort key, so their order falls to the random uuid. The fix is a type rank before the id tie-break (payment first; newest-first list shows the waiver above). It applies in `row_settlement.dart:58`, `borrower_summary.dart:180` and `payment_ledger_list.dart:46-51`. Add a tie test.
- Advisory:
  - **A1:** reversing only the cash part of a waiver close reopens the loan with a standing partial waiver. Add a warning in the reverse dialog, or accept it.
  - **A2:** optionally, enforce in the rules that a waiver goes with `status == closed`, using `getAfter`.
  - **A3:** the "Paid" label should be `totalPaid − totalWaived`.
  - **A4:** a rules redeploy is required.
  - **A5:** add a rules test for an owner update that drives `totalWaivedPaise` below 0.
- **Verdict: CHANGES REQUESTED** (F1, F2).

**Tester — Sprint 6 Task 12b Results (attempt 1):**

New tests:
- `test/features/payments/tester/s6b_waiver_test.dart` (17 + 1 skip);
- `s6b_waiver_sheet_test.dart` (4);
- `firebase/test/tester_s6b.test.js` (11 + 1 skip).

31 cases covered:
- happy paths: cash + waiver close, ₹0 write-off, both receipt texts, chip prefill at 400 and 1024 widths;
- failures: C + W ≠ outstanding, W = 0, blank reason, missing mode, collector or null role, closed or rolledOver contract;
- edges: waiver reversal reopens with totalPaid untouched, double reversal blocked, re-close, portfolio and borrower cash exclude the waiver;
- auth: the collector gets the chip but no switch;
- rules: collector waiver, collector waiver inside a payment batch, note missing or non-string, amount 0 / negative / fractional, immutable waiver, create with totalWaivedPaise ≠ 0, owner update taking it below 0, collector updates.

Full runs: `flutter analyze` is clean, `flutter test` gives 792 passed + 1 skipped, and `npm test` gives 404 passed + 1 skipped.

Bugs Found:
- **Bug 1 (low):** the rules accept a whitespace-only waiver note, because `validNewTx` checks `note.size() > 0`. The fix is `note.trim().size() > 0`.
- **Bug 2 (low):** the payment and waiver from one close sort at random in the borrower ledger, through `_chronological`'s uuid tie-break. This is the same issue as Module Lead F2.

Human verification (on device), after `firebase deploy --only firestore:rules`:
- owner cash + waiver close;
- receipt hand-off;
- offline close + restart + sync;
- collector sees no switch;
- waiver reversal strikes the row and reopens the loan.

Sprint Test Summary: 29 passed, 2 failed (skipped; Bug 1 and Bug 2).

**Fixes for the Module Lead and Tester findings (Task 12b, attempt 2):**
- **F1:** a reversal whose original isn't loaded and that carries no mode is treated as a waiver reversal and moves no cash. Changed in `portfolio_metrics.dart` (`_cashDelta`) and `borrower_summary.dart`.
- **F2 / Bug 2:** a new `lib/domain/ledger/tx_order.dart` adds `compareTxChronological`, which sorts by paidOn → recordedAt → type rank (waiver after payment) → id.
  - It is used by `row_settlement`, `borrower_summary` and `payment_ledger_list` (reversed there, so newest is first and the waiver shows above its cash).
  - The cash now always clears the earlier rows and the waiver clears the tail.
- **Bug 1:** in `firestore.rules`, the waiver note check is now `note.trim().size() > 0`.
- **A3:** the "Paid" figure on the borrower's active-contract card and on the rollover closing card is now `totalPaid − totalWaived`.
- **A5:** already covered by Tester row 30.
- **A1 and A2 accepted for v1:**
  - the owner can reverse the cash leg and the waiver separately;
  - waivers are owner-only and the owner is trusted.
- Test fixtures (`ledger_fixtures.tx` and `txFor`) now give payments and reversals a mode, as real data has. A reversal copies its original's mode.
- New tests in `waiver_ledger_test.dart` (+5):
  - an orphan waiver reversal moves no cash, while an orphan payment reversal still does;
  - same-timestamp tie with both id orders;
  - the id fallback.
- The two skipped Tester tests are un-skipped and pass.
- Verification: `flutter analyze` is clean, `flutter test` passes 798/798 with 0 skipped, and `npm test` passes 405/405 with 0 skipped.
- **Rules deployed 2026-11-23** to `microfinance-loan-mgr` (waiver rules + trim). The debug APK is installed on emulator-5554 and awaiting human verification.

**Human verification (2026-11-23): PASSED.**
- The user verified the early-closure waiver on the emulator and approved Sprint 6.
- The rules are deployed. The debug APK was reinstalled with an uninstall, because the emulator was out of storage, so the user signed in again.
- **Not separately confirmed by the user; carry forward to a later on-device pass:**
  - the pay-sheet date picker range;
  - the WhatsApp / SMS receipt hand-off;
  - two-device offline excess;
  - the collector-device view;
  - the Sprint 5 Reschedule check on the daily loan.

### Sprint 7
**Sprint Goal:** The dashboard shows the 4 KPIs, the collections chart and the receivable breakdown matching the recorded data. The calendar dots and day lists are correct, and the overdue tracker filters and Call/WhatsApp/Record actions work.

**kani-orchestrator:role-ui-team — Task 13 Dashboard:**

Files created/modified:
- `lib/domain/ledger/portfolio_metrics.dart`:
  - `DueRowItem` (borrower id/phone, frequency, status, daysOverdue, cyclesTotal, `remaining`); `TodayDueItem` is now a typedef of it.
  - `TodayDue.collectedCount/pendingCount/progressBps` (capped 0–100%).
  - `CollectionBucket.rateBps` and `SeriesTotals` (sum, rate, peak).
  - `CalendarDay.settled/settledCount/pending/pendingCount` and the dot getters; `CalendarTotals`.
  - `OverdueItem` gains `borrowerId`, `borrowerPhoneE164` and `frequency` (defaulted, so existing callers compile); `severityFor`.
  - `ExcessItem` and `PortfolioMetrics.excessToReview`, `activeContractCount`, `overdueRiskBps`, `overdueLoanCount`, `dueItemsBetween` / `dayItems`.
  - `chartWindowStart(today)` (1st of the month 11 months back).
  - `computePortfolio(historyContracts:)`, an optional parameter (default empty, so earlier behaviour and tests are unchanged).
- `lib/features/contracts/data/ledger_snapshot_repository.dart` — `watchHistoryContracts(cid)` (`status in [closed, rolledOver]`) and `watchHistoryTransactions(cid, since)` (`contractActive == false`, `paidOn >= since`, `orderBy paidOn desc`).
- `lib/features/dashboard/application/portfolio_providers.dart` — `historyWindowStartProvider`, `historyContractsProvider`, `historyTransactionsProvider`, `portfolioProvider` (AsyncValue<PortfolioMetrics>), memoised `collectionsSeriesProvider(period)`, `calendarMonthProvider(y, m)`, `overdueLoansProvider`, `activeProjectionProvider(id)`.
- `lib/features/dashboard/application/dashboard_filters.dart` — `DueTodayFilter`, `filterDueToday`, `wholePercent`, chart period labels.
- `lib/features/dashboard/presentation/screens/dashboard_screen.dart` — the Dashboard (loading / error / data).
- `lib/features/dashboard/presentation/screens/home_screen.dart` — Dashboard, Calendar and Borrowers wired; Settings stays a placeholder (Sprint 8). Owners get a "New loan" FAB in the expanded rail.
- `lib/features/dashboard/presentation/contact_actions.dart` (`callBorrower`, `whatsAppBorrower` through the existing `ContactLauncher`) and `due_row_status.dart` (pill label / kind / icon, `daysLate`).
- `lib/features/dashboard/presentation/widgets/` — `kpi_grid.dart`, `collections_chart.dart` (+ `niceAxisStep`), `receivable_breakdown_card.dart`, `today_due_card.dart`, `due_today_list.dart`, `due_row_card.dart` (shared with the calendar), `overdue_alert_card.dart`, `excess_review_card.dart`.
- `lib/core/widgets/share_bar.dart` — thin bps bar on the track colour.
- `lib/core/theme/app_theme.dart` — `AppColors.collectedSoft`, `chartDue`, `tooltip`; `AppSizes.chartHeight`, `chartDueBar`, `chartCollectedBar`, `chartAxisReserved`, `chartBottomReserved`, `chartGridLine`, `chartTooltipMaxWidth`, `chartMinLabelSlot`, `legendSwatch`, `chartTouchSlop`, `shareBarHeight`, `calendarCell`, `calendarDayBadge`, `alertBadge`; `AppInsets.tooltip`, `pageBody`.
- `lib/core/time/civil_date.dart` — `civilMonthName`, `civilWeekdayShortName`.
- Tests:
  - `test/domain/ledger/dashboard_views_test.dart` (25): history, excess, calendar, today, series and overdue maths.
  - `test/features/dashboard/dashboard_test_support.dart` and `dashboard_screen_test.dart` (17), at 400 and 1024, plus 1.3× text at 360 / 400 / 1024.
  - `test/core/routing/onboarding_redirect_test.dart` — the placeholder text assertion replaced.

Key decisions:
- **Lifetime KPIs without aggregation queries:**
  - The active listeners only hold active contracts, so the dashboard also listens to the company's closed and rolled-over contracts, plus inactive-contract transactions inside the 12-month chart window.
  - Net disbursed adds the history contracts' `netDisbursed`.
  - Total collected adds each history contract's cached cash, `totalPaid − rolloverSettled` (waivers never touch `totalPaid`). Their windowed transactions are not counted a second time, but they still feed the chart, the calendar, received-today and collected-this-month.
  - Both queries are served by existing indexes: a single-field `in`, and (contractActive ASC, paidOn DESC).
- **Excess to review (Sprint 6 carry-over): done.** `excessToReview` lists:
  - active projections with excess;
  - history contracts whose `totalPaid + totalWaived > sanctioned`.

  The card shows the total and one row per loan, and a row opens the contract, where the owner reverses the duplicate. It is visible to all roles; only owners can reverse.
- **Dedupe.** During a close or reopen, a document can sit in both listeners for a moment. Transactions are deduped by id (the active copy wins), and history contracts whose id is active are ignored in the domain.
- **Chart:**
  - one y-axis in short ₹, with "nice" steps (1 / 2 / 2.5 / 5 × 10ⁿ, minimum ₹1k);
  - due is the neutral `#E5E7EB` rod, collected the sage rod inside it (`groupVertically`); the current period uses `collectedSoft`;
  - 4dp rounded tops, 1dp track gridlines, 12sp tabular labels, every other x label when bars are narrower than 52dp;
  - the tooltip shows "{label} week · Due · Collected (n%)", with ±12dp touch slop;
  - 12M is offered on medium and expanded windows only;
  - the semantics label lists every bucket plus the summary line.

  Negative net-collected periods draw as 0, but the tooltip shows the true value.
- **Receivable breakdown:** three separate labelled rows (sage dot, amber dot, terracotta warning icon), each with ₹, % and a 6dp bar. There is never a stacked bar.
- **Layout:**
  - compact: KPI 2×2, then the overdue alert, excess, chart, breakdown, today card and due list;
  - expanded: KPI 4-up, chart (8) | breakdown (4), due list (8) | today card + alert + excess (4).

  It uses `WindowSize.of` / `tileColumns` (the breakpoint API), not raw MediaQuery maths. "New loan" sits in the header on compact and medium, and in the rail FAB on expanded (owner only).
- **Due today:** the All / Pending / Collected chips show counts. Open rows have Record (`/contracts/{id}/pay`) and Call; collected rows show a "Collected" pill with no actions. Received today counts net cash for the day, including payments for other rows, so the progress bar is capped at 100%.

Known limitations:
- `firestore.rules` and `firestore.indexes.json` are **unchanged**, so no deploy is needed. The new queries use the existing (contractActive, paidOn DESC) index, and the contracts `in` query needs no composite index.
- History contracts are listened to in full, which grows with the book. That is fine at the target scale; materialised summaries remain the Blaze-plan route.
- Inactive-contract transactions older than the 12-month window are not loaded. Lifetime collected still covers them through the contract cache, but calendar navigation stops at the window start.
- The chart tooltip is drawn on the canvas, so the widget test only checks that a tap doesn't throw; the content was not asserted. The deep link `/dashboard?tab=today` is Sprint 8.

Verification: see the end of Task 14.

**kani-orchestrator:role-ui-team — Task 14 Calendar & Overdue tracker:**

Files created/modified:
- `lib/domain/ledger/overdue_tracker.dart` (exported from `ledger.dart`) — `OverdueFilter`, `OverdueLoan`, `groupOverdueByLoan`, `matchesOverdueFilter`, `OverdueSummary.of`.
- `lib/features/calendar/presentation/screens/calendar_screen.dart` — month navigation (back to `chartWindowStart`, forward 12 months), the Month / List toggle, and a grid | day-list split on expanded via `ListDetailLayout`.
- `lib/features/calendar/presentation/widgets/` — `month_grid.dart` (Monday-first, 48dp+ cells, sage / amber / terracotta dots, navy selected circle, outlined today, a spoken summary per cell), `calendar_legend.dart` (Collected / Pending / Overdue chips with the month totals), `day_agenda.dart` (day header with "N collections · ₹X", then `DueRowCard`s).
- `lib/features/overdue/presentation/screens/overdue_screen.dart` — `/overdue`: the totals, All / Critical >3 days / Recent 1–3 days chips with counts, and loan cards. Compact taps open the loan; expanded shows a 40/60 detail pane.
- `lib/features/overdue/presentation/widgets/` — `overdue_summary_cards.dart` (Total overdue + Collection risk %), `overdue_loan_card.dart`, `overdue_actions.dart` (Call / WhatsApp / Record ₹X), `overdue_detail_pane.dart` (missed installments + "Open loan schedule").
- `lib/core/routing/app_router.dart` — `AppRoutes.overdue` (`/overdue`, inside the company shell) and its route.
- Tests: `test/features/calendar/calendar_screen_test.dart` (9) and `test/features/overdue/overdue_screen_test.dart` (9), each at compact and expanded widths and at 1.3× text.

Key decisions:
- **The calendar is row based, so the dots, list and legend agree:**
  - sage = some amount paid on rows due that day (FIFO);
  - amber = open rows not yet late (due today / upcoming / planned);
  - terracotta = overdue rows.

  A partial row counts its paid part as collected and the rest as pending or overdue. Extension rows are included, and rows rescheduled away are excluded. Cash-by-paidOn stays in `CalendarDay.collected` for the dashboard figures.
- **The day list order** is open rows before paid ones, then loanNo, contractId and seq. List mode groups the month's rows by date. On tablets, tapping a date header selects that day in the detail pane.
- **The overdue tracker groups per loan.** It shows one card per contract: Σ shortfall, the highest delay, the oldest scheduled date and the installment count. The severity (critical > 3 days) uses the loan's highest delay. Collection risk = total overdue ÷ sanctioned receivable (one decimal).
- **Actions reuse the Sprint 5 / 6 interfaces:**
  - Call → `ContactLauncher.call` (`tel:`);
  - WhatsApp → `ContactLauncher.whatsApp`, with the existing polite `ReminderMessage` naming the loan's earliest open installment ("₹5,000 for Loan #05 was due on 31 Oct 2023");
  - Record → `/contracts/{id}/pay` (`RecordPaymentSheet`).

  `InviteShareService` was not needed; `ContactLauncher` already wraps `wa.me` / `tel:`.
- The Stitch overdue mock's "Broadcast reminders / Send batch payment links (UPI QR)" block was **not** built. It is borrower SMS / UPI-link copy of the kind CLAUDE.md lists as mock errors, and it isn't in the requirements.

Known limitations:
- `/overdue` is a pushed full screen (no nav rail), reached from the dashboard alert, the overdue KPI and the breakdown link. The notification payload wiring is Sprint 8.
- The expanded overdue detail pane shows the loan's missed installments and actions, not the full contract timeline. "Open loan schedule" pushes `/contracts/{id}`, because the contract screen has its own two-pane layout.
- The `tel:` / `wa.me` hand-offs were not exercised on a device (the launcher URIs are asserted in widget tests).

Verification: `dart run build_runner build --delete-conflicting-outputs` ok; `flutter analyze` No issues found; `flutter test` 858/858 (was 798, +60); `cd firebase && npm test` not run (rules untouched, baseline 405); `flutter build apk --debug --target-platform android-x64` built `build/app/outputs/flutter-apk/app-debug.apk`. New ledger maths has 100% line coverage (`portfolio_metrics.dart`, `overdue_tracker.dart`) in `flutter test --coverage test/domain`. Not deployed, not committed, not installed.


**Module Lead — Sprint 7 Review (attempt 1):**
Date: 2026-11-23

- Re-ran independently: `flutter analyze` is clean and `flutter test` passes 858/858. Rules and indexes are unchanged, and both new listeners are allowed by `allow read: if member(cid)`. They are served by existing or single-field indexes.
- **Verified correct:**
  - lifetime Total collected, with no double count at the active / history boundary;
  - waiver, rollover and reversal cash handling;
  - lifetime net disbursed;
  - the excess-to-review condition;
  - calendar dot and day-list consistency;
  - IST week and month boundaries;
  - the overdue fold and its Critical / Recent filters;
  - chart rules, tokens, adaptive layouts, role gating and the Stitch mock-error exclusions.
- **M1 (Major):** the receivable breakdown `upcoming30` includes extension rows, which double counts overdue money (`portfolio_metrics.dart:694-697`). In the probe the rows summed to 166% of receivable. Fix: skip `row.isExtension`.
- **M2 (Major):**
  - The problem: past chart buckets lose the *due* of closed or rolled-over loans but keep their *collected*, so the rate can go above 100% (`portfolio_metrics.dart:461-473`).
  - The fix: add a `watchHistoryInstallments(cid, since)` listener (contractActive == false, dueDate >= since; existing index) and add its `amountDue − rescheduledOut` into the buckets by `dueDate`.
- **m1:** the calendar legend "Pending" includes extension rows (`:513-521`). Keep the dot, but leave them out of the total.
- **m2:** extension rows show only "Added"; the AC needs "Added · missed/partial on {date}" (`due_row_card.dart:31`).
- **m3:** `StatusPill` labels are not tabular (`status_pill.dart:74`). Add `labelMdStrongTabular`.
- **m4:** the Record button uses the short form "₹5.3k" (`overdue_actions.dart:64`). Use `formatInr`.
- **m5:** `portfolioProvider` drops back to loading on a listener reload (`portfolio_providers.dart:62-70`). Gate on `!hasValue`.
- **n1 (optional):** memoise `dayItems` / `dueItemsBetween`.
- **Verdict: CHANGES REQUESTED** (M1, M2, m1–m5).

**Tester — Sprint 7 Results (attempt 1):**

New tests (test only):
- `test/domain/ledger/tester/s7_dashboard_metrics_test.dart` (17 + 2 skip)
- `test/features/dashboard/tester/s7_tester_support.dart`
- `s7_dashboard_test.dart` (14)
- `test/features/calendar/tester/s7_calendar_test.dart` (10 + 1 skip)
- `test/features/overdue/tester/s7_overdue_test.dart` (7)

45 cases covered:
- **KPIs:** lifetime collected across active, closed, rolledOver and waiver loans with no double count; net disbursed; reversals.
- **Chart:** 8W / 6M / 12M IST boundaries, including a leap February.
- **Breakdown, Due Today and filters.**
- **Calendar:** dots, legend = list, toggle, navigation and empty states.
- **Overdue tracker:** grouping, Critical / Recent, Call / WhatsApp / Record, tablet split.
- **Excess:** duplicate, waiver, late rollover and active cases.
- **Roles and layout:** 360 at 1.3× text and 1024, with no overflow.

Full run: `flutter analyze` is clean; `flutter test` gives 906 passed + 3 skipped.

Bugs Found:
- **Bug 1 (= ML M2):** the chart's Due leaves out closed and rolled-over loans' installments while Collected keeps their cash, so the 8-week rate showed 128% / 217%.
- **Bug 2 (= ML M1 / m1):** "Upcoming 30 days" (and the calendar Pending total) include extension rows; 142% of receivable.
- **Bug 3 (low):** closed and rolled-over loans vanish from past calendar months, with no dots, no rows and legend Collected ₹0.

Observations:
- collectors see Excess to review with owner-only "reverse" copy;
- short-form money in the calendar legend chips ("₹60k") and on the Record button ("₹5k").

Human verification (on device):
- the tel: and wa.me hand-offs;
- the chart tooltip;
- no KPI flicker while a loan closes, online and offline;
- 1.3× text on a 360dp phone;
- the tablet rail FAB.

Sprint Test Summary: 48 passed, 3 failed (skipped; Bugs 1–3).

**Fixes for Module Lead + Tester findings (Sprint 7, attempt 2):**
- **M1 / Bug 2:** "Upcoming next 30 days" now skips extension rows (`row.isExtension`), so overdue + upcoming30 ≤ receivable.
- **m1:** the calendar Pending total skips extension rows. Those rows still add to `pendingCount` (the amber dot) and stay in the day / month lists.
- **M2 / Bugs 1 and 3:**
  - New listener `watchHistoryInstallments(cid, since)`: `contractActive == false`, `dueDate >= since`, `orderBy dueDate`. It is served by the existing (contractActive ASC, dueDate ASC) index and allowed by the member read rule.
  - New `historyInstallmentsProvider`, passed as `computePortfolio(historyInstallments:)`.
  - In the domain, only installments of non-active history contracts are kept (active wins), deduped by id. Rows with an effective due (`amountDue − rescheduledOut`) of 0 are dropped.
  - **Chart:** each history row adds its effective due to its bucket by `dueDate`, so a loan closed in the window no longer pushes the rate above 100%.
  - **Calendar:** history rows are settled rows, with a sage dot and counted in the legend's Collected total.
    - Closed and waiver-closed loans were paid to zero; a rolled-over loan's unpaid rows were settled by the rollover.
    - Day and month lists show them as paid `DueRowItem`s (`contractStatus` set, `isHistory`) with no Record or Call.
    - A rolled-over loan's rows read "Settled by rollover".
- **m2:** `DueRowItem.sourceLabel` carries `ProjectedRow.sourceLabel`. Extension cards read "Added · missed on 31 Oct (Inst. 2)" (or "partial on …").
- **m3:** new `AppTextStyles.labelMdStrongTabular` (also in `tabularStyles`), used by `StatusPill`.
- **m4 / Tester observation:** the overdue Record button ("Record ₹5,000") and the calendar legend chips now use the full `formatInr` form. The legend amount is `Flexible` so long amounts can't overflow. Short form remains only on chart axes.
- **m5:** `portfolioProvider` no longer drops back to loading on a reload.
  - A per-company `PortfolioHolder` (`portfolioHolderProvider`, reset when the active company changes) keeps the last figures.
  - While any input is loading or valueless, the provider returns the held figures. It shows a loading state only before the first figures for the company (including right after a switch, so a stale value never crosses companies).
  - Errors still surface.
- **Collector copy:** `ExcessReviewCard(isOwner:)`. Collectors still see the card, with "Ask an owner to review and reverse the duplicate payment."; owners keep "Open the loan to review and reverse the duplicate payment."
- **n1:** new `dueItemsProvider(from, to)` (memoised family), used by the calendar's day and month lists. The unused `activeProjectionProvider` was removed.
- **Tests:**
  - Un-skipped and renamed (no "BUG" prefix):
    - "Due includes rows of loans closed in the window, so the rate stays within 100%" (now passes `historyInstallments: scheduleFor(closed)`);
    - "Upcoming next 30 days leaves out the auto-extension rows of overdue money";
    - "S7-C10 a closed / rolled-over loan stays on past months" (legend now `₹30,000`).
  - Expectations updated where the fixes legitimately change a figure:
    - dashboard 8W summary: 128% → "100% · ₹45,000 of ₹45,000";
    - 6M summary: "40% · ₹45,000 of ₹1,10,000";
    - `portfolio_metrics_test` upcoming30: ₹91,000 → ₹90,000 (7826 bps);
    - S7-C1 / S7-C2 October: the closed c7 and rolled-over c8 rows now appear, so 24 Oct shows ₹20,000, the legend collected ₹45,000, and the day lists 3 / 4 collections;
    - the S7 legend-equals-lists check skips extensions in Pending;
    - short-form amounts changed to the full form.
  - New tests:
    - `dashboard_views_test.dart` +3: overdue + upcoming30 ≤ receivable with an extension inside 30 days (plus the calendar dot / Pending / source label); a history loan in the window keeps the bucket rate ≤ 100%; history rows on the calendar (settled totals, ordering, `isHistory`, rolled-over status, id dedupe, active wins, effective-due-0 and unknown-contract rows ignored).
    - `test/features/dashboard/portfolio_provider_test.dart` (2): a reload keeps the figures, a company switch goes to loading, and an error surfaces.
    - `dashboard_screen_test.dart` +3: excess copy for owner and for collector, and the "Added · missed on 31 Oct (Inst. 2)" card.
- **Verification:**
  - `dart run build_runner build --delete-conflicting-outputs` ok;
  - `flutter analyze` No issues found;
  - `flutter test` 917/917 with 0 skipped (was 906 + 3 skipped);
  - new ledger maths at 100% line coverage (`portfolio_metrics.dart`, `overdue_tracker.dart`);
  - `flutter build apk --debug --target-platform android-x64` built `build/app/outputs/flutter-apk/app-debug.apk`.
- `firestore.rules` and `firestore.indexes.json` are unchanged, so no deploy is needed; the rules suite was not re-run. Not committed, not deployed, not installed.

**Independent re-run by the orchestrator (attempt 2):** `flutter analyze` is clean and `flutter test` passes 917/917, with 0 skipped. Every tracked change is in Sprint 7 scope.

**Human verification (2026-11-24): PASSED.**
- The user tested on the emulator with two loans:
  - an active daily loan, ₹1,00,000 sanctioned, ₹90,000 net;
  - a closed loan, ₹1,00,000 sanctioned with ₹7,000 upfront, ₹93,000 net.
- The user questioned Net disbursed showing ₹1,83,000. It was explained as the lifetime Σ net disbursed (as specified in Section 1 and Sprint 2 decision #4). The user accepted it ("looks good"), and the tile is unchanged.
- The emulator data partition was enlarged to 8 GB, which wiped it, and the user signed in again.
- Carried forward:
  - the tel: and wa.me hand-offs;
  - the chart tooltip;
  - the 1.3× text check on a real phone;
  - the Sprint 6 carry-forward items.

---

### Sprint 7b

**Sprint Goal:** An owner can onboard an existing, in-progress loan offline: the domain validates the backdated windows and spreads an opening total, the rules accept the owner's chunk-balanced onboarding batches and deny everything else, and the write path keeps Σ payments == Σ increments == totalPaid across 1–4 batches.

**kani-orchestrator:role-database-admin — Task 19 Onboarding rules:**

Files created/modified:
- `firebase/firestore.rules`: adds the IST date helpers `civilTs`, `istNow` and `notFutureIst`; the `validOnboarded` contract-create branch; `origin`, `onboardedOn` and `disbursedOn` immutability on the owner contract update; and the `onboardingTx` transaction rule.
- `firebase/test/sprint7b_onboarding.test.js` (new, 61 tests): the Task 19 matrix. Dates are relative to IST today, so the suite does not age.

Key decisions:
- **Exactly the rules delta in the Technical Design.** Field names and values:
  - contract: `origin: 'standard' | 'onboarded'`, `onboardedOn`, `previousRef`;
  - tx: `origin: 'live' | 'onboarding'`, `openingBalance`.
- **Standard contracts are unchanged.** When `origin` is absent or `'standard'`, a contract still needs `totalPaidPaise == 0` and `onboardedOn` absent or null. Any other `origin` value must pass `validOnboarded`, so unknown values are denied.
- **Onboarded contract create.** Owner only, through the existing `owner(cid)` create gate. It requires:
  - no rollover link;
  - net == sanctioned − upfront;
  - 0 ≤ totalPaid < sanctioned (fully repaid is blocked);
  - `onboardedOn` a civil date, ≤ IST tomorrow;
  - `disbursedOn` ≤ IST tomorrow and ≥ request.time − 1275 days (3 years plus 180 days of offline slack);
  - `disbursedOn` ≤ `onboardedOn`;
  - `firstDueDate` from `disbursedOn` to `disbursedOn` + 366 days;
  - `previousRef` null or a string of ≤ 40 characters.
- **1-day skew tolerance.** `civilTs(s)` is the date's 00:00 on a UTC-labelled scale, and `istNow()` is `request.time` + 330 min on the same scale. `notFutureIst` therefore accepts IST tomorrow and denies the day after.
- **`onboardingTx`.** This branch applies when tx `origin == 'onboarding'`. It requires:
  - an owner;
  - type `disbursement`, `payment` or `reversal`;
  - `getAfter(contract)` with `origin == 'onboarded'`, so a later chunk works once chunk 1 has landed, and is denied if the contract does not exist;
  - `paidOn` within [contract.disbursedOn, contract.onboardedOn] and ≤ IST tomorrow;
  - a `mode` in `upi` / `cash` / `bank`, except on a disbursement;
  - `openingBalance`, if present, a bool.
- **Live txs.** `origin` absent or `'live'` keep every existing rule, and **no date window was added (deliberate)**. One small tightening: a live tx may not carry `openingBalance: true`. This is safe because Dart writes `false` or omits the field.
- **Transaction immutability is already covered.** `origin` and `openingBalance` cannot change because tx update is still `onlyChanged(['contractActive'])`. The collector contract-update branch is `hasOnly`, so it already could not touch the immutable fields.
- **Rules call budget.** The 450-op chunk 1 (contract + 366 installments + disbursement + `nextLoanNo` + 81 payments) passes on the emulator. It touches only three distinct documents: member, company and contract.

Known limitations:
- As before, the rules cannot prove that Σ onboarding payments == `totalPaidPaise`. Chunk balancing on the client keeps honest clients consistent (accepted risk in the design).
- A later-chunk `update` is checked only by the generic owner contract-update branch, which requires totalPaid ≥ 0. It is not re-checked against `< sanctioned`. The domain validator guards this.
- `previousRef` stays editable by an owner after create. The design did not ask for it to be immutable.
- The emulator is lenient about some production limits, so the 450-op budget should be re-checked once on the live project after deploy.

Verification:
- `cd firebase && npm test`: **12 files, 466 tests passed** (baseline 405 + 61 new). All earlier suites are unchanged and green.

**REDEPLOY REQUIRED** (`firebase deploy --only firestore:rules`, a human step that was not run). Until it is deployed, the live rules deny every onboarded contract create, because they still require `totalPaidPaise == 0`. They would also accept onboarding txs without the date and mode checks. Standard create, payment, reversal and rollover writes are compatible both before and after the deploy.

**kani-orchestrator:role-ui-team — Task 18 Onboarding domain:**

Files created/modified:
- `lib/domain/models/enums.dart`: adds `ContractOrigin { standard, onboarded }` and `TxOrigin { live, onboarding }`, both serialised as lowercase names.
- `lib/domain/models/contract.dart`: adds three fields and an `isOnboarded` getter.
  - `origin`: `@Default(standard)`, with `unknownEnumValue: standard`.
  - `onboardedOn`: `CivilDate?`.
  - `previousRef`: `String?`.
- `lib/domain/models/ledger_transaction.dart`: adds two fields and an `isOnboarding` getter.
  - `origin`: `@Default(live)`, with `unknownEnumValue: live`.
  - `openingBalance`: `@Default(false)`.
- `lib/domain/ledger/validators.dart`: adds the new `LedgerFields` `disbursedOn`, `pastPayments`, `openingTotal` and `previousRef`, plus row helpers `pastPayment(i)` (gives `pastPayments.i`) and `pastPaymentIndex(field)`.
- `lib/domain/ledger/onboarding.dart` (new, exported from `ledger.dart`):
  - limits: `maxOnboardBackdateDays` 1096, `maxFirstDueAfterDisbursalDays` 366, `maxPastPayments` 1100, `maxPreviousRefLength` 40;
  - `openingBalanceNote`;
  - `PastPaymentInput`;
  - helpers `earliestOnboardDisbursal`, `latestOnboardFirstDue` and `pastPaymentsTotal`;
  - `validateOnboarding`, `spreadOpeningTotal` and `fillFromSchedule`;
  - `balancedChunkSizes`, the pure chunk planner.
- Generated: `contract.freezed.dart` / `.g.dart` and `ledger_transaction.freezed.dart` / `.g.dart`.
- Tests (new):
  - `test/domain/ledger/onboarding_test.dart` (44 tests);
  - `test/domain/models/onboarding_fields_test.dart` (10 tests): JSON and Firestore-converter round trips with and without the new fields, and unknown enum values.

Key decisions:
- **Deviation: `PastPaymentInput.mode` is `PaymentMode?`, not `PaymentMode`.** This lets a missing mode be a real validation failure ("Choose a payment mode.") instead of something the type system hides, and it lets a Task 21 row editor hold a row with no mode yet. `validateOnboarding` rejects null. `planOnboarding` throws `ArgumentError` if a null mode ever reaches it. Spread and fill always set the mode.
- **Deviation (additive): `validateOnboarding` takes an optional `previousRef`.** It checks the ≤ 40-character limit, so that `LedgerFields.previousRef` has a source.
- **Firestore fields follow the design exactly.**
  - Every contract now writes `origin` (`'standard'` or `'onboarded'`), `onboardedOn` and `previousRef`. A standard contract writes null for the last two, which the Task 19 rules accept.
  - Every tx writes `origin` (`'live'` or `'onboarding'`) and `openingBalance`. A live tx always writes `false`.
  - Old docs without these fields read as `standard` / `live` / `false`.
- **Validation rules.**
  - The windows are inclusive at both edges:
    - `disbursedOn` from today − 1096 to today;
    - `firstDueDate` from `disbursedOn` to `disbursedOn` + 366;
    - each `paidOn` from `disbursedOn` to today.
  - A `firstDueDate` error already reported by the term validator is not repeated.
  - Each row gets at most one error, on the field `pastPayments.i` (checked in this order: amount > 0, mode, before disbursement, future).
  - Σ == sanctioned gives "already fully repaid", and Σ > sanctioned is rejected. These total errors go on `openingTotal` when every row is an opening-balance row, and on `pastPayments` otherwise.
- **The spread follows the design.**
  - It walks the rows due on or before today, in (dueDate, seq) order, and gives each one `min(left, amount)`.
  - The advance is dated on max(disbursedOn, the last such due date), or on disbursedOn when no row is due yet.
  - Every spread row is `openingBalance` and carries the chosen mode.
  - A row that falls due today is covered on today, as the design specifies (`dueDate ≤ today`).
- **Chunk planner.** `balancedChunkSizes` is pure domain code, so the chunk maths can have 100% branch coverage. `BalancedChunks` (Task 20) is a thin Firestore wrapper around it.

Known limitations:
- No helper text ("Spread across N installments · ₹X advance") is pre-built. Task 21 can derive it from the `spreadOpeningTotal` output: the rows plus a trailing advance row.

Verification:
- `flutter test test/domain/ledger/onboarding_test.dart --coverage --branch-coverage`: `onboarding.dart` has **101/101 lines and 43/43 branches** covered (lcov).
- The tests include:
  - the projection over the spread equals the projection over a single payment, for ₹0, partial, exact, advance and ₹99,999 totals;
  - a whole past schedule with overdue rows and extension rows;
  - the 366 + 1,100 worst case gives chunks [81, 449, 449, 121].

**kani-orchestrator:role-ui-team — Task 20 Onboarding write path and reversal:**

Files created/modified:
- `lib/core/firebase/balanced_chunks.dart` (new): `BalancedChunks`.
  - Batch 1 holds the `firstBalance` op, the fixed ops and as many items as fit. Batches 2…m hold the `laterBalance` op and up to `limit − 1` items.
  - Spill ops fill the last batch, then new batches.
  - Getters: `chunkSizes`, `chunkSums`, `batchCount`, `opsPerBatch`.
  - `commit()` commits every batch at once, in order (no transactions).
- `lib/features/contracts/data/onboarding_plan.dart` (new; exported from `contract_repository.dart`):
  - `OnboardContractCommand implements LoanTermsInput`. It adds `role`, `today`, `pastPayments` and `previousRef`.
  - `validateOnboardCommand`.
  - `OnboardingPlan`: `contract`, `installments`, `transactions` and `totalCollected`, plus `chunks(db, cid)`.
  - `planOnboarding`.
- `lib/features/contracts/data/contract_repository.dart`:
  - `planNewContract` gains the optional `origin`, `onboardedOn` and `previousRef`. When onboarded, the disbursement gets `origin: onboarding`. The defaults leave create and rollover unchanged.
  - New `batchLimit` setting.
  - New `onboardContract(cmd)`: owner check, then `validateOnboardCommand`, then `planOnboarding`, then the balanced commit with `awaitServerAck`.
- `lib/features/payments/data/payment_repository.dart`:
  - `reversePayment` dates the reversal on the original's `paidOn` when `original.origin == onboarding`, and copies `origin`. Live reversals are still dated today.
  - New `ReverseOpeningCommand {cid, snapshot, reason, actor, role}` and `unreversedOpeningBalance(snapshot)`.
  - New `reverseOpeningBalance(cmd)` (balanced chunks). It reopens a closed loan and flips `contractActive` back, like `reversePayment`.
  - `_flipActive` now takes a spill callback, so `ChunkedBatch` and `BalancedChunks` share it.
- `lib/features/contracts/application/contract_providers.dart`: `ContractActions.onboard(...)`. Role comes from `currentRoleProvider`, today from `todayProvider`, and the actor from `readLedgerActor`.
- `lib/features/payments/application/payment_providers.dart`: `PaymentActions.reverseOpeningBalance(view, reason)`.
- Tests (new):
  - `test/core/firebase/balanced_chunks_test.dart` (5 tests);
  - `test/features/contracts/onboard_contract_repository_test.dart` (20 tests);
  - `test/features/payments/onboarding_reversal_test.dart` (8 tests).

Key decisions:
- **Chunk 1 writes the contract with a raw-map `set`.** The map is `ModelCodecs.contract.toFirestore(contract)` with `totalPaidPaise: FieldValue.increment(Σ chunk-1 payments)`, so the aggregate is initialised through increment. `lastPaymentOn` is the latest `paidOn` overall.
- **Later chunks.** Each later chunk is `update {totalPaidPaise: increment(Σ chunk), updatedAt}` plus at most 449 payments. Every batch balances itself; the tests check this per batch by object identity.
- **The aggregate op is the first op of every batch.** In batch 1 the contract `set` comes before the installments and payments. In later batches the contract `update` comes first. Firestore ignores order inside a batch, but `fake_cloud_firestore` applies the batches' tasks interleaved, and a later chunk's `update` must never run before the contract exists.
- **Payment order.** Payments are sorted oldest first (a stable sort with an index tiebreak), so batch 1 always carries the oldest cash. All IDs are drawn once in `planOnboarding` with client uuid v4, so a retried batch is idempotent.
- **What every onboarding payment carries:**
  - `origin: 'onboarding'`;
  - the mode;
  - `openingBalance` (true for spread rows, whose `note` is `'Opening balance'`; null note for itemised rows);
  - `recordedBy`, `recordedByName`, `deviceId`, `clientRecordedAt`, and `recordedAt` as serverTimestamp through the converter.
- **Reversals of onboarding payments.** An opening-balance reversal keeps `openingBalance: false`; only the original payment is marked. The reversal copies the original's mode, as the rules require.
- **Deviation:** `ReverseOpeningCommand` has no `today` field. Every reversal is dated on its original's `paidOn`, so `today` would be unused.
- **Owner checks.** A `role` other than owner (collector, or null) gets `PermissionDeniedFailure` in both `onboardContract` and `reverseOpeningBalance`. This mirrors the Task 19 rules.

Known limitations:
- No screen yet; that is Task 21 (Sprint 7c).
  - `OnboardingDraft.preview` should call `planOnboarding` and then `projectContract`. The repository test "preview of the plan equals the saved projection" already proves that equality.
  - `planOnboarding` takes a `Uuid`, so the preview can pass `const Uuid()`, or a deterministic subclass if needed.
- `reversePayment` still does not check the role on the client, as before; the rules enforce owner only. `reverseOpeningBalance` does check it.
- If chunk 1 is rejected at sync, the later chunks fail too, as designed: their rules need `getAfter(contract)`. The SDK drops the rejected writes from the cache. This is the accepted design risk.

Verification:
- `dart run build_runner build --delete-conflicting-outputs`: OK.
- `flutter analyze`: **No issues found.**
- `flutter test`: **1004 passed, 0 failed** (baseline 917 + 87 new).
- The repository tests cover:
  - a weekly opening total (exact docs, nothing dated today, projection: 3 overdue, 35 days late, extension rows);
  - ₹0 collected, and upfront ₹0 (net = sanctioned);
  - a daily loan with 366 rows and 300 itemised payments, giving 2 batches with ops [450, 220];
  - 81, 82, 600 and 1,100 payments, giving 1, 2, 3 and 4 batches, with every batch balanced and Σ payments == Σ increments == `totalPaidPaise`;
  - unique IDs, the stamps, and a mode always present;
  - validation failures that write nothing: a date before disbursedOn, a date after today, a missing mode, total == sanctioned, total > sanctioned, disbursedOn in the future or older than 3 years, first due later than +366 days, and a term error;
  - a collector or a null role refused;
  - an onboarding reversal dated on the original date with `origin` copied, while a live reversal is still dated today;
  - an opening-balance reversal across 3 batches, skipping rows already reversed, reopening a closed loan, owner only with a reason required.
- `cd firebase && npm test` (read-only check): **466/466 passed**. The first run had one failure, `sprint5_borrowers` "owner changing createdAt", which I did not touch; it passed on the immediate rerun, so it looks like a flaky emulator timing issue.


**Module Lead — Sprint 7b Review (attempt 1):**
Date: 2026-11-24

- Re-ran independently:
  - `flutter analyze` is clean;
  - `flutter test` passes 1004/1004;
  - `npm test` passes 466/466.
- The "flaky" `sprint5_borrowers` "owner changing createdAt" test is a test bug that predates 7b: seed and patch use `Timestamp.now()` and can fall in the same millisecond.
- **Deploy order:** safe in both orders for this build.
  - The ad902c6 rules have no key whitelist on contract create or tx create, so the new default fields pass.
  - Old docs read with the defaults.
  - The rules are **mandatory** before any build containing the Task 21 screen. Without them, the old rules would accept a ₹0 onboarding with no date checks.
- **Rules budget:** chunk 1 touches only 3 distinct docs, the same risk as the already-deployed 366-row standard create.
- **Totals:** each batch's increment equals that batch's payments, and the chunk-1 `increment` on the new doc is checked on the post-write value.
- **Spread:** FIFO in integer paise; the remainder becomes an advance row. It matches the user decision.
- **Reversal:** dating on the original date is allowed by `onboardingTx`. `reverseOpeningBalance` is chunked and re-runnable.
- **Live path:** no regressions.
- Findings, all carried into 7c:
  - **M1 (medium):** `batchLimit` can't shrink chunk 1, because installments are fixed ops (`onboarding_plan.dart:153`, `balanced_chunks.dart:83`). Make installments spill ops, then run a production smoke test after the deploy (366-row standard create + daily onboarding).
  - **M2 (medium):** a partial onboarding (chunk n rejected) is silent and can't be repaired. Store immutable `onboardedPaymentCount` / `onboardedTotalPaise`, show "Onboarding incomplete: X of Y synced", and add an owner "Add missing onboarding payment".
  - **L1:** a row due today and the advance are dated today, so they show in Received today. Confirm the behaviour or adjust, and add helper copy in Task 21.
  - **L2:** reversals have no guard for rolledOver / cancelled. Hide the action in Task 21 and/or add a `ValidationFailure`.
  - **L3:** fix the flaky test.
  - **L4 / L5:** info only.
- **Verdict: PASS.**


**Tester — Sprint 7b Results (attempt 1):**

New tests (test only):
- `test/domain/ledger/tester/s7b_onboarding_test.dart` (24)
- `test/features/contracts/tester/s7b_onboard_repository_test.dart` (25)
- `firebase/test/tester_s7b.test.js` (25)

The rules replay mirrors the exact Dart doc key sets and chunk sizes. A shape test fails if the two drift apart.

40 cases covered:
- **Weekly loan:** ₹1,00,000 with a ₹55,000 opening total spread over rows 1–5 plus a ₹5,000 partial on row 6. Nothing is dated today.
- **As of today:** overdue rows 6–10 at 35 / 28 / 21 / 14 / 7 days, and extensions totalling ₹45,000.
- **Dashboard:** KPIs, the chart and the calendar show the cash on its original dates; received today is ₹0.
- **Spread:** projecting the spread equals projecting a single payment of the same total.
- **Daily itemised loans:** 300 payments (2 batches) and 1,100 payments (4 batches), each batch balanced; the preview equals the saved projection.
- **Failures:** every failure case writes nothing. That covers fully repaid, over sanctioned, dates out of range, more than 3 years back, first due out of range, missing mode, `previousRef` over 40 characters, more than 1,100 rows, and a collector or null role.
- **Upfront ₹0:** accepted, with net = sanctioned.
- **Reversals:** a single reversal is dated on the original date. Reverse-opening-balance touches only opening rows, and running it twice is a no-op error.
- **Live payments on an onboarded loan:** recorded normally, and one can close the loan.
- **Backward compatibility:** old docs without the new fields read correctly.
- **Rules replay:** owner allowed; collector, other-company and signed-out denied; `openingBalance` on a live tx denied; immutability enforced.

Full run:
- `flutter analyze`: clean;
- `flutter test`: 1053/1053, 0 skipped;
- `npm test`: 491/491.

Bugs Found: none.

Observations:
- **O1 (= ML L1):** a row due today is spread "on today", so it shows in Received today.
- **O2:** the repository accepts a mixed opening-total + itemised command, so Task 21 must send only the selected mode.
- **O3:** a cosmetic day-name comment is wrong.
- **O4:** known design limits only.

Sprint Test Summary: 40 passed, 0 failed.

**Orchestrator fix:** Module Lead L3. The flaky `sprint5_borrowers` "owner changing createdAt" test now patches with `Timestamp.fromMillis(Date.now() + 60_000)`.

**Sprint 7b: PASSED** (automated-only sprint goal: Module Lead PASS, Tester 40/40; 1053 Flutter, 491 rules). Rules not yet deployed. M1, M2, L1, L2 and O2 are carried into Sprint 7c.

**User decision (2026-11-26), L1 / O1:** the opening-total spread covers only installments due **before** today. Today's installment stays open for live collection, and any advance is dated on the last due date before today (or `disbursedOn`). Do it in Sprint 7c.

---

### Sprint 7c

**Sprint Goal:** On a device, as owner, onboard a weekly loan with an opening total and a daily loan with itemised past payments, both offline. The "As of today" preview matches the saved contract, past cash lands on its own dates without touching Received today, collectors cannot onboard, and onboarding corrections are dated in place.

**kani-orchestrator:role-ui-team — Tasks 21 + 22 and carried items L1, M1, M2, L2, O2:**

Files created/modified:
- **Carried items**
  - `lib/domain/ledger/onboarding.dart`: L1. `spreadOpeningTotal` covers rows due **strictly before** today. The advance goes on the last due date before today, or on `disbursedOn` when none. Doc comments are updated for the M1 chunk planner.
  - `lib/domain/ledger/validators.dart`: adds `LedgerFields.paidOn`.
  - `lib/domain/models/contract.dart` (+ generated `contract.freezed.dart` / `.g.dart`): M2. Adds `int? onboardedPaymentCount` and `Money? onboardedTotal` (key `onboardedTotalPaise`). Both are null on standard contracts.
  - `lib/features/contracts/data/onboarding_plan.dart`:
    - M1: installments are now `spill` ops.
    - M2: `planOnboarding` sets `onboardedPaymentCount` / `onboardedTotal`, so they are written in chunk 1 by the raw-map contract `set`.
  - `lib/features/payments/data/payment_repository.dart`:
    - L2: new `reversalLockedMessage` / `canReverseIn`. `reversePayment` and `reverseOpeningBalance` throw `ValidationFailure` on rolledOver and cancelled contracts.
    - M2: new `onboardingPayments`, `OnboardingSync.of(snapshot)`, `AddOnboardingPaymentCommand` and `addOnboardingPayment`.
  - `lib/features/payments/application/payment_providers.dart`: adds `PaymentActions.addOnboardingPayment`.
  - `firebase/firestore.rules`: M2 rules (see REDEPLOY REQUIRED below).
- **Task 21 UI**
  - `lib/features/contracts/application/onboarding_draft.dart` (new): `PastPaymentsMode` and `OnboardingDraft`. It derives the schedule, the spread, `pastPayments` (selected mode only), the errors, `rowError(i)` and the spread helper line. `plan` is `planOnboarding` with deterministic placeholder ids, and `preview` is `projectContract` over that plan.
  - `lib/features/contracts/presentation/screens/onboard_contract_screen.dart` (new): route `/contracts/onboard?borrowerId=`.
    - Collectors get `_leave('Only owners can onboard loans.')`.
    - Sections: the toggle, borrower, Step 1 "Original loan", Step 2 "Original dates & schedule", Step 3 "Collected so far", Step 4 "As of today" (inline on compact and medium), and Optional (previous ref ≤ 40, guarantor, purpose, notes).
    - Sticky footer: "Outstanding ₹X · N overdue", **Onboard loan**, and "Works offline · syncs automatically".
    - Expanded: the form is flex 7 and the preview pane is flex 5, each with its own scroll, so the preview stays put inside the 1280 max width.
  - New widgets:
    - `loan_kind_toggle.dart`: "New loan · Existing loan".
    - `past_payments_section.dart`: the Opening total / Itemised toggle, the opening amount + mode + helper, and the itemised rows (newest first, running total vs sanctioned, add / edit / delete, "Fill from schedule", per-row errors, lazily built in a bounded list).
    - `past_payment_sheet.dart`: the row editor through `showAdaptiveSheet` (bottom sheet on compact, 560 dialog on wider), with date [disbursedOn, today], amount, mode and reference.
    - `onboarding_preview.dart`: Collected / Outstanding / Overdue tiles ("N installments · highest D days late"), the maturity and cycles line, the timeline and the auto-extension note, with a semantics summary.
    - `projected_schedule_preview.dart`: `ProjectedRow` pills: Paid, Partially paid · Nd late, Overdue · N days late, Due today, Upcoming and Added.
  - `lib/features/contracts/presentation/widgets/loan_terms_controller.dart`: adds `disbursedOn` / `disbursedOnChanged`. The default first date and collection day follow the disbursement. A picked first date is kept while it stays within [d, d + 366]. Create and rollover never set it, so they are unchanged.
  - `loan_schedule_fields.dart`: new `firstDueMin`, `firstDueMax`, `firstDueErrorText` and `showSchedulePreview` parameters. The defaults keep today's behaviour.
  - `loan_amount_fields.dart`: new `upfrontHelperText` ("Enter what was deducted at disbursement. Unknown? Enter ₹0.").
  - `lib/core/routing/app_router.dart`: `AppRoutes.onboardContractPath` / `onboardContract(...)`, with the route declared before `/contracts/:id`.
  - Entry points:
    - `create_contract_screen.dart`: the `LoanKindToggle` at the top;
    - `borrower_profile_view.dart`: a secondary "Existing loan" button beside "+ New loan".
    
    Both are owner only. The New loan screen is already owner only, and the profile button sits behind `isOwner`.
  - Labels and actions:
    - `contract_header_card.dart`: the "Onboarded {d MMM yyyy}" pill (history icon) and "Ref {previousRef}".
    - `active_contract_card.dart`: the same pill and Ref on the borrower card.
    - `loan_label.dart`: `onboardedLabel` and `onboardingPaymentLabel`.
    - `payment_ledger_list.dart` and `ledger_entry_tile.dart` (borrower Ledger and Recent receipts): rows read "Opening balance" or "Recorded at onboarding".
    - `contract_detail_screen.dart`:
      - an owner overflow menu with "Reverse opening balance" (only while unreversed opening rows exist and the status allows it);
      - the ledger's Reverse is hidden on rolledOver and cancelled contracts;
      - the "Onboarding incomplete: X of Y payments synced" banner, plus the owner "Add missing onboarding payment" button.
    - New `payments/presentation/widgets/reverse_opening_dialog.dart`: reason required, shows the row count and total.
    - New `payments/presentation/widgets/add_onboarding_payment_sheet.dart`: date [disbursedOn, onboardedOn], amount ≤ outstanding, mode and reference. It offers no receipt share.
  - `lib/core/theme/app_theme.dart`: new token `AppSizes.boundedListMaxHeight` (420).
- **Tests**
  - New:
    - `test/features/contracts/onboard_contract_screen_test.dart` (10): at 400 and 1024 widths, the opening-total flow (helper, preview values, save, detail equals preview, docs), the itemised flow (fill from schedule, delete, add via sheet or dialog, offline "Saved · will sync"), and inline validation per field and per row. Plus O2 single mode, text scale 1.3×, collector sent away, and the New / Existing toggle.
    - `test/features/contracts/onboarded_contract_detail_test.dart` (8): labels at 400 and 1024; the incomplete banner and repair at 400 and 1024; a collector sees the banner only; "Reverse opening balance"; L2 hiding for rolledOver and cancelled.
    - `test/features/payments/s7c_onboarding_repair_test.dart` (12): the L2 guards, `OnboardingSync`, and `addOnboardingPayment` (dating, `lastPaymentOn` only moves forward, close at ₹0, refusals).
    - `test/domain/ledger/s7c_onboarded_regression_test.dart` (13, Task 22).
    - `firebase/test/sprint7c_onboarding.test.js` (28).
  - Updated for the user decision and M1/M2:
    - `test/domain/ledger/onboarding_test.dart` (+2): "row due today stays open", "disbursed today", "first row on disbursedOn".
    - `test/domain/ledger/tester/s7b_onboarding_test.dart`: E4 now asserts the new behaviour.
    - `test/features/contracts/onboard_contract_repository_test.dart` (+4: `batchLimit` 100, totals in batch 1, standard null).
    - `test/features/contracts/tester/s7b_onboard_repository_test.dart`: new chunk sizes and the contract key set.
    - `firebase/test/sprint7b_onboarding.test.js` and `firebase/test/tester_s7b.test.js`: contract payloads carry the M2 fields, and the replay mirrors the installment spill layout.
    - `test/features/borrowers/borrowers_screen_test.dart`: the "Existing loan" button is shown to owners only.
    - `test/features/contracts/contract_widget_harness.dart`: the onboard route and `extraOverrides`.

Key decisions:
- **L1 (user decision 2026-11-26).**
  - The spread walks the rows with `dueDate < today`.
  - Edge case: a loan disbursed **today** with an opening total has no earlier date, so it is dated `disbursedOn` (= today). This is the only case where opening cash lands on today.
  - If the advance is larger than today's row, FIFO still marks today's row paid. The *cash* is dated on the last earlier due date, so Received today stays ₹0.
- **M1.**
  - Installments use `BalancedChunks.spill`. They fill the room left after the payments in the last payment batch, then batches of their own.
  - Each batch's `totalPaidPaise` increment is still exactly that batch's payments. Spill ops carry no money.
  - Rules check: an installment create needs only `member && validNewInstallment && owner` (no `getAfter(contract)`), so an installment-only batch lands on its own. This is proven by an emulator test.
  - New layouts:
    - 366 rows + 300 payments: [450, 219] (was [450, 220]).
    - 1,100 payments: [450, 450, 450, 121], still 4 batches.
    - `batchLimit` 100: batch 1 is contract + disbursement + nextLoanNo + 97 payments.
- **M2.** The counts and totals are immutable facts written in chunk 1.
  - "Synced" counts the `origin: onboarding`, type `payment` docs of the contract **including reversed ones**. Reversals are separate docs, so a legitimate correction never raises a false "incomplete". A payment added through "Add missing onboarding payment" counts toward X.
  - The repair writes an itemised (`openingBalance: false`) onboarding payment through the existing `onboardingTx` rule. It moves `lastPaymentOn` only forward and closes the loan at ₹0 like any payment.
  - The repair is offered only on **active** contracts.
- **M2 rules are slightly stricter than asked** (all safe for honest clients):
  - `onboardedPaymentCount ≤ 1100`;
  - `onboardedTotalPaise < sanctionedPaise`;
  - chunk-1 `totalPaidPaise ≤ onboardedTotalPaise`.
- **L2.** Reversal is blocked for `rolledOver` and `cancelled` in both the UI and the repository. `closed` stays reversible, because it reopens. Rules are unchanged; this is a client-side guard, as the brief asked.
- **O2.** The screen keeps both inputs while you switch, but `OnboardingDraft.pastPayments` returns **only** the selected mode, and the save sends exactly that. A widget test asserts it.
- **Preview equals saved.** `OnboardingDraft.preview` runs the same `planOnboarding` (with placeholder uuids) and `projectContract` the detail uses. The widget test asserts the detail's overdue banner equals the preview's figures (5 overdue · ₹45,000 · 49d late).
- **Collector route.** There is no router redirect, so the screen itself shows "Only owners can onboard loans." and leaves, as the acceptance criterion requires. The rules deny the writes anyway.
- **Receipt share.** It only exists after Record payment, which onboarding never uses. The add-missing sheet deliberately has no share step.
- **Snackbars.** The submit uses `removeCurrentSnackBar()` first, so a pending "Filled N payments" message never hides "Saved · will sync".
- **No new packages.** One token added: `boundedListMaxHeight`.

Known limitations:
- **Notification scheduler.** It does not exist yet (Sprint 8). Task 22 instead asserts its two inputs: the overdue list contains the onboarded shortfall, and the upcoming-due feed holds no past rows.
- **Stitch.** The MCP tools were not loaded. As the design allows, the screen is composed from the existing screen 4 (form) and screen 7 (timeline) widgets; no new mock.
- **FLAG_SECURE** is not applied by this screen; no other balance screen sets it in code today either. Leave it to Sprint 8's responsive and security pass.
- **On-device check.** The on-device sprint goal (real offline onboarding and sync) needs the rules deployed first. Not run.

**Task 22 benchmark** (`flutter test`, JIT debug on the dev machine, median of 25 runs, daily loan 366 rows × 1,100 payments):
- `projectContract`: **0.23–0.29 ms**;
- `planOnboarding` + `projectContract`: **1.4–1.9 ms**;
- `OnboardingDraft.preview` (validate + spread + plan + project): **0.72–0.78 ms**.

Budgets asserted: 16 ms for projection, 50 ms for plan + project and for the preview. All are far below one frame.

Verification:
- `dart run build_runner build --delete-conflicting-outputs`: OK.
- `flutter analyze`: **No issues found.**
- `flutter test`: **1102 passed, 0 failed** (baseline 1053 + 49).
- `flutter test test/domain/ledger/onboarding_test.dart test/domain/ledger/tester/s7b_onboarding_test.dart --coverage --branch-coverage`: `onboarding.dart` has **101/101 lines and 43/43 branches** covered.
- `cd firebase && npm test`: **14 files, 519 passed** (baseline 491 + 28 new).
- `flutter build apk --debug --target-platform android-x64`: built `build/app/outputs/flutter-apk/app-debug.apk`.
- Nothing was committed, deployed or installed.

**REDEPLOY REQUIRED** (`firebase deploy --only firestore:rules`, a human step that was not run). Deploy before installing any build that contains the Sprint 7c screen. Sprint 7b's rules are still undeployed too, so this one deploy covers both.

Rules changes in this sprint (`firebase/firestore.rules`):
1. **Standard contract create:** `onboardedPaymentCount` and `onboardedTotalPaise` must be absent or null.
2. **Onboarded contract create (`validOnboarded`):**
   - `onboardedPaymentCount` must be an int from 0 to 1,100;
   - `onboardedTotalPaise` must be an int ≥ 0 and < `sanctionedPaise`;
   - `totalPaidPaise` must be ≤ `onboardedTotalPaise`.
3. **Owner contract update:** `onboardedPaymentCount` and `onboardedTotalPaise` join the immutable keys (`affectedKeys().hasAny`). The collector branch was already `hasOnly`.
4. **Attempt 2 (R1):** installment create also requires `existsAfter(contract)`, so there are no orphan rows.
5. **Attempt 2 (R2):** an onboarding payment's `amountPaise` must be ≤ `onboardedTotalPaise`. See "Fixes for Module Lead + Tester findings (Sprint 7c, attempt 2)" below.

Compatibility after the deploy:
- Older app builds keep working for standard contracts, because the fields are absent.
- An onboarding from a 7b-era build (no M2 fields) would now be denied. No such build was released.


**Module Lead — Sprint 7c Review (attempt 1):**
Date: 2026-11-26

- **Re-ran independently:** `flutter analyze` is clean, `flutter test` passes 1102/1102 and `npm test` passes 519/519. One vitest worker crashed when the rules suite ran alongside `flutter test`; a solo rerun was clean.
- **Checklist:** tokens, tabular figures, IST clock, domain math, adaptive sheets and the 7/5 layout, 48dp targets, owner gating mirrored in the rules, no mock-error copy, and one widget per file all pass.
- **Verified OK:**
  - M2 bounds and immutability, and the banner counting reversed payments;
  - L1 (the spread uses only rows due before today);
  - the preview equals the saved projection;
  - O2;
  - routing (`/onboard` sits before `/:id`; there is no collector deep link; the collector block is UI-only, with the rules and repository also refusing);
  - deploy compatibility for older builds;
  - no regressions.
- **R1 (medium):** orphan installments.
  - Spill installment-only batches can land when batch 1 is denied, because the installment rule has no contract check.
  - The reverse also happens: a contract lands without its schedule, and this goes undetected.
  - Fix:
    - (a) the rules get `existsAfter(contract)` on installment create, and the `sprint7c_onboarding.test.js:308` test flips to a failure;
    - (b) a batch-1-first op kind, so installments fill batch 1 ahead of payments (370 ops at the default), and only overflow when `batchLimit` is small.
- **R2 (medium):** the repair can double-count cash, when the "missing" batch is merely still queued on the onboarding phone.
  - Fix:
    - cap the repair at `onboardedTotal − Σ(gross onboarding payments)` and show "₹ missing";
    - enable it only on a server-confirmed snapshot;
    - add copy saying queued payments may still land;
    - add an overshoot banner ("exceeds what was onboarded").
- **L3 (low):** "Fill from schedule" defaults to today, which fills today's installment. Default it to the last due date before today instead.
- **Safe deploy order:**
  1. apply R1(a);
  2. `firebase deploy --only firestore:rules` (covers 7b and 7c);
  3. production smoke test: a 366-row standard create and a daily onboarding with 300+ payments;
  4. only then install a 7c build.
- **Verdict: CHANGES REQUESTED** (R1, R2, L3).

**Tester — Sprint 7c Results (attempt 1):**

New tests (test only):
- `test/features/contracts/tester/s7c_onboard_screen_test.dart` (17)
- `test/features/payments/tester/s7c_repair_test.dart` (11, with a `_PartialDb` fake that lands only the first N batches)
- `firebase/test/tester_s7c.test.js` (26)

44 cases covered:
- **Opening total:** the spread helper line, and today's row stays open (L1).
- **Preview and save:** the preview equals the saved detail. Labels, Ref, the Onboarded pill and the stamps are correct.
- **Dashboard:** Received today stays ₹0.
- **Save paths:** offline save; the itemised Fill / edit / delete flow; O2 sends only the selected mode.
- **Validation:** inline errors; the 3-year picker bounds; first-due bounds; the 40-character ref; fully repaid blocked; upfront ₹0.
- **Entry points:** owner, and collector (blocked everywhere).
- **Layout:** 360 at 1.3× text and 1024 (7/5 layout, dialog editor).
- **M1:** a small `batchLimit`, with every landed batch prefix still balanced.
- **M2:** a real partial landing shows the banner; the owner repair; a reversed payment raises no false banner; collectors get no repair.
- **L2:** rolledOver and cancelled are hidden; closed can still reverse and reopen.
- **Reverse opening balance UI.**
- **Rules:** M2 bounds and immutability, the repair window and roles, spill batches.

Full runs:
- `flutter analyze`: clean;
- `flutter test`: 1130/1130;
- `npm test`: 545/545.

Bugs Found: none.

Observations:
- **O1 (low):** the repair defaults its date to `onboardedOn`, so on the onboarding day it counts in Received today. It is also written as itemised (`openingBalance: false`) even on an opening-total loan, so Reverse opening balance skips it.
- **O2 (medium, = ML R2):** a repair from a second device can double-count when the batches are still queued. The rules don't cap a repair against `onboardedTotalPaise`.
- **O3 / O4:** info only.

Human verification (on device), after the rules deploy:
1. Offline weekly opening-total onboarding, then sync; the detail equals the preview.
2. Offline daily itemised onboarding, fully synced, with no banner.
3. Dashboard: Received today ₹0, and cash shown on its original dates.
4. The real date pickers.
5. Tablet 7/5 layout and dialogs, and 1.3× text on a phone.
6. A collector is blocked, including a real write denied.
7. Two devices, with a sync interrupted mid-way: the banner and the repair.

Sprint Test Summary: 54 passed, 0 failed.

**Fixes for Module Lead + Tester findings (Sprint 7c, attempt 2):**

- **R1 (a), rules: no orphan installments.**
  - Installment create now also requires `existsAfter(companies/{cid}/contracts/{contractId})`.
  - Every existing writer still passes. Standard create and rollover write the contract in the same batch, reschedule writes onto a stored contract, and older builds behave the same. The 7b and 7c replays also stay green.
  - Flipped from allowed to denied:
    - `sprint7c_onboarding.test.js`, "installment-only batch without its contract";
    - `tester_s7c.test.js` case 44, "spill batch landing before chunk 1".
  - New tests:
    - an installment-only batch for a stored contract is allowed;
    - when batch 1 is denied (a fully repaid total), every overflow installment batch is denied too, and no row or contract lands.
- **R1 (b), client: the schedule is atomic with the contract.**
  - New `BalancedChunks.early(op)`. Early ops take batch 1 ahead of the items; only what does not fit overflows, like spill.
  - `OnboardingPlan.chunks` adds the installments as early ops.
  - At the default limit, batch 1 is 1 contract op + 2 fixed (disbursement, `nextLoanNo`) + 366 installments = **369** ops before payments, leaving room for 81 payments. The brief's "370 / 80·449·449·122" counts one op too many.
    - Actual payment chunks for 1,100 payments: **[81, 449, 449, 121]**.
    - Ops per batch: [450, 450, 450, 122].
    - 366 rows + 300 payments: [450, 220].
  - These match the 7b layouts again.
  - Every batch's increment still equals that batch's payments.
- **R2 / Tester O2: the repair can no longer double-count.**
  - **`OnboardingSync`** now also carries:
    - `gross`: Σ of all onboarding payments, reversed included;
    - `onboardedTotal`;
    - `missing` = onboardedTotal − gross, floored at ₹0;
    - `isOvershoot` / `overshoot`;
    - `repairCap(outstanding)` = min(missing, outstanding);
    - `isOpeningTotal`.
  - Incomplete now means count < expected **or** missing > ₹0.
  - **`addOnboardingPayment` refuses:**
    - "Nothing is missing from this onboarding.";
    - amounts above the cap: "At most ₹X is missing from this onboarding."
  - **Banner:** "Onboarding incomplete: X of Y payments synced · ₹Z missing. Payments still queued on the phone that onboarded this loan will appear when it syncs. Check that phone first."
  - **Server-confirmed snapshot:** new `contractTransactionsConfirmedProvider` (`watchContractTransactionsConfirmed`, `includeMetadataChanges`, `!isFromCache && !hasPendingWrites`, the `company_repository.dart:179` pattern). The repair button is enabled only when it is true; otherwise it shows a disabled "Waiting for sync…".
  - **Sheet:** shows "₹X missing · at most ₹Y can be added", the same queued-payments copy, and inline cap validation.
  - **Overshoot banner:** "Onboarding payments exceed what was onboarded by ₹X. Review and reverse the duplicate." It shows "by N payments" when only the count is over, and it replaces the incomplete banner and the repair.
  - **Server side (cheap and safe, added):** `onboardingTx` now denies any single onboarding *payment* with `amountPaise > onboardedTotalPaise`.
  - **Limitation:** a true Σ cap cannot be expressed in rules, which have no aggregation. A determined client could still add several payments that are each within the bound. The client cap and the overshoot banner cover honest devices.
- **L3.** "Fill from schedule" opens its picker on the last due date before today (or yesterday, clamped to the first due date). Today can still be picked.
- **Tester O1.**
  - **Default date:** new `defaultRepairDate(snapshot, today)` picks the first base due date after the newest landed onboarding payment that has no payment of its own (the gap). Failing that, the last due date before today; failing that, `disbursedOn`. It never picks today unless the loan was disbursed today.
  - **Opening-total loans:** when the landed onboarding payments are opening-balance rows, the repair is written with `openingBalance: true` and the "Opening balance" note, so "Reverse opening balance" covers it. Itemised loans keep `false`.
  - If nothing has landed yet, the sheet shows a "Part of an opening total" switch (default on).

Tests added or changed:
- **New:**
  - `test/core/firebase/balanced_chunks_test.dart` (+2): early ops are first in batch 1; overflow only at a small limit.
  - `test/features/payments/s7c_onboarding_repair_test.dart`:
    - the repair group is rebuilt on partial snapshots (the old tests assumed nothing was missing);
    - the R2 cap, including a reversed payment counting as onboarded;
    - overshoot detection;
    - O1 opening-balance repair;
    - `defaultRepairDate` (3 cases).
    - Removed: the "repair closes the loan" test. Under the cap a repair can only clear the balance when live payments overlap, so the path stays in code but is no longer unit-tested.
  - `test/features/contracts/onboarded_contract_detail_test.dart` (+4):
    - the banner and sheet amounts;
    - the cap error inline;
    - the gap date 19 Sep;
    - the repair labelled "Opening balance";
    - "Waiting for sync…" at 400 and 1024;
    - the overshoot banner at 400 and 1024.
  - `test/features/contracts/onboard_contract_screen_test.dart` (+1): L3 default and today allowed.
  - `firebase/test/sprint7c_onboarding.test.js` (+3): the R1 cases and the single-payment bound.
- **Expectations changed legitimately by the fixes:**
  - `onboard_contract_repository_test.dart`:
    - 300 payments: [81, 219] and ops [450, 220] (was [300] / [450, 219]);
    - `batchLimit` 100: chunks [0, 99, 99, 99, 3] and ops [100 × 6, 73].
  - Tester `s7b_onboard_repository_test.dart`:
    - 300: [81, 219] / [450, 220] / sums [₹8,100, ₹21,900];
    - 1,100: ops [450, 450, 450, 122] / sums [₹810, ₹4,490, ₹4,490, ₹1,210].
  - Tester `firebase/test/tester_s7b.test.js`: the replay builder mirrors installments-first, and `chunkSizes` takes nInst. Expected sizes: 300 → [81, 219], 1,100 → [81, 449, 449, 121], (250, 366, limit 100) → [0, 99, 99, 52]. The test name now reads "450 + 220 ops".
  - Tester `test/features/payments/tester/s7c_repair_test.dart`:
    - "chunk 1 only" → "first two batches only" (`_PartialDb(2)`), since batch 1 now holds the schedule and no payments at `batchLimit` 100;
    - the repair loop's last step adds the remaining missing cash, because the banner now stays until the onboarded total is back;
    - one `ensureVisible` was dropped, because it scrolled the now taller banner out of the lazily built list.
  - Tester `firebase/test/tester_s7c.test.js` case 44: allowed → denied (R1a).

Verification (attempt 2):
- `dart run build_runner build --delete-conflicting-outputs`: OK.
- `flutter analyze`: **No issues found.**
- `flutter test`: **1141 passed, 0 failed** (baseline 1130 + 11).
- `cd firebase && npm test` (run alone): **15 files, 548 passed** (baseline 545 + 3).
- `flutter build apk --debug --target-platform android-x64`: built.
- Benchmark unchanged: projection about 0.3 ms, plan + project about 1.5 ms, preview about 0.7 ms.
- Nothing was committed, deployed or installed.

**REDEPLOY REQUIRED (updated for attempt 2):** `firebase deploy --only firestore:rules`, a human step that was not run. It covers 7b and 7c.

Additional rules changes in attempt 2:
1. **R1, installment create:** also requires `existsAfter(contract)`.
2. **R2, `onboardingTx`:** an onboarding payment's `amountPaise` must be ≤ the contract's `onboardedTotalPaise`.

Safe order (Module Lead):
1. Deploy the rules.
2. Run a production smoke test: a 366-row standard create, and a daily onboarding with 300+ payments.
3. Only then install a 7c build.


**Production smoke-test fix (Sprint 7c, attempt 3):**

- **Evidence:** live project, rules deployed, emulator app, owner. The loan was a daily onboarding of ₹1,00,000 at ₹300/day: 334 installments and 328 itemised payments.
  - **Batch 1 was accepted:** the contract, 334 installments (early), the disbursement, `nextLoanNo` and 113 payments.
  - **Batch 2 was rejected** with `PERMISSION_DENIED` at `companies/…/contracts/884b17af…`. It held the contract increment and 215 onboarding payments.
  - A single "Add missing onboarding payment" was then accepted, and the banner went to 114 of 328.
  - **Conclusion:** the rule logic is correct. Production enforces a per-batch rule-evaluation budget that the emulator does not. Each onboarding tx runs `onboardingTx` (a `getAfter(contract)` plus date and mode checks).
- **Fix: a money-item cap per balanced batch, separate from the op limit.**
  - `lib/core/firebase/balanced_chunks.dart`:
    - new `maxLedgerItemsPerBatch = 100`, documented with the evidence above (safely below the 113 that passed);
    - `BalancedChunks` takes `maxItems` (default 100);
    - `firstRoom = min(limit − fixed − 1 − earlyInFirst, maxItems)` and `laterRoom = min(limit − 1, maxItems)`;
    - early and spill ops (installments, flips; cheap rules) still fill up to the 450-op limit.
  - Threaded through:
    - `OnboardingPlan.chunks(maxItems:)`;
    - `ContractRepository.batchMaxItems` (used by `onboardContract`);
    - `PaymentRepository.batchMaxItems` (used by `reverseOpeningBalance`).
  - Docs updated: `maxPastPayments` now reads "up to 12 batches", and the `onboardContract` / `reverseOpeningBalance` comments are updated. No code capped the batch count, so there was nothing else to relax.
  - **New layouts:**
    - The smoke-test loan: [100, 100, 100, 28] payments, ops [437, 101, 101, 29].
    - 366 rows + 300 payments: [81, 100, 100, 19] (4 batches).
    - 1,100 payments with 366 rows: 81 + 10 × 100 + 19, i.e. **12 batches**. With a shorter schedule it is 11.
- **M2 is unaffected:** `onboardedPaymentCount` / `onboardedTotalPaise` are still written in batch 1, the banner and repair count docs (not batches), and every batch still balances its own payments.
- **`ChunkedBatch` users, reviewed and left alone:**
  - Record payment, close with waiver and reverse payment: ≤ 3 primary docs plus `contractActive` flip updates. The flip updates use cheap rules (`onlyChanged`, no `get`).
  - Rollover: its primary batch has the same shape as a standard create (contract + ≤ 366 installments + 2 live txs + 2 updates). Production already accepted 334 installments in one batch.
- **Tests:**
  - New `test/features/contracts/s7c_batch_budget_test.dart` (4), using a recording fake that logs each committed batch:
    - 328 and 1,100 payments never put more than 100 payments in a batch, batch 1 still holds the whole schedule, and M2 sync is complete;
    - the smoke-test layout;
    - reverse opening balance over 250 rows writes [100, 100, 50] reversals per batch, and totalPaid returns to ₹0.
  - `balanced_chunks_test.dart` (+1): the `maxItems` cap.
  - Expectations updated:
    - `onboard_contract_repository_test.dart`: 300 → [81, 100, 100, 19] / [450, 101, 101, 20]; 600 → 7 batches; 1,100 → 12; every batch ≤ 100 items.
    - Tester `s7b_onboard_repository_test.dart`: the 300 and 1,100 layouts and sums.
    - Tester `firebase/test/tester_s7b.test.js`: `MAX_ITEMS = 100` in the replay `chunkSizes`, plus the expected sizes, including 328/334 → [100, 100, 100, 28]; replay titles updated to 4 and 12 batches.
    - `firebase/test/sprint7b_onboarding.test.js`: the later-chunk helper defaults to 100 payments.
- **Verification:**
  - `flutter analyze`: clean.
  - `flutter test`: **1146/1146** (baseline 1141 + 5).
  - `cd firebase && npm test` (alone): **548/548**.
  - `flutter build apk --debug --target-platform android-x64`: built.
  - No rules change; nothing deployed, committed or installed.
- **Human step:** repeat the smoke test with this build. Expect 4 onboarding batches for the 328-payment loan, all accepted. Re-check a 1,100-payment onboarding on the live project once.

**Production root cause + sync-list fix (Sprint 7c, attempt 4):**

- **Evidence chain** (live project, emulator app, rules deployed):
  1. Daily onboarding, ₹1,00,000 at ₹300/day, 334 installments, 328 payments. Batch 1 was accepted (contract + 334 installments + disbursement + `nextLoanNo` + 113 payments). Batch 2 (contract increment + 215 payments) was rejected with PERMISSION_DENIED.
  2. Attempt 3 diagnosed a per-batch rule budget and capped batches at 100 money items. **That diagnosis was wrong:** with the 100 cap, batches 2–4 (100, 100 and 28 payments) were all denied, and with a 10 cap all 32 later batches were denied.
  3. An experiment that committed batch 1, **awaited its server ack**, and only then committed the rest synced all 328 payments with 0 rejections (Loan #08).
  4. **Root cause:** production evaluated the later batches before batch 1 (437 writes) had landed. The contract did not exist yet, so the contract `update` and the onboarding txs' `getAfter(contract)` failed. The emulator applies batches serially, so the tests never saw it.
  5. The coordinator reverted their temporary rule change and redeployed. Their experiment in `BalancedChunks.commit()` is replaced by the design below.
- **Fix: the "sync list" (user decision, offline-safe).**
  - **Batch 1** (`OnboardingPlan.firstBatch`, the only write `onboardContract` sends) contains:
    - the contract, with `totalPaidPaise: increment(Σ batch-1 payments)`;
    - every installment, so the schedule is always atomic with the contract (`firstPaymentCount` throws if a limit could not hold it; never at 450);
    - the disbursement and `nextLoanNo`;
    - up to 100 payments;
    - when more remain, the durable queue doc **`companies/{cid}/onboardingQueues/{contractId}`**.
  - **Queue doc** (`OnboardingQueue`): `contractId`, `status` (pending → complete | cancelled), and `entries`. Each entry holds the pre-generated tx uuid, paidOn, amount, mode, reference and openingBalance, with compact keys `i/d/a/m/r/o`, about 100 B each, so 1,100 entries is roughly 110 KB, far below 1 MiB. Also `count`, `totalPaise`, `createdBy`, `createdAt`, `updatedAt` and `schemaVersion`. The device that onboarded never loses the plan, even offline or after an app kill.
  - **Resumer:** `ContractRepository.resumeOnboarding` (owner only) works like this:
    - it reads the queue, the contract and the contract's transactions **from the server** (`Source.server`);
    - it stops if the queue is not pending, if the contract is not on the server yet (`notReady`), if the contract is no longer active (`stopped`), or when offline;
    - it skips queued ids that already exist (idempotent across devices and retries);
    - it writes the rest in balanced batches of at most 100, **one at a time, each awaiting its ack**; every batch increments `totalPaidPaise` by exactly its own payments;
    - it marks the queue `complete` when all have landed. The doc is never deleted: it is a small audit record, and the rules forbid delete.
    - If two devices race, a batch that re-sends an existing id is denied as a whole (a transaction cannot be overwritten), so totals stay balanced. A rules test proves it.
  - **Triggers:**
    - `ContractActions.onboard`, right after a synced batch-1 ack;
    - `onboardingAutoResumeProvider`, watched by `App`. For owners only, it listens to pending queues (`includeMetadataChanges`, so batch 1 reaching the server re-triggers it) and runs on every app resume (`AppLifecycleListener`).
    - The resumer runs once per contract at a time on a device. Collectors never resume.
  - **UI:**
    - While a queue is pending, contract detail shows "Finishing onboarding sync… X of Y payments. This completes automatically on an owner's phone when it is online." (info, not an error), with no repair.
    - The M2 incomplete banner and "Add missing onboarding payment" remain only as a fallback when there is no pending queue, for example the four broken loans from earlier builds.
    - The overshoot banner is unchanged.
- **Reverse opening balance / Cancel batches.** These are on an existing contract, so they don't depend on each other, but they now go through `commitInOrder`: sequential while acks arrive within 3 s; if one is not acknowledged in time (offline), the rest are committed at once and queue in order.
- **Cancel onboarded loan** (user decision; cleans up #04, #05 and karthik's two partial loans, and covers the deferred "undo a wrong onboarding"):
  - It is an owner action on onboarded contracts that are active or closed, and it needs a reason.
  - `PaymentRepository.cancelOnboardedLoan` reverses every unreversed onboarding payment, each dated on its original date with mode and origin copied, in balanced batches of ≤ 100. The last batch sets `status: cancelled` + `closedAt`, marks a pending queue cancelled, and flips `contractActive: false` on every doc.
  - It is refused while live payments or waivers are unreversed ("Reverse the payments recorded after onboarding first."). A failed run leaves the loan active, so it can simply be run again.
  - UI: contract menu → "Cancel onboarded loan" (new `cancel_onboarded_dialog.dart`).
  - Rules: no change was needed. The owner contract update already allows `status: cancelled`, the collector branch can't, and onboarding reversals pass `onboardingTx`. All three are proven by rules tests.
- **KPI exclusion.**
  - Cancelled loans are not in the active projections, and are not history contracts (closed / rolled over), so they never count in net disbursed, receivable, overdue, the tracker or calendar rows. Lent was already excluded.
  - Their transactions did reach the dashboard through the inactive-tx history listener. Reversals dated on the originals net them to ₹0, but payment counts on calendar days still showed.
  - New `dashboardTransactions` in `portfolio_providers.dart` keeps inactive txs only of history contracts, so a cancelled loan is excluded explicitly. Tested.
  - The borrower profile still lists the reversed pairs in its ledger (audit); its Collected nets to ₹0.
- **Files:**
  - New:
    - `lib/features/contracts/data/onboarding_queue.dart`
    - `lib/features/contracts/application/onboarding_resumer.dart` (+ `.g.dart`)
    - `lib/features/payments/presentation/widgets/cancel_onboarded_dialog.dart`
  - Changed:
    - `onboarding_plan.dart`: `OnboardingLayout`, `layout`, `firstPaymentCount`, `queue`, `firstBatch`, `onboardingChunks`, `onboardingPaymentTx`; `chunks()` removed;
    - `contract_repository.dart`: batch 1 only, `resumeOnboarding`, `ResumeOnboardingCommand`, `ResumeOutcome`, `resumeGrace`;
    - `contract_providers.dart`: resume after the ack;
    - `ledger_snapshot_repository.dart`: queue streams;
    - `balanced_chunks.dart`: the experiment replaced by `commitInOrder`; the cap's doc comment corrected;
    - `payment_repository.dart`: cancel;
    - `payment_providers.dart`;
    - `contract_detail_screen.dart`: the finishing banner and the menu;
    - `portfolio_providers.dart`;
    - `firestore_paths.dart`;
    - `app.dart`;
    - `firebase/firestore.rules`.
- **Tests:**
  - New:
    - `test/features/contracts/s7c_sync_list_test.dart` (14): batch 1 + queue shape, no queue when everything fits, 1,100-entry size, the resumer completing in 3 sequential balanced batches, idempotency with 30 already landed, the offline path (`notReady` until batch 1 lands, then complete), a collector never resuming (repository and provider), the owner provider, a cancelled contract stopping, Cancel (≤ 100 per batch, dates, flips, queue cancelled, refusals), and KPI exclusion;
    - widget tests in `onboarded_contract_detail_test.dart` (+6): "Finishing onboarding sync…" at 400 and 1024, the fallback after a completed queue, a collector seeing "Finishing…" with no Cancel, the Cancel flow, and Cancel blocked while live payments remain;
    - `firebase/test/sprint7c_queue.test.js` (19): queue create, shape and bounds; resumer ordering; duplicate-id denial; status-only updates; reads; and the cancel writes.
  - Updated, because they assumed `commit()` fires every batch at once:
    - `onboard_contract_repository_test.dart`: an `onboardAll` helper (batch 1 + resume); 300 payments → [80, 100, 100, 20] / ops [450, 101, 101, 21]; the small-limit overflow test replaced by a `maxItems` 10 test plus "a limit too small for the schedule throws";
    - `s7c_batch_budget_test.dart`: resume after batch 1; smoke layout ops [438, 101, 101, 29];
    - Tester `s7b_onboard_repository_test.dart`: 300 → [80, 100, 100, 20], 1,100 → 80 + 10 × 100 + 20, resume added;
    - Tester `s7c_repair_test.dart`: `_onboardOn` = batch 1 + resumer with `maxItems`; partial-landing cases model pre-attempt-4 data via `legacyPartial` (no queue), so the repair fallback is still covered; the menu assertion moved because "Cancel onboarded loan" now keeps the menu;
    - Tester `firebase/test/tester_s7b.test.js`: the replay writes batch 1 with the queue doc and commits later batches sequentially; sizes are [80, …].
  - **Known test-harness limit:** `fake_cloud_firestore` does not re-emit a converter-typed doc listener for an untyped batch `update`, so the Cancel widget test asserts the stored status rather than the "Cancelled" pill.
- **Verification:**
  - `dart run build_runner build`: OK.
  - `flutter analyze`: clean.
  - `flutter test`: **1166/1166** (baseline 1146 + 20).
  - `cd firebase && npm test` (alone): **16 files, 567/567** (baseline 548 + 19).
  - `flutter build apk --debug --target-platform android-x64`: built.
  - Nothing was committed, deployed or installed.
- **REDEPLOY REQUIRED** (`firebase deploy --only firestore:rules`; the coordinator deploys after review). New rules block `companies/{cid}/onboardingQueues/{contractId}`:
  - read: members;
  - create: owner only, in the same batch as a new onboarded contract (`!exists` before, `existsAfter` after, `origin == 'onboarded'`), with a key whitelist, `status == 'pending'`, 1–1,100 entries, `count == entries.size()`, `totalPaise` ≥ 0, `createdBy` = caller, and count and total ≤ the contract's `onboardedPaymentCount` / `onboardedTotalPaise`;
  - update: owner only, `status` and `updatedAt` only, from pending to complete or cancelled;
  - delete: never.
  - Without the deploy, any onboarding with more than one batch's payments fails at batch 1, because the queue doc has no rule. Smaller onboardings (no queue) work either way.
- **Human steps after the deploy:**
  1. Re-run the smoke test: a 328-payment daily onboarding should show "Finishing onboarding sync…" briefly, then complete.
  2. Onboard offline, kill the app, reopen it online, and confirm it completes on resume.
  3. Use "Cancel onboarded loan" on #04, #05 and karthik's two partial loans.

**Module Lead attempt-4 review + fixes (Sprint 7c, attempt 5):** the core ordering fix PASSED; the findings below are fixed.

- **F1 (blocking): Cancel raced a running resumer**, leaving a cancelled loan with unreversed onboarding payments. Fixed in three places:
  - **(a) Rules:** `onboardingTx` adds `(d.type != 'payment' || c.status != 'cancelled')`. It reuses the existing `getAfter(contract)`, so there is no new document access. It uses `!= 'cancelled'`, not `== 'active'`, because a repair may close the loan in its own batch. Reversals stay allowed.
  - **(b) Resumer:** it re-reads the queue and the contract (`Source.server`) before EACH batch, and stops (`stopped`) if the queue is not pending or the contract is not active. A queue that was cancelled before the final "complete" update also returns `stopped`.
  - **(c) Cancel:**
    - When a queue is pending, it commits the queue → `cancelled` update FIRST and awaits its ack. Without an ack it refuses with "Connect to the internet to cancel a loan that is still syncing."
    - Reversal targets now come from a SERVER read of the contract's transactions. If that read fails, the cached snapshot is used only when no queue was pending.
- **F2: recovery for a cancelled-but-not-netted loan.**
  - `cancelOnboardedBlocker` allows a re-run when `isCancelUnfinished` (cancelled, onboarded, unreversed onboarding payments).
  - That run writes the reversals plus the `contractActive` flips only, with no status or `closedAt` change.
  - UI: a "Cancel not finished: N onboarding payments are not reversed yet." banner, a "Finish cancelling" button and menu item (owner), and dialog copy "…The loan stays Cancelled."
  - Cancel's own reversals don't go through `reversalLockedMessage`, and the rules allow onboarding reversals on a cancelled loan (rules test).
  - The stale Cancel doc comment is rewritten.
- **F3:** the `BalancedChunks` class comment now describes `commitInOrder`: sequential acks, the offline fallback, and that it is used only where batches don't depend on each other.
- **F4:** a pending queue on a loan that is not active (closed or rolled over) shows the M2 incomplete banner (repair only where valid) instead of "Finishing…".
- **F5:**
  - **Debounced trigger:** `PendingQueues` carries `ids` and `hasPendingWrites`, and `resumeTriggers` / `resumeTriggerChanged` fire only on the first emission, an id-set change, or `hasPendingWrites` going true → false.
  - **Retry:** a permission-denied resumed batch is retried once at once (re-read and skip). A second denial returns the new `ResumeOutcome.denied` until the next trigger.
- **Tests:**
  - New `test/features/contracts/s7c_attempt5_test.dart` (10):
    - the race (Cancel lands after the first resumed batch: the resumer stops, totals stay balanced, and Finish cancelling nets every landed payment from a server read);
    - queue cancelled first;
    - offline refusal;
    - server-read targets;
    - F2 already-netted vs reversals-only;
    - F5 trigger rules and the stream filter;
    - retry once, and give up after two denials.
  - Widget tests (+4): F4, F2 at 400 and 1024 (banner, dialog, reversals), and F2 for a collector.
  - `firebase/test/sprint7c_queue.test.js` (+5): a resumed batch or single onboarding payment on a cancelled loan is denied; a repair that closes the loan in its batch is allowed; reversals on a cancelled loan are allowed; a collector can't reopen a cancelled loan.
  - Updated legitimately:
    - the L2 "cancelled" widget cases (my `onboarded_contract_detail_test.dart` and the Tester's `s7c_repair_test.dart`) now expect only "Finish cancelling" in the menu;
    - `s7c_sync_list_test.dart` no longer lists "cancelled" among Cancel refusals (it now asserts F2 allows it).
- **Verification:**
  - `flutter analyze`: clean.
  - `flutter test`: **1180/1180** (baseline 1166 + 14).
  - `cd firebase && npm test` (run alone, afterwards): **572/572** (baseline 567 + 5).
  - `flutter build apk --debug --target-platform android-x64`: built.
  - Nothing was committed, deployed or installed.
- **REDEPLOY REQUIRED** (`firebase deploy --only firestore:rules`; covers 7b, 7c and attempts 2/4/5). Attempt 5 adds one rule: in `onboardingTx`, no onboarding `payment` on a contract whose post-batch status is `cancelled`. Deploy it together with the attempt-4 `onboardingQueues` rules.

**Cancelled-loan detail fix (Sprint 7c, attempt 6):**

- **Bug:** after the attempt-5 live checks passed on production, a cancelled loan's detail page still showed the red overdue banner and overdue-styled rows.
- **Fix:**
  - `contract_detail_screen.dart` hides the overdue and excess banners, the auto-extension note and the extension rows when the loan is cancelled, and shows a neutral "This loan is cancelled…" note.
  - `installment_row_card.dart` renders every row of a cancelled loan neutral: no overdue colour, rail, icon or "Overdue by" text, no Paid tick, no actions, just a "Cancelled" pill and "Not collected · loan cancelled".
  - The collect/record footer was already hidden for any inactive loan.
  - The borrower-profile cards never show cancelled loans (active and closed/rolled-over only), so they needed no change.
- **Tests:** +4 widget tests at 400 and 1024, for a finished and an unfinished cancel.
- **Verification:** `flutter analyze` is clean; `flutter test` passes **1184/1184**; the APK built. No rules change; nothing was committed or installed.

**Orchestrator re-run (attempt 2):** `flutter analyze` is clean; `flutter test` passes 1141/1141; `npm test` passes 548/548.

**Rules deployed 2026-11-26** to `microfinance-loan-mgr`. This covers 7b + 7c, including the attempt-2 changes (R1 `existsAfter`, R2 single-payment bound). The 7c debug APK is installed on emulator-5554 and awaiting human verification and the production smoke test.

**Human verification + live checks (2026-11-27): PASSED.** The user approved ("commit and push").

Run on the emulator against production, after the attempt-5 rules were deployed:
1. A daily onboarding with 329 itemised payments synced fully online, with no banner and 0 rejected writes.
2. An offline onboarding of 329 payments, with the app force-stopped and reopened online, was completed by the resumer.
3. "Cancel onboarded loan" ran on the 4 broken loans (#04, #05, #06, #07) with 0 rejections. The cancelled-loan detail page now renders in a neutral style (attempt 6).
4. The dashboard KPIs exclude cancelled loans:
   - net disbursed ₹6,09,000, 4 active;
   - receivable ₹2,54,200;
   - collected ₹3,96,800;
   - overdue ₹2,300.
5. A new standard daily loan with 366 installments (#11, ₹366) was created in a single batch, then closed with one payment that flipped all 366 docs. 0 rejections.

The production batch-ordering lesson is in project memory.

Final totals:
- `flutter analyze`: clean;
- `flutter test`: 1184/1184;
- `npm test`: 572/572.

### Sprint 8
**Sprint Goal:** Settings works end to end: notification prefs, MPIN change, sign out and delete account. Digest, overdue and per-installment local notifications fire and deep-link correctly. Every screen adapts correctly on phone and tablet widths.

**kani-orchestrator:role-ui-team — Task 15 Settings & notifications:**

Files created/modified:
- `lib/domain/ledger/notification_plan.dart` (exported from `ledger.dart`):
  - `planCollectionNotifications(prefs, today, nowMinuteOfDay, rows, overdue, companyName)`, a pure function;
  - `DigestTime` (`'HH:mm'` parse with an 08:00 fallback, `display` "8:00 AM");
  - `PlannedNotification` (value-equal) and `NotificationKind` {digest, installment, overdue};
  - `notificationWindowDays = 14`, `maxInstallmentReminders = 300`.
- `lib/features/notifications/data/local_notification_gateway.dart`:
  - the `LocalNotificationGateway` seam;
  - `FlutterLocalNotificationGateway`: IST `TZDateTime`, `AndroidScheduleMode.inexactAllowWhileIdle`, one channel per kind, `ic_stat_ledger` icon;
    - `replaceAll` cancels **pending** alarms only, so a delivered digest stays in the tray;
    - `cancelAll` also clears delivered ones and is used on sign-out and deletion;
  - `InMemoryNotificationGateway` for tests.
- `lib/features/notifications/application/notification_providers.dart`:
  - `CollectionNotificationScheduler`: the debounced (2 s) re-planner, which skips an unchanged plan;
  - `PendingDeepLink` / `readyDeepLink`: a deep link is held until the app is unlocked with a company ready and no auto-lock check is in flight;
  - `notificationBootstrap` (plugin init, tap callback and the cold-start launch payload);
  - `NotificationPermission` (the Android 13 prompt, once per install, plus re-request), `notificationsAllowed`, `notificationPrefs`, `notificationPayload`.
- `lib/features/settings/`:
  - `data/account_repository.dart`: server-only reads plus the single deletion WriteBatch;
  - `data/sync_signals.dart`: connectivity_plus + `snapshotsInSync` + `waitForPendingWrites`, with a fake;
  - `application/account_exit.dart`: the pure `decideExit` / `AccountExitPlan`;
  - `application/settings_providers.dart`: `SettingsActions` (prefs, auto-lock, sign-out, deleteAccount), `SyncStatus`, `accountExitPlan`, `appVersion`, `autoLockMinutes`, `biometricAvailable`.
- `lib/features/settings/presentation/screens/`:
  - `settings_screen.dart`: one column on compact, two columns on expanded;
  - `change_mpin_screen.dart`;
  - `delete_account_screen.dart`;
  - `legal_screen.dart`: in-app Privacy policy and Terms, which work offline and before sign-in.
- `lib/features/settings/presentation/widgets/`:
  - `settings_group.dart`, `settings_tile.dart`, `settings_switch_tile.dart`;
  - `profile_card.dart`, `sync_status_card.dart`;
  - `company_settings_group.dart`, `notification_settings_group.dart`, `security_settings_group.dart`, `about_settings_group.dart`, `account_settings_group.dart`.
- `lib/features/auth/application/session_controller.dart`:
  - `verifyCurrentMpin`, which counts towards the same 5-try lockout;
  - `changeMpin`;
  - `setBiometricEnabled`, which runs a real prompt before enabling;
  - `completeAccountDeletion`, plus `kAccountDeletedMessage` / `kAccountDeletionIncompleteMessage`.
- `lib/features/auth/application/lock_controller.dart`: the background timestamp is cleared only after the resume decision, so `state == null` also means "no lock check in flight" (the deep link waits for it).
- `lib/features/auth/data/auth_repository.dart`: `deleteAccount()`, which deletes the Firebase Auth user and then signs out of Google.
- `lib/features/auth/presentation/widgets/device_only_note.dart`: the Privacy / Terms links now open the pages (the Sprint 3 TODO).
- `lib/features/company/application/company_providers.dart`: `AccountDeletionInProgress`. While it is set, the removed-member guard skips its lost-access side effects, which would otherwise re-create `user_settings`.
- `lib/features/onboarding/data/user_settings_repository.dart`: `setNotificationPrefs` (merge patch of the whole `notifications` map, offline-safe).
- `lib/core/routing/app_router.dart`:
  - `AppRoutes.homeTab` / `dueToday` (`/home?tab=today`) / `settings` / `changeMpin` / `deleteAccount` / `privacy` / `terms`;
  - `isNotificationTarget` (an allow-list: Due Today, `/overdue`, `/contracts/{id}/pay`);
  - `/legal/*` is reachable in every auth stage;
  - Home reads `?tab=`.
- `lib/app.dart`: watches the bootstrap and the scheduler. It opens a ready deep link with `go(/home)` + `push(link)`, so Back returns to the dashboard.
- `lib/features/dashboard/presentation/screens/home_screen.dart`:
  - the Settings tab is live;
  - `initialTab` / `didUpdateWidget` handle a repeat deep link;
  - the temporary header kebab menu was removed.
- `lib/features/dashboard/presentation/screens/dashboard_screen.dart`: `focusDueToday` scrolls the Due Today list into view. The body is now a `SingleChildScrollView` + `Column`, so the anchor is always laid out.
- `android/app/src/main/AndroidManifest.xml`:
  - `POST_NOTIFICATIONS` and `RECEIVE_BOOT_COMPLETED`;
  - the plugin's `ScheduledNotificationReceiver` and `ScheduledNotificationBootReceiver` (BOOT_COMPLETED, MY_PACKAGE_REPLACED, QUICKBOOT);
  - **no** SCHEDULE_EXACT_ALARM / USE_EXACT_ALARM.
- `android/app/src/main/res/drawable/ic_stat_ledger.xml`: a white vector status-bar glyph. `res/raw/keep.xml` keeps it under resource shrinking. Gradle was unchanged: core-library desugaring was already on.
- `firebase/firestore.rules`: the **close company** branch (see below).
- Tests: 96 new Flutter tests (suite 1184 → 1280) and 18 new rules tests (572 → 590):
  - `test/domain/ledger/notification_plan_test.dart` (16): 100% of the new lines (90/90);
  - `test/features/notifications/notification_scheduler_test.dart` (9) and `deep_link_test.dart` (7);
  - `test/features/settings/settings_screen_test.dart` (14), `change_mpin_test.dart` (6) and `delete_account_test.dart` (11);
  - `firebase/test/sprint8_account.test.js` (18).
  - Updated: `test/features/auth/auth_fakes.dart` (fake `deleteAccount`; `AuthHarness` overrides the notification gateway, a zero debounce and fake sync signals) and `test/features/company/company_switcher_test.dart` (Members is now reached through Settings).

Key decisions:
- **One pure plan, re-run on every input.** The scheduler listens to:
  - `portfolioProvider`, so every ledger change re-plans: contract created or onboarded, payment recorded or reversed, reschedule, rollover, waiver, cancel, and any sync from another device (all arrive as snapshot changes);
  - the active company (switch), the uid, `user_settings.notifications`, the auth stage, the IST day and the deletion flag;
  - app start (its first build).

  Each run cancels pending alarms and schedules at most 14 days ahead. An unchanged plan is not re-sent.
- **Plan rules:**
  - Digest: open rows due that day (count + Σ remaining). Body: "5 collections due today · ₹42,500". Opens `/home?tab=today` (Dashboard scrolled to Due Today).
  - Per-installment reminder (off by default): "Suresh Verma · Loan #04 · ₹3,500 due today". Opens `/contracts/{id}/pay` (the Record Payment sheet over the contract).
  - Overdue nudge: today's overdue rows aged by one day per day, plus rows that will have fallen due by then, assuming no further payments; a payment re-plans. Body: "3 overdue · ₹25,500 · highest 5 days". Opens `/overdue`.
  - All three fire at the digest time, as the requirement says. Today's slot is skipped once that time has passed.
  - Fully paid rows, auto-extension rows (they re-plan money that is already in the overdue nudge), history rows and rows outside the window never notify.
  - Per-installment reminders are capped at 300 per plan, under Android's 500-alarm limit; the digest still covers the rest.
- **Roles.** Requirements: collectors see all dues of their company and may record payments. Both roles therefore get the same three kinds, and the Record Payment deep link is valid for both. Notifications are only ever for the **active** company (the title is the company name). They are cancelled on sign-out, account deletion, or when there is no company.
- **Deep links respect the MPIN lock.** A tap (warm) or the launch payload (killed app) goes into `PendingDeepLink`, which takes allow-listed routes only. It opens once the app is unlocked, the company gate is ready and no auto-lock decision is pending, so a tap that wakes a locked app opens after the MPIN.
- **Permission.** The Android 13 prompt is shown once per install, at first use (the first unlocked session with a company; a secure-storage flag). A denial is respected and the app keeps working. Settings shows "Notifications are off · Allow" when they are blocked, and turning a kind on re-requests.
- **Copy.** Every notification setting says "on this phone". The footnote says borrowers are never messaged automatically. There is no "Local SQLite encrypted" line; the sync card says "Works offline · syncs automatically".
- **Settings sources of truth.**
  - Notification prefs are in `user_settings` (per user, synced).
  - Auto-lock and biometric stay **device-local** in secure storage, like the MPIN. `UserSettings.autoLockMinutes` stays unused (this settles the Sprint 3 note).
  - Auto-lock choices are Immediately / 1 / 5 / 15 min.
- **Change MPIN:** current → new → confirm.
  - A wrong current MPIN uses the same 5-try counter; the 5th signs out with the lockout notice.
  - A new MPIN equal to the old one is refused.
  - A fresh salt is used and the biometric opt-in is kept.
- **Delete account (Play policy), online only.** The steps:
  1. Google re-auth, so `user.delete()` has a recent login. Cancelling deletes nothing.
  2. A fresh `Source.server` read of every membership: the company's `ownerUids`, and for a sole owner the member count and pending invites.
  3. **One** WriteBatch, awaited until the server acks it (20 s, otherwise "needs a connection"). There is a single batch on purpose: the Sprint 7c batch-ordering lesson.
     - leave: delete the member doc and the membership index doc;
     - one of several owners: also `arrayRemove` from `ownerUids` (the Sprint 3 review note);
     - **sole owner and only member: close the company** (`ownerUids: []`, `closedAt`, `closedBy`, pending invites revoked);
     - stale index doc: delete it;
     - then `user_settings/{uid}` and `users/{uid}`.
  4. Cancel notifications, wipe this device's MPIN, schedule the Firestore cache clear, then delete the Auth user. The app ends on sign-in with "Your account was deleted…".

  A **sole owner with other members is blocked**: make one of them an owner, or remove them, in Members & invites first. That is the requirement's "transfer ownership".

  Ledger records are never touched. Transactions and contracts keep `recordedBy` (uid) and `recordedByName`, and a closed company's records stay in Firestore. There are no hard deletes of financial records.
- **Rules change (Task 15), REDEPLOY REQUIRED.**
  - `companies/{cid}` update gains a close branch. The caller must be the sole owner (`ownersBefore == [uid]`), may change only `ownerUids → []`, `closedAt == request.time` and `closedBy == uid`, and must delete their own member doc in the same batch (`!existsAfter`).
  - `members/{uid}` delete gains the matching sole-owner branch: self, `ownersAfter` empty and `closedBy == uid` after the batch.
  - Everything else is unchanged.
- **Sync card.** It shows "All changes synced" (sage), "Changes waiting to sync" (amber, while `waitForPendingWrites` is pending) or "Offline · changes will sync" (amber, from connectivity). Each state has an icon and a label, and "Last synced at" shows after a flush this session.

Known limitations:
- The rules cannot count members. "Sole owner with other members → blocked" is enforced by the client (fresh server read); the rules alone would let such an owner close the company. The other members would keep read and collect access to an owner-less company that nobody can manage again. The rules test documents this.
- Future-day nudges and digests assume no further payments. They are corrected the next time the app runs or syncs, but a payment recorded on another device while this phone's app is never opened does not reach it.
- If Firebase Auth refuses `user.delete()` after the data batch has landed (very unlikely right after a re-auth), the app signs out with "Contact support to finish".
- A blocked sole owner's company must be the **active** company for "Open Members & invites" to manage it (the screen says which company).
- `Source.server` reads are not exercised by fake_cloud_firestore (it ignores `GetOptions`).

**kani-orchestrator:role-ui-team — Task 16 Responsive pass:**

Files created/modified:
- `test/responsive/sprint8_responsive_test.dart` (33) goes through the real `HomeScreen` / router over the aggregates fixture (an overdue loan, a due-today row, a rolled-over loan), at 400, 1024 and 360 with 1.3× text:
  - shell tabs Dashboard, Calendar, Borrowers and Settings, asserting NavigationBar on compact and a labelled NavigationRail on expanded;
  - the Due Today deep link (asserts the dashboard scrolled);
  - collector Settings;
  - Overdue tracker, contract detail (overdue and rolled-over), Onboard an existing loan, and the Privacy page.

  Every scrollable is scrolled to its end, and any layout exception or overflow fails the test.
- Settings, Change MPIN and Delete account each have their own 400 / 1024 / 360@1.3× cases (above).

Key decisions:
- Earlier sprints already covered the screens at 360 / 400 / 1024 (Dashboard, Calendar, Borrowers 360/1200, Overdue, contract detail, onboarding at 360@1.3× and 1024). The new matrix adds a uniform pass through the real shell and navigation chrome.
- **No overflow was found**, so no layout fixes were needed. The only layout change is the Dashboard's switch from `ListView` to `SingleChildScrollView` + `Column` (for the deep-link anchor), which the existing dashboard tests and the matrix both cover.
- Settings uses `WindowSize.of` (breakpoint API), not MediaQuery maths. All rows are ≥ 56dp and the switch / chevron / time-chip targets are ≥ 48dp. Text wraps instead of truncating at 1.3×.

Known limitations:
- The widget tests cover layout at the three sizes, not real-device font or DPI quirks; see the device checks below.

**Verification:**
- `dart run build_runner build --delete-conflicting-outputs`: OK.
- `flutter analyze`: **clean**.
- `flutter test`: **1280/1280** (baseline 1184 + 96).
- `cd firebase && npm test` (run on its own, after the Flutter tests): **590/590** (baseline 572 + 18).
- `flutter build apk --debug --target-platform android-x64`: built.
- Nothing was committed, deployed or installed.
- **REDEPLOY REQUIRED:** `firebase deploy --only firestore:rules` (the Sprint 8 close-company branches). Until it is deployed, deleting the account of a **sole owner who is the only member** fails with "You don't have permission"; every other deletion case works on the current rules.

**Needs human verification on device:**
1. **Permission prompt (Android 13+).** After the first unlock with a company, the POST_NOTIFICATIONS dialog appears once. Deny it: the app keeps working, and Settings shows "Notifications are off · Allow". Allow it from there.
2. **Firing and timing.** Set the digest time 2–3 minutes ahead in Settings and leave the app. Then check:
   - the digest arrives (inexact: Android may delay it by several minutes, more in Doze);
   - with per-installment on, one reminder per open row;
   - with an overdue loan, the nudge.

   Check the text, the ₹ format and the company name. Record a payment and confirm that row's reminder is gone from the next plan.
3. **Deep links from a killed app.** Force-stop the app, tap a notification, unlock with the MPIN, and confirm it lands correctly:
   - digest → Dashboard scrolled to Due Today;
   - nudge → Overdue tracker;
   - reminder → Record Payment for that loan.

   Back returns to the dashboard. Repeat warm, and with the app auto-locked in the background.
4. **Reboot.** Pending reminders survive a device reboot, through the boot receiver.
5. **Company switch / sign-out.** Switching company re-plans for the new company only. Signing out clears all reminders.
6. **Delete account on production after the rules redeploy:**
   - (a) a collector;
   - (b) one of two owners;
   - (c) a sole owner who is the only member: the company closes and nobody can open it;
   - (d) a sole owner with a collector: blocked.

   Check that ledger records keep `recordedByName`.
7. **Change MPIN, biometric toggle and auto-lock** (Immediately / 5 min) on a real device.


**Module Lead — Sprint 8 Review (attempt 1):**
Date: 2026-11-27

- Re-ran: `flutter analyze` is clean and `flutter test` passes 1280/1280. `npm test` was left to the Tester; the rules were reviewed by reading.
- **Verified OK:**
  - the notification plan: IST timing, 14-day window, exclusions, 300 cap (nearest kept), copy, disjoint id ranges;
  - scheduler triggers, debounce and serialisation, unchanged plans not re-sent, cancel on uid null;
  - deep-link allow-list, hold, and cold start;
  - Change MPIN (shared lockout, fresh salt), the biometric toggle requiring auth, auto-lock in secure storage;
  - the delete-account per-role shape as one awaited batch;
  - the close / member-delete rules: sole owner only, `isSelf` only;
  - the manifest, with inexact alarms only;
  - tokens and tabular figures, and no mock copy.
- **F1 (HIGH, security):** `lock_controller.dart:43-64`. Backgrounding during the in-flight resume check is ignored and the timestamp is then cleared, so the next resume never locks. Fix: clear state at the start of `onResumed`, add a separate in-flight flag for deep links, and add a test.
- **F2 (HIGH):** delete account on a 20 s timeout throws `OfflineRequired` and clears the flag, but the batch is already queued and lands later while Auth stays signed in. Fix: treat a timeout as pending: keep the flag, finish clean-up on the ack, and refuse up front when offline.
- **F3 (MEDIUM, Play policy):** delete account can't be reached with no company (gate none). Fix: allow `/settings/delete-account` and Privacy when the gate is none, and link them from the onboarding screens.
- **F4 (MEDIUM):** on a company switch the old company's alarms persist until the new portfolio loads, and old tray notifications deep-link into the wrong company. Fix: `cancelAll` on a cid change, and optionally add `?c=` to payloads.
- **F5 (LOW):** the rules can't stop a sole owner closing a company that still has members. Optionally make closed companies inert in the rules.
- **F6 (LOW):** add the Record Payment sheet, Rollover, Members, Create contract and Terms to the responsive matrix, plus a deep-link-during-lock-check test.
- **N1–N3:** positional reminder ids; `ref.listen` in `App`; tabular figures for the version and tries-left text.
- **Verdict: CHANGES REQUESTED** (F1, F2, F3 required; F4 this sprint).

**Tester — Sprint 8 Results (attempt 1):**

New tests (test only):
- `test/domain/ledger/tester/s8_notification_plan_test.dart` (25 + 1 skip)
- `test/features/notifications/tester/s8_scheduler_test.dart` (13)
- `test/features/settings/tester/s8_settings_test.dart` (27 + 2 skip)
- `firebase/test/tester_s8.test.js` (22 + 2 skip)

Coverage:
- **Notification plan:** copy, time and window edges; exclusions; the cap; id stability; IST midnight edges.
- **Scheduler:** payment, cancel, company switch and sign-out triggers; no re-send of an unchanged plan.
- **Deep links:** the allow-list, hold-until-unlock, and cold start.
- **Settings:** Change MPIN lockout, biometric, auto-lock, time picker, permission banner, roles, sign-out.
- **Delete account:** per role, with the ledger left untouched.
- **Responsive.**
- **Rules:** close / member-delete abuse cases.

Full runs: `flutter analyze` is clean; `flutter test` gives 1345 passed + 3 skipped; `npm test` gives 612 passed + 2 skipped.

Bugs Found:
- **S8-B1 (low, = ML F4):** after a company switch, old tray notifications stay and deep-link into the new company, and ids are company-independent.
- **S8-B2 (medium):** offline, Delete account spins for about 38 s before the error. Cause: Riverpod's default retry on `accountExitPlanProvider`.
- **S8-B3 (medium):** the Members & invites tile overflows at 360 with 1.3× text (`member_tile.dart:45,53`).
- **S8-B4 (medium, rules):** a still-pending owner invite can be accepted on a closed company; the invite-accept branches lack a `closedAt` check.
- **S8-B5 (low, pre-existing):** a co-owner can drop another owner from `ownerUids` without that owner's member-doc change, and with the close branch can then close the company while others keep access.

Sprint Test Summary: 87 passed, 5 failed (skipped).

**Fixes for Module Lead + Tester findings (Sprint 8, attempt 2):**

- **F1 (HIGH, auto-lock):** `lock_controller.dart`.
  - `onResumed` clears the background timestamp **at the start** again, so a background event during the async check is recorded and judged on the next resume.
  - The new `LockCheckInFlight` counter marks "lock decision running". `readyDeepLink` waits for it as well as for the background timestamp.
  - Tests:
    - `session_controller_test.dart` "F1": resume, background again during the check, then resume after 2 min → **locked**;
    - `deep_link_test.dart` "F1": a tap while the check is in flight stays pending and opens when it ends.
- **F2 (HIGH, delete account timeout).** Before, a timeout cleared the flag while the queued batch could still land later. Now:
  - **Offline is refused up front**, before the Google prompt (`SyncSignals.online().first`).
  - `AccountRepository.commitExit`'s timeout throws `AckPendingFailure`, a new `OfflineRequiredFailure` subtype in `app_failure.dart` (so the Tester's S8-A6 still holds), carrying the still-running commit future.
  - `SettingsActions.deleteAccount` treats it as **pending**: `AccountDeletionInProgress` stays set (removed-member guard and scheduler stand down), and on the ack `_finishDeletion()` runs the clean-up and `completeAccountDeletion()`.
  - A later server rejection clears the flag and shows "Your account couldn't be deleted…".
  - The screen shows "Deletion will finish when you're back online…" (icon + text).
  - Tests: `delete_account_test.dart` "F2" (a delayed commit: pending, then deleted after the ack) and "F2 offline up front" (no re-auth).
- **S8-B2:** `accountExitPlanProvider` uses `@Riverpod(retry: noRetry)`, so the offline error shows at once. The Tester's **S8-A5b is un-skipped** and passes.
- **F3 (Play policy):**
  - `appRedirect` lets `/settings/delete-account` through when CompanyGate is **none**; `/legal/*` was already allowed in every stage.
  - The new `OnboardingAccountLinks` (Privacy · Terms · **Delete account**) sits at the end of the Register and Join screens.
  - The delete screen says "You're not a member of any company." when there is nothing to leave.
  - Test: "F3" deletes a company-less user from onboarding: Auth deleted, `users` and `user_settings` gone, back on sign-in.
- **F4 / S8-B1 (company isolation).**
  - The scheduler tracks the company of the current plan (`_plannedCid`). When the active company changes (or is lost), it calls `cancelAll()` at once, clearing **pending alarms and delivered tray notifications**. It does not wait for the debounce or the new company's figures, then plans the new company.
  - Payloads carry `c={cid}` (`AppRoutes.withCompany` / `companyOf` / `withoutCompany`). The allow-list accepts only `c` as an extra parameter.
  - `App` drops a link for another company and shows "That reminder is for another company. Switch company to see it." It does not auto-switch: that is safer, and an old tray notification is rare because switching clears the tray. A link for the active company opens with the tag stripped.
  - **Ids stay per plan (not company-aware)**; isolation relies on `cancelAll` on a switch plus the `c=` tag. The plan now carries `PlannedNotification.companyId`.
  - The Tester's **S8-P19 is rewritten** to assert this guarantee: every entry names its company, and A/B entries differ. The comment explains the choice; S8-P18 (same id scheme) still holds.
  - Tests: `company_switch_test.dart` (6) and `deep_link_test.dart` (foreign-company link dropped; active-company link opens).
- **S8-B3:** `member_tile.dart` now wraps name + "You" + role pill (`Wrap`, name up to 2 lines) and keeps the ⋮ menu on the row. The Tester's **S8-R1@360 is un-skipped** and passes.
- **S8-B4 (rules):** the owner-invite branch of `companies` update requires `closedAt == null`; the invite branch of `members` create requires `!closed(cid)`. The Tester's **T22 is un-skipped**; their T22-doc became "T22-after" (accept and ledger read both denied).
- **F5 (rules, closed companies inert):**
  - `member(cid)` and `memberAfter(cid)` now also require the company not to be closed (`get` / `getAfter` of the company doc, the same doc `owner()` already reads).
  - A remaining member of a closed company therefore can't read or write anything there.
  - Owners can no longer touch `closedAt` / `closedBy` through the normal edit branch.
  - Tests: `sprint8_account.test.js` (the collector of a closed TEAM is denied read, member-doc read, transaction create and profile edit; closed fields can't be set by an owner edit).
- **S8-B5 (rules):** owner edits of `companies/{cid}` now require `removedOwnerConsistent()`. At most one uid may leave `ownerUids` per write, and that member doc must be deleted or be a non-owner after the batch (`getAfter`).
  - The existing demote, remove-owner and leave-as-owner flows still pass; tests were added for demote, remove and "two at once denied".
  - The Tester's **T2 is un-skipped**. T2-doc became "T2-after": the strip is refused, so a co-owner can never close as "sole" owner.
- **Optional:**
  - **F6:** the responsive matrix adds Terms, the Record Payment sheet (overdue loan), Rollover, Create contract and Members & invites at 400 / 1024 / 360@1.3×, 15 more cases. No overflow.
  - **N2:** `App` now `ref.listen`s the scheduler and the notification bootstrap instead of watching them, so a new plan no longer rebuilds the app.
  - **N3:** tabular figures for the "Version …" line, the members/invites count line and `InlineError` (the "N tries left" text).
- **Verification:**
  - build_runner OK; `flutter analyze` clean.
  - `flutter test`: **1374 passed, 0 skipped** (baseline 1345 + 3 skipped).
  - `notification_plan.dart` keeps 100% line coverage (94/94).
  - `cd firebase && npm test` (run alone, afterwards): **619 passed, 0 skipped** (baseline 612 + 2 skipped).
  - `flutter build apk --debug --target-platform android-x64`: built.
  - Nothing was committed, deployed or installed.
- **REDEPLOY REQUIRED** (`firebase deploy --only firestore:rules`). It covers attempt 1's close-company branches plus attempt 2's B4, F5 and B5 rules.
  - Until it is deployed, a sole owner who is the only member can't delete their account.
  - After it is deployed, a closed company is unreadable to everyone.
  - Smoke-test on production after the deploy: a demote, a remove-owner, and a normal payment and onboarding as owner and collector. `member()` now does one extra `get` of the company doc, the same doc `owner()` reads.
- **Extra device checks (beyond attempt 1's list):**
  - Switch company with a reminder in the tray: the tray clears.
  - Tap an old reminder of another company, if one survives: the notice shows and nothing opens.
  - Turn on airplane mode mid-deletion: the pending message shows; reconnect and the account finishes deleting.
  - With no company, delete the account from the Register screen.


**Orchestrator re-run (attempt 2):** `flutter analyze` is clean, `flutter test` passes 1374/1374 and `npm test` passes 619/619, with 0 skipped.

**Rules deployed 2026-11-28** to `microfinance-loan-mgr`: close-company branches, closed companies made inert, invite-accept refused on closed companies, and `ownerUids` ⇔ member-doc integrity.

**Human verification + live checks (2026-11-28): PASSED.** The user confirmed ("it worked").
- **Live smoke test:** Settings loads under the new `member()` rule ("All changes synced"). A ₹300 payment and a small onboarding (#13, 26 payments) both landed with 0 rejections.
- **Android 13 permission prompt:** shown and allowed.
- **Digest:** set to 08:33, fired at 08:34 (inexact) with "4 collections due today · ₹1,601". The overdue nudge read "5 overdue · ₹3,600 · highest 3 days"; both match the data.
- **Deep link:** the app was killed, then the overdue nudge was tapped. It opened on the MPIN screen, then landed on the Overdue tracker (2 loans, ₹3,600).
- **Reboot persistence:** 26 alarms (13 digests + 13 nudges) were restored by the boot receiver without the app being opened.
- **User-verified:** Change MPIN, and the auto-lock fix (F1).
- **Deferred by the user:** Delete account. It will be the last test, run on the tablet emulator with a spare account.
- **Carried to Sprint 9:** the notification small icon still shows the Flutter logo, to be replaced along with the launcher icon.

### Sprint 9
**Sprint Goal:** A signed release `.aab` builds with the launcher icon and splash, Google sign-in works in the release build, and the Play publishing checklist is ready for internal-testing upload.

**kani-orchestrator:role-ui-team — Task 17 Release & Play readiness:**

Files created/modified:
- `tool/generate_brand_assets.dart` (new) renders the brand-mark PNGs from the exact `BrandMark` / `_LedgerGlyphPainter` geometry (navy tile, three white bars, sage dot), 4× supersampled. Output goes to `assets/launcher/`, which is not a Flutter asset folder, so it isn't bundled:
  - `icon.png`;
  - `icon_foreground.png` / `icon_monochrome.png`;
  - `splash_logo.png`: 96dp tile at 4×;
  - `splash_android12.png`: 288dp canvas.
- `pubspec.yaml`:
  - `flutter_launcher_icons` config: legacy icon, adaptive (background `#1E3A5F` + glyph foreground), Android 13 themed monochrome;
  - `flutter_native_splash` config: `#F8F9FA` + tile, with an `android_12` block;
  - `image` dev dependency (for the generator);
  - **`flutter_native_splash` moved from dev_dependencies to dependencies**. The first release build failed: as a dev-dependency plugin it is dropped from release builds, but `GeneratedPluginRegistrant` still references it.
- `android/app/src/main/res/`, generated by the two tools:
  - `mipmap-*/ic_launcher.png`, `mipmap-anydpi-v26/ic_launcher.xml`, `values/colors.xml`;
  - `drawable-*/ic_launcher_foreground|monochrome.png`, `drawable*/splash.png|background.png|android12splash.png`, `drawable(-v21)/launch_background.xml`;
  - `values(-night)(-v31)/styles.xml`. **Hand-fixed:** the generator set the v31 `LaunchTheme`/`NormalTheme` parents to `@android:style/Theme.Light|Black.NoTitleBar`; they're set back to AppCompat (local_auth needs an AppCompat theme).
- `lib/features/notifications/data/local_notification_gateway.dart`:
  - `NotificationChannels.smallIcon = 'ic_stat_ledger'` (public), used by all three channels **and** `AndroidInitializationSettings`;
  - the channels add `color: AppColors.primary` (navy accent in the shade).
- `test/features/notifications/notification_icon_test.dart` (new, 2):
  - every kind uses `ic_stat_ledger` + navy;
  - the drawable is a pure-white vector;
  - `raw/keep.xml` keeps it.
- `android/app/build.gradle.kts`:
  - reads `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`; a missing key fails with a named error) into a `release` signingConfig;
  - **if the file is absent: debug-signed release + a Gradle `WARNING`** saying it can't be uploaded to Play;
  - `compileSdk`/`targetSdk = maxOf(flutter default, 36)`;
  - versionCode/versionName from pubspec;
  - `isMinifyEnabled` + `isShrinkResources` + `proguard-android-optimize.txt` + `proguard-rules.pro`.
- `android/app/proguard-rules.pro` (new), conservative whole-package keeps:
  - flutter_local_notifications + Gson (`Signature`, `TypeToken`, adapters, `@SerializedName`);
  - flutter_secure_storage + Tink (with `dontwarn` for errorprone/javax annotations);
  - local_auth + androidx.biometric;
  - `dontwarn` Play Core.

  Firebase, Google Sign-In and the install referrer ship their own consumer rules.
- `android/key.properties.example` (new, to be committed, placeholders only; not gitignored, checked with `git check-ignore`).
- `android/app/src/main/AndroidManifest.xml`: explicit `INTERNET`, `usesCleartextTraffic="false"`, `allowBackup="false"`.
- `docs/play-publishing-checklist.md` (new) covers:
  - the keystore (`keytool` command, `key.properties`, backup);
  - build and verify;
  - Play Console account;
  - the store listing (bookkeeping positioning, no loan wording);
  - privacy/terms/deletion pages (Firebase Hosting proposal, not deployed);
  - Play App Signing;
  - Firebase SHA steps;
  - App content (ads, app access with a reviewer account, IARC, 18+, financial-features declaration, AD_ID);
  - Data Safety answers;
  - internal-testing steps and a smoke list;
  - the per-release routine.

Key decisions:
- **Notification icon root cause.** The plugin was already initialised with `ic_stat_ledger` (Sprint 8). What showed as the "Flutter logo" was most likely the **launcher icon**, which was still Flutter's default. The system uses it in the notification header, the permission dialog and app info. The new launcher icon fixes that. In addition, the small icon is now one shared constant and is tinted navy. It still needs a device re-check.
- **Target SDK 36.** Flutter 3.41.9 already defaults to compileSdk/targetSdk 36 (minSdk 24). Play requires API 35 since Aug 2025, and API 36 for new apps and updates from Aug 31 2026. The `maxOf(…, 36)` floor stops a downgrade.
- **Adaptive foreground.** `flutter_launcher_icons` wraps the foreground in a 16% inset, so the glyph is drawn at 0.96 of the canvas. The furthest point, the sage dot, lands at ~0.29 of 108dp from the centre, inside the 66dp safe zone. The tile is not drawn because the navy comes from `adaptive_icon_background`.
- **Splash continuity.** The pre-12 splash shows the same 96dp tile, radius 24, on `AppColors.background` as the in-app `SplashScreen`. On Android 12+, the tile sits inside the 192dp circle mask.
- **The Theme gallery was already `kDebugMode`-gated** (route + app-bar action), so no change was needed.
- **Auto-backup is off.** flutter_secure_storage data is keystore-bound and breaks on restore to another device; the ledger re-syncs from Firestore anyway.

Known limitations:
- R8 wasn't exercised on a device; the keep rules are deliberately broad. On the first install of a release build, check scheduled reminders (fire + reboot), MPIN/biometric unlock and Google sign-in. `mapping.txt` shows `com.dexterous…models.*` kept unobfuscated.
- `flutter build appbundle` exits 1 with "Release app bundle failed to strip debug symbols", **but the `.aab` is written and correct**. Native libs are stripped, and `.so.sym` files are in `BUNDLE-METADATA/…/debugsymbols`. Flutter's post-build check needs the **Android SDK Command-line Tools** (`apkanalyzer`), which aren't installed (`Sdk/cmdline-tools` is missing). To clear it, install them: Android Studio → SDK Manager → SDK Tools → "Android SDK Command-line Tools (latest)".
- The in-app Privacy text has no developer contact email or effective date. The public web version must add them (checklist §5).
- Re-running `flutter_native_splash:create` resets the v31 style parents to non-AppCompat. Re-apply the fix if regenerated.

**Verification:**
- build_runner: not needed (no generated sources changed).
- `flutter analyze`: **clean**.
- `flutter test`: **1376/1376** (baseline 1374 + 2).
- `flutter build appbundle --release`: `build/app/outputs/bundle/release/app-release.aab` (53 MB). **Debug-signed** (`CN=Android Debug`, no `key.properties`), R8 applied (`mapping.txt`), with the strip-check exit noted above.
- Merged release manifest: targetSdk 36, minSdk 24, versionCode 1 / versionName 1.0.0, `usesCleartextTraffic=false`, `allowBackup=false`, **no `AD_ID`** permission.
- `flutter build apk --release --target-platform android-x64`: **built** (25.5 MB, debug-signed). `aapt2 dump` confirms `drawable/ic_stat_ledger`, the adaptive and monochrome icon, and `android12splash` survived resource shrinking, and the v31 LaunchTheme parent is AppCompat.
- Nothing was committed, deployed or installed. No keystore was created.

**Needs the user:**
1. **Upload keystore.** Create it with the `keytool` command in checklist §1 (outside the repo), fill `android/key.properties`, back it up, and rebuild. The log must not show the debug-key warning.
2. **Firebase SHA.** Add the upload-key SHA-1/SHA-256 now, and the Play **app-signing** SHA-1/SHA-256 after the first upload. Then refresh `google-services.json`. Otherwise Google sign-in fails in release (`DEVELOPER_ERROR` 10).
3. **Privacy policy + account-deletion URLs.** Host the pages (proposal: `microfinance-loan-mgr.web.app/privacy`, `/terms`, `/delete-account`) with a contact email.
4. **Play Console account** ($25, identity verification), app creation, the store listing graphics, a reviewer test account + demo company + MPIN, then the internal-testing upload (§9).
5. Optional: install the Android SDK Command-line Tools to silence the strip-symbols check.

**Needs human verification on device** (release APK/AAB):
- the launcher icon (round, squircle and Android 13 themed);
- the splash on Android 12+ and on older versions;
- the reminder icon is the ledger glyph, both in the status bar and in the shade;
- Google sign-in (after SHA);
- scheduled reminders after a reboot;
- MPIN and fingerprint unlock;
- the deferred Delete-account test.


**Signing (2026-11-29):**
- The user generated the upload keystore at `%USERPROFILE%\keys\nordic-ledger-upload.jks`, alias `upload`. It is outside the repo.
- The orchestrator wrote the gitignored `android/key.properties` with placeholders, and the user typed the password.
- Gradle `signingReport` confirms the release config. Upload key fingerprints:
  - SHA-1 `7C:B4:A7:7A:45:F8:5C:A1:70:D6:04:A6:B8:18:45:F6:62:02:FA:86`;
  - SHA-256 `4C:89:…:2C:DD:71:60`.
- Both fingerprints were added to the Firebase Android app `com.nordicledger.app`, which now has 4 SHAs, and `google-services.json` was refreshed (it now has a release OAuth client).
- `app-release.aab` (53 MB) and `app-release.apk` (x64) are signed by the upload key; verified with keytool and apksigner.
- `flutter build appbundle` still exits 1 on "failed to strip debug symbols", because the Android SDK Command-line Tools are not installed; the AAB itself is valid.
- Pending:
  - the release-build device check;
  - public privacy, terms and delete-account pages (contact email needed);
  - a Play Console account;
  - the Play app-signing key SHA after the first upload;
  - the deferred Delete-account test on the tablet.

**kani-orchestrator:role-ui-team, Task 17b Cancel loan (entered by mistake), 2026-11-29:**

Files created or modified:
- `lib/domain/models/contract.dart` (+ regenerated `.freezed` / `.g`): `cancelledBy`, `cancelledByName`, `cancelledReason`.
- `lib/features/payments/data/payment_repository.dart`:
  - `CancelLoanCommand`, `cancelLoanPaymentsMessage`, `entriesBlockingCancelLoan`, `cancelLoanBlocker`;
  - `cancelLoan`: one batch, with a chunked fallback that keeps the status in batch 1;
  - the 7c `cancelOnboardedLoan` also stamps the three cancel fields.
- `lib/features/payments/application/payment_providers.dart`: `PaymentActions.cancelLoan`.
- `lib/features/payments/presentation/widgets/cancel_loan_dialog.dart` (new): the "Cancel Loan #NN?" dialog with a required reason. A blocked loan shows the blocker message and an OK button.
- `lib/features/contracts/presentation/screens/contract_detail_screen.dart`:
  - the owner "Cancel loan" menu item on standard loans;
  - the cancelled banner shows "cancelled by {name}: {reason}".
- `lib/features/contracts/data/ledger_snapshot_repository.dart`: `borrowerHistoryStatuses`, which adds cancelled to the borrower query only.
- `lib/domain/ledger/borrower_summary.dart`: `BorrowerSummary.cancelled`.
- `lib/features/borrowers/presentation/widgets/borrower_profile_view.dart`: the `ProfileTab.cancelled` "Cancelled (N)" tab, shown only when N > 0.
- `lib/features/borrowers/presentation/widgets/closed_contract_card.dart`: a cancelled variant (pill "Cancelled" + block icon, sanctioned, reason; key `cancelled_card_<id>`).
- `lib/core/widgets/segmented_toggle.dart`: `scrollable` mode (label-proportional fill, else horizontal scroll).
- `lib/core/theme/app_theme.dart`: the `AppInsets.segmentDense` token.
- `firebase/firestore.rules`: `cancelRulesOk()` on the owner contract update, and the collector branch denied on cancelled loans.
- Tests:
  - `firebase/test/cancel_loan.test.js` (new, 20 cases);
  - `firebase/test/tester_s7b.test.js` and `test/features/contracts/tester/s7b_onboard_repository_test.dart`: the mirrored contract key sets now include the three cancel fields;
  - `test/features/payments/cancel_loan_test.dart` (11 repository / domain cases);
  - `test/features/payments/cancel_loan_exclusion_test.dart` (KPIs, today, calendar, overdue, reminders, borrower list, profile);
  - `test/features/contracts/cancel_loan_screen_test.dart` (9 widget cases at 400, 1024, and 360 at 1.3×);
  - `test/features/borrowers/cancelled_tab_test.dart` (4 widget cases at 400, 1024, and 360 at 1.3×).

Key decisions:
- **Two menu items, never both:** "Cancel loan" on standard loans, "Cancel onboarded loan" on onboarded ones. The flows differ: 7c needs sequenced reversal batches and handles the sync list. A blocked standard loan still shows the item, so the dialog can say why.
- **No disbursement reversal.** It is not cash in any metric, and cancelled loans are already out of net disbursed and history. This matches the 7c cancel.
- **One batch.** A max daily loan (368 ops) fits; this is tested. The over-limit fallback only spills the independent `contractActive` flips, so it does not depend on production batch order.
- **Server-side guard.** The rule requires zero `totalPaidPaise` / `totalWaivedPaise`. This is a cheap proxy for "every payment reversed". The per-transaction check stays client-enforced, like the other aggregates.
- **Cancelled is terminal in the rules.** No payment, waiver or un-cancel is allowed afterwards. Rules for a collector who records a payment offline on a loan that is cancelled meanwhile:
  - if the payment reaches the server first, the owner's cancel is denied;
  - otherwise, the payment is denied.

Verification:
- `flutter analyze`: clean.
- `flutter test`: **1402 passed** (baseline 1376, +26).
- `cd firebase && npm test`, run on its own: **639 passed** (baseline 619, +20). The 7c cancel suites stay green.
- `flutter build apk --release --target-platform android-x64`: built and release-signed, 25.5 MB.

Known limitations:
- Test fonts are wider than Inter, so the widget tests cannot prove that the four profile tabs fit at 400 dp without scrolling. By estimate they do with the dense padding, and they scroll at 360 / 1.3×. This needs a device check.
- **Rules not deployed.** Run `firebase deploy --only firestore:rules` before this build is used against production. Until then, production will accept un-cancels and payments on cancelled loans, which the client already refuses.
- Needs human verification on device:
  - cancel a fresh loan online and offline;
  - check that the Cancelled tab, the dashboard and the reminders update;
  - check the blocked message on a loan with a payment.

**kani-orchestrator:role-ui-team, Task 17b attempt 2 (Module Lead and Tester findings), 2026-11-29:**

1. **Reason length (ML F1 / Tester Bug 1).** Rules count `size()` in code points, but Flutter's `maxLength` counts graphemes.
   - New `lib/core/widgets/code_point_limit_formatter.dart` (`CodePointLimitFormatter`). It caps input by runes and never splits a surrogate pair.
   - `maxCancelReasonCodePoints = 200` and `cancelReasonTooLongMessage` ("Keep the reason to 200 characters.") are new in `payment_repository.dart`.
   - `cancelLoan` and the 7c `cancelOnboardedLoan` both reject a trimmed reason with more than 200 runes, before any write.
   - Both cancel dialogs use the formatter in place of `maxLength`, and keep confirm disabled while the reason is over the limit.
   - Reversal reasons and waiver notes have no server `size()` cap, so they have no mismatch. The other capped fields, company name ≤ 80 and `previousRef` ≤ 40, are validated with UTF-16 `length`. That is stricter than code points, so nothing gets queued and then denied.
2. **Dialog width (Tester Bug 2).**
   - `AppTheme.light.dialogTheme.constraints` is now `minWidth: AppSizes.dialogMinWidth` (new token, 280) and `maxWidth: AppSizes.dialogMaxWidth` (560).
   - This applies to every `AlertDialog` / `Dialog`: cancel, cancel onboarded, reverse payment, reverse opening balance, sign-out and delete confirmations.
3. **Ledger tab (ML F2).** `summarizeBorrower` drops transactions of cancelled contracts.
   - They no longer appear in the borrower Ledger tab or in recent receipts.
   - Collected is unchanged, because a cancelled loan's cash nets to 0.
   - They stay on the loan's own detail page.
4. **Rules hardening.** The standard branch of `cancelRulesOk` now also requires the BEFORE state to have `totalPaidPaise == 0` and `totalWaivedPaise == 0`.
   - The onboarded (7c) branch and finish-cancelling are unchanged.
   - An identical replay of a cancel batch takes the terminal-cancelled path and stays allowed (J1c).
   - The Tester's J-obs test now asserts DENIED, plus a waiver variant.

Tests:
- Un-skipped the Tester's 2i, Bug T17b-1 (Tamil) and Bug T17b-2 (560 width).
- Added:
  - a repository case: 202-code-point Tamil and 201 × "x" rejected in both flows; 200 code points accepted;
  - `test/core/widgets/code_point_limit_and_dialog_width_test.dart`: formatter cases, and a themed AlertDialog ≤ 560 wide at 400 and 1024;
  - Ledger-tab exclusion in `cancelled_tab_test.dart` and `cancel_loan_exclusion_test.dart`;
  - three rules cases in `cancel_loan.test.js`: zeroing the totals in the cancel batch is denied, a replay is allowed, and 101 × "கி" is denied while 100 is allowed.

Verification:
- `flutter analyze`: clean.
- `flutter test`: **1432 passed, 0 skipped** (baseline 1423 + 3 skipped).
- `cd firebase && npm test`, run on its own: **674 passed** (baseline 670).
- `flutter build apk --release --target-platform android-x64`: built and release-signed, 25.5 MB.
- The rules still need `firebase deploy --only firestore:rules` (a human step).


**Backups (2026-11-30, user decision: option A):**
- Daily Firestore backups with 14-week retention (schedule `d38a2e94…`).
- Point-in-time recovery enabled (7 days).
- Delete protection enabled.
- The project was already on Blaze.
- Restore steps are in `docs/play-publishing-checklist.md`.

**E2E bug fix: dead company listener / duplicate loan numbers (2026-11-30)**

Symptom (production, release build, tablet):
- Right after "Create company & continue", the company doc listener, the ledger listeners, the history listeners and the onboarding-queue listener were all PERMISSION_DENIED. They had been attached before the register batch reached the server, and since Sprint 8 `member()` also needs the company doc.
- The keepAlive `activeCompanyProvider` never re-attached. `watchCompany` had turned the denial into a `null` emission, and the SDK then closed the stream.
- `nextLoanNo` stayed at the cached 0, so a new loan and an onboarded loan were both "Loan #01".

Fix:
- (a) Gate. New `watchCompanyScoped(ref, …)` in `company_providers.dart` is now the only way company-scoped listeners attach:
  - no company: it emits the "none" value;
  - company in `PendingRegistrations` (the Sprint 5 set, held until the register batch is acked or the offline grace ends): it attaches nothing and stays loading;
  - otherwise: it attaches, wrapped as in (b).
  - It is used by `activeCompany`, the three active ledger listeners, the three history listeners, `borrowers` / `borrower`, the borrower-history pair, the per-contract doc / installments / transactions / sync-state listeners, `onboardingQueue`, `pendingOnboardingQueues`, `companyMembers` and `pendingInvites`.
- (b) Resilience. New `lib/core/sync/resilient_stream.dart` (`resilientStream`):
  - On a listener error it cancels and re-attaches after `listenerRetryBackoffProvider` (default: the member backoff, 1/2/4/8/16/30 s). The last good value stays and the error is not forwarded.
  - Bounded: after 12 consecutive failures it forwards the error and closes. The counter resets only when a listener stayed up for at least 1 min, so "cache value, then denial" cannot loop at 1 s.
  - A genuine removal is still decided only by the removed-member monitor and `CompanyAccessGuard`. Switching away cancels the listener.
  - `CompanyRepository.watchCompany` no longer maps permission-denied to `null`. `_permissionDeniedAsNull` was removed.
- (c) Defensive numbering. New `lib/features/contracts/application/loan_number.dart`:
  - `resolveCachedNextLoanNo(ref, cid)` is used by `ContractActions.create`, `ContractActions.onboard` and `RolloverActions.rollover`.
  - It takes the company doc only when it is a live value for this cid (not loading or carried over from another company, not an error).
  - It waits up to 5 s for the company doc and the active and history contract listeners when they are not loaded yet.
  - It returns `max(company.nextLoanNo, max cached loanNo)`. Pending local creates count, so a stale or unknown counter can never reissue a used number.
  - `nextLoanNoPreviewBaseProvider` feeds the onboarding preview number. The create and rollover screens watch it to keep those inputs warm for the submit.
  - The counter stays `increment(1)` only. No rules change.

Files:
- New: `lib/core/sync/resilient_stream.dart`, `lib/features/contracts/application/loan_number.dart` (+ `.g.dart`), `test/features/company/company_listener_gate_test.dart`.
- Modified:
  - `lib/features/company/application/company_providers.dart`, `members_providers.dart`;
  - `lib/features/onboarding/data/company_repository.dart`;
  - `lib/features/contracts/application/ledger_providers.dart`, `contract_providers.dart`, `onboarding_resumer.dart`;
  - `lib/features/dashboard/application/portfolio_providers.dart`;
  - `lib/features/borrowers/application/borrower_providers.dart`;
  - `lib/features/rollover/application/rollover_providers.dart`;
  - `lib/features/contracts/presentation/screens/create_contract_screen.dart`, `onboard_contract_screen.dart`;
  - `lib/features/rollover/presentation/screens/rollover_screen.dart`;
  - the regenerated `.g.dart` files.

Tests (9 new, in `company_listener_gate_test.dart`):
- `resilientStream`: it re-attaches without forwarding the error, it gives up after `maxAttempts`, and a cache value followed by a denial does not reset the backoff.
- No company-scoped listener (company doc, active contracts / installments / transactions, history, onboarding queues) is attached while the register is pending. All of them attach after the ack.
- `activeCompany` recovers after a simulated PERMISSION_DENIED and the SDK closing the stream.
- Register, then immediately a new loan and an onboarded loan, gives #01 and #02.
- With the company listener stuck at the cached `nextLoanNo` 0, three loans are still numbered #01, #02 and #03.
- Two cases cover `nextLoanNoBaseOf` and `knownCompany`.

Verification:
- `flutter analyze`: clean.
- `flutter test`: **1441 passed** (baseline 1432).
- Rules were not touched, so `npm test` was not re-run (baseline 674).
- `flutter build apk --release --target-platform android-x64`: built, 25.5 MB.
- Nothing committed, deployed or installed.

Known limitations:
- A company already damaged by this bug keeps its duplicate #01 loans and a counter that lags. New loans are numbered past the highest cached number, but the existing duplicates are not renumbered (display only).
- Re-test on device: register, then immediately create and onboard a loan.

### Sprint 9b
**Sprint Goal:** Deploy the rules and indexes first. Then, on a device and with no new UI, every action writes exactly one correct `activity` doc, visible in the Firebase console. The actions are create, onboard, pay (including a closing payment), reverse, waive, reschedule, roll over, cancel, borrower add/edit (before → after), invite send/revoke, accept, role change and remove. The Task 31 company-rename write path has no UI until 9c, so it is verified by the Dart and emulator tests only. An offline payment syncs together with its activity doc. The emulator rules tests show that a collector can create but not read activity, and that the docs are immutable.

**Module Lead: Sprint 9b kickoff (2026-11-30):**
- Scope: Tasks 23, 24 and 25, plus Task 31's write path and rules. Task 31's UI is in 9c.
- **Wave 1:** Task 23, the activity domain, builder and writer. The field names are fixed by Section 2 §1.
- **Wave 2:** Task 24 (rules, indexes and rules tests), Task 25 (the write path in every flow) and the Task 31 write path. All three depend only on the Task 23 names.
- Executed inline by one implementer, loading `kani-orchestrator:role-ui-team`. The Task 24 owner role, `role-database-admin`, is covered within it.
- Guardrails:
  - TDD for the writer and the rules tests;
  - one activity doc per user action, in the batch or transaction that carries the action's commit point;
  - resume, flip and `finishing` chunks write none;
  - every batch stays ≤ 450 ops;
  - keep the uncommitted dead-company-listener fix;
  - no commit, deploy, install or emulator use.

**UI Team: Tasks 23, 24, 25 and the Task 31 write path (2026-11-30 → 12-01):**

Files created:
- `lib/domain/models/activity_event.dart` (+ `.freezed` / `.g`):
  - `ActivityEvent`, `ActivityChange`, `ActivityActor`;
  - the enums `ActivityType` (21 types, with `primaryCategory` and `anyMember`), `ActivityCategory` and `ActivitySubjectKind`.
- `lib/domain/activity/activity_builder.dart`:
  - one pure factory per type, plus `companyRenamed`, which maps to `companySettingsChanged`;
  - `borrowerDiff` / `activityChange`: null equals blank, values trimmed;
  - `clipText`, which counts code points, matching the rules' `size()`. Caps: 80 for labels and names, 120 for change values, 200 for reasons, 12 changes;
  - `activitySummary` for 9c.
- `lib/core/firebase/activity_writer.dart`: `addTo` / `addToTx` / `asOp`. It is the only serialiser: `recordedAt` is `serverTimestamp()`, `occurredAt` is a `Timestamp`, and null fields are dropped, including inside `changes`.
- `firebase/test/sprint9b_activity.test.js`: 45 rules tests.
- `test/helpers/activity_recording.dart`: `PathRecordingFirestore` records each batch's paths.
- New Dart tests:
  - `test/domain/activity/activity_builder_test.dart` (100% line coverage of the builder and model);
  - `test/core/firebase/activity_writer_test.dart`;
  - `test/features/activity/activity_ledger_write_paths_test.dart` (12);
  - `test/features/activity/activity_team_write_paths_test.dart` (13).

Files modified:
- `lib/core/firebase/firestore_paths.dart`: `activity` / `activityDoc`.
- `lib/core/firebase/converters.dart`:
  - `ModelCodecs.activity` and `TypedRefs.activity`;
  - `_readValue` now converts Timestamps inside nested maps and lists too (for `lastSeenActivityAt`).
- `lib/domain/models/user_settings.dart`: `lastSeenActivityAt: Map<cid, DateTime?>`.
- `lib/features/onboarding/data/user_settings_repository.dart`: `markActivitySeen(uid, cid)`, a nested-map merge with `serverTimestamp`.
- `lib/features/contracts/data/contract_repository.dart`:
  - `LedgerActor.role` (default owner) and `.activity`;
  - create: `loanCreated`, 370 ops for a 366-row loan;
  - onboard: batch 1 is laid out under `batchLimit − 1`, and `loanOnboarded` is added to it (450 at the cap). The resumer is unchanged and writes none;
  - reschedule: `installmentRescheduled` (4 ops).
- `lib/features/payments/data/payment_repository.dart`:
  - `paymentRecorded` (`closesLoan` adds the `loans` category), `onboardingRepaired`, `waiverRecorded` and `paymentReversed` are all `primary` ops;
  - `openingBalanceReversed` is a `fixed` op, so batch 1's item room shrinks by one;
  - `cancelLoan` puts the entry next to the status;
  - `cancelOnboardedLoan` puts the entry directly after the status op in the tail, and writes none when `finishing`.
- `lib/features/rollover/data/rollover_repository.dart`: `loanRolledOver` as a `primary` op (372 max).
- `lib/features/borrowers/data/borrower_repository.dart`:
  - add, edit and archive are now 2-op `WriteBatch`es;
  - `createBorrower(actor:)` replaces `createdBy`;
  - `updateBorrower(before:, actor:)` writes **nothing** when the diff is empty;
  - `archiveBorrower(cid, Borrower, actor:)`.
- `lib/features/company/data/members_repository.dart`: `changeRole` / `removeMember(…, actor:)` with `memberRoleChanged` (4 ops) / `memberRemoved`.
- `lib/features/onboarding/data/invite_repository.dart`:
  - create is a batch with `inviteSent`;
  - resend writes ONE `inviteSent{resend: true}`, and its internal revoke writes none;
  - `revokeInvite(Invite, actor:)` writes `inviteRevoked`;
  - accept writes `memberJoined` via `addToTx` inside the transaction.
- `lib/features/onboarding/data/company_repository.dart`:
  - register adds `companyCreated` (5 ops);
  - **new `renameCompany(cid, before, name, actor)`** (Task 31): company `name` / `nameLower`, plus the editor's own membership `companyName`, plus `companySettingsChanged` with before → after (3 ops). An unchanged trimmed name writes nothing; the name is validated at 2–80.
  - The uncommitted dead-listener fix in this file is kept.
- `lib/features/settings/data/account_repository.dart`: `commitExit(…, actorName:, deviceId:)` writes one `memberLeft` per `leave` (collector) / `leaveOwner` (owner) company, and none for `close` or `stale`.
- Providers:
  - `readLedgerActor` stamps `role` from `currentRoleProvider`, and there is a new `readActivityActor`;
  - borrower, members, company and settings actions pass the actor or device id;
  - `members_screen` / `borrower_form` / `borrower_profile_view` pass the `Invite` / `Borrower`.
- `firebase/firestore.rules`: `match /activity/{activityId}`, as in §3, plus a `companySettingsChanged` branch:
  - owner only;
  - `changes` of size 1 or more;
  - `getAfter(company) != get(company)`.
- `firebase/firestore.indexes.json`: the 3 activity composite indexes (§4).
- Tests updated for the new signatures and for +1 op:
  - cancel batches: 6 / 369 / [3, 3];
  - onboarding layout under 449: [79, 100, 100, 21];
  - `borrowerOverrides` now overrides `deviceIdProvider` and `ledgerActorNameProvider`.

Key decisions:
- The actor comes in through explicit parameters, not hidden provider reads in repositories.
  - Ledger commands already carry `LedgerActor`, which gained a `role`.
  - Flows that already know the uid (register, accept, create/resend invite, exit) take an optional `deviceId` / `actorName`.
- Owner-only ledger flows stamp `actorRole: owner` (`_owner`). The rules gate the type, and `actorRole` is informational.
- `companySettingsChanged` requires the company doc to change in the same batch, so the type can't be spoofed as a free-standing entry.
- Rollover's headline `amountPaise` is the **net cash** handed over. Settled and net cash are both in `meta`.
- Onboarding uses `limit: batchLimit − 1` for all of batch 1's planning (`firstBatch` computes the queue with the same limit), so the queue entries and the batch-1 increment stay consistent.

Known limitations:
- Invite create/accept/resend from older callers default `deviceId` to `''`. The app passes the real one.
- `renameCompany` has no provider or UI yet; that is Sprint 9c, Task 31 UI.
- Other members' `memberships/{cid}.companyName` copies are not refreshed (by design: an owner can't batch-update every member's index cheaply). The company switcher on other devices shows the old name until 9c reads the company doc. See the review below.

**Module Lead: Sprint 9b Review (attempt 1):**
Date: 2026-12-01

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- **Alignment:**
  - All 21 `ActivityType`s exist, with the §1 field set, categories and caps.
  - The writer exposes `addTo` / `addToTx` / `asOp`.
  - The rules match §3, plus the approved Task 31 branch.
  - The indexes match §4.
- **Every §2 flow writes exactly one entry in the batch with the commit point.** `activity_*_write_paths_test.dart` proves it per flow (25 tests): the activity doc's batch also writes the contract, status, transaction or member doc. Specifically:
  - the resumer and `finishing` write none;
  - the cancel-onboarded entry sits directly after the status op;
  - the max sizes are 370 for create, 450 for onboarding batch 1, 369 for cancel and 372 for rollover, all ≤ 450.
- **Batch ordering (memory):**
  - The activity rules read only `members/{uid}` and `companies/{cid}`.
  - `getAfter` / `existsAfter` are used only on the register, accept, exit and rename branches, each in its own batch.
  - No entry depends on an earlier batch.
- **Atomicity:** a denied activity doc rejects its whole batch. A rules test shows a collector payment batch with an owner-only entry leaves no payment behind. That is intended ("never one without the other"), and it is why **the rules must be deployed before the 9b APK is installed**.
- **Validation:**
  - Labels, values and reasons are clipped by code points (matching rules `size()`).
  - The rename is validated at 2–80 in the client and the rules (`validCompany`).
  - The reasons are already validated by each flow.
- **Error handling:** the `awaitServerAck` / `mapFirebaseException` paths are unchanged. The converted single writes (borrowers, invite revoke) keep their queued-offline semantics.
- **Carry-forward to Sprint 9c, not a 9b defect:**
  - After a rename, other members' `users/{uid}/memberships/{cid}.companyName` keeps the old name, so the company switcher on their devices lists it. The headers read `companies/{cid}` and show the new name.
  - 9c Task 31 UI should make the switcher prefer the company doc's name.
- **Minor, accepted:** a borrower edit diffs against the form's loaded copy, so the before values are "what this owner saw".

No critical issues. No re-dispatch needed.

**Tester: Sprint 9b Results (attempt 1):**

Scope:
- Task 23: domain, builder and writer.
- Task 24: rules and indexes.
- Task 25: the write paths.
- Task 31: the write path.

Method:
- Read the changed files.
- Ran the dev suites.
- Added `firebase/test/tester_s9b.test.js` (8 independent rules cases).

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | T23: `ActivityBuilder` for all 21 types, plus JSON round-trip | happy | Fields, categories and labels per §1; round-trip equal | 27 tests green; 100% line coverage of builder + model | pass |
| 2 | T23: `clipText` on emoji (UTF-16 surrogate pairs) and 300-char reasons | edge | Capped by code points (rules `size()`), ends in "…" | 10 emoji kept at max 10; 5-cap gives 5 code points | pass |
| 3 | T23: writer with null fields and a no-op borrower edit | failure | No null keys stored; empty diff gives no entry | Nulls dropped, including inside `changes`; `borrowerEdited` returns null | pass |
| 4 | T24: owner-invite accept transaction (member + membership + invite + `ownerUids` + `memberJoined`) | happy | Allowed | Allowed (T1) | pass |
| 5 | T24: late offline sync (`occurredAt` 3 days before `recordedAt`) by a collector | edge | Allowed; the badge compares `recordedAt` | Allowed (T2) | pass |
| 6 | T24: removed collector, other-company owner, forged `actorRole`, collector list filtered to own uid | failure | All denied | All denied (T3–T6) | pass |
| 7 | T25: every flow writes exactly one entry in the commit-point batch | happy | One doc; same batch as the contract, status, tx or member doc | 25 flow tests green (`activity_*_write_paths_test.dart`) | pass |
| 8 | T25: onboarding batch 1 at the cap; resume; cancel-onboarded `finishing` | edge | 450 ops with the entry; resume and finishing write 0 | 450; 0; 0 | pass |
| 9 | T25: a batch whose entry the rules deny (collector + owner-only type) | failure | Whole batch rejected, so no orphan payment | Rejected; `pay-2` absent | pass |
| 10 | T31: rename = company + own membership + `companySettingsChanged` (3 ops) | happy | One batch; before → after | As expected (Dart + rules) | pass |
| 11 | T31: same name after trim; 1 or 81 chars | edge | No write; validation error / rules deny | No batch; `ValidationFailure`; rules deny | pass |
| 12 | T31: collector rename; entry without a company change | failure | Denied | Denied | pass |

Suites:
- `flutter analyze`: clean.
- `flutter test`: **1499 passed** (baseline 1441, +58).
- `npm test` (Firestore emulator): **727 passed** (baseline 674, +53: 45 dev + 8 tester).

**Bugs Found:**
- None blocking.
- Observation, low severity, accepted: the `companySettingsChanged` rule requires only *some* change to the company doc in the same batch. An owner could pair the entry with a `nextLoanNo` bump (T8 documents this). Only owners can write it, so it cannot spoof another role. It is accepted as a loose check, and a later settings screen can tighten it to `affectedKeys().hasAny(['name', …])`.

**Sprint Test Summary:** 12 passed, 0 failed.

**Sprint 9b build and status (2026-12-01):**
- `flutter build apk --release`: built `build/app/outputs/flutter-apk/app-release.apk` (62.4 MB).
- Nothing was committed, deployed or installed.
- **Before installing:** deploy the rules and indexes (`firebase deploy --only firestore:rules,firestore:indexes --project microfinance-loan-mgr` from `firebase/`). Wait until the 3 activity indexes show *Enabled*.
- Section 3 status: **awaiting human verification**.
---

**Deploy (2026-12-01):** with the user's approval, the Sprint 9b `firestore.rules` and 3 `activity` indexes were deployed to `microfinance-loan-mgr` (`firebase deploy --only firestore:rules,firestore:indexes`); the deploy completed. I independently re-verified: `flutter analyze` clean, `flutter test` 1499 passed, rules tests 727 passed. The 9b release APK will be installed on the tablet once the emulator is back up. Status: awaiting human verification.

**Sprint 9b device check (2026-12-01, Pixel Tablet, release build, live project):** registered "Retest Finance", then immediately created a new loan (**#01**) and onboarded an existing one (**#02**): the dead-listener / duplicate loan number bug is fixed. Every write under the new rules succeeded (0 PERMISSION_DENIED / write failures): register, add borrower, new loan, onboard (opening total ₹5,000), an offline UPI payment that synced after reconnect ("All changes synced"), a borrower edit (locality Gandhi Nagar → Anna Nagar) and a no-change save. Totals were correct (exposure ₹67,500, lifetime lent ₹75,000, collected ₹7,500). Not yet checked on device: the activity doc contents (needs the Firebase console or an approved read), and the two-device flows (invite, collector payment, role change). UX finding: on Register company, the "Enter a mobile number" error sits below the fold, so tapping Create looks like nothing happened; scroll to the first error.

### Sprint 9c
**Sprint Goal:** Owner A renames the company in Settings, and both devices show the new name. With two owners on two devices, owner B records a payment and edits a borrower. Owner A's bell shows the unread count after sync. The Activity screen lists both entries under Today, with before → after for the edit. The category, date and person filters and "Load older" work. Opening the screen clears the badge. A collector sees no bell and cannot open `/activity`. The tablet shows the 40/60 split.

**Module Lead: Sprint 9c kickoff (2026-12-01):**
- Scope: Task 26 (Activity UI) and the Task 31 UI. Two carry-ins:
  - user decision 2026-12-01: the company switcher reads the **live company doc name** per membership (falls back to the membership copy while loading, offline-uncached or pending registration);
  - device finding from 9b: on submit, forms scroll to and focus the first invalid field (Register company first, then other long forms).
- **Single wave.** Task 31 UI does not depend on Task 26. Executed inline by one implementer loading `kani-orchestrator:role-ui-team`, as in 9b.
- Guardrails:
  - read side only: **no rules or index change** (9b deployed both). The feed uses only the 3 deployed composite indexes plus single-field `occurredAt` / `recordedAt`;
  - the badge listener is attached only for owners, and own entries never count;
  - `lastSeenActivityAt` is written with `serverTimestamp`, which reads back as null while pending, so the badge must not jump to the 7-day default right after opening the screen;
  - tokens only, terracotta `#C2410C`, tabular figures, status never by colour alone;
  - router and settings edits stay minimal and additive (Sprint 9d is editing the same files in a parallel worktree); no `lib/features/reports/` or `pubspec` change;
  - no commit, deploy, install or emulator use.

**UI Team: Task 26 (Activity UI), Task 31 UI, live switcher name, first-error reveal (2026-12-01):**

Design inputs: Stitch bell header `14e75abb14384182a2cd737d04efeccc` and tablet Activity `1e7b948e73c748919dd1e7c751c8eb00` (both fetched with `get_screen` / `download_file`). The phone Activity screen still has no retrievable ID (see the Section 2 §8 row); its layout is derived from T6.

Files created:
- `lib/domain/activity/activity_feed.dart`: pure read-side rules:
  - IST conversion that ignores the device zone (`istWall`, `istInstantFromWall`, `istDayOf`, `istStartOfDay`);
  - `groupActivityByDay` (newest first, de-duplicated by id), day labels (Today / Yesterday / "Sat, 28 Nov" / with year), `HH:mm` times;
  - `ActivityFilter` (category, person, date range: Any date / Today / 7 days / 30 days / This month / Custom) and its half-open IST `occurredAt` window;
  - unread: `activityUnreadSince` (later of the server `lastSeenActivityAt` and this session's local mark, else now − 7 days), `isActivityUnread` (other members only, `recordedAt` after since), `activityBadgeLabel` ("99+");
  - `activityTone` / `activityTypeLabel` for all 21 types, the offline pill text (> 5 min), the end-of-feed note.
- `lib/features/activity/data/activity_repository.dart`: `watchFirstPage` (live, 30), `fetchPageAfter` (`startAfterDocument`), `watchRecordedSince` (badge, single-field `recordedAt`, limit 100). Filters use only the 3 deployed composite indexes plus a range on `occurredAt`. Each doc is decoded on its own, so one malformed entry is skipped, not fatal.
- `lib/features/activity/application/activity_providers.dart`:
  - `activityFilterControllerProvider` (auto-dispose, resets per company);
  - `localActivitySeenProvider` + `activityBadgeSinceProvider`;
  - `unreadActivityEntriesProvider` / `unreadActivityCountProvider`: **no listener unless the role is owner**;
  - `activityFirstPageProvider` (live), `activityOlderPagesProvider` ("Load older"), `activityFeedProvider` (merged + grouped view);
  - `ActivityActions.markSeen` (local mark at once, then `UserSettingsRepository.markActivitySeen`).
- `lib/features/activity/presentation/`:
  - `activity_visuals.dart`: per-type icon and tone → `StatusKind` (navy / sage / terracotta / amber), always as an icon + label pill;
  - `widgets/activity_bell.dart`: 48 dp bell, navy `Badge` with tabular count, semantics "Activity, N unread", tooltip "N new since you last looked · updates when the app syncs";
  - `widgets/activity_tile.dart`, `activity_day_header.dart`, `activity_filter_bar.dart`, `activity_detail_pane.dart`, `activity_changes_table.dart`;
  - `screens/activity_screen.dart`: phone list → pushed detail page; expanded `ListDetailLayout` 40/60; "N unread" subtitle, "Mark all read", empty and filtered-empty states, "Load older activity", end note.
- `lib/features/settings/presentation/widgets/company_name_dialog.dart`: 2–80 characters (code-point capped), Save disabled while the trimmed name is unchanged, validator message, failure message inline.
- `lib/core/widgets/form_reveal.dart`: `validateAndRevealFirstError(FormState?)` uses `validateGranularly()`, picks the topmost invalid field, focuses its input, then scrolls it into view after the frame that lays out the errors.
- Tests: `test/domain/activity/activity_feed_test.dart` (13), `test/features/activity/activity_test_support.dart`, `test/features/activity/activity_ui_test.dart` (19, compact 400 and expanded 1280, plus 1.3× text), `test/features/settings/company_name_test.dart` (5), `test/features/onboarding/register_reveal_test.dart` (3).

Files modified (all additive):
- `lib/core/routing/app_router.dart`: `AppRoutes.activity` (`/activity`, in the company shell) and its `GoRoute` with a collector → `/home` redirect (same pattern as `/contracts/new`).
- `lib/core/widgets/adaptive_scaffold.dart`: optional `railHeader`, shown at the top of the rail above the FAB.
- `lib/features/dashboard/presentation/screens/home_screen.dart`: owner bell in the app-bar actions on compact, `railHeader` bell on medium/expanded.
- `lib/core/theme/app_theme.dart`: one token, `AppSizes.unreadDot = 8`.
- `lib/features/company/application/members_providers.dart`: `MembersActions.renameCompany(name)` → `CompanyRepository.renameCompany` with the activity actor.
- `lib/features/settings/presentation/widgets/company_settings_group.dart`: owner-only "Company name" row → dialog → "Company renamed" snackbar.
- `lib/features/company/application/company_providers.dart`: `liveCompanyNameProvider(cid)` (company doc name; null while pending registration or on error).
- `lib/features/company/presentation/widgets/company_switcher_sheet.dart`: rows show the live name, falling back to the membership copy.
- `register_company_screen.dart`, `borrower_form.dart`, `invite_form_card.dart`: submit uses `validateAndRevealFirstError`.

Key decisions:
- **Pending `serverTimestamp`.** `lastSeenActivityAt[cid]` reads back as null until the server acks it, which would make the badge fall back to "last 7 days" right after opening the feed. A per-session local mark (client time) is combined with the server value (the later wins), so the badge clears at once, also offline.
- **Pagination without gaps.** The first page is a live listener, and older pages are one-shot reads after the oldest loaded doc. Activity docs are immutable and never deleted, so the merged set only grows and is de-duplicated by id; an entry that slides out of the live page is never lost.
- **Unread dots** use the badge's "since" captured when the screen opened (opening already marks everything seen); "Mark all read" clears them.
- Phone detail is a pushed page (like Overdue opens a loan) rather than a new route, so the router change stays one route.
- The bell's "12 new since you last looked" caption from the Stitch mock is the bell tooltip, not a banner (Section 2 said one-time hint; a dashboard edit was avoided to keep the 9d merge small).
- Rename lives on `MembersActions` (it already has the actor helper), so no new provider file and no import cycle.

Known limitations:
- Phone Activity Stitch ID still unavailable (API limitation above).
- The person filter lists **current** members. Entries by someone who has left still show in "Everyone", but that person can't be picked.
- The local "seen" mark uses the device clock. If the device clock runs ahead of server time, entries recorded within that skew after opening the feed won't badge until the next visit.
- The create-contract and onboard screens validate live with a disabled submit, so they did not need the first-error reveal.

**Module Lead: Sprint 9c Review (attempt 1):**
Date: 2026-12-01

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- **Alignment with Task 26 / §5:**
  - `ActivityRepository` (`watchFirstPage` / `fetchPageAfter` / `watchRecordedSince`) and the providers match §5. The repository method names differ slightly from the sketch (`watchPage` → first page live plus one-shot older pages), which is a deliberate improvement: there are no gaps when new entries push the live page.
  - Queries use only `categories` CONTAINS, `actorUid` ==, and a range on `occurredAt`, ordered by `occurredAt` DESC. Those are exactly the 3 deployed composites; the badge query is single-field `recordedAt`. **No rules or index change**, so no redeploy is needed.
  - Owner gates are in place: bell (`ActivityBell` renders nothing for non-owners), route (collector → `/home`), screen (non-owner sees "Only owners can see activity"), and **no listener** for the badge or feed unless the role is owner. The rules deny collectors anyway.
  - Badge: other members only, `recordedAt` after `lastSeenActivityAt[cid]`, 7-day first-visit window, "99+". The pending-`serverTimestamp` gap is handled by the local mark.
  - Screen: day groups (IST), per-type icon + label pill (tone tokens: navy / sage / terracotta `#C2410C` / amber), actor initials, tabular summary and time, offline pill, before → after table, reason, "Open loan / borrower", 30 per page + "Load older activity", end note, 40/60 on expanded, pushed detail on phones.
- **Task 31 UI:** the owner-only row, 2–80 characters (code-point cap plus the shared validator), Save disabled while unchanged after trimming, `MembersActions.renameCompany` → `CompanyRepository.renameCompany` (the 9b write path, unchanged). Collectors have no row.
- **User decision 2026-12-01:** the switcher reads `liveCompanyNameProvider(cid)` per membership, with the membership copy as fallback. The listener is not attached for a pending registration, and an error (e.g. a stale membership for a company the user left) is logged and falls back.
- **First-error reveal:** shared helper in `core/widgets`, applied to Register company, the borrower form and the invite form. Verified on a 1200×560 window: the mobile field scrolls from y=682 into view and takes focus.
- **Tokens:** one new token (`AppSizes.unreadDot`). `no_hardcoded_style_test` passes, with no hex or font sizes in the new widgets.
- **Merge hygiene for 9d:** the router change is one constant, one set entry and one `GoRoute`; Settings gains one tile in `company_settings_group.dart` only; `app_router.g.dart` regenerated (hash line only). No `lib/features/reports/` or `pubspec` change. An accidental repo-wide `dart format` was reverted for every file outside this sprint.
- **Minor, accepted:**
  - An offline rename keeps the dialog spinner for up to the repository's 8 s `commitGrace` before closing (same as Register company); the write is queued either way.
  - The living doc is also being edited by the parallel 9d run. Edits here were anchored on 9c-only text.

No critical issues. No re-dispatch needed.

Module Lead: Sprint 9c review complete. Ready for Tester.

**Tester: Sprint 9c Results (attempt 1):**

Method: read the changed files, ran the dev suites, and added `test/features/activity/tester/tester_s9c_test.dart` (6 independent cases, T1–T6).

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | T26: owner badge counts other members' entries since the 7-day first-visit window, at 400 and 1280 dp; bell in the header (phone) and rail (tablet) | happy | "2" (own entry and the 11-day-old entry excluded) | "2"; semantics "Activity, 2 unread" | pass |
| 2 | T26: an entry done offline **before** my last visit but synced after it (T1) | edge | Badges (the badge compares `recordedAt`) | Badge "1" | pass |
| 3 | T26: 105 unread; then `lastSeenActivityAt` moved to 09:30 | edge | "99+", then only entries recorded after 09:30 | "99+", then the exact count | pass |
| 4 | T26: open the feed → back; then a new entry from another owner arrives (T2) | happy | Badge clears at once, `lastSeenActivityAt.a` stored, then "1" again | As expected | pass |
| 5 | T26: collector at both widths | failure / auth | No bell, `/activity` redirects home, no badge listener | No bell; ActivityScreen absent after `go('/activity')`; count 0 | pass |
| 6 | T26: Today / Yesterday groups, type pills, borrower-edit detail with Field / Before / After, "Open borrower"; phone pushes detail, tablet keeps the 40/60 list | happy | As specified | As expected at 400 and 1280 | pass |
| 7 | T26: cancel with reason; an entry synced 2 h 40 min late | edge | "Reason: Duplicate entry"; "Recorded offline · synced 09:40" | As expected | pass |
| 8 | T26: Money + person (Cole) + back to All; Today date filter | happy | Filters combine | Combine correctly | pass |
| 9 | T26: 35 entries → 30, "Load older activity" → 35, end note "recorded from 21 Nov 2026" | edge | As specified | As expected | pass |
| 10 | T26: empty feed and a filter with no matches (T4) | edge | "No activity yet" / "No activity matches these filters" | As expected | pass |
| 11 | T26: a malformed entry (unknown type) in the collection (T3) | failure | That entry skipped; the rest of the feed and the badge still work | **Initially failed**: the typed `withConverter` query threw inside the snapshot, which broke the whole feed. **Fixed** (see below); now passes | pass (after fix) |
| 12 | T26: 1.3× text scale, list and detail, at both widths | edge | No overflow | No exceptions | pass |
| 13 | T31: rename, with trim-unchanged disabled, 1 character rejected, 81 cut to 80, then a valid name | happy / validation | One batch: company name + `companySettingsChanged` with before → after; snackbar | As expected at both widths | pass |
| 14 | T31: whitespace-only rejected; exactly 80 characters accepted (T5); cancel writes nothing; collector has no row | edge / failure | As specified | As expected | pass |
| 15 | Switcher: company doc renamed by another owner; second company with a stale membership copy; a membership whose company doc is missing (T6) | happy / failure | Live names shown; fallback to the membership copy | "A Renamed", "B Live", "Cached Co" | pass |
| 16 | First-error reveal: 1200×560 Register company with only the mobile missing; then an empty form | happy / edge | Mobile scrolled into view and focused; then the topmost field (name) focused | Mobile moved from y=682 into view and focused; name focused | pass |

**Bugs Found:**
- Bug 1 (fixed in this attempt): a malformed activity doc broke the whole feed.
  - Steps to reproduce: write `companies/a/activity/bad` with `type: 'somethingNew'` (for example, from a future app version), then open the feed.
  - Expected: that entry is skipped.
  - Actual: `ActivityRepository` queried through the typed `withConverter` ref. The SDK fake (and potentially the real SDK) decodes inside the snapshot, so `$enumDecode` threw and the listener errored.
  - Fix: the repository now queries the **untyped** collection and decodes each doc with `ModelCodecs.activity.fromFirestore` inside a try/catch (`_decode`), so a bad entry is logged and skipped. The cursor type became `DocumentSnapshot<Map<String, dynamic>>`.
  - Severity: medium (forward-compatibility: a newer app version adding an activity type would have blanked older owners' feeds).

**Suites (after the fix):**
- `flutter analyze`: clean.
- `flutter test`: **1545 passed** (baseline 1499, +46: 13 domain, 19 activity UI, 5 rename/switcher, 3 reveal, 6 tester).
- `cd firebase && npm test`: **not run**. No rules or index file changed (`git status` shows `firebase/` untouched), so the 727 baseline stands and no redeploy is needed.
- `flutter build apk --release`: built `build/app/outputs/flutter-apk/app-release.apk` (63.4 MB).

**Sprint Test Summary:** 16 passed, 0 failed (1 bug found and fixed within the attempt).

**Sprint 9c status (2026-12-01):** nothing was committed, deployed or installed. Section 3 status: **awaiting human verification**.

### Sprint 9d
**Sprint Goal:** On a device, as owner, pick This month, Last month or a custom range. The preview totals match the dashboard for the same data: new vs onboarded loans, disbursed, collections by mode net of reversals, rollovers, and cancellations with reason. Export PDF and Export Excel each open the Android share sheet. The PDF shows `₹` with Indian grouping, and the .xlsx opens in Sheets with numeric rupee cells and the same totals. Offline shows the "may be incomplete" banner. A collector cannot reach Reports.

**Module Lead: Sprint 9d kickoff (2026-12-01):**
- Scope: Tasks 27 (report data + domain), 28 (PDF and XLSX exporters) and 29 (Reports screen + share).
- Runs in an isolated worktree, in parallel with 9c in the main tree. 9c edits the header, the router (`/activity`) and Settings → Company, so router and Settings edits here are minimal and additive: one `/reports` route and one Settings tile.
- **Wave 1:** Task 27. TDD on `ReportModel` / `buildReport` (pure Dart in `lib/domain/reports/`, 100% branch coverage).
- **Wave 2:** Tasks 28 and 29, both on the Task 27 model. The preview, PDF and XLSX all render from the same `ReportModel`.
- Executed inline by one implementer, loading `kani-orchestrator:role-ui-team`.
- Guardrails:
  - money is int paise, formatted with `inr_format`, tabular figures;
  - server-first queries scoped by company and range, cache fallback with `complete = false`; no `count()`/`sum()`;
  - the 366-day cap and IST civil dates;
  - no "Voided before payout / No funds disbursed" copy;
  - no rules change (if one is needed: stop and report);
  - no deploy, install or emulator use; commit on the worktree branch only.

**UI Team: Tasks 27, 28 and 29, Reports (2026-12-01):**

Files created:
- **Domain (Task 27, written test-first):**
  - `lib/domain/reports/report_range.dart`: `ReportRange` (this month = 1st to today, last month = the whole previous month, custom with from ≤ to and at most 366 days), `istCivilDateOf`, `istStartOfDayUtc`.
  - `lib/domain/reports/report_model.dart`: `ReportData` (Q1–Q3 rows + `complete`), `ReportMeta`, `ReportSection`, `ReportSummary`, the row types and `ReportModel` (with `withMeta` for the export time).
  - `lib/domain/reports/report_builder.dart`: the pure `buildReport`, with every §6 rule.
- **Data:**
  - `lib/features/reports/data/report_repository.dart`: Q1 `transactions.paidOn` in range, Q2 `contracts.createdAt` in [from 00:00 IST, to+1 00:00 IST), Q3 `contracts.status == cancelled`. Server first; on any `FirebaseException` except `permission-denied`, the same queries run on the cache and `complete = false`.
  - `lib/features/reports/data/report_format.dart`: `ReportFormat` (extension + MIME), `reportFileName`, `reportHeadlines` (the six summary figures shared by the preview and the PDF), captions, percent.
  - `lib/features/reports/data/pdf_report_renderer.dart`: A4 `MultiPage` per Stitch `19dceed2…` (header band, 3×2 summary boxes, Collections by mode and by day, waivers, Loans created, Disbursements, Rollovers, Cancelled, Overdue snapshot, "Page x of y"); the offline notice is printed when `complete` is false; `renderReportPdf` is the `compute` entry point.
  - `lib/features/reports/data/xlsx_report_renderer.dart`: sheets Summary (+ mode table), Loans created, Disbursements, Collections (itemised), Waivers (when any), Rollovers, Cancelled, Overdue.
- **Core:**
  - `lib/core/export/xlsx_writer.dart`: `SpreadsheetWriter` interface + `ArchiveXlsxWriter` (inline strings, 6 fixed styles, the Indian `₹` format, date serials, frozen rows, column widths, unique sheet names, XML escaping).
  - `lib/core/export/pdf_theme.dart`: `PdfReportTheme` (colours from `AppColors`, print sizes in points, `tabular()`), kept out of `lib/features` so the no-hard-coded-style guard still holds.
- **Application:**
  - `lib/features/reports/application/report_providers.dart`: `reportRepositoryProvider`, `reportExporterProvider`, `ReportRangeController`, `ReportSectionsController`, `reportDataProvider(range)` (one read per range) and `reportPreviewProvider`.
  - `lib/features/reports/application/report_exporter.dart`: render → `share_plus` `XFile.fromData` with `NordicLedger_<company>_<from>_<to>.pdf|xlsx`; the PDF is built in `compute`; `loadBundledPdfFonts`.
- **Presentation (Task 29, per Stitch `bd37dec3…`):**
  - `lib/features/reports/presentation/screens/reports_screen.dart`: offline banner, range card, sections card, preview, sticky export footer; expanded is 5 / 7. Collectors get "Only owners can view reports".
  - Widgets: `report_range_card.dart`, `report_sections_card.dart`, `report_preview_card.dart` (mode breakdown as labelled rows; one row per cancelled loan with reason, who and date), `report_export_bar.dart`.
- **Entry point:** `lib/features/settings/presentation/widgets/reports_settings_group.dart` (owner only).
- **Fonts:** `assets/fonts/pdf/Inter-Regular.ttf`, `Inter-SemiBold.ttf` (Inter 4.1 release, `extras/ttf`) and `PlusJakartaSans-Bold.ttf` (tokotype upstream), with their OFL texts.

Files modified (minimal and additive, because 9c edits the same areas):
- `lib/core/routing/app_router.dart`: `AppRoutes.reports`, an entry in `companyShell`, the pure `reportsRedirect(role)` and one `GoRoute`.
- `lib/features/settings/presentation/screens/settings_screen.dart`: one import and `ReportsSettingsGroup()` under Company.
- `pubspec.yaml` / `pubspec.lock`: see Packages.

Packages (verified with `flutter pub get` on Flutter 3.41.9 / Dart 3.11.5):
- `pdf: ^3.12.0`, resolved **3.12.0** (3.13.1 needs Dart ≥ 3.12). It brings `barcode` 2.2.9, `bidi` 2.0.13, `qr` 3.0.3 and `path_parsing` 1.1.0.
- `archive: ^4.0.9`, now direct, resolved **4.0.9** (down from 4.7.1; `pdf` 3.12 caps it below 4.1).
- `image` (dev) is capped `>=4.5.0 <4.6.0`, resolved **4.5.4**. **New finding:** with `archive` 4.0.9 the resolver picked `image` 4.11.0, which calls `ZLibDecoder.decodeLazy`, an API that only exists from `archive` 4.1 on. Every import of `package:pdf` then failed to compile. `tool/generate_brand_assets.dart` still runs on 4.5.4; its regenerated PNGs were not kept.
- `xml: ^6.5.0` (dev), resolved 6.6.1, for parsing the XLSX parts in tests.

Key decisions:
- **One model, three outputs.** The preview and the PDF summary both print `reportHeadlines(model)`; the XLSX cells are the model's paise ÷ 100. Export re-stamps only `generatedAt` (`withMeta`), so the totals cannot drift.
- **Collections include cancelled loans' entries**, like the dashboard's `collectedThisMonth`: a cancelled loan's payments are reversed before the cancel, so they net to zero. The cancelled set is used only to exclude disbursements, as §6 says.
- **Waiver reversals:** the dashboard's rule applies. A reversal whose original was not read counts as a payment reversal when it has a mode, and as a waiver reversal otherwise.
- **Disbursement rows carry a kind** (New / Onboarded / Rollover), so a rollover's net cash is not labelled "New".
- **"Created by"** uses the member's display name, then the disbursement's `recordedByName`, then "—". `Contract` stores only the uid.
- **Tabular figures in the PDF:** Inter's default digits are proportional (0.41–0.65 em), and the `pdf` package does not apply OpenType `tnum`. So each digit is centred in a slot as wide as the widest digit. Amounts use Inter (it has `₹`); Plus Jakarta Sans is used for the brand and company name.
- **Static fonts:** they were downloaded from the upstream OFL releases because the bundled fonts are variable. Instancing them locally with fonttools was not allowed in this session.
- **Cancelled copy:** "Cancelled · n loans" plus the reason (or "Reasons listed in the report"). Tests assert that "Voided" and "No funds disbursed" never appear.
- **Route guard:** `reportsRedirect` sends anyone but an owner to `/home`, including an unknown role. Reports is opened only from Settings, after the role has loaded.

Tests (+80; `flutter test` 1579, baseline 1499):
- `test/domain/reports/report_range_test.dart` (13) and `report_builder_test.dart` (20): **100% line and branch coverage** of `lib/domain/reports/`. `flutter test --branch-coverage` gives lines 269/269 and branches 97/97 (range 17, builder 38, model 42).
- `test/features/reports/report_repository_test.dart` (3): IST `createdAt` bounds, `paidOn` bounds, company scoping, offline fallback, `permission-denied` not masked.
- `test/core/export/xlsx_writer_test.dart` (7) and `test/features/reports/xlsx_report_renderer_test.dart` (6): unzip, then parse with `package:xml`; parts, sheet names, numeric rupee and date cells equal the model, frozen header.
- `test/features/reports/pdf_report_renderer_test.dart` (12): each font is static and has `₹` and `−`; `%PDF-` with Inter and Plus Jakarta Sans embedded (`FontFile2`); 1 page for 0 rows, more than 50 pages for 3,000 rows under the 1,000-page cap; the headlines and the no-mock-copy check.
- `test/features/reports/report_exporter_test.dart` (3): the bundled fonts load; a real PDF renders; file name and MIME type.
- `test/features/reports/reports_screen_test.dart` (12): compact and expanded, 1.3× at 360 and 1024 dp. Preview == builder output, Last month, custom validation (from > to, 367 days) disables export, section toggles, export MIME types and names, export failure, offline banner, load error with retry, collector notice.
- `test/features/reports/reports_access_test.dart` (4): `reportsRedirect`; in the real app, an owner opens Reports from Settings; a collector has no tile, and `go('/reports')` lands on `/home`.

Known limitations:
- No rail or dashboard entry: the Stitch Reports design has no dashboard link, and 9c is editing the header and rail. On tablets, Settings → Reports is reachable from the rail's Settings destination.
- In the PDF a section header can be left alone at the bottom of a page: the `pdf` package has no keep-with-next. The header row repeats on the next page.
- Opening the `.xlsx` in Excel, Google Sheets and WPS, and how the share sheet names the file, are device checks.
- No rules change was needed.

**Module Lead: Sprint 9d Review (attempt 1):**
Date: 2026-12-01

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- **Alignment (§6, Tasks 27–29):**
  - Q1–Q3 match §6. Each is a single-field range or equality, so no composite index is needed.
  - The existing rules allow every query: `allow read: if member(cid)` on `contracts` and `transactions`. **No rules change.**
  - The money rules hold: collections net of reversals by mode and day, onboarding cash counted apart, settlements and waivers not cash, cancelled loans out of disbursed and created totals, rollover net cash.
  - The PDF is built in `compute`; the XLSX writer sits behind `SpreadsheetWriter`.
- **Interfaces:**
  - Preview, PDF and XLSX take the same `ReportModel`.
  - The preview and the PDF summary print the same `reportHeadlines`.
  - The export changes only `generatedAt` (`withMeta`).
  - Screen tests assert preview == builder output, and that the exported PDF model has the previewed totals.
- **Validation:**
  - The custom range checks from ≤ to and the 366-day cap; export is disabled while the range is invalid.
  - Sheet names are sanitised and de-duplicated. XML text is escaped, with control characters dropped. The company name in the file name is reduced to `[A-Za-z0-9_]`.
- **Error handling:**
  - The server read falls back to the cache, with the banner on screen and the notice printed in both files.
  - `permission-denied` is not masked.
  - A load error shows "Try again".
  - A failed export shows a SnackBar and re-enables the buttons.
- **Fixed during implementation:**
  - (1) The sticky export bar used a bare `Center` inside `bottomNavigationBar`, so it filled the whole screen and swallowed taps. Now `heightFactor: 1`, plus a test on its height.
  - (2) `image` 4.11 does not compile against `archive` 4.0.9, so the `pdf` import broke. `image` is now capped at <4.6.
  - (3) The PDF font sizes tripped the no-hard-coded-style guard. They moved to `lib/core/export/pdf_theme.dart`.
  - (4) Rollover cash was labelled "New" in Disbursements. Rows now carry `ReportLoanKind`.
- **New finding, accepted and documented (not blocking):**
  - Borrower or company names written in Indic scripts print **blank in the PDF**. Inter has no Tamil or Devanagari glyphs, and the `pdf` package does not shape Indic text. The export still succeeds, and the Excel file keeps the names.
  - Regression test: `test/features/reports/pdf_non_latin_test.dart`.
  - A real fix needs bundled Noto Indic fonts and a shaping-capable PDF path. That is a follow-up if owners enter names in Indic scripts.
- **Scope deviation:**
  - There is no tablet rail entry: 9c is editing the rail. Owners reach Reports from Settings on every width.
  - The Stitch Reports design shows no dashboard link, so none was added.
- **Minor:** while the dashboard portfolio is still loading, the overdue snapshot is left out. It is optional, and there is nothing to snapshot yet.

**Tester: Sprint 9d Results (attempt 1 → fix → attempt 2):**

Tests are in `test/features/reports/tester/s9d_reports_test.dart`. No emulator, install or deploy was used.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | T27: IST day boundaries end to end (fake Firestore → repository → builder). A contract at 23:59:59 IST on 31 Oct and one at 00:00 IST on 1 Nov; payments on 31 Oct and 1 Nov | happy | Only the 1 Nov loan and payment are in November | Loan #2 only; collected ₹5 | pass |
| 2 | T27: a loan entered **and** cancelled in the range, with its disbursement in the range | edge | Listed in Loans created (flagged) and in Cancelled; 0 loans counted; ₹0 disbursed | As expected | pass |
| 3 | T27: both the server read and the cache fallback fail | failure | The error surfaces (the screen shows "Try again") | `FirebaseException` thrown | pass |
| 4 | T28: the XLSX Summary "Collected" cell, converted back to paise and formatted, equals the preview/PDF headline | happy | `₹1,86,450` in both | Equal; `Money` equals `summary.collected` | pass |
| 5 | T28: borrower `A&B <Co> "Ltd" 😀` and a ₹1,23,45,678.90 payment in the XLSX | edge | Valid XML; the name round-trips; the cell is the number 12345678.9 | As expected | pass |
| 6 | T28: unreadable font bytes | failure | The PDF export throws; nothing is shared | Throws; share not called | pass |
| 7 | T29: Custom 1 Apr – 30 Nov 2026, then Export Excel | happy | Shared as `NordicLedger_Sri_Lakshmi_Finance_2026-04-01_2026-11-30.xlsx` | As expected | pass |
| 8 | T29: 320 dp phone at 1.3× text scale | edge | No overflow | **Attempt 1: `RenderFlex overflowed by 1.8 px` in the Cash mode row.** Attempt 2, after the fix: no exception | fail → pass |
| 9 | T29: the owner is demoted to collector while Reports is open | failure | The preview and export buttons disappear; "Only owners can view reports" | As expected | pass |

**Bugs Found:**
- Bug 1: The mode row overflows on narrow phones at large text.
  - Steps to reproduce:
    1. Use a 320 dp width at 1.3× text scale.
    2. Open Reports with ₹1,10,200 of cash collected.
  - Expected: the row fits.
  - Actual: the amount overflowed by 1.8 px, because `MoneyText` was not flexible.
  - Severity: low.
  - **Fixed:** `lib/features/reports/presentation/widgets/report_preview_card.dart`. The amount now sits in `Flexible` + `FittedBox(scaleDown)`, so it shrinks and is never truncated. Test 8 is the regression test.

**Sprint Test Summary:** 9 passed, 0 failed (after the one fix).

**Suites (2026-12-01, after the fix):**
- `flutter analyze`: clean.
- `flutter test`: **1589 passed** (baseline 1499, +90: 80 development, 1 review, 9 tester).
- Firestore rules: unchanged, so `npm test` was not run.

**Section 3 status:** awaiting human verification. The device checklist is the Section 3 sprint goal, plus:
- opening the `.xlsx` in Excel, Google Sheets and WPS;
- the share-sheet file name;
- a reversal showing as a negative amount in the Collections sheet.

### Sprint 10
**Sprint Goal:** Verifiable through automated suites and one release build, with no new UI:
- the domain tests pass at 100% branch coverage;
- the emulator rules tests show a member can create attachment metadata and upload a matching file;
- they also show a non-member, a mismatched content type or size, an overwrite, a delete, or a collector removal is denied;
- a collector can change only a borrower's location;
- the release APK builds, and the manifest check script passes (no READ_CONTACTS / CAMERA / media / background-location permissions; fine and coarse location present).

Then create the `asia-south1` bucket and deploy the Firestore rules, indexes and Storage rules.

**kani-orchestrator:role-database-admin — Task 33 Rules, config and tests:**

Files created/modified:
- `firebase/firestore.rules` — borrowers: `validLocation(l, prev)` on owner create/update plus a new any-member branch `onlyChanged(['location', 'updatedAt'])`; new `match /attachments/{attachmentId}` (member read, member create with shape + parent checks, uploader pending→uploaded mark, owner soft remove, no delete); activity `activityTypes()` / `anyMemberTypes()` / `primaryCategory` extended with `attachmentAdded` (money, any member), `attachmentRemoved` (money, owner), `borrowerLocationSet` (borrowers, any member).
- `firebase/storage.rules` — new; the design's rule text plus a `resource == null` guard on create.
- `firebase/firebase.json` — `storage.rules` + Storage emulator on 9199.
- `firebase/firestore.indexes.json` — attachments (contractId ASC, clientCreatedAt ASC) and (borrowerId ASC, parentKind ASC, clientCreatedAt ASC).
- `firebase/package.json` — `npm test` now starts `--only firestore,storage`.
- `firebase/vitest.config.js` — emulator host env for Firestore + Storage, and a note on the shared project id.
- `firebase/test/sprint10_attachments.test.js` — 37 tests: create × role × parent kind, size/type/field limits, wrong `storagePath`, parent missing, parent in the same batch (payment + 3 attachments + activity; owner borrower + attachment), mismatched `contractId`/`borrowerId`/`txId`, read, upload mark, owner remove (collector denied), delete denied, borrower location (collector location-only allowed, name change denied, `capturedBy`, ranges), the 3 activity types.
- `firebase/test/sprint10_storage.test.js` — 13 tests: matching pending doc upload allowed (collector image/PDF, owner), size boundary (`sizeBytes + 1 KiB`), oversize, >10 MB, wrong content type, no doc, other uid's doc, already-uploaded doc, non-member/signed-out, overwrite, other path, delete denied, member read allowed, non-member read denied.

Key decisions:
- `validLocation(l, prev)` takes the stored location: `capturedBy == auth.uid` is enforced only when `l != prev`, so an owner's name edit keeps a collector-captured location valid. Lat/lng accept int or float; `accuracyM` is a non-negative int; missing keys are denied.
- Attachment create tolerates `uploadedAt` / `removed*` keys only when null/absent (the freezed model omits nulls; either form passes). `removedByName` is required (string ≤ 80) on remove.
- Parent check is `exists() || existsAfter()` then `getAfter(parent)` for the id match, per the design; for a transaction parent `txId == parentId` is also required, and contract/borrower parents must not carry `txId` (borrower parents no `contractId`).
- Storage create adds `resource == null`: the Storage emulator evaluates an overwrite as `create`, so without it the "overwrite denied" case passed through. Production behaviour is unchanged (deny either way).
- The storage test uses project id `demo-nordic` (the emulators' `--project`), because the Storage emulator's cross-service `firestore.get` reads that project's Firestore data.

Known limitations:
- `env.clearStorage()` in `@firebase/rules-unit-testing` only deletes root-level objects; the storage test uses its own recursive clear.
- Storage rules gate on member-doc existence only (as designed); they do not check the company's `closedAt` (a closed company has no members left, so this is moot).
- Rules suite: 727 → 777 tests, 22 → 24 files, all passing. Not deployed.

**kani-orchestrator:role-ui-team — Task 32 Domain:**

Files created/modified:
- `lib/domain/models/borrower_location.dart` (+ generated) — freezed `BorrowerLocation`; `BorrowerLocation.captured(...)` rounds lat/lng to 6 dp and accuracy up to whole metres; `roundCoordinate`, `isPoorAccuracy` (> 100 m), `accuracyLabel` (`±12 m`).
- `lib/domain/models/borrower.dart` — optional `location` (`@JsonKey(includeIfNull: false)`: no key written when null; older docs read as null; `schemaVersion` stays 1).
- `lib/domain/models/attachment.dart` (+ generated) — freezed `Attachment` with the Data Models fields exactly; enums `AttachmentParentKind`, `AttachmentKind`, `AttachmentStatus` (lowercase); `includeIfNull: false`; getters `isActive`, `isImage`, `isUploaded`.
- `lib/domain/models/models.dart` — exports the two new models.
- `lib/domain/models/activity_event.dart` — `ActivityType` += `attachmentAdded`, `attachmentRemoved` (money), `borrowerLocationSet` (borrowers); `anyMember` adds `attachmentAdded` and `borrowerLocationSet`.
- `lib/domain/activity/activity_builder.dart` — `borrowerLocationChange` + "Location" in `borrowerDiff`; factories `borrowerLocationSet` (null on no change), `attachmentAdded`, `attachmentRemoved`; `paymentRecorded` and `paymentReversed` take `attachments` (→ `meta.attachments`, omitted when 0); summaries for the 3 types.
- `lib/domain/activity/activity_feed.dart` — labels ("Attachment added", "Attachment removed", "Location saved"); `attachmentRemoved` uses the destructive tone.
- `lib/features/activity/presentation/activity_visuals.dart` — icons (`attach_file`, `delete_outline`, `location_on_outlined`).
- `lib/domain/attachments/attachment_rules.dart` — allowed input types (MIME, then extension), stored content types, caps (3145728 / 10485760, 10 active, caption 80, file name 120), `AttachmentError` enum with user-facing messages, validators, `clipAttachmentFileName` (keeps the extension), `photoFileName(istWall)`.
- `lib/domain/attachments/outbox_backoff.dart` — `outboxBackoffDelay` (30 s → 2 min → 10 min → 30 min cap), `outboxFailureKindOf`, immutable `OutboxRetryState` (`afterFailure`, `deferred`, `retried`, `isDue`, `failed` after 3 permission errors, manifest `toJson`/`fromJson`).
- `lib/core/phone/indian_phone.dart` — `toE164` strips whitespace (including NBSP), dashes, brackets and dots, then accepts `+91`, `0091`, `91`, `0` or no prefix + 10 digits; anything else (letters, `/`, other country codes) is null.
- `lib/core/firebase/converters.dart` — dotted `timestampFields` (`location.capturedAt` stored as a nested `Timestamp`); `ModelCodecs.attachment` (server `createdAt`); `TypedRefs.attachments` / `attachment`.
- `lib/core/firebase/firestore_paths.dart` — `attachments(cid)`, `attachment(cid, id)`, `attachmentStoragePath(cid, id)`.
- Tests: `test/domain/models/sprint10_models_test.dart`, `test/core/firebase/sprint10_converters_test.dart`, `test/domain/attachments/attachment_rules_test.dart`, `test/domain/attachments/outbox_backoff_test.dart`, `test/domain/activity/activity_sprint10_test.dart`; extended `test/core/phone/indian_phone_test.dart` and `test/domain/activity/activity_builder_test.dart` (the any-member list).

Key decisions:
- Unset optional fields are omitted from both docs, not written as null. A borrower with no location has no `location` key. A create-time attachment has no `contractId`, `txId`, `caption`, `uploadedAt`, `removedBy`, `removedByName`, `removedAt` or `removeReason` key. The rules' `.get(key, null)` handles either form.
- `attachmentRemoved` meta also carries `txId` when the parent is a transaction (4 keys), so the feed can link the payment. The design listed 3 keys.
- `borrowerLocationSet` takes the borrower **before** the write and the new location (null = clear). It returns null when nothing changed, so a no-op writes no activity.
- Location display strings are `none`, `set (±N m)`, `updated (±N m)` and `removed`. Re-capturing with a different `capturedAt` counts as "updated".
- The storage helper is named `FirestorePaths.attachmentStoragePath`, not `storagePath`, to avoid an ambiguous name in the Firestore paths class.
- Permission denials are counted in total, not consecutively, and other errors never fail an entry. `deferred()` (the doc is not on the server yet) waits for the next backoff slot without counting a failure.
- `toE164` is now stricter: characters other than separators make the number invalid, where before every non-digit was dropped. All existing input-form tests still pass.

Known limitations:
- `BorrowerRepository` still writes through its existing paths. Task 35 must use `FieldValue.delete()` to clear a location on update. A whole-doc `set` without merge would also drop it, because the key is omitted when null.
- flutter analyze is clean. flutter test: 1706 passed (baseline ≈ 1635). Every line and branch of the new domain files is covered.

**kani-orchestrator:role-ui-team — Task 34 Android platform + packages:**

Files created/modified:
- `pubspec.yaml` / `pubspec.lock` — adds `firebase_storage ^14.0.1`, `image_picker ^1.2.4`, `file_picker ^13.4.1`, `flutter_image_compress ^2.5.1`, `geolocator ^14.0.1`, `open_filex ^5.0.0`, `path_provider ^2.1.6`, with a comment.
- `android/app/src/main/kotlin/com/nordicledger/app/ContactPickerHandler.kt` — new; `MethodChannel` handler for `com.nordicledger.app/contact_picker` / `pickPhone`: `ACTION_PICK` on `Phone.CONTENT_URI`, queries `NUMBER` + `DISPLAY_NAME` off the UI thread, replies `{name, number}` / `null` (cancel) / `no_activity` / `query_failed`.
- `android/app/src/main/kotlin/com/nordicledger/app/MainActivity.kt` — still a `FlutterFragmentActivity`; registers the activity-result launcher and the channel in `configureFlutterEngine`, unregisters in `cleanUpFlutterEngine`.
- `android/app/src/main/AndroidManifest.xml` — `xmlns:tools`; `ACCESS_FINE_LOCATION` + `ACCESS_COARSE_LOCATION`; `tools:node="remove"` for `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`, `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO`, `READ_MEDIA_AUDIO`.
- `lib/core/platform/contact_picker.dart` (+ `.g.dart`) — `ContactPicker` interface, `PickedContact(name, rawNumber)`, `MethodChannelContactPicker`, `ContactPickerException` with `ContactPickerErrorCode {noActivity, queryFailed, invalidReply}`, `contactPickerProvider` (keepAlive).
- `tool/check_manifest_permissions.dart` — new merged-manifest audit. `auditManifest(xml)`, `requestedPermissions(xml)` and `resolveManifestPath(...)` are pure and testable. Exit codes: 0 = clean, 1 = violation, 2 = no manifest found or parse error.
- `test/core/platform/contact_picker_test.dart` — 19 tests: success, the no-args call, name null/blank/trim, cancel, `no_activity`, `query_failed`, unknown code, missing plugin, 7 malformed replies, the provider default and an override.
- `test/tool/check_manifest_permissions_test.dart` — 20 tests: a clean manifest, each forbidden permission, `uses-permission-sdk-23`, missing location, comments and other elements ignored, custom permission names, malformed XML, path resolution.

Key decisions:
- Activity result: `registerForActivityResult(StartActivityForResult())` is a field initializer of `MainActivity`, so it is registered before STARTED (this works with `FlutterFragmentActivity`). The callback forwards to the handler. It avoids the deprecated `startActivityForResult` and request codes. Only one pick can be in flight; a second call gets `no_activity`.
- No READ_CONTACTS. The picker's temporary URI grant covers the returned row. The merged manifest confirms no contacts permission.
- A malformed reply (not a map, missing or blank number, non-string name) and an unknown error code map to a third code, `invalidReply`. A `MissingPluginException` (non-Android, or no engine attached) maps to `noActivity`. The UI can treat every exception as "Couldn't read that contact. Type the number instead."
- Merged manifest path: AGP here writes `build/app/intermediates/merged_manifests/release/processReleaseManifest/AndroidManifest.xml`, which is the default. The tool falls back to `merged_manifest/release/processReleaseMainManifest/…`, the task's `merged_manifests/release/AndroidManifest.xml` and `packaged_manifests/…/processReleaseManifestForPackage/…`. Both of the real paths pass.
- Only `open_filex 5.0.0` injected forbidden permissions: `READ_EXTERNAL_STORAGE`, `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO` and `READ_MEDIA_AUDIO`. `WRITE_EXTERNAL_STORAGE` is removed as well, as a defensive measure. The `image_picker` and `open_filex` FileProviders stay; they need no permission. `flutter_image_compress`, `geolocator` (fine/coarse come from our manifest) and `file_picker` inject none.
- Release build: `flutter build apk --release` succeeded with the real release keystore (`android/key.properties`). The APK went from 73,078,147 B (69.7 MiB) to 73,367,402 B (70.0 MiB), **+289 KB**. `check_manifest_permissions` on the merged release manifest reports **OK**: 12 permissions, fine and coarse location present, no forbidden permission. Before the change, the old manifest correctly failed with MISSING fine/coarse.

Known limitations:
- The Kotlin handler has no instrumented test, because the repo has no Android test harness. It needs a device check in Task 35: pick a contact, cancel, and a contact with no name.
- If Android kills the process while the picker is open, the pending Dart future is lost. The relaunched activity ignores the result, and the user picks again. Config changes don't recreate the activity, because `configChanges` covers them.
- flutter analyze: clean. flutter test: 1745 passed (1706 → +39).

**Module Lead — Sprint 10 Review (attempt 1):**
Date: 2026-12-02

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- No critical issues. Tasks 32, 33 and 34 match the Section 2 addendum.
- **Field names agree across tasks.** Task 32 omits unset optional fields, and Task 33's rules accept them as absent or null. The 4th `attachmentRemoved` meta key (`txId`) is within the 12-key cap.
- **Deviations from the design, all accepted:**
  - **Storage create** also requires `resource == null`, so an upload can never overwrite a file.
  - **`validLocation(l, prev)`** enforces `capturedBy == uid` only when the location changes, so owner edits aren't blocked by a collector's earlier capture.
  - **Tighter attachment parent checks:**
    - `txId` must equal `parentId` for a transaction parent, and be absent otherwise;
    - a borrower parent has no `contractId`;
    - the removed and uploaded fields must be absent on create.
  - **`invalidReply`** is a new Dart-side contact-picker error code.
  - **`FirestorePaths.attachmentStoragePath`** is the helper's name.
- **The storage rules read the attachment doc 4 times.** Firestore bills each distinct document read once per rules evaluation, so the cost is about 2 reads per upload, as designed.
- **Accepted behaviour:** removed attachments stay readable in Storage by members. This follows from the soft-hide decision: the UI hides them.
- **Known limitation, carried to Sprint 10b:** if the activity is recreated (rotation or process death) while the system picker is open, the Dart side gets `no_activity` and the pick is lost. Task 35's UI must map `no_activity` and `query_failed` to "Couldn't read that contact. Try again or type the number." and not crash. A tablet rotation during a pick goes on the 10b device checklist.
- **Unrelated diffs:** the `user_settings.dart` formatter reflow and the `app_router.g.dart` hash both come from the build_runner regeneration. They are harmless.
- **Manifest:** `open_filex` injected the READ_EXTERNAL_STORAGE and READ_MEDIA_* permissions, and they are removed with `tools:node="remove"`. The check script guards against them returning. PDFs from the app's own storage still open, because `open_filex` uses its FileProvider.
- **APK size:** +289 KB (73.08 → 73.37 MB). Most new native code lands in 10b and 10c.

**Tester — Sprint 10 Results (attempt 1):**
Date: 2026-12-02. Commands: `flutter analyze`, `flutter test --coverage --branch-coverage`, `cd firebase && npm test` (Firestore + Storage emulators), `dart run tool/check_manifest_permissions.dart`.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | T32: `flutter analyze` after the sprint (and after the tester's test additions) | happy | No issues | "No issues found!" | pass |
| 2 | T32: full `flutter test` suite | happy | All pass | 1747 passed (1745 + 2 tester tests), 0 failed | pass |
| 3 | T32: branch coverage (lcov BRDA) of the new and changed domain files: `attachment_rules`, `outbox_backoff`, `borrower_location`, `attachment`, `activity_builder`, `activity_feed`, `indian_phone`, `contact_picker` | edge | 100% lines and branches | 33/33, 16/16, 6/6, 5/5, 99/99, 91/91, 14/14, 20/20 branches; every line hit. `converters.dart` is 64/66, but both misses are pre-Sprint-10 code (the null-data throw and the `_readValue` `DateTime` arm); the new `_writeTimestamp` is fully covered | pass |
| 4 | T32 (tester-added): `toE164` accepts `+91 98450 12890`, `098450 12890`, `9845012890`, `0091 98450 12890`, `0091-98450-12890`, `(984) 501-2890`, `984-501-2890`, `+91 (984) 501 2890`, tab/NBSP/newline separated → `+919845012890`, and `nationalDisplay` gives `98450 12890` | happy | All normalise | As expected | pass |
| 5 | T32 (tester-added): landlines (`022 2345 6789`, `+91 22 2345 6789`, `044-2434 5678`), foreign (`+44 20 …`, `+971 …`, `0044 …`), toll-free `1800 …`, short `0091…`, two numbers in one string | failure | `null` (the form shows the validation error) | `null` for each | pass |
| 6 | T33: rules suite, run 1 | happy | All pass | 765/777 passed, then "Worker exited unexpectedly" in vitest. Runs 2 and 3 were clean (777/777, then 784/784). This is a flaky harness crash, not a rules failure | pass (flake noted) |
| 7 | T33: member creates attachment metadata and uploads a matching file (collector image and PDF, owner) | happy | Allowed | Allowed (`sprint10_attachments`, `sprint10_storage`) | pass |
| 8 | T33: non-member or signed-out, wrong content type, oversize vs doc or > 10 MB, overwrite, delete, collector removal | failure | Denied | Denied in both Firestore and Storage | pass |
| 9 | T33: a collector can change only the location (set, update, clear); name, archive or name + location are denied | happy/failure | As stated | As expected | pass |
| 10 | T33 (tester-added): a collector replaces, then clears, a location an **owner** captured | edge | Allowed | Allowed | pass |
| 11 | T33 (tester-added): with an owner location stored, a collector changing `phoneE164`, `notes`, `address`, `createdBy` or `schemaVersion` (each with `updatedAt`) | failure | Denied | Denied | pass |
| 12 | T33 (tester-added): a collector rewrites only `location.capturedByName` on an owner's location | failure | Denied (the location changed, so `capturedBy` must be the caller) | Denied | pass |
| 13 | T33 (tester-added): a collector sets a location on a borrower in another company | auth | Denied | Denied | pass |
| 14 | T33 (tester-added): company closed (`closedAt` set). The collector tries a location update, an attachment create and an attachment read | edge | Denied | Denied | pass |
| 15 | T33 (tester-added): an attachment whose `parentKind` disagrees with its `parentId` (contract kind pointing at a borrower id), or a transaction parent from another loan | failure | Denied | Denied | pass |
| 16 | T33 (tester-added): un-remove (`removed: false`) after an owner's soft remove, by the owner or a collector | failure | Denied | Denied | pass |
| 17 | T34: `check_manifest_permissions` on the merged release manifest (built 12:16, after the source manifest edit at 12:12) | happy | OK. Fine and coarse location present; no READ_CONTACTS, CAMERA, READ/WRITE_EXTERNAL_STORAGE, READ_MEDIA_*, or ACCESS_BACKGROUND_LOCATION | "OK: no forbidden permissions; location permissions present." 12 permissions | pass |
| 18 | T34: release APK exists from this sprint's build | edge | `app-release.apk` present | 73,367,402 B, 12:17 today | pass |
| 19 | T34: the check script pointed at a missing manifest | failure | Clear message, exit 2 | "No merged manifest found at …", exit 2 | pass |
| 20 | T34: contact-picker Dart channel unit tests (cancel, `no_activity`, `query_failed`, malformed replies, missing plugin) | happy/failure | Pass | 19/19 within the full suite | pass |

**Bugs Found:** none.

**Observations (not Sprint 10 failures):**
- **For Task 35 (10b):** `IndianMobileInputFormatter` keeps the first 10 digits of a raw paste that doesn't start with `91`. So `098450 12890` would become `09845 01289`, and `0091 98450 12890` would become `00919 84501`. The picker flow must set the field from `IndianPhone.nationalDisplay(toE164(raw))`, never the raw number. Otherwise the AC "`098450 12890` is accepted" fails in the UI.
- `0` + 10 digits starting 6–9 is accepted, so an STD landline such as `080 2345 6789` (Bengaluru) passes as a mobile. A number can't be told apart from a real `80…` mobile, so this is accepted behaviour.
- Storage rules don't check the `removed` flag. A pending file the owner removed before it synced still uploads. This is consistent with soft-hide (the file is kept).
- The rules run can hit a vitest "Worker exited unexpectedly" crash. Rerun before treating it as a regression.
- Tester-added tests:
  - `test/core/phone/indian_phone_test.dart`: 1 group, 2 tests;
  - `firebase/test/sprint10_attachments.test.js`: 1 describe block, 7 tests.
- No production code changed.

**Sprint Test Summary:** 20 passed, 0 failed. Automated totals: flutter 1747/1747, rules 784/784 (24 files), analyze clean, manifest check OK.

**Human verification (2026-12-02):** approved by the user. Deployed to `microfinance-loan-mgr` at the user's request:
- `firebase deploy --only firestore:rules,firestore:indexes,storage`;
- `storage.rules` and `firestore.rules` compiled and released;
- the 2 attachment indexes deployed;
- the default bucket is in `us-east1`, created by the user.

Also during verification, the user added the landscape camera-cutout request. It is Task 40 in Sprint 10b.

### Sprint 10b
**Sprint Goal:** See Section 3, row 10b: the contact picker and location on the borrower form, the profile Location row with Directions, the collector location write, and the landscape camera cutout.

**kani-orchestrator:role-ui-team — Task 40 Landscape camera cutout:**

Files created/modified:
- `android/app/src/main/res/values/styles.xml`, `values-night/`, `values-v31/`, `values-night-v31/styles.xml`: `NormalTheme` now sets `android:windowLayoutInDisplayCutoutMode=shortEdges`. Before this, only `LaunchTheme` set it.
- `lib/core/widgets/adaptive_scaffold.dart`: rail layouts wrap the rail's `SafeArea` in a `ColoredBox` with the rail surface colour, so the surface fills the left cutout strip. The content pane removes the left inset (the rail already used it), and the body gets `SafeArea(left: false, top: false, bottom: false)`, so the app bar and the `background` still paint into a right cutout while content stays clear of it. On compact, the body gets a side-only `SafeArea`.
- `lib/features/onboarding/presentation/widgets/onboarding_layout.dart`: side insets are now applied inside the scroll area and inside the surface footer, so the footer's surface fills the full width. Top and bottom handling is unchanged.
- `test/responsive/landscape_cutout_test.dart` (new, 7 tests): Dashboard compact landscape (560×360), Dashboard expanded phone landscape (915×412) and the Borrowers list-detail on a tablet (1280×800), each with a 48dp inset on the left and then on the right, plus a portrait check that nothing changed. They assert that the rail and first content sit at ≥ 48 from the cutout, that the shell Scaffold (`background`) spans x = 0 to the full width, that the rail surface starts at x = 0, and that the app bar does not add the left inset a second time.

Key decisions:
- Root cause confirmed: `NormalTheme`, which applies after the first frame, used the default cutout mode. That mode letterboxes landscape beside a short-edge notch on Android 9–14. `shortEdges` is enough here because phone camera cutouts sit on a short edge, which is the left or right side in landscape; `always` is only needed for long-edge cutouts, and no target device has one. targetSdk is 36: on Android 15+ the system already treats default and `shortEdges` as `always` for edge-to-edge apps. So the XML change fixes older devices, and the Flutter changes fix the strip on all devices. Before them, the rail's `SafeArea` sat outside the rail colour, so a 48dp strip showed `background` next to the white rail, and a right-side cutout put the body under the notch.
- Portrait and the status/nav bar colours are unchanged. Every change touches only the left and right insets, which are zero in portrait.
- Sheets and dialogs needed no change. `showAdaptiveSheet` and `AdaptiveSheetPage` already use `useSafeArea: true`, and `showDialog` / `DialogRoute` default to `useSafeArea: true`. Splash, `AuthLayout` (sign-in/MPIN), members, legal and similar screens already use `Scaffold(body: SafeArea(...))`, so the scaffold `background` already paints under the inset. The bottom bars of contract detail, create contract, rollover and reports already put `SafeArea` inside their surface `DecoratedBox`.

Known limitations:
- I did not check on a device: no emulator was running (`adb devices` was empty).
- At 915×412 (phone landscape), the Borrowers tab's `borrower_list_pane.dart` Column overflows by 12px at the bottom. This happens with or without an inset, so the cutout change did not cause it. I left it alone because that file belongs to Task 35. The borrower cutout tests use a tablet landscape size for now.
- `AdaptiveScaffold` assumes LTR, with the rail on the left; the app's locale is en_IN.

**kani-orchestrator:role-ui-team — Task 35 Borrower contact + location:**

Files created/modified:
- `lib/core/location/location_service.dart` (+ `.g.dart`): new. It has a sealed `LocationResult` with five cases: `LocationFix(lat, lng, accuracyM)`, `LocationDenied`, `LocationDeniedForever`, `LocationServicesOff` and `LocationTimeout`. The `LocationService` interface also has `openAppSettings` and `openLocationSettings`. `GeolocatorLocationService` takes an injectable `GeolocatorPlatform` and uses `AndroidSettings(accuracy: high, timeLimit: 45 s)`, plus a 5 s Dart-side grace timeout. It never throws. `locationServiceProvider` is keepAlive.
- `lib/core/platform/maps_launcher.dart` (+ `.g.dart`): new. `MapsLauncher.directions(lat, lng)` opens `https://www.google.com/maps/dir/?api=1&destination=lat,lng` as an external application and falls back to `geo:lat,lng?q=lat,lng`. The launch function is injectable, and `mapsLauncherProvider` provides it.
- `lib/core/widgets/phone_field.dart`: adds `onPickContact`, a trailing 48 dp `contacts_outlined` `IconButton` with the tooltip and semantics label "Pick from contacts" and key `phone_pick_contact`. Also adds an `autovalidateMode` override.
- `lib/features/borrowers/data/borrower_repository.dart`:
  - `createBorrower(location:)`;
  - `updateBorrower(location:, clearLocation:)`, which writes `location` only when it changed, uses `FieldValue.delete()` to clear it, and adds "Location" to the `borrowerEdited` diff;
  - new `setBorrowerLocation`: one batch with `update({location | delete, updatedAt})` plus one `borrowerLocationSet` activity. Nothing is written for a no-op;
  - `locationValue()` returns the map with a `Timestamp` `capturedAt`.
- `lib/features/borrowers/application/borrower_providers.dart`: `BorrowerActions` gains a `location` parameter on create and update, plus `captureLocation()`, `setLocation()`, `openAppSettings()` and `openLocationSettings()`. `captureLocation()` returns `LocationCapture(result, location)` and stamps the location with the current uid and name, using `capturedAt = istInstantFromWall(clock.nowIst())`.
- `lib/features/borrowers/presentation/location_copy.dart`: new. Holds all the location copy, the IST capture time ("Captured 7 Nov 2023, 10:00") and the profile summary ("Saved 1 Nov 2023 · ±9 m · by Kumar").
- `lib/features/borrowers/presentation/widgets/location_capture_field.dart`: new. `LocationCaptureField` shows one of these states:
  - Use my current location;
  - busy;
  - "Location captured · ±N m" with the time;
  - the low-accuracy warning, still savable;
  - a failure message for denied, deniedForever (+ Open settings), servicesOff (+ Open location settings) or timeout.

  It also has Try again, Recapture and Clear.
- `lib/features/borrowers/presentation/widgets/location_notice.dart`: new. An icon + text status line, so colour is never the only signal.
- `lib/features/borrowers/presentation/widgets/borrower_location_row.dart`: new. `BorrowerLocationRow` shows the summary or "No location saved", the low-accuracy warning, **Directions**, and Set location / Update location for every member. A failed capture shows a snackbar with Open settings, Open location settings or Try again.
- `lib/features/borrowers/presentation/widgets/borrower_form.dart`: wires the contact picker and the `LocationCaptureField`. Adds `BorrowerForm.pickedPhoneText` and `BorrowerCopy.contactUnreadable`.
- `lib/features/borrowers/presentation/widgets/borrower_profile_view.dart`: adds the Location row under the header.
- `lib/features/borrowers/presentation/widgets/borrower_list_pane.dart` (Task 40 follow-up): the pane is now a single `CustomScrollView`, with the header, search and chips as slivers and the rows in a `SliverList`. Empty, error and loading states use `SliverFillRemaining`. The title row is a `Wrap`. This fixes the 12 px bottom overflow at 915×412, and a 22 px horizontal title-row overflow at 1.3×.
- Tests:
  - `test/core/location/location_service_test.dart` (11);
  - `test/core/platform/maps_launcher_test.dart` (4);
  - `test/features/borrowers/borrower_location_repository_test.dart` (11, `fake_cloud_firestore`);
  - `test/features/borrowers/borrower_contact_location_test.dart` (26 widget tests at 400/1200, and at 360/1200 × 1.3);
  - `test/responsive/landscape_cutout_test.dart`: Borrowers at phone landscape 915×412 with left and right cutouts, and 915×412 at 1.3×.

Key decisions:
- **Picked number:**
  - The field is set via `controller.value`, which bypasses `IndianMobileInputFormatter`. The text is `nationalDisplay(toE164(raw))` when valid.
  - Otherwise it is the **raw number as stored** (trimmed), not the stripped digits. Raw digits could validate as a different number: `98450 12890 ext` → `9845012890`. The raw text always fails `toE164`, so the error is guaranteed.
  - The phone field then switches to `AutovalidateMode.always`, so the error shows straight away.
- **Contact name:** the name is clipped to `BorrowerValidators.nameMax`, and set only when the name field is empty after trimming.
- **Picker errors:** any exception from the picker shows the snackbar "Couldn't read that contact. Try again or type the number." This covers every `ContactPickerErrorCode` and anything unexpected.
- **Who builds the location:** the actions layer builds `BorrowerLocation`, not the widget, so `capturedBy` is always the writer's uid (a rules requirement) and the time comes from the injectable `Clock`.
  - `capturedAt` uses `istInstantFromWall`, which doesn't depend on the device time zone.
  - The repository's own `updatedAt` keeps its existing `nowIst().toUtc()` pattern.
- **Location writes from each place:**
  - **Profile Set/Update** writes through `setBorrowerLocation` and the `borrowerLocationSet` activity (any member).
  - **The owner's form** writes the location inside the existing create or update batch. The change appears in `borrowerAdded` / `borrowerEdited` ("Location: none → set (±N m)"), so a form save is still one activity entry.
- **Profile capture:** a fix saves immediately. If it is poor, the snackbar appends "Low accuracy (±N m). Try again for a better fix." and the row keeps a warning line. The profile has no Clear; clearing is in the owner's edit form.
- **Failure mapping:** a platform failure that isn't a permission or services error maps to `LocationTimeout`, which shows "Couldn't get a GPS fix…". `unableToDetermine` maps to denied.
- **List pane:** the search field and chips now scroll away with the rows rather than staying pinned. Only a single scroll view survives short landscape heights at 1.3× without fixed-extent headers.

Known limitations:
- **Device checks are still needed** (no emulator available):
  - pick a contact, cancel, a contact with no name, and a contact with several numbers;
  - rotate a tablet mid-pick and confirm the snackbar appears with no crash;
  - the first location permission prompt (while-in-use), denied → deniedForever → Open settings, and GPS off → Open location settings;
  - an indoor fix and the timeout;
  - Directions with Google Maps installed and with it disabled (the `geo:` fallback);
  - the collector's Set location against the deployed rules.
- No Android 11+ `<queries>` entry was added for `geo:`/https intents. `launchUrl` with an external application works without one; only `canLaunchUrl` needs it, and it isn't used.
- flutter analyze: clean. flutter test: 1809 passed, including Task 40's tests (baseline 1747).

**Module Lead — Sprint 10b Review (attempt 1):**
Date: 2026-12-02

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- No critical issues.
- **`setBorrowerLocation`** is one 2-op `WriteBatch`: the borrower `update({location | FieldValue.delete(), updatedAt})` plus the `borrowerLocationSet` activity. A no-op writes nothing. This matches the deployed member-location rule (`onlyChanged(['location', 'updatedAt'])`).
- **Role gating:** the profile Location row's Set/Update action is shown to any member (`currentRoleProvider != null`). Edit borrower stays behind `isOwner`. Both mirror the rules.
- **Code hygiene:** no `DateTime.now()`, hex colours or literal font sizes in the new borrower, location or platform code.
- **Accepted decision (Task 35):** an invalid picked number fills the field with the contact's raw text, not just its digits, so that the validation error always shows. Stripping to digits could silently form a different valid-looking number.
- **Accepted UX change (Task 35, from the Task 40 overflow finding):** the borrower list header, search box and filter chips now scroll with the rows instead of staying pinned. This fixes the 12 px overflow at 915×412 and a 22 px sideways overflow at 1.3× text. Check it on the device; if pinned search is wanted, a `SliverPersistentHeader` follow-up can restore it.
- **Task 40:** the root cause is confirmed: the cutout mode was missing on `NormalTheme`, plus the rail SafeArea sat outside the rail colour on Android 15+. The rail and body inset handling in `adaptive_scaffold.dart` is centralised, with no per-screen `MediaQuery` maths, per CLAUDE.md.
- **No emulator or device check yet** for either task. The device checklist goes to the human gate.

**Tester — Sprint 10b Results (attempt 1):**
Date: 2026-12-03. `flutter analyze`: clean. `flutter test`: 1811 passed, 0 failed (1809 from the team plus 2 tester tests in `test/features/borrowers/sprint10b_tester_test.dart`). No production code changed. No rules changes, so `firebase npm test` was not rerun; the existing `sprint10_attachments.test.js` borrower-location cases already cover owner create/full update with a location, a collector location-only update, and capturedBy = caller. **Device checks were not possible:** `adb devices` listed no device or emulator.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Task 35: the contacts button in the phone field (≥ 48 dp, tooltip/semantics "Pick from contacts") fills `098450 12890` as `98450 12890`, fills an empty name, runs the duplicate warning, and saves as `+919123456780` (400 and 1200 wide) | happy | Fill, normalise, warn, save as E.164 | As expected (`borrower_contact_location_test`) | pass |
| 2 | Task 35: picked forms `+91 98450 12890`, `098450 12890`, `9845012890`, `0091-98450-12890`, `98450-12890` | edge | All give `98450 12890` | As expected (`pickedPhoneText` test; the input formatter is bypassed) | pass |
| 3 | Task 35: a typed name is not overwritten; cancel is a no-op; an invalid picked number (`+44 …`) fills the field and shows the validation error | edge | Name kept, field unchanged on cancel, error shown | As expected | pass |
| 4 | Task 35: every picker error code (`no_activity`, `query_failed`, invalid reply) | failure | "Couldn't read that contact…" snackbar, no crash, field empty | As expected | pass |
| 5 | Task 35: no READ_CONTACTS, CAMERA, storage or background-location permission in the merged release manifest (`dart run tool/check_manifest_permissions.dart`) | edge | Clean; FINE/COARSE location present | "OK: no forbidden permissions; location permissions present." | pass |
| 6 | Task 35: `LocationService` maps a fix (high accuracy, 45 s limit), denied → ask once, deniedForever, services off (no prompt), and platform errors/hang → timeout; it never throws | happy/failure | Sealed results, no throw | As expected (`location_service_test`, 11 tests) | pass |
| 7 | Task 35: form capture shows "Location captured · ±N m" plus the capture time and saves with the borrower; > 100 m warns but still saves (100 m is not poor, 101 m is); each failure shows its message (deniedForever → Open settings, services off → Open location settings); Clear in edit removes it | happy/edge/failure | As per the ACs | As expected (widget and model tests) | pass |
| 8 | Task 35: the profile Location row shows "No location saved" with Set location; Directions opens `google.com/maps/dir/?api=1&destination=lat,lng` externally and falls back to `geo:` | happy/failure | As per the ACs | As expected (`maps_launcher_test`, profile widget tests) | pass |
| 9 | Task 35: a collector sees Set location but no Edit borrower; `setBorrowerLocation` is one batch with exactly one `borrowerLocationSet` entry; nothing is written for a no-op | happy/edge | Location-only write; one activity entry | As expected (repository tests, rules tests `sprint10_attachments`) | pass |
| 10 | Tester: an owner form edit after a Firestore round trip, where the stored location was captured by a collector and the form passes the loaded location back | edge | No Location change, `capturedBy` stays the collector (deployed rule `l == prev`), activity has only Name | As expected | pass |
| 11 | Tester: `borrowerLocationSet` (set, replace, clear) and `borrowerEdited` with a location have no raw coordinates in the feed summary or the stored JSON | edge | Only "none → set (±12 m)", "updated (±150 m)", "removed" | As expected | pass |
| 12 | Task 35: 1.3× text scale at 360 and 1200 wide on the form states and the profile row; borrower list at 915×412 (single `CustomScrollView`) | edge | No overflow | As expected | pass |
| 13 | Task 40: `NormalTheme` sets `windowLayoutInDisplayCutoutMode=shortEdges` in `values`, `values-night`, `values-v31` and `values-night-v31` | happy | Present in all 4 | Present in all 4 | pass |
| 14 | Task 40: left and right 48 dp cutout at 560×360, 915×412 and 1280×800 (Dashboard and Borrowers list-detail) | edge | Rail and content offset ≥ 48; scaffold background spans from x = 0; app bar not double-inset | As expected (`landscape_cutout_test`) | pass |
| 15 | Task 40: portrait without insets | failure (regression) | Unchanged | Unchanged | pass |
| 16 | On-device checklist (picker with no permission prompt, airplane-mode GPS, Maps, collector against the deployed rules, both landscape rotations on a cutout phone, tablet rotation mid-pick) | happy | Verified on a device | **Not run:** no device or emulator attached. Carried to the human gate. | n/a |

**Bugs Found:** None.

**Sprint Test Summary:** 15 passed, 0 failed (plus 1 device checklist not run, carried to the human gate). The full suite has 1811 tests and 0 failures.

**Human verification (2026-12-03):** the user approved Sprint 10b.

### Sprint 10c
**Sprint Goal:** See Section 3, row 10c: attachments on payments (while recording and later), contracts and borrowers. Files go through the offline upload outbox. Also: viewer, share, owner remove, and others' "Waiting for upload" state.

**kani-orchestrator:role-ui-team — Task 36 Attachment data + outbox:**

Files created/modified:
- `lib/core/sync/attachment_outbox.dart` (new): `AttachmentOutbox`, the per-uid persistent upload queue. It has an atomic manifest (temp file + rename), `enqueueAll` / `discard` / `retry` / `wake` / `kick` / `process`, serialised processing, the server-existence precheck, backoff with an armed timer, the failed state, and `items` / `changes` / `statusOf` / `pendingCount` / `localFile`. The file also holds the `StorageGateway` interface, `StorageGatewayException`, `RemoteAttachmentState`, `OutboxFile`, `OutboxEntry`, `OutboxPhase` and `OutboxItemStatus`.
- `lib/domain/attachments/prepared_attachment.dart` (new, pure Dart): `AttachmentSource`, `PickedAttachmentFile` (picker output) and `PreparedAttachment` (validated and processed, with a client uuid that becomes the doc id and Storage name; `withCaption`).
- `lib/features/attachments/data/attachment_repository.dart` (new):
  - `AttachmentParent.transaction/contract/borrower`;
  - `watchForContract` / `watchForBorrower` (active only, ordered by `clientCreatedAt`);
  - static `buildDoc` / `validateFiles`, and `docOp`;
  - `addAttachments` (n docs + 1 `attachmentAdded`, one batch);
  - `remove` (owner; the update + 1 `attachmentRemoved`, one batch);
  - `markUploaded`, `remoteState`.
- `lib/features/attachments/data/firebase_storage_gateway.dart` (new): `FirebaseStorageGateway`, which runs `putFile` with `SettableMetadata(contentType, customMetadata {cid, attachmentId})`, `getMetadata` as the existence check, `writeToFile`, and maps Firebase codes to `StorageGatewayException`.
- `lib/features/attachments/data/image_compressor.dart` (new): the injectable `ImageCompressor`, its `FlutterImageCompressor` implementation (JPEG q80, EXIF stripped, long edge ≤ 1600 px) and the `shortEdgeTarget` helper.
- `lib/features/attachments/data/attachment_preparer.dart` (new): `AttachmentPreparer.prepare` checks the type, compresses photos into a staging dir, checks the size cap, the 10 cap and the caption, and names photos `Photo yyyy-MM-dd HH:mm.jpg`. Errors are `ValidationFailure`s carrying inline copy. `discard` deletes the staging files.
- `lib/features/attachments/data/attachment_file_cache.dart` (new): `AttachmentFileCache` with `localFile` and `open`. `open` looks in the outbox, then `attachment_cache/{id}`, then downloads with `writeToFile` (via `.part` + rename). It returns `AttachmentFileReady(file)` or `AttachmentFileMissing(notUploadedYet | offline)`.
- `lib/features/attachments/application/attachment_commit.dart` (new): `commitWithAttachments`. It enqueues first (copy + manifest), then commits. A copy failure writes nothing; a commit failure discards the queued files. On success it deletes the staging copies and kicks the outbox.
- `lib/features/attachments/application/attachment_providers.dart` (new): the providers, `AttachmentActions`, `AttachmentOutboxRunner` (the triggers), `attachmentsByParent`, `runWithAttachments` and `pendingUploadsWarning`.
- `lib/features/payments/data/payment_repository.dart`:
  - `RecordPaymentCommand.attachments` and `ReversePaymentCommand.attachments` (`List<PreparedAttachment>`, ≤ 10);
  - one doc op per file in the **primary** chunk;
  - `meta.attachments` on `paymentRecorded` / `paymentReversed`.
- `lib/features/payments/application/payment_providers.dart`: `PaymentActions.record` / `reverse` take `attachments` and run through `runWithAttachments`.
- `lib/app.dart`: listens to `attachmentOutboxRunnerProvider`. That starts the outbox once the uid and the active company resolve, and re-runs it on connectivity regained and on `AppLifecycleState.resumed`.
- `lib/features/settings/presentation/screens/delete_account_screen.dart`: a "n files have not uploaded yet" warning card (`delete_pending_uploads`, amber tint, icon and label). It is a warning only, and deletion stays possible.
- Tests:
  - `test/core/sync/attachment_outbox_test.dart` (19 tests) and `outbox_test_support.dart` (fake `StorageGateway`, fake timer);
  - `test/features/attachments/attachment_write_paths_test.dart` (15);
  - `test/features/attachments/attachment_files_test.dart` (13);
  - `test/features/attachments/outbox_runner_test.dart` (1);
  - 2 new cases in `test/features/settings/delete_account_test.dart`.

Key decisions:
- **The core/data split keeps CLAUDE.md's rule:** the outbox in `core/sync` touches only `dart:io` and the `StorageGateway` interface. All Firebase calls, Storage and the Firestore status update / server get, live in `features/attachments/data`.
- **Two steps: prepare, then enqueue.** `prepare` (compress and validate, at pick time) gives the picker sheet inline errors without touching the outbox, so cancelling the sheet leaves no queued orphans. The outbox copy happens in `commitWithAttachments`, right before the batch. That is the order the design specifies: copy, then manifest, then commit.
- **The "right after enqueue" trigger fires after the commit call returns**, not between copy and commit. The doc is then at least in the local queue, which saves a guaranteed 30 s deferral.
- **Server precheck states:**
  - `pending` → upload;
  - `uploaded` → finish without uploading;
  - `localOnly` (still in the offline queue) or `absent` → deferred (not a failure; counters kept);
  - `absent` for longer than `orphanAfter` (1 h) → dropped with its file. That covers an app killed between the copy and the commit, or a rejected batch.
- **Storage refuses overwrites,** so after a successful `putFile` the entry persists `fileUploaded: true`, and a retry only re-runs the status update. If a crash lost that flag, a permission-denied upload is checked with `objectExists` and then treated as uploaded.
- **Backoff uses `OutboxRetryState`** (Sprint 10). A single timer is armed for the earliest `nextAttemptAt`. `wake()` (connectivity regained) makes backed-off, non-failed entries due at once and keeps the counters. A queued file whose bytes are lost becomes failed with `lastError: file-missing`.
- **`AttachmentRepository.remove` rejects non-owners** with `PermissionDeniedFailure`. This mirrors the rules.
- **`createdByName` / `removedByName` are clipped to 80** and the reason is trimmed (≤ 200). Optional fields are omitted, never null, through the model's `includeIfNull: false` and the null-aware map entry for `removeReason`.
- **Provider errors don't surface:** `attachmentDirsProvider`, `attachmentOutboxProvider` and `attachmentFileCacheProvider` use `retry: noRetry`. In widget tests without `path_provider`, the outbox resolves to an error, the runner stays idle and `pendingUploadCount` is 0.

**API for Task 37** (`features/attachments/application/attachment_providers.dart`, which re-exports the types it needs):
- `attachmentActionsProvider` → `AttachmentActions`:
  - `Future<PreparedAttachment> prepare(PickedAttachmentFile file, {String? caption, int activeCount = 0})`. Throws `ValidationFailure`; show its `.message` inline.
  - `Future<void> discardPrepared(Iterable<PreparedAttachment>)`. Call it when the sheet is cancelled.
  - `Future<WriteOutcome> add({required AttachmentParent parent, required List<PreparedAttachment> files, required int activeCount})`. This is the add-later path.
  - `Future<WriteOutcome> remove({required Attachment attachment, Contract? contract, Borrower? borrower, String? reason})`. Owner only.
  - `Future<void> retry(String attachmentId)`.
  - `Future<AttachmentFileResult> open(Attachment)`. The result is `AttachmentFileReady(file)` or `AttachmentFileMissing(reason)`.
  - `Future<File?> localFile(Attachment)`, for thumbnails.
  - `static int remainingSlots(Iterable<Attachment>)`.
- `paymentActionsProvider.record(..., attachments: List<PreparedAttachment>)` and `.reverse(..., attachments: ...)`.
- `AttachmentParent.transaction(txId:, contract:)`, `.contract(contract)` and `.borrower(borrower)`.
- Streams:
  - `attachmentsForContractProvider(contractId)`: the contract's and its payments' active attachments. Group them with `attachmentsByParent(list)[txId]` for the payment rows.
  - `attachmentsForBorrowerProvider(borrowerId)`.
- `outboxStatusProvider(attachmentId)` → `OutboxItemStatus?`:
  - null means not queued on this phone, so use `Attachment.status` / `createdByName` for the "Waiting for upload from {name}'s phone" state;
  - `.phase` is `waiting`, `uploading` or `failed`;
  - `.isRetrying` and `.nextAttemptAt` are also available.
- `pendingUploadCountProvider` and `outboxItemsProvider`.
- Test seams: override `attachmentDirsProvider`, `storageGatewayProvider` and `imageCompressorProvider`. The fakes are in `test/core/sync/outbox_test_support.dart` and `test/features/attachments/attachment_files_test.dart`.

Known limitations:
- Uploads run only while the process is alive, per the design. There is no WorkManager.
- If `markUploaded` times out (20 s) it is treated as done: the update stays in Firestore's queue. If the server later rejects it, the doc stays `pending` while the file exists in Storage. This is unlikely, because the same uid created the doc.
- A deferral (doc not on the server yet) always waits 30 s, because `OutboxRetryState.deferred` keeps the attempt count. Each check costs one server read while that state lasts.
- `FlutterImageCompressor` was not exercised on a device in this task. It needs a check on an Android phone with HEIC, PNG and large camera photos. The second pass only runs when the first leaves the long edge over 1600.
- Shared files are named by attachment id with no extension, as in the design. Task 37 may need to copy the file to a temp name ending in `.jpg` or `.pdf` before sharing, so receiving apps recognise the type.

**kani-orchestrator:role-ui-team — Task 37 Attachment UI:**

Files created/modified:
- `lib/features/attachments/data/attachment_source_picker.dart` (new) — `AttachmentSourcePicker` interface + `SystemAttachmentSourcePicker` (`image_picker` `ImageSource.camera` / `.gallery`; `FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf'])`, a content-URI pick is copied to a temp file).
- `lib/features/attachments/data/attachment_launcher.dart` (new) — `AttachmentLauncher` + `SystemAttachmentLauncher`: copies the extension-less cached/outbox file to `{temp}/attachment_share/{id}/{fileName}` (`shareFileName` forces `.jpg`/`.pdf`, strips path characters), then `OpenFilex.open(type: 'application/pdf')` or `SharePlus.share(XFile(mimeType))`. Copies older than 1 h are purged on the next open/share.
- `lib/features/attachments/application/attachment_providers.dart` (+ `.g.dart`) — `attachmentSourcePickerProvider`, `attachmentLauncherProvider` (test seams) and `attachmentThumbFileProvider(attachment)` (local file for thumbnails, re-checked when the outbox state changes).
- `lib/features/attachments/presentation/attachment_copy.dart` (new) — all copy (incl. the exact Aadhaar hint, "Waiting for upload from {name}'s phone", "Available when online"), `formatFileSize`, the tile meta line "240 KB · Ravi · 2 Dec 2026, 14:05" (IST).
- `lib/features/attachments/presentation/attachment_flows.dart` (new) — `addAttachmentTo` (picker → `actions.add` → snackbar), `openAttachment` (photo → viewer; PDF → PDF app, else snackbar with a Share action; missing → "Available when online" / "Waiting for upload from …"), `shareAttachment`.
- `lib/features/attachments/presentation/widgets/attachment_picker_sheet.dart` (new) — `showAttachmentPickerSheet` via `showAdaptiveSheet` (bottom sheet / dialog ≤ 560): 3 sources, picked-file row, caption with inline ≤ 80 check, Aadhaar hint on borrower parents, `ValidationFailure.message` inline, cancel/dismiss discards the prepared file.
- `lib/features/attachments/presentation/widgets/attachment_strip.dart` (new) — section title, tabular "n of 10", "+ Add" (disabled at 10 with "Limit reached: 10 files here."), tiles in a card.
- `lib/features/attachments/presentation/widgets/attachment_tile.dart` (new) — 72 dp thumbnail (`cacheWidth: 144`) or PDF tile, name, caption, meta, status pill, menu Open / Share / Remove (owner only).
- `lib/features/attachments/presentation/widgets/attachment_status_pill.dart` (new) — `attachmentUploadView` + pill: Waiting to upload / retrying / Uploading (amber `upcoming` + `cloud_upload_outlined`), Upload failed · Retry (terracotta `overdue` + `error_outline`, ≥ 48 dp tap target → `retry`), others' pending (neutral + `hourglass_empty`), uploaded = none.
- `lib/features/attachments/presentation/widgets/attachment_count_badge.dart` (new) — paperclip + tabular count, semantics "3 attachments".
- `lib/features/attachments/presentation/widgets/remove_attachment_dialog.dart` (new) — confirmation, optional reason (≤ 200), terracotta Remove, inline error.
- `lib/features/attachments/presentation/widgets/pending_attachments_field.dart` (new) — files picked before a payment/reversal is saved: rows with Remove (discards), "Add attachment", counter.
- `lib/features/attachments/presentation/widgets/payment_attachments_sheet.dart` (new) — a payment's attachments (adaptive sheet), plus the reversal's when reversed.
- `lib/features/attachments/presentation/screens/attachment_viewer_screen.dart` (new) — full-screen `InteractiveViewer` (max 5×), Share, Remove (owner), caption + meta; `SafeArea` keeps content out of the cutout while the dark backdrop fills it.
- `lib/features/payments/presentation/screens/record_payment_sheet.dart` — Attachments field above the confirm footer; files go to `record(attachments:)`; discarded on abandon. Hidden while "Settle for less" (waiver close) is on.
- `lib/features/payments/presentation/widgets/reverse_payment_dialog.dart` — the reversal can carry its own files (`reverse(attachments:)`); content now scrolls.
- `lib/features/payments/presentation/widgets/payment_ledger_list.dart` — payment rows: count badge under the amount (payment + its reversal) and a row menu "Attachments (n)".
- `lib/features/contracts/presentation/screens/contract_detail_screen.dart` — watches `attachmentsForContractProvider`, feeds the ledger, opens the payment sheet, adds a loan "Attachments" strip (summary pane on expanded, end of list on compact).
- `lib/features/borrowers/presentation/widgets/borrower_profile_view.dart` — "Attachments" strip at the end of the profile (`attachmentsForBorrowerProvider`).
- `lib/core/theme/app_theme.dart` — tokens `AppColors.viewerBackdrop` / `onViewerBackdrop`, `AppSizes.attachmentThumb = 72`, `attachmentThumbCacheWidth = 144`, `viewerMaxScale = 5`.
- `lib/core/widgets/status_pill.dart` — optional `maxLines` (default 1) so long attachment statuses wrap in narrow tiles.
- Tests: `test/features/attachments/attachment_ui_test.dart` (42 tests); `test/features/payments/payment_widget_harness.dart` gains `extraOverrides` and `textScale`.

Key decisions:
- **Tiles are rows, not bare thumbnails.** The AC asks for file name, size, who and when beside each thumbnail, plus Share/Remove; a 72 dp thumbnail with a text column and a ≥ 48 dp menu meets that and stays readable at 1.3×. The "strip" is a vertical list in a card.
- **Viewer is an imperative full-screen route** (`Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(fullscreenDialog: true))`, as `activity_screen.dart` already does), not a go_router path: it needs the opened `File` and can be opened from inside the Record Payment / payment sheets, and there is no attachment-by-id provider to rebuild it from a URL. No `app_router.dart` change.
- **Others' pending vs own pending**: when the file is not in this phone's outbox and the doc is `pending`, the user's own file shows "Waiting to upload" (the queue may still be loading, or it is on their other phone); someone else's shows "Waiting for upload from {name}'s phone" (neutral + hourglass, so it is not mistaken for this phone's queue).
- **One file per picker visit**; the payment sheet collects several by reopening it (counter + 10 cap). Add-later writes one batch per pick.
- **Payment rows only** (TxType.payment) get the menu and badge; the badge counts the payment's and its reversal's files. Waivers, disbursements and settlements get none.
- `past_payments_section.dart` `_PaymentRow` was not changed: it lists onboarding *draft* rows that are not saved transactions yet, so there is nothing to attach to. The saved payment rows are in `payment_ledger_list.dart`.
- `activity_visuals.dart` was already done in Sprint 10 (icons `attach_file`, `delete_outline`, `location_on_outlined`; labels "Attachment added", "Attachment removed", "Location saved"); verified by a test, unchanged.
- PDF tile placeholder uses navy on `primarySubtle` (not terracotta) so a PDF is never read as an error.

Known limitations:
- On device, check: camera and gallery intents (no CAMERA permission prompt), the PDF picker (SAF) on Android 13+, opening a PDF with and without a PDF app (the open_filex FileProvider must accept the `cache/attachment_share` path), the share sheet showing the right file name/type in WhatsApp/Gmail, pinch-zoom on a real photo, and the viewer in both landscape rotations on a cutout phone.
- A waiver close ("Settle for less") cannot carry attachments (`closeWithWaiver` takes none); the field is hidden and files can be added to the payment afterwards from the ledger. Files picked before turning the waiver on are discarded when the sheet closes.
- Thumbnails show only for files on this phone (added here, uploaded from here, or opened once); others' photos show a placeholder until opened, by design (no background download).

**Module Lead — Sprint 10c Review (attempt 1):**
Date: 2026-12-03

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- No critical issues.
- **Task 37 uses Task 36's API as documented:**
  - `attachmentActionsProvider`;
  - `paymentActionsProvider.record/reverse(attachments:)`;
  - `attachmentsForContractProvider` / `attachmentsForBorrowerProvider`;
  - `outboxStatusProvider`.
- **Owner-only remove is enforced at three layers:** the UI (strip and viewer via `currentRoleProvider`), the repository (`actor.role != Role.owner` throws), and the deployed rules.
- **Code hygiene:** no hex colours or literal font sizes. New tokens were added for the thumbnail, decode width, viewer backdrop and max zoom. The only `DateTime.now` is the injectable default in `SystemAttachmentLauncher`. It is used for the temp-copy age cut-off in the data layer, not for a civil date, so it is accepted under CLAUDE.md (domain and UI are clean).
- **Opening PDFs:** `open_filex`'s FileProvider declares `cache-path` / `files-path`, so temp copies under the cache dir open. The device check is still required.
- **Accepted decisions:**
  - the viewer is a plain full-screen route, not a go_router path;
  - attachments are hidden while "Settle for less" (the waiver close) is on, because the waiver flow can't carry them;
  - `past_payments_section.dart` is untouched (onboarding drafts);
  - outbox orphans are dropped after 1 h;
  - the `fileUploaded` flag prevents a double upload against the no-overwrite Storage rule.
- **Residual risk (Task 36):** if the "uploaded" status update times out (20 s), it is treated as done. A doc could stay `pending` while the file is in Storage. This is low risk, because the same uid wrote the doc. Others would keep seeing "Waiting for upload" for it, so it is noted for the full regression.
- **Not yet run on a device:** image compression (HEIC, PNG, large camera files), PDF picking and opening, the share targets, pinch-zoom, and the viewer in landscape. These go to the human gate.

**Tester — Sprint 10c Results (attempt 1):**
Date: 2026-12-03. Runs: `flutter analyze` clean; `flutter test` 1903 passed, 0 failed; `cd firebase && npm test` 25 files, 797 passed (includes the new `firebase/test/tester_s10c.test.js`, 13 tests). No Android device or emulator was attached (`adb devices` empty), so the device checks in the Section 3 row were **not possible** and stay with the human gate. No production code was changed.

Method for the rules gap: a throwaway Dart test (deleted afterwards) dumped the exact maps that `PaymentRepository` / `AttachmentRepository` write via `fake_cloud_firestore`: the payment + attachments batch, the reversal + attachment batch, add-later for each parent kind, `markUploaded` and owner `remove`. `tester_s10c.test.js` replays those shapes, with optional keys absent and server-time fields as `serverTimestamp()`, against the deployed `firestore.rules` and `storage.rules`.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | T36: collector Record Payment + 2 attachments (captioned JPEG, uncaptioned PDF), exact app shapes: tx + contract `increment` + 2 docs + 1 `paymentRecorded` with `meta.attachments: 2` in one batch | happy | rules allow; no separate `attachmentAdded` | allowed; the dump shows 1 activity doc and the tx has no attachment keys (`attachment_write_paths_test` agrees) | pass |
| 2 | T36: optional fields absent on create | edge | `caption`, `uploadedAt`, `removed*` and (per parent kind) `contractId` / `txId` absent, not null | the dumped docs have none of these keys; the borrower doc has no `contractId` or `txId`, and the contract doc has no `txId` | pass |
| 3 | T36: `txId` / `contractId` presence per parent kind vs the rules | edge | tx: `txId == parentId` and `contractId`; contract: `contractId == parentId`, no `txId`; borrower: neither. Mismatches are denied | app shapes allowed for all 3 kinds (add-later by a collector, with `attachmentAdded` meta); a contract parent with `txId`, a borrower parent with `contractId`, or a tx parent without `txId` are denied | pass |
| 4 | T36: 10-cap | edge | payment + 10 files (13 ops) commits; an 11th, or add-later past 10, is rejected client-side with nothing written | 10-file batch allowed by the rules; `RecordPaymentCommand` > 10 and `addAttachments(activeCount: 9, 2 files)` throw `ValidationFailure` with no batch sent; the picker and strip disable Add at 10 ("Limit reached: 10 files here.") | pass |
| 5 | T36: caption ≤ 80 | failure | 81 characters rejected inline and by the rules; 80 accepted | the preparer and `validateFiles` reject 81; a rules batch with an 81-character caption fails as a whole, and one with 80 succeeds; the widget test shows the inline flag | pass |
| 6 | T36: size caps after compression | failure | PDF > 10 MB and image > 3 MB after compression are rejected; exactly at the cap is allowed | `AttachmentPreparer` checks the compressed size (and deletes the staging file); the rules deny metadata at 3 145 729 B for an image and 10 485 761 B for a PDF, and allow exactly 3 145 728 / 10 485 760 | pass |
| 7 | T36: copy failure writes nothing; a commit failure drops the queued files | failure | no batch; a clear message | `commitWithAttachments` turns `OutboxCopyException` into `ValidationFailure`, and the commit never runs (tests: "a copy failure writes nothing", "a rejected commit drops the queued files again", outbox "a copy failure queues nothing") | pass |
| 8 | T36: owner reversal carries its own attachment (`paymentReversed` `meta.attachments: 1`); a collector reversal with an attachment | happy/failure | owner allowed; collector denied | owner allowed; collector denied | pass |
| 9 | T36: `markUploaded` exact map `{status:'uploaded', uploadedAt: serverTimestamp}` | happy | the creator (collector) is allowed once; the owner on the collector's file and a second mark are denied | as expected | pass |
| 10 | T36: owner remove exact map (+ `removeReason` only when non-blank) + `attachmentRemoved` activity (reason, meta attachmentId/fileName/parentKind) | happy/auth | owner allowed with or without a reason; collector denied; a second remove denied; the repository refuses a collector first | as expected (rules and `attachment_write_paths_test`) | pass |
| 11 | T36: outbox server-existence precheck + no-overwrite Storage | edge | an upload before the doc is on the server is denied; doc → upload → mark works; a re-upload, while still pending (the lost `fileUploaded` case) or after the mark, is denied; another member cannot upload someone else's file | all as expected against the Storage emulator. The outbox defers `absent` / `localOnly` without counting a failure, drops `absent` after 1 h, and treats permission-denied + `objectExists` as already uploaded (outbox tests) | pass |
| 12 | T37: picker sources + borrower Aadhaar hint | happy | camera, gallery and PDF each attach; the borrower picker shows the exact masked-Aadhaar sentence; no CAMERA or storage permission | widget tests per source at compact and expanded widths; the hint string matches the AC verbatim; the manifest strips READ/WRITE_EXTERNAL_STORAGE and READ_MEDIA_*, and declares no CAMERA | pass |
| 13 | T37: status pills (Waiting to upload / Uploading / retrying / Upload failed · Retry / others' "Waiting for upload from {name}'s phone" / "Available when online") | edge | colour + icon + label for each; Retry ≥ 48 dp; no overflow at 1.3× | covered by `attachment_ui_test` (every state maps to a view; 1.3× phone test; Retry calls `retry`) | pass |
| 14 | T37: collector has no Remove; owner remove dialog with an optional reason | auth | Remove hidden for the collector (tile and viewer); owner confirms | widget tests pass; the repository and rules also refuse a collector | pass |
| 15 | T37: Record Payment sheet / reversal dialog / ledger badge / contract and borrower strips at compact + expanded and 1.3× | happy | the files ride in `record(attachments:)`; the paperclip count shows on payment rows; the strips render; the tablet shows a dialog | widget tests pass (ledger rows, borrower profile, payment sheet at 1.3×) | pass |
| 16 | T37: PDF open with no viewer app → Share offered; offline uncached → "Available when online" | failure | a message with a Share action; no crash | widget tests pass (with fakes). The real `open_filex`, share targets, compression and pinch-zoom are **not device-verified**, because no device was attached | pass (fake) |

**Bugs Found:** none.

Notes for the human gate / full regression:
- Every check in the Section 3 row still needs a device run: airplane-mode record, force-close and reopen, the second device's "Waiting for upload", the 12 MB PDF on a real picker, HEIC/PNG compression, the PDF viewer, the share sheet, and the tablet dialog.
- The rules accept an explicit `null` for optional keys (`get(f, null)`). The app never writes null, so this is not a bug.
- Residual risk carried from the Module Lead review: the 20 s `markUploaded` timeout is treated as done.

**Sprint Test Summary:** 16 passed, 0 failed (plus 13 new rules tests in `firebase/test/tester_s10c.test.js`, all passing).

**Human verification (2026-12-03):** the user approved Sprint 10c.

### Sprint 10d
**Sprint Goal:** See Section 3, row 10d: an Attachments count in the Excel Collections sheet and a marker in the PDF, with totals unchanged. Also the privacy policy (web and in-app), Data safety §8a and the listing copy, covering photos, files, precise location and the contact picker. The policy must say that files are stored in the US (us-east1).

**kani-orchestrator:role-ui-team — Task 38 Reports attachment column:**

Files created/modified:
- `lib/domain/reports/report_model.dart` — `ReportData.transactionAttachments` (Q4 rows), `CollectionItem.attachmentCount` and `DayTotal.attachmentCount` (both default 0).
- `lib/domain/reports/report_builder.dart` — `countTransactionAttachments()` (per `txId`, skips removed, non-transaction parents and duplicate ids); each itemised payment/reversal gets its own tx's count; day totals sum them. Money totals untouched.
- `lib/features/reports/data/report_repository.dart` — Q4 `attachments.where(parentKind == 'transaction').where(removed == false)` runs in parallel with Q1–Q3 inside `fetch`, so it shares the server-first / cache fallback and the `complete: false` ("may be incomplete") flag.
- `lib/features/reports/data/xlsx_report_renderer.dart` — numeric "Attachments" column (I) on the itemised Collections sheet.
- `lib/features/reports/data/pdf_report_renderer.dart` — narrow numeric "Files" column on the "Collections by day" table (count per day, total = all items' files).
- Tests: `test/domain/reports/report_builder_test.dart` (4 new: excludes removed/duplicates/contract parents, reversal counts its own, day sums, totals unchanged), `test/features/reports/report_repository_test.dart` (Q4 scoping + offline carries Q4), `xlsx_report_renderer_test.dart` (column I numeric and equals the model), `pdf_report_renderer_test.dart` (no bundled PDF font has U+1F4CE), fixtures `txAttachment()` + attachments added to `report_sample.dart` so the PDF == XLSX == preview parity tests run with attachments present.

Key decisions:
- The PDF has no itemised payments table (only by-mode and by-day), so the column sits on "Collections by day" rather than adding a new long table.
- No paperclip glyph: Inter/PJS static PDF fonts lack U+1F4CE (asserted by a test), so the PDF header is "Files" with a plain number; no tofu.
- Builder also filters `removed`/parentKind defensively, even though Q4 already filters, so a cached stale row can never inflate a count.

Known limitations:
- Q4 reads every active transaction attachment of the company (about 300 bytes each), not just the range's; chunked `txId in` scoping is the noted later optimisation.
- The in-app Reports preview does not show attachment counts (not in scope).

**kani-orchestrator:role-ui-team — Task 39 Content:**

Files created/modified:
- `firebase/hosting/public/privacy/index.html` — new sections "Attachments (photos and documents)", "Borrower location", "Contacts"; storage regions (Firestore asia-south1, files in Cloud Storage us-east1); retention and account-deletion wording for attachments; "Last updated: 3 December 2026".
- `lib/features/settings/presentation/screens/legal_screen.dart` — `privacySections` rewritten so its 15 headings equal the hosted page's `<h2>`s in order; new `privacyLastUpdated` constant shown as "Last updated 3 December 2026" (tabular, textSecondary) at the top of the in-app privacy page only.
- `test/features/settings/privacy_parity_test.dart` — NEW parity test (Task 30 never landed, so there was none): headings == `<h2>`s, same last-updated date, both copies state asia-south1, us-east1, Cloud Storage, "Use my current location", no contact-book reading, masked Aadhaar.
- `firebase/hosting/public/delete-account/index.html` — "What is kept" adds attached files and saved locations (with the adder's name); notes un-uploaded files never reach the company (the app warns); date updated.
- `docs/play-publishing-checklist.md` — §4 listing bullets (receipts and documents; borrower directions) + screenshot guidance; §5 date/parity note; §8 IARC location note; §8a Photos, Files and docs, Precise location rows, Phone number contact-picker note, encryption/storage lines, fixed "Not collected" line; §9 deploy order (bucket → rules+storage → hosting → build); §10 rules step now covers Storage rules.
- `CLAUDE.md` — Firestore & offline rules: AttachmentOutbox/StorageGateway only, metadata in the action's batch, soft-remove, transactions immutable, storage.rules deployed with Firestore rules.

Key decisions:
- Aligned the in-app headings to the richer hosted page (15 sections) rather than trimming the page; the in-app "Deleting your account" section was folded into "Your rights and choices".
- No permission claims beyond the manifest: the app holds only location (fine+coarse) and notification permissions; photos, files and contacts come via system pickers, which the policy says. §8a tells the owner to also tick Approximate location if the Console asks (coarse is declared).
- Did not claim queued files are wiped on account deletion (not verified); the copy says they never reach the company and that the app warns first.

Known limitations:
- Hosting is not redeployed (per instructions); §9 step 3 tracks it.
- Task 30's other item (the ActivityWriter rule in CLAUDE.md) was not part of this task and is still not in CLAUDE.md.

**Module Lead — Sprint 10d Review (attempt 1):**
Date: 2026-12-03

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- No critical issues.
- **Task 38:**
  - Q4 runs inside `fetch()` beside Q1–Q3, so it shares the server-first read and cache fallback, and the "may be incomplete" flag is preserved.
  - Counts exclude removed files and non-transaction parents.
  - Money totals are unchanged: the parity tests now run with attachments present.
  - The PDF shows the count in a "Files" column on "Collections by day", because the PDF has no itemised table. This deviation is accepted.
  - The bundled fonts have no paperclip glyph (a test covers this), so the PDF shows plain numbers and no tofu box.
- **Task 39:**
  - **Privacy wording checked against the shipped behaviour:**
    - us-east1 for files and asia-south1 for everything else;
    - on-tap, while-in-use location only;
    - no contact-book read, with the single-contact picker;
    - masked-Aadhaar guidance;
    - soft-remove retention.
  - The `privacySections` headings were aligned to the hosted page, and the delete-account page was updated (accepted scope extension).
  - **CLAUDE.md** has 4 attachment bullets that match the design.
  - **Parity test:** it was planned in Task 30 but never shipped, and now exists as `test/features/settings/privacy_parity_test.dart`.
- **Open items (not 10d defects):**
  - Redeploy hosting (privacy + delete-account pages) before submitting the Data safety form.
  - Task 30's `ActivityWriter` CLAUDE.md rule is still missing (Sprint 9e scope).
  - If the Play Console asks, declare Approximate location too, because the manifest requests coarse location alongside fine.

**Tester — Sprint 10d Results (attempt 1):**
Date: 2026-12-03. `flutter analyze`: no issues. `flutter test`: 1913 passed, 0 failed. No production code or content changed by the Tester; nothing deployed or committed.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | XLSX Collections sheet has an "Attachments" column per itemised payment/reversal | happy | Column I header "Attachments", numeric cell = `CollectionItem.attachmentCount` | `xlsx_report_renderer.dart` writes `_n(i.attachmentCount)` (`XlsxCell.number`) in column I; renderer test asserts numeric and equal to model | pass |
| 2 | Removed, duplicate and non-transaction attachments are not counted | edge | Only active `parentKind == transaction` rows, each id once | `countTransactionAttachments` skips `removed`, non-transaction parents and repeated ids; Q4 also filters `removed == false`. Create rule requires `removed == false` and the model always serialises it, so the equality query matches every active doc | pass |
| 3 | A reversal counts its own attachments, not the original payment's | edge | Reversal item count keyed by the reversal's own tx id | `_addCash` looks up `attachmentsByTx[t.id]` for both kinds; builder test covers it | pass |
| 4 | Q4 offline / server failure | failure | Falls back to cache with Q1–Q3, keeps `complete: false`; permission-denied rethrown | `load()` catches `FirebaseException`, re-runs `fetch` (incl. Q4) on `Source.cache`, carries `transactionAttachments`, sets `complete: false`; repository test covers it | pass |
| 5 | PDF shows a marker/count without tofu | happy | Readable count column, no missing-glyph box | "Files" text header + plain integers on "Collections by day" (PDF has no itemised table, accepted deviation); test asserts bundled fonts lack U+1F4CE so no glyph is used | pass |
| 6 | Report totals unchanged with attachments present | happy | PDF == XLSX == preview money totals | Counts never touch money accumulators; parity tests now run on `report_sample.dart` with attachments and pass; PDF "Files" total = sum of item counts = sum of day counts | pass |
| 7 | Hosted privacy page and in-app `privacySections` have identical headings and date | happy | Same 15 headings in order; same "last updated" | 15 `<h2>`s == 15 `heading`s in order (verified manually and by `privacy_parity_test.dart`); both "3 December 2026" | pass |
| 8 | Storage regions stated accurately | happy | Files in Cloud Storage us-east1 (US); Firestore incl. attachment metadata asia-south1 | Both copies say so in "Where it is stored"; checklist §8a matches; matches Gate 1 superseded answer | pass |
| 9 | Location claims match code | edge | Captured only on tap, while-in-use, never background | Only `captureLocation()` callers are the "Use my current location" field and profile "Set location" row (taps); permission requested lazily in `location_service.dart`; merged manifest has FINE+COARSE, no `ACCESS_BACKGROUND_LOCATION` | pass |
| 10 | Contact picker claims match code; no READ_CONTACTS | failure | System picker for one contact; merged manifest has no READ_CONTACTS | `ContactPickerHandler.kt` uses `ACTION_PICK` on `Phone.CONTENT_URI` (reads only the picked row's number + display name); `gradlew :app:processReleaseManifest` UP-TO-DATE, `dart run tool/check_manifest_permissions.dart` → "OK: no forbidden permissions" (no READ_CONTACTS, CAMERA, storage/media) | pass |
| 11 | "Re-encoding removes embedded GPS" claim | edge | EXIF not kept | `FlutterImageCompressor` calls `compressAndGetFile` without `keepExif` (default false) | pass |
| 12 | Masked Aadhaar, soft-remove retention, account-deletion wording | happy | Accurate against shipped behaviour | Both copies carry masked-Aadhaar guidance; removal "hides, file not deleted" matches soft-remove (`removed: true` update, no delete); delete-account page's "app warns you" matches `_PendingUploadsWarning` in `delete_account_screen.dart` | pass |
| 13 | Checklist §8a rows and "Not collected" line | happy | Photos, Files and docs, Precise location (collected, not shared, required, App functionality); "Not collected" no longer lists location/photos/files | All three rows present under the "collected, not shared, required, App functionality" header; Approximate-location note; "Not collected" now lists contacts (picker note), videos, etc., without location/photos/files | pass |
| 14 | §4 listing copy: bookkeeping positioning, attachments + directions, no banned mock-error phrases | edge | Mentions receipts/documents and directions; none of the CLAUDE.md banned phrases | New bullets "Receipts and documents" and "Borrower directions" present; positioning unchanged. Scan for accruals/SQLite/UPI Verified/UTR/auto-mandate/crypto/hash/borrower SMS: none. Only hit is the pre-existing (HEAD) disclaimer "does not … check credit scores", a denial, not a feature claim | pass |
| 15 | `flutter analyze` | happy | Clean | "No issues found!" | pass |
| 16 | `flutter test` | happy | All pass | 1913 passed, 0 failed | pass |

**Bugs Found:** none.

Observations (not defects):
- Test 14: the full description's "does not … check credit scores" (pre-existing) uses the words §4 itself tells authors to avoid ("credit"). Consider trimming to "does not lend money or move money" before submission if Play review is strict.
- The merged release manifest was audited via a Gradle `processReleaseManifest` run that was UP-TO-DATE (no plugin manifest changes since 2026-12-02); a full `flutter build apk --release` was not run.

**Sprint Test Summary:** 16 passed, 0 failed.

**Human verification (2026-12-03):** the user approved Sprint 10d. Committed and pushed as `d70c890`.

### Sprint 9e
**Sprint Goal:** See Section 3, row 9e. The checklist and the privacy policy (web page and in-app Legal screen, identical headings) describe the activity log and the reports, and the Data safety table lists App activity. The rules, indexes and hosting are deployed. A signed release `.aab` that includes both features builds and is ready for the internal-testing upload. Run 2026-12-03, after Sprints 10–10d, so the content and build also cover attachments, location and the contact picker.

**kani-orchestrator:role-ui-team — Task 30 Content:**

Files created/modified:
- `firebase/hosting/public/privacy/index.html` — new "Activity log and reports" section (owner-only log with who/when, before → after, reasons; collectors cannot read; append-only; on-device PDF/Excel exports via share sheet, nothing uploaded); activity log added to "What we collect", Retention and "Your rights and choices" (entries stay, attributed by name). Date kept 3 December 2026.
- `lib/features/settings/presentation/screens/legal_screen.dart` — `privacySections` mirrors the same heading and facts.
- `firebase/hosting/public/delete-account/index.html` — "What is kept": activity log entries stay with the company, attributed by your name.
- `test/features/settings/privacy_parity_test.dart` — extended (not duplicated): activity/report key facts in both copies, delete-account page mentions activity entries, and a banned mock-copy check on both copies (+3 tests).
- `docs/play-publishing-checklist.md` — §4 short description (79 chars, mentions team activity and reports) and two full-description bullets (Recent activity, Reports); screenshot list adds Recent activity, Reports, attachment and location screens with sample-data rules; mock-error line completed; §5 note updated; §8a adds **App activity → Other actions**, a note that exports are not collected, and "app interaction analytics" in the Not-collected line; §9 deploy order now rules/indexes/storage (done 2026-12-02) → hosting before Data safety → signed `.aab` → internal testing; §10 adds the policy-change order.
- `CLAUDE.md` — "Firestore & offline rules" gains the activity-log rule (`ActivityWriter`, `activity_builder.dart`, immutable, collectors create-only, new types in `ActivityType` + `firestore.rules`).

Key decisions:
- Facts checked against code: `firestore.rules` activity `allow read: if owner(cid)`; `ReportExporter` only hands bytes to `SharePlus` ("nothing is uploaded"); Reports screen and route are owner-only; `AccountRepository` writes `memberLeft` and leaves past entries.
- Listing copy avoids "disbursements" (a report section name) and all lending/credit wording. "Does not lend or move money" was left as is.
- The hosted and in-app texts use identical key phrases so the parity test can assert them literally.

Known limitations:
- The mock-copy scan treats "hash" (the real MPIN salted hash) and "SMS" (only in "never messaged automatically" statements) as accurate copy, not banned wording, so neither is in the test's banned list.

**Release build (Task 17 closing step), 2026-12-03:**
- Version bumped to `1.0.0+3`. Testers had the `+2` test APK, so `+3` installs as an update.
- `flutter build appbundle --release` gave `build/app/outputs/bundle/release/app-release.aab` (57.6 MB). It is signed with the upload key: CN=Kaniarasan, SHA-1 `7C:B4:…:FA:86`, which matches the SHA registered in Firebase.
- **About the "failed to strip debug symbols" message:** Flutter printed it because the Android SDK `cmdline-tools` component is missing, so Flutter could not run its own check. The libraries were in fact stripped: `llvm-readelf -S` on the arm64 `libapp.so`, `libflutter.so` and `libdartjni.so` shows 0 `.debug_*` and 0 `.symtab` sections. To silence the message, install "Android SDK Command-line Tools" from the Android Studio SDK Manager and run `flutter doctor --android-licenses`.

**Module Lead — Sprint 9e Review (attempt 1):**
Date: 2026-12-03

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:** No issues.
- Task 30 checked the activity and report facts against the code: owner-only read of the activity log, exports going only to the share sheet, owner-only Reports.
- The `CLAUDE.md` `ActivityWriter` rule matches the 9b design.
- Task 39's §9 deploy order was replaced rather than duplicated.

**Tester — Sprint 9e Results (attempt 1):**

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | `flutter analyze` + full `flutter test` | happy | Clean; all pass | No issues; 1916 passed | pass |
| 2 | Privacy parity (headings, last-updated, activity/report/attachment/location/contact facts, delete-account mentions activity, no banned phrases) | edge | Parity holds | `privacy_parity_test` passes | pass |
| 3 | Release manifest permissions after the version bump | failure | No forbidden permissions | OK | pass |
| 4 | Signed `.aab` with stripped native libraries | happy | Upload key, no debug sections | SHA-1 matches; 0 debug sections | pass |

**Bugs Found:** none.

**Sprint Test Summary:** 4 passed, 0 failed.

### Emulator verification 2026-12-03 (Sprints 9b, 9c, 9d + spot checks of 10b/10c)
Pixel 9 Pro emulator (Android 16, clock correct), debug build of `5011888`, signed in as the owner of **Kani & Co** against live `microfinance-loan-mgr`. Test data created: borrower **QA Test Borrower** (+91 98765 43210) and **Loan #02** (₹10,000, ₹500 upfront, weekly 4 × ₹2,500), with one ₹2,500 Cash payment and one photo attachment. Sabari's loan #01 was not touched.

| Area | Check | Result |
|---|---|---|
| 9b | Borrower add, borrower edit (2 fields), loan create and payment each wrote exactly one activity entry; no batch was rejected by the deployed rules | pass |
| 9c | Recent activity: Today group with 4 events (actor, role, time, type pill); 1 Dec group; category, date and person filters and Mark all read present | pass |
| 9c | Activity detail: before → after table (Locality Chennai → Tambaram, Notes — → "Sprint 9b edit test"), "Synced Today 14:56", Open borrower | pass (layout finding F3) |
| 9c | Settings → Company name row (owner) | present |
| 9d | This month = 1–3 Dec (3 days); preview Disbursed ₹38,900 (29,400 + 9,500), Collected ₹2,500 (Cash 1); 0 reversed, rolled over and cancelled | pass |
| 9d | Export PDF and Export Excel open the share sheet as `NordicLedger_Kani_Co_2026-12-01_2026-12-03.pdf` / `.xlsx` | pass |
| 10b | Phone typed → `+91 98765 43210`; location prompt is while-in-use only; capture "±5 m"; profile Location row with Directions | pass (finding F2) |
| 10c | Record Payment attachment: system camera opens with no permission prompt; photo compressed to 22 KB; caption; 📎 1 on the ledger row; viewer with Share and Remove (owner) | pass |
| 10c | **Upload to Cloud Storage** | **FAIL (F1)** |

**Findings:**
- **F1 (high, production config) — RESOLVED 2026-12-03 15:30 IST:** the user granted `roles/firebaserules.firestoreServiceAgent` to `service-38863526262@gcp-sa-firebasestorage.iam.gserviceaccount.com`. Retry then uploaded the photo: the attachment doc is now `status: uploaded`, `uploadedAt` 10:00:44Z. Original finding: every Storage request returns 403 Permission denied.** Both `getMetadata` and the upload fail (logcat `StorageException … Code -13021 HttpResult 403`). The attachment doc stays `status: pending`. The same rules pass all 797 emulator tests. Likely cause: the cross-service rules (`firestore.exists` / `firestore.get` in `storage.rules`) need the Cloud Storage for Firebase service agent `service-38863526262@gcp-sa-firebasestorage.iam.gserviceaccount.com` to hold the role **Firebase Rules Firestore Service Agent** (`roles/firebaserules.firestoreServiceAgent`). The emulator does not enforce this. The CLI redeploy did not offer to grant it. Needs the user to check and grant it in the Cloud console (IAM), then retest; the outbox retries automatically.
- **F2 (low):** declining Google's "Location Accuracy" dialog makes geolocator report services-off, so the form says "Turn on location to capture it." even though device location is on. Consider `forceLocationManager: true` or softer copy.
- **F3 (low, UI):** the Activity detail page has no horizontal page margin: the avatar and table start at x = 0. Check whether the Task 40 `adaptive_scaffold` change dropped the body padding for this route.
- **F4 (low):** Settings "All changes synced" ignores files still in the upload outbox. Consider "n files waiting to upload".

### Sprint 10e
**Sprint Goal:** See Section 3, row 10e: emulator findings F2–F5, plus attachments while creating a loan (user request 2026-12-03).

**kani-orchestrator:role-ui-team — Task 41 Emulator findings F2–F5:**

Files created/modified:
- `lib/core/location/location_service.dart` — new sealed `LocationNoPreciseFix`; on `LocationServiceDisabledException` re-checks `isLocationServiceEnabled()`: off → `LocationServicesOff`, on → one GPS-only retry (`AndroidSettings(forceLocationManager: true)`, same high accuracy / 45 s limit); retry timeout → `LocationTimeout`, any other retry failure → `LocationNoPreciseFix`.
- `lib/features/borrowers/presentation/location_copy.dart` — `noPreciseFix` "Couldn't get a precise fix. Try again." (Try again only, no "Open location settings").
- `lib/features/activity/presentation/screens/activity_screen.dart` — the phone detail route (pushed `MaterialPageRoute`, outside `AdaptiveScaffold`) now pads by `WindowSize.margin` (16 compact) inside a side-only `SafeArea`; split pane unchanged.
- `lib/features/settings/presentation/widgets/sync_status_card.dart` — reads `outboxItemsProvider`: failed > 0 → terracotta + `error_outline` "n upload(s) failed · open the item to retry"; offline → amber, subtitle names waiting files; waiting > 0 → amber + `cloud_upload_outlined` "n file(s) waiting to upload"; else pending / synced as before. Title uses `titleMdTabular`.
- `lib/core/sync/attachment_outbox.dart` — `retryFailedOnce()`: each failed entry (except `file-missing`) gets one automatic retry per outbox instance (session): due now with `permissionDenials = max − 1`, attempts/lastError kept.
- `lib/features/attachments/application/attachment_providers.dart` — `AttachmentOutboxRunner.start` calls `retryFailedOnce()` before its kick.
- Tests: `test/core/location/location_service_test.dart` (fake platform scripts per-call service checks and GPS-only errors; 4 new cases), `test/features/borrowers/borrower_contact_location_test.dart` (noPreciseFix row), `test/features/activity/activity_ui_test.dart` (avatar/table left ≥ 16 at 400 and 1280, right ≤ width − 16 at compact), `test/features/settings/sync_status_card_test.dart` (new, 8 cases incl. 360 @ 1.3×), `test/core/sync/attachment_outbox_test.dart` (6 retryFailedOnce cases), `test/features/attachments/outbox_runner_test.dart` (runner start retries once per session).

Key decisions:
- F2 root cause: geolocator's fused provider throws `LocationServiceDisabledException` when the Play services accuracy dialog is declined. The service-enabled re-check is what distinguishes it; the GPS-only retry usually still yields a fix, so the user often sees no error at all.
- F3 root cause was not the Task 40 `adaptive_scaffold` change: `ActivityDetailPane` deliberately has no horizontal padding (the split pane gets its margin from the screen body), but the phone route pushed it bare. `adaptive_scaffold.dart` untouched; `landscape_cutout_test.dart` passes.
- F4: computed in the widget from `outboxItemsProvider` (failed vs. the rest) rather than a new generated provider, so no build_runner run was needed. Precedence failed > offline > waiting files > pending writes > synced, so "All changes synced" never shows while a file is queued.
- F5: the auto-retry leaves one permission denial, so a still-broken server returns the entry to failed after exactly one attempt; network errors back off normally. The once-per-session set lives on the `AttachmentOutbox` instance (rebuilt on app start / sign-in), so runner restarts on company switch don't retry again. Manual Retry is unchanged (full reset).

Known limitations:
- F2 not re-verified on the emulator (unit-tested with a fake platform only); the GPS-only retry can be slow indoors and is bounded by the same 45 s limit, so a declined dialog followed by no GPS fix may take up to 45 s + grace before the timeout message ("Couldn't get a GPS fix…").

**kani-orchestrator:role-ui-team — Task 42 Attachments while creating a loan:**

Files created/modified:
- `lib/features/contracts/presentation/screens/create_contract_screen.dart` — `PendingAttachmentsField` (parentKind contract) after Notes in "Optional · Agreement & security"; `_files` passed to `create`, cleared on success, discarded in `dispose` (cancel / back / kind toggle); new `loanAttachmentsHelper` copy "Signed agreement, promissory note or cash handover photo. They upload when you are online."
- `lib/features/contracts/presentation/screens/onboard_contract_screen.dart` — the same field after Notes in "Optional · Reference & agreement" (left form column on expanded), same discard / clear handling.
- `lib/features/contracts/application/contract_providers.dart` — `ContractActions.create` / `onboard` take `attachments` and run the repository write through `runWithAttachments` (outbox copy + manifest before the batch; copy failure writes nothing; a rejected commit drops the queued files; staging discarded after success).
- `lib/features/contracts/data/contract_repository.dart` — `CreateContractCommand.attachments`; `createContract` validates files (`AttachmentRepository.validateFiles`, ≤ 10) and adds n `parentKind: contract` docs (parentId = contractId = new contract, borrowerId, no txId) to the contract batch; `onboardContract` adds them to batch 1 and reserves their ops via new `onboardingFirstBatchLimit(batchLimit, n)` = `batchLimit − 1 − n`; `loanCreated` / `loanOnboarded` get `attachments: n`.
- `lib/features/contracts/data/onboarding_plan.dart` — `OnboardContractCommand.attachments`.
- `lib/domain/activity/activity_builder.dart` — `loanCreated` / `loanOnboarded` take `attachments` → `meta.attachments` (omitted when 0).
- `lib/features/attachments/presentation/widgets/pending_attachments_field.dart` — optional `parentKind` (default transaction) and `helperText` (default the payment copy); payment sheet unchanged.
- Tests: `test/features/contracts/loan_attachments_repository_test.dart` (51: create 2 files = 1 commit with contract + 3 inst + disb + 2 docs + 1 activity `meta.attachments: 2`, no attachmentAdded; 0 files omits meta; 366-row daily + 10 = 380 ops; 11 refused, nothing written; copy failure writes no contract; files queued before the batch; onboarding 300 payments + 10 files = 450-op batch 1 with all 10 docs, resumer completes, totals balance; 42-case matrix limit {450, 400} × payments {0,1,79,80,81,100,300} × files {0,1,10}: every batch ≤ limit, files only in batch 1, totalPaid = Σ, all txs land), `test/features/contracts/loan_attachments_screen_test.dart` (13: both screens at 400/1200 × 1.0/1.3 field visible below Notes with helper and add works; 10-cap disables Add + limit line; remove + leaving the form discard; New loan saved with a real outbox writes a contract-parent doc and discards nothing), `firebase/test/tester_s10e.test.js` (7, dumped maps: create + 2 / + 10 files, daily 366 + 10 files (380 ops), onboarding batch 1 at 450 with 10 files, txId on a contract attachment fails the batch, orphan contract attachment denied, collector create denied).

Key decisions:
- Onboarding: the attachment docs go into `firstBatch` with the contract (rules `existsAfter`) and shrink the batch-1 payment room by n, so with 10 files batch 1 carries 69 instead of 79 payments of a 366-row loan before the sync list takes over; no change to `OnboardingPlan` itself, resumed batches never carry files.
- New loan stays one batch: worst case 366 + 3 + 1 activity + 10 files = 380 ≤ 450.
- One activity per action: `meta.attachments` on `loanCreated` / `loanOnboarded`, no `attachmentAdded` (activity meta stays ≤ 12 keys: 3 / 4).
- Files picked on New loan are discarded (not carried) when switching to Existing loan via the kind toggle, since that replaces the route.
- Firestore rules unchanged; `npm test` 26 files / 804 tests pass. `flutter analyze` clean; `flutter test` 2000 pass. No build_runner needed.

Known limitations:
- The Activity feed summary text does not mention the file count (same as `paymentRecorded`); the count is only in `meta`.
- Not smoke-tested on a device.

**Module Lead / Tester — Sprint 10e (2026-12-03):**
- Automated: `flutter analyze` clean; `flutter test` 2000/2000; `cd firebase && npm test` 804/804 (including `tester_s10e.test.js`). No rules change was needed.
- Device (Pixel 9 Pro emulator, live project):
  - New loan for QA Test Borrower (₹5,000, ₹250 upfront, 4 × ₹1,250) with a camera photo captioned "Signed agreement" created **Loan #03**.
  - The attachment doc `parentKind: contract` reached `status: uploaded` 6 s after the commit (10:48:41 → 10:48:47 UTC).
  - The loan's Attachments section lists it.
  - The Activity detail page for "Loan created · Loan #03" now has 16 dp side margins (F3 fixed).
- F1: before the IAM fix, the payment photo was in the failed state; after it, Retry uploaded it. F5's automatic retry would now handle that case at app start.
- **Status:** passed. The user approved the scope ("work on the open items and add file upload for lending money also"). F2 and F4 are covered by unit and widget tests only.

### Sprint 11
**Sprint Goal:** See Section 3, row 11: Stitch designs for the 6 interest-loan screens, the domain models + semi-monthly/custom frequencies, and the rules + rules tests for interest contracts and contractEvents.

**kani-orchestrator:role-database-admin — Task 46 Rules, index and rules tests:**

Files created/modified:
- `firebase/firestore.rules` — contracts create split into `validUpfrontContract` / `validInterestContract`, frequency config validation (`validFrequencyConfig`), owner-update immutability for `kind`/`interestRateBps`/`repaymentStyle`/`principalPerPeriodPaise`, new `match /contractEvents/{eventId}`, activity types += `interestRateChanged`/`interestWaived`/`interestCapitalised`/`interestDeferred` (category `money`, owner only), shared helper `intIn`.
- `firebase/firestore.indexes.json` — `contractEvents (contractId ASC, clientRecordedAt ASC)`.
- `firebase/test/sprint11_interest.test.js` — 118 tests: every event type × owner/collector/non-member/signed-out, reads, immutability, 40 bad event shapes, missing / reused / mismatched activity, reversal type + `meta.reversal` matching, events on an upfront loan denied, new activity types, the interest create allowed/denied matrix, upfront semi-monthly/custom allowed + 20 bad frequency shapes, collector payment + close on an interest loan, owner term immutability. Full suite: 922 passing (804 + 118).

Key decisions:
- The rules did not validate `frequency` before. Now: optional on the upfront branch (unchanged behaviour) but must be one of `daily|weekly|monthly|semimonthly|custom` when present; required on the interest branch. `scheduleMonthDays` (2 distinct ints 1–31, order not enforced) and `everyNWeeks` (int 1–8) are validated whenever present (non-null) and required by `semimonthly` / `custom`; `custom` also requires `preferredWeekday` int 1–7 (Dart `DateTime.weekday`). Stored strings follow the design and Task 44's `Frequency.storedName`: `'semimonthly'`, `'custom'`.
- Upfront branch = `kind` absent or `'upfront'` + `interestRateBps`/`repaymentStyle`/`principalPerPeriodPaise` absent or null + the unchanged `validNewContract`.
- Interest branch: standard origin only (no onboarded fields, no `rolledOverFromContractId`), `totalPaidPaise == 0`, `totalWaivedPaise` 0/absent, `netDisbursed == sanctioned − fee`, `baseInstallmentCount` 0–366 (not tied to style), `principalPerPeriodPaise` int > 0 iff `fixedPrincipal` (absent or null for `openEnded`).
- **The Dart writer must set `activityId` on every `ContractEvent`** (Task 44's model already has it): the rule requires `activity/{activityId}` to be absent before and present after the batch, with the expected `type`, the same `contractId`, and `meta.reversal == true` exactly when the event is an `eventReversal`. For a reversal, the expected activity type is computed from the reversed event's type (full mapping, no "any of 4" fallback).
- Event shape is per type and exclusive (e.g. a `rateChange` may not carry `periodDueDate`). `reason` (1–200, non-blank) is required for `interestWaive` and `eventReversal`, optional elsewhere; `note` optional (1–200, non-blank). `recordedByName` ≤ 80. A reversal must target an existing event of the same contract that is not itself a reversal, and not its own id. The contract is read with `get()` (it must exist before the batch) and its `borrowerId` must match.
- Contract updates: payments stay any-member (collector branch is `onlyChanged`, so the terms are already locked there); the owner branch adds the 4 terms to the immutable list. Adding `kind` to an existing upfront doc also counts as a change and is denied, so writers must not back-fill `kind` with a full-doc set.

Known limitations:
- Not deployed (orchestrator deploys rules + index after the Gate, before the first build that writes them).
- Rules cannot stop two events on the same period, or a reversal of an already-reversed event; the engine applies the first non-reversed one (as designed).
- No rule checks `rateBpsBefore` against the contract's current effective rate (replay-derived), nor that `effectiveFrom` is in the future (UI/repository enforce).

**kani-orchestrator:role-ui-team — Task 43 Stitch designs:**

Screens created (Stitch project `7509627548686012595`, design system "Nordic Ledger", all MOBILE, reference data ₹10,000 at 2% / week):
- `2d9cc47a8f944016843c342887799316` — 11a. New loan — Interest per period — loan type toggle, borrower card, principal, rate with "₹200 interest due every week", repayment style (open-ended selected; fixed-principal values shown as a helper note), processing fee Flat ₹ / % with "Net cash handover ₹9,800", frequency chips (Daily … Custom) with a one-line semi-monthly / custom helper instead of a live picker, first due date, 3-row preview, sticky "Create & disburse loan".
- `46e617bffeed4b999d03329d9f1fe6da` — 11b. Record payment — Interest loan — sheet with "Interest due now ₹392" (₹196 overdue + ₹196 current), "Principal ₹9,800", amount ₹500, quick chips "Interest only ₹392" / "Close loan ₹10,192", split card ₹392 / ₹108 / principal after ₹9,692, date, UPI / Cash / Bank, attachment row, "Confirm & record ₹500 (Cash)".
- `dff0d78e12a54b659d5b52cf6b82485f` — 11c. Interest loan detail — 4 tiles, terracotta overdue banner, period cards 7 Dec / 14 Dec paid, 21 Dec overdue (terracotta rail, "Actions"), 28 Dec upcoming ₹196, rate history card with "Change rate", ledger, "Record payment". This is the colour-fixed copy; the first generation `fea335f0cc5a4765b71ae875caffebf0` used red and is superseded.
- `27b273c7069d4f4ea2783ad6a1d9e3f8` — 11d. Owner actions — overdue interest — sheet for 21 Dec "₹196 interest unpaid", radio rows Keep as overdue (default), Waive (reason required), Add to principal ("Future interest charged on ₹9,996"), Defer to closing, reason field, Confirm, "Owner only · recorded in Recent activity".
- `005e2b31858c4c71800e784d44fd109f` — 11e. Change interest rate — "Current 2.00% per week", new rate 1.50%, effective-from chips (28 Dec next period selected, 4 Jan, 11 Jan), preview "Next interest ₹147 instead of ₹196", note, "Past periods keep their rate", "Confirm new rate".
- `186c22c3f1ad4949b8ab4a82b0b16dbd` — 11f. Dashboard — Interest earned — Net disbursed / Receivable / Collected / Overdue KPIs plus a sage "Interest earned this month ₹396 · Principal recovered ₹200" card, weekly due-vs-collected bar chart, "Due today" rows with labelled Upcoming / Overdue pills. This is the colour-fixed copy; the first generation `09ac47d820a94ae2adcee0729fac9fdb` is superseded.

Key decisions:
- Generated new screens from text with the Nordic Ledger design system (`assets/e7fe6426707748c689e5ea7af2b5e6bb`); no existing screen was edited. Every prompt spelled out the owner's token overrides, because the Stitch design system still carries Stitch's red `#DC2626` overdue and an M3 `error` colour.
- 11c and 11f came back with red overdue elements (and blue due bars on 11f). Fixed them with `edit_screens`, which in this project writes a NEW screen ID, so the table points at the fixed copies. The superseded first generations are still in the project and can be deleted in the Stitch UI.
- Overdue uses terracotta `#C2410C` / tint `#FFF1EB` / border `#FED7AA`. Upcoming (amber) and overdue (terracotta) always appear as separately labelled pills with icons, never as adjacent unlabelled segments.
- 11b, 11d and 11e are bottom sheets (compact). On expanded widths the app opens them as a dialog or side sheet (max 560), per CLAUDE.md. No tablet variants were made in this task.

Known limitations:
- 11a: the app-bar title renders as "New Loan" (title case) and should read "New loan". The fixed-principal state, semi-monthly date-pair chips and the custom "Every [2] weeks on [Mon]" picker are shown only as helper text, not as live controls.
- 11b and 11d: the overdue chips use a peach tint (close to Stitch's `tertiary-fixed`) rather than exactly `#FFF1EB`. Implementation must use `AppColors.overdueTint`. The dimmed background behind 11b also shows a "1 wk overdue" pill and an app-bar title "Nordic Ledger"; both are decoration only.
- The first 11a and 11b generation calls timed out and were retried once with shorter prompts. If those first calls finished on the server, duplicate untitled-in-table 11a / 11b screens may appear in the project; the IDs above are the reviewed ones.
- Mock data (Sri Lakshmi Finance, KPI totals, chart bars) is illustrative only.

**kani-orchestrator:role-ui-team — Task 44 Domain models + frequencies:**

Files created/modified:
- `lib/domain/models/enums.dart` — `Frequency` += `semiMonthly` (`@JsonValue('semimonthly')`) and `custom`, plus `Frequency.storedName`; new `ContractKind { upfront, interest }` and `RepaymentStyle { openEnded, fixedPrincipal }`.
- `lib/domain/models/contract.dart` — new fields `kind` (default upfront, unknown → upfront), `interestRateBps`, `repaymentStyle`, `principalPerPeriod` (`principalPerPeriodPaise`), `scheduleMonthDays`, `everyNWeeks`; `isInterest`; top-level `contractKindToJson`.
- `lib/domain/models/contract_event.dart` (new) — `ContractEventType` (+ `isPeriodAction`) and the freezed `ContractEvent` (`includeIfNull: false`, `effectiveRecordedAt`); exported from `models.dart`.
- `lib/domain/ledger/schedule_generator.dart` — `SchedulePrefs` += `monthDays`, `everyNWeeks`, `SchedulePrefs.of(contract)`, value equality on the list; `defaultScheduleMonthDays` (1, 16); `nextDueDate` semi-monthly / custom; `firstDueOnOrAfter` custom special case; `generateSchedule` += `scheduleMonthDays`, `everyNWeeks`.
- `lib/domain/ledger/contract_projection.dart` — the auto-extension uses `SchedulePrefs.of(contract)`, so extension rows follow the new frequencies.
- `lib/domain/ledger/validators.dart` — `validateFrequencyConfig` (used by `validateContractTerms`, which gains `scheduleMonthDays` / `everyNWeeks`), `validateInterestRateBps` (1–5000), `validateScheduleMonthDays`, `validateEveryNWeeks` (1–8), `validatePrincipalPerPeriod`; `LedgerFields` += 4.
- `lib/domain/models/activity_event.dart` — `ActivityType` += 4 (`primaryCategory` money; `anyMember` false).
- `lib/domain/activity/activity_builder.dart` — `ActivityBuilder.interestRateChanged / interestWaived / interestCapitalised / interestDeferred / contractEventReversed`, `activityTypeForContractEvent`, `activityRatePercent`; `activitySummary` cases.
- `lib/domain/activity/activity_feed.dart`, `lib/features/activity/presentation/activity_visuals.dart` — labels, tones and icons for the 4 types (basic; Task 50 owns the visuals and detail).
- `lib/core/firebase/firestore_paths.dart` — `contractEvents(cid)` / `contractEvent(cid, id)`. `lib/core/firebase/converters.dart` — `ModelCodecs.contractEvent` (`recordedAt` server timestamp, `clientRecordedAt` Timestamp), `TypedRefs.contractEvents` / `contractEvent`.
- `lib/features/contracts/application/loan_label.dart` — "Semi-monthly", "Every N weeks". `lib/features/contracts/presentation/widgets/collection_day_picker.dart` — custom reuses the weekday chips; semi-monthly shows a note (pickers are Task 48).
- Tests: `test/domain/ledger/sprint11_frequencies_test.dart`, `test/domain/ledger/sprint11_validators_test.dart`, `test/domain/models/sprint11_models_test.dart`, `test/domain/activity/activity_sprint11_test.dart`, `test/core/firebase/sprint11_converters_test.dart`; updated `test/domain/models/models_round_trip_test.dart` (Frequency wire values) and `test/domain/ledger/ledger_fixtures.dart` (`scheduleFor` passes the new anchors).
- Result: `flutter analyze` clean; `flutter test` 2066 passing (baseline 2006 + 60 new). Every line of the new domain code is covered; the tests exercise each branch.

Key decisions:
- **Exact stored strings:**
  - contract `kind`: `'interest'`. For upfront loans the key is **omitted**, never `'upfront'`, so upfront docs keep their pre-Sprint 11 shape and nothing back-fills `kind`. On read, `'upfront'`, absent, or an unknown value all give upfront.
  - `repaymentStyle`: `'openEnded'` | `'fixedPrincipal'`.
  - `frequency`: `'daily'` | `'weekly'` | `'monthly'` | `'semimonthly'` | `'custom'`. `semimonthly` is the only enum value whose stored string differs from its Dart name (`Frequency.semiMonthly`). Use `Frequency.storedName` wherever a raw string is needed, never `.name`.
  - Contract keys: `interestRateBps` (int), `principalPerPeriodPaise` (int), `scheduleMonthDays` (list of 2 ints), `everyNWeeks` (int). All are omitted when null (`includeIfNull: false`).
  - `contractEvents.type`: `'rateChange'` | `'interestWaive'` | `'interestCapitalise'` | `'interestDefer'` | `'eventReversal'`.
  - `contractEvents` keys: `contractId`, `borrowerId`, `type`, `periodDueDate`, `effectiveFrom` ('yyyy-MM-dd'), `rateBpsBefore`, `rateBpsAfter`, `reversesEventId`, `reason`, `note`, `activityId`, `recordedBy`, `recordedByName`, `recordedAt` (serverTimestamp), `clientRecordedAt` (Timestamp), `deviceId`, `schemaVersion`. Unset optional keys are omitted, so each type writes only its own keys. This matches Task 46's `validShape`.
  - Activity types: `'interestRateChanged'` | `'interestWaived'` | `'interestCapitalised'` | `'interestDeferred'`, category `money`, owner only.
- Activity entries for events take their doc id from `ContractEvent.activityId` (the reversal's `activityId` for a reversal), so the event and its activity always match the rules' `existsAfter` check.
  - Meta: `eventId` (the doc written in the batch), plus `periodDueDate` / `effectiveFrom` / `rateBpsBefore` / `rateBpsAfter` when set (at most 7 keys).
  - A reversal also writes `reversesEventId` and `reversal: true`, and keeps the original action's activity type.
  - A rate change carries `changes: [Rate per period: 2% → 1.5%]`; for a reversal the arrow is inverted.
  - The factories throw `ArgumentError` on an event of the wrong type, on a mismatched `reversesEventId`, or on a reversal of a reversal.
- The semi-monthly generator picks the smallest clamped candidate strictly after `after` across this month and the next, so duplicates collapse on their own: 30 + 31 gives one due date on 28 Feb and one on 30 Apr. With no or empty `monthDays` it uses 1 + 16.
- Custom frequency:
  - `nextDueDate` goes to the next `weekday` when `after` is off-anchor, and adds `7 × N` days when `after` is on the anchor.
  - `firstDueOnOrAfter(custom)` returns the first weekday on or after the date. The generic `next(from − 1)` would skip a whole N-week step when `from − 1` is on the anchor, so it is not used for custom.
  - With no weekday, the step is plain `7 × N` from the start; with no N, the step is 1 week.
- `validateScheduleMonthDays` requires the pair in ascending order (the design says "sorted"). The rules only require distinct days, so the client is stricter.

Known limitations:
- `contract_draft.dart`, the create/rollover/onboarding repositories and the UI pickers do not pass `scheduleMonthDays` / `everyNWeeks` yet. That wiring belongs to Tasks 47 and 48. `frequencyLabel(custom)` is the generic "Every N weeks"; a contract-aware "Every 2 weeks · Mon" label is left to Task 48.
- The `amount` on interest activity entries is optional and informational. Task 47 should pass the engine's figure for the period.

**Module Lead — Sprint 11 Review (attempt 1):**
Date: 2026-12-06

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- No critical issues.
- **Domain (44) and rules (46) agree on every stored string.**
  - Contract fields:
    - `kind` is `'interest'`; upfront writes leave the key out, and the rules accept it absent, null or `'upfront'`;
    - `repaymentStyle` is `openEnded` / `fixedPrincipal`;
    - `frequency` gains `'semimonthly'` (the Dart name is `semiMonthly`, so use `Frequency.storedName`) and `'custom'`.
  - `contractEvents` types: `rateChange`, `interestWaive`, `interestCapitalise`, `interestDefer`, `eventReversal`.
  - Activity types: the 4 `interest*` types, owner only, category `money`.
  - The `activityId` link is required by the rules and produced by the model and builder.
  - The client requires month days in ascending order and the rules require only distinct values, so the client is stricter, which is fine.
- **Stitch (43):** 6 new screens. The IDs are in the Section 2 design table.
  - Deviations:
    - the 11a title says "New Loan" (the app uses sentence case);
    - the fixed-principal, semi-monthly and custom controls appear only as helper text on 11a; Task 48 builds the real controls;
    - the overdue chip tint is approximate; the code uses `AppColors.overdueTint`.
  - Two superseded red versions are left in the project for the user to delete: `fea335f0…` (11c) and `09ac47d8…` (11f).
  - **Lesson:** Stitch's "Nordic Ledger" design system still sets overdue to red #DC2626, so every Stitch prompt must state terracotta #C2410C.
- **Carried to 11b (Task 47):**
  - `contract_draft` and the create, rollover and onboarding repositories don't yet pass `scheduleMonthDays` / `everyNWeeks`;
  - interest activity entries should carry the engine's amount.
- **Deploy:** the rules and the `contractEvents` index must be deployed after this sprint's human gate and before any 11c build.

**Tester — Sprint 11 Results (attempt 1):**

Date: 2026-12-06. Suites:
- `flutter analyze`: clean.
- `flutter test`: 2078 passed, 0 failed. That is 2066 plus 12 tester-added cases in `test/domain/ledger/sprint11_tester_test.dart`.
  - A first run under machine load (308 s) had 5 timing failures in existing widget suites, including the `s8_settings_test` responsive cases. The rerun (86 s) passed every test. These failures are not related to Sprint 11.
- `cd firebase && npm test`: 926 passed, 0 failed. That is 922 plus 4 tester-added cases in the "tester: interest create boundaries" block of `firebase/test/sprint11_interest.test.js`.

No production code was changed.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | T44 semi-monthly 1 + 16 from 1 Jan, across month boundaries | happy | 1 Jan, 16 Jan, 1 Feb, 16 Feb, 1 Mar, 16 Mar; 31 Dec → 1 Jan next year | As expected | pass |
| 2 | T44 semi-monthly 15 + 31: clamping in Feb 2027 / Apr / Feb 2028 (tester adds 1 + 31) | edge | 28 Feb 2027, 30 Apr, 29 Feb 2028 | As expected | pass |
| 3 | T44 semi-monthly 30 + 31 collapse in February (2027 and leap 2028) | edge | One due on 28 Feb / 29 Feb; one on 30 Apr | As expected | pass |
| 4 | T44 first due falls between the two days (5 Jan, 17 Mar); first due on the 16th itself | edge | 16 Jan; 1 Apr; 16 Mar kept | As expected | pass |
| 5 | T44 semi-monthly over a full year (tester) | edge | 24 dues, all on the 1st or 16th | As expected | pass |
| 6 | T44 custom every 2 weeks on Monday from Wednesday 9 Dec 2026 | happy | 14 Dec, 28 Dec, 11 Jan, 25 Jan | As expected | pass |
| 7 | T44 custom N = 1 vs weekly, every weekday × 7 start offsets, 10 dues each (tester) | edge | Identical sequences | Identical | pass |
| 8 | T44 custom N = 8 on Friday from a Wednesday (tester) | edge | 11 Dec, 5 Feb, 2 Apr (+56 days) | As expected | pass |
| 9 | T44 upfront `generateSchedule` semi-monthly (₹1,00,000 at ₹30,000; 15 + 31 across Feb) and custom (2 weeks; 8 weeks, tester) | happy | 4 rows 30k/30k/30k/10k on 16 Jan, 1 Feb, 16 Feb, 1 Mar; 15/28 Feb, 15/31 Mar; 8-week: 3 rows, last ₹5,000 | As expected | pass |
| 10 | T44 daily / weekly / monthly schedules unchanged (tester, from 31 Jan 2027) | happy | Daily +1; weekly Mon 1/8/15 Feb; monthly 31 Jan, 28 Feb, 31 Mar | As expected; all pre-existing schedule tests also pass | pass |
| 11 | T44 Contract JSON: no `kind`, `'upfront'` and an unknown kind give upfront; upfront writes no new keys | failure | Upfront; doc shape unchanged | As expected | pass |
| 12 | T44 `Frequency` `'semimonthly'` / `'custom'` decode, `storedName`, re-encode (tester) | happy | Round-trip with the same wire strings | As expected | pass |
| 13 | T44 validators: rate 0 / 1 / 5000 / 5001 bps | edge | 0 and 5001 rejected; 1 and 5000 accepted | As expected | pass |
| 14 | T44 validators: everyNWeeks 0 / 1 / 8 / 9 | edge | 0 and 9 rejected; 1–8 accepted | As expected | pass |
| 15 | T44 validators: monthDays `[1,1]`, `[1,32]`, `[-1,5]`, `[0,16]`, `[31,15]`, 1 or 3 days | failure | All rejected; `[15,31]` accepted | As expected | pass |
| 16 | T46 rules: a collector creates a contractEvent of each type, even with an activity it could pair (tester adds reversal + rateChange) | failure | Denied | Denied | pass |
| 17 | T46 rules: owner event without its activity in the batch; reusing a pre-existing activity; wrong type; another contract | failure | Denied | Denied | pass |
| 18 | T46 rules: every event type on an upfront contract | failure | Denied | Denied | pass |
| 19 | T46 rules: update or delete of an event (owner included); overwrite by a new create | failure | Denied | Denied | pass |
| 20 | T46 rules: interest create, open-ended + `principalPerPeriodPaise` | failure | Denied | Denied | pass |
| 21 | T46 rules: interest create, fixedPrincipal without a principal part, or with null, 0 or a float | failure | Denied | Denied | pass |
| 22 | T46 rules: rate 5001 / 0 / float / string denied; rate 1 and 5000 allowed (tester: fixed style at 5000) | edge | As stated | As stated | pass |
| 23 | T46 rules: owner changes `kind` / rate / style / principal part after create, by `update` and (tester) by a full `set` | failure | Denied; other owner edits allowed | As expected | pass |
| 24 | T46 rules: collector payment increment and then close on an interest loan | happy | Allowed (paid > sanctioned is fine) | Allowed | pass |
| 25 | T46 rules: custom N = 1 and N = 8 on an interest loan allowed; N = 9 and weekday 8 denied (tester); upfront semi-monthly / custom matrix (20 bad shapes) | edge | As stated | As stated | pass |
| 26 | T43 Stitch: all 6 screen IDs exist in project 7509627548686012595 with the titles 11a–11f | happy | 6 screens, MOBILE | `get_screen` returned all 6 with matching titles | pass |
| 27 | T43 Stitch content: no red overdue; ₹ Indian grouping; no mock-error copy (checked from the 11c / 11f screenshots and the 11a, 11b, 11d and 11e HTML) | edge | Terracotta / peach tint, labelled pills with icons; `₹9,800`, `₹10,192`, `₹4,85,000`, `₹5,62,400`; no "daily accrual", SQLite, credit score, UPI-verified or SMS copy | As expected. Overdue is terracotta in 11c / 11f (banner, rail, pill with icon). 11b and 11d use the known approximate peach tint, with no `#DC2626` or red used. The bars are grey due + sage collected | pass |

**Bugs Found:** none.

Observations (low, design-only, no action needed for Sprint 11):
- 11d's dimmed background card reads "Monthly interest ₹196 / mo" and "Fri, 21 Nov · Collected" on a weekly loan. 11e's background shows "21 Dec ₹196 paid", which contradicts 11c's overdue 21 Dec. Both sit behind the scrim as decoration, the same as the "1 wk overdue" noted for 11b. The UI should take its wording from 11c.
- The 11a title says "New Loan" (already noted by the Module Lead).

**Sprint Test Summary:** 27 passed, 0 failed.

**Human verification (2026-12-06):** the user approved Sprint 11, including the Stitch designs 11a–11f. With the user's OK, the Firestore rules and the `contractEvents` index were deployed to `microfinance-loan-mgr` (rules compiled and released; indexes deployed).

### Sprint 11b
**Sprint Goal:** See Section 3, row 11b: the interest engine reproduces the reference table and every event/edge case at 100% branch coverage and within the benchmark. The write paths are tested (one batch per action, overpayment refused, closure). Upfront behaviour is unchanged.

**kani-orchestrator:role-ui-team — Task 45 Interest engine:**

Files created/modified:
- `lib/domain/ledger/interest_projection.dart` (new): the §3 replay (`projectInterestLoan`), `InterestProjection` / `InterestPeriod` / `InterestAllocation` / `InterestPaymentPreview` / `InterestNextDue` / `InterestRateChange`, `InterestPeriodStatus`, `interestForPeriodPaise`, and the `toContractProjection` adapter.
- `lib/domain/ledger/ledger.dart`: `projectAny` router; also exports `interest_projection.dart`.
- `lib/domain/ledger/contract_projection.dart`: `ContractProjection.interest` (optional `InterestProjection?`, null for upfront loans), so portfolio code can reach the replay.
- `lib/domain/ledger/portfolio_metrics.dart`:
  - the history excess detector skips interest loans and uses the replay's excess when a projection is passed;
  - new `interestEarned`, `principalRecovered`, `interestEarnedThisMonth`, `principalRecoveredThisMonth`.
- `lib/core/time/civil_date.dart`: `addDays` integer fast path for results that stay on day ≤ 28 of the same month. Results are identical; it avoids a `DateTime` round trip (needed for the benchmark).
- `lib/features/contracts/application/ledger_providers.dart:98`, `contract_providers.dart:161`: `projectContract` → `projectAny`. This is a pure signature swap: no events are passed yet (Task 47) and upfront output is identical.
- Tests (46 new, all in `test/domain/ledger/`):
  - `interest_fixtures.dart`;
  - `interest_projection_test.dart` (43);
  - `interest_portfolio_test.dart` (2);
  - `interest_benchmark_test.dart` (1).

Results:
- `flutter analyze`: clean.
- `flutter test`: 2124 passed (2078 + 46).
- `--branch-coverage`: 100% lines and branches for `interest_projection.dart` (392/392), `portfolio_metrics.dart`, `contract_projection.dart`, `ledger.dart` and `civil_date.dart`.
- Benchmark (200 daily loans × 366 periods, 332 payments each): replay 18 ms (29 ms under coverage instrumentation, full suite in parallel), adapter 3–5 ms. The assertion is on the best of 5 replay runs, < 50 ms.

Key decisions (interpretations of §3):
- **Period 1** is generated before any timeline item with `P_1 = sanctioned`. Later periods are generated lazily: before an item at t, until `d_k ≥ t`. So `P_k` is exactly the principal after the items dated `≤ d_{k-1}`.
  - An item dated on or before `disbursedOn` can't change `P_1`. That would be circular, because a payment then pays `I_1` first.
- **Rounding:** `(rateBps × paise + 500000) ~/ 1000000 × 100`, which rounds half up to the rupee.
- **Prefs** default the weekday and month day to the first due date's, as `generateSchedule` does. `d_1 = firstDueOnOrAfter(firstDueDate)`.
- **Timeline order** = (date, clientRecordedAt, rank, id), with rank payment 0 < waiver 1 < event 2.
  - The rank keeps the existing `compareTxChronological` rule: an early-closure waiver comes after the cash of its batch.
  - `clientRecordedAt` is used, not `recordedAt`, so the order doesn't change when the server timestamp lands.
  - An event's date is `istCivilDateOf(clientRecordedAt)` (from `domain/reports/report_range.dart`).
- **Ignored inputs:**
  - `disbursement`, `reschedule` and `rolloverSettlement` txs (rollover is Phase 2);
  - reversal txs, except to remove their target;
  - a reversal with no target;
  - malformed `rateChange` events (no `effectiveFrom` / `rateBpsAfter`);
  - another contract's inputs.
- **rateBps(k)** = the last non-reversed rate change in (effectiveFrom, clientRecordedAt, id) order with `effectiveFrom ≤ d_k`. It doesn't depend on where the event sits in the timeline.
  - A period whose rate differs from the previous period's gets the label "Rate 2% → 1.5%" (formatted with `activityRatePercent`).
- **Allocation:**
  - c = the first generated period with `d_k ≥ t`. During the replay no period after c ever exists.
  - Step 3 follows §3: overdue parts oldest first, then `Q_c`. Section 1's AC text lists `Q_c` first; §3 governs.
  - Step 4 pays `principal − unpaid parts`, so the invariant parts ≤ principal holds.
  - Step 5 pays deferred interest, oldest period first, and only once principal is 0, which can happen within the same payment.
  - A leftover cash amount is `excess`. A waiver's leftover is dropped: it isn't cash and isn't counted as excess.
- **Period actions:**
  - They apply only to a period that exists at the action date. That is any `d_k ≤ d_c` (the current period can be acted on too). An action for a period not yet generated, or for a date that isn't a due date, is ignored.
  - The first applied, non-reversed action per period wins; later ones are ignored. If the first is reversed, the next one applies.
  - An action on a fully paid period is recorded with amount 0, so the status stays `paid`.
  - Capitalised interest is added to principal at the action date.
- **Closure:** principal 0 and no unpaid regular or deferred interest. `closedOn` = the date of the item that achieved it.
  - **No period is generated while principal is 0.** Such a period would carry 0 interest. Deferred or overdue interest stays payable, and c is then null.
- **Horizon:** generate while `d_last ≤ max(today, last item date)`, i.e. until one period is strictly after the horizon. If that last period is already settled (paid in advance), one more is added so that `nextDue` exists.
- **Status precedence:** overdue (regular or part unpaid and `d < today`) > deferred (deferred unpaid > 0) > waived > capitalised > paid > partial (`d ≥ today`) > upcoming.
- `interestDueToDate` = unpaid regular interest of periods with `d_k ≤ today`, plus all unpaid deferred interest.
- `nextDue` = the first period with `d_k ≥ today` and anything open; its amount = unpaid interest + unpaid part.
- **`previewAllocation(amount, t)`** replays all recorded items plus a probe payment at t, sorted last on its date. The split is exact, including back-dated t.
  - `payoff(t)` = the probe's allocation for an unbounded amount (`2^52` paise). This equals principal + unpaid regular interest of `d_k ≤ d_c` (`I_c` in full) + deferred. It is 0 once closed.
  - `closesLoan` = the loan is open now and the probe closes it.
- **`interestWaived`** = `interestWaive` event amounts + the interest share of waiver txs. `principalWaived` = the waiver txs' principal share. A waiver tx's split counts in a period's `paidInterest` / `paidPrincipal`, like the upfront engine's pool.
- **Adapter:**
  - row `due` = I − waived − capitalised + Q (deferred stays in `due`);
  - `paid` = paid interest + paid deferred + paid part;
  - status: paid if `paid ≥ due`; otherwise overdue if past with regular or part unpaid; past with only deferred left → `upcoming`; future → dueToday / upcoming / planned (same 7-day window as upfront).
  - So waived / capitalised read as paid, and with nothing paid their due is 0, as §3 says. With a partial payment, `due` = what was paid, so `remaining` is never negative.
  - `nextDue` = the first open row that is overdue or not past. A past deferred-only row is skipped.
  - `totalPaid` = cash; `totalWaived` = waiver txs; `excess` = the replay's.
  - `clearedBps` = (principal collected + principal waived) / (**sanctioned + capitalised**), clamped, so a closed loan reads 100% even after capitalisation.
  - `maturityDate`: fixed style = `projectedLastDue` (last generated period + ⌈unscheduled ÷ ppp⌉ steps); open-ended = `nextDue.date`, else the last period, else `firstDueDate`.
- **Bad data:**
  - `repaymentStyle == fixedPrincipal` with no `principalPerPeriod` is treated as open-ended;
  - a null `interestRateBps` is 0;
  - sanctioned 0 is closed on `disbursedOn` with no periods.
- **Portfolio:**
  - `interestEarned` / `principalRecovered` add up the replay's cash allocations (interest + deferred / principal) of every interest projection passed in `projections`, active or not, restricted to tx ids in `allTransactions` (the window). Waivers are excluded.
  - The `…ThisMonth` pair keeps only payments dated in today's month (Stitch 11f "Interest earned this month").
  - Active interest loans already use `p.excess` (from the replay). History interest loans use the passed projection's excess, else none.
- **Performance:** periods keep paise as ints, with `Money` getters, and owner actions sit in a side object. Action lookup is a binary search; a `CivilDate`-keyed map cost about 20 ms. Sorting uses an int date key.

API for Task 47:
- `ContractProjection projectAny({required Contract contract, required List<Installment> installments, required List<LedgerTransaction> transactions, List<ContractEvent> events = const [], required CivilDate today})`: the single entry point (barrel `ledger.dart`).
- `InterestProjection projectInterestLoan({required Contract contract, required List<LedgerTransaction> transactions, required List<ContractEvent> events, required CivilDate today})`.
- `ContractProjection toContractProjection(InterestProjection ip)`; `ContractProjection.interest` → the `InterestProjection?`.
- `InterestProjection`:
  - `contract`, `today`, `periods`;
  - `principalOutstanding`, `interestDueToDate`, `overdueInterest`, `overduePrincipalParts`, `deferredOutstanding`;
  - `interestCollected`, `principalCollected`, `interestWaived`, `principalWaived`, `interestCapitalised`;
  - `cashCollected`, `waiverTotal`, `excess`;
  - `nextDue` (`InterestNextDue{date, amount}`), `maxDaysOverdue`, `closedOn`, `projectedLastDue`;
  - `rateHistory` (`InterestRateChange{eventId, effectiveFrom, rateBpsBefore, rateBpsAfter, recordedByName, recordedAt, note}`);
  - `allocations` (`InterestAllocation{txId, date, isWaiver, amount, interest, principal, deferred, excess, principalAfter}`);
  - `isClosed`, `hasOverdue`, `isClosedBy(CivilDate)`, `rateBpsFor(CivilDate dueDate)`;
  - `Money payoff(CivilDate t)`;
  - `InterestPaymentPreview previewAllocation(Money amount, CivilDate t)` → `{interest, principal, deferred, principalAfter, refusedOver, closesLoan}`. Refuse the payment when `refusedOver > 0`; close the contract when `closesLoan`.
- `InterestPeriod`:
  - `seq`, `dueDate`, `openingPrincipal`, `rateBps`, `interest`, `principalPart`;
  - `paidInterest`, `paidPrincipal`, `interestWaived`, `interestCapitalised`, `interestDeferred`, `deferredPaid`;
  - `unpaidInterest`, `unpaidPrincipalPart`, `deferredUnpaid`;
  - `status` (`InterestPeriodStatus.paid|partial|overdue|upcoming|waived|capitalised|deferred`), `daysOverdue`, `eventLabels`.
- `int interestForPeriodPaise(int rateBps, int principalPaise)`, for the create-form preview.
- `PortfolioMetrics.interestEarned`, `principalRecovered`, `interestEarnedThisMonth`, `principalRecoveredThisMonth`.

Known limitations:
- **Call sites:** `ledger_providers` / `contract_providers` call `projectAny` without events. Task 47 must load `contractEvents`, pass them, and add them to the memo key.
  - `onboarding_draft.dart` and `rollover_repository.dart` still call `projectContract`. They are upfront-only in Phase 1; the rollover guard for interest loans is Task 47's.
- **Portfolio inputs:** `interestEarned` only sees interest loans whose projection is in `computePortfolio(projections:)`. A closed interest loan contributes, and its excess is checked, only if the caller passes its projection.
- **Calendar due amounts:** interest-loan rows count in the chart's due series. Future interest beyond the horizon is not projected; only the next upcoming period is.
- **`daysOverdue` per row** in the adapter is per period; `maxDaysOverdue` is the oldest period's.
- **Benchmark headroom:** timing depends on machine load. Best of 5 is asserted; observed 18 ms plain and 29 ms under coverage.

**kani-orchestrator:role-ui-team — Task 47 Write paths + providers:**

Files created/modified:
- `lib/features/contracts/data/contract_repository.dart` — `CreateInterestLoanCommand` (+ `errors`, `anchors`), `planInterestLoan`, `ContractRepository.createInterestLoan`; `LoanTermsInput` += `scheduleMonthDays` / `everyNWeeks`; `commandAnchors`; `validateCommandTerms` / `planNewContract` pass the semi-monthly / custom anchors (upfront create, rollover and onboarding all go through them).
- `lib/features/contracts/data/contract_event_repository.dart` (new) — `ContractEventRepository` (5 owner actions), `ContractEventTarget`, `ContractEventFields`.
- `lib/features/payments/data/payment_repository.dart` — `ContractSnapshot.events` + `interestOn(today)`; `recordPayment` interest branch (payoff check, split, close on clearance); `interestPaymentError`; `closeWithWaiver` settles the payoff for interest loans (replay must close; waiver split on the entry); `reversePayment` reopens / reports the balance from the replay.
- `lib/features/rollover/data/rollover_repository.dart` — interest-loan guard (`interestRolloverMessage`).
- `lib/features/contracts/data/onboarding_plan.dart`, `application/onboarding_draft.dart`, `application/contract_draft.dart` (`monthDays`, `everyNWeeks`, `anchors`; `defaultFirstDue` handles semi-monthly / custom), `application/contract_providers.dart` (create / onboard pass the anchors), `rollover/application/rollover_providers.dart`, `presentation/screens/onboard_contract_screen.dart` — anchor plumbing.
- `lib/features/contracts/data/ledger_snapshot_repository.dart` — `watchContractEvents(cid)` (whole collection), `watchContractEventsOf(cid, contractId)` (deployed index), `watchTransactionsOfContracts(cid, ids)` (`whereIn` chunks of 30) and `combineLatestLists`.
- `lib/features/contracts/application/ledger_providers.dart` — `companyContractEventsProvider`; `ProjectionMemo.project(events:)` with events in the memo key; `activeProjectionsProvider` waits for and passes the events.
- `lib/features/contracts/application/contract_providers.dart` — `contractEventsProvider(id)`, `ContractView.events` / `.interest`, `interestProjectionProvider(id)`, `payoffProvider(id)`, `ContractActions.createInterestLoan`, `contractEventRepositoryProvider`, `ContractEventActions`.
- `lib/features/payments/application/payment_providers.dart` — `view.snapshot` carries the events.
- `lib/features/dashboard/application/portfolio_providers.dart` — `historyInterestIds`, `historyInterestTransactions`, `historyProjectionMemo`, `historyInterestProjections`; `portfolioProvider` passes the closed interest loans' replays into `computePortfolio`.
- `lib/domain/ledger/interest_terms.dart` (new, exported by `ledger.dart`) — `validateInterestLoanTerms`, `interestLoanFigures` / `InterestLoanFigures`, `maxInterestPeriods`.
- `lib/domain/ledger/interest_projection.dart` — public `interestSchedulePrefs`, `interestFirstDue`, `interestDueDatesAfter`, `isInterestDueDate` (`_Replay` now uses `interestSchedulePrefs`; behaviour unchanged).
- `lib/domain/ledger/schedule_generator.dart` — `SchedulePrefs.only(frequency, …)`.
- `lib/domain/ledger/row_settlement.dart` — empty for interest loans (it null-asserted `installmentId`; the contract view of an interest loan crashed).
- `lib/domain/activity/activity_builder.dart` — `interestLoanMeta`, `InterestSplit`; `loanCreated` adds `kind` / `rateBps` / `style` for interest loans; `paymentRecorded` / `waiverRecorded` take an optional `split`.
- Tests (55 new): `test/features/contracts/s11b_interest_create_test.dart` (11), `s11b_contract_events_test.dart` (13), `s11b_interest_providers_test.dart` (6), `s11b_rules_fixture_test.dart` (1), `interest_test_support.dart`; `test/features/payments/s11b_interest_payment_test.dart` (9); `test/domain/ledger/s11b_interest_terms_test.dart` (15).
- `firebase/test/tester_s11b.test.js` (new, 15 tests) + `firebase/test/fixtures/s11b_maps.json` (generated by `s11b_rules_fixture_test.dart` on every `flutter test`).

Results:
- `flutter analyze`: clean. `flutter test`: 2179 passed (baseline 2124 + 55).
- `--branch-coverage` on `test/domain`: every new domain line is covered (`interest_terms.dart`, `interest_projection.dart`, `schedule_generator.dart`, `row_settlement.dart` 100% lines).
- Rules: the exact Dart maps of 12 steps (3 interest creates, 2 collector payments, rateChange, interestWaive, its reversal, interestCapitalise, the rate change's reversal, interestDefer, the collector's closing payment with the `contractActive` flips) pass the **deployed rules unchanged**; each owner step is denied for the collector first, each collector step for a non-member. Full `npm test`: 941 tests, 940 passed on the first run; the one failure was a 20 s timeout in `sprint7c_queue.test.js` while `flutter test` loaded the machine, and that file passed on its own rerun (with `sprint11_interest` and `tester_s11b`: 161 passed).

Key decisions:
- **Stored strings (new):**
  - `loanCreated.meta` for interest loans: `kind: 'interest'`, `rateBps`, `style` (`openEnded` | `fixedPrincipal`). Upfront entries are unchanged.
  - Payment / waiver split: `meta.interestPaise` (regular interest), `meta.principalPaise`, and `meta.deferredPaise` only when > 0. The design text said `meta.interest/principal`; the `…Paise` suffix follows every other money key in `meta` (`cashPaise`, `sanctionedPaise`). Informational only; reports use the replay. For a waiver the split is the **waiver's** share (cash always takes interest first), from a replay with the new payment + waiver.
  - Period-action activity `amountPaise` = the period's unpaid interest from the engine; a reversal's = what the replay applied for the original action (omitted for rate changes and ₹0).
- **Interest create:** owner check in the repository too (`LedgerActor.role`), then `validateInterestLoanTerms` (fee wording "Processing fee"; fixed style ≤ 366 periods; open-ended refused when the per-period interest rounds to ₹0, since the rules need `installmentPaise > 0`). `firstDueDate` is stored as d₁ (anchored, as upfront stores its first row). One batch: contract, disbursement (sanctioned − fee), `nextLoanNo` increment, attachments, `loanCreated`. Only the anchors the frequency uses are stored (`SchedulePrefs.only`), never `kind` on upfront docs.
- **Payment:** the projection is built for `CivilDate.todayIst(clock)` from contract + transactions + events; refused when `amount > payoff(paidOn)` with "The most this loan can take on this date is ₹X (payoff)." (`formatInr`); `refusedOver > 0` is re-checked defensively. Closes when `previewAllocation.closesLoan` (status, `closedAt`, `contractActive` flips, as upfront). Non-active interest loans refuse payments (no late-payment branch; interest loans are never rolled over). `balanceAfter` = payoff on `paidOn` − amount.
- **Foreclosure:** "Close loan" = `payoffProvider` amount through `recordPayment`. Settle for less = the existing `closeWithWaiver`: for interest loans cash + waiver must equal `payoff(paidOn)` and the replay with both must close.
- **Reversal of a payment** on an interest loan reopens when the replay with the reversal is no longer cleared (the upfront `pool < sanctioned` test is wrong for interest loans); `balanceAfter` = payoff today.
- **ContractEventRepository:** one batch = event (ids: event uuid, `activityId` uuid = the activity doc id) + activity from the Task 44 factories. Validation: owner (`PermissionDeniedFailure`), interest kind, status active (reversals: active or closed); rate 1–5000 and ≠ `rateBpsFor(effectiveFrom)` (stored as `rateBpsBefore`), `effectiveFrom` strictly after today and on the loan's period schedule (`isInterestDueDate`); period actions only on a generated period with `dueDate < today` and unpaid regular interest, and no non-reversed action on that date; reason (waive, reversal) required and note optional, trimmed, ≤ 200; a reversal targets a known, non-reversal, not-yet-reversed event (`NotFoundFailure` / `ValidationFailure`). If the replay with the new event closes (or, for a reversal on a closed loan, reopens) the loan, the same batch updates `status` / `closedAt` and the `contractActive` flips follow (a waive/defer cannot close in practice, since payments pay interest before principal; reopening after reversing a waive is tested).
- **Rollover guard:** `RolloverRepository.rollover` throws `ValidationFailure(netCash, interestRolloverMessage)` for any interest loan before anything else. Onboarding stays upfront-only (it never writes `kind`).
- **Listeners:** one whole-collection `contractEvents` listener per company (`companyContractEventsProvider`) feeds the active projections; the detail view uses the per-contract `(contractId, clientRecordedAt)` query. The memo compares each contract's events (sorted by id) like its transactions, so a new / reversed event re-projects only that contract.
- **Closed interest loans in the portfolio:** their full transaction history is needed for the replay (the history listener is windowed), so `historyInterestTransactions` listens to `transactions where contractId in [closed interest ids]` (30 per chunk, re-attached only when the id set changes). With no closed interest loan nothing is attached (and `historyInterestProjections` is `[]` at once).
- `payoffProvider` returns an upfront loan's `outstanding`, so the UI can use it for any loan.

API for Sprint 11c UI:
- `ContractActions.createInterestLoan({required Borrower borrower, required Money sanctioned, required int interestRateBps, required RepaymentStyle repaymentStyle, required Frequency frequency, required CivilDate firstDueDate, required CivilDate disbursedOn, UpfrontMode feeMode = flat, int feeInput = 0, Money? principalPerPeriod, int? preferredWeekday, int? preferredMonthDay, List<int>? scheduleMonthDays, int? everyNWeeks, String? guarantor, String? notes, String? purpose, List<PreparedAttachment> attachments})` → `Future<LedgerWriteResult>`.
- Form preview / validation (pure): `validateInterestLoanTerms(...)` → `List<ValidationError>` (fields `sanctioned`, `upfrontInput`, `interestRateBps`, `principalPerPeriod`, `preferredWeekday`, `preferredMonthDay`, `scheduleMonthDays`, `everyNWeeks`, `firstDueDate`); `interestLoanFigures(...)` → `{fee, netDisbursed, firstDue, periodCount}`; `interestForPeriodPaise(rateBps, principalPaise)`.
- Upfront create / onboard / rollover: `ContractDraft(monthDays:, everyNWeeks:)` (+ `anchors`), `ContractActions.onboard(scheduleMonthDays:, everyNWeeks:)`, `defaultFirstDue(today, f, weekday:, monthDay:, monthDays:, everyNWeeks:)`.
- Providers: `interestProjectionProvider(contractId)` → `AsyncValue<InterestProjection?>`; `payoffProvider(contractId)` → `AsyncValue<Money?>`; `contractEventsProvider(contractId)` → `AsyncValue<List<ContractEvent>>`; `ContractView.events`, `ContractView.interest`; `companyContractEventsProvider`.
- Payments (unchanged signatures): `PaymentActions.record(view:, amount:, paidOn:, mode:, …)` — refusal message carries the payoff; `PaymentActions.closeWithWaiver(view:, cash:, waiver:, reason:, paidOn:, …)` with `cash + waiver == payoff(paidOn)`. Live split for the sheet: `view.interest!.previewAllocation(amount, paidOn)`.
- Owner actions: `ContractEventActions` (`contractEventActionsProvider`): `changeRate({view, effectiveFrom, newRateBps, note})`, `waiveInterest({view, periodDueDate, reason})`, `capitaliseInterest({view, periodDueDate, note})`, `deferInterest({view, periodDueDate, note})`, `reverseEvent({view, eventId, reason})` → `Future<LedgerWriteResult>` (id = the new event). Errors: `PermissionDeniedFailure`, `NotFoundFailure`, `ValidationFailure` with `ContractEventFields.effectiveFrom | interestRateBps | periodDueDate | reason | note | contract`.
- Rate dialog choices: `interestDueDatesAfter(contract, today, count: 3)`; check: `isInterestDueDate(contract, d)`; current rate: `view.interest!.rateBpsFor(d)`.

Known limitations:
- `QuickAmounts` / `validateRecordAmount` in `payment_providers.dart` still use `projection.outstanding`, which for interest loans is principal + interest due to date, not the payoff. The interest Record Payment sheet (Task 49) must use `payoffProvider` / `previewAllocation`; the repository enforces the payoff either way.
- `LoanTermsController` (presentation) does not yet carry `monthDays` / `everyNWeeks`, so a rollover screen prefilled from a semi-monthly / custom loan needs Task 48's pickers before it validates.
- `historyInterestTransactions` loads the full history of every closed interest loan (`whereIn` chunks); fine for Phase 1 volumes, worth a cap or a summary doc if closed interest loans grow into the thousands.
- An owner event that would close a loan is handled (close in the same batch) but cannot occur with the §3 allocation order, so only the reopen path is tested.

**Module Lead — Sprint 11b Review (attempt 1):**
Date: 2026-12-08

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- No critical issues.
- **Engine (45):**
  - 100% line and branch coverage on `interest_projection.dart`.
  - Reproduces the Section 1 reference table: week 4 ₹500 → ₹392 interest + ₹108 principal → ₹9,692.
  - The Stitch 11b/11e figures also match: payoff ₹10,192; 1.5% → ₹147.
  - Benchmark: 18 ms plain, 29 ms under coverage (target < 50 ms).
- **Writes (47):**
  - every action is one batch with exactly one activity;
  - an overpayment is refused with the payoff in ₹ and nothing is written;
  - a payment clears and closes the loan;
  - reversing a payment or an event reopens the loan when the replay says it isn't cleared;
  - the rollover guard is in place.
  - The exact Dart-written maps replay 15/15 against the deployed rules, with each owner step denied for a collector. No rules change was needed.
- **Interpretation to confirm at the human gate:** allocation step 3 (fixed style) pays **overdue principal parts before the current part**, oldest first, per §3. Section 1's text listed the current part first. Oldest-first is conventional, so the engine keeps it unless the user decides otherwise.
- **Accepted naming:** the activity meta stores the split as `interestPaise` / `principalPaise` / `deferredPaise`, matching the other money keys. Task 50 reads these.
- **Fixed in passing:** `rowSettlements` crashed on interest loans, which have no stored installments. It now returns empty.
- **Carried to 11c:**
  - the Record Payment quick amounts and validation must use `payoffProvider` / `previewAllocation` (the repository already enforces the payoff);
  - `LoanTermsController` needs the semi-monthly day pair and every-N-weeks fields (Task 48);
  - **until then, rolling over a semi-monthly or custom upfront loan fails validation.** No such loans exist yet, because the UI can't create them.
- **Flake noted:** `sprint7c_queue.test.js` timed out once while `flutter test` ran concurrently, and passed on rerun.

**Tester — Sprint 11b Results (attempt 1):**

Date: 2026-12-08. New independent tests with hand-computed expectations: `test/domain/ledger/tester/s11b_tester_interest_test.dart` (16) and `test/features/contracts/tester_s11b_repo_test.dart` (4). No production code was changed.

Suites: `flutter analyze` clean. `flutter test` 2199 passed, 0 failed (2179 + 20 tester), including the existing upfront ledger tests and the benchmark. `npm test` (emulator) 941 of 941 passed on the first run. Line coverage on `test/domain`: `interest_projection.dart` 410/410 and `interest_terms.dart` 39/39.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Reference table, ₹10,000 at 2% weekly | happy | Weeks 1–4: opening 10,000 / 10,000 / 9,800 / 9,800; interest 200 / 200 / 196 / 196. 14 Dec ₹400 → 200/200 → ₹9,800. 28 Dec ₹500 → 392/108 → ₹9,692. Next due 4 Jan ₹194 (193.84) | As expected | pass |
| 2 | Reference on 28 Dec before the ₹500 payment | edge | 21 Dec overdue by 7 days; overdue ₹196; due to date ₹392; payoff ₹10,192 | As expected | pass |
| 3 | 2nd example: ₹50,000 monthly at 3%, paying ₹1,500, then ₹6,500, then missing a month, then ₹3,000 | happy | 1,500/0; 1,500/5,000 → ₹45,000; Mar and Apr interest ₹1,350 each; ₹3,000 → 2,700 interest (1,350 overdue + 1,350 current) + ₹300 principal → ₹44,700; next 1 May ₹1,341 | As expected | pass |
| 4 | 2nd example on 15 Mar, with the March period unpaid | edge | 1 Mar overdue, 14 days; overdue ₹1,350; payoff ₹47,700 (45,000 + 1,350 + 1,350 full current) | As expected | pass |
| 5 | Rounding half up (`interestForPeriodPaise`) | edge | 1.5% of ₹9,833 = 147.495 → ₹147; 2% of ₹9,825 = 196.50 → ₹197; 2% of ₹9,824.75 → ₹196 | As expected | pass |
| 6 | Rounding in the engine | edge | Paying ₹375 on 7 Dec → 9,825 → next interest ₹197. A ₹9,833 loan at 1.5% → ₹147 | As expected | pass |
| 7 | Rate change 2% → 1.5% from 28 Dec, recorded 14 Dec; then its reversal | happy | 7, 14 and 21 Dec stay at 2% (200/200/196); 28 Dec is 1.5% → ₹147; payoff ₹10,143; rate history has 1 entry. After the reversal: 28 Dec ₹196 and payoff ₹10,192 | As expected | pass |
| 8 | Waive 21 Dec, then pay ₹500 on 28 Dec | happy | 21 Dec waived (₹196 waived, unpaid 0); the ₹500 → 196 current + 304 principal → ₹9,496; overdue 0 | As expected | pass |
| 9 | Capitalise 21 Dec on 22 Dec, viewed on 4 Jan | happy | 28 Dec period keeps opening ₹9,800 / ₹196 (it started 21 Dec; §3 "periods starting after that date"); 4 Jan opens at ₹9,996 → ₹200 (vs ₹196); overdue ₹196 (28 Dec only) | As expected (my first expectation, 28 Dec opening ₹9,996, misread §3; corrected to the design) | pass |
| 10 | Defer 21 Dec, then pay ₹500 on 28 Dec | edge | Not overdue (`hasOverdue` false), ₹196 deferred; ₹500 → 196/304, deferred 0; payoff ₹9,692; preview ₹9,692 → principal 9,496 + deferred 196, closes; ₹9,496 → deferred 0, stays open; ₹1,000 → no deferred | As expected | pass |
| 11 | Payoff mid-period (24 Dec) | edge | ₹10,192 (includes the full 28 Dec interest); ₹10,193 → `refusedOver` ₹1; ₹10,192 → closes, principal 0 | As expected | pass |
| 12 | Back-dated ₹196 paid on 21 Dec, recorded 29 Dec after the 28 Dec ₹500 | edge | Timeline p1, p2, late, p4; 28 Dec ₹500 re-splits to 196/304 → ₹9,496; 21 Dec paid | As expected | pass |
| 13 | Reversal of the 14 Dec ₹400 | edge | 21 Dec opening ₹10,000 / ₹200; overdue ₹400; principal ₹10,000 | As expected | pass |
| 14 | Upfront loan: `projectAny` vs `projectContract` | happy | Identical outstanding, paid, excess, overdue and row due/paid/status; `interest` null; interest earned and principal recovered ₹0 | As expected. All existing upfront ledger and portfolio tests pass unchanged | pass |
| 15 | Closed interest loan with paid ₹10,800 > sanctioned ₹10,000 | edge | Not in `excessToReview` | Empty | pass |
| 16 | Repository: payment 1 paisa over the payoff (₹10,192.01) | failure | `ValidationFailure` mentioning ₹10,192; no batch, no activity, still 3 transactions | As expected | pass |
| 17 | Repository: payment equal to the payoff (₹10,192) | happy | One batch; `closed` true; status `closed`; `closedAt` Timestamp; replay closed, interest ₹792, principal ₹10,000 | As expected | pass |
| 18 | Repository: a collector calls changeRate, waive, capitalise, defer and reverseEvent | failure | Each throws `PermissionDeniedFailure`; no batches, events or activity | As expected | pass |
| 19 | Repository: owner rate change effective today, or on a non-due date (Tue 5 Jan) | failure | `ValidationFailure`, nothing written. 4 Jan → one batch, before 200 → after 150 | As expected | pass |
| 20 | Full suites (`analyze`, `flutter test`, `npm test`) | regression | Clean / all pass | Analyze clean; 2199/2199; 941/941 | pass |

**Bugs Found:** None.

**Note for the human gate:** a capitalise (and likewise a principal payment) made during a period affects the interest from the *following* period, not the one already running. This matches §3 and the "principal reduction applies to the next period" rule.

**Sprint Test Summary:** 20 passed, 0 failed.

**Human verification (2026-12-08):** the user approved Sprint 11b and confirmed two behaviours as designed:
1. **Fixed-principal allocation:** overdue principal parts are paid first, oldest first, then the current part. This supersedes the order in the Section 1 AC text.
2. **Timing:** principal changes (a mid-period principal payment, or capitalised interest) affect interest from the **next** period. The running period's interest is fixed at its start.

### Sprint 11c
**Sprint Goal:** See Section 3, row 11c. On a device:
- create a ₹10,000 open-ended 2% weekly interest loan;
- record ₹200, then ₹400, and see the split and principal ₹9,800;
- a missed week shows overdue;
- the owner waives it, adds it to principal or defers it, and changes the rate to 1.5% from the next period;
- Close loan shows the payoff and closes the loan;
- a collector sees no owner actions;
- semi-monthly and custom work on an upfront loan too.

**kani-orchestrator:role-ui-team — Task 48 UI create + frequencies:**

Files created/modified:
- `lib/features/contracts/application/interest_loan_draft.dart` (new) — `InterestLoanDraft` (pure): validation via `validateInterestLoanTerms`, fee / net cash, `interestPerPeriod` (`interestForPeriodPaise`), d₁, `dueDates`, `periodCount`, `lastDue`, `preview(count: 3)` (`InterestPreviewRow{date, interest, principal, total}`); `frequencyCadence`.
- `lib/features/contracts/presentation/widgets/loan_terms_controller.dart` — semi-monthly day pair (default 1 & 16, kept ascending), every-N-weeks (default 2, clamped 1–8), ctor prefill `monthDays` / `everyNWeeks`; interest inputs (rate → bps, repayment style, principal per period); `interestDraft(today)` (the fee reuses the upfront Flat / % inputs).
- `lib/features/contracts/presentation/widgets/frequency_picker.dart` (new) — Daily · Weekly · Semi-monthly · Monthly · Custom as wrapping choice chips (keys `frequency_<name>`, wrap key `frequency_toggle`).
- `lib/features/contracts/presentation/widgets/collection_day_picker.dart` — semi-monthly: two day chips (`semi_day_0/1`, "1st" / "16th") opening a 1–31 picker dialog (the other day disabled); custom: "Repeat: Every N weeks" dropdown (`every_n_weeks_picker`) + "On" weekday chips; `collectionDayErrorFields`, `ordinalDay`.
- `lib/features/contracts/presentation/widgets/loan_schedule_fields.dart` — uses `FrequencyPicker` and the new picker params (upfront new / existing / rollover get all five frequencies).
- `lib/features/contracts/presentation/widgets/deduction_fields.dart` (new) — the Flat ₹ / % control extracted from `LoanAmountFields` (same keys), titled per use: upfront interest or "Processing fee (optional)".
- `lib/features/contracts/presentation/widgets/loan_amount_fields.dart` — now uses `DeductionFields` (no visual change).
- `lib/features/contracts/presentation/widgets/contract_kind_toggle.dart` (new) — "Upfront interest · Interest per period".
- `lib/features/contracts/presentation/widgets/interest_terms_fields.dart` (new) — Principal, "Interest rate per period" % (2 decimals) + "₹200 interest due every week · principal repaid any time", repayment style Open-ended / Fixed principal + interest, principal per period + "10 periods · last due 16 Jan 2024", processing fee + "Net cash handover ₹9,800".
- `lib/features/contracts/presentation/widgets/interest_schedule_fields.dart` (new) — frequency, collection day(s), "First due date" (shows d₁), preview.
- `lib/features/contracts/presentation/widgets/interest_preview_card.dart` (new) — "Preview": "2% per period · Processing fee ₹200", 3 rows (date · "₹200 interest · ₹1,000 principal" · total), end line ("10 periods · last due …" / "Principal repaid any time"); tabular figures; semantics summary.
- `lib/features/contracts/presentation/screens/create_contract_screen.dart` — kind toggle under New / Existing; interest steps "Principal & interest" / "Repayment schedule"; submit → `ContractActions.createInterestLoan` (only the anchors the frequency uses); footer "Outflow ₹X · first due ₹Y"; same success snackbar / navigation and inline `AppFailure` error as upfront; attachments, guarantor, purpose, notes shared by both kinds.
- `lib/core/widgets/segmented_toggle.dart` (shared, minimal) — opt-in `wrapLabels` (2-line centred labels) so the two long toggles fit 360dp at 1.3×; default unchanged.
- `lib/features/rollover/presentation/screens/rollover_screen.dart` (shared, minimal) — prefill passes `scheduleMonthDays` / `everyNWeeks`, so rolling over a semi-monthly / custom upfront loan validates (closes the 11b carry-over).
- Tests: `test/features/contracts/s11c_create_interest_screen_test.dart` (15: open-ended + fixed creates at 400×1, 400×1.3, 1200×1 with the stored maps; validation errors with nothing written; helper per frequency; switching back to upfront; upfront semi-monthly (1st/16th → 5th/16th via the dialog) and custom (every 2 → 3 weeks on Monday) previews + saved anchors at the 3 variants), `s11c_interest_loan_draft_test.dart` (6: 200/200/200; 1200/1180/1160 and last due 8 Feb 2027 for the Stitch example; remainder period; invalid; cadence/ordinals; controller pair / clamp / prefill).
- Results: `flutter analyze` clean for my files (one info remains in the teammate's `test/features/contracts/interest_widget_harness.dart`: unnecessary import); `flutter test` 2220 passed, 0 failed (it was run while Task 49 was in progress).

Key decisions:
- The interest inputs live in `LoanTermsController` (one controller per form). The processing fee reuses the upfront Flat / % inputs, so the "existing control" is literally shared (`DeductionFields`). Switching kind keeps the shared values (principal, fee, frequency).
- The frequency picker uses wrapping chips (as in Stitch 11a) instead of the 3-segment toggle, so 5 options stay visible at 360dp and 1.3×. The old toggle key `frequency_toggle` is now on the Wrap, and the label taps in the existing tests still work.
- Custom defaults to every **2** weeks (every 1 week equals weekly); semi-monthly to the 1st & 16th. The day dialog disables the other day of the pair, so the pair is always distinct and is kept ascending.
- Preview rows assume on-time payments (interest on the opening principal; the last fixed period takes the remainder). The engine stays the source of truth after save. The "First due date" field shows d₁ (anchored), which is what the repository stores.
- The upfront title stays "New loan contract" (sentence case, which existing tests assert).

Known limitations:
- The 1–31 day picker is a simple chip grid dialog, not a calendar.
- The onboarding (existing loan) screen gains semi-monthly / custom through `LoanScheduleFields`; onboarding remains upfront-only, as in Phase 1.
- `dart format` touched the teammate's `test/features/contracts/s11c_interest_detail_test.dart` (whitespace only, through a glob).

**kani-orchestrator:role-ui-team — Task 49 UI payment + detail + owner actions:**

Files created/modified:
- `lib/features/payments/presentation/screens/record_payment_sheet.dart` — interest branch `_interestForm` (Stitch 11b): "Interest due now ₹X" / "Principal ₹Y" pills, Interest only / Interest + ₹Q principal (fixed style) / Close loan ₹payoff chips, live split card from `previewAllocation`, payoff refusal, owner "Settle for less" against the payoff; shared `_entryFields` / `_submitArea`; the receipt uses the split. Upfront sheet unchanged.
- `lib/features/payments/presentation/widgets/interest_due_header.dart` (new) — the two header pills + "₹196 overdue + ₹196 current".
- `lib/features/payments/presentation/widgets/interest_split_card.dart` (new) — "How this payment is applied" (interest, deferred, principal, principal after, "Closes the loan"), with a one-line semantics summary.
- `lib/features/payments/presentation/widgets/receipt_share_panel.dart` — optional `principalAfter` ("Principal outstanding ₹X" instead of "Balance").
- `lib/features/payments/application/interest_receipt.dart` (new) — `interestReceiptMessage` ("Received ₹400 (₹200 interest, ₹200 principal) from … via Cash. Principal outstanding ₹9,800. — Company"; "Loan #N closed." on payoff; deferred share listed when > 0).
- `lib/features/contracts/application/interest_labels.dart` (new) — rate labels (`ratePeriodNoun`, `rateShortLabel`, `ratePercentFixed`), `parseRateBps` / `rateChangeError` (0.01–50%, ≠ current, ≤ 2 decimals), `InterestPaymentFigures.of(ip, paidOn)`, `principalPaidByPeriod`, `contractEventLabel`, `interestOverdueLabel`.
- `lib/features/contracts/presentation/screens/contract_detail_screen.dart` — `kind == interest` routes to `_interestBody` (Stitch 11c): header, tiles, overdue / excess / closed / deferred banners, next due, info note, rate history, owner-actions list, period timeline, ledger + attachments as today; expanded = summary left / periods right. Interest footer (overdue, else next due). Owner menu "Change interest rate". Footer bar extracted to `_footerBar` (upfront text unchanged).
- `lib/features/contracts/presentation/widgets/` (new): `interest_summary_tiles.dart`, `interest_period_card.dart`, `interest_status_pill.dart` (7 statuses, colour + icon + label), `interest_rate_history_card.dart`, `interest_events_card.dart` (Undo / "Undone"), `interest_owner_action_sheet.dart` (Stitch 11d), `interest_rate_change_sheet.dart` (Stitch 11e), `undo_interest_event_dialog.dart`.
- Tests (26 new): `test/features/contracts/interest_widget_harness.dart` (`pumpInterest`, `FakeEventActions`), `test/features/contracts/s11c_interest_detail_test.dart` (16), `test/features/payments/s11c_interest_payment_sheet_test.dart` (10).

Results: `flutter analyze` clean; `flutter test` 2246 passed, 0 failed (includes Task 48's parallel tests).

Key decisions:
- **"Interest due now"** = the regular interest a payoff-sized probe pays on the chosen date (overdue + the current period in full); the overdue part = unpaid interest of periods due before that date. The figures follow the date field, so a back-dated payment shows that date's split and payoff.
- **Prefill:** the interest due now (fixed style: + unpaid principal parts up to the current period). The "Interest + ₹Q principal" chip shows only when Q > 0.
- **Refusal** text matches the repository's: "The most this loan can take on this date is ₹X (payoff)."; confirm is disabled and the split card hidden.
- **Settle for less** on an interest loan uses `WaiverSplit(cash, payoff(paidOn))`, so cash + waiver == payoff as the repository requires. Its receipt keeps the existing waiver text.
- **Per-period "Paid … principal":** the engine attributes open-ended principal to no period, so the card sums the replay's allocations dated in the period's window `(d_{k−1}, d_k]` (Stitch shows "₹200 interest + ₹200 principal" on 14 Dec).
- **Owner actions** only on overdue periods with unpaid regular interest, active loans, owners. Keep overdue just closes the sheet. Waive sends the text as the required `reason`; capitalise / defer send it as the optional `note`. Undo (reason required) is offered for active or closed loans, as the repository allows.
- **Rate dialog:** choices = `interestDueDatesAfter(contract, today)` (3, first = "next period"); "current" = `rateBpsFor(selected)`; preview uses today's principal outstanding ("Based on principal ₹9,800"). Opened from the rate-history card or the app-bar menu; bottom sheet on compact, dialog (max 560) on wider windows via `showAdaptiveSheet`.
- **No Reschedule / Rollover** anywhere on interest loans (timeline doesn't use `InstallmentRowCard`; the sheet drops the rollover tab and card).
- Status colours: paid sage, partial/upcoming amber, overdue terracotta, waived neutral, added-to-principal / deferred navy, each with its icon and label.

Known limitations:
- A daily open-ended loan renders every generated period (≤ ~366/year) in the timeline; no filter chips or paging for interest loans yet.
- The rate-change preview is based on today's principal outstanding; a principal payment before the effective date changes the actual figure.
- Task 47's `QuickAmounts` / `validateRecordAmount` remain upfront-only; the interest sheet no longer uses them.

**Module Lead — Sprint 11c Review (attempt 1):**
Date: 2026-12-08

Checklist:
- [x] Component alignment with tech design
- [x] Interface consistency (API contracts match)
- [x] No hardcoded secrets
- [x] Input validation present
- [x] Error handling at integration points

**Findings:**
- No critical issues. On the combined tree, `flutter analyze` is clean and `flutter test` passes 2246/2246.
- **Task 48:**
  - the loan type toggle, interest form, preview and frequency chips on both loan types;
  - the Sprint 11b carry-over is fixed: rollover pre-fills the semi-monthly and every-N-weeks settings.
  - Shared edit: `SegmentedToggle.wrapLabels` is opt-in, and the default is unchanged.
- **Task 49:**
  - the interest Record Payment sheet uses `previewAllocation` and `payoffProvider`, with the repository's refusal wording;
  - the receipt shows the split;
  - the interest detail screen has every status with icon + label, the rate history, and the owner actions list with Undo;
  - the owner action and rate sheets are a bottom sheet on phones and a dialog (≤ 560) on expanded screens;
  - collectors are gated; there is no Reschedule or Rollover on interest loans.
- **Accepted decisions:**
  - The per-period "principal paid" line sums the payments dated inside each period's window. The engine attaches open-ended principal to no period, and this matches Stitch 11c.
  - The sheet's figures follow its date field, so a back-dated payment shows that date's payoff.
- **Known limitations (logged for 11d / follow-up):**
  - a daily loan's timeline lists every period, with no paging;
  - the rate-change preview uses today's principal.
- **The device check is still needed** for the human gate. The emulator wasn't running at review time.


**Tester — Sprint 11c Results (attempt 1):**
Date: 2026-12-08. Widget tests (there was no emulator). I added 15 tests in `test/features/contracts/s11c_tester_create_test.dart` (6) and `test/features/payments/s11c_tester_interest_sheet_detail_test.dart` (9). The team's 47 Sprint 11c tests were re-run and re-checked against the acceptance criteria. `flutter analyze` is clean. Full `flutter test`: 2261 passed, 0 failed. No production code was changed.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | T48 Create an open-ended ₹10,000 loan at 2% weekly, at 400×1, 400×1.3 and 1200×1 (team) | happy | Helper "₹200 interest due every week · principal repaid any time"; 3 preview rows; saved with kind / rate / style / anchors | As expected | pass |
| 2 | T48 Switch Upfront → Interest → Upfront after typing ₹1,00,000 / ₹30,000 (tester) | edge | The upfront fields and schedule preview are identical to before | Identical | pass |
| 3 | T48 Rate 0 and 50.01 are refused; 50 and 0.01 are accepted; a 3rd decimal can't be typed (tester) | failure | Error "Enter a rate between 0.01% and 50% per period." and no preview for 0 / 50.01; ₹5,000 and ₹1 helpers; "1.505" is held as "1.50" | As expected | pass |
| 4 | T48 Fixed style, principal per period ₹10,001 > ₹10,000 (tester) | failure | Inline error; nothing written; ₹10,000 exactly is accepted (1 period) | As expected | pass |
| 5 | T48 Fixed ₹1,000 per period with a ₹200 fee (team) | happy | 1,200 / 1,180 / 1,160; "10 periods · last due 16 Jan 2024"; net ₹9,800 | As expected | pass |
| 6 | T48 Custom N bounds (tester) | edge | The picker offers "Every week" … "Every 8 weeks" and nothing above 8 | As expected | pass |
| 7 | T48 Semi-monthly interest loan with days 15 & 31 (tester) | edge | The other day of the pair is disabled in the dialog; the preview shows 15 Nov, **30 Nov** (31st → month end), 15 Dec; saved `[15, 31]`; one `loanCreated` activity entry carrying the kind and the rate | As expected | pass |
| 8 | T48 Interest create form at 360dp, 1.3× text (tester) | edge | No overflow | None | pass |
| 9 | T48 Upfront semi-monthly and custom: preview and saved anchors (team, 3 variants) | happy | Correct dates / maturity; `scheduleMonthDays` / `everyNWeeks` stored; no `kind` | As expected | pass |
| 10 | T49 Sheet header, chips and live split for ₹500 on 28 Dec (team, 4 variants) | happy | ₹392 due now, ₹9,800 principal, split 392 / 108 / ₹9,692; no Rollover tab | As expected | pass |
| 11 | T49 Type exactly the payoff ₹10,192 and confirm (tester) | happy | "Closes the loan"; the contract doc becomes `closed`; one ₹10,192 payment; the receipt says "Loan #01 closed." | As expected | pass |
| 12 | T49 ₹10,193 (₹1 over the payoff) and ₹0 (tester + team) | failure | Confirm disabled; "…₹10,192 (payoff)." shown | As expected | pass |
| 13 | T49 21 Dec deferred, then Close loan (tester) | edge | Due now ₹196; the split lists "deferred" ₹196; principal after ₹0 | As expected | pass |
| 14 | T49 Upfront sheet unchanged: Rollover tab present (existing `record_payment_sheet_test.dart`) | edge | Passes unchanged | Passes | pass |
| 15 | T49 Receipt strings: ₹400 reference example, ₹500 recorded, deferred + closing (team) | happy | "Received ₹400 (₹200 interest, ₹200 principal) … Principal outstanding ₹9,800. — …" | Exact match | pass |
| 16 | T49 Closed interest loan (tester) | failure | No Record payment button | None shown | pass |
| 17 | T49 Sheet at 360dp, 1.3× text, Close loan selected (tester) | edge | No overflow | None | pass |
| 18 | T49 Detail of the reference loan at 4 variants (team) | happy | Tiles ₹9,800 / 2% / ₹400 / ₹200; overdue banner; periods Paid / Paid / Overdue / Upcoming; no Reschedule | As expected | pass |
| 19 | T49 All 7 statuses at 360dp, 1.3× text (tester + team) | edge | Paid, Partial, Overdue, Waived, Added to principal, Deferred and Upcoming each show a label and an icon; no overflow | As expected | pass |
| 20 | T49 Owner waive / capitalise / defer / keep and undo (team) | happy | One call each with the period date; Waive and Undo need a reason; Keep records nothing | As expected | pass |
| 21 | T49 Waive with a whitespace-only reason (tester) | failure | Confirm disabled; nothing recorded | As expected | pass |
| 22 | T49 Rate change validation: same rate, 0, 60, 1.505 (team) | failure | Each refused with its message; 1.5% → "Next interest ₹147 instead of ₹196" | As expected | pass |
| 23 | T49 Rate change opened mid-period on 30 Dec (tester) | edge | Past / current starts (21 Dec, 28 Dec) not offered; "Mon, 4 Jan · next period" | As expected | pass |
| 24 | T49 Collector on detail and sheet (team + tester) | failure | No period Actions, Change rate, menu, Undo or settle-for-less; can still record and Close loan | As expected | pass |

**Bugs Found:** None.

**Notes:**
- No bug: after a failed submit, an input's error text stays visible for about 170 ms while it fades out. A test has to advance time before asserting the error is gone (row 4).
- Not covered here because there is no emulator: the on-device walk-through in the sprint goal is still needed at the human gate.

**Sprint Test Summary:** 24 passed, 0 failed. Of these, 15 are new tester widget tests. Full suite: 2261 / 2261.

**Human verification, device walk-through (2026-12-08, Pixel Tablet emulator, live project, company Kani & Co, Loan #04):**

Passed:
- New loan → Interest per period at ₹10,000, 2%, weekly, open-ended. The hint shows "₹200 interest due every week", and the preview shows ₹200 interest · ₹0 principal per week.
- Created Loan #04. The detail screen shows the tiles, next due Tue 15 Dec ₹200, and the 15 Dec period **Upcoming**.
- **Record payment:** the chips "Interest due now ₹200" and "Principal ₹10,000", plus "Close loan ₹10,200".
  - ₹400 gives a live split of ₹200 interest + ₹200 principal, leaving ₹9,800.
  - ₹11,000 is refused with "The most this loan can take on this date is ₹10,200 (payoff)." and Confirm is disabled.
- **Receipt:** "Received ₹400 (₹200 interest, ₹200 principal) from QA Test Borrower for Loan #04 on 8 Dec 2026 via UPI. Principal outstanding ₹9,800. — Kani & Co".
- **Detail after the payment:** principal ₹9,800, 15 Dec **Paid**, next due 22 Dec ₹196.
- **Change rate 1.5% from 22 Dec:** 22 Dec becomes ₹147, marked "Rate 2% → 1.5%"; 15 Dec is unchanged.
- **Live Firestore:** contract `kind: interest`, `interestRateBps: 200`, `totalPaidPaise: 40000`; the event `rateChange` effective 2026-12-22, 200 → 150, with its `activityId`.

Bugs sent to the fix pass (attempt 2):
1. **Bug (money):** the rate-change "Effective from" offered the **running** period (15 Dec, already paid) as "next period" and selected it by default, which would re-price paid interest. The repository accepted it.
2. **Display:** the Rate tile showed the future rate (1.5%) while 2% still applies.
3. **Display:** the rate history's first line used the first due date instead of the disbursement date.
4. **Observation:** typing into the empty principal field once produced ₹1,00,000. Not reproduced after clearing the field.

Not exercised on the device: owner actions on an overdue period (no period is overdue yet on a new loan; widget-tested); the collector view.

**kani-orchestrator:role-ui-team — Sprint 11c fix pass (attempt 2):**

Files created/modified:
- `lib/domain/ledger/interest_projection.dart`: adds `interestCurrentPeriodDue(contract, today)` (the first period due date on or after today), `interestRateChangeDates(contract, today)` (the next 3 due dates after it), `InterestProjection.currentPeriodDue`, and `InterestProjection.upcomingRateChange` (the first recorded change after the running period whose rate differs from the running period's rate).
- `lib/features/contracts/data/contract_event_repository.dart`: `changeRate` now refuses `effectiveFrom` on or before `ip.currentPeriodDue`, with ValidationFailure(effectiveFrom, "The rate can change from the next period onwards."). The existing future/on-schedule check stays.
- `lib/features/contracts/presentation/widgets/interest_rate_change_sheet.dart`: the chips come from `interestRateChangeDates`. The first chip is "· next period" and is selected by default. The preview reads "Interest from 22 Dec ₹147 instead of ₹196".
- `lib/features/contracts/presentation/widgets/interest_summary_tiles.dart`: the Rate tile shows the running period's rate (`tile_rate_current`) and adds a secondary line "1.5% from 22 Dec" (`tile_rate_upcoming`) when a future change exists.
- `lib/features/contracts/presentation/widgets/interest_rate_history_card.dart`: the first line is now "… · from <disbursedOn>".
- Tests:
  - new `test/domain/ledger/s11c_rate_change_period_test.dart`: the helpers and the upcoming-change branches;
  - new `test/features/contracts/s11c_rate_change_fix_test.dart`: the device case Loan #04 (Tue 8 Dec, ₹400 paid). The repository refuses 15 Dec and accepts 22 Dec and 5 Jan, and refuses mid-period. The sheet chips are 22 Dec · next period (selected), 29 Dec and 5 Jan, plus the preview and confirm at 400 and 1200 widths. The tile shows the current rate and the "from" line, and the history starts 8 Dec 2026;
  - a principal-field test added to `s11c_create_interest_screen_test.dart`;
  - expectations updated in `s11c_interest_detail_test.dart` (history "from 30 Nov 2026", preview text) and `s11c_tester_interest_sheet_detail_test.dart` (on Wed 30 Dec the running period is 4 Jan, so the next period is 11 Jan; the old test encoded the bug).

Key decisions:
- "Current period" is defined from the schedule (the first due date ≥ today), not from `nextDue`. `nextDue` skips a paid running period, which is exactly the device case. On a due date, that day's period is the running one.
- The sheet's "Current x%" banner and the "same rate" check still compare against the rate of the chosen period, so a second change after an already-recorded future change compares correctly.
- `firestore.rules` does not mirror the next-period rule. Rules cannot compute the schedule; this is the same as the existing "future due date" rule, which is client-only.

Known limitations:
- Observation (principal "1,00,000"): not reproduced. The controller starts empty (the "0" is only a hint) in both modes, and switching Upfront → Interest does not inject text. A widget test types "10000" key by key and gets "10,000", also after switching modes. The likely cause is on the device side (IME or caret). No code change was made; re-check on the device.
- `flutter analyze` is clean; `flutter test` passes 2274 (baseline 2261 + 13).

**Device re-check after the fix pass (2026-12-08, Pixel Tablet, Loan #04, debug build with the fixes):**
- Bug 1 fixed: "Change interest rate" offers **Tue 22 Dec · next period** (selected), 29 Dec and 5 Jan. The running 15 Dec period is not offered. The preview reads "Interest from 22 Dec ₹123 instead of ₹147" at 1.25%. Closed without saving.
- Bug 2 fixed: the Rate tile shows "2% / week" with a secondary line "1.5% from 22 Dec".
- Bug 3 fixed: the rate history reads "2.00% per week · from 8 Dec 2026", then "1.50% per week · from 22 Dec 2026".
- Observation 4 not reproduced: in a fresh Interest-per-period form, typing 10000 into the principal field gives ₹10,000. Left without creating a loan.

New minor findings (non-blocking; carried to Sprint 11d, Tasks 50–51):
- The rate sheet header says "Current 1.50% per week" (the latest scheduled rate) while the tile says 2%. It should show the rate in effect now, with the scheduled one beside it.
- The borrower panel's loan card for an open-ended interest loan shows "2% cleared · 1/2 cycles", which is upfront-loan wording. It needs interest-loan wording (listing check, Task 51).
- The dashboard's 8-week chart caption shows "collection rate 0% · ₹400 of ₹0" when a payment arrives before the first due date (dashboard, Task 50).

### Sprint 11d
**Sprint Goal:** The dashboard shows Interest earned. The calendar and overdue list show interest-loan periods, with no Reschedule. The PDF and Excel reports split interest from principal, with upfront totals unchanged. Activity shows the 4 new types. CLAUDE.md and the listing are updated. Extra scope: the 3 display findings carried over from the Sprint 11c device check (rate sheet header, borrower loan card wording, dashboard chart caption when nothing was due).

**kani-orchestrator:role-ui-team — Task 51: content + docs:**

Files created/modified:
- `CLAUDE.md` — new "Interest loans" rule block under Firestore & offline rules: `projectAny` (`domain/ledger/ledger.dart`) is the single projection entry point, routing by `Contract.kind` (absent = upfront) to `contract_projection.dart` or `interest_projection.dart`; interest/principal splits derived by the replay, activity `meta.interestPaise/principalPaise/deferredPaise` informational only, reports use the replay; `contractEvents` immutable and owner only, corrections are `eventReversal`; no Reschedule for interest-loan periods (no installment docs).
- `docs/play-publishing-checklist.md` — the "Borrowers and loans" listing bullet now also covers interest charged each period, as a record the lender keeps; the mock-errors check line records the 2026-12-08 recheck.
- `docs/kani/runs/2026-11-20-...claudemd.md` — Section 0 "Stitch screen inventory" gains a 6-row table of the interest-loan screens 11a–11f with their IDs.

Key decisions:
- Every CLAUDE.md claim was checked against code first: `projectAny` + `contract.isInterest` routing in `ledger.dart`; `@Default(ContractKind.upfront)` + `unknownEnumValue: upfront` and `contractKindToJson` (omits upfront) in `contract.dart`; `meta` keys and the "informational activity snapshot (reports use the replay)" comment in `activity_builder.dart`; `contractEvents` rules (`allow create: if owner(cid)`, `allow update, delete: if false`) and `eventReversal` in `firestore.rules` / `contract_event.dart`; `onReschedule` only when `r.installmentId != null` in `contract_detail_screen.dart`.
- There is no main Stitch screen-ID table in Section 2 (only per-addendum tables, and the 11d addendum table at §2 is already filled). The project-wide list is the Section 0 "Stitch screen inventory", so the rows went there. Sections 2 and 3 are untouched.
- Play listing: no android/fastlane or other store-listing files exist; the only listing copy is in `docs/play-publishing-checklist.md` §4. It already had no lending-offer wording. The only change was the loans bullet, which described upfront interest only and so no longer matched what the app does. The new wording is bookkeeping ("record … the interest it charges each period"), with no rates or offers. Data safety already declares "interest" under Other financial info, and the Financial-features answer is unchanged.

Known limitations:
- The borrower panel loan-card wording ("x% cleared · n/N cycles" on interest loans), carried over from Sprint 11c with a "listing check, Task 51" tag, is Dart UI and out of scope for this docs-only task. It belongs with Task 50 (borrower card UI).
- The in-app Privacy/Terms text was not changed. It does not describe loan types.

**kani-orchestrator:role-ui-team — Task 50 (C): activity visuals, rate sheet header, interest loan card:**

Files created/modified:
- `lib/domain/activity/activity_feed.dart` — new pure helpers: `isActivityReversal`, `activityEventTone`, `activityEventLabel` (reversals read "Rate change reversed", "Interest waiver reversed", "Interest to principal reversed", "Interest deferral reversed"), `ActivityDetailLine`, `activityRateMove` ("2% → 1.5%", swapped on a reversal), `activityInterestDetails` (rate + effective from / period due / payment or waiver split from `meta.interestPaise/principalPaise/deferredPaise`), `activityInterestBrief` (one-line feed text).
- `lib/domain/activity/activity_builder.dart` — `activitySummary` for a rate change no longer prints "null → null" when `changes` is absent.
- `lib/features/activity/presentation/activity_visuals.dart` — `activityEventPill(ActivityEvent)`: a reversal gets an undo icon, terracotta tone and the "… reversed" label (colour always with icon and label). `activityTypePill(type)` is unchanged and still used by the attachments test.
- `lib/features/activity/presentation/widgets/activity_tile.dart` — uses `activityEventPill`; the detail line puts the interest brief first, then the reason ("2% → 1.5% from 22 Dec · Reason: …", "Period due 15 Dec", "Interest ₹200 · Principal ₹200 · Deferred ₹50").
- `lib/features/activity/presentation/widgets/activity_detail_pane.dart` — uses `activityEventPill`, adds labelled interest lines (keys `activity_detail_line_<label>`, money through `MoneyText`). The rate change's duplicate before → after table is hidden when the lines show it.
- `lib/features/contracts/presentation/widgets/interest_rate_change_sheet.dart` — the header pill now shows the running period's rate (`ip.rateBpsFor(ip.currentPeriodDue)`) plus "· 1.50% from 22 Dec" from `ip.upcomingRateChange`. The preview baseline (`current = rateBpsFor(chosen date)`) is unchanged.
- `lib/features/borrowers/presentation/widgets/active_contract_card.dart` — for an interest loan (`projection.interest != null`): Principal / Outstanding / Interest collected figures and "Next due 22 Dec ₹147" (`ip.nextDue`), with no cleared bar or cycles. The upfront path is moved into `_upfrontFigures` unchanged. The Record button is unchanged.
- `test/features/activity/s11d_interest_activity_test.dart` — domain helpers plus tile and detail widgets at 400/1280 (rate, reversal, waiver, payment split).
- `test/features/borrowers/s11d_interest_card_test.dart` — interest card (₹10,000 / ₹9,800 / ₹200, "Next due 22 Dec ₹147", no cycles) and upfront card unchanged, at 400/1280.
- `test/features/contracts/s11d_rate_sheet_header_test.dart` — header "Current 2.00% per week · 1.50% from 22 Dec", preview "₹98 instead of ₹147" on 22 Dec, and no upcoming suffix without a change.

Key decisions:
- The interest card reads `ContractProjection.interest` (already carried by `projectAny` / `toContractProjection`), not `interestProjectionProvider`. This means no per-card Firestore listeners and no new codegen.
- `ContractHeaderCard` is not reachable for interest loans: `contract_detail_screen._body` returns `_interestBody` (its own header + `InterestSummaryTiles`) before the summary list using `ContractHeaderCard` is rendered, so it was left unchanged.
- The display rules live in the domain (`activity_feed.dart`) so they are unit-tested without widgets. A reversal is always terracotta ("cancel, reversal" tone) whatever the original type's tone.
- No new @riverpod or freezed code, so build_runner was not needed.

Known limitations:
- Whole-project `flutter analyze` currently reports issues only in files other team members are editing in parallel (at the last run: `test/features/dashboard/interest_surfaces_ui_test.dart` and `test/features/reports/report_interest_renderers_test.dart`). Analysis of `lib/domain/activity`, `lib/features/activity`, `lib/features/borrowers`, `lib/features/contracts` and the new tests is clean.

**kani-orchestrator:role-ui-team — Task 50 (B): reports interest/principal split:**

Files created/modified:
- `lib/domain/reports/report_model.dart` — `ReportData` gains `interestLoans` (Q5), `interestTransactions` (Q7), `contractEvents` (Q6), all defaulting to empty; `CollectionItem` / `WaiverRow` gain nullable `interest` / `principal` (null = upfront loan); new `InterestActionKind` + `InterestActionRow`; `ReportSummary` gains `hasInterestLoans`, `interestCollected`, `principalCollected`, `interestWaived`, `interestCapitalised` (default false / zero); `ReportModel.interestActions` + `hasInterestLoans`, carried by `withMeta`.
- `lib/domain/reports/report_builder.dart` — replays each interest loan once with `projectInterestLoan` and attaches the replay split to payments and waivers dated in the range; lists waive / capitalise actions recorded in the range; sums the new totals from the item rows.
- `lib/domain/ledger/interest_projection.dart` — small addition: `InterestPeriod.actionEvent` (the event that applied the period's waive / capitalise / defer) so reports can date and attribute an action. Replay behaviour unchanged.
- `lib/features/reports/data/report_repository.dart` — Q5 `contracts where kind == 'interest'`, Q6 the whole `contractEvents` collection, then Q7 every transaction of the interest loans touched in the range (`contractId whereIn`, 30 ids per query). These use the same server-first / cache fallback as Q1–Q4.
- `lib/features/reports/data/report_format.dart` — `InterestSplitLine` + `interestSplitLines(m)`, shared by the preview, PDF and XLSX (empty when the report has no interest-loan entry).
- `lib/features/reports/data/pdf_report_renderer.dart` — "Interest loans" summary table; Interest / Principal columns on the waivers table; an "Interest waived or added to principal" table. All appear only when `hasInterestLoans`.
- `lib/features/reports/data/xlsx_report_renderer.dart` — "Interest loans" summary rows; Interest / Principal columns and totals on Collections and Waivers; an "Interest actions" sheet. All appear only when `hasInterestLoans`.
- `lib/features/reports/presentation/widgets/report_preview_card.dart` — `_InterestRows` labelled rows (key `report_interest_split`) under the Collected tile, shown only for interest loans.
- `test/domain/reports/report_interest_test.dart` (new, 13 tests) — reference split ₹792 / ₹308; window scoping; history outside the window still driving the split; reversed payment; waiver split and reversed waiver; waive + capitalise dated by recording (defer not listed; reversed action dropped; no-op waive not listed); upfront unchanged; mixed upfront + interest.
- `test/features/reports/report_interest_sample.dart` (new) — the November upfront sample plus two interest loans (payments, waive, capitalise, early-closure waiver).
- `test/features/reports/report_interest_renderers_test.dart` (new, 9 tests) — model totals; XLSX summary, Collections, Waivers and Interest actions match the model; the upfront workbook has no interest output; the PDF renders; preview shows the split only for interest loans.
- `test/features/reports/report_repository_test.dart` — +1 test for Q5–Q7 and the cache fallback.

Key decisions:
- **Range figures come from the replay's per-item results, not lifetime totals.** `InterestProjection` exposes lifetime totals, so each payment or waiver dated in the range takes its own `InterestAllocation`, with interest = regular + deferred, matching how `interestCollected` is defined. Owner waive / capitalise actions are dated by the IST day of `clientRecordedAt`, the same date the replay's timeline uses. A reversal, and a payment or waiver reversed since, carry a zero split because the replay drops both. Every summary total is Σ of the item rows, so the preview, PDF and XLSX all match.
- **`projectInterestLoan` is called directly, not `projectAny`.** `projectAny` returns the `ContractProjection` adapter, which drops `allocations` and the per-period actions. Upfront loans are never projected by the report, so their path is untouched.
- **Upfront reports are byte-for-byte unchanged.** Every new row, column, table and sheet depends on `hasInterestLoans`, which is true only when an interest-loan item, waiver or action is in the range. All existing report tests pass unchanged.
- **Q7 reads each touched loan's whole transaction history, not just the window.** The replay needs it because a split depends on earlier payments. It is limited to interest loans with a Q1 row or an in-range event.
- Deferrals are not listed or totalled: deferred interest is still owed, and when it is collected later it shows up in Interest collected.
- No @riverpod or freezed changes, so build_runner was not needed.

Known limitations:
- For interest loans, Interest + Principal collected can differ from Collected in two cases: a payment in the range whose reversal falls after the range (Collected counts it; the replay has dropped it), and overpayment excess (which the write path refuses). Both are documented on `CollectionItem`.
- A back-dated payment or reversal recorded later re-splits earlier entries, so re-running an old range can give a different split. This is intended: the replay is the source of truth.
- If the phone is offline and the interest loan or its history is not in the cache, its entries show without a split (the "may be incomplete" banner already covers this).
- PDF parity is checked through `interestSplitLines` and a successful render; the compressed PDF text is not parsed.

**kani-orchestrator:role-ui-team — Task 50 (A): dashboard Interest earned, calendar/overdue check, chart caption:**

Files created/modified:
- `lib/domain/ledger/portfolio_metrics.dart` — `PortfolioMetrics.interestLoanCount` (interest projections passed in, active + history window) and `showsInterestEarned` (`interestLoanCount > 0 || interestEarned > 0`); `DueRowItem.isInterest` / `OverdueItem.isInterest` (default false), set from `contract.isInterest`.
- `lib/features/dashboard/presentation/widgets/interest_earned_card.dart` — new: Stitch 11f "Interest earned this month" card (sage tint, trending-up icon, `currencyDisplay` amount via `MoneyText`, "Principal recovered ₹x", "From interest-per-period loans"), one semantics label.
- `lib/features/dashboard/presentation/screens/dashboard_screen.dart` — shows the card only when `showsInterestEarned`: under the KPIs on compact/medium, above the receivable breakdown in the 4-column side on expanded.
- `lib/features/dashboard/presentation/widgets/collections_chart.dart` — caption moved to the pure `collectionsSummary(name, totals)`: due > 0 → rate line (unchanged); due 0 and collected ≠ 0 → "₹400 collected · nothing was due"; both 0 → "Nothing due or collected in 8 weeks". The semantics summary uses the same string.
- `lib/features/dashboard/presentation/widgets/due_row_card.dart` — interest periods read "Interest · period n" instead of "Inst. n/N" (an open-ended loan has no N).
- `lib/features/overdue/presentation/widgets/overdue_detail_pane.dart` — interest rows read "Period n · date" under "Missed periods".
- `test/features/dashboard/interest_surfaces_test.dart` — unit: an interest period reaches `dayItems`/`calendarBuckets`, `overdueList`, the notification plan (overdue nudge) and the 8-week chart due; `showsInterestEarned` true/false; `collectionsSummary` three cases.
- `test/features/dashboard/interest_surfaces_ui_test.dart` — widgets: no card for upfront-only and card ₹200 / principal ₹0 with an interest loan (400 and 1024); overdue tracker lists the interest loan with no Reschedule (400 and 1024, detail pane "Period 2 · 6 Nov"); calendar day 6 Nov shows `due_row_c7_2` "Interest · period 2" with Record and no Reschedule; chart caption "8 weeks collection rate 50% · ₹200 of ₹400" with interest periods as due; caption + semantics for due 0 (with and without collections).

Key decisions:
- Verification result: calendar, overdue tracker and notifications all read `portfolioProvider`, whose active projections come from `ProjectionMemo` → `projectAny`, so interest periods were already present. The only Reschedule action in the app is on `InstallmentRowCard` in the contract detail, already gated by `r.installmentId != null` (interest loans render `_interestBody`, covered by `s11c_interest_detail_test`). Calendar, overdue and due-row cards have no Reschedule, so no gating fix was needed. The missing pieces were labels only ("Inst. 2/2" on an open-ended loan).
- The card shows the this-month figures (`interestEarnedThisMonth` / `principalRecoveredThisMonth`) as in Stitch 11f. The window-wide `interestEarned` only drives visibility, because its window is "loaded transactions", not a period a user would recognise.
- The card is shown whenever the company has an interest loan, even at ₹0 this month, so it does not disappear at the start of a month.
- No new @riverpod or freezed code, so build_runner was not needed.

Known limitations:
- Notification bodies for an interest period use the generic per-row copy ("… ₹x due today"). It has no installment wording, so it was left unchanged.

**Module Lead — Sprint 11d Review (attempt 1):**
Date: 2026-12-08

Checklist:
- [x] Component alignment with tech design (Task 50 A/B/C, Task 51, and the 3 carried-over 11c display findings)
- [x] Interface consistency: reports replay through `projectInterestLoan` (the adapter drops splits); `InterestPeriod.actionEvent` is a read-only getter and engine tests are unchanged; activity reads the meta keys `interestPaise` / `principalPaise` / `deferredPaise` as agreed in Sprint 11b
- [x] No hardcoded secrets
- [x] Input validation: no new inputs; the rate sheet's validation is unchanged (s11c tests pass)
- [x] Error handling: reports fall back to the cache with the existing "may be incomplete" notice, and rows without a split render without one

Verification run by the orchestrator: whole-project `flutter analyze` reports no issues, and `flutter test` passes all **2335** tests (baseline 2274, +61).

**Findings:**
- No blocking issues.
- `portfolio_providers.dart` / `.g.dart` appear in `git status`. The diff is Sprint 11 Task 47 work (closed interest-loan replays), not a stray edit from this sprint.
- Accepted limits (reports): interest + principal can differ from Collected when a payment is reversed after the range ends; a back-dated entry re-splits earlier payments; deferred interest is not totalled until it is paid.

**Human verification, device walk-through (2026-12-08, Pixel Tablet, Kani & Co, Loan #04):**

Passed:
- **Dashboard:** "Interest earned this month ₹200 · Principal recovered ₹200 · From interest-per-period loans". The caption reads "₹400 collected · nothing was due".
- **Borrower panel card:** Principal ₹10,000 · Outstanding ₹9,800 · Interest collected ₹200 · Next due 22 Dec ₹147 · Record ₹147.
- **Report preview, this month (offline, from the cache):** an Interest loans block showing interest ₹200, principal ₹200, waived ₹0, added to principal ₹0.
- **Activity:** "Changed rate on Loan #04 … 2% → 1.5% from 22 Dec" with a "Rate changed" pill. The payment shows "Interest ₹200 · Principal ₹200".

Bug found and fixed in this pass:
- **Bug:** the borrower Ledger tab and Recent receipts showed "Bal ₹9,600" after the ₹400 payment; it should be ₹9,800. `summarizeBorrower` subtracted the whole payment from `sanctioned`.
- **Fix** (`lib/domain/ledger/borrower_summary.dart`): an interest-loan row takes `principalAfter` from the active replay's `allocations`; a disbursement shows the principal. Rows the replay cannot place show no balance rather than a wrong one: reversals, reversed payments, and loans without an active replay.
- **Tests:** `test/domain/ledger/s11d_interest_ledger_balance_test.dart` (4 tests).
- **Verification:** whole-project `flutter analyze` is clean and `flutter test` passes **2339**.
- Not re-checked on the device: the app locked after the reinstall.

Minor, not fixed: the rate-change activity row repeats "2% → 1.5%" in both its title and its subtitle.

## 5. Final Review & Full Regression
> Filled by: Module Lead (combined review) + Tester (full feature regression)

_Base run (Sprints 1–9e): pending. Sprint 9e (content + Play upload) has not run yet._

### 2026-12-02 feature: contact picker, attachments, borrower location (Sprints 10–10d)

**Module Lead — Combined Review:**
Date: 2026-12-03
Sprints reviewed: 4 (10, 10b, 10c, 10d)
Sprints skipped: none

**Cross-Sprint Integration Checklist:**
- [x] Interfaces between dependent sprints match as designed
- [x] Non-functional requirements (security/error handling/performance) hold across the full feature
- [x] No gaps left by skipped sprints, or gaps are explicitly acceptable

**Findings:**
- **10 → 10b:** borrower writes match the deployed member-location rule (`onlyChanged(['location', 'updatedAt'])`, `capturedBy` only on change, omitted rather than null). The 10b tester replayed an owner edit after a collector's capture and it held. `borrowerLocationSet` is an any-member activity type in both the domain and the rules.
- **10 → 10c:** the 10c tester replayed the exact maps the repository and outbox write against the deployed rule set: payment + attachments, reversal, add-later, markUploaded, owner remove, the no-overwrite Storage create. All were allowed or denied as designed, so there is no drift between `attachment.dart` / `ModelCodecs` and `firestore.rules` / `storage.rules`.
- **10c → 10d:** Report Q4 filters on `parentKind == 'transaction'` and `removed == false`, which are the same field names and enum values the 10c repository writes. Counts key on `txId`, which 10c sets equal to `parentId` for transaction parents, and the rules enforce it.
- **10b → 10c (shared UI):** the attachment viewer respects the landscape cutout insets from Task 40. The `adaptive_scaffold.dart` rail and body inset logic is not duplicated per screen.
- **Activity feed across sprints:**
  - the 3 new types have labels, icons and tones (Sprint 10), and are written by 10b and 10c;
  - payments carry `meta.attachments` instead of a second entry, so the rule of one activity per action holds;
  - collectors may create `attachmentAdded` and `borrowerLocationSet` but still cannot read the feed.
- **Non-functional requirements across the whole feature:**
  - **Security:** both Storage and Firestore check membership. Attachments are soft-remove only, there are no deletes, and the Storage rules deny overwrites.
  - **Permissions:** the merged release manifest was re-checked after every package-adding sprint (10, and again in 10b and 10d). It contains no READ_CONTACTS, CAMERA, media/storage or background-location permission. Photo EXIF/GPS is stripped.
  - **Error handling:** picker, location, outbox (backoff → failed → Retry) and viewer (offline, no PDF app) failures each have a user-facing state.
  - **Performance:** uploads run one at a time on compressed images. Report Q4 reads all active transaction attachments (metadata only), which is accepted for now; scope by `txId` later if counts pass ~10k.
- **Accepted residual risks (carry into Section 6 "What to Watch"):**
  1. Uploads run only while the app process is alive; there is no WorkManager background upload.
  2. If the "uploaded" status update times out after the file landed, a doc can stay `pending`, and others would see "Waiting for upload".
  3. A phone lost or wiped before syncing loses its queued files.
  4. Image compression (HEIC, PNG, large camera photos), `open_filex` share/open paths and both landscape rotations were verified only by the human gates, not by automated device tests.
  5. Storage files are in us-east1 while Firestore is in asia-south1. This is disclosed in the privacy policy.
- **Release dependencies:** before submitting the Data safety form, redeploy hosting so the new privacy and delete-account pages go live. The Play internal upload (Sprint 9e) should ship a build that contains Sprints 10–10d. Sprint 9e's own CLAUDE.md `ActivityWriter` rule is still outstanding.

**Tester — Full Feature Regression:**
Date: 2026-12-03. Fresh runs:
- `flutter analyze`: no issues.
- `flutter test`: **1913 passed**, 0 failed.
- `cd firebase && npm test`: **797 passed** (25 files), 0 failed.
- `dart run tool/check_manifest_permissions.dart`: OK.

Each row cites the automated evidence. Rows marked *human gate* are device behaviours confirmed only through the user's sprint verification approvals (10b, 10c, 10d); no emulator was attached to the automated runs.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | Contact picker: button in the phone field opens the system picker; picked `098450 12890` fills as `98450 12890` and saves as `+919845012890` | happy | Fill, normalise, E.164 | `borrower_contact_location_test`, `indian_phone_test` | pass |
| 2 | Contact picker: every accepted form (`+91`, `0091`, `0`, separators, NBSP/tab) normalises; the formatter is bypassed for picked values | edge | Same national number | `pickedPhoneText` + tester normalisation cases | pass |
| 3 | Contact picker: an invalid pick (foreign/landline/toll-free) shows the raw text plus the validation error; cancel is a no-op; channel errors show the snackbar and don't crash | failure | Error shown, nothing saved | Widget tests for each error code | pass |
| 4 | Contact picker: a typed name is not overwritten; an empty name is filled; the duplicate-phone warning fires for picked numbers | edge | As stated | Widget tests | pass |
| 5 | No READ_CONTACTS / CAMERA / storage / media / background-location permission in the merged release manifest; fine and coarse present | validation | Clean | Manifest check OK; `open_filex` injections removed with `tools:node="remove"` | pass |
| 6 | Location capture: a fix shows "±N m" plus the time; > 100 m warns but saves; 100 m is not poor | happy/edge | As stated | `location_service_test` (11), widget tests | pass |
| 7 | Location failures: denied, permanently denied (Open settings), services off (Open location settings), 45 s timeout; the borrower can always be saved without a location | failure | Plain message plus action, never throws | Sealed `LocationResult` tests and widget states | pass |
| 8 | Profile Location row: "No location saved" plus Set; Directions → `google.com/maps/dir/?api=1&destination=lat,lng` externally, with fallback `geo:` | happy/failure | As stated | `maps_launcher_test`, profile widget tests | pass |
| 9 | A collector sets, replaces or clears a location: location-only write allowed; name, phone, notes, archive or another company denied | auth | Rules enforce | `sprint10_attachments` + tester rules cases | pass |
| 10 | Location activity: one `borrowerLocationSet` or `borrowerEdited` entry in the same batch; none for a no-op; no raw coordinates anywhere | integration | As stated | Repository tests (`fake_cloud_firestore`) + 10b tester JSON check | pass |
| 11 | **Cross-sprint:** an owner edit after a collector's capture keeps `capturedBy`, and the deployed rule `l == prev` holds | integration | Allowed, no location change | 10b tester case 10 | pass |
| 12 | Attachments: record payment with photo + PDF → 1 tx + n attachment docs + 1 `paymentRecorded` (`meta.attachments: n`) in one commit; no `attachmentAdded` | happy/integration | As stated | `tester_s10c.test.js` exact-map replay against the deployed rules + Dart batch tests | pass |
| 13 | Attachments: add-later (payment, contract, borrower) → n docs + 1 `attachmentAdded`; a reversal carries its own attachments | happy | As stated | Repository tests + rules replay | pass |
| 14 | Attachment shape: optional fields absent (not null); `txId`/`contractId` per parent kind; `storagePath` exact | validation | Accepted by rules; mismatches denied | Rules tests (parent mismatch, wrong path) | pass |
| 15 | Limits: 10 active per item (the 11th blocked, with the reason shown); caption ≤ 80; PDF ≤ 10 MB; image ≤ 3 MB after compression; disallowed types rejected | edge/failure | Inline message; rules deny oversize | Preparer, UI and rules tests | pass |
| 16 | Offline outbox: the manifest survives a restart; uploads one at a time; backoff 30 s → 2 m → 10 m → 30 m; denied ×3 → failed → Retry; a doc not yet on the server defers without counting as a failure | failure/edge | As stated | `attachment_outbox` tests (fake gateway and clock) | pass |
| 17 | A copy failure writes nothing; a commit failure drops the queued files; orphans are cleaned after 1 h | failure | No partial state | Commit tests | pass |
| 18 | **Cross-sprint:** the outbox runner starts only with a signed-in uid **and** an active company; it restarts on company switch; it is per uid (sign-out keeps files; another user gets their own outbox) | integration | As stated | Code trace of `attachmentOutboxRunner` / `attachmentOutbox` providers (`app.dart` listens) + outbox tests | pass |
| 19 | Storage: a member uploads a matching file; non-member, overwrite, delete, wrong type and oversize are denied; a member reads, a non-member is denied | auth | Rules enforce | `sprint10_storage` + `tester_s10c` | pass |
| 20 | Status: Waiting to upload / Uploading / Upload failed · Retry / others' "Waiting for upload from {name}'s phone" / "Available when online"; never colour-only | happy/validation | Icon plus label | Attachment UI tests | pass |
| 21 | Viewer: pinch-zoom; PDF opens in the device viewer, or Share is offered when none exists; Share uses a `.jpg`/`.pdf` temp name | happy/failure | As stated | Widget tests with launcher fakes; real device: *human gate* 10c | pass |
| 22 | Remove: owner only (UI + repository + rules); soft-remove plus `attachmentRemoved` with the optional reason; un-remove denied; collector denied | auth | As stated | UI, repository and rules tests | pass |
| 23 | Borrower attachment picker shows exactly "For Aadhaar, upload only the masked Aadhaar (first 8 digits hidden)." | happy | Exact text | Widget test | pass |
| 24 | Reports: the XLSX itemised Collections sheet has a numeric Attachments column; removed files excluded; a reversal counts only its own | happy/edge | As stated | Builder and XLSX tests | pass |
| 25 | Reports: the PDF "Files" column shows plain numbers (no paperclip glyph in the bundled fonts, so no tofu); PDF == XLSX == preview totals unchanged with attachments present | edge/integration | As stated | Font-glyph test + parity tests on the sample with attachments | pass |
| 26 | Reports Q4 falls back to cache offline and keeps "may be incomplete" | failure | Flag set | Repository test | pass |
| 27 | Privacy (hosted + in-app): identical headings; same "Last updated"; states us-east1 files / asia-south1 Firestore, on-tap location, single-contact picker, masked Aadhaar, soft-remove retention | validation | Accurate and in parity | `privacy_parity_test` (new) | pass |
| 28 | Checklist §8a: Photos, Files and docs, Precise location added; "Not collected" corrected; §4 listing has no banned or credit wording (trimmed 2026-12-03 at the user's request) | validation | As stated | Manual review | pass |
| 29 | Landscape cutout: `NormalTheme` `shortEdges` in all 4 `values*`; rail colour fills x = 0; content offset ≥ 48 for left and right cutouts at phone and tablet sizes; portrait unchanged | happy/edge | As stated | `landscape_cutout_test`; real device: *human gate* 10b | pass |
| 30 | Layouts survive 1.3× text: borrower form/profile, the borrower list at 915×412, attachment strip, Record Payment | edge | No overflow | Widget tests at 1.3× | pass |
| 31 | Image compression on real HEIC, PNG and large camera files; PDF picker on Android 13+; share to WhatsApp/Gmail; GPS in airplane mode; tablet rotation mid-pick | integration | Works on a device | Not automatable here: *human gate* approvals for 10b and 10c only | not run (human-gated) |

**Bugs Found:** none.

**Test Summary:**
- Total tests: 31 regression cases (backed by 1913 Flutter + 797 rules automated tests).
- Passed: 30.
- Failed: 0.
- Not run: 1. Row 31 is device-only and relies on the human sprint gates.
- Acceptance criteria coverage: every acceptance-criteria group in the 2026-12-02 addendum is covered: contact picker, location, attachments adding / viewing-sharing-removing, Aadhaar guidance, reports, content and compliance, the quality bar, and landscape cutout. That is 9 of 9 groups.

### 2026-12-03 (b) feature: interest loans, Phase 1 (Sprints 11–11d)

**Module Lead — Combined Review:**
Date: 2026-12-08
Sprints reviewed: 4 (11, 11b, 11c, 11d)
Sprints skipped: none

**Cross-Sprint Integration Checklist:**
- [x] Interfaces between dependent sprints match as designed
- [o] Non-functional requirements (security/error handling/performance) hold across the full feature. One error-handling gap: the payoff check for back-dated payments (Finding 1).
- [x] No gaps left by skipped sprints, or gaps are explicitly acceptable

**Findings:**

1. **Defect (money, medium): a back-dated payment can be accepted above what the loan still owes, and closes the loan with excess.**
   - **Where:**
     - `lib/features/payments/data/payment_repository.dart:622-633` validates `amount ≤ ip.payoff(cmd.paidOn)`. Its defensive check reads only `split.refusedOver`.
     - `lib/domain/ledger/interest_projection.dart:501-530`: `previewAllocation` inserts the probe at `paidOn` and replays everything else. `refusedOver` is the **probe's own** excess (`replay.probe!.excess`). `payoff(date)` is the probe's absorbable amount on that date.
     - When `paidOn` is earlier than recorded payments, the probe absorbs the whole balance as of that date. The later payments are then pushed into excess, and the check does not count that excess.
   - **Reproduced** (throwaway probe against the reference fixture, deleted afterwards): on 28 Dec the reference loan has `payoff(28 Dec)` = ₹9,692 (in the fixture, the 21 Dec interest was collected by the ₹500 payment on 28 Dec). The repository and the sheet accept a payment dated 10 Dec of `payoff(10 Dec)` = **₹10,200**:
     - `refusedOver` is ₹0 and `closesLoan` is true, so the batch closes the loan;
     - the replay after the write gives `closedOn` 10 Dec and `excess` **₹900** (the 14 Dec ₹400 and the 28 Dec ₹500 become excess).
     - The borrower is shown as having been charged ₹508 more than the true balance, and the overpayment surfaces only as an "excess to review".
   - **Reach:**
     - Sprint 11c's accepted decision ("the sheet's figures follow its date field") makes this reachable from the UI for any member, collectors included: back-date the date field, then tap Close loan.
     - `closeWithWaiver` (`payment_repository.dart:870-873`, owner only) has the same root cause. There, `after.isClosed` passes and the later payments become excess.
   - **Suggested fix (not applied):**
     - cap at the amount that adds no new excess across the whole replay. For example, refuse when the replay's total `excess` with the probe is above the current `ip.excess`, or have `previewAllocation` report the total excess delta instead of the probe's own;
     - add a repository test with a back-dated payment that falls before an existing payment.
   - The rules can't catch this (by design, NFR Security), so the fix belongs in the engine and repository.

2. **Interfaces checked across sprints (all match):**
   - **11 → 11b (models and rules ↔ writes):**
     - `ContractEventRepository._write` (`contract_event_repository.dart:284-301`) writes exactly the field set in the `validShape` key list;
     - `activityId` is a fresh uuid, and the activity doc id is the same value (`ActivityBuilder` uses `event.activityId` / `reversal.activityId`);
     - a reversal's activity takes the **original's** type with `meta.reversal: true`, which matches the rules' `expectedActivityType` / `activityOk`;
     - the batch also closes or reopens the contract when the replay says so;
     - the Sprint 11b tester replayed these maps 15 of 15 against the deployed rules.
   - **11b → 11c/11d (engine ↔ consumers):**
     - `projectAny` (`ledger.dart:33`) is used by both projection providers: `ledger_providers.dart:120` and `contract_providers.dart:184`;
     - `onboarding_draft.dart:170` and `rollover_repository.dart:145` call `projectContract` directly, and both are upfront only. The rollover guard is at line 133.
     - Repositories and reports call `projectInterestLoan` directly where they need the full `InterestProjection`:
       - `payment_repository.dart:45` and `:966`;
       - `contract_event_repository.dart:349`;
       - `report_builder.dart:447`.

       This matches the design: the adapter drops the splits. However, the CLAUDE.md wording "`projectAny` … is the single entry point" (CLAUDE.md:110) is stricter than the code. **Minor doc fix:** say "for a `ContractProjection`; code that needs splits uses `projectInterestLoan`".
   - **Payoff:** the payment payoff check, the `payoffProvider` (`contract_providers.dart:220`) and the sheet all use the same `InterestProjection.payoff` / `previewAllocation`. The only gap is Finding 1.
   - **Reports split (11d):** reports replay every interest loan through the engine (`report_builder.dart:426-497`) and read `allocations` by `txId`. Waived and capitalised amounts come from `InterestPeriod`, and deferred interest is excluded until it is paid.
   - **No stored split:**
     - `LedgerTransaction` and its converters carry no interest or principal field;
     - the only persisted split is the activity `meta.interestPaise` / `principalPaise` / `deferredPaise`. That is an informational snapshot, allowed by the design and by CLAUDE.md, and it is read only by `activity_feed.dart:490-492` for display.
   - **Events in the memo:** `ledger_providers` watches `companyContractEventsProvider` and compares events in its cache key (`_sameList(cached.events, evs)`), and `contractViewProvider` watches `contractEventsProvider`. So a new event re-projects the loan, as Sprint 11b tested.

3. **Non-functional requirements across the whole feature:**
   - **Security:** `contractEvents` meets the design:
     - only an owner may create one, with `recordedBy == uid` and `recordedAt == request.time`;
     - the shape is checked per type;
     - the contract must exist with `kind == 'interest'` and the same borrower;
     - the activity doc of the matching type must be created in the same batch (`!exists && existsAfter`);
     - update and delete are false.

     Activity types are owner only. Owner updates cannot change `kind`, the rate, the style or the principal part. The rules do not check contract status for events. The repository does (`_run`, lines 259-263), which is the same trust model as the "next period only" rate rule (client only, as logged in 11c).
   - **Error handling:**
     - the payoff refusal wording matches the design;
     - a past or running-period rate change is refused (11c fix pass);
     - owner actions appear only on overdue periods;
     - reports fall back to the cache with the "may be incomplete" notice;
     - the gap is Finding 1.
   - **Performance:** the benchmark runs in 18 ms (29 ms under coverage) against a 50 ms target. The only new read is one company-wide `contractEvents` listener, and Q6 in reports.
   - **Compatibility:** upfront tests are unchanged throughout (the 11b tester checked `projectAny` against `projectContract` and they were identical), and an absent `kind` reads as upfront.
   - **Determinism:** the timeline key `(date, clientRecordedAt, id)` is total. The preview probe sorts last within its day.

4. **Accepted residual risks (carry into Section 6 "What to Watch"):**
   1. Reports: interest + principal can differ from Collected when a payment is reversed after the range ends, and a back-dated entry re-splits earlier payments (11d).
   2. A daily interest loan's timeline is not paged (11c).
   3. Offline ordering: `contractEvents` rules use `get()` / `exists()` on the contract and on the reversed event, which must already be committed. An owner who records a waive and its Undo offline, or acts on a loan created offline, relies on the earlier batch landing first. These batches are small, but see the batch-ordering lesson in project memory. Watch for denied reversals at sync.
   4. Two superseded red Stitch screens (`fea335f0…`, `09ac47d8…`) are still in the project for the user to delete.
   5. Cosmetic: the rate-change activity row repeats "2% → 1.5%" in its title and subtitle (11d).
   6. The owner actions on an overdue period and the collector view were verified only by widget tests, not on a device (11c gate).

---

**Fix for the combined-review defect (2026-12-08, orchestrator):**
- `lib/domain/ledger/interest_projection.dart`:
  - `previewAllocation().refusedOver` now reports the **total** excess a payment adds: its own leftover plus any later payments it pushes into excess.
  - `payoff(date)` returns the most the loan can take on that date without adding excess. The usual case is a direct calculation (payoff on the date less what later payments cover). Interest depends on timing, so the exact value is a binary search (excess grows with the amount). With no later payments it is the same as before.
- **Effect:** `recordPayment`'s payoff check, its safety check, `closeWithWaiver`, `payoffProvider` and the sheet's "Close loan ₹X" chip all use these, so a back-dated payment can no longer overpay.
- **Tests:**
  - `test/domain/ledger/s11_backdated_payoff_test.dart` (5 tests; every line of the new payoff code is covered);
  - a repository test in `s11b_interest_payment_test.dart`: ₹10,200 dated 10 Dec before the recorded 14 Dec payment is refused and nothing is written.
- **CLAUDE.md wording fix:** `projectAny` is the entry point for a `ContractProjection`; writes and reports call `projectInterestLoan` for the splits.
- **Verification:** `flutter analyze` is clean and `flutter test` passes **2345**. The benchmark passes.

**Tester — Full Feature Regression:**
Date: 2026-12-08. Scope: the 2026-12-03 (b) acceptance criteria (Sprints 11–11d), the combined-review back-dated payoff fix and the Sprint 11d borrower-ledger balance fix. Method: code tracing, the team's Sprint 11 suites re-run, and a new permanent tester file `test/features/payments/s11_tester_regression_test.dart` (13 tests: engine edges plus cross-sprint integration through `fake_cloud_firestore`). Rules: `sprint11_interest.test.js` + `tester_s11b.test.js` on the local emulator (project `demo-nordic`; the live project was not touched).
- `flutter analyze`: no issues.
- `flutter test`: **2358 passed**, 0 failed (2345 + the 13 new tests).
- Targeted Sprint 11 suites (engine, payments, contracts, dashboard, reports, activity, borrower card): 798 passed.
- Rules (emulator): 137 / 137 passed.
- Coverage under `test/domain`: `interest_projection.dart` 440/440 lines (the 11d `actionEvent` getter is covered by the report tests), `interest_terms.dart` 39/39. The two uncovered lines in `borrower_summary.dart` (94, 242) are pre-existing no-op `break`s, not the fix.

| # | Test Case | Type | Expected | Actual | Result |
|---|-----------|------|----------|--------|--------|
| 1 | New loan: Upfront / Interest per period toggle; switching back leaves the upfront form unchanged (s11c create + tester tests) | happy | The upfront flow is identical | Identical | pass |
| 2 | Interest form fields: rate 0.01–50 with 2 decimals, style, fee Flat / %, first due, guarantor / notes / attachments (s11c) | happy | Captured and saved | As expected | pass |
| 3 | Rate 0, 50.01 and a 3rd decimal (s11c tester) | validation | Refused inline; nothing written | As expected | pass |
| 4 | Open-ended helper "₹200 interest due every week · principal repaid any time" (s11c) | happy | Exact text | Exact | pass |
| 5 | Fixed style: principal per period, period count, last due, remainder in the last period; ₹10,001 > principal refused (s11c draft + tester) | edge/failure | 1,200 / 1,180 / 1,160; the remainder is taken; the over-principal value is refused | As expected | pass |
| 6 | 3-period preview with fee, tabular figures (s11c) | happy | Rows and fee line | As expected | pass |
| 7 | Create: one batch with the contract, disbursement, loan no. and `loanCreated` (kind, rateBps, style) (s11b create) | integration | One batch, exact maps | As expected | pass |
| 8 | Semi-monthly 15 & 31 → 30 Nov; **30 & 31 in February collapse to a single 28 Feb** (tester) | edge | One February due date, no duplicates | As expected | pass |
| 9 | Custom every N weeks (1–8 only) on a weekday; upfront semi-monthly / custom preview and stored anchors (s11/s11c) | happy/edge | Correct dates; nothing above 8 | As expected | pass |
| 10 | Daily / weekly / monthly upfront unchanged: the full pre-feature suite | regression | All pass | 2358 / 2358 | pass |
| 11 | Rounding half up: 1.5% of ₹9,700 = ₹146; of ₹9,699 = ₹145 (tester) | edge | ₹146 / ₹145 | As expected | pass |
| 12 | Reference table: 200 / 200 / 196 / 196; ₹9,692; ₹792 interest / ₹308 principal; no excess (tester + engine) | happy | Exact | Exact | pass |
| 13 | Allocation order and the payoff refusal (₹10,193 against ₹10,192) (s11b) | failure | Refused with the payoff message; nothing written | As expected | pass |
| 14 | Reversing the 14 Dec payment re-prices 21 Dec back to ₹200 and principal collected to ₹0 (tester) | integration | Recalculated | As expected | pass |
| 15 | Back-dated late payment re-splits; the borrower ledger balances equal the replay's `principalAfter` for every row (tester) | integration | Rows match; exposure = adapter outstanding | As expected | pass |
| 16 | Record Payment sheet: header pills, the 3 chips, the live split, the receipt split text (s11c) | happy | "₹200 interest · ₹200 principal", "Principal outstanding ₹9,800" | As expected | pass |
| 17 | Sheet header on a **back-dated** date with an earlier overdue period paid later (tester probe, 25 Dec) | edge | "₹196 overdue + ₹196 current"; principal as of that date | Overdue line hidden (overdue ₹0); principal pill shows today's ₹9,692 | **fail** (Bug 1, low) |
| 18 | Overdue interest: status, days late, Overdue tracker / Calendar / Dashboard through the adapter; no Reschedule (11d surfaces) | integration | Listed with "Period n"; no Reschedule | As expected | pass |
| 19 | Defer: excluded from overdue, included in payoff (₹10,192) (tester) | edge | Overdue ₹0; payoff ₹10,192 | As expected | pass |
| 20 | Waive / capitalise / defer / keep, plus reversal of each; each is one batch with one activity (s11b events) | happy | Exact maps; reversal is a new event | As expected | pass |
| 21 | Collector: waive and rate change (repository) | auth | `PermissionDeniedFailure`; nothing written | As expected | pass |
| 22 | Collector: event create, the bad shapes, an event without its activity, an event on an upfront loan, update / delete (rules, emulator) | auth | Denied | Denied (137 / 137) | pass |
| 23 | Rate change 2% → 1.5% from the next period: the engine applies it from 4 Jan; 28 Dec keeps 2%; rate history 1 entry; activity `interestRateChanged` (tester, repository → engine) | integration | As described | As expected | pass |
| 24 | Rate change effective on the running period (today) (tester) | validation | Refused | `ValidationFailure` | pass |
| 25 | Foreclosure: Close loan = payoff; paying it closes the loan (status, closedAt, flips) (s11b / s11c) | happy | Closed | As expected | pass |
| 26 | **Back-dated payoff fix:** a ±5 paise scan around `payoff(10 Dec)` with 2 later payments; `refusedOver` is 0 iff amount ≤ payoff; paying it closes on 28 Dec with no excess (tester) | edge | Exact boundary | As expected | pass |
| 27 | Back-dated payoff with a capitalise and a rate change in the history, on 5 dates incl. disbursal and today (tester) | edge | payoff fits; payoff + ₹1 does not | As expected | pass |
| 28 | Repository: payoff + ₹1 back-dated is refused with nothing written; payoff is accepted, the contract closes, the stored replay has 0 excess, and a further ₹1 is refused (tester) | integration | As described | As expected | pass |
| 29 | `closeWithWaiver` back-dated: a collector is denied; the old ₹10,200 figure is refused; cash + waiver = fixed payoff closes with 0 excess, and waived interest + principal = the waiver (tester) | auth/integration | As described | As expected | pass |
| 30 | **Payment → split → activity meta → report → dashboard:** the ₹500 payment's `meta.interestPaise/principalPaise` equals the report item split; report interest + principal = collected; `interestEarned` / `principalRecovered` equal the report totals; `showsInterestEarned` (tester) | integration | All equal | Equal | pass |
| 31 | Adapter: outstanding = principal + interest due to date (₹10,192); overdue ₹196; totalPaid = cash (tester) | integration | Gate 1 answer 4 | As expected | pass |
| 32 | Reports PDF / XLSX / preview interest columns and parity; upfront report byte-identical (11d report tests) | regression | Pass | Pass | pass |
| 33 | Activity: the 4 new types, with reversal labels and colour + icon + label (11d activity tests) | happy | Rendered | As expected | pass |
| 34 | Benchmark: 200 daily loans under 50 ms | NFR | < 50 ms | Passes (18 ms reported) | pass |
| 35 | Phase 2 blocked: no interest option on Existing loan (onboarding screen has no kind toggle); rollover tab is dropped for interest loans; `RolloverRepository` guard refuses (`rollover_repository.dart:134`) | failure | Blocked / hidden | As expected | pass |
| 36 | Widget tests at compact / expanded and 1.3× (s11c / s11d suites) | NFR | No overflow | As expected | pass |

**Bugs Found:**
- Bug 1: The Record Payment header mis-states overdue interest and principal for a back-dated date.
  - Steps to reproduce:
    1. Use the reference loan on 28 Dec, with 7 Dec ₹200, 14 Dec ₹400 and 28 Dec ₹500 recorded.
    2. Open Record Payment and set the date of collection to 25 Dec.
  - Expected: the header shows "₹196 overdue + ₹196 current" (the 21 Dec period was unpaid on 25 Dec) and the principal as of 25 Dec (₹9,800).
  - Actual:
    - "Interest due now" correctly shows ₹392, but the overdue share is ₹0, so the "overdue + current" line is hidden;
    - the Principal pill shows today's ₹9,692.
  - Cause: `InterestPaymentFigures.of` (`lib/features/contracts/application/interest_labels.dart:84-90, 96`) reads `unpaidInterest` and `principalOutstanding` from today's replay, where the later 28 Dec payment has already paid the 21 Dec interest. It should read them from the probe replay on `paidOn`.
  - Money is not affected. The payoff, the split card, the repository check and the receipt all come from `previewAllocation` / `payoff`, which are exact.
  - Severity: low (display only, and only for back-dated entries).

No other defects. The back-dated payoff fix and the borrower-ledger balance fix both hold under the integration tests above.

Notes (not bugs):
- `recordPayment` has no future-date check of its own (`payment_repository.dart:622-627`). The sheet caps the date at today (`record_payment_sheet.dart:670`), the same trust model as upfront payments.
- `/contract/:id/rollover` is still routable by deep link for an interest loan. No UI links to it, and the repository guard refuses the write.
- After an interest loan closes, it leaves `active`, so its borrower-ledger rows show no balance. This is documented in the fix.

**Test Summary:**
- Total tests: 36 (backed by 2358 automated Flutter tests and 137 emulator rules tests)
- Passed: 35
- Failed: 1 (Bug 1, low)
- Acceptance criteria coverage: 38 of 38 criteria tested.
  - The Stitch criterion was checked against the recorded screen IDs only.
  - The device-only checks (owner actions on an overdue period, the collector view) rely on the widget tests, as logged at the 11c gate.

**Fix for regression Bug 1 (2026-12-08, orchestrator):**
- `InterestProjection.asOf(date)` (`interest_projection.dart`) replays only the payments and waivers dated on or before `date`, plus reversals of those, with `date` as today.
- `InterestPaymentFigures.of` (`interest_labels.dart`) uses it for the overdue share, the principal parts and the principal when the payment date is back-dated. The payoff and "Interest due now" were already right and are unchanged.
- **Tests:** `test/domain/ledger/s11_as_of_figures_test.dart` (4 tests, including the reference loan on 25 Dec: ₹196 overdue + ₹196 current, principal ₹9,800).
- **Verification:** `flutter analyze` is clean and `flutter test` passes **2362**.
- **Regression result after the fix:** 36 of 36 rows pass.

## 6. Project Update
> Filled by: Business Analyst (final pass)

_Base run (Sprints 1–9e): pending. Sprint 9e has not run, so the run header stays **In Progress**._

### 2026-12-02 feature: contact picker, attachments, borrower location (Sprints 10–10d)

**Delivery Summary:**
- **Phone numbers from contacts.** Staff can fill a borrower's phone number from the phone's contacts with one tap. Android's own picker opens, and the app never reads the address book. Typing the number by hand still works.
- **Borrower location.** Staff can save a borrower's location while standing at the house. This works without internet and shows how accurate the fix is. Anyone in the company can later tap **Directions** to open Google Maps there. Collectors can set a location but cannot otherwise edit the borrower.
- **Attachments.** Receipt photos, gallery images and PDFs can be attached to a payment when recording it or later, to a reversal, to a loan and to a borrower.
  - Files attached offline wait on the phone and upload automatically once the phone is online, even after the app is closed and reopened.
  - Other members see "Waiting for upload from {name}'s phone" until then.
  - Files can be viewed (with zoom), opened in the phone's PDF app, and shared.
  - Only owners can remove an attachment. The file is kept, and the removal is logged in Recent activity.
  - Borrower documents show a reminder to upload only masked Aadhaar.
- **Reports.** The Excel export shows how many files each payment has, and the PDF shows a daily count. Report totals are unchanged.
- **Landscape.** Phones with a camera notch no longer show a blank strip in landscape, and buttons stay clear of the notch.
- **Policy and Play.** The privacy policy (website and in-app), the Play Data safety plan and the store listing now describe these features. That includes the fact that files are stored in the US and all other data in India.

**Acceptance Criteria Status:**
- [x] **Contact picker:**
  - system picker with no contacts permission;
  - +91 normalisation;
  - one number from a contact with several;
  - invalid number shows the error;
  - name filled only if empty;
  - duplicate warning;
  - cancel changes nothing;
  - manual entry unchanged.
- [x] **Location:**
  - while-in-use permission and capture offline with ±N m;
  - accuracy over 100 m warns;
  - each denied state handled, and saving without a location always works;
  - stored fields;
  - profile row with Directions;
  - collector location-only write enforced by the rules;
  - one activity entry without coordinates.
- [x] **Attachments, adding:**
  - four places (payment while recording, payment later, borrower, contract) and three sources;
  - compression;
  - size, type, 10-per-item and caption limits;
  - offline outbox with restart survival;
  - others' waiting state;
  - payment never blocked, and the transaction stays immutable;
  - one activity entry per action;
  - membership enforced in the Firestore and Storage rules.
- [x] **Attachments, viewing, sharing and removing:**
  - paperclip counts and sections;
  - zoom viewer and PDF in the device viewer;
  - offline cache, with "Available when online" when the file isn't on the phone;
  - share;
  - owner soft-remove with an activity entry, collectors denied;
  - a reversal keeps its own attachments.
- [x] **Masked-Aadhaar hint** on borrower attachments.
- [x] **Reports:** Excel Attachments column and PDF marker, with totals unchanged. The PDF count is on "Collections by day", because the PDF has no per-payment table.
- [x] **Content:**
  - privacy policy (web and in-app, with a parity test);
  - Data safety §8a (Photos, Files and docs, Precise location);
  - listing copy. The "credit" wording was also trimmed at the user's request.
- [x] **Quality bar:** compact and expanded layouts, 1.3× text, status labels with icons, tabular figures, analyze clean, domain tests at 100% branch coverage, rules tests for every path × role.
- [x] **Landscape camera cutout** (added during Sprint 10 verification).
- [ ] *Not fully proven by automation:* real-device behaviour (image compression of HEIC and large photos, share targets, GPS in airplane mode, both landscape rotations). The user covered these at the 10b and 10c sprint gates; no automated device run exists.

**Deviations from Original Requirements:**
- **Storage region:** the bucket is in **us-east1** (the user's choice, for the no-cost tier), not asia-south1 as approved at Gate 1. Files live in the US, and the policy says so.
- **Landscape cutout** was added mid-run as Task 40, inside Sprint 10b.
- **Activity entries:** a payment recorded or reversed with files carries the file count on its existing activity entry instead of a separate "attachment added" entry, which keeps one activity entry per action.
- **PDF report:** the attachment count appears per day ("Files" column), not per payment.
- **Borrower list:** the header, search box and chips now scroll with the list instead of staying pinned. This fixed overflows in phone landscape and at 1.3× text.
- **Uploads only while the app is running:** no background upload. A closed app resumes on its next launch.
- **Extra scope delivered:** a privacy parity test (planned in Task 30 but never shipped) and an updated delete-account web page.
- **Sprints skipped:** none.

**What to Watch:**
- **Before submitting Play Data safety:** redeploy hosting so the new privacy and delete-account pages go live. Declare Approximate location too if the Console asks.
- **Release order:** the Play internal upload (Sprint 9e) should ship a build that includes Sprints 10–10d. Sprint 9e's CLAUDE.md `ActivityWriter` rule is still outstanding.
- **Lost files:** files on a phone that is lost, wiped or signed out for good before syncing are lost. The account-deletion screen warns about this.
- **Stuck status:** if the "uploaded" status write times out after the file landed, other members could keep seeing "Waiting for upload" for that file.
- **Report cost:** Report Q4 reads every active payment attachment in the company. Narrow it by payment if a company passes about 10,000 attachments.
- **Storage cost:** watch Storage usage against the free 5 GB tier in us-east1.
- **Pinned search:** if users miss the pinned search on the Borrowers list, restore it with a pinned header.
- **No commits yet:** none of this work has been committed. It needs a commit and push once the user approves.

### 2026-12-03 (b) feature: interest loans, Phase 1 (Sprints 11–11d)

**Delivery Summary:**
- **A second kind of loan.** On New loan, the owner now chooses **Upfront interest** (unchanged) or **Interest per period**. An interest loan charges a % per period (for example 2% a week) on whatever principal is still outstanding. Two repayment styles are available:
  - **open-ended:** only the interest is due each period, and the borrower repays principal whenever they can;
  - **fixed principal + interest:** a set principal part each period plus the interest, with a preview of the period count and the last due date.

  An optional processing fee (flat ₹ or %) is deducted at disbursal, and a 3-period preview is shown before saving. The loan saves offline in one step, like today's loans.
- **Two new collection patterns, for both loan types:** semi-monthly (two fixed dates a month, default 1st and 16th, with month-end handled) and custom (every 1–8 weeks on a chosen weekday).
- **Payments split themselves.** The Record Payment sheet shows the interest due now (overdue plus current), the principal outstanding, quick chips (interest only, interest + principal part, Close loan) and a live split such as "₹200 interest · ₹200 principal · principal after ₹9,800". The receipt text carries the same split. Paying more than the loan can take is refused with the payoff figure. The split is always recalculated from the full history, so a late-synced or back-dated payment, or a reversal, re-splits everything correctly.
- **Missed interest and negotiation (owner only).** A missed period shows as overdue interest, which never earns interest by itself. The owner can **waive** it (with a reason), **add it to principal**, **defer it to closing**, or leave it overdue, and can undo any of these. The owner can also **cut or change the rate** from the next period onwards; past periods keep their rate, and the loan shows a rate history. Each action is a permanent record with one Recent activity entry. Collectors cannot see or perform these actions, and the security rules block them.
- **Closing early.** "Close loan" shows the payoff (principal + all unpaid and deferred interest + the full current period's interest) and closes the loan when paid. The owner can still settle for less, with the shortfall recorded as interest waived and principal waived.
- **Everywhere else in the app.** The interest-loan detail screen has tiles (principal, rate, interest collected, principal repaid), a period timeline with 7 labelled statuses, the rate history and the owner actions. The dashboard has a new **Interest earned this month · Principal recovered** card. The calendar, the overdue list and notifications include interest periods (with no Reschedule). The PDF and Excel reports add interest and principal columns plus interest waived and added-to-principal lines. Recent activity shows the 4 new action types. Upfront-loan figures and reports are unchanged.
- **Designs and docs.** 6 new Stitch screens (11a–11f) were designed and approved before the UI work. CLAUDE.md and the Play listing bullet were updated, and the listing stays "bookkeeping only".
- **Quality.** `flutter analyze` is clean. 2362 Flutter tests pass, and 137 Firestore rules tests pass on the emulator. The new engine has full line coverage and replays 200 daily loans in 18 ms (target 50 ms). The full regression passed 36 of 36 after the two late fixes (the back-dated payoff and the back-dated sheet header).

**Acceptance Criteria Status:**

*Creating an interest loan*
- [x] Loan type choice on New loan; the upfront flow is unchanged.
- [x] Interest loan captures principal, rate (0.01–50%, two decimals), frequency, repayment style, optional processing fee (net cash = principal − fee), first due date, guarantor, notes and attachments.
- [x] Open-ended helper "₹200 interest due every week · principal repaid any time".
- [x] Fixed principal + interest: principal per period, period count, projected last due date, remainder in the last period.
- [x] Pre-save preview of rate, first 3 periods and fee, with tabular figures.
- [x] One offline batch with one `loanCreated` entry (kind, rate, style); loan numbers continue the company sequence.

*Frequencies (both loan types)*
- [x] Semi-monthly on two fixed days (default 1st and 16th), with missing days falling on the month's last day (30 + 31 collapse to one February date).
- [x] Custom every N weeks (1–8) on a chosen weekday.
- [x] Daily, weekly and monthly unchanged for upfront loans; for interest loans the rate applies per that period.
- [x] Upfront loans can use semi-monthly and custom, with preview, calendar, notifications and overdue correct.

*Interest and payment allocation*
- [x] Interest = rate × opening principal, rounded to the nearest rupee (half up), due in full on the due date.
- [x] Allocation order, principal never below ₹0, and amounts above the payoff refused with the payoff shown. For the fixed style, overdue principal parts are paid before the current part (confirmed by the user at the Sprint 11b gate; see Deviations).
- [x] A principal reduction applies to the next period; the reference table reproduces exactly (₹9,692, ₹792 interest / ₹308 principal).
- [x] Split always recalculated from the full history, nothing stored on the payment; a late back-dated payment re-splits correctly.
- [x] A payment reversal removes it from the replay and later periods recalculate.
- [x] Record Payment sheet: interest due now, principal outstanding, the quick chips and the live split. A back-dated header was fixed after the regression (Bug 1).
- [x] Receipt text: "Received ₹400 (₹200 interest, ₹200 principal). Principal outstanding ₹9,800."

*Overdue and missed interest*
- [x] Unpaid interest becomes overdue interest, with days late, in the Overdue tracker, Calendar and Dashboard.
- [x] Overdue interest never earns interest unless the owner capitalises it.
- [x] Owner-only Waive (reason required), Add to principal, Defer to closing and Keep overdue. Verified by widget and repository tests; not exercised on a device (see What to Watch).
- [x] Each action is an immutable record in one batch with one activity entry; mistakes are corrected with a reversal record.
- [x] Collectors cannot see the actions (widget tests) and the rules deny them (emulator).

*Rate change on negotiation*
- [x] Owner rate change from a future period start, by default the next period; past and current periods keep their rate. The running period is refused (a device-found bug, fixed in Sprint 11c).
- [x] Rate history on the loan screen; immutable record plus one activity entry with before → after; collectors blocked in the UI and the rules.

*Foreclosure*
- [x] Close loan shows the payoff (principal + unpaid and deferred interest + full current-period interest). After the combined-review fix, a back-dated payoff can no longer overpay.
- [x] Paying the payoff closes the loan.
- [x] Owner settle-for-less through the existing early-closure waiver, split into interest and principal waived.

*Loan screens, dashboard and reports*
- [x] Interest-loan detail: tiles, next due, overdue interest, collected and repaid to date, period timeline with all 7 statuses, rate history and owner actions.
- [x] Dashboard KPIs include interest loans (net disbursed, receivable = principal + interest due to date, collected, overdue), plus the Interest earned card.
- [x] Reports (PDF / Excel) add interest and principal columns and totals, with waived and capitalised lines; upfront totals unchanged and parity tests pass.
- [x] Activity feed shows rate changed, interest waived, interest capitalised and interest deferred.

*Quality bar*
- [x] Money in int paise; interest rounded to whole rupees per period.
- [x] Civil dates in IST; "today" only from the injectable clock.
- [x] The new engine is fully covered (440/440 lines), including every listed case and the 366-day daily loan.
- [x] Rules tests for every new field and record × role (137 / 137 on the emulator).
- [x] Widget tests at compact and expanded widths and 1.3× text.
- [x] Every status pairs colour with a label or icon.
- [x] Stitch designs 11a–11f made in project `7509627548686012595` before UI work, approved at the Sprint 11 gate, and followed by the UI.
- [x] Existing upfront loans: every existing test passes and figures are unchanged.

**Deviations from Original Requirements:**
- **Phase 2 is a deliberate later run, not a gap:** onboarding existing interest loans, and rollover / top-up of interest loans. In Phase 1 the Existing-loan screen has no interest option, the rollover tab is hidden for interest loans, and the rollover repository refuses them.
- **Fixed-style allocation order:** overdue principal parts are paid first (oldest first), then the current part. The Section 1 text listed the current part first; the user confirmed the new order at the Sprint 11b gate.
- **Timing confirmed:** a mid-period principal payment or capitalised interest changes interest from the **next** period; the running period's interest is fixed at its start (confirmed at the Sprint 11b gate).
- **Rate change:** "next period" means the first period after the running one, defined from the schedule. The rules do not mirror this check (rules cannot compute the schedule); the client and repository enforce it.
- **Stored informational split:** activity entries carry `meta.interestPaise` / `principalPaise` / `deferredPaise` as a display snapshot. Reports and the dashboard always use the replay.
- **Extra fixes delivered in this run:** the combined-review back-dated payoff defect, the regression's back-dated sheet header (Bug 1), the device-found rate-change bug and two display bugs (Sprint 11c), the borrower ledger balance bug (Sprint 11d), and the three carried-over display findings (rate sheet header, borrower loan card wording, dashboard chart caption when nothing was due).
- **Sprints skipped:** none.

**What to Watch:**
- **Open items from the combined review's risk list:**
  - Reports: interest + principal can differ from Collected when a payment is reversed after the report range ends, and a back-dated entry re-splits earlier payments. Deferred interest is not totalled until paid.
  - A daily interest loan's period timeline is not paged; check scrolling on long-running daily loans.
  - Offline ordering: the `contractEvents` rules read the contract and the reversed event, which must already be on the server. An owner who records an action and its Undo offline, or acts on a loan created offline, depends on the earlier batch landing first (see the batch-ordering memory). Watch for denied reversals at sync.
- **Verified by widget tests only, not on a device:** the owner actions on an overdue period (waive, add to principal, defer, keep, undo) and the collector view of an interest loan. Do a device pass once a test loan has an overdue period, and sign in as a collector.
- **QA test data to clean up** in the live company **Kani & Co**: Loans **#02**, **#03** and **#04** of **QA Test Borrower** (and the borrower itself, if no longer needed). Loan #04 is the interest loan with a recorded rate change. Financial records can't be hard-deleted in the app, so cancel or leave them as the user prefers.
- **Stitch clean-up:** delete the two superseded red screens, `fea335f0…` (old 11c) and `09ac47d8…` (old 11f), in project `7509627548686012595`. Possibly also untitled duplicates of 11a / 11b from timed-out first generations.
- **Cosmetic:** the rate-change activity row repeats "2% → 1.5%" in both its title and subtitle.
- **Rules deploy:** the Task 46 rules and the `contractEvents` index were deployed to `microfinance-loan-mgr` on 2026-12-06. No rules changed since, so no redeploy is needed for this feature. Redeploy before any build if a later change touches them.
- **Notifications** for interest periods use the generic "₹x due today" wording.
- **Deep link:** `/contract/:id/rollover` still opens for an interest loan by URL; no UI links to it and the write is refused.
- **No commits yet:** this work is uncommitted, like the 2026-12-02 run. Commit and push once the user approves, and ship it in the Play internal build together with Sprint 9e.
