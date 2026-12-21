# shellcheck shell=bash
# The runners supply __my_dir and consume the captured output variables.
# shellcheck disable=SC2034,SC2154
# SPDX-FileCopyrightText: 2026  IMAGIN sp. z o.o.
# SPDX-FileContributor: Marcin Engelmann <mengelmann@octivi.com>
# SPDX-License-Identifier: MIT
#
# Part of the Octivi Bash Boilerplate (OBB) project (https://github.com/octivi/bash-boilerplate)
# Maintained by Octivi's DevOps team (https://octivi.com/devops)

fail() {
  error "FAIL: $*"
  exit 1
}

assert_equal() {
  local actual="$1"
  local expected="$2"
  if [[ ${actual} != "${expected}" ]]; then
    print "Expected: ${expected}" >&2
    print "Actual:   ${actual}" >&2
    fail "assert_equal"
  fi
}

assert_str_contains() {
  local haystack="$1"
  local expected="$2"
  if [[ ${haystack} != *"${expected}"* ]]; then
    print "Expected to find: ${expected}" >&2
    print "In output:" >&2
    print "${haystack}" >&2
    fail "assert_str_contains"
  fi
}

assert_str_not_contains() {
  local haystack="$1"
  local unexpected="$2"
  if [[ ${haystack} == *"${unexpected}"* ]]; then
    print "Expected NOT to find: ${unexpected}" >&2
    print "In output:" >&2
    print "${haystack}" >&2
    fail "assert_str_not_contains"
  fi
}

show_file_excerpt() {
  print "In file: $1" >&2
  print "---" >&2
  sed -n '1,220p' "$1" >&2 || true
  print "---" >&2
}

assert_file_contains() {
  local file="$1" expected="$2" status=0
  grep -Fq -- "${expected}" "${file}" || status=$?
  case "${status}" in
    0) ;;
    1)
      print "Expected to find: ${expected}" >&2
      show_file_excerpt "${file}"
      fail "assert_file_contains"
      ;;
    *) fail "Cannot read ${file} (grep status ${status})" ;;
  esac
}

assert_file_not_contains() {
  local file="$1" unexpected="$2" status=0
  grep -Fq -- "${unexpected}" "${file}" || status=$?
  case "${status}" in
    1) ;;
    0)
      print "Expected NOT to find: ${unexpected}" >&2
      show_file_excerpt "${file}"
      fail "assert_file_not_contains"
      ;;
    *) fail "Cannot read ${file} (grep status ${status})" ;;
  esac
}

# Keep temporary repositories independent of the Git hook's repository and index.
isolate_git_fixture() {
  local git_var git_vars
  git_vars=$(git rev-parse --local-env-vars)
  while IFS= read -r git_var; do
    unset "${git_var}"
  done <<< "${git_vars}"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
}

init_tests() {
  TEST_ROOT="$(mktemp -d)"
  readonly TEST_ROOT
  current_test=''
  trap cleanup_tests EXIT
}

cleanup_tests() {
  local status=$?
  rm -rf -- "${TEST_ROOT}"
  if (( status != 0 )) && [[ -n ${current_test:-} ]]; then
    error "FAIL: ${current_test} (status ${status})"
  fi
}

run_test() {
  current_test="${1#test_}"
  print "==> ${current_test}"
  local TEST_DIR="${TEST_ROOT}/${current_test}"
  mkdir -- "${TEST_DIR}"
  # Invoke unconditionally so errexit remains active inside each case.
  ( "$1" )
  current_test=''
}

run_and_capture() {
  CAPTURED_STATUS=0
  "$@" > "${TEST_DIR}/capture.stdout" 2> "${TEST_DIR}/capture.stderr" || CAPTURED_STATUS=$?
  CAPTURED_STDOUT="$(<"${TEST_DIR}/capture.stdout")"
  CAPTURED_STDERR="$(<"${TEST_DIR}/capture.stderr")"
}

assert_status() {
  local expected="$1"
  if [[ ${CAPTURED_STATUS} != "${expected}" ]]; then
    printf '%s\n' "${CAPTURED_STDERR}" >&2
    fail "Status ${CAPTURED_STATUS}, expected ${expected}"
  fi
}

assert_process_output() {
  local expected_status="$1" expected_stdout="$2" expected_stderr="$3"
  shift 3

  run_and_capture "$@"
  printf '%s' "${expected_stdout}" > "${TEST_DIR}/expected.stdout"
  printf '%s' "${expected_stderr}" > "${TEST_DIR}/expected.stderr"

  assert_status "${expected_status}"
  diff -u "${TEST_DIR}/expected.stdout" "${TEST_DIR}/capture.stdout" || fail "Unexpected stdout: $*"
  diff -u "${TEST_DIR}/expected.stderr" "${TEST_DIR}/capture.stderr" || fail "Unexpected stderr: $*"
}

create_local_release() (
  local directory="$1" asset
  shift
  mkdir -p -- "${directory}"
  for asset in "$@"; do
    cp -- "${__my_dir}/../${asset}" "${directory}/"
  done
  cd -- "${directory}" || exit
  # Generate each manifest from within the release directory to record the asset's basename.
  for asset in "$@"; do
    sha256sum -- "${asset}" > "${asset}.sha256sum"
  done
)
