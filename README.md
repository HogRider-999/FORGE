# FORGE

[下載最新版 Android APK](https://github.com/HogRider-999/FORGE/releases/latest/download/FORGE.apk) · [歷史版本](https://github.com/HogRider-999/FORGE/releases)

請先匯出備份，再開啟 FORGE.apk 更新。若 Android 提示簽章不符，請保留原 App，避免遺失本機資料。

## Android training build

FORGE stores workouts on the device. Home shows today’s scheduled training, a start or resume action, the latest finished workout, and this week’s completed workouts, sets and minutes. The initial theme is dark. Appearance offers light and system modes as well. Open **Home → Exercises** to add common movements or create one. Use **Training** to start or resume a workout. For a scheduled session open **Home → Programs**, select a program and start its workout. **Progress** shows completed sessions and the training calendar. Tap a session to review its sets, correct a note or delete it. Historical changes save a verified safety copy before writing.

**Home → Data and privacy** exports and imports a ZIP using the Android file picker. Keep exported copies outside the app. Both the database and ZIP are unencrypted. Restore previews record counts and asks for confirmation before replacing existing data. The Android emulator clean-install procedure and remaining platform limits are in [progress](docs/PROGRESS.md). See [backup format](docs/BACKUP.md).

With Flutter 3.50.1 on PATH, run the following commands.

```sh
flutter pub get
flutter analyze
flutter test
flutter test integration_test -d <android-device-id>
flutter build apk --release --no-tree-shake-icons
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

The release configuration currently uses the debug signing key. This build retains the complete bundled icon font. Store distribution requires a separate signing identity.

## Specification index
- `AGENTS.md` — autonomous agent instructions and engineering constraints.
- `START_CODEX.md` — initial prompt.
- `docs/PRD.md` — complete agreed feature scope.
- `docs/ROADMAP.md` — milestones, priorities and acceptance gates.
- `docs/ARCHITECTURE.md` — technical direction, provisional stack.
- `docs/DATABASE.md` — conceptual schema, migrations, backup semantics.
- `docs/DESIGN_SYSTEM.md` — UI, themes, layout and accessibility.
- `docs/TESTING.md` — test matrix and release checks.
- `docs/DECISIONS.md` — decisions and outstanding technical choices.
- `docs/PROGRESS.md` and `CHANGELOG.md` — development records.

Reference only: https://github.com/HogRider-999/LIFT. No code reuse or continuation.
