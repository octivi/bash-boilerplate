# OBB Workflow (Canonical)

This is the canonical procedure for new scripts, refactors, and mode migrations.

## 1. Capture Contract

- Define purpose in one sentence.
- Identify how Bash receives the script and whether the script also needs stdin for data.
- Define CLI input contract: flags, args, env vars, defaults.
- Define output contract: stdout/stderr format and exit codes.
- Define side effects and cleanup strategy.

If the script only shells out to another command with fixed arguments and does not add meaningful
logic, stop here and keep it as a plain wrapper with no OBB header or marker blocks.

## 2. Choose One Integration Mode

| Mode            | Choose when                                        | Notes                                                  |
| --------------- | -------------------------------------------------- | ------------------------------------------------------ |
| `header`        | Small, straightforward scripts                     | Keep local helpers minimal and explicit                |
| `full-source`   | Medium/large scripts with reusable helpers         | Source OBB library via `OBB_PATH` or runtime discovery |
| `full-embedded` | Medium/large scripts requiring standalone delivery | Keep `variant=full` marker block at script end         |

If uncertain between full variants, prefer `full-source` during active development and
`full-embedded` for portable distribution.

This step does not apply to trivial wrappers covered above; they intentionally use no OBB
integration.

## 3. Copy Ready Template

Copy one template from the skill's `assets/templates/` directory. From a checkout of the OBB
repository, run the pair of commands for the selected mode in the following examples.

```bash
# Header
cp skills/octivi-bash-boilerplate/assets/templates/header-only-script ./hello.sh
bash ./hello.sh -n Alice

# Full-source
cp skills/octivi-bash-boilerplate/assets/templates/full-obb-script-source ./generate-source.sh
OBB_PATH="${PWD}/octivi-bash-boilerplate" bash ./generate-source.sh -o ./source.txt -v

# Full-embedded
cp skills/octivi-bash-boilerplate/assets/templates/full-obb-script-embedded ./generate-embedded.sh
bash ./generate-embedded.sh -o ./embedded.txt -v
```

Each template provides help with `-h`. For an installed skill, resolve the template path relative
to the skill directory.

When changing the root OBB sources or updater in the OBB repository, refresh the embedded blocks
using the updater, regenerate the template payloads and commit the updated copies with the changes.

```bash
./scripts/generate-skill-templates
./tests/check-embedded-obb
./tests/validate-skills
```

The embedded-block check verifies required and discovered script blocks against the root sources.
The generator's `--check` mode reports stale template paths and a regeneration command, including
the requested version when supplied.

## 4. Implement Logic Outside Markers

- Keep all business logic outside OBB marker blocks.
- Keep functions focused and side effects explicit.
- Parse options deterministically (prefer `getopts`; document alternatives if needed).
- Validate required input early and return explicit exit codes.

### Entry point and script paths

In `header` and `full-source` scripts, call `main "$@"` explicitly. In `full-embedded` scripts,
define `main` above the full block. The block calls it once on direct execution and skips the
call when loaded with `source` or `.`.

When Bash reads commands from stdin or runs `bash -c`, the header leaves `__my_name`,
`__my_dir`, and `__my_path` empty. Piping data into `bash script.sh` preserves all three.
Check `[[ -n ${__my_dir} ]]` before using `"${__my_dir}/config"` to avoid reading `/config`.
The full-source template uses an explicit `OBB_PATH` when provided, otherwise it looks up the
library in `PATH`. If the selected file is unreadable, it tries the library beside the script.
Without a script directory, set `OBB_PATH` or make the library discoverable on `PATH`.

In either full mode, `usage` reads `#/` comments from the script file. If the script also runs
without a file, pass a short fallback such as `usage 'Usage: bash -s -- [-h]'`. Without a
file or fallback, `usage` prints a diagnostic to stderr and returns 1.

## 5. Update OBB Marker Blocks

- Use: `octivi-bash-boilerplate-update ./script.sh`
- For `full-embedded`, ensure block is populated before delivery.
- Never manually edit generated OBB payload inside marker blocks.

## 6. Validate With Pass/Fail Gates

- Run `bash -n` on touched scripts.
- Run `shellcheck` where available.
- Exercise the supported invocation modes with safe test inputs. For example, compare
  `bash script.sh -h` with `bash -s -- -h < script.sh` and
  `bash -c "$(cat script.sh)" _ -h`. The `_` supplies `$0`, leaving `-h` in `$1`.
- Apply all required checks from `references/checklist.md`.
- For refactors, verify backward compatibility unless change was requested.

For work in the OBB repository, run `./tests/run`, `./tests/test_shell` and `./tests/test_yaml`
in addition to the embedded-block and template checks above. The test runner sources cases
from `tests/cases/` and helpers from `tests/lib/`. Its header can be refreshed with the updater.
The ShellCheck runner discovers scripts by their shebang and sourced files by their ShellCheck
directive. Both linters accept explicit paths or default to the current directory.

## 7. Delivery Summary

Always report:

- Selected mode and why.
- Commands run and validation result.
- Compatibility impact.
- Residual risk and follow-up items.
