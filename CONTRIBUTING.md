# Contributing

## Coding Conventions

TypeScript, strict mode. ESLint flat config (`eslint.config.mjs`) with `@typescript-eslint`, `.editorconfig` for whitespace.

## Development setup

```sh
just install           # npm ci
just check             # typecheck, lint, unit and component tests with coverage
just build             # bundle dist/extension.js via esbuild and package the VSIX into package/
just test-end-to-end   # the end-to-end tests, in a real VS Code
just package           # package the VSIX into package/
```

Open the repo in VS Code and press `F5` to launch an Extension Development Host with the extension loaded.

## Releasing

```sh
just release patch   # or minor / major
just publish
```

`just release patch` runs `joy release bump patch`, which rewrites the `version` field in `package.json`, then `joy release record`, which commits the bump and creates a `v<version>` tag locally. `just publish` runs `joy release publish`, which pushes the commit and tag.

The pushed tag triggers the [Release workflow](.github/workflows/release.yml), which runs `npm run check` on GitHub Actions, packages the extension with `vsce`, and attaches the `.vsix` and its `SHA256SUMS` to the GitHub Release, creating the release when it does not exist yet. A stable tag (`vX.Y.Z`) is then published to the VS Code Marketplace and, when the `OVSX_PAT` secret is set, to Open VSX; a pre-release tag (`vX.Y.Z-rc1`) stops at the GitHub Release. The workflow also runs `npm version --allow-same-version` as a safety net in case the tag and `package.json` ever drift.

## Commit Messages

Conventional commits: `type(scope): description [JVSC-XXXX-YY]`.

Types: `feat`, `fix`, `refactor`, `test`, `docs`, `style`, `chore`, `ci`.

A commit names its Joy item in brackets at the end. A commit without an item ends in `[no-item]`. Do not use AI tool brand names in commits, code, or documentation outside the `Co-Authored-By:` trailer.

## Testing

There are three kinds of tests and they are never mixed.

- **Unit tests** check small things: a function, a module, a single graphical
  component. They need NO INFRASTRUCTURE.
- **Component tests** check the interfaces of the product, without a graphical
  surface. Whatever lies beyond the interface is a mock that lives in test
  code. They need NO INFRASTRUCTURE.
- **End-to-end tests** act as the user and check the product complete, exactly
  as the customer has it. Only they may need infrastructure.

Infrastructure is a database, a container, a started server, the network, a
third-party service, a built binary, a browser or a display. A test that needs
any of it is an end-to-end test and drives the real product from outside. A
unit or component test never skips; an end-to-end test fails when its
environment is missing.

Test code never ships. Mocks, fakes and fixtures live in test code only, and
product code has no switch, flag or path that exists for tests. A demo is not a
test and a test is not a demo.

| Command | Runs |
|---|---|
| `just test-units` | the unit tests |
| `just test-components` | the component tests |
| `just test` | both, and prints the coverage statistics |
| `just test-end-to-end` | the end-to-end tests |
| `just check` | the static checks and `just test` |

`just check` is the gate before every push. End-to-end tests run on demand and
in the nightly CI.

Unit tests are `src/test/unit/*.unit.test.ts` and component tests are
`src/test/component/*.component.test.ts`, both run by mocha on the compiled
output with coverage from c8. The component test drives `JoyClient` against a
fake `joy` script written into a temporary directory. End-to-end tests live in
`tests/end-to-end/`: `extension-host/` runs inside a real VS Code through
`@vscode/test-cli`, `user/` is Playwright driving a real VS Code against
projects the real `joy` builds (`JOY_BIN` picks the binary; without a display
run `just test-end-to-end` under `xvfb-run`). The extension-host tests sit
beside the Playwright ones, not under `src/`, so the unit compile never
contains them.

## Branching Strategy

<!-- TBD: not yet decided. -->
