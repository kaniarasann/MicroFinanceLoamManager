# Borrower places — design

Status: draft for owner approval · 2026-12-30
Stitch (project `486838724538681405`, design system Nordic Ledger v2):
- P1 Edit borrower, Places section: `e41725a3c44145bb9c607b1d77e9dc6f` (`docs/kani/stitch/places/P1-edit-borrower-places.png`)
- P2 Borrower profile, Places card: `4147da6d63f54a7785664a6f8778a110` (`docs/kani/stitch/places/P2-profile-places-card.png`)

- P3 Tablet (expanded) Borrowers list-detail, Details tab with the Places card: `dfb1da7eae164bb687c3703b90add0b8` (`docs/kani/stitch/places/P3-tablet-profile-places.png`). On the tablet, **Directions stays a secondary button**: P3 drew it filled navy, but the screen keeps one primary action. The borrower form on tablet is the existing form layout with the same Places section.

Owner approved P1 and P2 on 2026-12-30 ("places screens look good") and the design doc on 2026-12-31. P3 was added on 2026-12-31 at the owner's request ("places screens look good").

## Why

A collector going out to collect needs to know where to find a borrower. Some meet at their
office or shop, some at home, some at another spot such as a weekly market. Today a borrower
has one GPS point (`location`) and a free-text `locality`. The owner wants:

- **Office:** an address and a GPS point;
- **Home:** a GPS point only;
- **Other place:** an address only;
- **one primary place,** "where we usually meet".

## Goals

- Up to three places per borrower, one of each fixed type: `office`, `home`, `other`.
- One place is primary. The first place added becomes primary, and the owner can change it.
- GPS points are captured by standing at the place: one fix with its accuracy, no map, works offline. This is today's capture flow.
- The profile shows the primary place first, with Directions (GPS) and/or Copy address, and the other places below.
- Existing borrowers keep their saved location, which becomes their Home and primary place. Nothing is lost.

## Non-goals

- **Nothing on Today, the calendar, the due lists, the overdue tracker or notifications.** The owner said: "no need to show it anywhere that a primary address location". Places show only on the borrower profile and in the borrower form.
- No map view, no address lookup or geocoding, and no reverse geocoding of a GPS point.
- No route planning, and no sorting by distance.
- No more than one place per type. No custom place names.
- `locality` stays exactly as it is (separate field, separate row on the Details tab).

## Anti-goals

- Raw coordinates must never appear in activity text (today's rule: accuracy only).
- An older app install (1.1.0) must keep working against the new rules. Its location capture and its borrower edits must not wipe or corrupt places.
- A collector must not be able to change addresses or the primary place.

## Approaches considered

1. **Chosen: keep `location` as Home's GPS and add a `places` map for the rest.** Home's point stays in today's `location` field. A new optional map holds office (address + GPS), other (address) and the primary marker.
   - No data migration.
   - Old installs keep reading and writing Home through `location`.
   - The collector rule that exists today still covers Home.
2. **Move everything into `places` and migrate `location` on the next write.** This gives a cleaner shape. The cost: an old install would show "no location" for migrated borrowers, its capture would write a stray `location` again, and a migration step would need its own rules and tests.
3. **A `places` subcollection with one doc per place.** This would be needed for many places per type, which is out of scope. It costs extra reads and listeners per profile and complicates the one-batch writes.

Option 1 is my call: it meets "existing location becomes Home" with no migration and no breakage for old installs.

## Data model

On `companies/{cid}/borrowers/{id}`. All fields are optional and absent when empty, never null or an empty map.

| Field | Shape | Notes |
|---|---|---|
| `location` | existing `BorrowerLocation` map | **Home's GPS point.** Unchanged shape, rules and capture. |
| `officeAddress` | string 1..200, trimmed | |
| `officeLocation` | `BorrowerLocation` map | Same shape and rules as `location`. |
| `otherAddress` | string 1..200, trimmed | |
| `primaryPlace` | `'office' \| 'home' \| 'other'` | Must name a place that exists after the write. |

Flat fields, not a nested map. This is my call: `onlyChanged` / `affectedKeys` in the rules works on top-level keys, which keeps the collector rule simple, and a nested map would need a field-by-field diff in the rules.

A place **exists** when:
- office: it has an `officeAddress` or an `officeLocation`;
- home: it has a `location`;
- other: it has an `otherAddress`.

**Primary place** is computed by a domain function, `primaryPlaceOf(Borrower)`, in `lib/domain/...`:
- the stored `primaryPlace`, if that place exists;
- otherwise the first existing place in the order **home, office, other**;
- null when there are no places.

So a legacy borrower with only `location` gets Home as primary without a write. A collector's capture never needs to touch `primaryPlace`.

In the form, when the owner adds the first place, it becomes the primary choice, and the form always writes `primaryPlace` when places exist. A `Place` value type (`type`, `address?`, `location?`, `isPrimary`) and `placesOf(Borrower)` are a domain projection for the UI. They are never stored.

## Who can do what

The rules mirror the `firestore.rules` borrower block.

- **Owner, borrower create/edit form:** all five fields, including clearing any of them. When the form leaves places in place, `primaryPlace` must name an existing place. An owner may clear every place, which also deletes `primaryPlace`.
- **Any member (collectors included), from the profile:** set, replace or clear **one GPS point**, `location` (Home) or `officeLocation`, plus `updatedAt`, and nothing else. `capturedBy` must be the caller, as today.
  - The rule: `onlyChanged(['location','updatedAt'])` or `onlyChanged(['officeLocation','updatedAt'])`, with `validLocation` on the changed field.
  - Collectors cannot touch addresses or `primaryPlace`.
- **Clearing the primary place's only data:** a collector clearing Home's GPS when Home is primary is allowed. The primary falls back by the computed rule. Stale `primaryPlace` values are tolerated on read, so the rules don't need to cross-check them on a member capture.
  - **Owner writes check `primaryPlace` only when they change it.** This is my call, after the builder check.
    - On every owner write: if `primaryPlace` is present it must be a valid kind (`'office' | 'home' | 'other'`).
    - Only when `primaryPlace` is in `affectedKeys()`: it must name a place that exists after the write.
    - So a stale value never blocks an unrelated owner write, such as archive, an old install's edit, or an old install clearing Home's location.
    - The new form repairs a stale value. When it saves, it writes the computed primary, or deletes the field when there are no places.

## Activity

These reuse existing types, so no new `ActivityType` is needed.

- **Owner form edits:** `borrowerEdited` with change rows. Labels:
  - "Office address" (before → after text);
  - "Office location" / "Home location" (accuracy only, as today's "Location");
  - "Other place" (address text);
  - "Primary place" (Office / Home / Other).

  The existing "Location" row is renamed "Home location".
- **Member capture from the profile:** `borrowerLocationSet`, with the place in the change field label ("Home location" / "Office location"). Feed text:
  - "Saved the office location of Ravi Kumar";
  - "Saved the home location of …";
  - "Updated …" / "Removed …".

  `firestore.rules` already allows `borrowerLocationSet` for members. Check whether the rules validate the change label; if they do, allow both labels.
- `borrowerAdded` carries the places as change rows, the same way it carries the location today.

## Screens

### Borrower form (P1)

Add borrower and Edit borrower share `BorrowerForm`, so New borrower inside Add loan gets this too.

- The existing single location field (`LocationCaptureField`) is replaced by a **Places** section.
  - Helper text: "Where to find {first name}. Mark the one where you usually meet as primary." On Add, where there's no name yet: "Where to find this borrower. …".
- One card per type, always shown, in this order: Office, Home, Other place.
  - **Office:** an Address field (multiline, max 200) and a GPS row (`LocationCaptureField`, the existing widget: Capture location / Recapture / Remove, accuracy, poor-accuracy notice).
  - **Home:** GPS row only.
  - **Other place:** Address field only, hint "e.g. Shop at the weekly market".
- Each card that holds a place shows either a sage "Primary" pill (star icon plus the label, never colour alone) or a ghost "Make primary" button. An empty card shows neither.
- Primary on the form:
  - The first place filled in becomes primary automatically.
  - If the primary place is emptied, primary moves to the next existing place (home, office, other).
- Icons: briefcase for Office (not the document icon Stitch drew), house for Home, pin for Other.
- Validation goes through `FormGate`: an address over 200 characters is an error. Every place is optional.
- Whitespace-only addresses save as absent.

### Borrower profile (P2)

- In the **Details tab**, the existing Location card (`BorrowerLocationRow`) is replaced by a **Places** card.
  - **Placement:** the card stays in the Details tab, where location lives today, rather than above the loans as P2 drew it. This keeps "summary first" and the loans tab unchanged. This is my call, and it was told to the owner with the screens.
- The **primary** place comes first: its icon, its name and the pill "Primary · usually meet here".
  - Address in bodyMd, when there is one.
  - "Location ±8 m · captured 30 Dec 2026" when it has GPS, plus the poor-accuracy notice when over 100 m.
  - Buttons: secondary **Directions** (GPS only) and ghost **Copy address** (address only). Copying shows the snackbar "Address copied".
- **Other places** follow as slim rows: name and subtitle (address, or "Location ±12 m"), with a trailing icon button. Directions when the place has GPS, else Copy address. Office with both shows Directions, and its address is in the subtitle.
- Every member gets **Set / Update location** for Home and Office: a "Capture location" action on each GPS-capable place, including empty Home or Office rows, so collectors can capture on site. Today's `BorrowerLocationRow` capture flow and snackbars are reused.
- The owner sees **Edit** on the card title row, which opens the borrower form.
- **No places:** the card shows "No places yet". There's a Capture home location action for every member, and an owner-only "Add places" that opens the form.
- The profile **overflow "Directions"** opens the primary place's GPS. If the primary has none, it opens the first place with GPS (home, office). It's hidden when no place has GPS.
- Layouts must survive 1.3× text scale, with touch targets of at least 48dp. Tabular figures for the accuracy and dates.

## Rules and deployment

- `firestore.rules` borrower block:
  - `validAddress(a)` (string, 1..200);
  - `validPlaceKind(p)` (`'office' | 'home' | 'other'`);
  - `officeLocation` through `validLocation(new, old)`;
  - `hasOnly`-style key checks are unchanged, because the borrower doc has no key allow-list today. Confirm while building.
  - Plus the owner and member rules described above.
- Rules tests (`firebase/test`) cover every field × role:
  - owner sets, clears and changes primary;
  - a collector captures home and office;
  - a collector is denied on an address, on `primaryPlace` and on two GPS fields at once;
  - non-members are denied;
  - a bad `primaryPlace` value is denied;
  - an address that is too long is denied;
  - an owner archive on a borrower with a stale `primaryPlace` is allowed;
  - **old-client writes are allowed.** This is my call: the builds out in the field are 1.0.0+3 and 1.1.0+4, and both write the same borrower shape (`location`, `otherPhones`). The tests use that shape for an owner edit, an owner clearing `location`, and a member capture of `location`.
- The activity rules check only `changes.size() <= 12`, not the labels, so the new labels need no rules change. A full form edit stays within 12 rows.
- **Deploying the rules is outward-facing:** ask the owner before `firebase deploy --only firestore:rules`. The new rules must be live before a build that writes the new fields reaches anyone. The rules accept old-shape writes, so they can go live before the release.

## Tests

- **Domain:** `primaryPlaceOf` and `placesOf` with 100% branch coverage:
  - legacy only-`location`;
  - stale `primaryPlace`;
  - no places;
  - every combination order.
- **Activity builder:** labels, accuracy-only text, the rename to "Home location".
- **Repository:** create and update write only changed fields, delete cleared ones, and always write `primaryPlace` when places exist. A member capture writes one field.
- **Widget tests:**
  - form: auto-primary, Make primary, emptying the primary moves it, address limit;
  - profile: compact and expanded, primary first, Directions / Copy, collector capture on Office, no places;
  - the 1.3× text-scale check on the Places card.
- **Emulator check in Test Company 2:** add places to a borrower, capture GPS, change primary, check Directions and Copy, check the legacy borrower Gopal shows Home as primary.

## Left to the builder

- Widget split and file names: one public widget per file, under `features/borrowers/presentation/widgets/`.
- Exact copy for snackbars and empty states, within the tone above.
- How the form holds place state, as long as validation goes through `FormGate`.
