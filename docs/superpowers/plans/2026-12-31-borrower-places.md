# Borrower places Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A borrower can have an Office (address + GPS), a Home (GPS) and an Other place (address), with one primary place "where we usually meet". This is shown and edited only in the borrower form and on the profile.

**Architecture:**
- Four new optional flat fields sit next to today's `location`, which stays as Home's GPS: `officeAddress`, `officeLocation`, `otherAddress`, `primaryPlace`.
- A pure domain projection (`placesOf` / `primaryPlaceOf`) feeds the UI.
- Owner edits go through `updateBorrower` / `createBorrower`. A member's GPS capture writes exactly one GPS field through a generalised `setBorrowerLocation`.
- The rules mirror this.

**Tech Stack:** Flutter, Riverpod, freezed/json_serializable, Cloud Firestore (fake_cloud_firestore in tests), Firestore rules tests (Jest + emulator in `firebase/`).

**Spec:** `docs/superpowers/specs/2026-12-30-borrower-places-design.md`

## Global Constraints

- `domain/` stays pure Dart. Firestore is touched only in `features/borrowers/data/`.
- New fields are optional and **absent when empty**: `@JsonKey(includeIfNull: false)`, and the repository writes `FieldValue.delete()` to clear. Never null, never `''`. `schemaVersion` stays 1.
- Address: trimmed, 1..200 characters (`BorrowerValidators.addressMax = 200`). Whitespace-only saves as absent.
- `primaryPlace` values: `'office' | 'home' | 'other'` (enum `PlaceKind`, serialized lowercase).
- Fallback order for a missing or stale primary: **home, office, other**.
- Raw coordinates never go into activity text; use accuracy only (`±8 m`).
- Copy is sentence case. Status is never shown by colour alone: the Primary pill has a star icon and a label.
- Icons: `Icons.work_outline` (Office), `Icons.home_outlined` (Home), `Icons.place_outlined` (Other).
- No hard-coded colours, sizes or paddings: use the `AppColors` / `AppSpacing` / `AppRadii` / `AppTextStyles` tokens. Accuracy and dates use tabular figures.
- Nothing on Today, the calendar, the due lists, the overdue tracker or notifications.
- `locality` is untouched.
- Every form uses `FormGate`.
- Rules deploy is outward-facing: **ask the owner** before `firebase deploy --only firestore:rules`.
- Test writes on the device go only to Test Company / Test Company 2.
- Commit only on this branch (`feature/borrower-places`); do not push.
- After a full `flutter test` run, `git checkout -- firebase/test/fixtures/vault_maps.json`.

## Review Focus

1. **A stale `primaryPlace`.** Home is primary and a collector removes Home's GPS. The profile must show the fallback primary, and the owner can still archive and edit. Tests: Task 1 `primaryPlaceOf` stale case; Task 4 rules "owner archive with stale primaryPlace allowed"; Task 6 profile "stale primary falls back".
2. **A legacy borrower with only `location`, such as Gopal.** It must show Home as primary with Directions, and an unrelated owner edit must not write `primaryPlace` or move `location`. Tests: Task 1 legacy; Task 3 "legacy edit leaves places alone"; Task 6 legacy profile.
3. **An old 1.0.0 / 1.1.0 client's writes after the new rules are live** (owner edit, owner clears `location`, member capture of `location`). Test: Task 4 "old-client shapes allowed".
4. **An Office with an address but no GPS.** The profile shows Copy address and no Directions. The overflow Directions skips Office and picks Home's GPS, or is hidden. Test: Task 6.
5. **Emptying the primary card in the form.** Primary moves to the next existing place, and saving with no places deletes `primaryPlace`. Tests: Task 5 form; Task 3 "clearing every place deletes primaryPlace".

---

### Task 1: Domain — fields, `PlaceKind`, `Place`, `placesOf`, `primaryPlaceOf`

**Files:**
- Modify: `lib/domain/models/borrower.dart` (add fields after `location`), then regenerate freezed/json.
- Create: `lib/domain/models/borrower_place.dart` (export it from `lib/domain/models/models.dart`).
- Modify: `lib/core/validation/borrower_validators.dart` (add `addressMax = 200` and `static String? address(String? value)`: null when empty or ≤ 200 after trim, else `'Keep it under 200 characters'`).
- Test: `test/domain/models/borrower_place_test.dart`.

**Interfaces:**
- Produces:
  - `Borrower.officeAddress` (`String?`), `Borrower.officeLocation` (`BorrowerLocation?`), `Borrower.otherAddress` (`String?`) and `Borrower.primaryPlace` (`PlaceKind?`), all `@JsonKey(includeIfNull: false)`.
  - `enum PlaceKind { office, home, other }`, with JSON values lowercase and `String get label` → `'Office' | 'Home' | 'Other place'`.
  - `class Place` (plain immutable, `==` by fields): `PlaceKind kind`, `String? address`, `BorrowerLocation? location`, `bool isPrimary`.
  - `PlaceKind? primaryPlaceOf(Borrower b)` and `List<Place> placesOf(Borrower b)`: existing places only, primary first, then the others in the order office, home, other.
  - `bool placeExists(Borrower b, PlaceKind k)`.
  - `PlaceKind? fallbackPrimary(Set<PlaceKind> existing)`: the first of home, office, other. The form reuses it.
  - `BorrowerLocation? directionsTarget(Borrower b)`: the primary's GPS, else Home's, else Office's, else null.

- [ ] **Step 1: Write the failing tests** in `borrower_place_test.dart`, with a helper `b({...})` building a `Borrower`:
  - `'legacy borrower with only location: home is primary'`: `placesOf` == `[Place(kind: home, location: loc, isPrimary: true)]`.
  - `'stored primary wins when it exists'`: office + home, `primaryPlace: office` → `primaryPlaceOf == office` and the first place is office.
  - `'stale primary falls back home, office, other'`: `primaryPlace: home`, no `location`, `otherAddress: 'Market'` → `other`.
  - `'office exists with address only or GPS only'`: both count; empty → `placeExists(office) == false`.
  - `'no places: primary null, list empty, directionsTarget null'`.
  - `'directionsTarget skips a primary without GPS'`: office address only (primary) + home GPS → home's location.
  - `'whitespace address is not a place'`: `otherAddress: '  '` → no other place.
  - `'json round trip omits absent fields'`: `toJson()` of a legacy borrower has no `officeAddress`, `officeLocation`, `otherAddress` or `primaryPlace` keys; `primaryPlace: PlaceKind.office` serializes as `'office'`.
  - `BorrowerValidators.address`: 200 characters ok, 201 → error, `'   '` → null.

- [ ] **Step 2:** `flutter test test/domain/models/borrower_place_test.dart`. Expected: FAIL (undefined `PlaceKind`, etc.).
- [ ] **Step 3:** Add the fields and the new file, then run `dart run build_runner build --delete-conflicting-outputs`.
- [ ] **Step 4:** Re-run. Expected: PASS. Then `flutter analyze`. Expected: no issues.
- [ ] **Step 5:** Commit: `git commit -m "Borrower places: model fields and the places projection"`.

### Task 2: Activity — labels, diff, location-set per place

**Files:**
- Modify: `lib/domain/activity/activity_builder.dart`:
  - `borrowerLocationChange` takes a `field` parameter;
  - `borrowerDiff`;
  - `borrowerLocationSet`;
  - the summary switch at about line 1769.
- Test: `test/domain/activity/activity_places_test.dart`. Update any existing test asserting the field `'Location'` on edits to `'Home location'`.

**Interfaces:**
- Consumes: Task 1 fields and `PlaceKind.label`.
- Produces:
  - `ActivityChange? borrowerLocationChange(BorrowerLocation? before, BorrowerLocation? after, {String field = 'Home location'})`.
  - `ActivityBuilder.borrowerLocationSet({..., PlaceKind place = PlaceKind.home})`. Its field is `'Home location'` or `'Office location'`.

- [ ] **Step 1: Write the failing tests:**
  - `borrowerDiff` rows, in this order after the 'Notes' row:
    - `'Office address'` (text);
    - `'Office location'` (accuracy);
    - `'Home location'` (accuracy, replacing `'Location'`);
    - `'Other place'` (text);
    - `'Primary place'` (`PlaceKind.label`, `'None'` when null).
  - A full edit touching every field stays at 12 rows or fewer (`changes.length <= 12`).
  - No change text contains a coordinate: assert none contains `'12.97'` for a location at lat 12.971599.
  - Summary text:
    - `'Saved the home location of Ravi Kumar'`, `'Updated the office location of …'`, `'Removed the home location of …'`;
    - a legacy entry with field `'Location'` → `'Saved the location of …'`, unchanged.
- [ ] **Step 2:** `flutter test test/domain/activity/`. Expected: the new tests FAIL.
- [ ] **Step 3:** Implement. The summary derives the place word from `changes.first.field`: `'Home location'` → `'home '`, `'Office location'` → `'office '`, anything else → `''`.
- [ ] **Step 4:** `flutter test test/domain/activity/`. Expected: all PASS.
- [ ] **Step 5:** Commit: `"Borrower places: activity labels and per-place location entries"`.

### Task 3: Repository and actions

**Files:**
- Modify: `lib/features/borrowers/data/borrower_repository.dart` (`createBorrower`, `updateBorrower`, `setBorrowerLocation`).
- Modify: `lib/features/borrowers/application/borrower_providers.dart` (`BorrowerActions.create` / `update` / `setLocation`).
- Test: `test/features/borrowers/borrower_places_repository_test.dart` (fake_cloud_firestore, set up the way `borrower_location_repository_test.dart` is).

**Interfaces:**
- Consumes: Task 1, Task 2.
- Produces:
  - `createBorrower` / `updateBorrower` (and the matching `BorrowerActions`) gain `String? officeAddress`, `BorrowerLocation? officeLocation`, `String? otherAddress`, `PlaceKind? primaryPlace`.
  - **On update these are the form's full new values**, not deltas. Null means absent. The existing `location` / `clearLocation` semantics stay.
  - `setBorrowerLocation(..., PlaceKind place = PlaceKind.home)` writes `location` for home and `officeLocation` for office. It asserts `place != other`. `BorrowerActions.setLocation(borrower, location, {PlaceKind place = PlaceKind.home})`.
- Write rules:
  - The update map writes each new field only when it changed: the value, or `FieldValue.delete()` when it became absent.
  - **`primaryPlace` is written only when it changed.** The caller (the form) passes the computed primary. When no places remain, it is absent, so it is deleted if it was stored.
  - Addresses are trimmed; blank → absent.

- [ ] **Step 1: Write the failing tests:**
  - `'create with office and other writes the fields and primaryPlace'`.
  - `'legacy edit leaves places alone'`: borrower with only `location`; edit the name with `primaryPlace: null`, other places null → the doc has no `primaryPlace` / office / other keys and `location` is unchanged.
  - `'clearing every place deletes primaryPlace'`.
  - `'blank address saves as absent'`.
  - `'member capture of office writes only officeLocation and updatedAt'`: read the doc keys diff and the activity field `'Office location'`.
  - `'unchanged capture writes nothing'`.
  - `'address over 200 throws ValidationFailure'`.
- [ ] **Step 2:** `flutter test test/features/borrowers/borrower_places_repository_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement (validate with `BorrowerValidators.address`).
- [ ] **Step 4:** Run `flutter test test/features/borrowers/`. Expected: all PASS, including the existing location and other-phones tests.
- [ ] **Step 5:** Commit: `"Borrower places: repository and actions"`.

### Task 4: Firestore rules and rules tests

**Files:**
- Modify: `firebase/firestore.rules`, borrowers block (about lines 443-515).
- Create: `firebase/test/borrower_places.test.js` (copy the setup of `borrower_other_phones.test.js`).

**Interfaces:**
- Consumes: the field names and values from Task 1.
- Rules to add:
  - `validAddress(a)`: `a is string && a.size() >= 1 && a.size() <= 200`.
  - `validPlaces(d)`:
    - each of `officeAddress` / `otherAddress` is absent or `validAddress`;
    - `primaryPlace` is absent or `in ['office','home','other']`.
  - `primaryExists(d)`: `primaryPlace == 'office'` needs `officeAddress` or `officeLocation`; `'home'` needs `location`; `'other'` needs `otherAddress`.
  - **Owner create:** `validPlaces` && `validLocation(officeLocation, null)` && (no `primaryPlace` || `primaryExists`).
  - **Owner update:** `validPlaces` && `validLocation(newOffice, oldOffice)` && (`!('primaryPlace' in affectedKeys())` || !('primaryPlace' in request.resource.data) || `primaryExists`).
  - **Member branch:** today's `onlyChanged(['location','updatedAt'])` **or** `onlyChanged(['officeLocation','updatedAt'])`, each with `validLocation` on that field.

- [ ] **Step 1: Write the failing tests.** Each case is one `it(...)`, `assertSucceeds` or `assertFails`:
  - owner: create with all places; set and change primary; clear all places with primary deleted;
  - denied: owner primary naming a missing place; `primaryPlace: 'shop'`; 201-character address; office location with `capturedBy` ≠ caller;
  - collector: capture home; capture office;
  - collector denied: `officeAddress`; `primaryPlace`; home + office in one write;
  - non-member denied: capture;
  - **owner archive with stale `primaryPlace` allowed** (seed `primaryPlace: 'home'` with no `location`);
  - **old-client shapes allowed**: owner edit of name/notes only; owner clears `location` while `primaryPlace == 'home'`; member capture of `location`.
- [ ] **Step 2:** `cd firebase && npm test -- borrower_places`. Expected: the new allow/deny cases FAIL against the current rules (at least the office capture and address checks).
- [ ] **Step 3:** Implement the rules.
- [ ] **Step 4:** `cd firebase && npm test`. Expected: the whole rules suite PASSES.
- [ ] **Step 5:** Commit: `"Borrower places: Firestore rules and rules tests"`. **Do not deploy.**

### Task 5: Borrower form — Places section

**Files:**
- Create: `lib/features/borrowers/presentation/widgets/place_card.dart` (one place card: header icon, title, Primary pill or Make primary, and the body slots).
- Create: `lib/features/borrowers/presentation/widgets/places_form_section.dart` (the three cards plus the primary logic).
- Create: `lib/features/borrowers/presentation/widgets/primary_place_pill.dart` (the sage pill: star icon plus label; also used by Task 6).
- Modify: `lib/features/borrowers/presentation/widgets/borrower_form.dart`:
  - replace the single `LocationCaptureField` at about line 521 with `PlacesFormSection`;
  - wire the values into the create/update calls at about lines 313-328;
  - add address errors to the `FormGate` error list.
- Test: `test/features/borrowers/borrower_places_form_test.dart`.

**Interfaces:**
- Consumes:
  - `LocationCaptureField(initial:, onChanged:, enabled:)` (existing);
  - `fallbackPrimary`, `PlaceKind`, `BorrowerValidators.address`;
  - Task 3 action parameters.
- Produces:
  - `PrimaryPlacePill({String label = 'Primary'})`. The profile passes `'Primary · usually meet here'`.
  - Keys for the tests:
    - `ValueKey('place_card_<kind>')`, `ValueKey('place_make_primary_<kind>')`, `ValueKey('place_primary_<kind>')`;
    - `ValueKey('place_address_office')`, `ValueKey('place_address_other')`;
    - the GPS field inside the office card keyed `ValueKey('place_gps_office')`, and home `ValueKey('place_gps_home')`.
- Copy:
  - section title `'Places'`;
  - helper `'Where to find {first name}. Mark the one where you usually meet as primary.'` (first name = the first word of the name field, read live), or `'Where to find this borrower. Mark the one where you usually meet as primary.'` when the name is empty;
  - Other hint `'e.g. Shop at the weekly market'`;
  - button `'Make primary'`; field label `'Address'`.

- [ ] **Step 1: Write the failing widget tests:**
  - `'first place filled becomes primary'`: type an Other address → `place_primary_other` shows.
  - `'Make primary moves it'`: office address + other address → tap `place_make_primary_office` → the office pill shows and the other card shows Make primary.
  - `'emptying the primary moves it home, office, other'`.
  - `'empty card shows neither pill nor Make primary'`.
  - `'address over 200 blocks Save with the error'`.
  - `'save passes the places and the computed primary'`: fake `BorrowerActions` records the args.
  - `'edit of a legacy borrower opens with Home primary and saves no primaryPlace change unless touched'`.
  - `'helper uses the first name'`.
  - `'1.3x text scale: no overflow'` (`tester.takeException()` is null).
- [ ] **Step 2:** `flutter test test/features/borrowers/borrower_places_form_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement. Primary state in the form:
  - `PlaceKind? _primary`, initialised from `primaryPlaceOf(existing)`.
  - After any change: if `_primary` no longer exists, `_primary = fallbackPrimary(existing set)`.
  - If `_primary` is null and a place now exists, it becomes that place.
  - On save, pass `_primary` when the user touched primary or changed any place field. Otherwise pass the stored `existing.primaryPlace` unchanged. This keeps a legacy edit of name or notes from writing `primaryPlace`.
- [ ] **Step 4:** Run `flutter test test/features/borrowers/`, then the existing form tests that referenced the old location field. Expected: all PASS; update the finders that pointed at the old field.
- [ ] **Step 5:** Commit: `"Borrower places: form Places section"`.

### Task 6: Profile — Places card, capture per place, overflow Directions

**Files:**
- Create: `lib/features/borrowers/presentation/widgets/borrower_places_card.dart` (replaces `BorrowerLocationRow` in the Details tab).
- Modify: `lib/features/borrowers/presentation/widgets/borrower_details_tab.dart` (line 49 → `BorrowerPlacesCard`).
- Modify: `lib/features/borrowers/presentation/widgets/borrower_profile_view.dart` (overflow Directions at about line 342 uses `directionsTarget`).
- Move the capture/snackbar logic out of `borrower_location_row.dart` into the new card, then delete `borrower_location_row.dart`. Update or replace its tests: `borrower_contact_location_test.dart`, `sprint10b_tester_test.dart` and others that find `BorrowerLocationRow`.
- Modify: `lib/features/borrowers/presentation/location_copy.dart` (add `addressCopied = 'Address copied'`, `noPlaces = 'No places yet'`, `addPlaces = 'Add places'`, `capture = 'Capture location'`, `primaryUsual = 'Primary · usually meet here'`).
- Test: `test/features/borrowers/borrower_places_card_test.dart`.

**Interfaces:**
- Consumes: `placesOf`, `directionsTarget`, `PrimaryPlacePill`, `BorrowerActions.setLocation(…, place:)`, `mapsLauncherProvider.directions`, `Clipboard.setData`.
- Produces: keys:
  - `ValueKey('places_card')`;
  - `ValueKey('place_row_<kind>')`;
  - `ValueKey('place_directions_<kind>')`, `ValueKey('place_copy_<kind>')`, `ValueKey('place_capture_<kind>')`;
  - `ValueKey('places_edit')`.
- Layout:
  - **Primary block first:** icon, label, pill; address in `bodyMd`; `'Location ±8 m · captured 30 Dec 2026'` in tabular `textSecondary`; the poor-accuracy `LocationNotice` when over 100 m.
    - Buttons: secondary `Directions` (GPS only) and ghost `Copy address` (address only).
    - Owner and collector also get a ghost `Capture location` / `Update location` when the place is home or office.
  - **Then slim rows** for the rest, as in the spec.
  - **Empty Home / Office rows** with a `Capture location` action are shown to every member. Office's row is shown when Office is absent.
  - `Edit` (owner only) opens `showBorrowerForm`.
  - **No places:** `'No places yet'`, a Capture home location action, and an owner-only `'Add places'`.

- [ ] **Step 1: Write the failing widget tests:**
  - compact (390 wide) and expanded (1280 wide):
    - primary first with its pill;
    - Directions calls the maps fake with the primary's lat/lng;
    - Copy address puts the address on the clipboard and shows `'Address copied'`.
  - `'office with address only shows Copy, no Directions'`.
  - `'collector sees Capture on Office and saves officeLocation'`: fake actions record `place: PlaceKind.office`; no Edit button for a collector.
  - `'legacy borrower shows Home as primary'`.
  - `'stale primary falls back'`.
  - `'no places empty state'`: an owner sees Add places, a collector doesn't.
  - `'overflow Directions uses directionsTarget and hides with no GPS'`.
  - `'1.3x text scale: no overflow'`, compact.
- [ ] **Step 2:** `flutter test test/features/borrowers/borrower_places_card_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement, then delete `borrower_location_row.dart` and fix its old tests.
- [ ] **Step 4:** Run `flutter test` (full suite) and `flutter analyze`. Expected: all PASS, no issues. Then `git checkout -- firebase/test/fixtures/vault_maps.json`.
- [ ] **Step 5:** Commit: `"Borrower places: profile Places card"`.

### Task 7: Device check (no deploy without asking)

- [ ] **Step 1:** Build a debug APK with `cd android && ./gradlew assembleDebug` and install it on the emulator.
  - **The user unlocks the MPIN.** Never enter it.
  - Use Test Company 2 only.
- [ ] **Step 2:** Before any save, **ask the owner to deploy the rules**. Saves of `officeAddress` and the other new fields are denied until the rules are deployed.
- [ ] **Step 3 (after deploy):** On Gopal (legacy):
  - the profile shows Home as primary;
  - add an Office address, Capture office location, add an Other address;
  - Make primary → Office;
  - check Directions, Copy address and the overflow Directions;
  - check the activity feed text has no coordinates.
  - Take screenshots of the profile at phone size.
- [ ] **Step 4:** Report the results. The owner says when to push or open a PR.
