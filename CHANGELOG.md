# Changelog

## 0.6.0 — Nutrition and offline entry

- Added barcode binding, saved portions, favorites, quick log, meal editing, bilingual input and label review. Added browser recognition and offline app caching.

## 0.5.2 — 2026-12-22

- Android checks for updates on Home startup and offers direct APK downloads. Settings shows the installed build and a manual check. Automatic checks fail silently when offline.

- Android updates are available via a permanent latest APK link. Successful master pushes publish signed builds to GitHub Releases.

## 0.5.1+6 — 2026-12-22

- Group sleep by local wake date in Today, Recovery and Connect. Keep same-day naps together and default manual entries to the preceding evening.
- Follow the current date across midnight and resume while respecting historical selections.
- Migrate old bedtime totals with an on-device rollback copy and preserve conflicting manual values.

## Unreleased
- Added a seven-day Training preview, day assignment, pinned searchable exercise library, multi-select prescriptions, recovery of removed rows, restored preset library and local Muse imagery.
- Added weekly nutrition planning, saved drafts, versioned targets, weight charts, meal templates, bilingual labels and backup validation.
- Isolated scroll and expansion state and corrected Material ancestry, input focus and compact layouts. Android checks now retain the release APK.
- Fixed Android release builds with ML Kit label recognition by bundling the Chinese model and suppressing missing-class warnings for unused optional scripts.
- Integrated `FORGE_Sleep_Insight_3D_UI_Patch` under Recovery with interactive 3D owl `SleepLogCard` (open/closed eyes, breathing animation while sleeping, reduced-motion guard, persistent bedtime-date timer), 7-day strip, 7-day bar chart with 8h dashed goal line, 2×2 `Dashboard` with shared `Weight` editor syncing to Physique, and `Recent sessions` + `See all` history/editor; plus app-wide responsive layout hardening (`320`–`430` px, `1.6x` text scale, landscape, keyboard insets, `SafeArea`, and single-line `AppShell` capsule nav labels).
- Integrated offline preset training library (`assets/presets/forge_preset_catalog.json`, 5 programs, 10 day groups, 30 A/B/C variants) under Training → Programs → Presets with 7-day read-only preview, Focus on labels, independent per-day A/B/C selection, cyclic `Apply A/B/C across plan`, starting-weekday remapping, expandable RIR/rest/technique notes, missing/archived exercise substitution, atomic local program creation without auto-activation, and EN / Traditional Chinese localization.
- Merged Night Ring sleep tracking card (`SleepLogCard` + `SleepLogRepository`) in Recovery with 8-hour ring, 4s breathing animation (respecting reduced motion), restart-safe UTC timestamps, wake-up date assignment, and manual-sleep preservation.
- Expanded built-in exercise catalog to 375 bilingual entries (`ExerciseRepository.catalogSize`) with automatic startup/post-restore seeding, duplicate/custom/archived/favorite preservation, and `Repair catalog` + count indicator on `ExercisePage`.
- Added reset to the original target for newly started rest timers.
- Added Overview title and a local-data weekly training calendar.
- Began V3 training workspace empty-state layout.
- Added searchable exercise selection within an active workout.
- Added exercise search by name and equipment.
- Added accessible numeric steppers to set editing.
- New sets prefill values from the preceding set without completing it.
- Added pause, resume, adjustment and overtime display for the rest timer.
- Added an initial program-oriented training workspace and dedicated workout route.
- Added system inset handling and an animated selected navigation indicator.
- Added floating icon navigation and a More entry for existing settings.
- Began the Soft Minimal theme refresh with revised light colors and control radii.
- Removed the legacy Home Overview. The Today gear opens Settings directly. Updated the Android, Windows and web icons with the supplied FORGE artwork.

## 0.2.0 — Android training MVP (2026-12-03)
- Added a training dashboard with direct scheduled and ad hoc starts, draft recovery, weekly measurements and the latest workout.
- Applied the FORGE palette, typography, compact navigation, form and button styles to shared screens. Table logging shows measurement-specific columns alongside the previous comparable set.
- Added Home, Training and Progress navigation, today’s planned workouts, weekly totals and calendar filtering.
- Finished sessions support confirmed set and note corrections and deletion, with a verified recoverable ZIP before each write. Training views show comparable prior sets.
- Added an optional starter library of eight independently authored movements.
- Added partial workout logging, three views, rest timing, history, programs,
  templates, schedules, schema v4 and legacy schema-3 backup compatibility.
- Added experimental versioned ZIP export and validated replace restore, with
  user confirmation, pre-restore safety copies and safety-copy export.
- Added an internal workout persistence layer with draft recovery, exercise
  snapshots, recorded sets, finish state, and a tested schema migration.
- Added a partial offline exercise library with user-created movements, editing,
  archiving, measurement modes, and a tested v1-to-v2 SQLite migration.
- Added explicit newer-database recovery guidance, centralized current localized
  text, and tested initialization rollback, color contrast and responsive sizes.
- Initial product, architecture, data, UI, roadmap and test specifications prepared.
- No application code or releases yet.

## Unreleased
- Began independent Android-first foundation: versioned local SQLite storage, theme preferences, localized appearance screen, initial automated tests, and Android CI. Training MVP remains unimplemented.
