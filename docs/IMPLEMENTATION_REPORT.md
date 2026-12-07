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

- **Scanner flow**: camera preview with torch/camera switch, capture, automatic
  page-edge detection, four-corner crop editor with live quad overlay and manual
  adjustment, perspective correction, per-page filters (Original, Grayscale,
  Black & White, Enhanced), multi-page session, review screen with per-page
  removal, naming and category selection.
- **PDF pipeline**: A4 PDF assembly in a background isolate, first-page JPEG
  thumbnails, page counting for imports.
- **Storage layer**: `TroveStoragePaths` (files vs cache separation),
  `DocumentFileStore` (write/rename/delete/size/slugify), whole-store deletion.
- **Database layer**: schema v1 with indexes, DAO with parameterised queries,
  wildcard-escaped `LIKE` search, aggregates for the dashboard.
- **Platform bridge (Kotlin)**: storage paths, camera permission with rationale and
  permanent-denial detection, `ACTION_VIEW`/`ACTION_SEND`/`ACTION_OPEN_DOCUMENT`
  over `FileProvider`, `PdfRenderer` page rendering, single-threaded background
  worker (`Executors.newSingleThreadExecutor`) so bitmap/PDF work never blocks the
  UI thread, EXIF-aware decoding and single-pass EXIF+projective `imageRectify`,
  morphologically closed Otsu flood-fill + convex hull + gradient-guided Hough
  quad detection with edge-coverage scoring, strip-processed page filters
  (including adaptive integral-image B&W and percentile LUT Enhanced).
- **UI**: dashboard, library, detail, PDF reader, settings, and all scan screens,
  built against the LORE-derived theme with cleaned-up, user-facing copy and the
  updated `Logo` branding across launcher icons, splash screen, header, empty
  states, and About.
- **Branding**: derived directly from `Logo` (`tools/make_branding.py`) into
  all Android adaptive/legacy launcher icon densities (`#833C2B` tile), splash
  marks, and in-app brand marks (`assets/branding/`).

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
| Image processing | `MainActivity.kt`: luminance histogram + Otsu threshold, flood fill, extreme-point corners, luma/B&W/contrast filters | Integration test asserts detected quads for upright and 8°-rotated pages and checks filter pixels |
| Intents | `ACTION_VIEW`, `ACTION_SEND`, `ACTION_OPEN_DOCUMENT`, `FileProvider` with read grants | Share/open handlers wired to the same PDF path |
| Application lifecycle | Camera released on `inactive/paused/hidden`, re-acquired on `resumed` | Capture session survives backgrounding |
| Storage management | internal `files/` for user data, `cache/` for scan pages, byte accounting, missing-file detection | Storage figures in Settings match created files |
| Concurrency | PDF assembly in `Isolate.run` | Save shows a spinner while the UI stays responsive |

## 6. Verification actually performed

**Static analysis:** `flutter analyze --no-pub` → *No issues found.*

**Host unit tests:** `flutter test` → 22 tests passed
(formatting/escaping/serialisation, PDF header & growth, slug/file-name rules,
filter metadata, corner-editor fallback, filter switching, crossed-quad guard,
and missing-image resilience).

**On-device integration tests:** `flutter test integration_test -d emulator-5554`
(`Pixel_6`, Android 16 / API 36) → 16 tests passed across two suites:

1. `integration_test/library_flow_test.dart` (3 tests): platform channels report
   app storage and reject a missing PDF; scan → PDF → thumbnail → SQLite row →
   search (name/category/origin) → category filter → rename (file moved) →
   duplicate-name disambiguation → reopen persistence → delete (file + thumbnail
   removed); dashboard, library and settings render the stored document.
2. `integration_test/scan_features_test.dart` (13 tests): full-page detection,
   8°-rotated detection, missing-image fallback, all four filters verified on
   decoded pixels, preview generation, small-source preview, mixed-filter
   multi-page PDF verified via `PdfRenderer` on both pages, perspective
   trapezoid detection & alignment, uneven-lighting/shadow detection & adaptive
   B&W shadow preservation, dark-border & near-full-frame detection, blank-frame
   safe fallback, EXIF 90° orientation end-to-end across detect/preview/rectify,
   and adjustable editor handles.

**Physical device & release build:**

- Built ARM64 release APK (`flutter build apk --release --target-platform android-arm64`)
  → `build/app/outputs/flutter-apk/app-release.apk` (19.8 MB).
- Installed via `adb -s 00118648R004885 install -r` onto Samsung Galaxy A01
  (`SM-A015`, `arm64-v8a`, Android 16 / SDK 36), preserving existing user data
  and scanned document (`Scan 2 Dec 23:30`).
- Launched `com.trove.trove/.MainActivity` on the physical device (`1.54s` cold
  draw, Vulkan Impeller backend, zero crashes/Flutter errors) and captured
  updated screenshots in `screenshots/`.

**Manual device walkthrough** (screenshots in `screenshots/`):

| Step | Result |
|---|---|
| Launch `com.trove.trove/.MainActivity` | App opens on Home, no crash, no black frame |
| Home (empty) | "Your archive", 0 documents / 0 scanned / 28.0 KB on disk, scan card, import row, empty-state card |
| Scan tab → camera | Preview, flash, camera switch, shutter |
| Capture → crop | Auto-detected quad pre-filled, 4 draggable handles, filter row, Reset, Retake, "Use this page" |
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
- Emulator camera output is a synthetic scene, so real-world camera scan quality
  should be evaluated on the physical device. Automated cropping, perspective
  correction, EXIF rotation, shadow handling, and all four filters were verified
  on-device using `scan_features_test.dart`, and the ARM64 release APK was
  installed and launched on the Samsung Galaxy A01 (`00118648R004885`).
- Page detection relies on detectable edge/luminance contrast between paper and
  surface. Same-tone backgrounds or pages clipped across multiple frame edges can
  yield no quad; the editor then uses a 6% inset and manual corner dragging.
- A page's filter is chosen before it is accepted; there is no post-hoc re-filter.
- Single-document import; no batch import.
- Debug APK is large (all ABIs); use `--target-platform` for smaller builds.
- If the Flutter SDK path contains a space, `flutter build` fails inside Flutter's
  native-asset hook runner; use a space-free SDK path (for example `D:\flutter`).
