# shellcheck shell=bash
# Variables are supplied by tests/run and the shared helpers.
# shellcheck disable=SC2154
# SPDX-FileCopyrightText: 2026  IMAGIN sp. z o.o.
# SPDX-FileContributor: Marcin Engelmann <mengelmann@octivi.com>
# SPDX-License-Identifier: MIT
#
# Part of the Octivi Bash Boilerplate (OBB) project (https://github.com/octivi/bash-boilerplate)
# Maintained by Octivi's DevOps team (https://octivi.com/devops)

test_help_shows_variant_values() {
  run_and_capture "${UPDATE_OBB}" --help
  assert_status "0"
  assert_str_contains "${CAPTURED_STDERR}" "variant=header or variant=full"
  assert_str_contains "${CAPTURED_STDERR}" 'e.g. 2.0.0'
  assert_str_contains "${CAPTURED_STDERR}" 'text files without NUL bytes'
  assert_str_contains "${CAPTURED_STDERR}" '-- -file'
  assert_str_contains "${CAPTURED_STDERR}" 'Edits made during an update can be lost.'

  run_and_capture bash -s -- --help < "${UPDATE_OBB}"
  assert_status "0"
  assert_str_contains "${CAPTURED_STDERR}" "Usage:"

  run_and_capture bash -s -- target.sh < "${UPDATE_OBB}"
  assert_status "2"
  assert_str_contains "${CAPTURED_STDERR}" "--use VERSION"
}

test_updates_single_header_block() {
  local tmp="${TEST_DIR}"
  local file=''
  file="${tmp}/single-header.sh"

  printf '%s\n' '#!/usr/bin/env bash' \
    '# >>> OBB:BEGIN variant=header source=local version=old' OLD '# <<< OBB:END' > "${file}"

  run_and_capture "${UPDATE_OBB}" "${file}"
  assert_status "0"
  assert_str_contains "${CAPTURED_STDOUT}" "UPDATED ${file}"
  assert_file_contains "${file}" "# >>> OBB:BEGIN variant=header source=local version=local"
  assert_file_contains "${file}" "# Octivi Bash Boilerplate (OBB) Header"
  assert_file_not_contains "${file}" "SPDX-License-Identifier:"
}

test_update_preserves_file_and_link() {
  local tmp="${TEST_DIR}"
  local metadata=''
  local actual='' inode=''
  local status=0
  mkdir "${tmp}/staging" "${tmp}/targets"
  local file="${tmp}/targets/script.sh"
  local link="${tmp}/targets/link.sh"

  printf 'prefix\t \\c 100%%\n# >>> OBB:BEGIN variant=header\nOLD\n# <<< OBB:END\nlast line\t ' > "${file}"
  chmod 751 "${file}"
  cp -p "${file}" "${tmp}/original"
  metadata="$(stat -c '%a:%u:%g' "${file}")"
  ln -s script.sh "${link}"

  TMPDIR="${tmp}/staging" "${UPDATE_OBB}" "${link}" > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
  assert_equal "${status}" 1
  assert_file_contains "${tmp}/stderr" "Symbolic links are not supported: ${link}"
  assert_file_contains "${tmp}/stdout" 'updated=0 skipped=0 failed=1'
  assert_file_not_contains "${tmp}/stdout" 'UPDATED'
  actual="$(readlink "${link}")"
  assert_equal "${actual}" script.sh
  cmp -s "${file}" "${tmp}/original" || fail "Symlink target changed"
  actual="$(stat -c '%a:%u:%g' "${file}")"
  assert_equal "${actual}" "${metadata}"

  run_and_capture env TMPDIR="${tmp}/staging" "${UPDATE_OBB}" "${file}"
  assert_status 0
  assert_str_contains "${CAPTURED_STDOUT}" "UPDATED ${file}"
  {
    printf 'prefix\t \\c 100%%\n# >>> OBB:BEGIN variant=header source=local version=local\n'
    sed '/^# OBB:STRIP-BEGIN$/,/^# OBB:STRIP-END$/d' "${OBB_HEADER_TEMPLATE}"
    printf '# <<< OBB:END\nlast line\t '
  } > "${tmp}/expected"
  cmp -s "${file}" "${tmp}/expected" || fail "Updated file differs from expected bytes"
  actual="$(stat -c '%a:%u:%g' "${file}")"
  assert_equal "${actual}" "${metadata}"

  # An unterminated END marker also retains its missing newline.
  printf '# >>> OBB:BEGIN variant=header\nOLD\n# <<< OBB:END' > "${file}"
  run_and_capture env TMPDIR="${tmp}/staging" "${UPDATE_OBB}" "${file}"
  assert_status 0
  {
    printf '# >>> OBB:BEGIN variant=header source=local version=local\n'
    sed '/^# OBB:STRIP-BEGIN$/,/^# OBB:STRIP-END$/d' "${OBB_HEADER_TEMPLATE}"
    printf '# <<< OBB:END'
  } > "${tmp}/expected"
  cmp -s "${file}" "${tmp}/expected" || fail "END marker newline changed"

  inode=$(stat -c '%d:%i' -- "${file}")
  run_and_capture env TMPDIR="${tmp}/staging" "${UPDATE_OBB}" "${file}"
  assert_status 0
  assert_str_contains "${CAPTURED_STDOUT}" 'already up to date'
  assert_equal "${CAPTURED_STDERR}" ''
  actual=$(stat -c '%d:%i' -- "${file}")
  assert_equal "${actual}" "${inode}"
  cmp -s -- "${file}" "${tmp}/expected" || fail "Second update changed the file"
  actual="$(ls -A "${tmp}/targets")"
  assert_equal "${actual}" $'link.sh\nscript.sh'
  actual="$(ls -A "${tmp}/staging")"
  assert_equal "${actual}" ''
}

test_update_write_failure_and_signal() {
  local tmp="${TEST_DIR}"
  local status=0
  local mode=''
  local metadata=''
  local actual=''
  mkdir "${tmp}/bin" "${tmp}/staging" "${tmp}/targets"
  local file="${tmp}/targets/script.sh"
  printf '%s\n' '# >>> OBB:BEGIN variant=header' OLD '# <<< OBB:END' > "${file}"
  chmod 751 "${file}"
  cp -p "${file}" "${tmp}/original"
  metadata="$(stat -c '%a:%u:%g' "${file}")"

  # Simulate a rename failure or a signal immediately before the atomic replacement.
  cat <<'EOF' > "${tmp}/bin/mv"
#!/usr/bin/env bash
set -euo pipefail
source_file="${@: -2:1}"
target_file="${@: -1}"
[[ -f ${source_file} && ${source_file%/*} == "${target_file%/*}" ]]
printf 'rename attempted\n' > "${RENAME_LOG}"
if [[ ${FAIL_MODE} == signal ]]; then
  kill -TERM "${PPID}"
fi
exit 1
EOF
  chmod +x "${tmp}/bin/mv"

  for mode in write signal; do
    status=0
    PATH="${tmp}/bin:${PATH}" TMPDIR="${tmp}/staging" FAIL_MODE="${mode}" RENAME_LOG="${tmp}/rename.log" \
      "${UPDATE_OBB}" "${file}" > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
    assert_file_contains "${tmp}/rename.log" 'rename attempted'
    rm "${tmp}/rename.log"
    if [[ ${mode} == write ]]; then
      assert_equal "${status}" 1
      assert_file_contains "${tmp}/stderr" "Cannot write updated content to ${file}"
      assert_file_contains "${tmp}/stdout" 'updated=0 skipped=0 failed=1'
    else
      assert_equal "${status}" 143
      [[ ! -s "${tmp}/stdout" ]] || fail "Interrupted update produced stdout"
    fi
    cmp -s "${file}" "${tmp}/original" || fail "${mode} changed target content"
    actual="$(stat -c '%a:%u:%g' "${file}")"
    assert_equal "${actual}" "${metadata}"
    actual="$(ls -A "${tmp}/targets")"
    assert_equal "${actual}" 'script.sh'
    actual="$(ls -A "${tmp}/staging")"
    assert_equal "${actual}" ''
  done
}

test_update_read_failure() {
  local tmp="${TEST_DIR}" real_cat
  mkdir -- "${tmp}/bin" "${tmp}/targets" "${tmp}/staging"
  printf '%s\n' '# >>> OBB:BEGIN variant=header' OLD '# <<< OBB:END' TAIL > "${tmp}/original"
  cp -- "${tmp}/original" "${tmp}/targets/failed"
  cp -- "${tmp}/original" "${tmp}/targets/next"

  # Simulate a read error after a complete block but before the final line.
  cat <<'EOF' > "${tmp}/bin/cat"
#!/usr/bin/env bash
if [[ ${*: -1} == "${FAIL_TARGET}" ]]; then
  printf '%s\n' '# >>> OBB:BEGIN variant=header' OLD '# <<< OBB:END'
  exit 74
fi
exec "${REAL_CAT}" "$@"
EOF
  chmod +x "${tmp}/bin/cat"
  real_cat=$(command -v cat)
  run_and_capture env PATH="${tmp}/bin:${PATH}" TMPDIR="${tmp}/staging" \
    FAIL_TARGET="${tmp}/targets/failed" REAL_CAT="${real_cat}" \
    "${UPDATE_OBB}" "${tmp}/targets/failed" "${tmp}/targets/next"
  assert_status 1
  assert_str_contains "${CAPTURED_STDERR}" "Cannot read file: ${tmp}/targets/failed"
  assert_str_contains "${CAPTURED_STDOUT}" 'SUMMARY total=2 updated=1 skipped=0 failed=1'
  cmp -- "${tmp}/original" "${tmp}/targets/failed"
  assert_file_contains "${tmp}/targets/next" '# >>> OBB:BEGIN variant=header source=local version=local'
  assert_file_contains "${tmp}/targets/next" TAIL
  assert_file_not_contains "${tmp}/targets/next" OLD
  local entries
  entries=$(ls -A "${tmp}/staging")
  assert_equal "${entries}" ''
  entries=$(ls -A "${tmp}/targets")
  assert_equal "${entries}" $'failed\nnext'
}

test_update_comparison_error() {
  local tmp="${TEST_DIR}" real_cmp='' actual='' inode=''
  mkdir "${tmp}/bin" "${tmp}/targets" "${tmp}/staging"
  local failed="${tmp}/targets/failed.sh"
  local changed="${tmp}/targets/changed.sh"
  local identical="${tmp}/targets/identical.sh"
  printf '%s\n' '# >>> OBB:BEGIN variant=header' OLD '# <<< OBB:END' > "${tmp}/original"
  cp "${tmp}/original" "${failed}"
  cp "${tmp}/original" "${changed}"
  cp "${tmp}/original" "${identical}"
  chmod 751 "${failed}"
  "${UPDATE_OBB}" "${identical}" > /dev/null
  cp -p "${identical}" "${tmp}/expected"
  inode=$(stat -c '%d:%i' -- "${identical}")

  # Fail only the comparison of the target and its staged replacement.
  cat <<'EOF' > "${tmp}/bin/cmp"
#!/usr/bin/env bash
if [[ ${@: -2:1} == "${FAIL_TARGET}" && ${@: -1} == "${FAIL_TARGET%/*}/.obb-update."* ]]; then
  exit 2
fi
exec "${REAL_CMP}" "$@"
EOF
  chmod +x "${tmp}/bin/cmp"
  real_cmp="$(command -v cmp)"

  run_and_capture env PATH="${tmp}/bin:${PATH}" TMPDIR="${tmp}/staging" \
    FAIL_TARGET="${failed}" REAL_CMP="${real_cmp}" \
    "${UPDATE_OBB}" "${failed}" "${identical}" "${changed}"
  assert_status 1
  assert_str_contains "${CAPTURED_STDERR}" "Cannot compare file: ${failed} (cmp status 2)"
  assert_str_not_contains "${CAPTURED_STDOUT}" "${failed}"
  assert_str_contains "${CAPTURED_STDOUT}" "SKIPPED ${identical} (already up to date)"
  assert_str_contains "${CAPTURED_STDOUT}" "UPDATED ${changed}"
  assert_str_contains "${CAPTURED_STDOUT}" 'SUMMARY total=3 updated=1 skipped=1 failed=1'
  cmp -s "${failed}" "${tmp}/original" || fail "Comparison error changed target"
  cmp -s "${identical}" "${tmp}/expected" || fail "Identical target changed"
  cmp -s "${changed}" "${tmp}/expected" || fail "Different target was not updated"
  actual=$(stat -c '%d:%i' -- "${identical}")
  assert_equal "${actual}" "${inode}"
  actual="$(stat -c '%a' "${failed}")"
  assert_equal "${actual}" 751
  actual="$(ls -A "${tmp}/targets")"
  assert_equal "${actual}" $'changed.sh\nfailed.sh\nidentical.sh'
  actual="$(ls -A "${tmp}/staging")"
  assert_equal "${actual}" ''
}

test_updates_multiple_blocks_with_mixed_variants() {
  local tmp="${TEST_DIR}" inode='' actual=''
  local file="${tmp}/mixed-variants.sh"
  local before=$'\tbefore \\c 100% ' between=$'between\t \\n ' after=$'last line\t '
  {
    printf '%s\n' "${before}" '' $'# >>> OBB:BEGIN\tvariant=header source=local version=old' \
      OLD_HEADER '# <<< OBB:END' "${between}" '# >>> OBB:BEGIN version=old source=local variant=full' \
      OLD_FULL '# <<< OBB:END'
    printf '%s' "${after}"
  } > "${file}"

  # Construct the expected file independently from the canonical sources and literal outside text.
  {
    printf '%s\n' "${before}" '' '# >>> OBB:BEGIN variant=header source=local version=local'
    sed '/^# OBB:STRIP-BEGIN$/,/^# OBB:STRIP-END$/d' "${OBB_HEADER_TEMPLATE}"
    printf '%s\n' '# <<< OBB:END' "${between}" '# >>> OBB:BEGIN variant=full source=local version=local'
    cat -- "${OBB_FULL_TEMPLATE}"
    printf '%s\n' '# <<< OBB:END'
    printf '%s' "${after}"
  } > "${tmp}/expected"

  run_and_capture "${UPDATE_OBB}" "${file}"
  assert_status 0
  assert_str_contains "${CAPTURED_STDOUT}" "UPDATED ${file}"
  cmp -- "${file}" "${tmp}/expected"
  inode=$(stat -c '%d:%i' -- "${file}")

  run_and_capture "${UPDATE_OBB}" "${file}"
  assert_status 0
  assert_str_contains "${CAPTURED_STDOUT}" "SKIPPED ${file} (already up to date)"
  assert_equal "${CAPTURED_STDERR}" ''
  actual=$(stat -c '%d:%i' -- "${file}")
  assert_equal "${actual}" "${inode}"
  cmp -- "${file}" "${tmp}/expected"
}

test_invalid_marker_variants() {
  local tmp="${TEST_DIR}" attributes='' file=''
  file="${tmp}/invalid-marker"

  for attributes in 'source=local' 'variant=fuller' 'badvariant=header' 'variant=header variant=full' \
    'variant=header variant=header' 'variant=' 'variant=unknown'; do
    printf '%s\n' '# >>> OBB:BEGIN variant=header' OLD '# <<< OBB:END' \
      "# >>> OBB:BEGIN ${attributes}" OLD '# <<< OBB:END' > "${tmp}/original"
    cp -- "${tmp}/original" "${file}"
    run_and_capture "${UPDATE_OBB}" "${file}"
    assert_status 1
    assert_str_contains "${CAPTURED_STDOUT}" "failed=1"
    cmp -s -- "${tmp}/original" "${file}" || fail "Invalid marker changed ${file}: ${attributes}"
  done
}

create_update_targets() {
  local dir="$1" variant
  for variant in header full; do
    printf '%s\n' "# >>> OBB:BEGIN variant=${variant}" OLD '# <<< OBB:END' > "${dir}/${variant}.original"
    cp -- "${dir}/${variant}.original" "${dir}/${variant}.sh"
  done
}

assert_update_targets_unchanged() {
  local dir="$1" variant
  for variant in header full; do
    cmp -s -- "${dir}/${variant}.original" "${dir}/${variant}.sh" || fail "Changed ${variant} target"
  done
}

test_invalid_update_options() {
  local tmp="${TEST_DIR}" scenario='' staging_entries=''
  local -a options=()
  mkdir -- "${tmp}/bin" "${tmp}/staging"
  cat <<'EOF' > "${tmp}/bin/curl"
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${CURL_LOG}"
exit 99
EOF
  chmod +x "${tmp}/bin/curl"
  create_update_targets "${tmp}"
  export PATH="${tmp}/bin:${PATH}" CURL_LOG="${tmp}/curl.log" TMPDIR="${tmp}/staging"
  export OBB_RELEASE_BASE_URL=''

  for scenario in missing empty next-option invalid-version unknown-option \
    prefixed short-version official-suffix repeated-use custom-suffix custom-build; do
    OBB_RELEASE_BASE_URL=''
    case "${scenario}" in
      missing) options=(-u) ;;
      empty) options=(--use '') ;;
      next-option) options=(--use --help) ;;
      invalid-version) options=(--use v2.0.0/../v1.2.0) ;;
      unknown-option) options=(--bad) ;;
      prefixed) options=(--use v2.0.0) ;;
      short-version) options=(--use 2.0) ;;
      official-suffix) options=(--use 2.0.0-rc.1) ;;
      repeated-use) options=(-u latest --use v2.0.0) ;;
      custom-suffix)
        OBB_RELEASE_BASE_URL="file://${tmp}"
        options=(--use 2.0.0-rc.1)
        ;;
      custom-build)
        OBB_RELEASE_BASE_URL="file://${tmp}"
        options=(--use 2.0.0+build)
        ;;
      *) fail "Unknown option test case: ${scenario}" ;;
    esac

    run_and_capture "${UPDATE_OBB}" "${tmp}/header.sh" "${tmp}/full.sh" "${options[@]}"
    assert_status 2
    assert_equal "${CAPTURED_STDOUT}" ''
    assert_str_contains "${CAPTURED_STDERR}" "${options[0]}"
    assert_str_contains "${CAPTURED_STDERR}" "--help"
    [[ ${CAPTURED_STDERR} != *$'\n'* ]] || fail "Argument diagnostic is too long"
    [[ ! -e ${CURL_LOG} ]] || fail "${scenario} started a download"
    staging_entries=$(ls -A -- "${TMPDIR}")
    assert_equal "${staging_entries}" ''
    assert_update_targets_unchanged "${tmp}"
  done
  run_and_capture "${UPDATE_OBB}"
  assert_status 2
  assert_equal "${CAPTURED_STDOUT}" ''
  assert_str_contains "${CAPTURED_STDERR}" '--help'
  [[ ${CAPTURED_STDERR} != *$'\n'* ]] || fail "Argument diagnostic is too long"
  [[ ! -e ${CURL_LOG} ]] || fail 'Missing target started a download'

}

test_missing_update_commands() {
  local tmp="${TEST_DIR}" command='' tool_path=''
  mkdir -- "${tmp}/bin"
  create_update_targets "${tmp}"

  for command in bash dirname sed; do
    tool_path=$(command -v "${command}")
    ln -s -- "${tool_path}" "${tmp}/bin/${command}"
  done

  run_and_capture env PATH="${tmp}/bin" "${UPDATE_OBB}" --help
  assert_status 0
  assert_str_contains "${CAPTURED_STDERR}" 'Usage:'
  run_and_capture env PATH="${tmp}/bin" "${UPDATE_OBB}" "${tmp}/header.sh" "${tmp}/full.sh"
  assert_status 1
  assert_equal "${CAPTURED_STDOUT}" ''
  assert_str_contains "${CAPTURED_STDERR}" 'Cannot find awk'
  assert_update_targets_unchanged "${tmp}"

  # Supply the remaining local tools while leaving download tools unavailable.
  for command in awk cat cmp cp mktemp mv rm; do
    tool_path=$(command -v "${command}")
    ln -s -- "${tool_path}" "${tmp}/bin/${command}"
  done
  run_and_capture env PATH="${tmp}/bin" OBB_RELEASE_BASE_URL="file://${tmp}" \
    "${UPDATE_OBB}" --use 2.0.0 "${tmp}/header.sh"
  assert_status 1
  assert_str_contains "${CAPTURED_STDERR}" 'Cannot find curl'
  assert_update_targets_unchanged "${tmp}"

  # A failed dependency check must precede any download attempt.
  printf '#!/usr/bin/env bash\nexit 99\n' > "${tmp}/bin/curl"
  chmod +x "${tmp}/bin/curl"
  run_and_capture env PATH="${tmp}/bin" OBB_RELEASE_BASE_URL="file://${tmp}" \
    "${UPDATE_OBB}" --use 2.0.0 "${tmp}/header.sh"
  assert_status 1
  assert_str_contains "${CAPTURED_STDERR}" 'Cannot find sha256sum'
  assert_update_targets_unchanged "${tmp}"
  rm -- "${tmp}/bin/curl"

  run_and_capture env PATH="${tmp}/bin" "${UPDATE_OBB}" "${tmp}/header.sh" "${tmp}/full.sh"
  assert_status 0
  assert_str_contains "${CAPTURED_STDOUT}" 'SUMMARY total=2 updated=2 skipped=0 failed=0'
}

test_target_names_with_dashes_and_spaces() {
  local tmp="${TEST_DIR}" file=''
  for file in '-file' '-' 'file with spaces'; do
    printf '%s\n' prefix '# >>> OBB:BEGIN variant=header' OLD '# <<< OBB:END' suffix > "${tmp}/${file}"
  done
  run_and_capture bash -c 'cd -- "$1" && "$2" -- -file - "file with spaces"' _ "${tmp}" "${UPDATE_OBB}"
  assert_status "0"
  assert_str_contains "${CAPTURED_STDOUT}" "updated=3 skipped=0 failed=0"
  for file in '-file' '-' 'file with spaces'; do
    assert_file_contains "${tmp}/${file}" '# >>> OBB:BEGIN variant=header source=local version=local'
    assert_file_contains "${tmp}/${file}" prefix
    assert_file_contains "${tmp}/${file}" suffix
    assert_file_not_contains "${tmp}/${file}" OLD
  done
  run_and_capture bash -c 'cd -- "$1" && "$2" -- -file - "file with spaces"' _ "${tmp}" "${UPDATE_OBB}"
  assert_status "0"
  assert_str_contains "${CAPTURED_STDOUT}" "updated=0 skipped=3 failed=0"
}

test_file_without_markers_is_skipped() {
  local tmp="${TEST_DIR}"
  local file=''
  file="${tmp}/no-markers.sh"

  cat <<'EOF' > "${file}"
#!/usr/bin/env bash
echo "no markers here"
EOF

  run_and_capture "${UPDATE_OBB}" "${file}"
  assert_status "0"
  assert_str_contains "${CAPTURED_STDERR}" "SKIPPED ${file} (no marked OBB block found)"
  assert_str_contains "${CAPTURED_STDOUT}" "SUMMARY total=1 updated=0 skipped=1 failed=0"
  printf '%s\n' '# >>> OBB:BEGIN variant=header' OLD '# <<< OBB:END' > "${tmp}/current"
  "${UPDATE_OBB}" "${tmp}/current" > /dev/null
  printf '%s\n' '# <<< OBB:END' > "${tmp}/invalid"
  run_and_capture "${UPDATE_OBB}" "${tmp}/current" "${file}" "${tmp}/invalid"
  assert_status 1
  assert_str_contains "${CAPTURED_STDOUT}" 'already up to date'
  assert_str_contains "${CAPTURED_STDOUT}" 'SUMMARY total=3 updated=0 skipped=2 failed=1'
  assert_str_not_contains "${CAPTURED_STDERR}" 'already up to date'
  assert_str_contains "${CAPTURED_STDERR}" 'no marked OBB block found'
  assert_str_contains "${CAPTURED_STDERR}" 'OBB END marker without matching BEGIN marker'

}

test_orphan_end_marker_fails() {
  local tmp="${TEST_DIR}"
  local file=''
  file="${tmp}/orphan-end.sh"

  printf '%s\n' \
    '# <<< OBB:END' > "${file}"

  run_and_capture "${UPDATE_OBB}" "${file}"
  assert_status "1"
  assert_str_contains "${CAPTURED_STDERR}" "OBB END marker without matching BEGIN marker"
}

test_missing_end_marker_fails() {
  local tmp="${TEST_DIR}"
  local file=''
  file="${tmp}/missing-end.sh"

  printf '%s\n' \
    '# >>> OBB:BEGIN variant=header source=local version=old' OLD '# <<< OBB:END' \
    '# >>> OBB:BEGIN variant=full source=local version=old' \
    'NO_END' > "${file}"
  cp -- "${file}" "${tmp}/original"

  run_and_capture "${UPDATE_OBB}" "${file}"
  assert_status "1"
  assert_str_contains "${CAPTURED_STDERR}" "OBB BEGIN marker without matching END marker"
  cmp -- "${file}" "${tmp}/original"
}

test_nested_begin_marker_fails() {
  local tmp="${TEST_DIR}"
  local file=''
  file="${tmp}/nested-begin.sh"

  printf '%s\n' \
    '# >>> OBB:BEGIN variant=full source=local version=old' \
    '# >>> OBB:BEGIN variant=header source=local version=old' \
    '# <<< OBB:END' \
    '# <<< OBB:END' > "${file}"

  run_and_capture "${UPDATE_OBB}" "${file}"
  assert_status "1"
  assert_str_contains "${CAPTURED_STDERR}" "nested OBB BEGIN marker is not supported"
}

test_release_assets_from_local_file_url() {
  local tmp="${TEST_DIR}" option=''
  local release_dir="${tmp}/release/v2.0.0"
  export OBB_RELEASE_BASE_URL="file://${tmp}/release"
  create_local_release "${release_dir}" octivi-bash-boilerplate octivi-bash-boilerplate-header

  for option in -u --use; do
    create_update_targets "${tmp}"
    run_and_capture "${UPDATE_OBB}" "${tmp}/header.sh" "${option}" 2.0.0 "${tmp}/full.sh"
    assert_status 0
    assert_file_contains "${tmp}/header.sh" '# >>> OBB:BEGIN variant=header source=github version=2.0.0'
    assert_file_contains "${tmp}/full.sh" '# >>> OBB:BEGIN variant=full source=github version=2.0.0'
    assert_str_contains "${CAPTURED_STDOUT}" 'SUMMARY total=2 updated=2 skipped=0 failed=0'
  done

  cp -- "${tmp}/full.original" "${tmp}/full.sh"
  run_and_capture bash -s -- -u 2.0.0 "${tmp}/full.sh" < "${UPDATE_OBB}"
  assert_status 0
  assert_file_contains "${tmp}/full.sh" '# >>> OBB:BEGIN variant=full source=github version=2.0.0'
}

test_invalid_update_downloads() {
  local tmp="${TEST_DIR}" invalid_case=''
  local asset=octivi-bash-boilerplate-header
  local release_dir="${tmp}/release/v2.0.0"
  local manifest="${release_dir}/${asset}.sha256sum"
  create_local_release "${release_dir}" octivi-bash-boilerplate "${asset}"
  create_update_targets "${tmp}"
  cp -- "${manifest}" "${tmp}/valid.sha256sum"
  cp -- "${release_dir}/${asset}" "${tmp}/valid-asset"
  export OBB_RELEASE_BASE_URL="file://${tmp}/release"

  # A valid legacy checksum cannot substitute for a missing or invalid canonical manifest.
  cp -- "${tmp}/valid.sha256sum" "${release_dir}/${asset}.sha256"

  # Damage the last artifact or its manifest after preparing a valid full library.
  for invalid_case in missing-manifest foreign-name multiple-records wrong-hash malformed-hash uppercase binary no-lf empty extra-blank-line tampered-asset; do
    cp -- "${tmp}/valid.sha256sum" "${manifest}"
    cp -- "${tmp}/valid-asset" "${release_dir}/${asset}"
    case "${invalid_case}" in
      missing-manifest) rm -- "${manifest}" ;;
      foreign-name)
        cp -- "${release_dir}/octivi-bash-boilerplate.sha256sum" "${manifest}"
        printf '\n# Corrupted asset\n' >> "${release_dir}/${asset}"
        ;;
      multiple-records) cat "${release_dir}/octivi-bash-boilerplate.sha256sum" >> "${manifest}" ;;
      wrong-hash) printf '%064d  %s\n' 0 "${asset}" > "${manifest}" ;;
      malformed-hash) printf 'invalid  %s\n' "${asset}" > "${manifest}" ;;
      uppercase) sed -i -E 's/^[0-9a-f]{64}/\U&/' "${manifest}" ;;
      binary) sed -i 's/  / */' "${manifest}" ;;
      no-lf) truncate -s -1 "${manifest}" ;;
      empty) : > "${manifest}" ;;
      extra-blank-line) printf '\n' >> "${manifest}" ;;
      tampered-asset) printf '\n# Corrupted asset\n' >> "${release_dir}/${asset}" ;;
      *) fail "Unknown download test case: ${invalid_case}" ;;
    esac

    run_and_capture "${UPDATE_OBB}" -u 2.0.0 "${tmp}/full.sh" "${tmp}/header.sh"
    assert_status 1
    assert_equal "${CAPTURED_STDOUT}" ''
    assert_str_contains "${CAPTURED_STDERR}" "${asset}.sha256sum"
    assert_update_targets_unchanged "${tmp}"
  done
}

test_legacy_release_is_unsupported() {
  local tmp="${TEST_DIR}" asset
  local release_dir="${tmp}/release/v1.3.0"
  create_local_release "${release_dir}" octivi-bash-boilerplate octivi-bash-boilerplate-header
  for asset in octivi-bash-boilerplate octivi-bash-boilerplate-header; do
    mv -- "${release_dir}/${asset}.sha256sum" "${release_dir}/${asset}.sha256"
  done
  create_update_targets "${tmp}"
  run_and_capture env OBB_RELEASE_BASE_URL="file://${tmp}/release" \
    "${UPDATE_OBB}" -u 1.3.0 "${tmp}/full.sh" "${tmp}/header.sh"
  assert_status 1
  assert_str_contains "${CAPTURED_STDERR}" '.sha256sum'
  assert_update_targets_unchanged "${tmp}"
}

test_invalid_update_sources() {
  local tmp="${TEST_DIR}" invalid_case='' source_file=''
  local source_dir="${tmp}/source"
  local header="${source_dir}/octivi-bash-boilerplate-header"
  local full="${source_dir}/octivi-bash-boilerplate"
  mkdir -- "${source_dir}"
  cp -- "${UPDATE_OBB}" "${source_dir}/"
  create_update_targets "${tmp}"

  for invalid_case in empty directory unclosed-strip orphan-strip nested-strip stripped-code; do
    cp -- "${OBB_HEADER_TEMPLATE}" "${header}"
    cp -- "${OBB_FULL_TEMPLATE}" "${full}"
    source_file="${header}"
    case "${invalid_case}" in
      empty) source_file="${full}"; : > "${full}" ;;
      directory) rm -- "${header}"; mkdir -- "${header}" ;;
      unclosed-strip) printf '# OBB:STRIP-BEGIN\n' >> "${header}" ;;
      orphan-strip) printf '# OBB:STRIP-END\n' >> "${header}" ;;
      nested-strip) printf '%s\n' '# OBB:STRIP-BEGIN' '# OBB:STRIP-BEGIN' '# OBB:STRIP-END' '# OBB:STRIP-END' >> "${header}" ;;
      stripped-code)
        printf '%s\n' '# OBB:STRIP-BEGIN' 'set -euo pipefail' '# OBB:STRIP-END' > "${header}"
        ;;
      *) fail "Unknown source test case: ${invalid_case}" ;;
    esac

    run_and_capture "${source_dir}/octivi-bash-boilerplate-update" "${tmp}/header.sh" "${tmp}/full.sh"
    assert_status 1
    assert_equal "${CAPTURED_STDOUT}" ''
    assert_str_contains "${CAPTURED_STDERR}" "${source_file}"
    assert_update_targets_unchanged "${tmp}"
    if [[ ${invalid_case} == directory ]]; then
      rmdir -- "${header}"
    fi
  done

  # A correctly checksummed download must still pass source validation.
  local release_dir="${tmp}/release/v2.0.0"
  create_local_release "${release_dir}" octivi-bash-boilerplate octivi-bash-boilerplate-header
  printf '# OBB:STRIP-BEGIN\n' >> "${release_dir}/octivi-bash-boilerplate-header"
  (cd -- "${release_dir}" && sha256sum octivi-bash-boilerplate-header > octivi-bash-boilerplate-header.sha256sum)
  run_and_capture env OBB_RELEASE_BASE_URL="file://${tmp}/release" \
    "${UPDATE_OBB}" --use 2.0.0 "${tmp}/full.sh" "${tmp}/header.sh"
  assert_status 1
  assert_equal "${CAPTURED_STDOUT}" ''
  assert_str_contains "${CAPTURED_STDERR}" 'Cannot prepare source'
  assert_update_targets_unchanged "${tmp}"
}

test_update_source_variations() {
  local tmp="${TEST_DIR}"
  local source_dir="${tmp}/source"
  mkdir -- "${source_dir}"
  cp -- "${UPDATE_OBB}" "${OBB_HEADER_TEMPLATE}" "${OBB_FULL_TEMPLATE}" "${source_dir}/"
  create_update_targets "${tmp}"

  # Older releases use the shorthand strict-mode declaration.
  sed -i 's/^set -o errexit -o nounset -o pipefail$/set -euo pipefail/' "${source_dir}/octivi-bash-boilerplate-header"
  # Library strip-like comments remain literal, and source code is never executed.
  printf '\n# OBB:STRIP-BEGIN\nexit 99\n' >> "${source_dir}/octivi-bash-boilerplate"

  run_and_capture "${source_dir}/octivi-bash-boilerplate-update" "${tmp}/header.sh" "${tmp}/full.sh"
  assert_status 0
  assert_file_contains "${tmp}/header.sh" 'set -euo pipefail'
  assert_file_not_contains "${tmp}/header.sh" '# OBB:STRIP-BEGIN'
  assert_file_contains "${tmp}/full.sh" '# OBB:STRIP-BEGIN'
  assert_file_contains "${tmp}/full.sh" 'exit 99'
}

test_unreadable_target_file_fails() {
  local tmp="${TEST_DIR}"
  local file=''
  file="${tmp}/unreadable.sh"

  # Root may bypass DAC file permissions, so this check would not be reliable.
  if require_root; then
    warning "SKIPPED unreadable_target_file_fails (running as root)"
    return
  fi

  printf '%s\n' '# >>> OBB:BEGIN variant=header source=local version=old' OLD '# <<< OBB:END' > "${file}"

  chmod 000 "${file}"
  run_and_capture "${UPDATE_OBB}" "${file}"
  chmod 600 "${file}"

  assert_status "1"
  assert_str_contains "${CAPTURED_STDERR}" "Cannot read file: ${file}"
}

run_updater_tests() {
  run_test test_help_shows_variant_values
  run_test test_updates_single_header_block
  run_test test_update_preserves_file_and_link
  run_test test_update_write_failure_and_signal
  run_test test_update_read_failure
  run_test test_update_comparison_error
  run_test test_updates_multiple_blocks_with_mixed_variants
  run_test test_invalid_marker_variants
  run_test test_invalid_update_options
  run_test test_missing_update_commands
  run_test test_target_names_with_dashes_and_spaces
  run_test test_file_without_markers_is_skipped
  run_test test_orphan_end_marker_fails
  run_test test_missing_end_marker_fails
  run_test test_nested_begin_marker_fails
  run_test test_release_assets_from_local_file_url
  run_test test_invalid_update_downloads
  run_test test_legacy_release_is_unsupported
  run_test test_invalid_update_sources
  run_test test_update_source_variations
  run_test test_unreadable_target_file_fails
}
