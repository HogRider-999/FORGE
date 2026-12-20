# Progress

## Today and launcher icons (2026-12-20)

- Compared the supplied dashboard with the working tree. Today retains training, nutrition, sleep and weight. The gear opens Settings directly in English and Traditional Chinese. Progress still has its own Overview. No database changes.
- `dart format --output=none --set-exit-if-changed lib/features/training/presentation/training_dashboard.dart test/today_settings_test.dart` and `dart analyze lib/features/training/presentation/training_dashboard.dart test/today_settings_test.dart` passed.
- `flutter test --no-pub test/today_settings_test.dart test/forge_today_test.dart test/forge_account_test.dart -r expanded` passed 17/17 including navigation at 320 logical pixels and preservation of existing layout preferences.
- `flutter analyze --no-pub` failed with 38 errors in the legacy preset and responsive tests. `flutter test -r expanded` initially passed 44 tests with 3 failures. Two suites cannot compile due to the missing preset page and outdated backup interface. The sleep test expects the former sleep-owl key. These tests were left intact. Logs are under `build/forge-today-{analyze,test}.log`.
- `flutter build apk --release` passed (109.8 MB, debug signing) in the existing working tree, including the previous ML Kit fix and local dependency changes. Output `build/app/outputs/flutter-apk/app-release.apk`, SHA-256 `9785D60C7AA43044E517AE456EFCA12CD8B17CCCF45C8B80B7AF79FAC6FACE01`. `adb -s emulator-5582 install -r build/app/outputs/flutter-apk/app-release.apk` and `adb -s emulator-5582 shell am start -W -n com.example.forge/.MainActivity` passed in a read-only Android emulator. The activity stayed in the foreground. Physical devices untested.
- Checked packaged Android launcher references with `aapt dump badging`. Decoded PNG dimensions and all ten Windows ICO frames (16–256 px) with Windows imaging APIs. Windows and web apps were not built or run.
