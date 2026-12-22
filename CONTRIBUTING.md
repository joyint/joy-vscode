# Configure joy forge for item-grouped GitHub releases

Currently 'joy release publish' prints 'No forge configured; publish done.' and only pushes the tag - the GitHub release itself is produced by .github/workflows/release.yml, which writes generic install instructions. The closed items (stories, tasks, decisions, contributors) that joy collects in 'joy release record' never make it to the release page.

joy and jyn both have 'forge: github' as a top-level field in .joy/project.yaml (next to 'language: en'). With that set, 'joy release publish' creates the GitHub release directly, populated with the item list and contributors that 'joy release record' captured.

Steps:

1. Add 'forge: github' to .joy/project.yaml. Try 'joy project set forge github' first; if that subcommand does not accept 'forge' as a key (the documented set keys are name|acronym|description|language), hand-edit the file with explicit user authorization (same carve-out we used for release.version-files).
2. Update .github/workflows/release.yml: switch from 'gh release create' to 'gh release upload ${tag} ${vsix} --clobber'. The release will already exist by the time the workflow finishes (joy creates it during publish). Add a short retry loop (~5x with 3s sleep) on the upload step so the workflow does not race ahead of joy's release-creation API call.
3. Update CONTRIBUTING.md Releasing section: clarify that 'just publish' (-> joy release publish) creates the release with the item changelog; the workflow's job is to attach the VSIX asset.

Verification: tag v0.1.1 (or whichever is next), 'just release patch && just publish'. Release page should list every item closed since v0.1.0, grouped by type, with contributor counts; VSIX asset attached.

Out of scope: editing the release-notes content itself. Joy controls that.

_Implemented for item JVSC-0009-60 by the mock agent._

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
