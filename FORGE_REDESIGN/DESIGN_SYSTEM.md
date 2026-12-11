# Soft Minimal visual system

Use centralized ThemeData/ThemeExtension and reusable components; avoid stock Material navigation appearance. Mobile references use logical dp (HTML approximates dp); desktop uses adaptive layout. Earlier visual palette retained.

| Token | Dark | Light |
|---|---|---|
| Background | #0A0A0A | #F7F7F5 |
| Surface | #171717 | #FFFFFF |
| Elevated | #202020 | #F0F0ED |
| Border | #292929 | #E1E1DD |
| Primary text | #FAFAFA | #171717 |
| Secondary | #A3A3A3 | #575757 |
| Accent action | #A3E635 | #A3E635 |
| Accent text/line | #A3E635 | #4D7C0F |
| On accent | #0A0A0A | #0A0A0A |
| Destructive | #F87171 | #B42318 |

Typography: Inter, Noto Sans TC fallback, system fallback if font unavailable; bundle appropriately licensed fonts only. Use tabular numbers for metrics. Page heading 28–30/600, section 17–19/600, body 14–16/400–500, captions 12–13, key metrics 28–32/600. Respect text scaling and localization; do not truncate critical data.
Spacing 4/8/12/16/24/32; screen horizontal 20 mobile; card padding 16; card radius 18 (16–20), button 14 (12–16), input 12. Floating capsule full radius, 12–20 dp side margin (or max width 400), bottom margin 12 above system safe area, height about 64, selected soft neutral/green tint and lime icon; no labels visually but semantics/tooltip. Keep 48dp interactive targets. Training tables compact without reducing hit targets. One subtle shadow only for elevated floating surfaces, no gradients, no decorative glass requirement. Light theme uses darker accent for small text. Use consistent Lucide-style outline icon set; Flutter built-in fitness icon acceptable fallback if actual package unsupported.

Motion: 150–250ms ease-out fade/short translate, navigation indicator sliding 220–300ms, press-scale around .97, animated expansion, check feedback, timer progress. Avoid long/blocking animations. Disable nonessential movement when OS or user requests reduced motion. Haptics optional and platform-aware. Bottom sheets safe-area + keyboard inset, scrollable, dismissible with confirmation if unsaved. Drag reorder visual elevation and accessible button fallback. Desktop keyboard focus and context menu; do not override OS shortcuts.

Responsive: <600 compact bottom navigation, 600–899 adaptive based on usable width, >=900 sidebar and multi-column workspace as a proposed breakpoint (validate actual layouts). Never hide required actions because of width. Reference HTML/screenshots depict demo data only; match hierarchy, spacing, palette and interactions rather than exact pixel copying. Do not import screenshot pixels into production UI.
