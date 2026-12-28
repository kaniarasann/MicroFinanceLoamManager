---
name: Nordic Ledger
colors:
  background: "#F8F9FA"
  surface: "#FFFFFF"
  border: "#E5E7EB"
  primary: "#1E3A5F"
  border-focus: "#1E3A5F"
  on-primary: "#FFFFFF"
  primary-subtle: "#EDF2F7"
  collected: "#2E7D5B"
  collected-tint: "#EAF5F0"
  upcoming: "#D97706"
  upcoming-tint: "#FEF3C7"
  overdue: "#C2410C"
  overdue-tint: "#FFF1EB"
  overdue-border: "#FED7AA"
  text-primary: "#111827"
  text-secondary: "#6B7280"
  text-tertiary: "#9CA3AF"
  track: "#F1F3F5"
  pressed: "#F9FAFB"
  # Material role mapping. Stitch normalises to these roles, so they are pinned to the tokens above.
  scaffold-background: "#F8F9FA"
  surface-bright: "#F8F9FA"
  on-surface: "#111827"
  on-background: "#111827"
  on-surface-variant: "#6B7280"
  outline: "#E5E7EB"
  outline-variant: "#E5E7EB"
  primary-container: "#EDF2F7"
  on-primary-container: "#1E3A5F"
  secondary: "#2E7D5B"
  on-secondary: "#FFFFFF"
  secondary-container: "#EAF5F0"
  on-secondary-container: "#2E7D5B"
  tertiary: "#D97706"
  on-tertiary: "#FFFFFF"
  tertiary-container: "#FEF3C7"
  on-tertiary-container: "#D97706"
  error: "#C2410C"
  on-error: "#FFFFFF"
  error-container: "#FFF1EB"
  on-error-container: "#C2410C"
typography:
  headline-xl:
    fontFamily: Plus Jakarta Sans
    fontSize: 28px
    lineHeight: 36px
    fontWeight: 700
    letterSpacing: -0.02em
  headline-lg:
    fontFamily: Plus Jakarta Sans
    fontSize: 22px
    lineHeight: 28px
    fontWeight: 600
  headline-sm:
    fontFamily: Plus Jakarta Sans
    fontSize: 18px
    lineHeight: 24px
    fontWeight: 600
  title-md:
    fontFamily: Inter
    fontSize: 16px
    lineHeight: 24px
    fontWeight: 600
  body-lg:
    fontFamily: Inter
    fontSize: 16px
    lineHeight: 24px
    fontWeight: 400
  body-md:
    fontFamily: Inter
    fontSize: 14px
    lineHeight: 20px
    fontWeight: 400
  label-md:
    fontFamily: Inter
    fontSize: 12px
    lineHeight: 16px
    fontWeight: 500
    letterSpacing: 0.02em
  currency-display:
    fontFamily: Plus Jakarta Sans
    fontSize: 32px
    lineHeight: 40px
    fontWeight: 700
  currency-item:
    fontFamily: Inter
    fontSize: 15px
    lineHeight: 20px
    fontWeight: 600
rounded:
  DEFAULT: 8px
  sm: 4px
  base: 8px
  md: 12px
  lg: 16px
  xl: 24px
  full: 9999px
spacing:
  xs: 4px
  sm: 8px
  md: 16px
  lg: 24px
  xl: 32px
---

# Nordic Ledger: DESIGN.md (v2 redesign)

- **Stitch project:** "Nordic Ledger v2 — Redesign", ID `486838724538681405`
- **Design system (use this one):** "Nordic Ledger v2", asset `760211735611704357` (`assets/760211735611704357`). It holds the full prose and every exact hex.
- **Secondary asset:** "Nordic Ledger", asset `e2c98dc195dc417fadea88eeff4de23f`. Stitch created it from this file. It has the full type scale and radii, but Stitch dropped the custom status colours, charts, copy rules and banned copy from it.
- **Source of truth:** the "Design tokens" section of the repo-root `CLAUDE.md`. If this file and CLAUDE.md ever disagree, CLAUDE.md wins.
- **Old project:** `7509627548686012595` ("Micro-Finance Loan Manager UI") is kept as history and is not modified.

### Stitch normalisation (read back 2026-12-21; not fixable through the MCP)

Stitch derives Material 3 roles from the seed colour and ignores pinned role values in both DESIGN.md and `update_design_system`. Every Stitch prompt in Task 5 must therefore state these hex values explicitly, and every generated screen must be checked against them.

| Stitch role | Stitch value | Correct (CLAUDE.md) | Status |
|---|---|---|---|
| `primary` | `#022448` | `#1E3A5F` | Not fixed. Navy `#1E3A5F` sits in `primary-container` and `customColor` / `overridePrimaryColor`. |
| `error` / `error-container` | `#ba1a1a` / `#ffdad6` | `#C2410C` / `#FFF1EB` | Not fixed. No error override exists. The prose bans every red and says error = terracotta `#C2410C`. |
| `tertiary` | `#3b1c00` | amber `#D97706` | Not fixed. `overrideTertiaryColor` is stored, but the derived role is darkened. |
| `secondary` | `#176b4b` | sage `#2E7D5B` | Not fixed. It is darkened in the same way. |
| `surface` (v2 asset) | `#f8f9fa` | `#FFFFFF` | Not fixed. Cards and sheets must be white `#FFFFFF`. |
| `outline` / `outline-variant` | `#74777f` / `#c4c6cf` | border `#E5E7EB` | Not fixed. All borders are `#E5E7EB`. |
| radii (first asset, v1) | 2 / 4 / 6 / 8 / 12px | 4 / 8 / 12 / 16 / 24px | **Fixed** in asset `e2c98…` v2 by `update_design_system`. |
| roundness | `ROUND_FOUR` | `ROUND_EIGHT` (base 8) | **Fixed** in both assets. |
| background (v2 asset) | `#f8f9fa` | `#F8F9FA` | Matches. |
| overdue `#C2410C`, tint `#FFF1EB`, border `#FED7AA` | kept as named colours in asset `e2c98…` v1, stated in the prose of `760211…` | same | Matches. |
| fonts | headline Plus Jakarta Sans, body and label Inter | same | Matches in both assets. Both fonts are supported, so nothing was substituted. |
| type scale | full scale kept in asset `e2c98…`; family-only in `760211…` | same | Matches where it is stored. |

Nordic Ledger is a calm, flat, high-legibility ledger UI for small money-lending companies in India. It is used on Android phones (often one-handed, outdoors) and tablets. Elevation comes from 1px borders, not shadows.

## 1. Colours

| Token | Hex | Use |
|---|---|---|
| `background` | `#F8F9FA` | scaffold canvas |
| `surface` | `#FFFFFF` | cards, sheets, inputs |
| `border` | `#E5E7EB` | 1px card/input borders (elevation = border, not shadow) |
| `borderFocus` / `primary` | `#1E3A5F` | navy: primary buttons, active nav, focused input border |
| `primarySubtle` | `#EDF2F7` | info notes, soft chips, selected tint |
| `collected` | `#2E7D5B` · tint `#EAF5F0` | sage: paid / collected / synced |
| `upcoming` | `#D97706` · tint `#FEF3C7` | amber: due soon / pending / partial |
| `overdue` | `#C2410C` · tint `#FFF1EB` · border `#FED7AA` | terracotta: missed / overdue / destructive. **Overrides Stitch's #DC2626. Never use #DC2626 or any other red.** |
| `textPrimary` | `#111827` | body text |
| `textSecondary` | `#6B7280` | metadata, axis labels |
| `textTertiary` | `#9CA3AF` | placeholders |
| `track` | `#F1F3F5` | progress tracks, chart gridlines |
| `pressed` | `#F9FAFB` | pressed/selected row fill |

Light mode only.

## 2. Typography

- **Plus Jakarta Sans** for headlines and large currency. **Inter** for body and labels.
- Every amount, count, date and phone number uses tabular figures (`font-feature-settings: "tnum"`).

| Style | Font | Size / line height | Weight | Tracking |
|---|---|---|---|---|
| `headlineXl` | Plus Jakarta Sans | 28/36 | 700 | −0.02em (mobile) |
| `headlineLg` | Plus Jakarta Sans | 22/28 | 600 | 0 |
| `headlineSm` | Plus Jakarta Sans | 18/24 | 600 | 0 |
| `titleMd` | Inter | 16/24 | 600 | 0 |
| `bodyLg` | Inter | 16/24 | 400 | 0 |
| `bodyMd` | Inter | 14/20 | 400 | 0 |
| `labelMd` | Inter | 12/16 | 500 | +0.02em, sentence case, no ALL CAPS |
| `currencyDisplay` | Plus Jakarta Sans | 32/40 | 700 | 0 |
| `currencyItem` | Inter | 15/20 | 600 | 0 |

## 3. Spacing and radii

- Spacing (4/8 rhythm): `xs 4 · sm 8 · md 16 · lg 24 · xl 32`. Card padding is 16 (compact) or 24 (balance summaries).
- Radii: `sm 4 · base 8` (inputs, buttons) `· md 12 · lg 16` (cards) `· xl 24` (bottom-sheet top) `· full` (pills/chips).
- Margins: 16 on phones (< 600dp), 24 on medium (600–839dp), 32 on expanded (≥ 840dp, max content width 1280).
- Touch targets are at least 48dp. Layouts must survive 1.3× text scale.

## 4. Components

- **Primary button:** navy `#1E3A5F` fill, white label, radius 8, 48 tall, no shadow.
- **Secondary button:** white `#FFFFFF` with a 1px `#E5E7EB` border, navy label, radius 8, 48 tall.
- **Ghost button:** no fill and no border, navy `#1E3A5F` text.
- **Inputs:** white, 1px `#E5E7EB` border, radius 8, 56 tall. Focus = navy `#1E3A5F` border. Money inputs have a `₹` prefix in Plus Jakarta Sans 600, `textSecondary` `#6B7280`.
- **Status pills:** full radius, 24–28 tall, tint background + status-coloured text + icon or dot. Collected = `#2E7D5B` on `#EAF5F0`; Upcoming = `#D97706` on `#FEF3C7`; Overdue = terracotta `#C2410C` on `#FFF1EB` with a `#FED7AA` border.
- **Cards:** white, 1px `#E5E7EB` border, radius 16, **no elevation, no shadow**.
- **Shadow:** a single ambient shadow `0 4px 20px -2px rgba(17,24,39,.05)`, used only on sheets and dialogs. Nothing else has a shadow.
- **Bottom sheets:** radius 24 on the top corners. On expanded widths, Record payment and Rollover open as a dialog or side sheet (max 560 wide) instead.
- **Navigation:** bottom `NavigationBar` on phones (< 600dp); `NavigationRail` on medium; `NavigationRail` with labels + New-loan FAB on expanded. Active destination = navy.

## 5. Charts

- A single y-axis.
- Due = a neutral `#E5E7EB` bar, with collected = a sage `#2E7D5B` bar inside it.
- **Amber `#D97706` and terracotta `#C2410C` must never be adjacent unlabelled segments** (ΔE 12.7, indistinguishable). Status breakdowns use separate labelled rows, never stacked bars.
- 1px `track` `#F1F3F5` gridlines, tabular axis labels, a tooltip on tap, and a text summary for every chart.
- Axis labels use the short form: `₹50k`, `₹1L`, `₹1.5L`, `₹1Cr`.

## 6. Copy rules

- Locale `en_IN`. Money is `₹` with no space and Indian grouping: `₹1,00,000`, `₹12,34,567`. Paise show only when non-zero.
- Phone numbers display as `+91 98450 12890`.
- Labels and buttons are in sentence case. No ALL CAPS anywhere.
- Status is never shown by colour alone. Always pair it with a label and/or an icon.

### Banned mock copy (never reproduce)

- "daily interest accruals" (upfront loans have upfront interest only);
- "Local SQLite encrypted";
- credit scores, "UPI Verified", UTR verification, auto-mandate, crypto/hash wording;
- per-installment reminders described as borrower SMS. They are local notifications to the app user.

## 7. Redesign principles (from `docs/kani/design/ia-redesign.md` §2)

1. **One primary action per screen.** Each screen has exactly one filled navy button (or FAB), for example Record payment, Add entry or New loan. Secondary actions go in the overflow menu (⋮), secondary buttons or tabs.
2. **Progressive disclosure.** Use tabs for parallel detail (Schedule / History / Files), a collapsible section for optional detail (More options, Business overview), and "n more" for stacked notices.
3. **Summary first.** Each screen opens on a summary, and the detail opens on tap.
4. **Owner oversight is separate from field work.** Vault, Reports, Activity, Members and company settings live under More › Business / Team & company. Today's business figures sit in one labelled, collapsible "Business overview" section that only owners see. The collector's home is today's work.
