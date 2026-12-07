# TROVE

An offline-first Android document scanner and manager built with Flutter and Kotlin, featuring automatic document detection, perspective correction, image filters and local PDF management.

Pages are captured with the device camera, edge-detected and straightened into a clean rectangle, filtered per page, assembled into an A4 PDF in a background isolate, and stored in app-private storage with metadata indexed in SQLite. No account, server, analytics, or `INTERNET` permission is used.

---

## 1. Screenshots

| Home (empty) | Home (library) | Capture | Review & save |
|---|---|---|---|
| ![Home empty](screenshots/19_home_empty_branded.png) | ![Home populated](screenshots/14_a015_home.png) | ![Scanner capture](screenshots/03_scan_captured.png) | ![Scan session](screenshots/04_scan_session.png) |

| Original (auto-crop) | Grayscale | Black & White | Enhanced |
|---|---|---|---|
| ![Original](screenshots/20_crop_auto_original.png) | ![Grayscale](screenshots/21_filter_grayscale.png) | ![Black and White](screenshots/22_filter_bw.png) | ![Enhanced](screenshots/23_filter_enhanced.png) |

| Document library | Document detail | In-app PDF viewer | Settings |
|---|---|---|---|
| ![Documents](screenshots/06_documents.png) | ![Detail](screenshots/18_a015_detail.png) | ![PDF viewer](screenshots/08_pdf_viewer.png) | ![Settings](screenshots/16_a015_settings.png) |

---

## 2. Project Overview & Objectives

TROVE is designed as a self-contained, local-first document archive for Android:

- **Privacy by architecture**: Declares no `android.permission.INTERNET`, disables Android cloud backup (`android:allowBackup="false"`), and keeps all PDFs, thumbnails, and database rows inside app-private internal storage.
- **Native-backed imaging**: Offloads memory-intensive edge detection, projective rectification, pixel filtering, and PDF page rendering to Kotlin and `android.graphics` APIs via a single `MethodChannel` (`com.trove.trove/intents`).
- **Predictable storage**: Stores document metadata in SQLite and binary files on disk with slugified, ID-suffixed filenames (`<slug>-<shortId>.pdf`), synchronizing renames and deletions across database and filesystem.

---

## 3. Features & Technical Architecture

### Technologies Used

- **Flutter & Dart**: UI layer, `provider` (`ChangeNotifier`) state management (`LibraryController`, `TroveNavigation`), `camera` plugin for live preview and capture, `pdf` package for pure-Dart A4 PDF assembly inside `Isolate.run`, plus `sqflite`, `path`, `intl`, and `uuid`.
- **Kotlin (`MainActivity.kt`)**: Native bridge executing bitmap and PDF work on a single-threaded `ExecutorService` (`Executors.newSingleThreadExecutor`) so the UI thread never blocks.
- **SQLite**: Local metadata persistence (`trove.sqlite`, schema v1).
- **Android APIs**: `PdfRenderer`, `BitmapFactory`, `Matrix.setPolyToPoly`, `Canvas`, `ExifInterface`, `FileProvider`, `ActivityCompat`, Storage Access Framework (`ACTION_OPEN_DOCUMENT`), and implicit intents (`ACTION_VIEW`, `ACTION_SEND`).

### Automatic Document Detection & Perspective Correction

- **Edge detection (`imageDetectDocument`)**: Decodes an EXIF-oriented, downscaled (`<= 512 px`) copy of the capture and combines morphologically closed Otsu flood-fill with convex-hull 4-corner simplification and gradient-guided Hough line detection.
- **Manual adjustment & fallback**: `CornerEditScreen` overlays four draggable corner handles, validates against crossed quadrilaterals, and falls back to a safe 6% border inset if no clear page boundary is detected.
- **Perspective rectification (`imageRectify`)**: Combines EXIF rotation and `Matrix.setPolyToPoly` into a single `Canvas` pass (clamped output width `240..2200` px, default `1700` px), recycling the decoded source bitmap before pixel filtering.

### Four Image Filters

Filters are defined in `lib/core/scan_filters.dart` and implemented natively in `MainActivity.kt` using 64-row strip processing:

1. **Original (`original`)**: Preserves the rectified capture unchanged.
2. **Grayscale (`grayscale`)**: Converts RGB to neutral luma (`(299R + 587G + 114B) / 1000`).
3. **Black & White (`blackWhite`)**: Adaptive thresholding using a 4x-downscaled local integral mean paired with a global Otsu dark-ink floor to keep text crisp under uneven lighting and shadows.
4. **Enhanced (`enhanced`)**: Contrast stretch anchored on the 2nd and 98th luminance percentiles with a smooth S-curve lookup table.

Filters are previewed in the editor (`imageFilterPreview`) and baked into each page at full cropped resolution (`imageRectify`), allowing pages in a multi-page scan to use different filters.

### Multi-Page Scanning & PDF Generation

- **Capture session**: `ScanCaptureScreen` supports live camera preview, flash/torch toggle, camera switching, and lifecycle-aware camera release/re-acquire (`WidgetsBindingObserver`).
- **Session review**: `ScanSessionScreen` lets users add or remove pages, name the document, and assign one of six categories (`Personal`, `Education`, `Finance`, `Identity`, `Work`, `Others`).
- **PDF assembly**: `PdfGenerator.buildPdf` embeds each JPEG page onto an A4 sheet inside `Isolate.run` and generates a first-page JPEG thumbnail (`imageThumbnail`).

### Local Database & File Storage

- **Storage layout (`TroveStoragePaths`)**:
  - `<filesDir>/trove/trove.sqlite` — SQLite database
  - `<filesDir>/trove/documents/` — stored PDFs (`<slug>-<shortId>.pdf`)
  - `<filesDir>/trove/thumbnails/` — first-page preview images
  - `<cacheDir>/trove_scan/<sessionId>/` — temporary captured page images
- **SQLite schema (`TroveDatabase`)**: Single `documents` table (`id`, `name`, `file_path`, `category`, `created_at`, `updated_at`, `page_count`, `size_bytes`, `source`, `thumbnail_path`) with indexes on `updated_at DESC` and `category`, parameterized queries, and wildcard-escaped `LIKE ... ESCAPE` search across name, category, origin, and page count.
- **File operations (`DocumentFileStore`)**: Renaming a document updates both the SQLite `name`/`file_path` and moves the PDF on disk via `File.rename`. Deleting a document removes its PDF, thumbnail, and database row. Missing files on disk are flagged on refresh, and Settings provides recursive disk accounting and full local store wipe.

### Android Permissions & Native Integrations

- **Permissions**: Declares only `android.permission.CAMERA` in `AndroidManifest.xml` (no storage permission required for app-private directories; no `INTERNET` permission). Runtime permission status, rationale checks (`shouldShowRequestPermissionRationale`), and permanent-denial routing to `ACTION_APPLICATION_DETAILS_SETTINGS` are handled directly in `MainActivity.kt`.
- **Intents & `FileProvider`**: Shares (`ACTION_SEND`) and opens (`ACTION_VIEW`) stored PDFs via `androidx.core.content.FileProvider` (`${applicationId}.fileprovider`) with `FLAG_GRANT_READ_URI_PERMISSION`, plus `<queries>` declarations for Android 11+ package visibility.
- **Imports**: Imports existing PDFs or images through Android's Storage Access Framework (`ACTION_OPEN_DOCUMENT`).
- **In-app PDF viewer**: Renders pages directly via `android.graphics.pdf.PdfRenderer` (`pdfPageCount`, `pdfRenderPage`).

---

## 4. Quantitative Summary

| Metric | Verified Value |
|---|---|
| Image-processing filters | 4 (`original`, `grayscale`, `blackWhite`, `enhanced`) |
| Document categories | 6 (`Personal`, `Education`, `Finance`, `Identity`, `Work`, `Others`) |
| PDF generation | Multi-page A4 PDF assembly in Dart `Isolate.run` |
| Metadata storage | SQLite schema v1 (`documents` table, 2 indexes) |
| Local binary storage | App-private PDFs & JPEG thumbnails (`files/trove/`), scan cache (`cache/trove_scan/`) |
| Native Kotlin bridge | `MainActivity.kt` (1,870 lines; 14 MethodChannel handlers on `com.trove.trove/intents`) |
| Host automated tests | **22 / 22 passed** (`flutter test --no-pub`) across 4 test files |
| On-device integration tests | 16 tests across 2 suites (`integration_test/library_flow_test.dart`, `integration_test/scan_features_test.dart`) |
| Static analysis | **0 errors, 0 warnings** (`flutter analyze --no-pub`) |
| Release APK size (`arm64-v8a`) | **19.8 MiB (20,769,330 bytes)** (`build/app/outputs/flutter-apk/app-release.apk`) |
| Supported Android version | Android 7.0+ (`minSdk = 24`) |
| Supported Android architecture | `arm64-v8a` (verified release build & physical device); universal APK builds also target `armeabi-v7a` and `x86_64` |

### Automated Test Breakdown

- **Host unit & widget tests (`flutter test --no-pub`) — 22 / 22 passed**:
  - `test/formatting_test.dart` (7 tests): SQL `LIKE` wildcard escaping, byte/page/date formatting, `TroveDocument` map serialization and legacy fallback.
  - `test/pdf_generator_test.dart` (7 tests): PDF header/EOF structure, multi-page byte growth, empty-input rejection, filename slugification and ID disambiguation.
  - `test/scan_filters_test.dart` (4 tests): filter ordering, Kotlin bridge key parity, unique labels, fallback behavior.
  - `test/corner_edit_screen_test.dart` (4 tests): default-corner fallback without native bridge, filter switching and reset to Original, crossed-quad guard, missing-image resilience.
- **On-device integration tests (`flutter test integration_test -d <device-id>`) — 16 tests**:
  - `integration_test/library_flow_test.dart` (3 tests): platform storage/PDF channel checks, end-to-end SQLite CRUD, search, category filtering, rename-moves-file, delete cleanup, and UI rendering.
  - `integration_test/scan_features_test.dart` (13 tests): full-page, rotated, trapezoid, dark-border, and blank-frame edge detection, uneven lighting & adaptive B&W, EXIF 90° orientation across detect/preview/rectify, all 4 pixel filters, mixed-filter multi-page PDF verification via `PdfRenderer`, and editor corner handles.

---

## 5. Installation & Execution

### Prerequisites

- Flutter SDK (built with Flutter 3.41 / Dart 3.11; Gradle 8.14, AGP 8.11.1, Kotlin 2.2.20, JDK 17)
- Android SDK with an emulator or physical device running **Android 7.0 (API 24)** or newer

### Setup & Run

```bash
git clone https://github.com/dv-06/Trove.git
cd Trove

flutter pub get
flutter devices
flutter run -d <device-id>
```

### Build APKs

```bash
# Release APK for 64-bit ARM devices (produces ~19.8 MiB APK)
flutter build apk --release --target-platform android-arm64

# Universal debug APK
flutter build apk --debug

# Install on a connected device
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell am start -n com.trove.trove/.MainActivity
```

### Run Tests

```bash
flutter analyze --no-pub
flutter test --no-pub
flutter test integration_test -d <device-id>
```

---

## 6. Project Layout

```text
lib/
  app.dart                         Providers and MaterialApp setup
  main.dart                        Entry point, portrait lock, system UI styling
  core/                            Theme, categories, scan filters, formatting, app info
  models/document.dart             TroveDocument model and SQLite map conversion
  data/
    database/trove_database.dart   SQLite schema v1, DocumentDao, escaped LIKE search
    storage/                       TroveStoragePaths, DocumentFileStore
    pdf/pdf_generator.dart         Isolate-backed multi-page A4 PDF builder
    platform/                      MethodChannel wrappers (paths, intents, camera, bitmaps, PDF)
  state/                           LibraryController, TroveNavigation
  screens/                         Home, Documents, Detail, PDF viewer, Settings, Scan flow
  widgets/                         Header, search field, category chips, document cards, dialogs
android/app/src/main/kotlin/com/trove/trove/MainActivity.kt
test/                              Host unit & widget tests (22 tests)
integration_test/                  On-device Android integration tests (16 tests)
```

---

## 7. Known Limitations

- **No OCR**: Search indexes document metadata (`name`, `category`, `source`, `page_count`) only, not text inside PDF bytes.
- **Planar perspective correction**: `Matrix.setPolyToPoly` models a planar homography, not curved page warp or lens distortion.
- **Contrast-based edge detection**: Pages on same-tone surfaces or clipped across multiple frame borders fall back to the 6% manual corner inset.
- **Per-page filter finalization**: Filters are chosen in the crop editor before accepting a page into the session.
- **Single-file import**: Document import handles one PDF or image at a time.
