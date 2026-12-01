# Testing and acceptance

Run actual commands appropriate to installed toolchain. Minimum per milestone: `dart format --output=none --set-exit-if-changed .` (exclude generated/vendor files as appropriate), `flutter analyze`, `flutter test`, relevant integration tests and actual target builds. Typical build commands `flutter build apk --release`, `flutter build windows --release` (Windows toolchain), `flutter build web --release` (after web milestone). Verify commands against current Flutter version; record exact commands, exit results and artifacts. Do not report pass for tests not run. CI is complementary to real-device checks, not a substitute. No lowering coverage or disabling tests to conceal defects.

| Area | Required tests |
|---|---|
| MVP | Create exercise/program, weekly/rotating/flexible schedule, ad hoc workout, log sets, mode switch, timer and app resume, duplicate same-day sessions, archive exercise, history edit/delete, offline restart, export/import on clean install |
| Training advanced | Drop/rest-pause/cluster combinations, supersets/giant set round ordering, modifiers, warm-up exclusion, no parent/segment double count, PR/1RM known fixtures and unsuitable inputs, units and comparisons |
| Nutrition | Serving conversions, unknown micronutrients vs zero, recipe yield, source label energy vs computed energy, snapshot on food edit, target schedule/precedence and date boundaries, planned vs consumed, duplicate copy/import, OCR correction and provider failure |
| Physique/recovery | Weight moving average with missing dates, left/right measurements, BMI/FFMI/FMI fixtures, unknown body fat, photo compare/delete, private storage, sleep crosses midnight/timezones, subjective scale limits, imported data deduplication |
| UI/accessibility | Dark/light/system, text scaling, contrast, localization, keyboard and touch, compact/expanded layouts, no dead controls, dashboard layout persistence and reordering, disabled modules retain data |
| Persistence | Reopen, interrupted transactions, migration from each supported prior version, invalid/newer schema, FK integrity, multiple sessions same day, history snapshots, concurrent writes |
| Backup | Complete and selective restore, round-trip settings and media, corrupt/hash mismatch, invalid schema, path traversal, oversized archives, duplicate UUIDs, merge/replace preview, rollback, safety backup, wrong password after encryption stage |
| Platform | Android actual APK install/start, Windows extracted bundle launch and resize, Web iPhone Safari/PWA offline/export/refresh when available; permission denial and unsupported capability fallback. Mark unavailable physical devices explicitly |
| Sync/security | Pairing/authentication, rejected unknown/revoked peer, encrypted transport verification, concurrent edit conflict, repeated delta idempotence, delete propagation, interruption/retry, photo opt-in, wrong backup password, key lifecycle and restore, local logs free of sensitive values |

## Calculation tests
Maintain deterministic reference fixtures for each formula and document units/rounding/limits. Estimated 1RM formulas labeled; not applied to unsuitable movement types. Training load-volume counts only comparable load-based reps under an explicit convention. Distinguish subjective intensity and observed values. BMI/FFMI/FMI and BMR/TDEE assumptions documented, no hidden prescriptions. Charts show missing data rather than interpolating fictitious measurements. Test cross-midnight and local calendar dates.

## Milestone review checklist
- [ ] Scope/gates satisfied, no premature advanced infrastructure.
- [ ] Analyzer/tests run and actual status recorded.
- [ ] Relevant builds verified or blocked with reason; artifacts and run instructions documented.
- [ ] No placeholders/fake values, secrets, telemetry or unsupported claims.
- [ ] Data integrity and migration/backup behavior checked.
- [ ] Accessibility, localization, responsive layouts, platform differences reviewed.
- [ ] Dependency versions/licenses/security risks reviewed.
- [ ] Significant technical decisions and remaining issues documented.
- [ ] PROGRESS and CHANGELOG updated; local commit/tag only when appropriate.
