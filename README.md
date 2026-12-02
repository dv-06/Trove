# TROVE

**Your documents. Organized. Accessible.**

TROVE is a local-first Android document scanner and manager. Pages are photographed
with the device camera, straightened into a rectangle, assembled into a PDF and
stored in the app's private storage, with the metadata kept in SQLite. Nothing is
uploaded, nothing is synced, and no account is required.

Built as a **Basics of Operating Systems** lab project, with a UI derived from the
"Archival Precision" design system of the reference LORE project.

---

## 1. Screens

| Dashboard (empty) | Dashboard (with a scan) | Scanner |
|---|---|---|
| ![empty](screenshots/01_home_empty.png) | ![home](screenshots/05_home_with_document.png) | ![scan](screenshots/03_scan_captured.png) |

| Crop / perspective | Review & save | Document detail |
|---|---|---|
| ![crop](screenshots/02_scan_corner.png) | ![session](screenshots/04_scan_session.png) | ![detail](screenshots/07_document_detail.png) |

| Library | In-app PDF | Settings |
|---|---|---|
| ![docs](screenshots/06_documents.png) | ![pdf](screenshots/08_pdf_viewer.png) | ![settings](screenshots/11_settings.png) |

Also captured: [search results](screenshots/09_search.png),
[empty category filter](screenshots/10_filter_empty.png),
[rename applied](screenshots/12_renamed.png).

---

## 2. Features

- **Dashboard** — document count, scanned count, on-disk usage, quick scan,
  library shortcut, import, and a recent strip.
- **Scanning** — camera preview, torch, camera switch, repeated capture for
  multi-page documents, four-corner crop with perspective correction, retake.
- **PDF output** — one A4 PDF per document, images embedded, page count and file
  size recorded.
- **Library** — list with first-page thumbnails, category chips with counts,
  rename, change category, delete, share, open.
- **Search** — live search over name, category, origin and page count; combined
  with the category filter.
- **Categories** — Personal, Education, Finance, Identity, Work, Others.
- **Viewing** — in-app PDF reader (Android `PdfRenderer`) plus "open in another
  app" and share through intents.
- **Settings** — storage accounting, clear-local-data with confirmation, privacy
  statement, OS concept map, version.

---

## 3. Requirements

- Flutter 3.41.x (Dart 3.11) — `flutter doctor` should be clean for Android.
- Android SDK with an emulator or a device running **Android 7.0 (API 24)** or newer.
- No network access is required by the app at runtime.

> **Note on the SDK path.** Flutter's native-asset hook runner fails if the Flutter
> SDK path contains a space (a Dart tool bug, not a TROVE bug). Keep the SDK under a
> space-free path such as `D:\flutter` if you hit
> `Building native assets failed` during a build.

---

## 4. Run it

```bash
cd D:\Dishanth-Project\Trove

flutter pub get
flutter devices                          # confirm the emulator is listed
flutter run -d <device-id>               # debug build with hot reload
```

Build an installable APK:

```bash
# universal debug APK (deliverable)
flutter build apk --debug
# -> build/app/outputs/flutter-apk/app-debug.apk

# smaller, for a single ABI (faster to install on emulators)
flutter build apk --release --target-platform android-x64

# install and launch from a shell
adb install -r build/app/outputs/flutter-apk/app-debug.apk
adb shell am start -n com.trove.trove/.MainActivity
```

Opening the folder in Android Studio also works: open `android/` as a project, or
open the repository root and let Flutter tooling wire it up.

---

## 5. Tests

```bash
flutter analyze                       # 0 issues
flutter test                          # 14 host unit tests
flutter test integration_test -d <device-id>   # 3 on-device tests
```

| Suite | What it covers |
|---|---|
| `test/formatting_test.dart` | byte/date formatting, SQL LIKE escaping, model serialisation |
| `test/pdf_generator_test.dart` | PDF header/EOF, multi-page growth, empty input, file naming |
| `integration_test/library_flow_test.dart` | SQLite CRUD + search + counts, scan → PDF → thumbnail → row, rename moves the file, delete removes files, persistence across controller restart, dashboard/library/settings rendering |

Host unit tests cannot exercise SQLite: `sqflite` is a platform plugin, and the
desktop FFI binding depends on native assets that this machine's Flutter SDK path
breaks. The data layer is therefore verified on the device, where it actually runs.

---

## 6. OS concepts in the implementation

| Concept | Where it lives | What it does |
|---|---|---|
| **File management** | `lib/data/storage/document_file_store.dart` | Creates, writes, renames (`File.rename`) and deletes PDFs and thumbnails with `dart:io`; slugified, id-suffixed file names. |
| **Database management** | `lib/data/database/trove_database.dart` | SQLite schema v1, indexes on `updated_at` and `category`, parameterised queries, `LIKE ... ESCAPE` for search. |
| **Permission management** | `MainActivity.kt`, `lib/data/platform/camera_permission.dart` | `CAMERA` declared in the manifest, requested at runtime via `ActivityCompat.requestPermissions`, resolved in `onRequestPermissionsResult`, `shouldShowRequestPermissionRationale` distinguishes "denied" from "denied for good", permanent denial routes to Android settings. |
| **Android APIs** | `MainActivity.kt` | `PdfRenderer` renders stored PDFs to page images; `BitmapFactory`/`Matrix.setPolyToPoly`/`Canvas`/`Bitmap.compress` perform perspective correction and thumbnailing; `Context.getFilesDir()` / `getCacheDir()` define storage. |
| **Intents** | `MainActivity.kt`, `lib/data/platform/android_intents.dart` | `ACTION_VIEW`, `ACTION_SEND`, `ACTION_OPEN_DOCUMENT` with `FileProvider` `content://` URIs, per-URI read grants, and a `queryIntentActivities` visibility check. |
| **Application lifecycle** | `lib/screens/scan/scan_capture_screen.dart` | `WidgetsBindingObserver` releases the camera on `inactive`/`paused`/`hidden` and re-acquires it on `resumed`; the scanner keeps its pages across that transition. |
| **Storage management** | `lib/data/storage/storage_paths.dart` | App-private internal storage for user data, cache directory for temporary scan pages, recursive byte accounting, `FileSystemException` tolerated per entry. |
| **Concurrency** | `lib/data/pdf/pdf_generator.dart` | PDF assembly runs in a background isolate (`Isolate.run`) so the UI thread never blocks; bitmap work runs in native code. |
| **Error handling** | `LibraryController`, list/detail screens | Missing files are detected on every refresh and shown as a marked row, with an action to drop the stale record; database errors surface as retryable states. |

---

## 7. Dependencies

| Package | Why |
|---|---|
| `provider` | Two `ChangeNotifier` controllers (library, navigation) — same approach as LORE. |
| `sqflite` | SQLite for metadata. |
| `path` | Path joining and extension handling. |
| `camera` | Live preview and still capture. |
| `pdf` | PDF container generation (pure Dart). |
| `intl` | Date and relative-date formatting. |
| `uuid` | Document ids. |

No `permission_handler`, no `pdfrx`, no image package: camera permission, PDF
rendering and bitmap operations are implemented against Android APIs directly, which
keeps the APK small and the OS behaviour visible.

---

## 8. Project layout

```
lib/
  app.dart                     providers + MaterialApp
  main.dart                    entry point, portrait lock, system UI style
  core/                        theme (Archival Precision), categories, formatting, app info
  models/document.dart         document row + map conversion
  data/
    database/trove_database.dart   schema, DAO, SQL search
    storage/                       paths, file store
    pdf/pdf_generator.dart         isolate-backed PDF builder
    platform/                      MethodChannel bridges: storage paths, intents,
                                   camera permission, bitmaps, PDF rendering
  state/                       LibraryController, TroveNavigation
  screens/                     app_shell, home, documents, detail, pdf viewer,
                               settings, scan/{capture, corner edit, session}
  widgets/                     app header, search field & state widgets, cards,
                               category chips, dialogs
android/app/src/main/kotlin/com/trove/trove/MainActivity.kt
```

---

## 9. Known limitations

- **No OCR / text search inside PDFs.** Search covers metadata only, as agreed in
  the brief; the PDF bytes are not indexed.
- **Bilinear crop, not full 3D correction.** `Matrix.setPolyToPoly` handles a planar
  perspective warp; it does not model lens distortion or page curl.
- **Emulator camera** produces a synthetic scene, so scan quality on the emulator is
  not representative of a real device.
- **No import of multi-file batches** — imports are one document at a time.
- **No export/backup** beyond Share; clearing local data is irreversible.
- **Debug APK is large** (all ABIs + debug runtime); use `--target-platform` for a
  smaller build.
