# Joy VS Code extension -- Task Runner
#
# Lifecycle recipes mirror the umbrella's expectations: install, check,
# release, publish. `just publish` pushes the tag; the tag push then drives
# the GitHub release and the Marketplace + Open VSX upload from CI
# (.github/workflows/release.yml).

# List recipes
default:
    @just --list

# Stage and commit Joy's own generated files (items, logs, releases)
# so the working tree is clean before release runs its check.
[private]
auto-commit:
    #!/usr/bin/env bash
    set -euo pipefail
    staged=false
    for f in .joy/items .joy/logs .joy/releases; do
        # status, not diff: a file joy writes for the first time (the log
        # of a new day) is untracked, and diff does not see it
        if [ -n "$(git status --porcelain -- "$f" 2>/dev/null)" ]; then
            git add "$f"
            staged=true
        fi
    done
    if [ "$staged" = true ]; then
        git commit --quiet -m "chore: update generated files [no-item]"
        echo "Committed pending changes."
    fi

# Install npm dependencies.
install:
    npm ci

# Check tools and deps.
doctor:
    #!/usr/bin/env bash
    red=$'\033[31m' orange=$'\033[38;5;208m' reset=$'\033[0m'
    ok()   { local v; v=$("$1" --version 2>/dev/null) && echo "  $2: $v" || echo "  $2: ok"; }
    miss() { printf "  %s%s: MISSING%s\n" "$red" "$1" "$reset"; }
    opt()  { printf "  %s%s: MISSING (%s)%s\n" "$orange" "$1" "$2" "$reset"; }
    # Warn if the active node major differs from the nearest .nvmrc (portable: nvm/fnm/asdf all read it).
    nvmrc_check() {
        local want have file
        for file in ../.nvmrc .nvmrc; do [ -f "$file" ] && { want=$(tr -d '[:space:]' <"$file"); break; }; done
        { [ -n "$want" ] && command -v node >/dev/null; } || return 0
        want=${want#v}; want=${want%%.*}
        case "$want" in ''|*[!0-9]*) return 0;; esac   # non-numeric alias (e.g. lts/jod): can't compare, skip
        have=$(node --version | sed 's/^v//;s/\..*//')
        [ "$want" = "$have" ] || printf "  %snode: v%s but .nvmrc wants %s (run 'nvm use')%s\n" "$orange" "$(node --version | sed s/^v//)" "$want" "$reset"
    }
    command -v node >/dev/null && ok node node || miss node
    nvmrc_check
    command -v npm  >/dev/null && ok npm npm   || miss npm
    test -x node_modules/.bin/tsc             && echo "  tsc (node_modules): ok" || opt "tsc (node_modules)" "run just joy-vscode install"
    command -v gh   >/dev/null && ok gh "gh (GitHub CLI)" || opt "gh" "https://cli.github.com"

# Typecheck, lint, and the unit and component tests with coverage.
check: (_clean-env "_check")

[private]
_check:
    npm run check

# Build the shippable VSIX into package/ (bundles via esbuild, then packages).
build:
    npm run build
    npm run package

# Run the unit tests (src/test/unit), optionally narrowed by a name filter.
test-units filter="":
    JOYINT_TEST_ARGS={{quote(filter)}} "{{just_executable()}}" _clean-env _test-units

[private]
_test-units:
    npm run test:units -- {{ if env("JOYINT_TEST_ARGS", "") == "" { "" } else { "--grep " + quote(env("JOYINT_TEST_ARGS", "")) } }}

# Run the component tests (src/test/component), optionally narrowed by a name filter.
test-components filter="":
    JOYINT_TEST_ARGS={{quote(filter)}} "{{just_executable()}}" _clean-env _test-components

[private]
_test-components:
    npm run test:components -- {{ if env("JOYINT_TEST_ARGS", "") == "" { "" } else { "--grep " + quote(env("JOYINT_TEST_ARGS", "")) } }}

# Unit and component tests, then the coverage statistics over both.
test: (_clean-env "_test")

[private]
_test:
    npm run test

# The end-to-end tests: group vscode (the extension in a real VS Code, in the
# extension host and driven by Playwright, against projects joy builds for
# the run; JOY_BIN picks the joy, default the one on PATH; VS Code needs a
# display, and on a machine without one, a CI runner, the run gets one from
# xvfb-run) and group release (`just release` against a local origin)
test-end-to-end *ARGS:
    JOYINT_TEST_ARGS="{{ARGS}}" "{{just_executable()}}" _clean-env _test-end-to-end

[private]
_test-end-to-end:
    #!/usr/bin/env bash
    set -euo pipefail
    cd "{{justfile_directory()}}"
    group=all
    for arg in {{env("JOYINT_TEST_ARGS", "")}}; do case "$arg" in --force) ;; *) group=$arg ;; esac; done
    case "$group" in all|vscode|release) ;;
        *) echo "unknown group: $group (all, vscode, release)" >&2; exit 1 ;;
    esac
    if [ "$group" = all ] || [ "$group" = release ]; then
        bats tests/end-to-end/release/release.bats
    fi
    if [ "$group" = all ] || [ "$group" = vscode ]; then
        if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
            npm run test:end-to-end
        else
            command -v xvfb-run >/dev/null || { echo "no display and no xvfb-run: install xvfb, or run with a display" >&2; exit 1; }
            xvfb-run -a npm run test:end-to-end
        fi
    fi

# Package the VSIX into package/ (bundle runs via the vsce prepublish hook).
package:
    npm run package

# Release the branch integration: versions, tag, push, publish (bump: patch, minor, or major; prerelease: e.g. alpha, beta, rc1; --dry-run; --force: no question)
release *ARGS:
    #!/usr/bin/env bash
    set -euo pipefail
    stop() { echo "Not releasing: $1"; exit 1; }
    bump=patch prerelease="" dry="" force=""
    for arg in {{ARGS}}; do
        case "$arg" in
            --dry-run) dry=--dry-run ;;
            --force) force=--force ;;
            patch|minor|major) bump=$arg ;;
            -*) stop "unknown flag $arg (--dry-run, --force)." ;;
            *) prerelease=$arg ;;
        esac
    done
    # --force needs a joy whose release record takes it (JOY-0303-47).
    [ -z "$force" ] || grep -q -- --force <<< "$(joy release record --help 2>/dev/null)" \
        || stop "the installed joy does not know 'joy release record --force' yet; update joy, or release without --force."
    # The release is cut from the validated state: the branch integration,
    # as origin has it. It writes the versions, records and tags them,
    # pushes and publishes, and tests nothing: that state passed every
    # test before it was handed on for validation.
    branch=$(git symbolic-ref -q --short HEAD || echo "a detached HEAD")
    [ "$branch" = integration ] \
        || stop "the checkout is on $branch, not on the branch integration (git switch integration)."
    git fetch -q origin || stop "origin cannot be reached."
    git rev-parse -q --verify refs/remotes/origin/integration >/dev/null \
        || stop "origin has no branch integration: no state has been handed on for validation."
    git merge-base --is-ancestor origin/integration HEAD \
        || stop "the local integration is behind or apart from origin/integration (git merge --ff-only origin/integration)."
    # A dry run takes every step and leaves out only what cannot be taken
    # back (push, the tag on the forge, the uploads, the forge release);
    # what it commits and tags here is taken back when it ends.
    if [ -n "$dry" ]; then
        [ -z "$(git status --porcelain)" ] || stop "a dry run starts from a clean checkout, so it can leave it as it found it."
        start=$(git rev-parse HEAD)
        tags_before=$(git tag -l)
        trap 'git reset -q --hard "$start"; LC_ALL=C comm -13 <(LC_ALL=C sort <<< "$tags_before") <(git tag -l | LC_ALL=C sort) | xargs -r git tag -d >/dev/null; echo "Dry run: the checkout is back at ${start:0:8}."' EXIT
    fi
    # Run again after a failure: a tagged HEAD is released already and is
    # only published (push, crates, forge release are idempotent).
    if tag=$(git describe --tags --exact-match HEAD 2>/dev/null); then
        echo "$tag is recorded already; publishing it."
        just publish $dry
        exit 0
    fi
    just auto-commit
    if ! command -v joy >/dev/null 2>&1 || ! [ -f ".joy/project.yaml" ]; then
        echo "No Joy project found. Use joy init to set up."
        exit 1
    fi
    if ! joy release show >/dev/null 2>&1; then
        echo "No items closed since last release."
        exit 0
    fi
    # joy release show writes a log line, absorb it before the clean check.
    just auto-commit
    if [ -n "$(git status --porcelain)" ]; then
        echo "Error: working tree is not clean."
        exit 1
    fi
    unreleased=$(git rev-parse HEAD)
    joy release bump "$bump" "$prerelease"
    joy release record "$bump" "$prerelease" $force
    # Answered no, joy records nothing and still ends well. Without the tag
    # nothing is published, and the checkout goes back to before the bump.
    if ! tag=$(git describe --tags --exact-match HEAD 2>/dev/null); then
        git reset -q --hard "$unreleased"
        stop "the release was not recorded, so nothing was published."
    fi
    echo "Tagged ${tag}; publishing it."
    just publish $dry

# Push commits + tag. The pushed tag triggers .github/workflows/release.yml,
# which builds the VSIX, creates/updates the GitHub release, and uploads to
# the VS Code Marketplace and Open VSX.
publish *ARGS:
    #!/usr/bin/env bash
    set -euo pipefail
    dry=""
    for arg in {{ARGS}}; do
        case "$arg" in
            --dry-run) dry=--dry-run ;;
            *) echo "unknown flag: $arg (--dry-run)" >&2; exit 1 ;;
        esac
    done
    if [ -n "$dry" ]; then
        echo "Dry run: would push $(git symbolic-ref -q --short HEAD) and $(git describe --tags --exact-match HEAD 2>/dev/null || echo 'no tag') to origin and create the forge release."
        exit 0
    fi
    joy release publish

# Run a recipe as an invented person, never as the one signed in here
[private]
_clean-env recipe:
    #!/usr/bin/env bash
    # No test sees the data of the person at this machine: not their home,
    # accounts, tokens, keys or settings. This recipe is byte for byte the
    # same in every Joyint justfile, keep the copies identical. The environment starts empty and gets a home of its
    # own; what comes along is named below: the tools a build needs, and
    # what the run itself was given (JOYINT_*). The invented person is
    # signed in to the forges with tokens that are none, so a test that
    # reaches a real forge is refused there and goes red. --no-dotenv: an
    # .env holds release credentials.
    set -euo pipefail
    if [ -n "${JOYINT_CLEAN_ENV:-}" ]; then exec "{{just_executable()}}" --no-dotenv "{{recipe}}"; fi
    home=$(mktemp -d)
    trap 'rm -rf "$home"' EXIT
    mkdir -p "$home/.config/gh" "$home/.config/glab-cli" "$home/.config/tea"
    printf '[user]\n\tname = Test Person\n\temail = person@example.test\n[init]\n\tdefaultBranch = main\n' > "$home/.gitconfig"
    printf 'github.com:\n    user: nobody\n    oauth_token: gho_not-a-token\n    git_protocol: https\n' > "$home/.config/gh/hosts.yml"
    printf 'hosts:\n    gitlab.com:\n        user: nobody\n        token: glpat-not-a-token\n' > "$home/.config/glab-cli/config.yml"
    printf 'logins:\n- name: codeberg\n  url: https://codeberg.org\n  user: nobody\n  token: not-a-token\n' > "$home/.config/tea/config.yml"
    cargo="${CARGO_HOME:-$HOME/.cargo}" rustup="${RUSTUP_HOME:-$HOME/.rustup}"
    # The PATH in its own order, without what lies in the person's home,
    # except where a tool of the build lies. The shell of this recipe comes
    # first: Windows has a bash of its own (WSL).
    tools=:
    for tool in cargo cargo-nextest cargo-llvm-cov just node yarn bats python3 nfpm dist winget; do
        tool=$(command -v "$tool") && tools+="$(dirname "$tool"):"
    done
    path="$(dirname "$BASH")"
    IFS=: read -ra dirs <<< "$PATH"
    for dir in "${dirs[@]}"; do
        case "$dir" in "$HOME"|"$HOME"/*) [[ "$tools" == *":$dir:"* ]] || continue ;; esac
        path+=":$dir"
    done
    env=(HOME="$home" PATH="$path" CARGO_HOME="$cargo" RUSTUP_HOME="$rustup" JOYINT_CLEAN_ENV=1
        COREPACK_ENABLE_DOWNLOAD_PROMPT=0
        PLAYWRIGHT_BROWSERS_PATH="${PLAYWRIGHT_BROWSERS_PATH:-$HOME/.cache/ms-playwright}")
    if [ "${OS:-}" = Windows_NT ]; then
        own=$(cygpath -w "$home")
        mkdir -p "$home/AppData/Local" "$home/AppData/Roaming"
        env+=(USERPROFILE="$own" LOCALAPPDATA="$own\AppData\Local" APPDATA="$own\AppData\Roaming")
    fi
    while IFS= read -r -d '' var; do
        case "${var%%=*}" in
            TERM|COLORTERM|NO_COLOR|LANG|LC_*|TZ|TMPDIR|TMP|TEMP|CI|JOYINT_*|JOY_BIN|PLAYWRIGHT_MODULE|DISPLAY|WAYLAND_DISPLAY|XAUTHORITY) env+=("$var") ;;
            CARGO_TERM_COLOR|CARGO_INCREMENTAL|CARGO_TARGET_DIR|CARGO_BUILD_*|RUSTFLAGS|RUSTC_WRAPPER|SCCACHE_*|RUNNER_TEMP|RUNNER_TOOL_CACHE|GITHUB_ACTIONS) env+=("$var") ;;
            OS|SYSTEMROOT|SystemRoot|SYSTEMDRIVE|SystemDrive|WINDIR|windir|COMSPEC|ComSpec|PATHEXT|PROCESSOR_*|NUMBER_OF_PROCESSORS|Program*|PROGRAM*|CommonProgram*|COMMONPROGRAM*|MSYS*|MINGW*) env+=("$var") ;;
        esac
    done < <(env -0)
    env -i "${env[@]}" "{{just_executable()}}" --no-dotenv "{{recipe}}"
