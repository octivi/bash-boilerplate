---
name: octivi-bash-boilerplate
description: >-
  Create, refactor, and migrate Bash scripts with Octivi Bash Boilerplate (OBB). Use when choosing
  an OBB template, updating OBB:BEGIN and OBB:END blocks, or checking how OBB scripts run from a
  file, standard input, or bash -c.
---

# Octivi Bash Boilerplate

Use this skill for new Bash scripts, refactors and OBB mode changes.

## Procedure

1. Define the script's purpose, supported invocation modes, CLI, streams, exit codes, side effects
   and cleanup. Infer missing details minimally and state assumptions.
2. Keep scripts that only invoke one command with fixed arguments as plain wrappers without OBB
   markers. For scripts with meaningful logic, choose one of the following templates.

   | Mode            | Template in `assets/templates/` | Use when                          | Entry point                                 |
   | --------------- | ------------------------------- | --------------------------------- | ------------------------------------------- |
   | `header`        | `header-only-script`            | Strict mode and constants suffice | Call `main "$@"` explicitly                 |
   | `full-source`   | `full-obb-script-source`        | An external library is available  | Source library, define and call `main "$@"` |
   | `full-embedded` | `full-obb-script-embedded`      | Standalone delivery is required   | Define `main` above the final full block    |

3. Copy the selected template from this skill's directory. The examples below use `skill_dir`
   pointing to that directory.

   ```bash
   cp "${skill_dir}/assets/templates/header-only-script" ./hello.sh
   bash ./hello.sh -n Alice

   cp "${skill_dir}/assets/templates/full-obb-script-source" ./hello-source.sh
   OBB_PATH=/path/to/octivi-bash-boilerplate bash ./hello-source.sh Alice

   cp "${skill_dir}/assets/templates/full-obb-script-embedded" ./hello-embedded.sh
   bash ./hello-embedded.sh Alice
   ```

   All three examples support `-h`. The external mode requires `OBB_PATH` pointing to a readable
   regular library file. Never source the OBB header as a library.

4. Implement logic outside OBB markers. Keep functions focused, parse options deterministically
   (prefer `getopts`), validate inputs early, and make side effects explicit. The final full block
   invokes `main "$@"` on direct execution and skips the invocation when loaded with `source` or
   `.`.
5. Preserve invocation semantics. When Bash reads commands from stdin or runs `bash -c`,
   `__my_name`, `__my_dir` and `__my_path` are empty. Piping data into a script file preserves them.
   Check `[[ -n ${__my_dir} ]]` before using paths relative to it. In full modes, `usage` reads `#/`
   comments and accepts fallback help, for example `usage 'Usage: bash -s -- [name]'`. With neither
   help comments nor fallback, it returns 1.
6. Keep markers paired (`# >>> OBB:BEGIN variant=header|full` and `# <<< OBB:END`). Refresh stale or
   empty blocks using `octivi-bash-boilerplate-update ./script.sh`. Keep business logic outside the
   blocks and the full block at the end of full-embedded scripts.
7. Apply `references/checklist.md` from this skill directory. Run `bash -n`, ShellCheck when
   available, and exercise each supported invocation mode with safe inputs. For example, compare
   `bash script.sh -h`, `bash -s -- -h < script.sh` and `bash -c "$(cat script.sh)" _ -h`.

## OBB repository maintenance

The canonical header, library and updater are in the OBB repository root. After modifying them,
refresh embedded copies using the updater. From the repository root, refresh templates and run the
checks.

```bash
./octivi-bash-boilerplate-update -- skills/octivi-bash-boilerplate/assets/templates/{header-only-script,full-obb-script-source,full-obb-script-embedded}
./tests/check-embedded-obb
./tests/validate-skills
./tests/run
./tests/test_shell
./tests/test_yaml
```

Local refresh restores the template version to `local` and updates each file individually. Inspect
the results and rerun after a failure. Include refreshed blocks with source changes. The checker
validates payloads and shared template versions. The release script stamps the version. Repository
tests live in `tests/cases/` and `tests/lib/`.

## Delivery summary

Report the selected mode and rationale, behavior and compatibility changes, validation commands and
results, and remaining risks or follow-up work.
