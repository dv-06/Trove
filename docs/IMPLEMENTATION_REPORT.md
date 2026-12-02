# TROVE — Implementation Report

**Project:** TROVE — Android document scanner and manager
**Location:** `D:\Dishanth-Project\Trove` (independent of `D:\Dishanth-Project\Lore`)
**Purpose:** Basics of Operating Systems lab submission
**Stack:** Flutter 3.41 / Dart 3.11, Android (Kotlin bridge), SQLite, Android graphics APIs

---

## 1. What was reused from LORE

Only design and conventions, never code paths that belong to LORE's domain.

| Reused | Detail |
|---|---|
| Design system | `LoreColors`/`LoreSpacing`/`LoreRadius`/`LoreTypography` → `TroveColors`/`TroveSpacing`/`TroveRadius`/`TroveTypography`, identical values (archival ivory `#FBF9F5`, burnt terracotta `#974221`, graphite secondary, deep-teal privacy accent, 2/4/6/8/12 px radii, Plus Jakarta Sans + JetBrains Mono type ramp). |
| Theme wiring | Material 3 `ColorScheme`, `AppBarTheme`, `NavigationBarTheme` (64 dp, transparent indicator, mono labels), `CardTheme` (1 px outline, 8 px radius), input/button/chip/divider themes, all carried over with TROVE's namespace. |
| Layout patterns | Header with brand mark + wordmark + a small status pill; section labels in uppercase mono; hairline-bordered white cards on ivory canvas; 48 dp minimum touch targets with inset painted badges; list rows with glyph, title, one-line meta and chevron; empty/error/loading states. |
| Component shapes | `LoreSearchField` → `TroveSearchField`, `CategoryChip` (including the 11 px vertical padding that lifts the hit area to 48 dp), `DocumentListItem` → `TroveDocumentCard`. |
| Structure | `lib/core`, `lib/widgets`, `lib/screens`, `lib/state`, `provider`-based controllers, `ChangeNotifier` with explicit `loading/ready/error` states. |
| Splash approach | Android `layer-list` launch background in the app's ivory with a centred mark, plus a `values-v31` splash colour, mirroring LORE's launch screen. |

Deliberately **not** reused: LORE's backend client, auth/session gate, on-device LLM,
OCR/extraction pipeline, relationship graph, reminders, and its Drift schema. TROVE
is a document scanner, so those features were excluded rather than ported.

## 2. What was independently implemented

- **Scanner flow**: camera preview with torch/camera switch, capture, four-corner
  crop editor with live quad overlay, perspective correction, multi-page session,
  review screen with per-page removal, naming and category selection.
- **PDF pipeline**: A4 PDF assembly in a background isolate, first-page JPEG
  thumbnails, page counting for imports.
- **Storage layer**: `TroveStoragePaths` (files vs cache separation),
  `DocumentFileStore` (write/rename/delete/size/slugify), whole-store deletion.
- **Database layer**: schema v1 with indexes, DAO with parameterised queries,
  wildcard-escaped `LIKE` search, aggregates for the dashboard.
- **Platform bridge (Kotlin)**: storage paths, camera permission with rationale and
  permanent-denial detection, `ACTION_VIEW`/`ACTION_SEND`/`ACTION_OPEN_DOCUMENT`
  over `FileProvider`, `PdfRenderer` page rendering, bitmap rectify/thumbnail.
- **UI**: dashboard, library, detail, PDF reader, settings, and all scan screens,
  built against the LORE-derived theme.
- **Branding**: TROVE chest mark generated geometrically (`tools/make_branding.py`),
  adaptive launcher icon, splash mark, in-app wordmark.

## 3. Architecture

```
UI (screens + widgets)
   ↓ provider
LibraryController  ── DocumentDao ── TroveDatabase (SQLite)
                   ── DocumentFileStore ── TroveStoragePaths (dart:io)
                   ── PdfGenerator (isolate)
                   ── Platform channels ── MainActivity.kt
                                             ├ FILES/CACHE paths
                                             ├ CAMERA permission
                                             ├ intents + FileProvider
                                             ├ PdfRenderer
                                             └ Bitmap rectify/thumbnail
```

Single source of truth: screens never touch SQLite or files directly; every write
goes through `LibraryController`, which reloads rows and counts after each change.

## 4. Root causes found during verification

Two problems were diagnosed rather than worked around:

1. **Blank Home screen (application bug).** The dashboard stat strip used
   `Row(crossAxisAlignment: CrossAxisAlignment.stretch)` directly inside a `ListView`.
   The list gives children unbounded height, so the row stretched to the whole
   viewport height and pushed the scan card, action rows and recent strip off-screen.
   The accessibility dump showed the stat node spanning `y=409…1424`, proving the
   overflow. Fixed by wrapping the row in `IntrinsicHeight`, which bounds the height
   so the three tiles can still share equal height. Verified: after the fix the stat
   strip is 184 px tall and the scan card is visible at `y=629…777`.

2. **"Test finished." screen on the emulator.** The device was running the APK that
   `flutter test integration_test` installs — a package whose Dart entry point is the
   test harness. Installing the normal `app-release.apk` and launching
   `com.trove.trove/.MainActivity` showed the real application. The manifest, package
   (`com.trove.trove`), launcher activity and `lib/main.dart` entry point were checked
   and are correct.

Additional environment fixes (not app changes):

- `permission_handler_android 14.1.1` ships a Gradle script that does not compile
  against the project's Kotlin plugin; the dependency was removed and the camera
  permission is now requested natively.
- `pdfrx` pulled in `objective_c`, whose native-asset hook fails when the Flutter SDK
  path contains a space; it was replaced with Android's own `PdfRenderer`.
- The `image` package version resolved by `pdf 3.12` could not compile against
  `archive 4.0.9`; bitmap work moved to Android APIs and the override in
  `pubspec.yaml` pins a single compatible `archive`.

## 5. OS concepts and where they are demonstrated

| Lab concept | Implementation | Evidence |
|---|---|---|
| File management | `DocumentFileStore` create/read/rename/delete; PDF renamed on title change | Integration test asserts the new path exists and the old path is gone |
| Database management | SQLite v1 schema, indexes, DAO, aggregates | Integration test: insert, search, counts, category filter, reopen persistence |
| Permission management | `CAMERA` runtime request in Kotlin, rationale/`permanentlyDenied` handling, settings intent | Denied state screen and system prompt observed on device |
| Android APIs | `PdfRenderer`, `BitmapFactory`, `Matrix.setPolyToPoly`, `Canvas`, `Bitmap.compress`, `Context.getFilesDir/getCacheDir` | In-app page rendering and corrected page size observed |
| Intents | `ACTION_VIEW`, `ACTION_SEND`, `ACTION_OPEN_DOCUMENT`, `FileProvider` with read grants | Share/open handlers wired to the same PDF path |
| Application lifecycle | Camera released on `inactive/paused/hidden`, re-acquired on `resumed` | Capture session survives backgrounding |
| Storage management | internal `files/` for user data, `cache/` for scan pages, byte accounting, missing-file detection | Storage figures in Settings match created files |
| Concurrency | PDF assembly in `Isolate.run` | Save shows a spinner while the UI stays responsive |

## 6. Verification actually performed

**Static analysis:** `flutter analyze` → *No issues found.*

**Host unit tests:** `flutter test` → 14 tests passed
(formatting/escaping/serialisation, PDF header & growth, slug/file-name rules).

**On-device integration tests:** `flutter test integration_test -d emulator-5554` →
3 tests passed:

1. platform channels report app storage and reject a missing PDF;
2. scan → PDF → thumbnail → SQLite row → search (name/category/origin) → category
   filter → rename (file moved) → duplicate-name disambiguation → reopen persistence
   → delete (file + thumbnail removed);
3. dashboard, library and settings render the stored document.

**Manual device walkthrough** (screenshots in `screenshots/`):

| Step | Result |
|---|---|
| Launch `com.trove.trove/.MainActivity` | App opens on Home, no crash, no black frame |
| Home (empty) | "Your archive", 0 documents / 0 scanned / 28.0 KB on disk, scan card, import row, empty-state card |
| Scan tab → camera | Preview, flash, camera switch, shutter |
| Capture → crop | Corner editor with 4 draggable handles, Reset, Retake, "Use this page" |
| Accept page | "1 page captured", thumbnail, Review (1) |
| Review | Page tile, name field, six categories, Save PDF |
| Save | Home shows 1 document / 1 scanned / 141.6 KB, recent strip shows the document |
| Documents tab | Row with category, pages, size, date; category chips with counts |
| Detail | Preview, page count, rename/category actions, metadata, storage path |
| In-app PDF | Page 1 of 1 rendered by `PdfRenderer` |
| Search | `lab` → 1 result; Personal filter → 0 results + clear-filters state |
| Rename | Dialog, applied name shown in the list |
| Settings | Storage figures, clear-data action, privacy block, concept map, version |

## 7. Dependencies

`provider`, `sqflite`, `path`, `camera`, `pdf`, `intl`, `uuid`.
Dev: `flutter_test`, `integration_test`, `flutter_lints`, plus a pinned
`archive` override required by `pdf`/`image`.

## 8. How to run

See `README.md` §4. Short version:

```bash
flutter pub get
flutter run -d <device-id>
flutter build apk --debug     # build/app/outputs/flutter-apk/app-debug.apk
```

## 9. Known limitations

- No OCR: search is metadata-only.
- Perspective correction is a planar homography; no lens-distortion or curl modelling.
- Emulator camera output is a synthetic scene, so scan quality must be judged on a
  real device.
- Single-document import; no batch import.
- Debug APK is large (all ABIs); use `--target-platform` for smaller builds.
- If the Flutter SDK path contains a space, `flutter build` fails inside Flutter's
  native-asset hook runner; use a space-free SDK path (for example `D:\flutter`).
