# shellcheck shell=bash
# Variables are supplied by tests/run and the shared helpers.
# shellcheck disable=SC2154
# SPDX-FileCopyrightText: 2026  IMAGIN sp. z o.o.
# SPDX-FileContributor: Marcin Engelmann <mengelmann@octivi.com>
# SPDX-License-Identifier: MIT
#
# Part of the Octivi Bash Boilerplate (OBB) project (https://github.com/octivi/bash-boilerplate)
# Maintained by Octivi's DevOps team (https://octivi.com/devops)

test_header_directory_resolution() {
  local tmp="${TEST_DIR}" script_path expected
  mkdir -p "${tmp}/work/-scripts with spaces" "${tmp}/search/-scripts with spaces"
  cp "${OBB_HEADER_TEMPLATE}" "${tmp}/work/-scripts with spaces/-my script"
  cat <<'EOF' >> "${tmp}/work/-scripts with spaces/-my script"
printf 'name=%s\ndir=%s\npath=%s\nargs=%s\n' "${__my_name}" "${__my_dir}" "${__my_path}" "${__my_args}"
EOF
  expected=$'name=-my script\ndir='"${tmp}/work/-scripts with spaces"$'\npath='"${tmp}/work/-scripts with spaces/-my script"$'\nargs=one two words'

  (
    cd -- "${tmp}/work"
    for script_path in '-scripts with spaces/-my script' './-scripts with spaces/-my script' "${tmp}/work/-scripts with spaces/-my script"; do
      run_and_capture env CDPATH="${tmp}/search:." bash -- "${script_path}" one 'two words'
      assert_status 0
      assert_equal "${CAPTURED_STDOUT}" "${expected}"
      assert_equal "${CAPTURED_STDERR}" ''
    done
    cd -- '-scripts with spaces'
    run_and_capture env CDPATH="${tmp}/search:." bash -- '-my script' one 'two words'
    assert_status 0
    assert_equal "${CAPTURED_STDOUT}" "${expected}"
    assert_equal "${CAPTURED_STDERR}" ''
    run_and_capture env CDPATH="${tmp}/search:." bash -c 'source "$1" one "two words"' _ './-my script'
    assert_status 0
    assert_equal "${CAPTURED_STDOUT}" "${expected}"
    assert_equal "${CAPTURED_STDERR}" ''
  )
}

test_header_from_stdin() {
  local tmp="${TEST_DIR}"
  local probe=''
  cp "${OBB_HEADER_TEMPLATE}" "${tmp}/probe"
  cat <<'EOF' >> "${tmp}/probe"
for constant in __my_name __my_dir __my_path __my_args; do
  declaration="$(declare -p "${constant}")"
  [[ ${declaration} == 'declare -r '* ]]
done
printf 'name=%s\ndir=%s\npath=%s\nargs=%s\n' "${__my_name}" "${__my_dir}" "${__my_path}" "${__my_args}"
EOF

  run_and_capture bash < "${tmp}/probe"
  assert_status "0"
  assert_equal "${CAPTURED_STDOUT}" $'name=\ndir=\npath=\nargs='
  assert_equal "${CAPTURED_STDERR}" ''

  run_and_capture bash -o pipefail -c 'cat "$1" | bash' _ "${tmp}/probe"
  assert_status "0"
  assert_equal "${CAPTURED_STDOUT}" $'name=\ndir=\npath=\nargs='
  assert_equal "${CAPTURED_STDERR}" ''

  run_and_capture bash -s -- one 'two words' < "${tmp}/probe"
  assert_status "0"
  assert_equal "${CAPTURED_STDOUT}" $'name=\ndir=\npath=\nargs=one two words'
  assert_equal "${CAPTURED_STDERR}" ''

  # A script with piped input still has a source file.
  run_and_capture bash -o pipefail -c 'printf "data\n" | bash "$1"' _ "${tmp}/probe"
  assert_status "0"
  assert_equal "${CAPTURED_STDOUT}" $'name=probe\ndir='"${tmp}"$'\npath='"${tmp}/probe"$'\nargs='
  assert_equal "${CAPTURED_STDERR}" ''

  # bash -c has no source file but does not read commands from stdin.
  probe="$(cat "${tmp}/probe")"
  run_and_capture bash -c "${probe}"
  assert_status "0"
  assert_equal "${CAPTURED_STDOUT}" $'name=\ndir=\npath=\nargs='
  assert_equal "${CAPTURED_STDERR}" ''
}

test_full_entrypoint() {
  local tmp="${TEST_DIR}"
  local probe=''
  local expected_main=$'main: <two words>\nmain: <>\nmain: <three>\n'
  cat "${OBB_HEADER_TEMPLATE}" > "${tmp}/probe"
  cat <<'EOF' >> "${tmp}/probe"
#/No space
#/ path C:\cache
#/
#/  indented
#/ literal\n and 100%
#/ last line
main() {
  case ${1:-} in
    -h) usage 'Help without a file' ;;
    --no-fallback) usage ;;
    *) printf 'main: <%s>\n' "$@"; return 42 ;;
  esac
}
EOF
  cp "${tmp}/probe" "${tmp}/source-probe"
  cat <<'EOF' >> "${tmp}/source-probe"
source "${OBB_PATH}"
printf 'loaded\n'
main "$@"
EOF
  cat "${OBB_FULL_TEMPLATE}" >> "${tmp}/probe"

  assert_process_output 42 "${expected_main}" '' \
    bash "${tmp}/probe" 'two words' '' three
  assert_process_output 42 "${expected_main}" '' \
    bash -o pipefail -c 'cat "$1" | bash -s -- "two words" "" three' _ "${tmp}/probe"

  probe="$(cat "${tmp}/probe")"
  assert_process_output 42 "${expected_main}" '' \
    bash -c "${probe}" _ 'two words' '' three

  # Neither spelling of source should invoke main, even with arguments.
  assert_process_output 0 $'loaded\n' '' \
    bash -c 'source "$0" "source argument"; printf "loaded\n"' "${tmp}/probe"
  assert_process_output 0 $'loaded\n' '' \
    bash -c '. "$0" "source argument"; printf "loaded\n"' "${tmp}/probe"

  # With an external library the script calls main explicitly, once after sourcing.
  cp "${OBB_FULL_TEMPLATE}" "${tmp}/library with spaces"
  assert_process_output 42 $'loaded\n'"${expected_main}" '' \
    env OBB_PATH="${tmp}/library with spaces" bash "${tmp}/source-probe" 'two words' '' three

  assert_process_output 0 '' $'No space\npath C:\\cache\n\n indented\nliteral\\n and 100%\nlast line\n' \
    bash "${tmp}/probe" -h
  assert_process_output 0 '' $'Help without a file\n' \
    bash -s -- -h < "${tmp}/probe"
  assert_process_output 1 '' $'Help unavailable: no help comments or fallback.\n' \
    bash -s -- --no-fallback < "${tmp}/probe"

  printf '#!/usr/bin/env bash\n' > "${tmp}/no-help"
  assert_process_output 0 '' $'fallback\n' bash -c 'source "$1"; __my_path="$2"; usage fallback' _     "${OBB_FULL_TEMPLATE}" "${tmp}/no-help"
  assert_process_output 1 '' $'Help unavailable: no help comments or fallback.\n'     bash -c 'source "$1"; __my_path="$2"; usage' _ "${OBB_FULL_TEMPLATE}" "${tmp}/no-help"

  # A nonempty path that does not exist is a read error, even with fallback help.
  run_and_capture bash -c 'source "$1"; __my_path="$2"; usage fallback' _ \
    "${OBB_FULL_TEMPLATE}" "${tmp}/missing script"
  assert_status 2
  assert_equal "${CAPTURED_STDOUT}" ''
  assert_str_contains "${CAPTURED_STDERR}" "${tmp}/missing script"
}

test_readme_examples() {
  local tmp="${TEST_DIR}" option='' failure=''

  # Extract the runnable scripts, leaving unrelated Bash command examples alone.
  awk -v dir="${tmp}" '
    /^### / { variant = "" }
    /^### Header variant \(/ { variant = "header" }
    /^### Full variant \(/ { variant = "full" }
    /^```bash$/ { code = 1; next }
    /^```$/ { if (script) variant = ""; code = script = 0; next }
    variant && code && /^#!\/usr\/bin\/env bash$/ { script = 1 }
    script { print > (dir "/" variant ".sh") }
  ' "${__my_dir}/../README.md"
  "${UPDATE_OBB}" "${tmp}/header.sh" "${tmp}/full.sh"

  assert_process_output 0 $'Hello from header mode\n' '' bash "${tmp}/header.sh"

  run_and_capture bash "${tmp}/full.sh"
  assert_status 0
  assert_equal "${CAPTURED_STDOUT#* }" 'Hello from full mode'
  assert_equal "${CAPTURED_STDERR}" ''

  for option in -h --help; do
    run_and_capture bash "${tmp}/full.sh" "${option}"
    assert_status 0
    assert_equal "${CAPTURED_STDOUT}" ''
    assert_str_contains "${CAPTURED_STDERR}" 'Usage: your-script'
    # Exercise the documented pipe in a shell with pipefail.
    run_and_capture bash -o pipefail -c 'cat "$1" | bash -s -- "$2"' _ "${tmp}/full.sh" "${option}"
    assert_status 0
    assert_equal "${CAPTURED_STDOUT}" ''
    assert_str_contains "${CAPTURED_STDERR}" 'Usage: bash -s --'
  done

  run_and_capture bash "${tmp}/full.sh" --wrong
  assert_status 2
  assert_equal "${CAPTURED_STDOUT}" ''
  assert_str_contains "${CAPTURED_STDERR}" 'Unknown option: --wrong'

  # Verify the shared strict-mode header once for each of its three options.
  # The variable must be expanded by the generated script, not by the test.
  # shellcheck disable=SC2016
  for failure in 'false' ': "${unset_readme_test_variable}"' 'false | true'; do
    sed "/^main() {/a\\  ${failure}" "${tmp}/header.sh" > "${tmp}/strict.sh"
    run_and_capture env -u unset_readme_test_variable bash "${tmp}/strict.sh"
    assert_status 1
    assert_equal "${CAPTURED_STDOUT}" ''
  done
}

prepare_logging_probes() {
  local probe="${TEST_DIR}/logger"
  cp "${OBB_HEADER_TEMPLATE}" "${probe}-embedded"
  cat <<'EOF' >> "${probe}-embedded"
main() {
  case "$1" in
    fail-first-write)
      shift
      local writes=0
      # Simulate one failed write after emitting its bytes.
      printf() {
        builtin printf "$@" || return
        (( ++writes != 1 )) || return 73
      }
      ;;
    check-input)
      shift
      local line=''
      "$@"
      IFS= read -r line
      [[ ${line} == ignored && ${IFS} == $'\n\t' ]]
      return
      ;;
    inherited-status)
      (exit 73) || die "${@:2}"
      builtin printf 'UNREACHABLE\n'
      return
      ;;
    die)
      die "${@:2}"
      builtin printf 'UNREACHABLE\n'
      return
      ;;
  esac
  "$@"
  [[ ${IFS} == $'\n\t' ]]
}
EOF
  cp "${probe}-embedded" "${probe}-source"
  cat <<'EOF' >> "${probe}-source"
source "${OBB_PATH}"
main "$@"
EOF
  # Use a fixed timestamp format in a private copy for literal output assertions.
  sed 's/^readonly __time_format=.*/readonly __time_format=TIME/' "${OBB_FULL_TEMPLATE}" > "${probe}-library"
  export OBB_PATH="${probe}-library"
  cat "${OBB_PATH}" >> "${probe}-embedded"
}

run_logger_pipeline() {
  local input="$1"
  shift
  # Run an independent Bash process so capturing its status preserves strict mode.
  printf '%s' "${input}" | bash "$@"
}

test_logging_pipelines() {
  local probe="${TEST_DIR}/logger-source"
  local input=$'\tfirst\t\n\n second \nback\\c 100%'
  local func label color expected stdout stderr
  export NO_COLOR=1
  unset FORCE_COLOR
  prepare_logging_probes

  assert_process_output 0 $'TIME first\nTIME second\n' '' run_logger_pipeline $'first\nsecond\n' "${probe}" print
  assert_process_output 0 $'TIME solo\n' '' run_logger_pipeline solo "${probe}" print
  assert_process_output 0 $'TIME \tfirst\t\nTIME \nTIME  second \nTIME back\\c 100%\n' '' run_logger_pipeline "${input}" "${probe}" print
  assert_process_output 0 '' '' run_logger_pipeline '' "${probe}" print
  assert_process_output 0 $'TIME \n' '' run_logger_pipeline $'ignored\n' "${probe}" check-input print ''
  assert_process_output 73 $'TIME first\nTIME second\n' '' run_logger_pipeline $'first\nsecond' "${probe}" fail-first-write print

  for func in error warning ok; do
    case "${func}" in
      error) label=ERROR; color=$'\x1b[0;31m' ;;
      warning) label=WARN; color=$'\x1b[0;33m' ;;
      ok) label=OK; color=$'\x1b[0;32m' ;;
    esac
    expected="TIME ${label}: "$'\tfirst\t\n'"TIME ${label}: "$'\n'"TIME ${label}: "$' second \n'"TIME ${label}: "$'back\\c 100%\n'
    stdout='' stderr=''
    if [[ ${func} == ok ]]; then stdout="${expected}"; else stderr="${expected}"; fi
    assert_process_output 0 "${stdout}" "${stderr}" run_logger_pipeline "${input}" "${probe}" "${func}"
    assert_process_output 0 '' '' run_logger_pipeline '' "${probe}" "${func}"
    expected="TIME ${label}: "$'\n'
    if [[ ${func} == ok ]]; then stdout="${expected}"; else stderr="${expected}"; fi
    assert_process_output 0 "${stdout}" "${stderr}" run_logger_pipeline $'ignored\n' "${probe}" check-input "${func}" ''
    expected="TIME ${label}: first"$'\n'"TIME ${label}: second"$'\n'
    if [[ ${func} == ok ]]; then stdout="${expected}"; else stderr="${expected}"; fi
    assert_process_output 73 "${stdout}" "${stderr}" run_logger_pipeline $'first\nsecond' "${probe}" fail-first-write "${func}"
    expected="TIME ${color}${label}: color"$'\x1b[0m\n'
    if [[ ${func} == ok ]]; then stdout="${expected}"; else stderr="${expected}"; fi
    FORCE_COLOR=1 assert_process_output 0 "${stdout}" "${stderr}" run_logger_pipeline color "${probe}" "${func}"
  done

  assert_process_output 73 $'TIME ##########\nTIME # first\nTIME ##########\n' '' bash "${probe}" fail-first-write header first
}

test_logging_literal_arguments() {
  local probe mode
  local -a args=('dir\cache' 'literal\n' '\c' '100%' '' $'real\nnewline' 'two words')
  local message=$'dir\\cache literal\\n \\c 100%  real\nnewline two words'
  prepare_logging_probes

  # Both full integration modes must match the same messages, streams and statuses.
  for mode in source embedded; do
    probe="${TEST_DIR}/logger-${mode}"
    unset NO_COLOR FORCE_COLOR
    assert_process_output 0 "TIME ${message}"$'\n' '' bash "${probe}" print "${args[@]}"
    assert_process_output 0 '' "TIME ERROR: ${message}"$'\n' bash "${probe}" error "${args[@]}"
    assert_process_output 0 '' "TIME WARN: ${message}"$'\n' bash "${probe}" warning "${args[@]}"
    assert_process_output 0 "TIME OK: ${message}"$'\n' '' bash "${probe}" ok "${args[@]}"
    assert_process_output 0 $'TIME ##########\nTIME # '"${message}"$'\nTIME ##########\n' '' bash "${probe}" header "${args[@]}"
    assert_process_output 0 "TIME ${message}"$'\n' '' bash "${probe}" die 0 "${args[@]}"
    assert_process_output 42 '' "TIME ERROR: ${message}"$'\n' bash "${probe}" die 42 "${args[@]}"
    assert_process_output 73 '' "TIME ERROR: ${message}"$'\n' bash "${probe}" inherited-status "${args[@]}"
    assert_process_output 42 '' '' bash "${probe}" die 42
    assert_process_output 73 '' '' bash "${probe}" inherited-status

    # FORCE_COLOR takes precedence over NO_COLOR, including when stdout is redirected.
    export NO_COLOR=1 FORCE_COLOR=1
    assert_process_output 0 '' $'TIME \x1b[0;31mERROR: '"${message}"$'\x1b[0m\n' bash "${probe}" error "${args[@]}"
    assert_process_output 0 '' $'TIME \x1b[0;33mWARN: '"${message}"$'\x1b[0m\n' bash "${probe}" warning "${args[@]}"
    assert_process_output 0 $'TIME \x1b[0;32mOK: '"${message}"$'\x1b[0m\n' '' bash "${probe}" ok "${args[@]}"
    assert_process_output 0 "TIME ${message}"$'\n' '' bash "${probe}" print "${args[@]}"
    assert_process_output 0 $'TIME ##########\nTIME # '"${message}"$'\nTIME ##########\n' '' bash "${probe}" header "${args[@]}"
    assert_process_output 0 "TIME ${message}"$'\n' '' bash "${probe}" die 0 "${args[@]}"
    assert_process_output 42 '' $'TIME \x1b[0;31mERROR: '"${message}"$'\x1b[0m\n' bash "${probe}" die 42 "${args[@]}"
    assert_process_output 73 '' $'TIME \x1b[0;31mERROR: '"${message}"$'\x1b[0m\n' bash "${probe}" inherited-status "${args[@]}"
  done
}

test_logging_timestamp() {
  local pattern='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}-0500$'
  local lines
  run_and_capture env TZ=EST5 bash -c 'source "$1"; now' _ "${OBB_FULL_TEMPLATE}"
  assert_status 0
  [[ ${CAPTURED_STDOUT} =~ ${pattern} ]] || fail "Invalid now timestamp: ${CAPTURED_STDOUT}"
  lines=$(wc -l < "${TEST_DIR}/capture.stdout")
  assert_equal "${lines}" 0
  assert_equal "${CAPTURED_STDERR}" ''
  run_and_capture env TZ=EST5 bash -c 'source "$1"; print abc' _ "${OBB_FULL_TEMPLATE}"
  assert_status 0
  [[ ${CAPTURED_STDOUT% abc} =~ ${pattern} ]] || fail "Invalid print timestamp: ${CAPTURED_STDOUT}"
  assert_str_contains "${CAPTURED_STDOUT}" ' abc'
  lines=$(wc -l < "${TEST_DIR}/capture.stdout")
  assert_equal "${lines}" 1
  assert_equal "${CAPTURED_STDERR}" ''
}

test_die_write_failures() {
  local library="${OBB_FULL_TEMPLATE}"
  run_and_capture bash -ec 'source "$1"; die 42 bad 2>/dev/full' _ "${library}"
  assert_status 42
  assert_equal "${CAPTURED_STDOUT}" ''
  run_and_capture bash -ec 'source "$1"; (exit 73) || die bad 2>/dev/full' _ "${library}"
  assert_status 73
  assert_equal "${CAPTURED_STDOUT}" ''
  run_and_capture bash -ec 'source "$1"; die 08 bad' _ "${library}"
  assert_status 8
  assert_equal "${CAPTURED_STDOUT}" ''
  assert_equal "${CAPTURED_STDERR#* }" 'ERROR: bad'
  run_and_capture bash -ec 'source "$1"; die 0 success' _ "${library}"
  assert_status 0
  assert_equal "${CAPTURED_STDOUT#* }" 'success'
  assert_equal "${CAPTURED_STDERR}" ''
  run_and_capture bash -ec 'source "$1"; die 0 success >/dev/full' _ "${library}"
  assert_status 1
  assert_equal "${CAPTURED_STDOUT}" ''
}

test_spinner() {
  local tmp="${TEST_DIR}" mode
  # Use the runner's Bash for every child, including the shell started by script.
  export SPIN_TEST_LIBRARY="${OBB_FULL_TEMPLATE}" SPIN_TEST_DIR="${tmp}" SHELL="${BASH}"
  export LC_ALL=C
  cat > "${tmp}/probe" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
source "${SPIN_TEST_LIBRARY}"

case "$1" in
  detached) exec setsid --wait "${BASH}" "$0" no-tty ;;
  redirected) exec > "${SPIN_TEST_DIR}/redirected" ;;
  input) trap ': > "${SPIN_TEST_DIR}/input-done"' EXIT ;;
  *) ;;
esac

if [[ $1 == failure ]]; then
  (exit 73) &
else
  # In the C locale the default spinner falls back to ASCII.
  spin &
fi
spin_pid=$!
if [[ $1 == input ]]; then
  # Wait for the echoed input and two more frames before stopping the spinner.
  while [[ $(<"${SPIN_TEST_DIR}/stdout") != *hello*$'\b'*$'\b'* ]]; do sleep 0.01; done
  kill -0 "${spin_pid}"
else
  # Let the child finish naturally so stop_spin checks its actual wait status.
  while kill -0 "${spin_pid}" 2>/dev/null; do sleep 0.01; done
fi

stop_spin "${spin_pid}"
if kill -0 "${spin_pid}" 2>/dev/null; then
  echo 'Spinner still running after stop_spin' >&2
  exit 1
fi
if [[ $1 == input ]]; then
  IFS= read -r -t 1 line || { echo 'No terminal input after stop_spin' >&2; exit 1; }
  [[ ${line} == hello ]] || { echo 'Incorrect terminal input after stop_spin' >&2; exit 1; }
  printf '%s\n' "${line}" > "${SPIN_TEST_DIR}/received"
  if IFS= read -r -t 0.1 line || [[ -n ${line} ]]; then exit 1; fi
fi
echo continued >&2
EOF

  printf 'continued\n' > "${tmp}/continued.stderr"
  assert_process_output 0 '' $'continued\n' timeout 10 setsid --wait "${BASH}" "${tmp}/probe" no-tty </dev/null
  assert_process_output 73 '' '' timeout 10 "${BASH}" "${tmp}/probe" failure </dev/null

  for mode in redirected detached; do
    # Check redirected stdout and terminal output without a controlling terminal.
    export SPIN_TEST_MODE="${mode}"
    # shellcheck disable=SC2016
    assert_process_output 0 '' '' timeout 10 script --quiet --return \
      --command 'exec "$SHELL" "$SPIN_TEST_DIR/probe" "$SPIN_TEST_MODE" 2>"$SPIN_TEST_DIR/stderr"' \
      /dev/null </dev/null
    cmp -s "${tmp}/continued.stderr" "${tmp}/stderr" || fail "Unexpected stderr: ${mode}"
  done
  [[ ! -s "${tmp}/redirected" ]] || fail "Spinner wrote to redirected stdout"

  # Inject input after the first frame and keep stdin open until the probe exits.
  : > "${tmp}/stdout"
  # The runner enables pipefail.
  # shellcheck disable=SC2016,SC2312
  timeout 10 "${BASH}" -c '
    while [[ $(<"$1/stdout") != *"$2"* ]]; do sleep 0.01; done
    printf "hello\n"
    while [[ ! -e $1/input-done ]]; do sleep 0.01; done
  ' _ "${tmp}" $'\b-' | timeout 10 script --quiet --return --echo always \
    --command 'exec "$SHELL" "$SPIN_TEST_DIR/probe" input 2>"$SPIN_TEST_DIR/stderr"' \
    /dev/null >"${tmp}/stdout" || { cat "${tmp}/stderr" >&2; fail "Spinner terminal input"; }
  assert_file_contains "${tmp}/stdout" $'\b-'
  printf 'hello\n' > "${tmp}/expected.input"
  cmp -s "${tmp}/expected.input" "${tmp}/received" || fail "Unexpected terminal input"
  cmp -s "${tmp}/continued.stderr" "${tmp}/stderr" || fail "Unexpected stderr with terminal input"
}

test_header_dirname_failure_propagates() {
  local tmp="${TEST_DIR}"
  mkdir -p "${tmp}/bin"
  cp "${OBB_HEADER_TEMPLATE}" "${tmp}/probe"
  cat <<'EOF' >> "${tmp}/probe"
printf 'UNREACHABLE\n'
EOF
  cat <<'EOF' > "${tmp}/bin/dirname"
#!/usr/bin/env bash
printf '.\n'
exit 73
EOF
  chmod +x "${tmp}/bin/dirname"

  run_and_capture env PATH="${tmp}/bin:${PATH}" bash "${tmp}/probe"
  assert_status "73"
  assert_str_not_contains "${CAPTURED_STDOUT}" 'UNREACHABLE'
  assert_str_not_contains "${CAPTURED_STDERR}" 'UNREACHABLE'
}

run_library_tests() {
  run_test "header_directory_resolution" test_header_directory_resolution
  run_test "header_from_stdin" test_header_from_stdin
  run_test "full_entrypoint" test_full_entrypoint
  run_test "readme_examples" test_readme_examples
  run_test "logging_pipelines" test_logging_pipelines
  run_test "logging_literal_arguments" test_logging_literal_arguments
  run_test "logging_timestamp" test_logging_timestamp
  run_test "die_write_failures" test_die_write_failures
  run_test "spinner" test_spinner
  run_test "header_dirname_failure_propagates" test_header_dirname_failure_propagates
}
