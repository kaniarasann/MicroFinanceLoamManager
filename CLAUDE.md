# Nordic Ledger: Project Rules

Flutter (Android phones + tablets) money-lending ledger for small lending companies.
Firebase Auth (Google) + Cloud Firestore, **offline-first**, on the **Blaze** plan with no Cloud Functions in use (ledger maths stays on the device).
Design source of truth: Stitch project `486838724538681405` ("Nordic Ledger v2 — Redesign", design system "Nordic Ledger v2"). Screen index: `docs/kani/design/stitch-v2-screens.md`. IA: `docs/kani/design/ia-redesign.md`. The old project `7509627548686012595` ("Micro-Finance Loan Manager UI") is the pre-redesign history.
Requirements and design history: `docs/kani/runs/2026-11-20-nordic-ledger-multi-company-money-lending-app-architecture-schema-claudemd.md`.

## Commands

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # freezed / json
flutter analyze                                            # must be clean
flutter test                                               # unit + widget
cd firebase && npm test                                    # Firestore rules tests (emulator)
firebase emulators:start --only firestore,auth
flutter build appbundle --release
```

## Architecture (feature-first, layered inside each feature)

```
lib/
  main.dart · bootstrap.dart · app.dart · firebase_options.dart
  core/        theme/ (app_theme.dart, app_breakpoints.dart) · money/ · time/ · routing/
               firebase/ (paths, converters) · widgets/ (shared atoms + adaptive layouts) · sync/ · errors/
  domain/      PURE DART, no Flutter or Firebase imports: models/ (freezed) · ledger/ (schedule, projection, rollover)
  features/<name>/
               data/          Firestore repositories (the only place that touches cloud_firestore)
               application/   Riverpod providers / Notifiers (state + use-cases)
               presentation/  screens/ + widgets/
```

- `domain/` is **pure Dart**: no Flutter or Firebase imports. Inside each feature: `data/` (repositories, the only place that touches `cloud_firestore`) → `application/` (Riverpod) → `presentation/`.
- State: **Riverpod** (code-gen `@riverpod`). Navigation: **go_router** with auth/MPIN/company guards.
- Widgets never call Firestore directly. Use screen → provider → repository.
- All ledger math (schedule generation, FIFO allocation, overdue, auto-extension, rollover) lives in `lib/domain/ledger/` and is unit-tested. UI only renders projections.

## Money, dates, locale (non-negotiable)

- Money is **`int` paise** everywhere (`Money` value type in `core/money/`). Never `double` for money.
- Format with `core/money/inr_format.dart`: `₹` prefix, no space, Indian grouping (`₹1,00,000`, `₹12,34,567`). Show paise only when non-zero. Chart axes use short form (`₹50k`, `₹1L`, `₹1.5L`, `₹1Cr`).
- **Every amount, count, date and phone number** renders with `FontFeature.tabularFigures()`. Use `MoneyText` / `AppTextStyles.*Tabular`, never a raw `Text` for numbers.
- Civil dates are stored as `'yyyy-MM-dd'` strings in **IST (Asia/Kolkata)**. "Today" comes only from `core/time/ist_clock.dart` (injectable `Clock`). Never call `DateTime.now()` in domain or UI code.
- Locale `en_IN`. Phone numbers are `+91` E.164 in storage and displayed as `+91 98450 12890`.

## Design tokens (locked; source: Stitch "Nordic Ledger" + owner overrides)

All tokens live in `lib/core/theme/app_theme.dart` (`AppColors`, `AppSpacing`, `AppRadii`, `AppTextStyles`, `AppTheme.light`).
**Never hard-code a hex color, font size, radius, padding or shadow in a screen or widget.** Add a token instead.
`overdue` (`#C2410C`, missed / overdue / destructive) deliberately **overrides Stitch's #DC2626**. Elevation is a 1px `border`, not a shadow.

| Token | Value | Use |
|---|---|---|
| `background` | `#F8F9FA` | scaffold canvas |
| `surface` | `#FFFFFF` | cards, sheets, inputs |
| `border` | `#E5E7EB` | 1px card/input borders (elevation = border, not shadow) |
| `borderFocus` / `primary` | `#1E3A5F` | primary buttons, active nav, focused input border |
| `primarySubtle` | `#EDF2F7` | info notes, soft chips, selected tint |
| `collected` | `#2E7D5B` · tint `#EAF5F0` | paid / collected / synced |
| `upcoming` | `#D97706` · tint `#FEF3C7` | due soon / pending / partial |
| `overdue` | `#C2410C` · tint `#FFF1EB` · border `#FED7AA` | missed / overdue / destructive. **Overrides Stitch's #DC2626** |
| `textPrimary` | `#111827` | body text |
| `textSecondary` | `#6B7280` | metadata, axis labels |
| `textTertiary` | `#9CA3AF` | placeholders |
| `track` | `#F1F3F5` | progress tracks, chart gridlines |
| `pressed` | `#F9FAFB` | pressed/selected row fill |

- Fonts (bundled as assets, no runtime download, because the app is offline-first): **Plus Jakarta Sans** for headlines and large currency, **Inter** for body and labels.
  - `headlineXl` 28/36 w700 −0.02em (mobile)
  - `headlineLg` 22/28 w600
  - `headlineSm` 18/24 w600
  - `titleMd` Inter 16/24 w600
  - `bodyLg` 16/24
  - `bodyMd` 14/20
  - `labelMd` 12/16 w500 +0.02em (sentence case, no ALL CAPS)
  - `currencyDisplay` PJS 32/40 w700
  - `currencyItem` Inter 15/20 w600
- Spacing (4/8 rhythm): `xs 4 · sm 8 · md 16 · lg 24 · xl 32`. Card padding 16 (compact) / 24 (balance summaries).
- Radii: `sm 4 · base 8` (inputs, buttons) `· md 12 · lg 16` (cards) `· xl 24` (bottom-sheet top) `· full` (pills/chips).
- Components:
  - Primary button: navy fill, white label, 8 radius, 48 tall, no shadow.
  - Secondary: white with 1px border.
  - Ghost: navy text.
  - Inputs: white, 1px border, 56 tall, focus = navy border, `₹` prefix in PJS 600 `textSecondary`.
  - Status pills: full radius, 24–28 tall, tint background + status text + icon/dot.
  - Cards: white, 1px border, 16 radius, **no elevation**.
  - Sheets/dialogs may use the single ambient shadow `0 4 20 -2 rgba(17,24,39,.05)`.
- Status color is never the only signal. Always pair it with a label and/or icon.
- **Charts** (`fl_chart`):
  - single y-axis;
  - due = neutral `#E5E7EB` bar, collected = sage bar inside it;
  - **amber and terracotta must never be adjacent unlabeled segments** (ΔE 12.7, indistinguishable), so status breakdowns use separate labelled rows, never stacked bars;
  - 1px `track` gridlines, tabular axis labels, tooltip on tap, and a semantics summary for every chart.

## Responsive layout

Breakpoints in `core/theme/app_breakpoints.dart`, consumed only via `AdaptiveScaffold` / `ListDetailLayout`. No per-screen `MediaQuery` maths.
- **compact** < 600dp: bottom `NavigationBar` (Today · Calendar · Borrowers · More), 16 margins, single column.
- **More** is a hub (redesign; see `ia-redesign.md`): Business (owner-only Vault, Reports, Activity), Team & company, and Account. App settings live at `/settings/app`.
- **medium** 600–839dp: `NavigationRail`, 24 margins, 2-column grids.
- **expanded** ≥ 840dp: `NavigationRail` with labels + New-loan FAB, 12-column grid, 32 margins, max content width 1280. List-detail split panes for Borrowers (40/60), Calendar and Overdue. Record Payment / Rollover open as a dialog or side sheet (max 560) instead of a bottom sheet.
- Touch targets ≥ 48dp. Layouts must survive text scale 1.3×.

## Firestore & offline rules

- Tenancy: everything lives under `companies/{companyId}/...`. Every query is scoped to the active company. Security rules enforce membership and role. Never rely on hiding UI.
- Persistence is on (unlimited cache). **Ledger writes are `WriteBatch`es** (they queue offline). Do **not** use `runTransaction` for ledger writes, because transactions fail offline. Transactions are allowed only for online-only flows (invite accept).
- `transactions` docs are **append-only and immutable**. Corrections are a new `reversal` doc, never an edit or delete. No hard deletes of financial records.
- Contract aggregates are only ever changed with `FieldValue.increment`. Installment paid amounts and statuses are **derived** by `domain/ledger/contract_projection.dart`, never stored.
- Auto-extension installments (missed/partial rolled to the end) are **computed, never written**.
- **Interest loans** (`Contract.kind == interest`; an absent `kind` means `upfront`):
  - Project every contract through `projectAny` (`domain/ledger/ledger.dart`). It is the single entry point for a `ContractProjection` (writes and reports that need the per-payment split call `projectInterestLoan` directly) and routes by `Contract.kind` to `contract_projection.dart` or the interest engine `domain/ledger/interest_projection.dart`.
  - Interest/principal splits are **derived by the replay, never stored**. Activity `meta.interestPaise` / `principalPaise` / `deferredPaise` is an informational snapshot only. Reports use the replay.
  - `contractEvents` docs (rate change, waive, capitalise, defer) are **immutable and owner only**. Corrections are a new `eventReversal` event.
  - Interest-loan periods have no installment docs, so Reschedule is never offered for them.
- Client-generated document IDs (`uuid v4`) for all ledger docs, so a retried batch is idempotent.
- Do not use Firestore `count()` / `sum()` aggregation queries for app metrics, because they do not work offline. Compute from the cached snapshot via the domain layer.
- Every write stamps `recordedBy` (uid), `recordedByName`, `recordedAt` (serverTimestamp) and `clientRecordedAt`.
- **Activity log:** every user action writes exactly one `companies/{cid}/activity` doc in the same `WriteBatch` as the action (the transaction, for invite accept), via `ActivityWriter` (`core/firebase/activity_writer.dart`) with a factory from `domain/activity/activity_builder.dart`. Activity docs are immutable. Collectors may create them but never read them. A new activity type must be added to both `ActivityType` and `firestore.rules`.
- Attachments: files are uploaded through `AttachmentOutbox` (`core/sync/attachment_outbox.dart`) only. Never call `FirebaseStorage` directly: all Storage I/O goes through `StorageGateway` (uploads from the outbox, downloads from `AttachmentFileCache`).
  - The attachment metadata doc is written in the **same `WriteBatch`** as the action it belongs to (a payment with files carries the count in `meta.attachments` on its activity entry).
  - Attachments are soft-removed (`removed: true`), never deleted. `transactions` stay immutable: attachments are separate docs, never a field on the transaction.
  - `storage.rules` lives in `firebase/` and is deployed with the Firestore rules (`firebase deploy --only firestore:rules,firestore:indexes,storage`), before any build that depends on it.
- **Promises** (`companies/{cid}/promises`, `type` promise | withdrawal):
  - Docs are **append-only and immutable**. A withdrawal is a new doc, never an edit.
  - Open / kept / broken / withdrawn are **derived** by `domain/ledger/promise_overlay.dart` (`promiseViewFor` / `promiseOutcomesFor`), never stored.
  - Every overdue figure (standing, dashboard KPI, overdue tracker, calendar, notifications, reports) uses `PromiseView.effectiveOverdue`. Record Payment and onboarding keep the raw figures.
  - The 7-day window and the one-open-promise rule are enforced in the client / repository, not in the rules.
  - Any member may record a promise. Only its recorder or an owner may withdraw it.
- **Reliability score** is computed on the device (`domain/ledger/reliability_score.dart`), per company, advisory only, and never stored.
- **Vault** (the owner's capital ledger; `domain/ledger/vault_*.dart`, `features/vault/`):
  - Five collections under `companies/{cid}/`: `vaultSettings` (one doc, id `main`), `vaultAccounts`, `vaultEntries`, `vaultLenders`, `vaultCategories`. Company fields `vaultEnabled` (goes false → true once, in the set-up batch, never back) and `defaultBankAccountId` (null or an unarchived bank).
  - **Owner only**: owners read and create (and edit the allow-listed fields of settings, accounts and lenders); collectors and non-members can neither read nor write any `vault*` doc. Vault providers check `vaultReadableProvider` first and attach nothing for anyone else.
  - Cash has the fixed id `cash` (`cashAccountId`, kind `cash`, never archived). Banks, entries, lenders and categories use uuid v4 ids. Preset expense categories are code constants, never stored.
  - Nothing is deleted. Accounts are archived, never removed. `vaultEntries` are create-only; a correction is a `reversal` entry with the deterministic id `rev-<originalId>` (the original's amount and accounts, a reason, never dated before the original), so a second reversal is an update and is denied offline without a transaction. No other entry may use a `rev-` id.
  - Every action is one `WriteBatch` (`VaultRepository`) with exactly one activity entry; every create carries `activityId` plus the usual stamps. Set-up is capped at `maxSetUpBanks` (10) to stay inside production's per-batch rules lookup budget.
  - Loan disbursements and payments are stamped with `accountId` at save time (`AccountStamp`, `defaultAccountFor`): Cash for a disbursement or a cash payment, the default bank (else Cash) for UPI / bank. Owners may pick the account; collectors stamp the default silently. Never on reversals, waivers, reschedules or rollover settlements, and nothing is stamped without a Vault. A tx with no (or an unknown) `accountId` falls back via `resolveTxAccount` (disbursement / cash → Cash; UPI / bank → the current default bank, else Cash). A loan reversal takes its original's account.
  - Balances, FY figures, lender dues, cash in hand, XIRR and the statement are **derived, never stored**: `vaultFlows` → `vaultYear` / `balancesAsOf`, `replayLender`, `vaultXirrFlows` + `vaultXirr`, `buildVaultStatement`. `vaultFlows` + `vaultYear` stay synchronous (< 150 ms for 5,000 txs). The XIRR and the statement export run in `compute` (< 3 s for 500 loans / 20,000 txs).

## Roles

`owner`: everything (borrowers, contracts, rollover, reversal, members, invites, company settings).
`collector`: read the company's data, record payments, reschedule, send reminders. Cannot create, roll over, cancel or reverse contracts, or manage members.
Gate UI with `currentRoleProvider`, and mirror every gate in `firestore.rules`.

## Conventions

- Dart 3, `flutter_lints` + `very_good_analysis`-style strictness; `flutter analyze` must be clean.
- Immutable models with `freezed`. Enums are serialized as lowercase strings.
- File names `snake_case.dart`. One public widget per file in `presentation/widgets/`.
- **Forms:** every form uses `FormGate` (`core/widgets/form_gate.dart`): one error list drives both the display and the Save gate, and validation is frozen against a snapshot while a save is in flight (a write lands in the local cache before the server ack).
- Copy follows Stitch except these known mock errors, which must **not** be reproduced:
  - "daily interest accruals" (the model is upfront interest only);
  - "Local SQLite encrypted";
  - credit scores, "UPI Verified", UTR verification, auto-mandate, crypto/hash wording;
  - per-installment reminders described as borrower SMS. They are local notifications to the app user.
- Tests:
  - `domain/` has 100% branch coverage on ledger math;
  - widget tests at compact and expanded widths for Dashboard and Borrowers;
  - rules tests for every collection × role.
- Commit only when asked. Never commit `google-services.json` secrets beyond what FlutterFire requires, and never commit `key.properties` or keystores.
