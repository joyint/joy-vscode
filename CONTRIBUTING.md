# Contributing

## Workflow

Every change belongs to a Joy item of this project (acronym JVSC): `joy start <ID>`, work on a branch, `just check`, commit with the item id, pull request to `main`, `joy close <ID>` after the work is committed.

## Coding Conventions

**Comments explain function.** A comment says what the code does where the code does not show it, as briefly as possible. History, reasons for decisions, dates, names and Joy item ids do not belong there; `git blame` leads to the item. `just check` enforces this for ids, names and dates. No Joy item id in text a user sees.

TypeScript, strict mode. ESLint flat config (`eslint.config.mjs`) with `@typescript-eslint`, `.editorconfig` for whitespace.

## Development setup

```sh
just install           # npm ci
just check             # typecheck, lint, unit and component tests with coverage
just build             # bundle dist/extension.js via esbuild and package the VSIX into package/
just package           # package the VSIX into package/
```

Open the repo in VS Code and press `F5` to launch an Extension Development Host with the extension loaded.

## Testing

There are three kinds of tests and they are never mixed.

- **Unit tests** check small things: a function, a module, a single graphical
  component. They need NO INFRASTRUCTURE.
- **Component tests** check the interfaces of the product, without a graphical
  surface. Whatever lies beyond the interface is a mock that lives in test
  code. They need NO INFRASTRUCTURE.
- **End-to-end tests** act as the user and check the product complete, exactly
  as the customer has it. Only they may need infrastructure: a database, a
  container, a started server, the network, a third-party service, a built
  binary, a browser or a display.

A test that needs any of it is an end-to-end test and drives the real
product from outside. A unit or component test never skips; an end-to-end
test fails when its environment is missing. Every test recipe runs as an invented person: a home of its own, none of your accounts, keys or settings, and forge tokens that are none. A test that needs a repository or a forge runs against a stand-in at an invented address, never a real one. Test code never ships. Mocks, fakes and fixtures live
in test code only, and product code has no switch, flag or path that exists
for tests. A demo is not a test and a test is not a demo.

| Command | Runs |
|---|---|
| `just check` | format check, lint, the static guards, the unit and component tests |
| `just test-units` | the unit tests |
| `just test-components` | the component tests |
| `just test` | unit and component tests, with the coverage statistics |
| `just test-end-to-end [group]` | the end-to-end tests: all, or one group |

**Workflow.** Three depths, each for its moment. While you iterate, run
`just check`: it is fast, needs no infrastructure and is the gate before every
push. The development workflow below says when the rest must be green.

**In this repository** `just check` runs the typecheck, ESLint and `just test`;
it has no skip and no `--force`. Unit tests are
`src/test/unit/*.unit.test.ts`, component tests
`src/test/component/*.component.test.ts`, both run by mocha on the compiled
output with coverage from c8; the component test drives `JoyClient` against a
fake `joy` script written into a temporary directory. A name filter narrows
`just test-units` and `just test-components`. `just test-end-to-end` has no
groups; it runs two parts from `tests/end-to-end/`, which sit outside `src/`
so the unit compile never contains them:

| Part | Needs |
|---|---|
| `extension-host/` | a real VS Code through `@vscode/test-cli` (downloaded on first run), a display |
| `user/` | Playwright driving a real VS Code against projects the real `joy` builds (`JOY_BIN`, default the `joy` on PATH), a display |

Without a display run `just test-end-to-end` under `xvfb-run`. This repository
has no CI workflow for pull requests.

## Development workflow

### Branching model

`main` is always the newest state; every change arrives in it by pull request. A branch `integration` marks the commit that is being validated before a release; nobody commits on it, and it only moves forward. Releases are cut from it (see "Releasing" below).

### Release process

Each test depth has its moment:

- **While you work.** `just check` (typecheck, ESLint, unit and component tests) is the gate before every push.
- **Pull request.** This repository has no CI workflow for pull requests, so `just check` on your machine is the check.
- **Before validation.** The complete end-to-end chain (`just test-end-to-end`, run under `xvfb-run` without a display) must be green before anything is handed on for validation by people, so validation never finds what an end-to-end test would have shown. Validation happens on the maintainers' integration environment, together with the other Joyint products.
- **Nightly.** The maintainers' nightly run executes the end-to-end tests on `main` every night and answers whether a release would be possible right now.
- **Release.** Only from a validated state. The extension is released on its own; see "Releasing" below.
- **Hotfix (exception).** A precise fix into a validated, tested state may be released after `just check` alone.

## Releasing

Releases are cut from the branch `integration`: the state that passed every automated test and was validated. `main` may be ahead of it.

1. `git switch integration && git pull --ff-only`
2. `just release minor --dry-run` (or `patch`, `major`; a prerelease as a second word: `just release minor rc1`): only the overview, the old and the new version and the closed items the release holds. It changes nothing.
   `just release minor --test-run` goes further: it takes every step here, publishes nothing and puts the checkout back as it was.
3. `just release minor`: shows the same overview, asks once and does exactly that. It tests nothing and updates no third-party dependency. It commits joy's generated files (`.joy/`), writes the new version into the version files, records the release and tags it, pushes `integration` and the tag, creates the release on the forge. A release is made of closed items: without any since the last one there is none.
   `just release minor --force` asks nothing. Until the release is recorded, a failure puts the checkout back.
4. The tag starts the release workflow described below.
5. Once that build is green: `just distribute`. It shows which version goes to which channel and what is not possible yet, asks for each one and starts only what is confirmed: the VS Code Marketplace and Open VSX (each a run of `.github/workflows/distribute.yml`). `--dry-run` only shows, `just distribute <version>` names an older version; a channel that has a newer one refuses it. A red build blocks every channel. A prerelease stays on the GitHub Release.
6. After the release: merge `integration` into `main` with a merge commit, then update the third-party dependencies on `main`, committed only when `just check` stays green.

**A step failed.** Put the cause right and run `just release` again: a tagged commit is only published again. Run `just distribute` again as well: a channel that was served is not offered again. `just release` stops with one line when the checkout is not on `integration`, when `origin` has no `integration`, or when the local `integration` is behind `origin/integration`.

**Fixes during validation** branch off `integration` and are merged into `main` with a merge commit, never squashed. Every release draws a new version, a hotfix too.

**Tests.** `just test-end-to-end release` runs `just release` and `just distribute` against a local `origin`, with joy, cargo, gh and crates.io stood in. Only a real release shows the forge, the tag build and the runs of `distribute.yml`.

The pushed tag triggers the [Release workflow](.github/workflows/release.yml), which runs `npm run check` on GitHub Actions, packages the extension with `vsce`, and attaches the `.vsix` and its `SHA256SUMS` to the GitHub Release, creating the release when it does not exist yet. The [Distribute workflow](.github/workflows/distribute.yml) uploads exactly that `.vsix`, to the VS Code Marketplace with the `VSCE_PAT` secret and to Open VSX with `OVSX_PAT`. The Release workflow also runs `npm version --allow-same-version` as a safety net in case the tag and `package.json` ever drift.

## Commit Messages

Conventional commits: `type(scope): description [JVSC-XXXX-YY]`.

Types: `feat`, `fix`, `refactor`, `test`, `docs`, `style`, `chore`, `ci`.

A commit names its Joy item in brackets at the end. A commit without an item ends in `[no-item]`. Do not use AI tool brand names in commits, code, or documentation outside the `Co-Authored-By:` trailer.
