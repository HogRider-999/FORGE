# FORGE v0.5.0+5 — Sleep Insight 3D UI Patch & Full-App Responsive Audit (Schema 5 unchanged)

## Sleep Insight 3D UI Patch & responsive layout verification (2026-12-11)
- Applied `patches/FORGE_Sleep_Insight_v05.patch` cleanly with zero merge conflicts, copied `references/FORGE_Sleep_Insight_3D.html` and `docs/forge_handoff/SLEEP_INSIGHT_3D.md`, and updated `test/forge_sleep_insight_test.dart` to import `package:material_ui/material_ui.dart` for Flutter 3.50.1 (`material_ui-1.13.0`) compatibility.
- Fixed Sleep Insight visual details after emulator inspection (`lib/features/wellness/presentation/sleep_insight_section.dart`): equal-height 2×2 `Dashboard` rows via `IntrinsicHeight` and flush right-aligned trailing duration/chevron in `sessionRow`.
- Completed app-wide responsive audit and fixes across `320`, `360`, `390`, and `430` logical px (including `1.6x` text scale, `640x360` landscape at `1.3x`, and keyboard insets):
  - `lib/core/forge_components.dart` (`ForgePanel` converted to `Material` fixing `ListTile` ancestry assertions; responsive `ForgeSection` stacking).
  - `lib/app/app_shell.dart` (`FittedBox` single-line capsule nav labels preventing mid-word wrapping at `320dp` + `1.6x`, adaptive capsule height/margins, conditional `SafeArea`).
  - `lib/features/wellness/presentation/nutrition_page.dart`, `lib/features/training/presentation/progress_page.dart`, `lib/features/training/presentation/training_dashboard.dart`, `lib/features/training/presentation/training_workspace.dart`, `lib/features/training/presentation/workout_page.dart`, `lib/features/training/presentation/workout_history_page.dart`, `lib/features/training/presentation/program_page.dart`, `lib/features/training/presentation/preset_programs_page.dart`, `lib/features/training/presentation/exercise_page.dart`, `lib/features/connect/presentation/connect_page.dart`, and `lib/main.dart` (`Wrap`/`FittedBox` headers, 1-column fallback below narrow/enlarged thresholds, keyboard-constrained `_RecentFoodDialog`, `SafeArea(top: false)` bodies, `isExpanded: true` dropdowns, and expanded `Sets` column widths).
- Added `test/responsive_layout_audit_test.dart` verifying 3D awake/asleep owl switching, breathing `ScaleTransition` when active & animations enabled, reduced-motion handling, shared `Weight` sync between Recovery and Physique, sleep session editor & `See all` dialog, persistent active sleep timer across DB reopen, and zero-exception sweeps at `320`, `360`, `390`, `430` px (`1.0x`/`1.6x`) and `640x360` landscape (`1.3x` + keyboard inset).
- Verified with `flutter analyze lib test` (0 errors; 18 pre-existing/non-error infos and warnings), `flutter test -r expanded` (52/52 passed), `flutter build apk --debug` (`build/app/outputs/flutter-apk/app-debug.apk`), and live Android emulator screenshots (`emulator-5556`) compared against `references/FORGE_Sleep_Insight_3D.html` (awake/asleep 3D owl + timer, 7-day strip & chart w/ 8h dashed goal line, shared `Weight` `72.5 kg` sync to Physique, `583 exercises`, Presets, and `320dp` + `1.6x` visual verification).
- Platform note: Windows native desktop build (`flutter build windows`) remains blocked in this environment because Visual Studio C++ desktop toolchain is not installed (`flutter doctor`).

---

## Preset library integration (2026-12-11)
- Fixed two merge/syntax corruptions in `lib/infrastructure/forge_database.dart` (missing `{` on `class ForgeDatabase` and malformed `COMMIT/ROLLBACK` block in `version == 0` initialization) to restore a clean baseline.
- Bundled `assets/presets/forge_preset_catalog.json` (`forge.preset_catalog.v1`, 5 programs, 10 day groups, 30 A/B/C variants, `network_required: false`) and declared it in `pubspec.yaml`.
- Added `lib/features/training/data/preset_program_repository.dart` (`PresetCatalog`, `PresetProgramRepository`, models, strict schema validator, cyclic A/B/C shifting, modulo-7 weekday remapping, unavailable/archived exercise detection, `workout_templates.note` formatting, and atomic SQLite program materialization).
- Added `lib/features/training/presentation/preset_programs_page.dart` (`PresetProgramsPage`, `PresetProgramDetailPage`) and wired a `Presets` entry into `ProgramPage` (`lib/features/training/presentation/program_page.dart`) for both empty and populated states using V4 design tokens (`ForgePanel`, `ForgeTheme`) and EN / Traditional Chinese localization.
- Verified with `flutter analyze lib test` (0 errors; 15 pre-existing infos/warnings outside new files), `flutter test` (29/29 tests passing across `connect_test.dart`, `forge_v5_test.dart`, `sleep_catalog_test.dart`, and `preset_programs_test.dart`), and `flutter build apk --debug` (built `build/app/outputs/flutter-apk/app-debug.apk`).
- Platform note: Windows native desktop build (`flutter build windows`) is blocked in this environment because Visual Studio C++ desktop toolchain is not installed (`flutter doctor`).

---

# FORGE v0.4.0+4 — current checkpoint (schema 5 unchanged)

## This iteration
- Dedicated workout route: removed duplicate app bars in Home, Training and Program entry paths; back action remains accessible; finish/discard return to caller. Workout state persists in SQLite.
- Table and Mixed: inline numeric inputs for pending sets, bounds/format validation and persistence on accepted edits, while preserving intensity and notes. Completed sets retain full editor. Add Set appends a pending row using prior values without forcing a dialog. Focus: larger direct inputs and steppers, optional automatic advance to following pending set, including the following exercise. Timer: foreground haptic when observed countdown crosses zero, progress indicator. No claim of background alarm or rest history.
- Training: Change Day and template row selection preview the chosen template without creating a workout. Start button performs the actual action. Schedule remains intact; override is temporary and cleared when returning from training, switching program, or advancing rotation.
- Nutrition: recent-food search over actual distinct logged snapshots, reuse with new UUID and manually editable amounts, portion multiplier controls; explicit date/meal selection and append confirmation for meal copying. Historical records retained. 30-day logged calorie trend. TDEE Wizard label retained, Recent/Manual available in Dashboard and Nutrition. Barcode camera and OCR are NOT implemented; no false Scan or Label buttons.
- Progress: dated line chart with selectable max load/e1RM (Epley, 1–10 reps, non-warmup weighted sets); primary muscle counts use current exercise classification (not historical snapshots, not stimulus estimates), marked failure ratio. Physique/Recovery: selectable historical metric trends. No fabricated data.
- New source overlay uses existing schema 5. No new dependencies or destructive migration. Includes six Dart repository test cases; NOT executed here. Ten SQLite checks (seven existing, two literal new query checks and one copy SQL simulation) and approximate source delimiter/import check passed. Flutter/Dart SDK absent; no build, analyzer, runtime or visual parity claim.

## Next verification gate
The original Android/Windows Flutter project is still required. Verify real backup, run analyzer/tests/build, compare actual Android screenshots against V4 and exercise all newly modified interactions. Remaining substantial scope: structured advanced set segments and rest history, comprehensive nutrition library/recipes, camera barcode and label OCR, full body measurements and media, accessibility/localization, platform integrations, secure backup and LAN/cloud. Do not claim a 90/100 rating until actual runtime/visual validation.

## Previous checkpoint (retained for continuity; later changes above supersede)

# FORGE v0.3.0+3 — source checkpoint

Continues the user's original `lib.zip` + `pubspec.yaml` and Milestone 01 overlay, with V4 as UI reference. No original repository or user database was modified. No fake workout or food records are added. Manual common exercise catalog is real starter metadata and optional.

## Source-level changes
- Milestone 01 layout retained: labeled floating capsule, hybrid Home, workout-first Training, four Progress tabs, More/Settings, centralized theme.
- Database schema 5: additive rep targets, snapshot rep targets, muscle/favorite, set type/RIR/RPE/failure/technique/note, food entries and daily metrics. Legacy completed sets default to `working` for classification because historical set type is unknown. Existing records preserved by migration; old binaries reject schema 5.
- Backup logical schema maps cover all 11 v5 tables. Legacy v3/v4 backups are normalized to v5 with safe defaults and empty wellness tables. v5 manifest adds nutrition/wellness modules, still uses format v1 and checksums. Existing full replace/safety copy mechanism remains. No encryption/merge/LAN yet.
- Programs: editable min/max rep targets and tables, duplicated programs carry targets; session snapshot keeps the target; previous comparable set values are optional prefill and remain pending. Training supports selecting alternative workout and confirming skip/advance of rotating slots; completing a matching rotating slot advances it (configurable, requires a completed set).
- Active workout: shared session model, compact title and finish, progress, Table/Mixed quick completion, Focus edit/completion, set types and intensity details, previous values, automatically started persistent rest countdown (configurable), pause/resume/adjust/reset/dismiss, summary review with actual completed rows, weight-volume, intensity, prior same-template counts and actual historical weight/rep records. No structured drop-set segments or full rest statistics. Existing undo/history editing mechanisms retained where available.
- Exercise library: optional 32 common exercises, muscle and equipment metadata/filter, favorite and search; existing records preserved. Empty active workout can open the library to add exercises.
- Dashboard: drag handle ordering, persisted supported sizes, optional weight/sleep/nutrition/recent heaviest-set widgets. Large workout/recent/weekly displays additional information; small metrics use half-width when feasible. Not exact fixed-cell 2×2 grid; no claim of screenshot parity.
- Progress: weighted exercise strength trends and actual max loads, excluding assisted loads from strength/volume, real history/PRs/sets counts. Advanced muscle heatmap, full analytic reports remain outstanding.
- Nutrition: local daily food entry create/edit/delete, date navigation, calorie ring, target/remaining, distinct macros, Manual action, three-step adult TDEE estimate + editable confirmation; optional Home widget with direct actions. No automatic changes to user targets. Scan/Label external functionality not implemented, not shown as false buttons.
- Physique/Recovery: local daily metrics, date navigation, edit/history, weight, body fat, waist, sleep duration/quality, fatigue, stress, soreness, energy, resting heart rate, HRV, steps, water and notes. No fabricated scores. More routes to all three modules. Some new labels still English.
- Settings: appearance, backup, prefill previous, auto-rest, haptics and auto-advance settings.

## Verification
- Seven SQLite checks PASS in `tools/verify_schema.py`: v3 legacy schema, v4 legacy schema, v4→v5 fixture preservation, target/intensity constraints, food/metric correctness, v5 backup coverage, SQL snapshot/restore order.
- Approximate delimiter and relative import checks PASS in `tools/check_source.py` (27 Dart files). This is NOT a Dart parser or analyzer.
- Four Dart unit test cases supplied in `test/forge_v5_test.dart`, not executed. No Flutter/Dart SDK installed; no full project platform files supplied. No compiled APK, runtime validation, Flutter visual validation or proof of V4 parity.

## Outstanding scope
P0: integrate into actual project, run SDK analyzer/tests/build, verify migration on real backup, fix regressions and capture actual mobile screenshots against V4. P0 also includes improve inline numeric entry, exercise selection/filter UX, detailed program card editing, advanced technique segments, accurate timer/rest recording, and visual polish.
P1: comprehensive nutrition log (food library, meals/recipes, nutrients), photos, custom measurements, detailed charts/analytics, recovery expansion, accessibility, complete i18n, notifications, gestures, Windows adaptation. P2: barcode/OCR, device health integration, web storage, secure backups, advanced security. P3: LAN pairing and conflict-safe sync, optional cloud. Full acceptance and release remain incomplete. The authoritative previous requirements remain accessible in the older specification ZIP and conversation; do not treat the scope gaps as removed requirements.

## v0.5.0 — sleep date and Connect
- Merged v0.4.0 + Night Ring + catalog V3. Schema 5 unchanged; 583 built-in rows, searchable bilingual aliases for known IDs. Saved names and history untouched.
- Bedtime date policy with guarded old-record migration, backup preference, compact Sleep Log and navigation to its date; historical source ambiguity remains when manual value equals exact old tracked total.
- Added opt-in file exchange, validated new weekly program/macro target imports with confirmation, and local stdio MCP prototype. No ChatGPT deployment or mobile live connection.
- Node stdio integration tests passed. SQLite source queries and modeled transactions passed. Flutter/Dart absent: analyzer, Flutter tests, APK/Windows build and device screenshots not verified. See NEXT_TASK and FORGE_CONNECT.
