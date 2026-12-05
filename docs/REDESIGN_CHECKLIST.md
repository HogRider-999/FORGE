# Redesign implementation checklist

## UI reference V3 audit (2026-12-06)
- [~] Home now shows Overview, date, a real weekly training calendar and a
  recent-workouts empty state. Six dashboard/widget tests and scoped analyzer
  passed. Android debug capture `build/verification/v3-home.png` was compared
  with `screens/empty_home.png`. Card sizes, action layout, customization and
  shortcut removal remain; populated visual comparison is still required.
- [~] Training empty state now has a program card, library rows and quick start.
  Targeted empty and scheduled-flow widget tests, analyzer and Android release
  build passed. Emulator capture `build/verification/v3-training.png` shows the
  initial layout before library subtitles and button styling were added. The
  capture was compared to `FORGE_UI_V3/screens/empty_training.png`; icons,
  typography, status/navigation insets and populated-state layout still differ.
- [ ] Recapture the current training page at 390×844 and compare empty and
  populated states. Review the remaining reference screens and their Flutter
  counterparts. Home, Progress, More, Settings and workout screens remain open.
- [ ] Open the interactive HTML reference in Empty and Demo for every page.
  Source and the supplied overview and empty-training image were inspected; the
  full visual audit has not yet been completed.

- [~] Insets and navigation: safe-area handling and floating navigation added. Verify on multiple Android sizes and keyboard. Tab state retention is pending.
- [~] Page titles: More has a title, Progress currently shows workout history. Home Overview and Training titles remain pending.
- [ ] Customizable dashboard: persisted add, remove, reorder, resize and reset remain pending.
- [~] Training workspace selects a program, shows the current scheduled day,
  template exercises and templates, and opens a dedicated workout route. Skip,
  rest/change-day controls and full cycle presentation remain pending.
- [~] Settings: appearance and backup work. Grouped settings navigation remains pending.
- [~] Progress: history and date filter work. Overview, records and analytics remain pending.
- [~] Workout modes and persisted drafts exist. Rest timer supports pause,
  resume, ±15/30 seconds and overtime. Smart input, auto-start, notification,
  advanced techniques and summary remain pending. Newly started timers can reset
  to their recorded target; older timers without a target retain their existing
  controls and can be restarted from an exercise.
- [~] Exercise library supports custom creation, archiving, and search by name
  or equipment. Muscle filters, equipment filter controls and favorites remain pending.
- [ ] Redesign accessibility, motion, Android visual and full acceptance regression remain pending.
- [ ] Windows release follows Android completion as requested.

Latest completed base commit: 339b8be. Timer reset and existing exercise-entry
tests are updated. Scoped analyzer, 51 host tests, Android workout integration
and release build passed. Next: verify timer controls visually on Android, then
implement direct table entry and the remaining training requirements.
