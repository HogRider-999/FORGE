# Progress

## Web and GitHub Pages work in progress

- Added a Pages workflow for master and a /FORGE/ base path. It will publish when pushed to master.
- Fixed native SQLite import and restored native account reset path behavior.
- `flutter build web --release --base-href /FORGE/` passed and includes sqlite3.wasm.
- `flutter run -d chrome` compiled and connected to Chrome. Browser persistence, reset, backup/restore and full user flows have not been validated.
- `flutter analyze --no-pub` fails on existing tests referencing the absent preset program page. The existing Android workflow also fails its formatting gate (42 files on GitHub run 50642530624).
- 20 targeted tests passed. Account reset test passed after correcting the path setup.
- Do not publish until browser data persistence, safety backups and the requested flows have been verified. Resume with a fixed-origin browser test and `flutter test`, then rerun the Android build.

## Today and launcher icons (2026-12-20)

- Compared the supplied dashboard with the working tree. Today retains training, nutrition, sleep and weight. The gear opens Settings directly in English and Traditional Chinese. Progress still has its own Overview. No database changes.
- `dart format --output=none --set-exit-if-changed lib/features/training/presentation/training_dashboard.dart test/today_settings_test.dart` and `dart analyze lib/features/training/presentation/training_dashboard.dart test/today_settings_test.dart` passed.
- `flutter test --no-pub test/today_settings_test.dart test/forge_today_test.dart test/forge_account_test.dart -r expanded` passed 17/17 including navigation at 320 logical pixels and preservation of existing layout preferences.
- `flutter analyze --no-pub` failed with 38 errors in the legacy preset and responsive tests. `flutter test -r expanded` initially passed 44 tests with 3 failures. Two suites cannot compile due to the missing preset page and outdated backup interface. The sleep test expects the former sleep-owl key. These tests were left intact. Logs are under `build/forge-today-{analyze,test}.log`.
- `flutter build apk --release` passed (109.8 MB, debug signing) in the existing working tree, including the previous ML Kit fix and local dependency changes. Output `build/app/outputs/flutter-apk/app-release.apk`, SHA-256 `9785D60C7AA43044E517AE456EFCA12CD8B17CCCF45C8B80B7AF79FAC6FACE01`. `adb -s emulator-5582 install -r build/app/outputs/flutter-apk/app-release.apk` and `adb -s emulator-5582 shell am start -W -n com.example.forge/.MainActivity` passed in a read-only Android emulator. The activity stayed in the foreground. Physical devices untested.
- Checked packaged Android launcher references with `aapt dump badging`. Decoded PNG dimensions and all ten Windows ICO frames (16–256 px) with Windows imaging APIs. Windows and web apps were not built or run.

## Android release build repair

- `flutter build apk --release`: initially failed at `:app:minifyReleaseWithR8` because the ML Kit plugin referenced optional text recognition scripts absent from the app.
- Added the bundled Chinese recognition model used by the label scanner and R8 rules for the unused Devanagari, Japanese and Korean scripts. Adding support for those scripts requires their corresponding model dependencies.
- `flutter build apk --release`: passed; output `build/app/outputs/flutter-apk/app-release.apk` (110.1 MB).
- APK installation and OCR behavior on a physical Android device were not tested. Release currently uses the debug signing configuration.
- The requested `docs/PRD.md`, `ROADMAP.md`, `ARCHITECTURE.md`, `DATABASE.md`, `DESIGN_SYSTEM.md`, and `TESTING.md` were absent from the working tree.
