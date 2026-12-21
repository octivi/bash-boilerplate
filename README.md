# Octivi Bash Boilerplate (OBB)

[![GitHub Releases](https://img.shields.io/github/v/release/octivi/bash-boilerplate?sort=semver)](https://github.com/octivi/bash-boilerplate/releases)
[![License: MIT](https://img.shields.io/github/license/octivi/bash-boilerplate)](https://choosealicense.com/licenses/mit/)
[![Conventional Commits](https://img.shields.io/badge/Conventional%20Commits-1.0.0-yellow.svg)](https://conventionalcommits.org/)
[![Semantic Versioning](https://img.shields.io/badge/SemVer-2.0.0-blue)](https://semver.org/spec/v2.0.0.html)

> If you are writing a script that is more than 100 lines long, or that uses non-straightforward
> control flow logic, you should rewrite it in a more structured language now. --
> [Google Shell Style Guide](https://google.github.io/styleguide/shellguide.html)

## Octivi Bash Boilerplate (OBB)

Octivi Bash Boilerplate (OBB) is a lightweight starting point for Bash scripts that promotes
consistent structure and safe defaults. With ready-to-use helpers and auto-generated documentation,
it helps you ship maintainable CLI utilities faster and with fewer surprises.

This documentation describes the code in the current checkout. Downloads pinned to a release use
that release's code. See [release compatibility](#release-compatibility) for differences in earlier
versions.

## Quick start

Choose a ready-to-use template for Bash 4.4 or newer.

| Template                                                                                             | Use when                                    | Entry point                                |
| ---------------------------------------------------------------------------------------------------- | ------------------------------------------- | ------------------------------------------ |
| [header-only-script](skills/octivi-bash-boilerplate/assets/templates/header-only-script)             | Strict mode and script constants are enough | Explicit `main "$@"`                       |
| [full-obb-script-source](skills/octivi-bash-boilerplate/assets/templates/full-obb-script-source)     | An external OBB library is available        | Explicit `main "$@"`                       |
| [full-obb-script-embedded](skills/octivi-bash-boilerplate/assets/templates/full-obb-script-embedded) | The script must be self-contained           | Full block calls `main "$@"` automatically |

Run the commands for your chosen template from the repository root. Each template already contains
the required OBB blocks.

**Header only**

```bash
cp skills/octivi-bash-boilerplate/assets/templates/header-only-script ./hello.sh
bash ./hello.sh -n Alice
```

**Full with an external library**

```bash
cp skills/octivi-bash-boilerplate/assets/templates/full-obb-script-source ./generate-source.sh
OBB_PATH="${PWD}/octivi-bash-boilerplate" bash ./generate-source.sh Alice
```

Set `OBB_PATH` to a readable regular library file.

**Full with an embedded library**

```bash
cp skills/octivi-bash-boilerplate/assets/templates/full-obb-script-embedded ./generate-embedded.sh
bash ./generate-embedded.sh Alice
```

Use `-h` for help. Edit the business logic outside the generated OBB marker blocks. The
[requirements](#requirements) below describe the tools used by the library, updater and installer.

## Key features

- Enforces
  [Unofficial Bash "Strict Mode"](http://redsymbol.net/articles/unofficial-bash-strict-mode/) to
  reduce hard-to-track runtime errors
- Honors the `NO_COLOR` ([disabling colors](https://no-color.org/)) and `FORCE_COLOR` environment
  variables and supports ANSI colors out of the box
- Exposes logging helpers for uniform, readable output
- Provides `usage` in the full library to display help from inline `#/` comments on stderr
- Provides a header-only template that parses short options through
  [POSIX getopts](https://stackoverflow.com/questions/192249/how-do-i-parse-command-line-arguments-in-bash/14203146#14203146)
  for predictable CLI behavior. The script decides which options to accept and when to call `usage`.

## Requirements

- **Header and full library:** Bash 4.4 or newer. The header uses `dirname` when running a script
  file. The full library also uses `sed` when extracting help from a file.
- Spinner animation requires a controlling terminal and support for opening a process substitution
  pipe in read/write mode, as on Linux. Timing uses Bash builtins and one short-lived Bash
  subprocess per spinner.
- **Updater:** Bash 4.4 or newer, GNU coreutils (`dirname`, `cat`, `cp`, `mktemp`, `mv`, `rm`),
  `awk` and `cmp` (from diffutils), plus `sed` for help from a script file. In particular, it uses
  GNU `cp --attributes-only --preserve=mode,ownership,xattr` and `mv -T`.
- **Installer:** Bash 4.4 or newer, `cmp` (from diffutils) and GNU coreutils (`dirname`, `install`,
  `mktemp`, `rm`, `sha256sum`), including `install -T`. Installation also requires permission to
  write to `/usr/local/share`, using `sudo` when run as a non-root user.
- **Downloading releases:** `curl` with support for the download URL scheme (HTTPS for GitHub) and
  `sha256sum` for checksum verification. The updater only needs these when using `-u/--use`.

## Install

### AI agents skill

This repository is also available as a skill for AI agents.

Install it with:

```bash
npx skills add octivi/bash-boilerplate
```

### Manual

View the installer help before downloading the library, header or updater.

```bash
(set -o pipefail; curl -fsSL https://github.com/octivi/bash-boilerplate/releases/latest/download/install | bash -s -- --help)
```

Install the latest release:

```bash
(set -o pipefail; curl -fsSL https://github.com/octivi/bash-boilerplate/releases/latest/download/install | bash)
```

To install a specific release, use its installer and set `OBB_VERSION`:

```bash
release_version=2.0.0
(set -o pipefail; curl -fsSL https://github.com/octivi/bash-boilerplate/releases/download/v${release_version}/install | OBB_VERSION="${release_version}" bash)
```

The installer verifies the SHA256 checksums of all three OBB files before installing them in
`/usr/local/share` (using `sudo` if needed). Checksums downloaded from the same source verify file
integrity but do not authenticate the publisher. Both download tools compare the complete checksum
record generated by `sha256sum`, including the expected artifact name and final newline. To verify a
downloaded library manually, run the following command next to both release files.

```bash
sha256sum -c octivi-bash-boilerplate.sha256sum
```

The installer downloads all three files into a private temporary directory and checks their
checksums, non-empty contents and Bash syntax before writing any destination file. It rejects
destination paths that are symbolic links or non-regular files. It then installs each file
individually using `install -T`, with mode 0644 for the library and header and 0755 for the updater.
On success it displays the installed version and the full path to the updater.

A write failure or interruption may leave a partially installed set, and the previous copy of the
file being written may be lost. On a write failure the installer reports the affected path and a
retry command with the resolved `OBB_VERSION`. Retry after correcting the cause to install the
complete release. Run one installer at a time.

### Ansible

Install all OBB files with checksum verification:

```yaml
- name: "Install Octivi Bash Boilerplate files"
  vars:
    release_version: 2.0.0
  ansible.builtin.get_url:
    # or use releases/latest/download/... URLs if you always want the latest release
    url:
      "https://github.com/octivi/bash-boilerplate/releases/download/v{{ release_version }}/{{
      item.name }}"
    dest: "/usr/local/share/{{ item.name }}"
    owner: "root"
    group: "root"
    mode: "{{ item.mode }}"
    checksum:
      "sha256:https://github.com/octivi/bash-boilerplate/releases/download/v{{ release_version }}/{{
      item.name }}.sha256sum"
  loop:
    - { name: "octivi-bash-boilerplate", mode: "0644" }
    - { name: "octivi-bash-boilerplate-header", mode: "0644" }
    - { name: "octivi-bash-boilerplate-update", mode: "0755" }
  register: "__obb_download"
  until: __obb_download is succeeded
  retries: 5
  delay: 2
```

## Use OBB in scripts with markers

The easiest workflow is to keep OBB in a marked block and let `octivi-bash-boilerplate-update`
inject/update the content for you.

### Header variant (minimal)

The OBB header is the minimal variant containing strict mode and base constants. Place its block at
the beginning of the script and call `main "$@"` explicitly.

When Bash reads the script from standard input (`cat script | bash`) or runs it with `bash -c`,
`__my_name`, `__my_dir`, and `__my_path` are empty. When Bash reads a script file, these constants
describe the file even if the script receives piped data. Check `[[ -n ${__my_dir} ]]` before
constructing paths relative to the script directory.

```bash
#!/usr/bin/env bash

# >>> OBB:BEGIN variant=header
# <<< OBB:END

main() {
  echo "Hello from header mode"
}

main "$@"
```

Then update the marked block:

```bash
/usr/local/share/octivi-bash-boilerplate-update ./your-script
```

### Full variant (helpers + logging + checks)

Use this when you want OBB helper functions like `print`, `error`, `die`, `require_command`, etc.

Place the header first and the full OBB block at the end of the script. The full block calls
`main "$@"` automatically for a script file, standard input, or `bash -c`. Loading the block with
`source` or `.` skips that call.

```bash
#!/usr/bin/env bash
#/ Usage: your-script [OPTIONS]
#/ Options:
#/   -h, --help  Show this help
#/ Example:
#/   your-script --help

# >>> OBB:BEGIN variant=header
# <<< OBB:END

main() {
  if (( $# == 0 )); then
    print "Hello from full mode"
    return
  fi
  (( $# == 1 )) || die 2 "Expected at most one option"
  case "$1" in
    -h|--help) usage 'Usage: bash -s -- [-h|--help]' ;;
    *) die 2 "Unknown option: $1" ;;
  esac
}

# >>> OBB:BEGIN variant=full
# <<< OBB:END
```

Then update the marked block:

```bash
/usr/local/share/octivi-bash-boilerplate-update ./your-script
```

Run `cat ./your-script | bash -s -- --help` to try the example through a pipe. `usage` reads the
script's `#/` comments when a file is available and displays backslashes literally. With no help
comments or no script file it prints the optional fallback text to stderr. If no fallback was
supplied, it reports that help is unavailable and returns 1. Read errors retain the reader's exit
status.

To pin the inserted block to a specific release:

```bash
release_version=2.0.0
/usr/local/share/octivi-bash-boilerplate-update -u "${release_version}" ./your-script
```

### Full variant with an external library

Use the `full-obb-script-source` template when you can rely on a separately installed OBB library.
Copy it to your project, then point `OBB_PATH` to the library file. For an installation under
`/usr/local/share`, run:

```bash
OBB_PATH=/usr/local/share/octivi-bash-boilerplate bash ./your-script Alice
```

The template sources the library specified by `OBB_PATH` and calls `main` explicitly. The header
provides strict mode.

## Full library API

| Function               | Invocation                   | Stream        | Result                                                                |
| ---------------------- | ---------------------------- | ------------- | --------------------------------------------------------------------- |
| `usage`                | `usage [fallback_help]`      | stderr        | Help from comments or fallback text                                   |
| `now`                  | `now`                        | stdout        | ISO 8601 timestamp                                                    |
| `print`                | `print [message ...]`        | stdout        | Timestamped message                                                   |
| `error`                | `error [message ...]`        | stderr        | Red `ERROR:` message                                                  |
| `warning`              | `warning [message ...]`      | stderr        | Yellow `WARN:` message                                                |
| `ok`                   | `ok [message ...]`           | stdout        | Green `OK:` message                                                   |
| `header`               | `header [message ...]`       | stdout        | Three-line timestamped heading                                        |
| `spin`                 | `spin [spinner_name] &`      | stdout        | Spinner animation in a terminal                                       |
| `stop_spin`            | `stop_spin "$spin_pid"`      | —             | 0 on completion or SIGTERM, 2 for invalid PID, otherwise child status |
| `die`                  | `die [status] [message ...]` | stdout/stderr | Exits with explicit or previous status                                |
| `require_bash_version` | `require_bash_version 4 4`   | —             | 0 if Bash meets the requested version                                 |
| `require_command`      | `require_command name`       | —             | 0 if the command is available in PATH                                 |
| `require_root`         | `require_root`               | —             | 0 if the effective user is root                                       |
| `is_piped`             | `is_piped`                   | —             | 0 if stdout is not a terminal                                         |
| `is_sourced`           | `is_sourced`                 | —             | 0 if the call stack contains a source frame                           |
| `is_interactive`       | `is_interactive`             | —             | 0 for an interactive shell or terminal stdin                          |

With no arguments and a pipe on stdin, the logging functions read one message per input line,
including empty lines and a final line without a newline. They preserve literal text and return a
nonzero status on a write failure. The optional message passed to `die` goes to stdout for status 0
and stderr for other statuses. A logging failure preserves a nonzero exit status passed to `die`.
With status 0, a failed write becomes the exit status.

A nonempty `NO_COLOR` disables the colors used by `error`, `warning` and `ok`. When the library is
loaded, it automatically sets `NO_COLOR=1` if stdout is a pipe, file or other non-terminal
destination. A nonempty `FORCE_COLOR` takes precedence and enables colors even when `NO_COLOR` is
set.

## Update inlined OBB blocks

Use `octivi-bash-boilerplate-update` to update scripts where OBB was copy-pasted (not sourced). The
updater supports text files without NUL bytes. By default the updater reads
`octivi-bash-boilerplate` and `octivi-bash-boilerplate-header` from the directory containing the
updater itself. Invoke it by its full path when that directory is outside `PATH`, as in the
following examples.

```bash
/usr/local/share/octivi-bash-boilerplate-update ./script-a ./script-b
release_version=2.0.0
/usr/local/share/octivi-bash-boilerplate-update -u "${release_version}" ./script-a
/usr/local/share/octivi-bash-boilerplate-update ./script-with-both-blocks
```

Each BEGIN marker must contain exactly one `variant=full` or `variant=header` attribute. Use `--`
before target names beginning with a dash.

When `-u/--use` is set, the script downloads release assets and verifies their `.sha256sum`
checksums before updating any target files. This option is required when the updater itself runs
from standard input or via `bash -c` because it has no directory to search for local OBB files.

For both local and downloaded sources, the updater prepares the two blocks before changing any
target. It checks readability, nonempty contents and paired STRIP sections in the header. The local
source author is responsible for its contents. CI checks Bash syntax and library behavior. Checksums
detect corrupted downloads but cannot protect against simultaneous replacement of an asset and its
checksum.

The installer and updater take three dot-separated decimal numbers, for example `2.0.0`. Use
`OBB_RELEASE_BASE_URL` to override the updater's default release download URL. Release tags and
download URLs use the `v` prefix. Versions in CLI arguments, environment variables and markers use
`X.Y.Z`. Invalid values fail with exit status 2 before downloading or updating any files.

Up-to-date files are reported as `SKIPPED` on stdout. A file with no OBB markers is skipped with a
warning on stderr. Symbolic links are rejected. Pass the actual target file to update it.

The updater builds the replacement in one pass into a temporary file beside the target, then
compares it with the original. Unchanged files retain their inode. For changed files, it copies the
file mode (including ACLs), owner, group and extended attributes using GNU `cp` and aborts on a copy
failure. It replaces the target atomically, giving it new timestamps and a new inode. Other hard
links still refer to the original inode. Content outside marked blocks is preserved byte for byte,
including a missing final newline. The destination directory must permit creating and renaming
files.

The updater assumes a single writer per target. Edits made during an update can be lost when the
replacement is renamed. When coordinating concurrent writers, use a shared external lock (for
example, with `flock` on a separate lock file) held by every participant throughout its
read-and-write operation.

The updater writes explicit markers around embedded blocks:

```bash
# >>> OBB:BEGIN variant=full source=github version=2.0.0
...
# <<< OBB:END
```

## Release compatibility

Support for executing scripts from stdin and `bash -c`, fallback text in `usage`, literal logging
and the `stop_spin` helper are available starting with v2.0.0. Releases v1.1.0 through v1.3.0
require a script file when using the header, and their full library extracts help from that file.
Use `bash ./your-script -h` with those releases. Their spinner is stopped by killing and waiting for
its process.

In 2.x, `print`, `error`, `warning`, `ok`, `header` and the message passed to `die` join multiple
arguments with a single space, regardless of the caller's `IFS`. Each argument is printed literally,
including backslashes and percent signs. Actual newlines inside an argument are preserved. The
logging functions also print piped input literally, one message per input line.

This changes previous behavior where backslash escapes were interpreted and argument separation
could depend on `IFS`. To produce a newline intentionally, pass an actual newline, for example
`print $'first\nsecond'`, or format the message with `printf` first.

### Migrating from 1.x to 2.0.0

1. Save your scripts and any local changes in Git before upgrading. Installing 2.0.0 replaces the
   shared OBB library and can immediately affect scripts that source it. Review their calls to the
   changed functions before installing the new library.

   ```bash
   (set -o pipefail; curl -fsSL https://github.com/octivi/bash-boilerplate/releases/download/v2.0.0/install | OBB_VERSION=2.0.0 bash)
   ```

2. Review the following compatibility changes in your scripts and deployment automation.

   | Area             | What to check                                                                                                                                                                                             |
   | ---------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
   | CLI and markers  | Remove `--variant`. Each BEGIN marker must have exactly one `variant=header` or `variant=full`. Use `X.Y.Z` in CLI arguments and retain the `v` prefix in tags and URLs.                                  |
   | Downloads        | Replace the updater's `OBB_REPO` setting with the full `OBB_RELEASE_BASE_URL`. Change checksum URLs, including Ansible's, to `.sha256sum`. Preserve the full checksum record with its final newline.      |
   | Logging and help | Arguments are joined with a space and backslash escapes are literal. Use `print $'first\nsecond'` for an intentional newline. `usage` returns 1 if neither help comments nor fallback text are available. |
   | Templates        | The new full-source template requires an explicit `OBB_PATH`. Both new full templates accept a name. Refresh template blocks with the updater in place of `scripts/generate-skill-templates`.             |
   | Target files     | Pass regular text files without NUL bytes and resolve symbolic links to the intended files. Ensure a single writer per target. Replacements change the inode, so other hard links keep the old content.   |
   | Installation     | A write failure may leave a partial installation. Resolve the cause and retry the same version. See the [security policy](SECURITY.md) for support of 2.x.                                                |

3. Refresh the embedded OBB blocks in each script with the installed updater.

   ```bash
   /usr/local/share/octivi-bash-boilerplate-update -u 2.0.0 ./script.sh
   ```

   Alternatively, after installing 2.0.0, use its local sources by omitting the version option. The
   resulting blocks have `source=local version=local`.

   ```bash
   /usr/local/share/octivi-bash-boilerplate-update ./script.sh
   ```

   As a one-time migration path, the already installed 1.3.0 updater can refresh blocks from 2.0.0
   because that release provides both checksum names. Use the same command with `-u 2.0.0` before
   replacing the updater if needed. The 1.3.0 client writes `version=v2.0.0`, while the 2.x client
   writes `version=2.0.0`. Install the 2.x updater before downloading later releases. The 1.3.0
   client requires `.sha256` files, and the 2.x clients require `.sha256sum` files. Releases before
   2.0.0 and after 2.0.0 provide only their respective checksum format.

4. Inspect the changes, check the Bash syntax and run your own tests.

   ```bash
   git diff -- ./script.sh
   bash -n ./script.sh
   ```

   The updater replaces only the marked blocks. Review code outside the blocks separately, including
   the logic copied from older templates and its use of the updated library.

Security fixes are available exclusively for the 2.x series. Upgrade to the latest 2.x release after
migrating.

## Projects that use Octivi Bash Boilerplate

- [BorgBackup Wrapper](https://github.com/octivi/borg-backup-wrapper) - a wrapper around the
  deduplicating archiver [BorgBackup](https://www.borgbackup.org/) that streamlines everyday tasks
  across multiple repositories.

## How to test on a specific Bash version

Use Docker to smoke-test the full library on the minimum supported version, Bash 4.4:

```bash
docker run --rm -v "$PWD":/work:ro -w /work bash:4.4 \
  bash -ec 'source ./octivi-bash-boilerplate; print "Hello from Bash $BASH_VERSION"'
```

To exercise the full test suite, use a local Bash 4.4 installation or an isolated environment with
Bash 4.4 and GNU coreutils, Git, curl, awk, sed, grep, diffutils, tar, findutils, and `script` and
`setsid` from util-linux. Put the directory containing the Bash 4.4 executable first in `PATH` so
that child scripts using `#!/usr/bin/env bash` also run with Bash 4.4. For example, with Bash 4.4
installed in `/opt/bash-4.4/bin`, run from the project root:

```bash
(
  set -e
  export PATH="/opt/bash-4.4/bin:${PATH}"
  bash --version
  bash -c '[[ ${BASH_VERSINFO[0]} == 4 && ${BASH_VERSINFO[1]} == 4 ]]'
  ./tests/run
  ./tests/check-embedded-obb
  ./tests/validate-skills
)
```

Repeat the three test commands with your normal Bash executable first in `PATH` and record its
version with `bash --version`.

Bash 3.2 is below the supported minimum. The following command tests that the full library rejects
it with a nonzero exit status:

```bash
docker run --rm -v "$PWD":/work:ro -w /work bash:3.2 \
  bash -ec 'source ./octivi-bash-boilerplate'
```

## Other resources

[Awesome Bash - A curated list of delightful Bash scripts and resources](https://github.com/awesome-lists/awesome-bash)

### Style guides

- [Google Shell Style Guide](https://google.github.io/styleguide/shellguide.html)
- [Bash FAQ](https://mywiki.wooledge.org/BashFAQ)
- [Pure Bash Bible](https://github.com/dylanaraps/pure-bash-bible)
- [Unix shell script tactics — best practices style guide](https://github.com/SixArm/unix-shell-script-tactics)
- [Shell Scripts Matter](https://dev.to/thiht/shell-scripts-matter)
- [Bash tips: Colors and formatting](https://misc.flogisoft.com/bash/tip_colors_and_formatting)

### Boilerplates

- [BASH3 Boilerplate (b3bp)](https://bash3boilerplate.sh/)
- <https://github.com/xwmx/bash-boilerplate>
- <https://github.com/oxyc/bash-boilerplate>
- <https://github.com/ralish/bash-script-template>
- <https://github.com/andrei-pavel/bash-boilerplate>

### Tools

- [ShellCheck](https://www.shellcheck.net/)
- [Shellharden](https://github.com/anordal/shellharden)

## Updating skill templates

When changing the OBB sources or updater, regenerate the skill templates locally and include the
updated templates in the same commit.

```bash
./octivi-bash-boilerplate-update -- skills/octivi-bash-boilerplate/assets/templates/{header-only-script,full-obb-script-source,full-obb-script-embedded}
./tests/check-embedded-obb
./tests/validate-skills
```

Local refresh restores version `local` and replaces each changed template atomically. If a refresh
fails, inspect the results and rerun the command. The [Tests workflow](.github/workflows/tests.yml)
checks template freshness and consistent versions on branch pushes and pull requests. On release
tags, the embedded-block check also requires the exact release version. The embedded-block check
verifies required headers and full blocks in repository scripts and templates against the root
sources. It discovers new Bash scripts using the OBB convention of a header in the opening comment
preamble and a full block at the end of the script, optionally followed by the template's
`is_sourced` guard. Repository scripts use the `local` version, and all four template markers must
share a version. The checker reads repository files without executing them and ignores documentation
and data under `tests/fixtures/`. Test cases live in `tests/cases/`, so `tests/run` can be updated
like any other script containing an OBB header.

## Developer tools

Install the pinned development tools with [mise](https://mise.jdx.dev/).

```bash
mise install
```

`mise install` also installs the [Lefthook](https://lefthook.dev/) Git hooks for the repository,
including linked worktrees. The pre-commit hook runs all linters, and the pre-push hook runs all
linters and functional tests. Keep `mise` on your `PATH` when running Git.

Run the same checks as GitHub Actions manually:

```bash
mise run lint
mise run test
mise run check
```

The linters default to the current directory and accept explicit paths, such as
`./tests/test_shell skills/octivi-bash-boilerplate` and `./tests/test_yaml .github/workflows`.

## Dependency updates

Development tools are pinned in `mise.toml`. The
[mise-upgrade workflow](.github/workflows/mise-upgrade.yml) checks for updates weekly and opens a
pull request with updated pins. Dependabot checks GitHub Actions weekly.

## Releasing

Release tags must use the stable `vX.Y.Z` format, with non-negative integers and no leading zeros
(for example, `v1.3.0` or `v0.1.0`). Prerelease and build metadata suffixes are rejected.

Start on `main` with the commits you want to release. Add a dated entry at the top of
[CHANGELOG.md](CHANGELOG.md) using the version without the `v` prefix. For tag `v1.4.0`, use
`## [1.4.0] - YYYY-MM-DD`, replace `YYYY-MM-DD` with the release date, and add this link reference
at the end of the changelog.

```markdown
[1.4.0]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.4.0
```

Commit or set aside changes to other files, then run the release script with the tag you want to
publish.

```bash
./scripts/release v1.4.0
```

The script first checks that the changelog starts with a unique, dated release entry matching the
requested tag, containing release notes and defining exactly one visible, correct release link. Use
`./scripts/release --check-changelog v1.4.0` to validate the entry independently. The script updates
the release versions in the README examples, stamps the version in the skill templates' OBB markers,
formats README and changelog using `scripts/prettify`, and records those updates in a single release
commit, `chore: release v1.4.0`. It creates an annotated tag on that commit and pushes `main` and
the tag to `origin` atomically. If formatting, committing, tagging or pushing fails, resolve the
error and rerun the same command. The script accepts pending generated updates for that tag and
reuses an existing release commit or annotated tag when possible. Retry with an existing tag from a
clean working tree with matching release commit subject, README examples and template versions. When
retrying after a failed commit, template changes must consist only of version stamps applied to
current templates from `HEAD`. Other changes to the README or templates must be committed or set
aside first.

The tag push starts the [Release workflow](.github/workflows/release.yml). It runs the
[Tests workflow](.github/workflows/tests.yml) on the tagged commit, including template validation,
and checks the tag and changelog using the same rules as the release script, including for tags
pushed manually. These checks must succeed before it generates the release notes and publishes the
release. The push to `main` can trigger its own checks in parallel.

Verify that the [GitHub release](https://github.com/octivi/bash-boilerplate/releases) includes the
changelog notes, installation instructions, the `install` installer, and these three files, each
with a corresponding `.sha256sum` checksum file.

- `octivi-bash-boilerplate`
- `octivi-bash-boilerplate-header`
- `octivi-bash-boilerplate-update`

## License

All content is provided under the terms of [The MIT License](LICENSE).
