# FORGE

## Current development checkpoint

The application currently provides an appearance screen, a partial custom
exercise library, and experimental local backup and restore. It does not yet
provide workout recording and is not a complete training app.

With Flutter 3.50.1 on PATH, run `flutter pub get`, `flutter test`, and
`flutter run -d <android-device-id>`. `flutter build apk --release` builds an
APK; the current Android release configuration uses the debug signing key and
is for local testing only. Local data is stored in the app-private support
directory and is not encrypted. Backup and restore have emulator and automated
tests but have not been verified on a physical device; retain independent copies.
See [backup format and limitations](docs/BACKUP.md).

A planned local-first, user-controlled fitness management app for Android and Windows, with responsive Web for iPhone later. This package contains requirements, not an implemented app.

## Start development
Extract the contents into a new project directory, not the old LIFT repository. Open Codex in that directory and provide the prompt in `START_CODEX.md`. `AGENTS.md` defines the operating rules; `docs/ROADMAP.md` defines the implementation order. Codex must inspect the environment first and document the actual build/setup commands after initialization.

## Specification index
- `AGENTS.md` — autonomous agent instructions and engineering constraints.
- `START_CODEX.md` — initial prompt.
- `docs/PRD.md` — complete agreed feature scope.
- `docs/ROADMAP.md` — milestones, priorities and acceptance gates.
- `docs/ARCHITECTURE.md` — technical direction, provisional stack.
- `docs/DATABASE.md` — conceptual schema, migrations, backup semantics.
- `docs/DESIGN_SYSTEM.md` — UI, themes, layout and accessibility.
- `docs/TESTING.md` — test matrix and release checks.
- `docs/DECISIONS.md` — decisions and outstanding technical choices.
- `docs/PROGRESS.md` and `CHANGELOG.md` — development records.

Reference only: https://github.com/HogRider-999/LIFT. No code reuse or continuation.
