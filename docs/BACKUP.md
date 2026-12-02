# Backup format and current limitations

The Data and privacy page exports a ZIP using the system file picker. It contains
all data in the current schema: preferences, exercises, programs, templates,
schedules, workout sessions, exercise snapshots and sets. `manifest.json` identifies format version 1,
database schema 4, creation time, modules, units and the SHA-256 hash and size of
`data.json`. The data is a logical JSON snapshot, not a copy of a live database.
The archive is **not encrypted**. A hash detects accidental corruption; it does
not authenticate the archive or protect it from deliberate modification.

Import currently supports this format for schemas 3 and 4. It previews record counts and, after explicit confirmation, replaces all
current records. It does not merge or deduplicate. Before replacement the app
creates, reads back and validates a private safety backup; it aborts if data
changes after that snapshot and rolls back if any insert fails. The latest valid
safety copy can be exported from Data and privacy and imported again. Android
app removal also removes private safety copies; export important copies to a
separate location.

Archives larger than 10 MiB, uncompressed entries larger than 20 MiB, or more
than 100,000 total records are rejected. Unknown tables or columns cause export
to fail so data is not silently omitted. ZIP entry names, types, size limits,
checksums, data types, constraints and references are checked before replacing
data. The app currently has no private media or pairing secrets to include.

Confirmed history edits and deletions use the same verified safety-copy mechanism. On Android API 37 the system picker exported eight exercises and one completed workout with a 60 kg × 8 set. After uninstalling and installing again, the empty library was verified, the ZIP was selected from Downloads, and the completed set survived restore and cold start with mobile data and Wi-Fi disabled. Physical-device, large-data and independent security review remain outstanding.
