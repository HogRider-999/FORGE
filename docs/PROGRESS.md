# Progress

## Rest timer reset checkpoint
- Newly started timers persist their original duration and can reset to that
  duration after pause or adjustment. Existing timers without a recorded target
  keep working and omit the reset action. Scoped analyzer, 51 host tests, Android
  emulator workout integration and a debug-signed release APK build passed.
  Android visual and direct reset interaction remain unverified. Exercise tests
  now scroll to their real entry point after Home grew a calendar.

## V3 Home checkpoint
- Added a localized Overview heading, weekly calendar based on completed local
  sessions, and an honest recent-workouts empty state. Scoped analyzer and six
  dashboard tests passed. Debug APK installed and cold-launched on Android
  emulator; capture compared to the V3 empty Home reference. The reference still
  differs in card proportions, controls and customization. A debug-signed release
  APK built successfully. Populated-state visual review remains open.

## V3 training empty state checkpoint
- Updated the training workspace's empty-program card, library rows and quick
  start. Actual data provides the exercise count. Two training workspace widget
  tests, scoped analyzer and debug-signed release build passed. An emulator image
  was compared with the empty-training reference before the final row styling;
  recapture, populated-state comparison and remaining V3 screens are pending.

## Workout exercise picker checkpoint
- Added name and equipment filtering to the active workout exercise picker.
  Analyzer, five targeted workout widget tests, Android emulator workout flow,
  and debug-signed release APK build passed. Filtering itself is widget-tested;
  physical-device and narrow-screen visual verification remain open.

## Exercise search checkpoint
- Exercise list filters existing names and equipment case-insensitively and shows
  an empty result message. Analyzer, two exercise widget tests and Android release
  build passed. Android device verification and muscle/favorite filters remain.

## Android set steppers checkpoint
- Set editing provides accessible +/- controls using 0.5 for decimal measurements
  and 1 for integer measurements. Existing numeric validation remains in place.
  Analyzer, four workout widget tests and release build passed. Android visual
  testing at narrow widths and direct table entry remain pending.

## Android set entry checkpoint
- New sets prefill the preceding set in the same session exercise, retaining
  editable values and defaulting completion to false. Analyzer, 49 host tests,
  and the debug-signed release build passed. Android interaction for the new
  prefill remains to be verified. Direct table entry and steppers remain pending.

## Android rest timer checkpoint
- Added expandable controls for pause, resume, ±15/30 seconds, and signed overtime.
  Paused remaining time is stored in the existing preference and legacy deadline
  records remain readable. Analyzer, 48 host tests, Android workout integration,
  and debug-signed Android release build passed. Timer reset, automatic start,
  notification and a fixed bottom presentation remain pending.

## Android training workspace checkpoint
- Training now presents a persisted program selector, today's scheduled workout
  or rest, an exercise preview and template starts. Empty and active workouts open
  a separate screen. Program and exercise management are reachable here.
- Host suite passed 47 tests before the new targeted widget test, which also
  passed. Analyzer passed. Android emulator workout integration passed with
  restart, mode switching and restore. Release APK built successfully, with debug
  signing. Skip/change-day, full cycle editing, dashboard customization and
  remaining redesign acceptance items are still open. Home still retains its
  previous shortcut links pending dashboard work. Windows remains deferred.

## 2026-12-05 Android safe-area checkpoint
- Shell content now respects top and lateral system insets. The floating
  navigation reserves space and has a reduced-motion-aware animated indicator.
  Added a regression test using a 360dp viewport and simulated cutout and gesture
  insets. `flutter analyze lib test integration_test` passed, all 47 host tests
  passed, and `flutter build apk --release --no-tree-shake-icons` succeeded.
- No Android device or emulator was connected for this checkpoint. Physical
  inset, keyboard and visual verification remain open. See REDESIGN_CHECKLIST.md
  for outstanding work. Windows remains deferred until the Android work is done.

## Android navigation checkpoint
- Added a floating icon-only navigation capsule with Home, Training, Progress
  and More, removed the fixed wordmark, and retained the adaptive navigation rail.
  More opens the implemented appearance and backup pages. Training workspace and
  dedicated workout routing are still pending, as is preserving tab state.
- `flutter analyze lib test integration_test` passed and 46 host tests passed.
  Android emulator workout integration passed after correcting stale history
  caused by an initial IndexedStack implementation. Release APK built with
  `flutter build apk --release --no-tree-shake-icons`; it is debug-signed.
  Windows is deferred as requested. Continue with the training workspace and
  preserve refreshed data while implementing tab-state retention.

## 2026-12-03 redesign audit and theme checkpoint (in progress)

- The redesign reference package is present as an untracked user directory. Its
  acceptance criteria require a four-item floating navigation, a customizable
  dashboard, a dedicated active workout, richer exercise data and timer controls.
  These remain outstanding. The existing schema is version 4 and existing workout
  and backup flows remain in place. No migration was performed.
- The read-only LIFT public README at revision
  `87436eb1c72603d7e8e222a5af3939785767e9ce` describes training records, tabs
  and dark mode. FORGE already has these capabilities as well as local programs
  and validated backup. This comparison is limited to the README; interaction
  and feature audit remains open. R17 labels remain unknown and unresolved.
- Applied initial Soft Minimal colors and corner radii in the shared theme.
  Baseline and post-change `flutter test --no-pub` each passed 46 tests.
  `flutter analyze lib test integration_test` passed. Full `flutter analyze`
  reports six lint infos in the illustrative, untracked reference snippets.
  Android release build passed with `flutter build apk --release
  --no-tree-shake-icons` after a no-pub attempt failed on a stale generated
  integration-test plugin registrant. The APK is debug-signed and was not
  installed or visually inspected in this checkpoint. Windows release build
  failed because Visual Studio is unavailable.
- Next: finish auditing the visual references and LIFT workflows, implement the
  responsive shell and training hierarchy, then complete the redesign acceptance
  checklist. Do not mark the redesign complete or tag it before verification.

## 2026-12-03 — Android Training MVP 0.2.0

- Continued from 693d746. Home now starts ad hoc or scheduled workouts, resumes the one persisted draft, opens the latest completed workout and shows local Monday–Sunday workout counts, completed sets and elapsed minutes. Explicit rest days have no start action. Dashboard and history use the same totals.
- Applied the requested dark palette, type hierarchy, compact square-rounded controls, neutral surfaces and adaptive navigation. Existing theme choices remain supported. Workout table columns follow the exercise measurement type. Large-text layout, compact and expanded navigation, scheduled starts, historical edits, backup validation and week boundaries have regression coverage.
- Format check passed on 38 files, analyzer reported no issues, and all 46 Windows-host Flutter tests passed. The final Android API 37 integration run passed 49 tests (the same 46 regression cases plus three device flows). The narrow Traditional Chinese large-text test scrolls to the appearance action before tapping it.
- Built release-mode universal and per-ABI APKs with Flutter 3.50.1 using `flutter build apk --release --no-pub --no-tree-shake-icons` and the same command with `--split-per-abi`. The initial default release attempt encountered Windows Application Control errors for the snapshot and font-subset tools. Retaining the bundled font and retrying succeeded. `apksigner verify --print-certs` confirmed the local Android Debug signer. No publication or production signing.
- Offline manual acceptance on a disposable API 37 emulator: installed ARM64 APK, added common exercises, started training from Home, logged squat 60 kg × 8, force-stopped, reopened and resumed the same set. Finished the workout and exported through Android Downloads. After uninstall and clean install, imported via the picker, checked the count preview and opened the restored workout from Home. Changed repetitions to 9, confirmed the safety-backed edit and verified persistence across update and cold start. The test archive contained eight exercises, one session and one set.
- Outputs under `build/app/outputs/flutter-apk/`: `app-arm64-v8a-release.apk` SHA-256 `32e965faa7b65977872d861a185bec9a20a68034151934bb71967be10391d05b`; `app-release.apk` SHA-256 `37fd9b5b16107f522cc7d14d2c5523adceee518e9bb982dbba529a0ea3bf7767`. Dashboard capture: `build/verification/android-dashboard.png`.
- Windows-host Flutter unit/widget tests run independently from a Windows release build. `flutter build windows --release --no-pub` stopped before compiling because Visual Studio was unavailable. The user selected Android delivery first. Windows release validation requires a C++ desktop workload and a subsequent build/launch. Physical Android devices remain unverified. Background notifications, advanced training and secondary modules remain outside this package.

## 2026-12-02 Android offline training verification

- Home shows active training and today's scheduled templates or rest days. Progress shows local Monday–Sunday session counts and recorded elapsed minutes, a date filter, and finished workouts. All three logging views show comparable prior performance. Finished sets and notes can be corrected; deleting a finished session requires confirmation. Each change writes and verifies a private safety archive first.
- `dart format --output=none --set-exit-if-changed lib test integration_test` and `flutter analyze --no-pub` passed. `flutter test --no-pub integration_test -d emulator-5554 --reporter expanded` passed all 47 tests, including all 44 existing/new regression cases running directly on Android and the three database, program and workout integration flows. The program integration test now scrolls to its lazily built template row on a compact screen.
- A separate API 37 emulator with Wi-Fi and cellular data off exported eight exercises and a completed squat (60 kg × 8) through Android's Downloads picker. Removed the app only on this disposable emulator, installed the app again, verified the empty library, restored the ZIP after the count preview, force-stopped and cold-launched, and read the completed set in Progress. Corrected it to 9 reps, selected the workout day in the calendar, cancelled deletion, then confirmed deletion and verified the empty history.
- `flutter build apk --debug --no-pub` and `flutter build apk --debug --split-per-abi --no-pub` passed. Universal debug APK installed and cold-started on emulator-5554. ARM64 phone package: `build/app/outputs/flutter-apk/app-arm64-v8a-debug.apk`, SHA-256 `cd83de9bc293782c01edf7a76e2b0ec469c73e82b3bae744dcada8c9679c3ed2`. The English weekly-count label was reworded after the 47-test run. Analyzer, debug APK builds and cold launch were repeated after this wording change. No physical phone was connected.
- Windows Application Control blocked the SDK's `flutter_tester.exe` and release `gen_snapshot.exe`. Retried the host test and ARM64-only release build with the same result. No host policy was changed. Recheck `flutter test --no-pub` and `flutter build apk --release --no-pub` on a host authorized to run those tools, then install and verify that artifact. No release tag.
- Remaining product scope includes background timer notifications, additional program scheduling controls and the secondary roadmap modules. Rest deadlines persist locally and are visible after return to the app. The release gate and physical-device verification remain open.

### Common exercise library checkpoint
- Added eight independently authored common movements through an explicit
  library action. Stable IDs and insert-only initialization preserve user edits
  and archived entries. Names are selected in English or Traditional Chinese
  when added; they do not automatically change when the locale changes.
- `flutter analyze` passed and the full suite passed (42 tests) before the new
  widget test; `flutter test test/exercise_page_test.dart` passed (2 tests)
  after it was added. Android release APK built and installed on the emulator;
  the activity launch returned `Status: ok`. Physical-device testing remains
  outstanding. The APK uses debug signing.
- History editing/deletion, calendar, automatic localized exercise labels and
  other v0.2 acceptance gaps remain. No milestone is marked complete.

### 2026-12-02 Android training checkpoint (v0.2 still in progress)
- Added an ad hoc workout screen with persisted drafts, sets and notes; table,
  focus and mixed views share the same data. Added exercise/set reordering and
  confirmed removal, deadline-based rest timers, previous comparable sets,
  finish/discard confirmation, and read-only history.
- Added programs, templates, weekly/rotating/flexible schedules, manual cycle
  advancement and scheduled template starts. Starting a template snapshots its
  program, template and exercises and creates target sets transactionally.
  Schema v4 and backup import of schema v3 are covered by automated tests.
- `flutter analyze` and `flutter test` passed (41 tests). On the API 37 Android
  emulator, `integration_test/program_flow_test.dart` and
  `integration_test/workout_flow_test.dart` passed, and the release APK was
  built, installed and cold-started. It is debug-signed; no physical-device
  testing has been performed.
- The v0.2 gate is not complete: built-in exercise data, history editing and
  deletion, a calendar, complete template/program editing and schedule changes,
  richer accessibility and full clean-install restore verification remain.
  Notifications for rest timers are not implemented. No milestone tag was made.
  Next complete these gaps, rerun the full offline acceptance workflow and only
  then mark the Android training MVP complete.

### Portable backup checkpoint (partial MVP)
- Added schema-3 ZIP export, size and entry checks, JSON type and reference
  validation, SHA-256 verification, preview and explicit replace confirmation.
  Restore creates and verifies a private safety copy, detects changes after the
  snapshot, and performs the replacement transactionally. The latest valid safety
  copy can be exported. See BACKUP.md for format, limits and security caveats.
- `flutter analyze` and `flutter test` passed (29 tests). Tests cover corrupt
  checksums, traversal, symlinks, size limits, duplicate IDs, invalid references,
  confirmation, concurrent changes, rollback and safety-copy recovery. Android
  API 37 emulator integration test passed for populated database export/restore.
  A release APK was built and launched; an empty backup was exported and restored
  using the Android system picker, and the safety-copy export picker was opened.
  A physical device and a full clean-install picker round trip are not verified.
- Archive 4.7.1, crypto 3.0.8 and file_picker 13.4.1 were added. The APK remains
  debug-signed. Backups are unencrypted and only current-schema replace is
  supported; merge, selective export, media and future-schema migration are not.
- The actual workout UI, templates, schedules, logging modes, timer, history and
  MVP gate remain incomplete. Next implement the shared session controller and
  UI, test recovery and finish/history, and complete all v0.2 acceptance tests.

### Training data checkpoint (partial; no workout UI or usable release)
- Added schema v3 and typed repositories for one persisted active draft, workout
  exercise snapshots, ordered sets and finished history. Draft notes and set
  edits are saved immediately. Existing exercise names, measurement modes and
  equipment are copied into each session so later library edits do not alter it.
- Tested v2 migration while retaining settings and exercises; draft reopen,
  archived/edited source exercise snapshots, set values, same-day sessions,
  invalid input, single-active-draft constraint and finish-time boundaries.
- `dart format --output=none --set-exit-if-changed lib test integration_test`,
  `flutter analyze` and `flutter test` passed (19 tests). Android API 37 emulator
  integration test passed with an actual draft/set reopen; release APK built and
  installed and cold-started on that emulator. Physical device remains untested.
- No training interface has been exposed; programs, sessions UI, modes, timers,
  history editing, export and restore are still missing. No milestone has been
  completed or tagged. The APK is debug-signed and is not a finished product.
  Next implement safe portable backup/restore alongside the session UI, then
  complete the v0.2 workflow and test all acceptance criteria before release.

### Training MVP: exercise library checkpoint (partial, not a release)
- Added custom exercise creation, editing and confirmed archiving, with five
  measurement modes, equipment text, UUID v4 IDs and English/Traditional Chinese
  strings. Archived records remain in SQLite but are hidden from the active list.
  Built-in exercises, unarchiving, muscle classification, favorites and equipment
  filtering are not implemented.
- Schema v2 migrates the v1 preferences database transactionally and retains
  preferences. Unit tests check v1 migration, reopening, archiving, invalid input,
  and rollback when v2 table creation fails. Widget tests cover create/edit/archive.
- `dart format`, `flutter analyze`, and `flutter test` passed (15 tests).
  `flutter test integration_test/database_test.dart -d emulator-5554` passed.
  `flutter build apk --release` passed; the debug-signed APK was installed and
  cold-launched on the API 37 emulator. No physical-device testing was done.
  `uuid` 4.6.0 was added for IDs; its packaged license is MIT.
- Outstanding MVP work includes programs/templates and scheduling, sessions,
  sets, all three modes, previous performance, timer, history, calendar and
  full portable backup/validated restore. Do not treat this build as a finished
  workout app or use it for irreplaceable records. Next implement and test the
  remaining v0.2 acceptance gate, including restore before any usable release.

### Foundation review checkpoint
- Centralized the currently shipped English and Traditional Chinese strings;
  newer database versions now show update guidance and are never migrated.
- `dart format lib test integration_test`, `flutter analyze`, and `flutter test`
  passed (11 tests), including rollback of failed initialization, reopen,
  newer-schema refusal, theme contrast, theme persistence, and compact and
  expanded layouts. The compact test uses 2x text scale.
- Android API 37 emulator: `flutter test integration_test/database_test.dart
  -d emulator-5554` passed; `flutter build apk --release`, installation and cold
  launch succeeded. This is an emulator result, not a physical-device test. The
  release build uses debug signing. Windows and CI runs are unverified.
- Direct dependencies checked locally: sqlite3 is MIT; Flutter packages
  path, path_provider, material_ui and cupertino_ui carry BSD-style licenses.
  This is not a complete transitive license or security audit.
- Implemented an adaptive navigation shell; compact and expanded routing are
  widget-tested, while only the implemented appearance destination is exposed.
  The latest release APK was installed and launched on the emulator. Package
  metadata was checked for license files, but this is not a full security audit.
- Added a tested empty-state component; real data routes must use appropriate
  translated messages and actions. Remaining acceptance work: additional
  localization review, physical-device accessibility and full dependency audit.
  Training features and backup remain absent. Windows remains unverified.

## Milestone record template
- Version and status (not started / in progress / verified / blocked)
- Changes and actual artifacts/paths
- Commands run, exit status, tests passed/failed/not run
- Platform verification and blockers
- Known issues, limitations and next exact command/task
- Commit / tag (if actually created)

## 2026-12-01 environment and initialization (v0.1 in progress)
- Original C:\Users\FORGE_Codex_Spec is readable but Windows ACL denies writes to egolifter\juda8. Copied specification into C:\Users\juda8\FORGE and initialized a new local Git repository there; original unchanged.
- Flutter doctor -v: Flutter stable 3.50.1, Dart 3.14.0, Android SDK 36.0.0 and bundled Android Studio JDK available; Android licenses accepted. Flutter/Dart are not on PATH. Visual Studio C++ workload missing, so Windows builds blocked. Android device/build not yet tested. Web not in scope.
- `flutter --suppress-analytics create --no-overwrite --empty --platforms=android,windows --project-name forge .` completed successfully using C:\Users\juda8\flutter_windows_3.50.1-stable\flutter\bin\flutter.bat. This is only a generated empty scaffold, not a functional application. No milestone has passed; no tests or builds run; no commit or tag.
- Next: verify package compatibility/licenses, implement v0.1 localization, theme, responsive shell, typed database and migrations, tests and CI; run format, analyze, tests and Android build. Install Visual Studio Desktop development with C++ to verify Windows. Then complete v0.2 and its backup/restore gate before secondary modules. LIFT was not inspected or reused.

## 2026-12-01 Android-first foundation checkpoint (in progress; not a milestone release)
- Added a versioned SQLite data store with transactional initial schema, persistent theme preference, explicit refusal of newer schema, light/dark/system themes, English/Traditional Chinese labels, startup/save error handling, and Android CI configuration. The UI currently exposes only appearance settings; no training features, backup, or MVP workflow exist yet.
- Flutter 3.50.1/Dart 3.14; SQLite via sqlite3 3.9.2, path_provider 2.1.6, material_ui 1.12.0 and cupertino_ui 1.1.7. Riverpod/Drift were not selected at this initial stage: the small typed SQLite adapter avoids code generation while preserving versioning; revisit as the data model grows. Package/platform/license/security audit remains outstanding.
- `dart format --output=none --set-exit-if-changed lib test`: passed. `flutter analyze`: passed. `flutter test`: 3 passed (database reopen, future schema rejection, theme selection). Android emulator API 37 booted; Android release build and app launch still pending at time of this entry. Windows build blocked by missing Visual Studio C++ workload. No verified milestone/tag.
- Next: complete Android build and launch, test actual storage reopen on Android; complete responsive navigation, localization infrastructure, initial migration and widget coverage and dependency audit before declaring v0.1. Then implement every v0.2 training acceptance criterion, including backup/restore; do not expose unimplemented routes.

### Android verification update
- `flutter build apk --release`: failed first because automatic NDK installation failed. Installed NDK 28.2.13676358 with Android CLI; the subsequent release build reached AOT compilation but Windows application control blocked Flutter's `gen_snapshot.exe`. Release APK was not produced.
- `flutter test --no-pub integration_test/database_test.dart -d emulator-5554`: passed on Android API 37 emulator, verifying SQLite write/close/reopen in app-private storage. The initial invocation without `--no-pub` stopped because Windows Developer Mode/symlink support was unavailable; dependencies had resolved.
- `flutter build apk --debug --no-pub`: passed; installed on emulator and launched with adb; process observed. This debug scaffold is not a training MVP or release artifact. Android backup is disabled until explicit backup/restore exists.
- `flutter test --no-pub`: 4 passed; `flutter analyze --no-pub`: passed; `dart format --output=none --set-exit-if-changed lib test integration_test`: passed. Integration test and app launch do not constitute full milestone acceptance. CI has not run remotely. Windows build and physical Android devices unverified.
- To resume: enable Windows Developer Mode (symlinks) and allow Flutter SDK gen_snapshot under the applicable Windows application control policy, then run `flutter pub get`, `flutter build apk --release`, and rerun Android tests. Flutter executable is at C:\Users\juda8\flutter_windows_3.50.1-stable\flutter\bin\flutter.bat. Continue Foundation acceptance review and license/security audit, then implement v0.2 in roadmap order. Do not tag until verified.

### Android release build recheck
- Windows Developer Mode registry setting is enabled. `flutter --suppress-analytics build apk --release` passed on recheck; the earlier Windows application-control error did not recur.
- Installed `build/app/outputs/flutter-apk/app-release.apk` on the API 37 Android emulator and performed a cold launch with `adb shell am start -W`; Android reported `Status: ok` and the app process was present. Physical device testing remains outstanding. The generated release build uses Flutter's default debug signing and is not a production-signed release.
- The APK contains only the initial Foundation appearance screen, not training workflows or backup. v0.1 remains in progress; v0.2 not started. Next: complete Foundation acceptance and documentation, then implement the Training MVP in roadmap order.
