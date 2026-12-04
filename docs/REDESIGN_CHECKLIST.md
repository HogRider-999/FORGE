# Redesign implementation checklist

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
  reset, advanced techniques and summary remain pending.
- [~] Exercise library supports custom creation, archiving, and search by name
  or equipment. Muscle filters, equipment filter controls and favorites remain pending.
- [ ] Redesign accessibility, motion, Android visual and full acceptance regression remain pending.
- [ ] Windows release follows Android completion as requested.

Latest completed base commit: 990b254. The workout exercise picker now filters
names and equipment, with widget coverage and Android workout-flow regression.
Analyzer and Android release build passed. Next: validate picker search and set
steppers on Android, implement direct table entry and remaining timer controls.
