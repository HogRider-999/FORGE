# Decisions

## 2026-12-22 — Nutrition persistence and recognition

Keep the reference catalog separate. Migrate personal products into the backed-up preferences table with stable identifiers and snapshot existing logs. Isolate ML Kit behind conditional imports and bundle on-demand Web models. Require user review for OCR and local text matches. See [verification and limitations](NUTRITION_060.md).

## 2026-12-22 — User-confirmed Android updates

Compare the installed Android versionCode with the published android-N tag. Require the expected repository, tag, asset URL and uploaded APK. Query only public release metadata after Home appears and throttle resume checks to six hours per process. Reuse the system download manager on Android 10+ and the browser on older devices to avoid storage permissions. Android attributes the download to FORGE and requires REQUEST_INSTALL_PACKAGES to open the installer from its notification. Users choose whether to download and confirm the update in Android. No background service or fitness data transfer.

## 2026-12-22 — Direct Android updates

Keep the existing local debug certificate for sideload compatibility with 0.5.1+6. Only the master push publishing job signs the checked APK on a separate runner without checking out the repository. Verify the certificate, package and version before publishing. Preserve the workflow run counter (Android code = run number + 6) and use the signed Release asset for upgrades. Protect workflow write access and keep a separate backup of the original key.

## 2026-12-22 — Sleep belongs to the local wake date

Use wake_v3 for completed intervals, daily totals and Connect exports. Preserve UTC timestamps, active timers and existing captured dates when the current local start day differs from the stored day. An end-time edit deliberately assigns a new local wake date. On first legacy read, verify a local copy of the previous log and affected daily sleep values in the same transaction as the migration. Recompute only missing or matching automatic totals. Legacy totals carry no provenance, so identical manual and automatic values cannot be distinguished. Avoid opening migrated data with older versions.

## 2026-12-20 — Today navigation and launch icons

Today is the sole Home view. Keep previously stored dashboard preferences untouched for compatibility. Progress retains its separate Overview tab.

Use the supplied square FORGE artwork for existing platform icons. Android uses an inset foreground on black for adaptive launchers and density-specific PNGs for legacy launchers. Windows uses a multi-resolution ICO. Web uses the existing favicon and manifest paths. Application identity, signing and stored data stay unchanged.

## Training Studio and weekly nutrition

Keep the original SQLite schema, program IDs and manual nutrition baseline. Store phase snapshots, pending form fields and named meal snapshots in separately versioned preferences. Existing backups with no such keys represent an account without a plan. The latest confirmed revision for a start date determines the schedule. A revision can change future weekly targets or end the phase early. Applying a phase never updates the training schedule or infers a calorie adjustment from weight change. Use UTC calendar labels for local dates, including daylight saving transitions.

Built-in exercise translations use the original bilingual catalog and stable IDs. A user rename remains authoritative. Exercise images ship with the application. Generic equipment assets and vector symbols cover remaining movements. See EXERCISE_ICONS.md.

Keep release signing and application ID unchanged for local upgrades. GitHub runners generate a different debug key, so a CI build may be incompatible with a locally installed build. Never uninstall to fix a signature mismatch without a verified data backup.
