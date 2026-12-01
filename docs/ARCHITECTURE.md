# Architecture

## Decisions and provisional stack
- Flutter/Dart, single app with adaptive UI and shared business/data logic. Android + Windows primary; browser/PWA later. Native iOS not targeted.
- Feature-first, pragmatic Clean Architecture; MVVM-like presentation/controller where useful. Riverpod preferred for state/dependency wiring, Drift/SQLite preferred for native relational data. Verify actual current package/platform/toolchain compatibility before implementation; record exact versions and alternatives. Do not assume native SQLite APIs work in browsers. Select browser persistence adapter after testing persistence and migration in Safari; storage quota/eviction caveats and export fallback mandatory.
- Prefer maintained compatible packages for routing, localization, charting, file selection, notifications, media, cryptography and platform integration. Keep dependencies small; audit licenses and security; no unused dependencies. No preselected cloud backend.

## Suggested layout (adapt to actual complexity)
```
lib/
  app/             # bootstrap, routing, shell, localization wiring
  core/            # theme, units, validation, error types, common UI
  infrastructure/  # DB, migrations, platform storage and adapters
  features/
    dashboard/
    training/
      presentation/
      application/
      domain/
      data/
    nutrition/
    physique/
    recovery/
    analytics/
    settings/
    backup/
    sync/          # create only when needed
l10n/              # place according to Flutter localization configuration
 test/             # unit and widget tests
 integration_test/ # real workflow tests
 docs/
```
Create only directories needed in current milestone. Do not force every feature into four layers when simpler separation suffices. Keep domain calculations pure and testable; controllers coordinate state and use repositories; widgets do not issue direct SQL. Shared infrastructure exposes interfaces where multiple implementations actually exist. Avoid circular feature dependencies. Cross-module analytics reads documented projections, never writes source data.

## State and reliability
Single source of truth is local persisted data, not presentation state. A workout draft is persisted with atomic updates; Table/Focus/Mixed share one session controller. Debounce safe editing where appropriate, flush critical changes; do not lose completed sets when app backgrounds/crashes. Time-based rest and elapsed duration use recorded timestamps and account for pauses. Use database transactions for finish/edit/restore. Repository APIs return typed outcomes or documented exceptions. Display actionable errors and preserve prior state. Never log sensitive data in diagnostics; local logs bounded and user-exported only by request.

## Cross-platform UI
Adaptive navigation shell: compact mobile bottom bar, expanded desktop side rail/sidebar; responsive breakpoints derived from available width rather than OS labels. Keyboard focus, Tab order, shortcuts, mouse, touch, text scaling, semantic labels. Platform adapters for file picker/share, notifications, health, private media, authentication, transport. Detect capabilities and omit unavailable controls or clearly explain supported fallback. Android/Windows built and verified early; browser app served via secure origin for applicable APIs; LAN access in browsers not guaranteed.

## Data, portability and security
UUIDs, explicit schema version, snapshots, transaction boundaries and tested migrations from day one. Keep database and media in appropriate private application storage. Full backup package is versioned, checksummed and portable; use logical exports or safe consistent database snapshots, not live SQLite file copies. See DATABASE.md. Separate local records from device-local secrets. Later encryption uses vetted libraries, secure key storage, authenticated encryption for archive, proper password-based derivation, platform recovery strategy. No homemade crypto. Explicit consent for exporting private media and external lookup. LAN sync is an application protocol, not raw database replication; design after core modules using stable IDs/change tracking, conflict detection, authenticated pairing, revocation and encryption. Treat network and imported data as untrusted. Optional cloud backup only, not a required hosted service.

## Performance
Paginate long histories/libraries, index frequent queries, avoid N+1, use aggregated queries and lazy chart rendering; profile real data volumes and document measurements. Move expensive import/export/OCR work off UI where platform permits. Avoid retaining full-size photos in memory. Do not optimize speculatively at expense of MVP.

## Build and release
Pin reproducible dependencies and document installed toolchain. CI runs formatting, analyze, tests and target builds on suitable runners; Windows build on Windows with appropriate compiler. Produce APK, Windows runnable bundle/installer (later), and Web build only when verified. Do not claim signing or deployment without credentials/authorization. No remote push without user approval. Release artifacts should have version identifiers and documented checksum where feasible. Git tags only for verified milestones; label partial checkpoints as such.
