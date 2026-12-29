# Progress

## 2026-12-29 — Font size restored, cards cut down, glass made visible (local)

- Andrew on the smaller-everything build: bar effect invisible,
  nothing looked changed, font back to the previous size — the
  CARD shrinks, not the text. Per card: training cut in half at
  the Start workout button; nutrition donut means no bars and no
  duplicated info, expanded shows other details, collapsed shows
  what is seen now; sleep unchanged except text size.
- Type scale restored to the pre-shrink version (display 32,
  headline 23/25, title 19/17/15, bodyLarge 16, bodySmall 12.5;
  Today greeting 13.5, Today 22, card titles 14, weight 22,
  training 21, kcal 26, sleep 21, moon badge/bars back). Card
  geometry stays compact (padding, gaps, 44dp buttons, ~50dp
  nav). Sleep design untouched apart from text size.
- Cards: collapsed faces are the summary only. Weight face is
  value + Log/Update; Skip and the 7-day list are in the detail,
  which no longer repeats the face subtitle. Training face ends
  at the Start button; Choose workout, next-session hint and
  Skip moved into the detail with the exercise list. Nutrition
  face shows exactly one macro display — donut ring (84dp,
  centre = % of kcal target, not a repeat of the kcal total)
  OR the mini bars, never both; detail is meal subtotals plus
  set-target/Skip, no second macro copy. Sleep unchanged.
- Glass bar why invisible: over his mostly-black Today page a
  near-zero tint blurred black into black, and stale preferences
  from the buggy appearance toggles could leave liquid_glass
  off / reduce_blur on. Sheen strengthened (tint top .14+.30b,
  lift 12+36b, rim alpha .55 dark, capsule .18/.11) so it reads
  as glass even on black, frost slider unchanged. One-time
  migration (glass_nav_v2 marker): first launch turns glass on
  and reduce-blur off once; afterwards his own toggle choices
  are respected and never overridden.
- Verification: dart format clean, flutter analyze no issues,
  flutter test 350/350 passed (349 baseline +1 migration;
  expandable-card and glass assertions updated). Not
  pushed/committed; no schema/workflow/binary changes. Device
  check: glass sheen over black, card heights at his text size,
  donut face vs bars face.

## 2026-12-29 — Real glass nav + adjustable frost level (local)

- Andrew: "我想要 navigate bar 有透明感像玻璃一樣" then
  "但會霧霧的，設定可以調" — bar still read solid; make it
  truly transparent glass and let him tune the frost.
- Glass rebuilt around the backdrop, not tint: body tint nearly
  gone (dark white ~.03 mid / .01 bottom at default), blur sigma
  30->18.2 default so content shapes stay recognisable sliding
  underneath, saturation 1.55->~1.59, small constant lift in
  the colour matrix (light scattering) so even a black backdrop
  reads as a translucent pane. Specular rim defines the bar:
  1dp bright hairline (dark white .38) + top-edge highlight
  fading within the first fifth. Selected capsule translucent
  neutral (.10->.05 dark), lime icon/label only; unselected
  alpha .88 with stronger soft shadow for bright content.
  Size unchanged (~50dp, max width 340). Defaults verified:
  liquid_glass on, reduce_blur off; solid bar kept when off.
- Frost slider: Settings > Appearance under the glass switch,
  "Glass blur / 霧化程度", Clear/透明 to Frosted/霧面, 21 steps,
  default 0.45 (middle, leaning clear), preference glass_blur.
  Sigma maps 2 (nearly clear) to 38 (full frost); saturation,
  lift and tint scale with it. Live preview capsule over a
  colourful gradient in the settings row while dragging; the
  real bar updates at the same time. Slider disabled while
  glass is off or reduce-blur is on. Settings search finds it
  via 霧化/霧面/透明/透明度/frost/clear.
- Rendered preview over rainbow stripes verified: colour bleeds
  through clearly, rim highlight visible (temp golden, removed).
- Verification: dart format clean, flutter analyze no issues,
  flutter test 349/349 passed (348 baseline +1 frost mapping/
  preview). Not pushed/committed; no schema/workflow/binary
  changes. Device check: transparency over his mostly-black
  pages, slider feel, label legibility on bright cards.

## 2026-12-28 — One size smaller overall (local)

- Andrew on the design-overhaul build: "我說的是在原本的基礎上再小"
  — shrink everything one more notch on top of the previous pass,
  same information, touch targets still >=44dp.
- Nav: 56->~50dp tall, max width 380->340, margins 20->24
  (16 under 360px), lift 12->10, icon 22->20, label 10->9.5;
  slots still clear 44dp. Content bottom padding ~84->~76,
  page list bottom padding 112->96.
- Today: page padding 16/14->14/10, header 22->19, greeting
  13.5->12.5, avatar r20->17; cards radius 18->16, body padding
  14/12->12/10, card gap 8->6, card title 14->13, main numbers
  weight 22->19 / training 21->18 / kcal 26->22 / sleep 21->18,
  macro values 13, progress bars 5->4, moon badge 38->32,
  sleep bars capped 40->32, buttons 46-48->44.
- Global theme one notch: display 32->28, headlines 23/25->20/22,
  titles 19/17/15->17/15.5/14, bodyLarge 16->15, bodySmall
  12.5->12 (bodyMedium stays 14: at 13.5 the PhaseGraph legend
  row overflows 320px/1.6x, measured), radius 18->16, filled
  button 50->46, outlined 48->44, input min 50->46, list tile
  50->46, chip padding 10/6->8/4, ForgePanel padding 14->12.
- Verification: dart format clean, flutter analyze no issues,
  flutter test 348/348 passed. Not pushed/committed; no
  schema/workflow/binary changes. Device check: Today fits one
  screen with breathing room at his text size, nav feel.

## 2026-12-28 — Design overhaul: small transparent nav, compact expandable cards, nutrition donut/bars (local)

- Andrew's Today screenshot: navigation bar "又大又醜，還是實心的"
  and asked for a master-designer pass — smaller transparent nav,
  smaller cards everywhere, tap to expand/collapse, nutrition
  shown as donut chart or current bars switchable in Settings.
- Nav root cause: height formula counted the label twice (~70dp
  at standard text), max width 440, heavy tint (dark white
  .14→.05) plus a full lime-gradient selection capsule; over a
  mostly black backdrop the blur had no colour to bleed, so it
  read as a solid slab. Now 56dp tall (icon 22, label 10),
  margins 20 / lift 12, max width 380, tint dark .07→.02
  (light .38→.18), blur sigma 30 + 1.55 saturation, neutral
  white selection capsule with lime only on icon/label, soft
  shadow, hairline edge. Glass off / reduce blur = same small
  floating solid pill. Content bottom padding total ~84 (was
  ~188 of dead space: Scaffold already adds bar height).
  Settings "Glass navigation bar" toggle kept, default on.
- Design language tightened (Things/Linear/Apple restraint):
  radius 18 shared, ForgePanel padding 14 + hairline border,
  type hierarchy opened up, lime used sparingly (chip/segmented
  fills lighter), divider hairline, buttons/inputs 50.
- Today four cards compact (padding 14/12, main numbers 21–22,
  one-screen goal) and each expands/collapses from its title
  row (AnimatedSize + rotating chevron, instant under reduce
  animation, state remembered in preferences, default all
  collapsed with the key numbers on the card face). Expanded:
  weight 7-day list + average, training exercise list /
  per-exercise set progress, nutrition macro display + meal
  subtotals, sleep per-night list + average. Card-face actions
  (Update / Start / Log food / tap-through) unchanged.
- Nutrition display option: Settings > Appearance "Nutrition
  display / 營養顯示" segmented Bars/Donut (preference
  nutrition_display, default bars; settings search finds
  圓餅/donut). Shared MacroDisplay widget (donut = macro
  calorie-share ring with centre kcal + gram/percent legend,
  honest empty state; bars = eaten/target/percent rows) used
  by Today expanded nutrition and the Nutrition page hero,
  so both surfaces match. Nutrition page cards tightened one
  level (hero, meal cards, week/meal-plan spacing).
- Verification: format clean, analyze no issues, flutter test
  348/348 (336 baseline +12 new). Device check:
  nav transparency over scrolling content, card expand feel,
  donut legibility at his text size.

## 2026-12-28 — Apple Music-style glass navigation bar + option (local)

- Andrew shared an Apple Music screenshot: "我要這樣 navigate bar
  的效果", then "要有選項可以選，要或不要這種效果".
- Bar rebuilt as strong liquid glass: BackdropFilter blur sigma
  30 composed with a 1.45 saturation boost so scrolling content
  bleeds its colour through (pink wash in the reference), only a
  light white tint gradient on top (dark .14→.05, light .55→.32),
  bright hairline edge highlight (.8dp, white .32 dark / .65
  light), soft double shadow, 14dp side margins / 14dp lift,
  max width 440, RepaintBoundary so blur stays scoped to the bar.
- Selected tab: lime gradient capsule with hairline rim sliding
  between slots; unselected icons/labels at .78 opacity with a
  soft shadow so they stay legible over bright content. Content
  bottom padding unchanged (104 MediaQuery + 112 list padding),
  last item still clears the bar.
- Option: Settings > Appearance "Glass navigation bar /
  玻璃導覽列" switch (existing liquid_glass preference, default
  on, saved value preserved); subtitle says off = solid bar.
  Reduce blur switch disables while glass is off (it only
  matters with glass on). Settings search finds it via
  glass/navigation/玻璃/導覽/效果 keywords.
- Verification: format clean, analyze no issues, flutter test
  326/326 (324 baseline +2: light-theme glass + settings search
  finds 玻璃導覽列; reduce-blur-disabled assertion added).
  Device check: colour bleed while scrolling, legibility over
  bright cards, toggle off/on feel.

## 2026-12-28 — Floating glass navigation restored (local)

- Andrew: the floating navigation bar was gone and appearance
  effects seemed missing; screenshot showed a solid pill glued
  to the bottom. Root cause: Scaffold did not extend the body
  behind the bar, so the backdrop blur sat over the solid
  scaffold background — glass was technically on (preference
  default true, wired through) but invisible.
- AppShell now uses extendBody on phones: content scrolls
  behind the bar, glass alpha lowered, brighter hairline
  border, 16dp bottom lift, max width 384. MediaQuery bottom
  padding grows by 104 and the four tab roots pad their lists
  by 112 so the last item clears the bar.
- Appearance verified intact: Liquid Glass default on, Reduce
  blur/animation default off, font/text-size/refresh-rate
  preferences read and applied as before; saved preferences
  untouched.
- Verification: format clean, analyze no issues, flutter test
  324/324 (322 baseline +2 app_shell_glass: floating insets +
  blur 18 default, reduce-blur solid but still floating).
  Device check: glass over scrolling content, last list item
  reachable on each tab.

## 2026-12-28 — Manual food form fixed: plain, short, Save above keyboard (local)

- Andrew's video: the create/edit food form was a long list of
  English variable-name labels (kcal/protein/carbs/fat/fiber/
  sugar/saturatedFat/transFat/sodiumMg/Serving size), every field
  required, Save food hidden under the keyboard.
- Labels are plain words in both languages (Calories/熱量,
  Protein/蛋白質, Carbs/碳水, Fat/脂肪, Saturated fat/飽和脂肪,
  Sodium/鈉…). Only name + calories are required; protein/carbs/
  fat may stay blank (counted as 0, like the quick manual log).
  Fiber/sugar/saturated/trans/sodium, servings-per-pack and
  barcode live in a collapsed "More nutrients (optional)" section
  (expanded for label scans so OCR values stay visible).
- Serving size asks "One serving is how many grams?" (一份幾克？),
  defaults to 100 g for a new food, quick chips 100/150/200 g and
  一碗 · 300 g (一杯 · 250 ml for ml). Basis chips read "The
  numbers below are for… 100 g / One serving"; a live preview
  always shows kcal per 100 g and per serving, so the basis is
  never a guess.
- Panels gained a pinned footer: Save food (and recipe Save)
  stays above the keyboard, inset applied exactly once. Fields
  select-all on tap, number keyboard, next key moves on.
  Manual-log and targets dialogs also select-all on tap; custom
  exercise equipment/muscle are labelled optional.
- Verification: dart format clean, flutter analyze no issues,
  flutter test 307/307 passed (304 baseline +3 manual_food_form
  tests: plain labels/collapsed extras/name+kcal saves, Save
  above a simulated keyboard, 320px/1.6x). No schema/workflow/
  binary change, not pushed. Device check: form feel, chip
  sizes, preview wording.

## 2026-12-28 — Cardio sets record time AND distance (local)

- Andrew's screenshot: Running set only had a meters field with
  −1 m/+1 m steppers, no minutes. DB already stored both
  `duration_seconds` and `distance_meters`, so no schema change.
- Distance (cardio) sets now show two fields everywhere (set
  table, compact, focus view, set dialog): time as min:sec
  ("25:30"; plain number = minutes) and distance in km ("5.2",
  stored as meters). Steppers: ±1 min and ±100 m. A cardio set
  completes with time OR distance. Timed holds keep one time
  field, now also accepting min:sec (plain number = seconds),
  stepper ±5 s.
- Summaries (previous, history, finish, copy, exercise best,
  program previous) show clock time + smart distance (km from
  1 km up, meters below) + pace "5:06 /km" only when both time
  and distance exist — never fabricated. Pace also on the set
  row. Helpers in `lib/core/measure_format.dart`.
- Catalog v4: stair climber, elliptical trainer, air bike moved
  time -> distance (they have distance readouts); existing rows
  updated in place, recorded durations kept. Jump rope / battle
  ropes / holds stay time.
- Verification: dart format 0 changed, flutter analyze no issues,
  flutter test 302/302 passed (295 baseline +7 cardio_log tests:
  helpers, catalog classification, running time+distance entry
  with pace and +1 min stepper, legacy distance-only record,
  320px/1.6x). No schema/workflow/binary change, not pushed.
  Device check: treadmill entry feel, km typing, pace display.

## 2026-12-28 — Rest timer music disc: spinning vinyl + real track (local)

- Andrew's video: a vinyl record spinning beside the album art
  while music plays; he wants that cool feature in FORGE and
  confirmed the design: small disc by the rest-timer pill, turns
  while resting, with notification access to read the real song.
- Android: `MediaNotificationListener` (NotificationListenerService,
  manifest-declared with BIND_NOTIFICATION_LISTENER_SERVICE) reads
  the active media session — title, artist, album art (downscaled
  PNG), playing state — and pushes changes over
  `forge/media/events`; `forge/media` MethodChannel serves state,
  toggle/next (MediaController transport controls, media-key
  fallback), and opens the system notification-access settings
  (deep link to FORGE's own toggle on Android 11+). Display-only:
  nothing stored or uploaded, no listening history.
- Flutter: vinyl disc (grooves, art label, spindle hole) at the
  left of the rest pill, turning slowly while resting and music
  plays; stops when either pauses; reduce-animation keeps it
  still. Tap = play/pause, long-press = next track. Song name in
  the pill when width allows, always in the expanded controls.
  Before access is granted the disc turns decoratively and tapping
  it (or the expanded prompt) opens the system setting; returning
  to the app re-reads the grant. Settings > Appearance > Music:
  disc on/off (`music_disc` preference) + notification-access row.
  Web/iOS: disc hidden, no errors.
- Verification: dart format clean, flutter analyze no issues,
  flutter test 295/295 passed (286 baseline +9 music_disc tests:
  parse, channel calls, unsupported no-op, stream push, spin/still,
  reduce-animation, granted tap/hold, access prompt, preference
  off; rest pill 320px/1.6x still fits). No DB schema/workflow/
  binary change. Not pushed/committed. Device check pending
  (only Andrew's phone can verify): grant flow, real track/art
  from his music app, tap/hold control, disc feel mid-workout.
  Kotlin not compile-verified locally (no Android SDK here); CI
  build is the first native compile.

## 2026-12-28 — Rest timer: notification-style pill (local)

- Andrew's screenshot: the RESTING card (36px clock, preset chips,
  −10s, Vibrate all expanded) took half the screen mid-workout.
  「這東西有點大，計時器的，小一點，變得像通知那樣」.
- Rest timer is now a slim pill, one row: timer icon, 22px tabular
  clock + RESTING/PAUSED label, chevron, +10s (tap; long-press +1
  min, unchanged), pause/resume, dismiss; 3px progress bar along
  the pill's bottom edge. Tapping the pill body expands the full
  controls (60s/90s/2 min/3 min presets, −10s, Reset, Vibrate
  toggle, hold hint) with an AnimatedSize; tapping again collapses.
  Collapses automatically when the timer ends or is dismissed.
  End-of-rest haptic unchanged. Bilingual, dark/light, fits
  320px at 1.6x text.
- Verification: dart format clean, flutter analyze no issues,
  flutter test 286/286 passed (284 baseline +2 new
  rest_timer_pill tests: collapsed height/expand/preset/dismiss,
  320px/1.6x light; beginner_polish vibrate test updated to expand
  first). No schema/workflow/binary change. Not pushed/committed;
  device check: pill feel mid-workout, expand tap target.

## 2026-12-28 — Phase plan: new plan overwrites overlapping old plan (local)

- Andrew's screenshot: nutrition plan editor step 2/4, start
  2026-12-28/29, 16 weeks, 58.7→63.4 kg, blocked by 「日期不能與其他
  階段重疊」. He wants the new plan to cover the old one directly.
- Mechanism (preferences JSON only, no DB schema change): WeeklyPlan
  gains optional `superseded` / `shortened` flags in
  `nutrition_phases_v1` (absent in old backups = not replaced).
  `applyPlan` no longer rejects overlap: an overlapped plan that
  starts earlier is appended as a shortened version ending the day
  before the new plan starts (earlier days keep their targets); one
  starting on/after the new start is appended as superseded and
  supplies no targets; same-start replacement unchanged. `plans`
  dedupes latest-per-start then drops superseded, so an earlier
  version never resurfaces; `targetsForDay` uses the new plan from
  its start day and the old one before it. Backup validation keeps
  rejecting overlapping *active* plans; superseded/shortened and
  legacy backups validate.
- Editor: step 2 only rejects a plan ending before today; overlap
  shows one plain line 「這會取代你目前的計畫。」/ "This will replace
  your current plan." New-phase start prefills questionnaire date or
  today instead of the day after the last phase. Timeline shows
  superseded plans muted with 已被新計畫取代 and shortened ones with
  已被新計畫縮短； history page labels both honestly. Bilingual.
- Verification: `dart format` clean on touched files, `flutter
  analyze` no issues, `flutter test` 284/284 passed (282 baseline
  +2: full-cover supersede/targets/backup-compat, editor overlap
  hint; two overlap-rejection tests rewritten to overwrite
  semantics). No DB schema/workflow/binary change. Not
  pushed/committed; device check: Andrew's exact flow (new phase
  starting 2026-12-28/29 over the current plan) applies and Today
  targets switch to the new plan.

## 2026-12-28 — Meal plan: new plan replaces directly (local)

- Andrew: 「把新plan加上去，能直接蓋過原本的」. Removed the
  regenerate / copy-last-week confirmation dialog added in the
  professional-polish round: tapping either now replaces the shown
  week immediately, adjustments included. A SnackBar
  （新菜單已取代這週 / 上週菜單已取代這週， EN equivalents) offers
  Undo/復原， which restores the replaced week exactly; Undo still
  writes to the store if the user switched weeks meanwhile. First
  generation into an empty week shows no Undo (nothing replaced).
  Apply-a-day-to-log confirmation kept (add-only, unchanged).
- Phase plan checked: a new plan with the same start already
  replaces directly (append-only versions, history kept). A plan
  overlapping a different-start phase stays blocked — overlap is a
  roadmap invariant (backup validation enforces it too) and there
  is no tombstone model to retire a fully covered phase without a
  schema/model change; not done.
- Verification: `dart format` clean, `flutter analyze` no issues,
  `flutter test` 282/282 passed (281 baseline +1 copy-overwrite
  test; regenerate test rewritten). No schema/workflow/binary
  change, bilingual. Not pushed/committed.

## 2026-12-28 — Nutrition + meal plan professional polish (local, awaiting push)

- Andrew asked for meal plan and nutrition to be easier, more professional,
  with a beautified UI. Nutrition page reordered: date -> calorie hero
  (eaten/remaining ring, target source labelled phase week vs manual) ->
  Log food (simplified four-choice flow unchanged) -> recent -> today's
  meals (per-meal kcal share + P/C/F subtotals, empty meals compact) ->
  plan summary -> week view -> meal plan -> calorie trend.
- Macros shared `_MacroBreakdown` (hero + Today NutritionCard): eaten /
  target, remaining or reached (protein reached = lime "達標 ✓", carbs/fat
  over = red), percent, dark/light color pairs verified >=4.5:1, stacks to
  rows under 300px or >1.3x text. No sodium/sugar/fiber fields exist in
  FoodEntry, so none are shown (no fabricated values).
- Meal plan: 7-day overview bars (daily kcal vs target line, over-target
  red, kcal + protein captions, today marker, tap to select) replaces
  weekday chips; day header with totals/percent/macros; meals grouped with
  subtotals; food rows name + kcal/P/C/F right-aligned, swap one-tap,
  portion -/+, remove in overflow menu; back-to-this-week shortcut;
  regenerate/copy-last-week confirm before overwriting adjustments; apply
  dialog shows items/kcal/protein/existing entries, add-only unchanged;
  honest empty states (no target = generate disabled).
- Week summary: ForgePanel surface, per-day kcal mini-bars, signed delta
  next to percent, protein-goal days (recorded + target days only).
- Fixed a date-bomb test (meal plan store test read the real current week).
- Verification: `dart format` 0 changed, `flutter analyze` no issues,
  `flutter test` 281/281 passed (baseline 268 with 1 date-bomb failure).
  No schema/workflow/binary change, no AI features. Device check pending:
  overview bar readability, food-row action density, light-theme contrast,
  1.6x hero + Log food reach.

## 2026-12-25 — APK slimming (local only, not yet pushed)

- Andrew asked why every update downloads 100+ MB. Measured the published
  APK: 124 MB total, of which ~118 MB was native libraries for three ABIs
  stored uncompressed (arm64 40.8 + arm32 33.6 + x86_64 43.8 MB; per ABI:
  libapp ~11.5, libflutter ~11.3, ML Kit OCR pipeline ~11.1, barhopper
  barcode ~4.9, sqlite3 ~1.7 MB). Assets are only ~5 MB, classes.dex 3.1 MB.
- `android/app/build.gradle.kts`: `abiFilters += "arm64-v8a"` (arm64 only;
  32-bit-only devices can no longer install), `useLegacyPackaging = true`
  (native libs compressed in the APK, extracted at install), release
  `isMinifyEnabled` + `isShrinkResources`. ML Kit keep rules added to
  `proguard-rules.pro`.
- Estimated download: ~124 MB -> ~23 MB (arm64 libs deflate 40.8 -> 17.6 MB,
  plus ~5.5 MB assets/dex/resources). True delta-only updates would need
  Play Store delivery or a custom patch system; not done.
- Not built locally (no Android SDK on this machine); size is computed from
  the published APK contents. CI builds the release; verify the published
  asset size and on-device install/launch/OCR/barcode after the next push,
  since R8 minification is newly enabled.

## 2026-12-25 — Skip log (local only, not yet pushed)

- Andrew asked for a way to skip a day's log. New `lib/core/skip_log.dart`: `SkipKind` (workout/nutrition/weight/sleep, each independent) stored as one JSON preference `skip_log_v1` (kind -> sorted day keys); no schema change, corrupt values read as nothing skipped. Skipping never touches real records.
- Today cards (weight/training/nutrition/sleep) show a low-key muted "Skip / 跳過" text button (>=44dp) only while the day is unlogged (training also hidden on rest days / while a workout is active); skipped state shows muted "Skipped / 已跳過" + "Undo / 復原". Once a real record exists the row disappears and the record wins. Nutrition page shows the same row for the selected (including historical) date when no food is logged.
- Statistics: no streak exists in the app; the nutrition week view already excludes unlogged days from averages (n/7), so skipped days are neither counted as done nor averaged as zero. Sleep week bars stay empty for skipped nights.
- Verification: `dart format` clean, `flutter analyze` no issues, `flutter test` 234/234 passed (baseline 231, +3 in `test/skip_log_test.dart`: persistence/kind+day isolation/undo, corrupt preference, widget skip->skipped+undo and logged-hides-row). Not verified on a physical device.

## 2026-12-25 — Night batch: roadmap P0-02/03/04 + P1 (local only, not yet pushed)

- P0-02 Phase/WeeklyPlan boundaries: added `finalKgAtRate` (weeks+rate derives end weight), `phaseDirectionMatches`, `phaseDateRangesOverlap`, `WeeklyPlan.overlaps/overlapsAny`, `schedule(through:)` early-termination truncation, `deltaKg`/`provisional`/`coverage` (n/7); fixed `through` time normalization and `index()` floor division for days before start. Missing weeks stay null (no zero fill), future records excluded.
- P0-03 Onboarding wiring: latest questionnaire goal/start/weeks re-prefill the plan draft (start only when it does not overlap an existing phase), draft fingerprint `_q`, review notices that the confirmed phase is never overwritten, PopScope back keeps a resumable draft, skip never blocks.
- P0-04 Same-source targets: Today/Progress show explicit unset state with create entry (no blank, no zero targets); Nutrition remaining-kcal copy is date-aware; historical dates use their own week's targets via `targetsForDay`.
- P1: testable three-layer `resolveExerciseIcon` (family PNG -> equipment generic -> vector, 331/217/35 of 583 IDs), non-empty semantics label; 320px/1.6x audit extended to picker/preset list/history/settings list/quick-log; manual-food reuse tests; fixed `_FoodDialog` meal dropdown 194px overflow at 320px/1.6x (`isExpanded`).
- Verification: `dart format lib test` clean, `flutter analyze` no issues, `flutter test` 168/168 passed (baseline 137, +31 new). No schema change, no workflow change, no new binary assets.
- Not verified: physical Android device (back gesture in PlanEditor draft, Progress create entry, Today unset button with device fonts), iPhone Safari PWA. Known open: manual same-day food entries are reusable via recent/quick only, not searchable in FoodLibrary; rate-mode target line is S+rate*k with final week clamped to end weight (existing behavior).

## 2026-12-22 — Nutrition 0.6.0

- flutter pub get, dart format lib test integration_test, flutter analyze and flutter test -r expanded passed (102 tests). flutter test integration_test -d emulator-5582 -r expanded passed (15) before final camera permission retry and input validation refinements. Final Android emulator checks covered permission denial, retry, background/resume, offline barcode reuse and upgrade.
- flutter build apk --release and flutter build web --release --base-href /FORGE/ --no-web-resources-cdn passed. Outputs under build/app/outputs/flutter-apk and build/web. flutter build windows --release blocked by missing Visual Studio toolchain. See [test report](NUTRITION_060.md).

## 2026-12-22 — 0.5.2 Android update prompts

- flutter pub get, dart format --output=none --set-exit-if-changed lib test integration_test, flutter analyze and flutter test -r expanded passed (97 tests). flutter build web --release --base-href /FORGE/ passed.
- On an isolated Android emulator, flutter build apk --release --build-number=8 intentionally targeted a lower code than the published android-20 for upgrade testing. Automatic and manual checks found the real release. Download Manager completed the APK download and Android confirmed the in-place update after source approval. Test-only build numbers are not for distribution.
- Physical devices and the Android 9 and older browser fallback were not tested. The first upgrade from 0.5.1 requires the public Release link.

## 2026-12-22 — Android Releases

- Verified the original APK with apksigner and published v0.5.1 using gh release create. The GitHub asset digest matched the local SHA-256 below.
- Configured signing secrets and added automatic publication after Android checks. Check the publish job and the signed FORGE.apk under Releases for each successful master push. Rerun failed jobs for transient errors.

## 2026-12-22 — 0.5.1+6 wake-date upgrade

- Imported the matching Sleep Wake Date patch and aligned Connect export, Today, history selection and SQLite regression tests.
- `flutter pub get`, `dart format --output=none --set-exit-if-changed lib test integration_test` and `dart analyze lib test integration_test` passed. Fixed a test interpolation lint from the first Flutter analysis. Final `flutter analyze` passed.
- `flutter build web --release --base-href /FORGE/` passed. Local Chrome loaded SQLite and retained the program and language after reload.
- `flutter test -r expanded` passed 92 tests. `flutter test integration_test -d emulator-5582 -r expanded` passed 11 tests including migration, restore and timer continuity.
- `flutter build apk --release` produced `build/app/outputs/flutter-apk/app-release.apk` with the same local debug certificate as 0.5.0+5. SHA-256 E86EB637DE4E0492533F1D713541C290F646080886232EDDC9D01221E72791B1.
- Android emulator upgrade via `adb install -r` retained Traditional Chinese and moved the Dec 21 23:00–Dec 22 07:00 entry from Dec 21 to Dec 22 on Today and Recovery without duplication. Local screenshots in `build/verification/wake-{before,after}.png`. Physical devices untested.

## Codex session handoff checkpoint (2026-12-21 evening, written by Miku)

- The Codex session "修復 Flutter release APK 建置失敗" hit its usage limit (reset 23:27) during final verification. Andrew asked Miku to take over; Miku verified file timestamps but cannot run commands on this PC, so test results below are Codex's own session report, not independently re-run.
- Last source edits 20:26 (`workout_page.dart`, `workout_set_table.dart`): fixed keyboard-height blank space remaining after returning from background with the rest timer open; entered weight/reps retained.
- Codex reported: emulator release build passed course creation, questionnaire, start training, restore, two foreground-recovery checks (expand, drag, tab switch, 5s background), lock screen and countdown; 90 on-device test items passed.
- Artifacts after the last edit: `app-release.apk` rebuilt 20:27 (117.9 MB, debug signing), web release build completed 20:28 (`build/web/main.dart.js`), `app-debug.apk` rebuilt 20:30, consistent with an integration-test run starting.
- Remaining, in order: (1) confirm/re-run the Android integration test result on the emulator (`flutter test integration_test -d emulator-5582` or the device Codex used); (2) physical-device check; (3) commit the working tree. Do not push without Andrew's explicit approval.

## Training Studio checkpoint

- Added user-created meal templates stored in the existing preferences backup. A meal can be saved from a date, added to another meal with new food IDs in a transaction, or deleted with confirmation. The repository test covers snapshot independence and backup restore; UI flows have not yet received dedicated widget tests.
- Matched 12 built-in stable exercise IDs to supplied images in the exercise list, picker and Training summary. Other exercises use equipment fallbacks; broader mappings and coverage report remain outstanding.
- `flutter test --no-pub test/equipment_icon_test.dart test/meal_template_test.dart test/training_lifecycle_test.dart -r expanded` passed 3 tests.
- `flutter build apk --debug` passed. Installed and cold-started in read-only emulator-5582 successfully; foreground interaction was not verified. No physical Android device was connected.
- `flutter analyze --no-pub lib/features/wellness/presentation/nutrition_page.dart lib/features/wellness/data/wellness_repository.dart` reports 23 informational lint issues. Full existing test suite still has the previously recorded failures.
- Remaining work includes the full Studio redesign and weekly nutrition plan, complete localization and icon coverage, end-to-end and physical-device gray-screen testing, and full CI. Do not publish or present a final APK as complete.

- Lifecycle follow-up: a widget test reproduced Material/ListTile assertions when expanding the Training card. Wrapped the expansion in a transparent Material and added `test/training_lifecycle_test.dart` for scrolling, expansion, tab switching and a simulated five-second pause/resume. This passes, but does not establish the cause of the reported Android gray screen.
- Localized the six existing meal names in nutrition displays and selectors while preserving their stored identifiers. Full localization and nutrition templates remain incomplete.
- `flutter test --no-pub test/forge_today_test.dart test/phase_plan_test.dart test/equipment_icon_test.dart test/training_lifecycle_test.dart -r expanded` passed 7 tests.

- Follow-up: copied the supplied 64 PNGs to `assets/exercise_icons` and registered them in pubspec. Seven equipment categories now use generic images with existing vector fallback. Exact exercise-ID mappings, conflict/coverage reporting, and the remaining integration are not implemented.
- `flutter test --no-pub test/equipment_icon_test.dart -r expanded` passed; `flutter test test/phase_plan_test.dart test/today_settings_test.dart -r expanded` passed. `flutter build web --release --base-href /FORGE/` and `flutter build apk --release` passed with these assets. APK is 111.4 MB and uses debug signing. No actual device or browser interaction was verified.

- Read the supplied CODEX_TASK.md and phase calculation files. The user-provided 64-icon collection is present but not yet integrated. Existing user edits in the training pages and deletions in FORGE_REDESIGN were retained.
- Added separate PageStorage keys for the Training list and program/template expansion. This addresses a plausible storage collision, but no gray-screen reproduction or lifecycle regression test has confirmed the cause.
- Added the supplied phase reference calculations and their reference cases. They are not connected to nutrition, targets, persistence, or the UI.
- `flutter test test/phase_plan_test.dart test/today_settings_test.dart -r expanded` passed 3 tests. `dart analyze lib/features/wellness/application/phase_plan.dart test/phase_plan_test.dart` passed. Full `flutter test -r expanded` baseline failed with 46 passed and 3 failures (missing preset page in two suites, obsolete sleep owl test).
- `flutter build apk --release` passed, output `build/app/outputs/flutter-apk/app-release.apk`. Device behavior, lifecycle and icon mapping remain unverified. APK uses the existing debug signing configuration.
- Remaining: complete gray-screen investigation and lifecycle tests, Studio training redesign, 64-icon mappings and coverage, full versioned nutrition phase flow and backup/migration, nutrition templates, localization, and requested end-to-end tests. Do not mark complete or push an incomplete release.
- Restart by inspecting `git status`, `C:/Users/juda8/Downloads/FORGE_Codex_Studio/CODEX_TASK.md`, then continue with the gray-screen lifecycle regression. Preserve pre-existing training edits.

## Pages dependency investigation

- GitHub Pages run 50643528213 failed because the committed pubspec and lockfile omit mobile_scanner, image_picker, and google_mlkit_text_recognition. The working tree contains all three dependencies; they must be included in the commit for CI.
- Android run 50643528251 stopped at the formatting check, with 42 files reported. Subsequent analyzer and test failures remain unresolved; do not weaken the workflow to conceal them.
- Browser nutrition now explains that camera barcode scanning and label OCR are unavailable and points to manual entry. Android's Chinese ML Kit model and R8 rules are present in uncommitted Android configuration and must accompany the dependency changes.
- flutter pub get passed. flutter analyze fails on missing preset program page references in existing tests. flutter test reports 46 passed and 3 failures: two suites referencing that missing page, and an outdated sleep owl interaction test.

## Web and GitHub Pages work in progress

- Added a Pages workflow for master and a /FORGE/ base path. It will publish when pushed to master.
- Fixed native SQLite import and restored native account reset path behavior.
- `flutter build web --release --base-href /FORGE/` passed and includes sqlite3.wasm.
- `flutter run -d chrome` compiled and connected to Chrome. Browser persistence, reset, backup/restore and full user flows have not been validated.
- `flutter analyze --no-pub` fails on existing tests referencing the absent preset program page. The existing Android workflow also fails its formatting gate (42 files on GitHub run 50642530624).
- 20 targeted tests passed. Account reset test passed after correcting the path setup.
- Do not publish until browser data persistence, safety backups and the requested flows have been verified. Resume with a fixed-origin browser test and `flutter test`, then rerun the Android build.

## Today and launcher icons (2026-12-20)

- Compared the supplied dashboard with the working tree. Today retains training, nutrition, sleep and weight. The gear opens Settings directly in English and Traditional Chinese. Progress still has its own Overview. No database changes.
- `dart format --output=none --set-exit-if-changed lib/features/training/presentation/training_dashboard.dart test/today_settings_test.dart` and `dart analyze lib/features/training/presentation/training_dashboard.dart test/today_settings_test.dart` passed.
- `flutter test --no-pub test/today_settings_test.dart test/forge_today_test.dart test/forge_account_test.dart -r expanded` passed 17/17 including navigation at 320 logical pixels and preservation of existing layout preferences.
- `flutter analyze --no-pub` failed with 38 errors in the legacy preset and responsive tests. `flutter test -r expanded` initially passed 44 tests with 3 failures. Two suites cannot compile due to the missing preset page and outdated backup interface. The sleep test expects the former sleep-owl key. These tests were left intact. Logs are under `build/forge-today-{analyze,test}.log`.
- `flutter build apk --release` passed (109.8 MB, debug signing) in the existing working tree, including the previous ML Kit fix and local dependency changes. Output `build/app/outputs/flutter-apk/app-release.apk`, SHA-256 `9785D60C7AA43044E517AE456EFCA12CD8B17CCCF45C8B80B7AF79FAC6FACE01`. `adb -s emulator-5582 install -r build/app/outputs/flutter-apk/app-release.apk` and `adb -s emulator-5582 shell am start -W -n com.example.forge/.MainActivity` passed in a read-only Android emulator. The activity stayed in the foreground. Physical devices untested.
- Checked packaged Android launcher references with `aapt dump badging`. Decoded PNG dimensions and all ten Windows ICO frames (16–256 px) with Windows imaging APIs. Windows and web apps were not built or run.

## Android release build repair

- `flutter build apk --release`: initially failed at `:app:minifyReleaseWithR8` because the ML Kit plugin referenced optional text recognition scripts absent from the app.
- Added the bundled Chinese recognition model used by the label scanner and R8 rules for the unused Devanagari, Japanese and Korean scripts. Adding support for those scripts requires their corresponding model dependencies.
- `flutter build apk --release`: passed; output `build/app/outputs/flutter-apk/app-release.apk` (110.1 MB).
- APK installation and OCR behavior on a physical Android device were not tested. Release currently uses the debug signing configuration.
- The requested `docs/PRD.md`, `ROADMAP.md`, `ARCHITECTURE.md`, `DATABASE.md`, `DESIGN_SYSTEM.md`, and `TESTING.md` were absent from the working tree.

## Night round 2 — full-page polish (2026-12-25)

- Every page polished toward paid-app standard (Strong/Hevy/MyFitnessPal):
  Today, Training, active workout/set table/rest, program editor, exercise
  library/picker/detail, Progress/Analytics/PR, Nutrition ring/macros/meals/
  quick log/search/barcode/OCR entry, Physique, Recovery/Sleep (moon kept),
  More/Settings, Onboarding, Plan editor/Phase graph, History, Backup/Connect,
  glass update dialog (micro-tuned only).
- Shared layer: 44dp minimum touch targets (icon/text/segmented buttons),
  52dp list tiles and inputs, tabular figures in small text, Settings rows
  52dp with semantics.
- Interaction: fewer taps to log a set/meal (previous-value fill, swipe
  delete + Undo, quick chips), instant search with clear, keyboard-safe
  dialogs/sheets, drafts checkpointed on back navigation, explicit empty
  states, light-mode contrast fixes, Reduce animation respected,
  320px / 1.6x text audited per page.
- Fixed during integration: sleep session editor used LayoutBuilder inside
  AlertDialog (intrinsic-dimension crash); replaced with MediaQuery width.
- Verification: dart format lib test clean, flutter analyze no issues,
  flutter test 198/198 passed (168 baseline + 30 new polish tests).
- Not pushed/committed; no schema, workflow, or binary changes. Physical
  device checks still pending (gestures, haptics, iPhone Safari PWA).

## Round 3 — gaps, timeline, ranges, quality (2026-12-25)

- Manual day foods now sync into the searchable FoodLibrary on save
  (dedupe by identity, rename moves the entry, barcode-bound foods are
  never overwritten, invalid values are not synced).
- Read-only multi-phase timeline on Progress (confirmed phases in start
  order, current marked, early-ended shown honestly) plus a phase
  version-history page (v1, v2… in apply order; no fabricated dates).
- Progress range selector (1W/1M/3M/All) unified: one control drives
  weight chart, strength, stats, PRs, analytics and History, calendar-day
  windows, choice persisted. Nutrition week summary: 7-day average
  kcal/P/C/F vs target, missing days excluded (never averaged as 0),
  n/7 recorded days shown.
- Quality: exercise-icon and avatar image decode sizes capped to display
  size; workout page no longer rebuilds every second when not resting;
  semantics/tooltips for complete-set, RPE, navigation and steppers;
  exercise-library error state with Retry; quick RPE 6-10 chips in set
  table and focus mode (model already supported rpe/note; note editing
  stays in set details). Settings search skipped: ~15 grouped rows do
  not justify it yet.
- Verification: dart format lib test clean (0 changed), flutter analyze
  no issues, flutter test 231/231 passed (198 baseline + 33 new).
- Not pushed/committed; no schema, workflow, or binary changes. Device
  checks pending: timeline/history on phone, RPE chips feel, week
  summary layout, manual-food search reuse.

## Skip log + APK slimming (2026-12-25, pushed 52c4914)

- Skip log: workout/nutrition/weight/sleep days can be marked skipped
  (preference `skip_log_v1`, no schema change), muted Skip/Undo on Today
  cards and Nutrition date view; real records always win.
- APK slimming: arm64-v8a only, compressed native libs, R8 minify/shrink
  with ML Kit keep rules; estimated 124MB -> ~23MB. Device verification
  pending (install, barcode, label OCR); disable minify first if broken.
- Verification: flutter test 234/234, analyze clean.

## Night round 4 — easy logging, AI handoff, PR, skip charts (2026-12-26)

- Nutrition easy log: meal auto-selected by time of day everywhere,
  barcode goes straight to camera, known food lands on portion sheet
  (remembered portion) one-tap save, "Scan next" continuous scanning,
  search/favorites/recent one-tap `+` with portion+kcal+meal subtitle,
  smart input prefills remembered portion, whole-package chip. Typical
  flows drop from 3 taps to 2, repeat scans to 1.
- AI handoff (Connect): copy-prompt templates (meal plan / program / PR
  analysis) with honest data summary in app language; paste AI reply
  JSON (`forge.ai.v1`, code-fence tolerant) -> preview -> confirm ->
  write; never deletes existing data, bad formats get friendly errors.
  No embedded chat, no API key stored.
- Meal plan (in Connect): weekly framework from phase targets
  (25/35/30/10 meal split, Taiwan staple rotation + frequent/library
  foods, labelled estimates), portion steppers/remove/regenerate,
  persisted, one-tap add a day to today's log after confirm.
- Program + PR: progressive-overload suggestion per exercise (top set
  based; +2.5kg when all sets hit cap, +1 rep in range, hold on miss/
  RPE10), one-tap apply to unfinished sets, labelled as suggestion;
  near/matched/above-PR hints in workout, restrained new-PR snackbar +
  pill (Reduce animation respected), PR history per exercise on
  Progress with achieved dates.
- Skip charts grey three-state: logged/skipped(grey)/empty markers
  (shape + color) with legend on training History calendar strip,
  nutrition week grid (tap opens day / undo skip), sleep week bars and
  card, Today sleep strip, Physique 7-day strip, phase graph week axis.
  Tapping a skipped day offers open-day / undo; logged always wins.
- Polish fixes: light-mode macro colors, flat moon, 1.6x truncation.
- Verification: dart format lib test 0 changed, flutter analyze no
  issues, flutter test 271/271 passed (234 baseline + 37 new).
- Not pushed/committed (awaiting Andrew's allow); no schema, workflow,
  or binary changes. Device checks pending: barcode straight-to-camera
  and scan-next loop, clipboard round-trip with ChatGPT, grey markers
  on phone, PR pill/snackbar feel, meal plan layout.

## 2026-12-26 keyboard CTA fix + AI plugin simplification (local)
- Keyboard bug root cause: Scaffold resizeToAvoidBottomInset already
  shrinks body above keyboard (Dialog likewise adds viewInsets), but
  plan_editor CTA padding added viewInsets.bottom again, floating Next
  a keyboard-height up over the form. Removed double-count in
  plan_editor, account_flow (list + reset dialog), metrics dialog,
  workout_page list padding; bottom sheets keep manual inset (no
  Scaffold resize there). New test/keyboard_cta_test.dart (4 tests,
  simulated viewInsets incl. 320px/1.6x).
- AI plugin simplified to a clear 1-2-3 flow: pick meal plan/program/
  PR, copy for AI with next-step guidance, clipboard auto-detection
  offers one-tap import when forge.ai.v1 JSON is present, clearer
  preview of additions, actionable error messages. Still no embedded
  chat, no API key, preview+confirm, never deletes existing data.

## 2026-12-26 AI removal + weekly meal plan (local)
- Andrew: "把app ai的東西拔掉好了，不太合適" + "meal plan做的好用
  一點，每一個week，都可用".
- Removed the whole AI/Connect surface: AI handoff (3 prompt templates,
  paste-JSON import, clipboard banner), Connect page incl. assistant
  snapshot export / plan-file import (Backup page already covers honest
  local export/import), both FORGE Connect entries (Settings
  Integrations section + More workspace row), connect_repository part.
  ai_handoff.dart, connect_page.dart, connect_repository.dart,
  connect_ai_handoff_test.dart, connect_test.dart are comment stubs
  (connector cannot delete files; safe to delete in repo directly).
  No AI/ChatGPT copy remains in lib/ or test/. Existing user data
  untouched (PR-goal preference simply no longer read).
- Meal plan moved into Nutrition (below week summary) and made weekly:
  week switcher (this/next/any week, date range), each week generated
  from that week's phase targets (targetsForDay) with staple rotation
  shifting per week, saved independently per Monday (meal_plan_v2;
  legacy v1 counts as current week), copy last week, regenerate,
  swap single food (same-meal, ~same kcal options), portion +/-,
  remove, apply a day to its own date's log with confirm.
- Verification: dart format lib test 0 changed, flutter analyze no
  issues, flutter test 265/265 passed (281 baseline minus removed AI
  tests, plus weekly meal-plan test). Not pushed/committed; no schema,
  workflow, or binary changes.

## 2026-12-26 Log food simplification (local)
- Andrew: "Log food的地方太繁瑣了有點不好操作，也不好理解".
- One entry: a single big "Log food / 記錄食物" button opens a sheet
  with four plain-language choices (scan barcode / search by name /
  ate it before / type it myself), meal preselected by time of day.
  Advanced paths (label photo, copy yesterday, saved meals,
  favorites, recipe, type-several, copy another day) moved under
  "More ways…". Removed from the page: search tile, barcode/OCR/
  recipe tiles, smart/photo/favorites/copy chips, template row and
  button, Recent/Manual header buttons, duplicate tools-menu logging
  entries (menu is now nutrition settings only). Meal card empty
  tap / + opens the same sheet with that meal preselected.
- Portion sheet: "How much did you eat?" + gram slider alongside
  half/one/two/whole-pack chips, live kcal, plain macro names,
  "Log it · N kcal". Manual entry: name + calories only, macros may
  stay blank (0). Saved feedback: "Logged · +N kcal" with Undo and
  Log-more. Recent/favorites one-tap cards kept.
- Verification: format 0 changed, analyze clean, 268/268 tests passed; not pushed/committed, no
  schema/workflow/binary changes. Device check pending: sheet feel,
  slider, snackbar width on phone.

## 2026-12-28 vinyl disc F logo (local)
- Andrew supplied the FORGE F logo image (lime F on black) for the
  rest-timer vinyl disc; notification access confirmed working.
- Binary PNG cannot go through the connector, so the mark is traced
  as a vector polygon in lib/core/forge_logo.dart (12 vertices
  scanned from the source image, lime #BBE95D sampled from it,
  624x602 aspect; ~97% mask overlap with the source). Shape
  unchanged, reusable at any size.
- Disc label: album art when available; otherwise black label with
  the lime F (replaces the lime label + music-note icon).
- Verification: format/analyze/test below; not pushed/committed,
  no schema/workflow/binary changes.

## 2026-12-28 autonomous improvement round (local)
- Andrew: "那你繼續找幾個東西做，做好了跟我講". Six improvements:
  1. Finish summary warns about unfinished sets (names + count) with
     honest Keep training / Finish anyway buttons; all-done unchanged.
  2. Exercise picker ranks recent exercises by recency above
     favorites (search prefix still first).
  3. Progress PR list gets search + sort (heaviest/latest/name) when
     4+ PRs; hero/rank hidden while searching; fixed 320px/1.6x PR
     row overflow.
  4. Workout history month headers with real sessions/minutes.
  5. Settings search (bilingual keywords, incl. sub-page items;
     jumps to page or scrolls to row) + About section making the
     version/update tile findable; plainer row subtitles.
  6. Empty states vertically centered with consistent CTA sizes.
- Verification: format/analyze/test below; not pushed/committed, no
  schema/workflow/binary changes.

## 2026-12-28 Greg Plitt quotes (local)
- Andrew asked for Greg Plitt lines that appear often, can be read
  aloud, and can be turned on/off in Settings; Codex will optimize
  the code afterwards, so structure is kept plain and commented.
- 20 short lines widely attributed to Plitt in
  lib/features/quotes/greg_plitt_quotes.dart; generic sayings that
  circulate under his name but belong to others (e.g. "The road to
  success is always under construction") deliberately excluded.
- Today card under the header (daily rotation, tap/speaker reads it,
  refresh shows another) and a one-line version in the expanded rest
  timer (different seed, speaker button). Expanded rest controls now
  scroll within a max height so small screens/large text don't
  overflow.
- Speech: flutter_tts system voice, en-US, pitch 0.75, rate 0.45 —
  device voice, not Plitt's and not Miku's. QuoteSpeaker interface
  is injectable for tests; failures are silent (quote stays visible).
- Settings > Appearance > Motivation: "Greg Plitt quotes" (default
  on) and "Read quotes aloud automatically" (default off; speaks
  once per launch on Today and once when a rest starts). Settings
  search finds them (greg/plitt/名言/朗讀).
- Verification: dart format clean, flutter analyze no issues,
  flutter test 331/331 passed (326 baseline + 5 new). Not
  pushed/committed; no schema/workflow/binary changes. Native TTS
  on device and web speech still need Andrew's check.

## 2026-12-28 quotes removed + five improvements (local)
- Andrew: remove the Greg Plitt quotes, back to previous version,
  then find five things to improve. Quotes removed whole: Today
  card, rest-timer line, Settings toggles + search entry,
  flutter_tts dependency; the three lib/features/quotes files and
  their test are stubs (connector cannot push deletions).
- Five improvements:
  1. Repeat a past workout from history detail (exercises + sets
     copied unchecked; RPE/notes not carried; archived skipped).
  2. Workout history search by workout/note/exercise name (EN/zh).
  3. Weight numbers unified (60 / 62.5, no more 60.0 kg).
  4. Today weight card: 7-day average vs previous 7 days.
  5. Nutrition week: days within ±10% of kcal target.
- Verification: format/analyze/test below; not pushed/committed,
  no schema/workflow/binary changes.

## 2026-12-29 CI test fix (local)
- CI run for 44d9b5d failed 348 passed / 2 failed while local
  reported 350/350. Reproduced locally: meal_plan_test
  regenerate/copy-last-week taps missed because restoring the
  previous font size made the section taller and
  scrollUntilVisible left the buttons off-screen. Tests now
  ensureVisible + settle before tapping. No behavior change.

## 2026-12-29 navigation bar size setting (local)
- Andrew: add a way to adjust the Navigate Bar size himself.
- Settings > Appearance, next to the glass toggle and frost
  slider: "Navigation bar size / 導覽列大小" slider, 80%-140%
  in 5% steps, default 100% (the current compact bar),
  preference `nav_bar_size`. Height, max width, icon and label
  scale together; side margins shrink as it grows so the capsule
  can actually widen on a phone. The touch slot never drops
  below 44dp, so the smallest size is narrower with smaller
  icon/label instead of untappable. The glass preview above the
  sliders follows the same scale, and the real bar updates live
  while dragging. Settings search finds it (導覽/大小/
  navigation/size).
- Tab-root lists (Today/Training/Progress/More) now derive
  bottom padding from the shell's MediaQuery padding + 20
  instead of a fixed 96, so content clears the bar at any size
  (same ~96 at the default size).
- Verification: dart format clean, flutter analyze no issues,
  TZ=UTC flutter test 351/351 passed (350 baseline + 1 new).
  Not pushed/committed; no schema/workflow/binary changes.

## 2026-12-29 autonomous batch (local)
- Andrew: no need to check the APK release, keep improving on my
  own. Six improvements across training, nutrition, Today:
  1. Save a finished workout (finish summary + history detail) as
     a program template: exercise order, working-set counts and
     rep targets kept, weights not stored, archived exercises
     skipped with a plain count, failed saves clean up the
     half-made template.
  2. Duplicate any single set (top/drop/warmup) below itself as
     an unfinished set with effort marks cleared, with Undo —
     add-set only copied the last working set before.
  3. Protein-gap one-tap top-up: when today is logged and protein
     is 15g+ short, suggest up to 3 of his own recent/frequent/
     favourite foods (8g+ protein, his usual portion), tap + to
     log with Undo, tap row to adjust portion. Hidden before any
     food is logged.
  4. Nutrition week: closest-to-target day line (kcal deviation +
     protein shortfall scoring, needs 2+ logged days and a
     target), tap to jump to that day.
  5. Today weight card expanded detail: distance to the phase
     target weight (7-day average basis preferred, stated),
     hidden without a phase or weight records; collapsed face
     unchanged, no duplication.
  6. Sleep trend: average bedtime (midnight-safe, longest segment
     per day so naps don't skew) and total shortfall across
     recorded nights only; manual-hours entries show shortfall
     without inventing a bedtime.
- Verification: format/analyze/test below; not pushed/committed,
  no schema/workflow/binary changes.
