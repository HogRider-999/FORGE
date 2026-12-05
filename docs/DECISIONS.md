# Decision log

## Timer reset target
The original duration is persisted with new timers and preserved when paused,
resumed or adjusted. Legacy timers have no reliable original duration, so reset
is unavailable until a timer is newly started.

## Home calendar
Calendar indicators use completed session start dates in the current local week.
They do not infer planned activity or include active drafts.

## V3 training empty state
The create-program action opens existing program management. Exercise counts
come from the local active library; no reference demo values are included.

## Workout exercise search
The workout picker searches the existing active library by name and equipment,
with selection still routed through the existing session snapshot operation.

## Exercise search
Search filters the existing locally loaded active exercise records by name and
equipment. No schema changes or inferred muscle classifications are introduced.

## Measurement steppers
Set dialogs use increments of 0.5 for decimal values and 1 for integer values,
with zero as a lower bound. Manually entered values remain unrestricted by step.

## Prefilling new sets
Copy values from the preceding set within the current exercise only, without
copying its completion state. Prior-session performance remains separately shown.

## Rest pause persistence
Store a paused duration alongside the existing deadline representation in the
rest timer preference. Both representations are tied to the active session.
Old deadline-only values remain readable and backup requires no schema change.

## Training program selection
The training workspace stores the selected existing program ID in preferences.
If that program has been archived, the first available program is shown. Starting
a workout still uses the repository's existing transactional snapshot.

## Android insets
Apply the system safe area to the shell body and retain the separate bottom safe
area for the capsule. The navigation occupies layout space so content can scroll
without being covered. Reduce-motion disables the selected-indicator animation.

## Android navigation checkpoint
Tab pages currently rebuild on selection because an IndexedStack kept stale
history after a completed session. Reintroduce retained tab state with explicit
cross-page refresh before claiming the navigation requirement is complete.

## 2026-12-03 — Redesign references
The redesign overrides earlier visual tokens where specified. Preserve schema 4
and stored sessions while introducing the design in incremental changes. R17
option labels are unavailable; no interpretation has been assumed.

## 2026-12-03 — Dashboard and visual defaults
Use the specified dark palette for new installations, with light, dark, and system choices retained. Render elapsed training time and completed sets from finished local sessions starting in the current local Monday–Sunday week. Rest days come from program slots. Both Home and Progress read the same weekly totals. No schema migration is required.

## 2026-12-02 — Editing completed workouts
History changes and restore share a verified on-disk safety snapshot and transaction. Draft edits and historical corrections have separate write paths. The calendar groups by the local date on which a session started. Weekly totals count completed sessions starting Monday through Sunday in the current local time zone, and sum elapsed time before rounding down to whole minutes.

## 2026-12-02: starter exercise names
The user can add eight independently authored common movements using stable IDs.
Insertion is idempotent and preserves edits and archived entries. The name is
chosen for the current English/Traditional Chinese locale at insertion time;
dynamic localized labels remain future work. No third-party assets were reused.

Confirmed product decisions: Flutter; complete fitness platform; tool-based; dashboard; minimalism; lime; dark/light/system; full Training/Analytics/Nutrition/Physique/Recovery scope except exercise demo media; all three training modes; all schedule types; modular adaptive dashboard; full backup; LAN manual + automatic sync and optional personal cloud backup; all settings/security; FORGE name; Android + Windows first, iOS Web only; adaptive desktop; autonomous Codex; all Q31 quality requirements.

## Provisional decisions for implementation
- Riverpod/Drift and precise dependency versions remain candidates until verified by Codex.
- Roadmap includes minimal portable backup in Training MVP rather than delaying all backup. Full advanced security still staged; baseline private storage mandatory.
- Q23 final wording supersedes earlier general cloud options: no mandatory account or hosted synchronization. Personal cloud archive backup optional.
- Q28 supersedes original HealthKit option: no native iOS, so HealthKit integration not promised on iPhone Web; document capability gap.
- Use target precedence and data snapshots as described in PRD; confirm behavior through tests.
- FORGE wordmark/name not trademark-cleared. Branding details, food data providers, cryptographic implementation, and LAN protocol not yet finalized.

## ADR template (append for major decisions)
Date / status / problem / options / decision / trade-offs / validation / rollback.

## 2026-12-01: initial SQLite adapter (provisional)
Status: provisional. A small typed sqlite3 adapter with an explicit schema version is used for the first persistent preference; it has reopen and future-version rejection tests. Drift remains an option if the training data model warrants generated typed queries. Reassess maintenance, licenses, Android/Windows native support and migration tests before the Foundation gate; avoid speculative abstractions. No user data migration exists yet.
