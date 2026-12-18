# Bash Quality Checklist

Mark every item before finalizing a script.

## Wrapper Exception

If a script is only a very simple wrapper that invokes another command with predefined arguments, do
not add any OBB header or marker blocks. For that case, marker-specific gates (`Q-03`, `Q-04`,
`Q-17`) are not applicable.

## Pass/Fail Gates

| ID     | Level       | Gate                    | Pass criteria                                                                                      |
| ------ | ----------- | ----------------------- | -------------------------------------------------------------------------------------------------- |
| `Q-01` | Required    | Strict mode             | `set -o errexit -o nounset -o pipefail` is enabled                                                 |
| `Q-02` | Required    | `IFS` safety            | `IFS` is restricted to newline and tab                                                             |
| `Q-03` | Required    | Marker integrity        | Marker syntax is valid and paired (`# >>> OBB:BEGIN ...` / `# <<< OBB:END`)                        |
| `Q-04` | Required    | Marker isolation        | Business logic is outside OBB marker blocks                                                        |
| `Q-05` | Required    | Quoting                 | Expansions are quoted unless intentionally unquoted                                                |
| `Q-06` | Required    | CLI parsing             | Option parsing is deterministic (`getopts` preferred; alternatives must be explicit and justified) |
| `Q-07` | Required    | Exit semantics          | Exit codes are explicit and meaningful                                                             |
| `Q-08` | Required    | Cleanup                 | `trap` cleanup exists when side effects or temp files exist                                        |
| `Q-09` | Required    | Input validation        | Required flags/args are validated early with clear errors                                          |
| `Q-10` | Required    | Error channel           | Errors are written to stderr                                                                       |
| `Q-11` | Required    | Dangerous eval          | `eval` is absent, or documented and reviewed when unavoidable                                      |
| `Q-12` | Required    | Static lint             | Script is clean under `shellcheck` (or documented why unavailable)                                 |
| `Q-13` | Recommended | Usage quality           | `usage()` documents flags, defaults, examples                                                      |
| `Q-14` | Recommended | Logging quality         | Logging functions are consistent and meaningful                                                    |
| `Q-15` | Recommended | Structure               | Direct execution calls `main` once. Sourcing the full OBB block skips its automatic call.          |
| `Q-16` | Recommended | Refactor compatibility  | Existing CLI behavior remains compatible unless change is requested                                |
| `Q-17` | Required    | Full-embedded readiness | For `full-embedded`, the `variant=full` block is populated before delivery                         |
| `Q-18` | Required    | Invocation modes        | Each supported mode preserves arguments and exit status and produces the expected output.          |
