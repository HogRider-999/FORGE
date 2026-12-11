# Acceptance checklist

Record evidence and pass/fail/not-run per criterion. Do not claim visual prototype tests validate Flutter.

- [ ] Existing data preserved across upgrade; migration tested from existing DB version; backup/restore round-trip, IDs and relationships intact; corrupted import rejected atomically.
- [ ] Android and Windows builds from existing repo; responsive phone/desktop layouts; no clipping at 360dp, large text, keyboard, safe areas, rotation/resizing; dark/light/system readable.
- [ ] Four icon-only floating nav items; dumbbell; no fixed brand header; accessible labels; correct selection/state; Windows sidebar; all implemented routes reachable and no nonfunctional entries.
- [ ] Home real widgets only; add/remove/reorder/resize/reset; persisted across restart; large/small/wide constraints and empty states.
- [ ] Training shows active program/schedule, next or rest day, switch/change/skip, empty/resume; no duplicate sessions; independent days/sets; template edits preserve history.
- [ ] Search + muscle/equipment filters + favorites + custom exercises; archive doesn't erase history.
- [ ] Table/Focus/Mixed switch mid-session with identical values and completion state; previous matching, direct input/steppers, advanced segment data, validation, undo; rest timer auto-start and accurate correction after background/restart, pause/adjust/skip/overtime; notification permissions graceful.
- [ ] Complete set survives process death; restore active session; back no discard; finish idempotent, editable summary, optional template update explicit, share only on request.
- [ ] Progress tabs and history details; date filters actually filter; stats tested against fixture calculations, no simulated stats; unavailable comparisons and missing measurements explicit; PRs comparable and estimates labeled.
- [ ] R16 gestures with accessible alternatives, undo/redo scoped, reduced motion, desktop keyboard/context menu, optional auto-scroll. No pull-to-refresh requirement.
- [ ] Unit tests for schedules, set semantics, timer state, conversions, PR/volume, migration; widget tests for nav/modes/forms/empty states; integration tests for create program -> session -> complete -> summary -> history -> restart -> restore. Add tests for regressions found.
- [ ] flutter analyze, flutter test, flutter build apk --release, flutter build windows --release (on supported host), later flutter build web --release. Capture outputs; blocked targets explicitly not verified. No disabled security policies or skipped failures.
- [ ] Update documentation, decision log, changelog, report outstanding R17 and later features. No copied LIFT code, no unapproved external publishing, no fake functionality.
