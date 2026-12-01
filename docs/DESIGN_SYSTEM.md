# Design system

Style: professional minimalist, not a reskin of LIFT. Default accent Lime Green. No gamified icons/characters, decorative gradients, glow, gratuitous shadows or oversized cards. Real values, clear labels, concise empty states. FORGE wordmark provisional; no final logo assets required for MVP.

| Token | Dark default | Light default (provisional, verify contrast) |
|---|---|---|
| background | #0A0A0A | #FAFAFA |
| surface | #171717 | #FFFFFF |
| border | #404040 | #D4D4D4 |
| text primary | #FAFAFA | #171717 |
| text secondary | #A3A3A3 | #525252 |
| brand accent | #A3E635 | #A3E635 |
| accent foreground | #0A0A0A | #0A0A0A |
| accent text/line | #A3E635 | #4D7C0F |

Derive accessible on-colors for user-customized accents; do not rely on color alone for state. Semantic success/warning/error tokens distinct from brand. Test contrast and text scaling. Use consistent typography, tabular numeric values where available, system sans-serif with Traditional Chinese fallback, line icons, regular spacing (proposed 4/8/12/16/24/32), restrained radius and animation. Avoid font dependencies without a need/license. Support reduced motion and high contrast.

## Navigation
Mobile default Home / Train / Nutrition / Progress, with Settings from Home and clear access to Physique/Recovery via Home/Progress and configurable navigation after integration. Desktop side navigation with implemented modules directly accessible. Hide unreleased modules, no empty tabs. Responsive layout based on window width, not device model. Dashboard uses Small 1x1, Wide 2x1, Large 2x2 where supported, expanded columns on desktop. Persist layout, allow reset, accessible reorder alternative to drag. Charts include axis labels, units, time range, accessible summaries and missing-data gaps.

## Training UI
Table: compact set / previous / load / reps / completion; tap to edit, obvious selected/current state; supports other measurement types without misleading columns. Focus: one exercise/set, large numeric input, previous performance, next/previous and clear completion. Mixed: table with expandable advanced controls. Same session across modes. Show timer unobtrusively, finish/cancel with deliberate actions and save draft. Set tags are optional details, not mandatory clutter. Keyboard shortcuts and Tab navigation on Windows; avoid keyboard covering controls on Android.

## Other modules
Nutrition: daily energy/macros, meals, add/search/custom food; distinguish consumed/planned and unknown nutrient totals. Physique: trends, measurement history, private photos and comparison. Recovery: clearly labeled subjective scales, sleep and biometrics, no score. Progress: filters, explicit statistical basis and time period. Settings: grouped Appearance, Modules, Data & Privacy, System. Export Data and Import Data easily discoverable. Every button operates or is omitted. No fixture values in production. Localization: ARB or verified standard Flutter approach, English and zh-Hant, pluralization and locale formatting; avoid concatenated translated fragments.
