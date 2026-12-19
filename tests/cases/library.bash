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
  local tmp="${TEST_DIR}"
  local script_path=''
  mkdir -p "${tmp}/work/-scripts with spaces" "${tmp}/search/-scripts with spaces"
  cp "${OBB_HEADER_TEMPLATE}" "${tmp}/work/-scripts with spaces/probe"
  cat <<'EOF' >> "${tmp}/work/-scripts with spaces/probe"
printf '%s\n' "${__my_dir}"
EOF

  (
    cd -- "${tmp}/work"
    for script_path in '-scripts with spaces/probe' './-scripts with spaces/probe' "${tmp}/work/-scripts with spaces/probe"; do
      run_and_capture env CDPATH="${tmp}/search:." bash -- "${script_path}"
      assert_status "0"
      assert_equal "${CAPTURED_STDOUT}" "${tmp}/work/-scripts with spaces"
      assert_equal "${CAPTURED_STDERR}" ''
    done
    cd -- '-scripts with spaces'
    run_and_capture env CDPATH="${tmp}/search:." bash probe
    assert_status "0"
    assert_equal "${CAPTURED_STDOUT}" "${tmp}/work/-scripts with spaces"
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
#/ Help from the script file
#/ Second line of help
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

  assert_process_output 0 '' $'Help from the script file\nSecond line of help\n' \
    bash "${tmp}/probe" -h
  assert_process_output 0 '' $'Help without a file\n' \
    bash -s -- -h < "${tmp}/probe"
  assert_process_output 1 '' $'Help unavailable without a script file.\n' \
    bash -s -- --no-fallback < "${tmp}/probe"

  # A nonempty path that does not exist is a read error, even with fallback help.
  run_and_capture bash -c 'source "$1"; __my_path="$2"; usage fallback' _ \
    "${OBB_FULL_TEMPLATE}" "${tmp}/missing script"
  assert_status 2
  assert_equal "${CAPTURED_STDOUT}" ''
  assert_str_contains "${CAPTURED_STDERR}" "${tmp}/missing script"
}

test_readme_examples() {
  local tmp="${TEST_DIR}" example='' option='' status=0 failure=''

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

  bash "${tmp}/header.sh" > "${tmp}/stdout" 2> "${tmp}/stderr"
  printf 'Hello from header mode\n' > "${tmp}/expected"
  cmp -s "${tmp}/expected" "${tmp}/stdout" || fail 'Unexpected header example output'
  [[ ! -s ${tmp}/stderr ]] || fail 'Unexpected header example stderr'

  bash "${tmp}/full.sh" > "${tmp}/stdout" 2> "${tmp}/stderr"
  sed -E 's/^[^ ]+ //' "${tmp}/stdout" > "${tmp}/message"
  printf 'Hello from full mode\n' > "${tmp}/expected"
  cmp -s "${tmp}/expected" "${tmp}/message" || fail 'Unexpected full example output'
  [[ ! -s ${tmp}/stderr ]] || fail 'Unexpected full example stderr'

  for option in -h --help; do
    bash "${tmp}/full.sh" "${option}" > "${tmp}/stdout" 2> "${tmp}/stderr"
    [[ ! -s ${tmp}/stdout ]] || fail "README help wrote to stdout: ${option}"
    assert_file_contains "${tmp}/stderr" 'Usage: your-script'
    # Exercise the documented pipe; the runner enables pipefail.
    # shellcheck disable=SC2002,SC2312
    cat "${tmp}/full.sh" | bash -s -- "${option}" > "${tmp}/stdout" 2> "${tmp}/stderr"
    [[ ! -s ${tmp}/stdout ]] || fail "README piped help wrote to stdout: ${option}"
    assert_file_contains "${tmp}/stderr" 'Usage: bash -s --'
  done

  status=0
  bash "${tmp}/full.sh" --wrong > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
  assert_equal "${status}" 2
  [[ ! -s ${tmp}/stdout ]] || fail 'README invalid option wrote to stdout'
  assert_file_contains "${tmp}/stderr" 'Unknown option: --wrong'

  for example in header full; do
    # The variable must be expanded by the generated script, not by the test.
    # shellcheck disable=SC2016
    for failure in 'false' ': "${unset_readme_test_variable}"' 'false | true'; do
      sed "/^main() {/a\\  ${failure}" "${tmp}/${example}.sh" > "${tmp}/strict.sh"
      status=0
      env -u unset_readme_test_variable bash "${tmp}/strict.sh" > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
      assert_equal "${status}" 1
      [[ ! -s ${tmp}/stdout ]] || fail "README ${example} continued after ${failure}"
    done
  done

  # Mimic the documented installation layout without writing to /usr/local/share.
  mkdir -p "${tmp}/share" "${tmp}/scripts"
  cp "${OBB_FULL_TEMPLATE}" "${tmp}/share/octivi-bash-boilerplate"
  cp "${__my_dir}/../skills/octivi-bash-boilerplate/assets/templates/full-obb-script-source" "${tmp}/scripts/your-script"
  OBB_PATH="${tmp}/share/octivi-bash-boilerplate" bash "${tmp}/scripts/your-script" -o "${tmp}/result" > "${tmp}/stdout" 2> "${tmp}/stderr"
  printf 'Generated by your-script from %s\n' "${tmp}/scripts" > "${tmp}/expected"
  cmp -s "${tmp}/expected" "${tmp}/result" || fail 'Unexpected full-source example result'
  [[ ! -s ${tmp}/stdout && ! -s ${tmp}/stderr ]] || fail 'Unexpected full-source example output'
}

test_logging_pipelines() {
  local tmp="${TEST_DIR}" logger scenario input status expected_status line stream other_stream
  local -a lines=()

  # Use a fixed timestamp and disable colors so both streams can be compared byte for byte.
  # shellcheck disable=SC2329
  now() { printf 'TIME'; }
  export NO_COLOR=1
  unset FORCE_COLOR

  for logger in print error warning ok header; do
    stream=stdout
    other_stream=stderr
    if [[ ${logger} == error || ${logger} == warning ]]; then
      stream=stderr
      other_stream=stdout
    fi

    for scenario in terminated unterminated solo whitespace literal empty failure arguments; do
      expected_status=0
      case "${scenario}" in
        terminated) input=$'first\nsecond\n'; lines=(first second) ;;
        unterminated) input=$'first\nsecond'; lines=(first second) ;;
        solo) input=solo; lines=(solo) ;;
        whitespace) input=$'\tfirst\t\n\n second \n'; lines=($'\tfirst\t' '' ' second ') ;;
        literal) input=$'dir\\cache\nback\\nslash 100%\n'; lines=('dir\cache' 'back\nslash 100%') ;;
        empty) input=''; lines=() ;;
        failure) input=$'first\nsecond\n'; lines=(first second); expected_status=73 ;;
        arguments) input=$'ignored\n'; lines=(direct) ;;
        *) fail "Unknown logging test case: ${scenario}" ;;
      esac

      : > "${tmp}/expected"
      for line in "${lines[@]}"; do
        case "${logger}" in
          print) printf 'TIME %s\n' "${line}" ;;
          error) printf 'TIME ERROR: %s\n' "${line}" ;;
          warning) printf 'TIME WARN: %s\n' "${line}" ;;
          ok) printf 'TIME OK: %s\n' "${line}" ;;
          header) printf 'TIME ##########\nTIME # %s\nTIME ##########\n' "${line}" ;;
          *) fail "Unknown logger: ${logger}" ;;
        esac
      done >> "${tmp}/expected"

      # Run the pipeline independently so collecting its status cannot suppress errexit.
      (
        printf '%s' "${input}" | (
          if [[ ${scenario} == failure ]]; then
            # Emit the first message but simulate a failed write on that line.
            # shellcheck disable=SC2329
            printf() {
              # Forward the original printf format and arguments.
              # shellcheck disable=SC2059
              builtin printf "$@" || return
              [[ ${!#} != *first* ]] || return 73
            }
          fi
          if [[ ${scenario} == arguments ]]; then
            "${logger}" direct
            IFS= read -r line
            [[ ${line} == ignored ]]
          else
            "${logger}"
          fi
        )
      ) > "${tmp}/stdout" 2> "${tmp}/stderr" &
      status=0
      wait "$!" || status=$?

      [[ ${status} == "${expected_status}" ]] || fail "${logger}: ${scenario} status ${status}, expected ${expected_status}"
      diff -u "${tmp}/expected" "${tmp}/${stream}" || fail "${logger}: ${scenario} output"
      [[ ! -s "${tmp}/${other_stream}" ]] || fail "${logger}: ${scenario} unexpected output on ${other_stream}"
    done
  done
}

test_logging_literal_arguments() {
  local tmp="${TEST_DIR}" logger mode stream other_stream status prefix reset expected
  local -a args=('dir\cache' 'literal\n' '100%' '' $'real\nnewline' 'two words')
  local message=$'dir\\cache literal\\n 100%  real\nnewline two words'

  # shellcheck disable=SC2329
  now() { printf 'TIME'; }
  for mode in no_color force_color; do
    export NO_COLOR=1
    unset FORCE_COLOR
    if [[ ${mode} == force_color ]]; then
      export FORCE_COLOR=1
    fi
    for logger in print error warning ok header die_error die_success die_inherited; do
      stream=stdout
      other_stream=stderr
      status=0
      prefix='' reset=''
      case "${logger}" in
        error|die_error|die_inherited) prefix='ERROR: ' ;;
        warning) prefix='WARN: ' ;;
        ok) prefix='OK: ' ;;
        *) ;;
      esac
      case "${logger}" in
        error|warning|die_error|die_inherited) stream=stderr; other_stream=stdout ;;
        *) ;;
      esac
      if [[ ${mode} == force_color ]]; then
        case "${logger}" in
          error|die_error|die_inherited) prefix=$'\x1b[0;31m'"${prefix}"; reset=$'\x1b[0m' ;;
          warning) prefix=$'\x1b[0;33m'"${prefix}"; reset=$'\x1b[0m' ;;
          ok) prefix=$'\x1b[0;32m'"${prefix}"; reset=$'\x1b[0m' ;;
          *) ;;
        esac
      fi
      if [[ ${logger} == header ]]; then
        printf 'TIME ##########\nTIME # %s\nTIME ##########\n' "${message}" > "${tmp}/expected"
      else
        printf 'TIME %s%s%s\n' "${prefix}" "${message}" "${reset}" > "${tmp}/expected"
      fi

      case "${logger}" in
        die_error)
          (die 42 "${args[@]}") > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
          expected=42 ;;
        die_success)
          (die 0 "${args[@]}") > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
          expected=0 ;;
        die_inherited)
          # Collect the status with errexit suppressed so a returning die reaches printf.
          (
            (exit 73) || die "${args[@]}"
            printf 'UNREACHABLE\n'
          ) > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
          expected=73 ;;
        *)
          "${logger}" "${args[@]}" > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
          expected=0 ;;
      esac
      assert_equal "${status}" "${expected}"
      diff -u "${tmp}/expected" "${tmp}/${stream}" || fail "${logger}: ${mode} output"
      [[ ! -s "${tmp}/${other_stream}" ]] || fail "${logger}: ${mode} unexpected output on ${other_stream}"
      assert_equal "${IFS}" $'\n\t'
    done
  done
}

test_spinner() {
  local tmp="${TEST_DIR}" mode
  cat > "${tmp}/probe" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
source "${SPIN_TEST_LIBRARY}"

case "$1" in
  detached) exec setsid --wait bash "$0" no-tty ;;
  redirected) exec > "${SPIN_TEST_DIR}/redirected" ;;
  failure) printf() { return 73; } ;;
  input) trap ': > "${SPIN_TEST_DIR}/input-done"' EXIT ;;
  *) ;;
esac

spin line &
spin_pid=$!
if [[ $1 == input ]]; then
  # Wait for the echoed input and two more frames before stopping the spinner.
  while [[ $(<"${SPIN_TEST_DIR}/stdout") != *hello*$'\b'*$'\b'* ]]; do sleep 0.01; done
  kill -0 "${spin_pid}"
elif [[ $1 == tty ]]; then
  sleep 0.3
  kill -0 "${spin_pid}"
else
  # Let the spinner finish before stopping it, reproducing the kill race.
  while kill -0 "${spin_pid}" 2>/dev/null; do sleep 0.01; done
fi

if [[ $1 == failure ]]; then
  status=0
  stop_spin "${spin_pid}" || status=$?
  [[ ${status} == 73 ]]
else
  stop_spin "${spin_pid}"
fi
if kill -0 "${spin_pid}" 2>/dev/null; then exit 1; fi
if [[ $1 == input ]]; then
  # The session should only contain this probe and the ps process.
  mapfile -t processes <<< "$(ps -s "$$" -o pid=)"
  [[ ${#processes[@]} == 2 ]] || { echo 'Unexpected processes after stop_spin' >&2; exit 1; }
  IFS= read -r -t 1 line || { echo 'No terminal input after stop_spin' >&2; exit 1; }
  [[ ${line} == hello ]] || { echo 'Incorrect terminal input after stop_spin' >&2; exit 1; }
  printf '%s\n' "${line}" > "${SPIN_TEST_DIR}/received"
  if IFS= read -r -t 0.1 line || [[ -n ${line} ]]; then exit 1; fi
fi
echo continued >&2
EOF

  printf 'continued\n' > "${tmp}/expected.stderr"
  SPIN_TEST_LIBRARY="${OBB_FULL_TEMPLATE}" SPIN_TEST_DIR="${tmp}" timeout 10 setsid --wait bash "${tmp}/probe" no-tty \
    </dev/null >"${tmp}/stdout" 2>"${tmp}/stderr" || fail "Spinner without terminal"
  [[ ! -s "${tmp}/stdout" ]] || fail "Spinner wrote without a terminal"
  cmp -s "${tmp}/expected.stderr" "${tmp}/stderr" || fail "Unexpected stderr without terminal"

  for mode in tty redirected detached failure; do
    # Expand the variables inside the shell started by script.
    # shellcheck disable=SC2016
    SPIN_TEST_LIBRARY="${OBB_FULL_TEMPLATE}" SPIN_TEST_DIR="${tmp}" SPIN_TEST_MODE="${mode}" SHELL=/bin/bash timeout 10 script --quiet --return \
      --command 'exec bash "$SPIN_TEST_DIR/probe" "$SPIN_TEST_MODE" 2>"$SPIN_TEST_DIR/stderr"' \
      /dev/null </dev/null >"${tmp}/stdout" || fail "Spinner in pseudoterminal: ${mode}"
    cmp -s "${tmp}/expected.stderr" "${tmp}/stderr" || fail "Unexpected stderr: ${mode}"
    if [[ ${mode} == tty ]]; then
      assert_file_contains "${tmp}/stdout" $'\b-'
    else
      [[ ! -s "${tmp}/stdout" ]] || fail "Unexpected spinner output: ${mode}"
    fi
  done
  [[ ! -s "${tmp}/redirected" ]] || fail "Spinner wrote to redirected stdout"

  # Inject input after the first frame and keep stdin open until the probe exits.
  : > "${tmp}/stdout"
  # The runner enables pipefail.
  # shellcheck disable=SC2016,SC2312
  timeout 10 bash -c '
    while [[ $(<"$1/stdout") != *"$2"* ]]; do sleep 0.01; done
    printf "hello\n"
    while [[ ! -e $1/input-done ]]; do sleep 0.01; done
  ' _ "${tmp}" $'\b-' | SPIN_TEST_LIBRARY="${OBB_FULL_TEMPLATE}" SPIN_TEST_DIR="${tmp}" SHELL=/bin/bash timeout 10 script --quiet --return --echo always \
    --command 'exec bash "$SPIN_TEST_DIR/probe" input 2>"$SPIN_TEST_DIR/stderr"' \
    /dev/null >"${tmp}/stdout" || { cat "${tmp}/stderr" >&2; fail "Spinner terminal input"; }
  printf 'hello\n' > "${tmp}/expected.input"
  cmp -s "${tmp}/expected.input" "${tmp}/received" || fail "Unexpected terminal input"
  cmp -s "${tmp}/expected.stderr" "${tmp}/stderr" || fail "Unexpected stderr with terminal input"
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
  run_test "spinner" test_spinner
  run_test "header_dirname_failure_propagates" test_header_dirname_failure_propagates
}
