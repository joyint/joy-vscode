# Architecture

## Technology Stack

| Component | Rationale |
| --- | --- |
| TypeScript | VS Code extension API is TS-first |
| esbuild | fast CJS bundle for the extension entry |
| ESLint (flat config) with `@typescript-eslint` | linting |
| mocha + c8, `@vscode/test-cli`, Playwright | unit and component tests, end-to-end tests |
| VS Code Extension API (`engines.vscode`) | target platform |
| `@vscode/vsce` | Marketplace packaging and publish |
| `ovsx` (via `npx` in CI, optional) | Open VSX Registry publish |

Exact versions, including the Node runtime, are in `package.json`.

## Repository Structure

- `src/`: TypeScript sources. `extension.ts` is the activation entry; `joyClient.ts` wraps the `joy` CLI.
- `src/test/unit/`: unit tests, run via `mocha` against compiled output in `out-test/`.
- `src/test/component/`: component tests, same runner.
- `tests/end-to-end/`: end-to-end tests in a real VS Code (`@vscode/test-cli`, Playwright).
- `dist/`: bundled extension output (esbuild), git-ignored.
- `.vscode/`: workspace-local launch and task configuration.
- `docs/assets/`: images for the README.
- `.joy/`: Joy project state; never edited by hand.

## Data Storage

The extension stores no state of its own.

- Joy items, project metadata, members, sessions, logs: all in `.joy/`, managed by the `joy` CLI.
- Extension configuration (`joy.executablePath`, minimum required version, panel preferences): VS Code's standard `settings.json` via the configuration API.
- Passphrases and session credentials: never persisted by the extension. The passphrase is piped once to `joy auth --passphrase-stdin` and discarded. The session is held on disk by joy itself.

## Architectural Decisions

- **CLI subprocess only.** All Joy reads and writes go through `joy --json <subcommand>`. The extension parses stdout JSON. `.joy/items/` is watched only for change detection that triggers a refresh.
- **No bundled binary.** `joy` is expected on PATH. A `joy.executablePath` setting overrides PATH. A minimum version is declared in `package.json`; on activation the extension runs `joy --version` and surfaces an upgrade hint via the status bar and command palette if too old.
- **Human auth via passphrase pipe.** The status bar item opens a VS Code `InputBox` for passphrase entry and pipes the value to `joy auth --passphrase-stdin` (the upstream flag is tracked in the joy repo as `JOY-018E-21`). The session is persisted on disk by joy and used by every subsequent invocation. On session-expired errors the same `InputBox` re-appears automatically before retrying the failed command.
- **No AI delegation path.** Token-based AI auth (`joy auth --token`, `JOY_SESSION`) is out of scope; a future companion module may handle it separately.
