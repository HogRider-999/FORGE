# Resume from v0.5.0+5 (Schema 5)

User is at v0.4.0 with 375-exercise Night Ring patch; v0.5.0 is a cumulative overlay. Preserve approved Mobile UX V4 and existing data, no new UI questionnaire. User wants 90/100 practical quality; do not claim it without runtime validation.

## First task: actual local build and QA
- Backup existing data; merge v0.5.0 source. Run dart format lib test, flutter pub get, flutter analyze, flutter test, flutter build apk --debug. Investigate all diagnostics and fix regression. Do not uninstall old app.
- Validate sleep: a pre-update interval starting 12/10 23:43 and ending 12/11 07:57 appears on 12/10 without changing duration; other 12/11 metrics intact. Confirm new intervals capture bedtime date and survive app restart. Test conflicts, multi-day, date selection, midnight, reduced motion.
- Confirm catalog update 375→583 preserves stable IDs, custom names, archive and favorite flags; bilingual query Archer Pull works for Chinese library.
- Confirm Connect exports only selected sections, imports correct exercise IDs and macros, previews all changes, rejects invalid and duplicate plans. Check new weekly plan is selectable, not automatically active, and old workouts unchanged. Test optional local MCP in user's desktop client. No remote plugin or cloud access yet.
- Compare actual mobile screenshots to approved V4; check 320/390 dp, keyboard, empty/full, dark/light, accessibility; validate training workflow, data backup and restore.

## Completed in this milestone (2026-12-11)
- Applied `FORGE_Sleep_Insight_3D_UI_Patch` cleanly (`lib/features/wellness/presentation/sleep_log_card.dart`, `sleep_insight_section.dart`, `sleep_session_editor.dart`, `sleep_owl_images.dart`, `metrics_page.dart`, `wellness_repository.dart`, `assets/images/`), preserving Schema 5, 583-exercise catalog, and preset programs (`assets/presets/forge_preset_catalog.json`).
- Completed full-app responsive layout fixes (`ForgePanel`, `ForgeSection`, `AppShell`, `NutritionCard`, `ProgressPage`, `TrainingDashboard`, `WorkoutPage`, `WorkoutSetTable`, `WorkoutHistoryPage`, `ProgramPage`, `PresetProgramsPage`, `ExercisePage`, `ConnectPage`, `main.dart`) and visual Sleep Insight polish (`IntrinsicHeight` dashboard rows and flush session row duration).
- Verified `flutter analyze lib test` (0 errors; 18 infos/warnings), `flutter test -r expanded` (52/52 passed across `connect_test.dart`, `forge_sleep_insight_test.dart`, `forge_v5_test.dart`, `preset_programs_test.dart`, and `responsive_layout_audit_test.dart`), `flutter build apk --debug` (`build/app/outputs/flutter-apk/app-debug.apk`), and `emulator-5556` visual screenshots (`references/FORGE_Sleep_Insight_3D.html` comparison, shared `Weight` Recovery ↔ Physique sync, and `320dp` + `1.6x` scaled text checks).

## Remaining verification & later priorities
- Run `flutter build windows` once Visual Studio Desktop C++ workload is installed.
- Keep existing `integration_test/` legacy files updated if running full integration tests (pre-existing `database_test.dart`, `program_flow_test.dart`, `workout_flow_test.dart` had legacy signature mismatches unrelated to presets).
Complete structured advanced set segments, timer background notifications and real rest history, barcode and nutrition-label OCR, food database, meal templates, expanded analytics/physique/recovery, then security and sync/remote MCP. Document verified results and new blockers; use this file to resume after context changes.
