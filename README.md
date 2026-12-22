# FORGE

[下載最新版 Android APK](https://github.com/HogRider-999/FORGE/releases/latest/download/FORGE.apk) · [歷史版本](https://github.com/HogRider-999/FORGE/releases)

請先匯出備份，再開啟 FORGE.apk 更新。若 Android 提示簽章不符，請保留原 App，避免遺失本機資料。

從 Android 0.5.2 起，FORGE 啟動進入首頁時會向 GitHub 查詢公開版本，不傳送健身資料。在同一次執行中，回到前景時若停在首頁且距上次檢查已滿 6 小時，會再次檢查。也可以點選「設定 → 檢查更新」。選擇「下載 APK」後，從通知或下載資料夾開啟檔案，依 Android 指示確認安裝。Android 9 以下改由瀏覽器下載。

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
