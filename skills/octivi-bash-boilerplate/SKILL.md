---
name: octivi-bash-boilerplate
description: >-
  Create, refactor, and migrate Bash scripts with Octivi Bash Boilerplate (OBB). Use when choosing
  an OBB template, updating OBB:BEGIN and OBB:END blocks, or checking how OBB scripts run from a
  file, standard input, or bash -c.
---

# Octivi Bash Boilerplate

Use this skill for any Bash script task that should follow OBB conventions.

Do not add any OBB header or marker blocks to a script whose only job is to invoke another command
with fixed arguments. Keep such wrappers plain and minimal unless they grow real script logic.

## Inputs Required

- Script intent and lifecycle (throwaway helper vs maintained CLI).
- Supported invocation modes (script file, stdin, `bash -c`, or loading with `source`).
- CLI contract: required/optional flags, positional args, env vars.
- Output contract: stdout/stderr format, exit codes.
- Side effects: files, network, permissions, cleanup requirements.

If any of these are missing, infer minimally and state assumptions.

## Decision Table

First decide whether the script should use OBB at all. If it is a very simple wrapper around another
command, use no OBB integration. Otherwise choose exactly one mode per script:

| Mode            | Template file             | Use when                              |
| --------------- | ------------------------- | ------------------------------------- |
| `header`        | `header-only-script`      | Strict mode and constants suffice     |
| `full-source`   | `full-obb-script-source`  | An external OBB library is available  |
| `full-embedded` | `full-obb-script-embedded` | Self-contained delivery is required   |

## Execution Steps

1. Read `references/workflow.md` and apply the flow for new/refactor/migration.
2. If the script is only a thin wrapper that calls another command with predefined arguments, stop
   before adding any OBB header or marker blocks.
3. Copy the chosen file from this skill's `assets/templates/` directory, as shown in the workflow.
4. Implement business logic outside OBB marker blocks. The header and full-source variants call
   `main "$@"` explicitly. The full-embedded block invokes it automatically on direct execution.
   For full-source, set `OBB_PATH` to a readable regular library file.
5. If a marker block is unpopulated or stale, run: `octivi-bash-boilerplate-update <script>`.
6. Run quality gates from `references/checklist.md` and resolve all required failures.

## Output Contract

The final response must include:

- Selected mode and short rationale.
- What changed (CLI, behavior, compatibility expectations).
- Commands executed for validation.
- Residual risks and follow-up actions, if any.

## Template Source Of Truth

- Canonical OBB scripts live at repository root:
  - `octivi-bash-boilerplate`
  - `octivi-bash-boilerplate-header`
  - `octivi-bash-boilerplate-update`
- Do not edit `assets/templates/*` marker payloads manually; refresh in the OBB repository with:
  `./octivi-bash-boilerplate-update -- skills/octivi-bash-boilerplate/assets/templates/{header-only-script,full-obb-script-source,full-obb-script-embedded}`.
- In the OBB repository, validate marker copies with `./tests/check-embedded-obb` and template
  versions with the same checker. Run `./tests/validate-skills` to exercise the templates.
- Repository test cases and helpers live under `tests/cases/` and `tests/lib/`. Update the header
  in `tests/run` using the regular updater.

## Reference Loading Strategy

- Primary workflow: `references/workflow.md`.
- Final gate and pass/fail rules: `references/checklist.md`.

## Non-negotiable rules

- Keep marker syntax exact: `# >>> OBB:BEGIN variant=header|full` and `# <<< OBB:END`.
- Do not add OBB headers or marker blocks to trivial wrapper scripts that only execute another
  command with fixed arguments.
- Keep all business logic outside OBB marker blocks.
- For full embedded mode, keep `variant=full` marker block at end of script.
- Never source `octivi-bash-boilerplate-header` as a library file.
- Use one template variant per script and avoid mixing integration styles.
