# Decisions

## 2026-12-20 — Today navigation and launch icons

Today is the sole Home view. Keep previously stored dashboard preferences untouched for compatibility. Progress retains its separate Overview tab.

Use the supplied square FORGE artwork for existing platform icons. Android uses an inset foreground on black for adaptive launchers and density-specific PNGs for legacy launchers. Windows uses a multi-resolution ICO. Web uses the existing favicon and manifest paths. Application identity, signing and stored data stay unchanged.

## Training Studio and weekly nutrition

Keep the original SQLite schema, program IDs and manual nutrition baseline. Store phase snapshots, pending form fields and named meal snapshots in separately versioned preferences. Existing backups with no such keys represent an account without a plan. The latest confirmed revision for a start date determines the schedule. A revision can change future weekly targets or end the phase early. Applying a phase never updates the training schedule or infers a calorie adjustment from weight change. Use UTC calendar labels for local dates, including daylight saving transitions.

Built-in exercise translations use the original bilingual catalog and stable IDs. A user rename remains authoritative. Exercise images ship with the application. Generic equipment assets and vector symbols cover remaining movements. See EXERCISE_ICONS.md.

Keep release signing and application ID unchanged for local upgrades. GitHub runners generate a different debug key, so a CI build may be incompatible with a locally installed build. Never uninstall to fix a signature mismatch without a verified data backup.
