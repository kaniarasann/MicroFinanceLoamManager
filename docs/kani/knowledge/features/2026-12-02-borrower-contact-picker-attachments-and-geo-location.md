# Borrower contact picker, attachments (image/PDF) and geo-location
**Type:** feature
**Run ID:** 2026-12-02-borrower-contact-picker-attachments-and-geo-location
**Living doc:** docs/kani/runs/2026-11-20-nordic-ledger-multi-company-money-lending-app-architecture-schema-claudemd.md (the dated "Addendum 2026-12-02" subsections in Sections 0–3; Sprints 10, 10b, 10c and 10d in Section 4; the 2026-12-02 subsections in Sections 5 and 6)

## Summary
The request was three things: borrower phone numbers from the contact book, image/PDF attachments on transactions, and borrower geo-location.

What was built:
- **Contact picker:** a permission-free system picker.
- **Location:** GPS capture that works offline, with Directions that open Google Maps.
- **Attachments:** on payments, reversals, loans and borrowers, uploaded through an offline outbox to Firebase Cloud Storage (us-east1).
- **Also:** a Reports attachment count, privacy and Data safety updates, and a landscape camera-cutout fix.

All four sprints passed: 1913 Flutter tests and 797 rules tests, no bugs open.

## Key Decisions
- **Contact picker:** an in-house Kotlin `MethodChannel` (`ACTION_PICK` on `Phone.CONTENT_URI`) instead of a pre-1.0 package. It guarantees no READ_CONTACTS permission, and a picked number goes through `IndianPhone.toE164`/`nationalDisplay`, never the input formatter.
- **Location:** `Borrower.location` (lat/lng at 6 decimals, accuracy, captured at/by), stored only when set. Collectors get a rules branch allowing them to change only `location` and `updatedAt`. Activity is `borrowerLocationSet`, with no coordinates.
- **Attachments collection:** a separate `companies/{cid}/attachments/{id}` collection. Transactions stay immutable, and removal is a soft-remove only.
- **Batching:** the attachment metadata doc is written in the action's `WriteBatch`. Payments carry `meta.attachments` on their existing activity entry; add-later and remove each write one activity entry.
- **Offline outbox (`core/sync/attachment_outbox.dart`):**
  - a per-uid manifest;
  - the file is copied in before the batch commits;
  - a server-existence check runs before upload;
  - one upload at a time, with backoff 30 s → 2 m → 10 m → 30 m and failed after 3 denials;
  - it runs only while the app is alive (no WorkManager).
- **Storage rules:** an upload must match a pending metadata doc with the same uid, content type and size. `resource == null` blocks overwrites. There is no update or delete.
- **Bucket region:** `us-east1`, chosen by the user for the free tier. Firestore stays in `asia-south1`, and the privacy policy says so.
- **Landscape:** `windowLayoutInDisplayCutoutMode=shortEdges` on `NormalTheme`, and the safe-area insets are centralised in `AdaptiveScaffold`.

## Patterns & Learnings
- **`open_filex` injects storage and media permissions.** Strip them with `tools:node="remove"`, and guard with `tool/check_manifest_permissions.dart` run on the merged release manifest.
- **The Storage emulator treats an overwrite as a create.** Add `resource == null` to the create rule.
- **`env.clearStorage()` in `@firebase/rules-unit-testing` only clears top-level objects.** Clean up nested paths yourself. Cross-service rules need both emulators running under the same project id.
- **Optional fields are omitted rather than written as null,** so rules use `get(field, null) == null`. Clearing a field needs `FieldValue.delete()`.
- **A "must equal caller" stamp (like `capturedBy`) must be enforced only when the value changes.** Otherwise other members' unrelated edits get denied.
- **Theme letterboxing:** `LaunchTheme`-only flags don't survive past the splash, so set window flags on `NormalTheme` in every `values*` variant.
- **Rules drift:** replaying the exact maps the Dart code writes against the deployed rules (the tester dumps them) catches drift that hand-written rules fixtures miss.
- **Shared files need an extension:** cached and outbox files are named by id, so copy them to a `.jpg`/`.pdf` name before sharing or opening.
- **Vitest flakes:** it sometimes reports "Worker exited unexpectedly"; rerun before treating it as a regression.

## Acceptance Criteria Met
- [x] Contact picker (no permission, +91 normalisation, multi-number, invalid → error, name only if empty, duplicate warning, cancel no-op, manual entry intact)
- [x] Borrower location (offline capture, accuracy, denied/off/timeout states, Directions, collector location-only write, activity without coordinates)
- [x] Attachments: adding (4 places, 3 sources, compression, limits, offline outbox, others' waiting state, immutable transactions, one activity per action, Firestore + Storage rules)
- [x] Attachments: viewing, sharing, removing (viewer, PDF open/share fallback, offline cache, owner soft-remove, reversal attachments)
- [x] Masked-Aadhaar hint
- [x] Reports attachment count with totals unchanged
- [x] Privacy policy, Data safety and listing content
- [x] Quality bar and landscape camera cutout
- [ ] Real-device behaviour proven only through the human sprint gates (no automated device run)
