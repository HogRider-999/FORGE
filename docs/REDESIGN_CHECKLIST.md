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
- [~] Exercise library supports custom creation and archiving. Search, filters and favorites remain pending.
- [ ] Redesign accessibility, motion, Android visual and full acceptance regression remain pending.
- [ ] Windows release follows Android completion as requested.

Latest completed base commit: a6000df. Tests at timer checkpoint: analyzer,
48 host tests, Android workout integration and Android release build passed.
Next: copy the current exercise's previous set when adding a set without marking
it complete, then implement direct set entry and the remaining timer controls.
