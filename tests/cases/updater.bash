# shellcheck shell=bash
# Variables are supplied by tests/run and the shared helpers.
# shellcheck disable=SC2154
# SPDX-FileCopyrightText: 2026  IMAGIN sp. z o.o.
# SPDX-FileContributor: Marcin Engelmann <mengelmann@octivi.com>
# SPDX-License-Identifier: MIT
#
# Part of the Octivi Bash Boilerplate (OBB) project (https://github.com/octivi/bash-boilerplate)
# Maintained by Octivi's DevOps team (https://octivi.com/devops)

read_template_line() {
  local file="$1"
  local pattern="$2"
  local line=''
  line="$(grep -m1 -E "${pattern}" "${file}" || true)"
  [[ -n ${line} ]] || fail "read_template_line: pattern '${pattern}' not found in ${file}"
  printf "%s\n" "${line}"
}

test_help_shows_variant_values() {
  run_and_capture "${UPDATE_OBB}" --help
  assert_status "0"
  assert_str_contains "${CAPTURED_STDERR}" "--variant full|header"
  assert_str_not_contains "${CAPTURED_STDERR}" "--variant auto|full|header"
  assert_str_contains "${CAPTURED_STDERR}" 'e.g. v1.3.0'

  run_and_capture bash -s -- --help < "${UPDATE_OBB}"
  assert_status "0"
  assert_str_contains "${CAPTURED_STDERR}" "--variant full|header"

  run_and_capture bash -s -- target.sh < "${UPDATE_OBB}"
  assert_status "2"
  assert_str_contains "${CAPTURED_STDERR}" "--use VERSION"
}

test_updates_single_header_block() {
  local tmp="${TEST_DIR}"
  local file=''
  local header_signature=''
  file="${tmp}/single-header.sh"
  header_signature="$(set -e; read_template_line "${OBB_HEADER_TEMPLATE}" '^# Octivi Bash Boilerplate \(OBB\) Header$')"

  printf '%s\n' '#!/usr/bin/env bash' \
    '# >>> OBB:BEGIN variant=header source=local version=old' OLD '# <<< OBB:END' > "${file}"

  run_and_capture "${UPDATE_OBB}" "${file}"
  assert_status "0"
  assert_str_contains "${CAPTURED_STDOUT}" "UPDATED ${file}"
  assert_file_contains "${file}" "# >>> OBB:BEGIN variant=header source=local version=local"
  assert_file_contains "${file}" "${header_signature}"
  assert_file_not_contains "${file}" "SPDX-License-Identifier:"
}

test_update_preserves_file_and_link() {
  local tmp="${TEST_DIR}"
  local metadata=''
  local actual=''
  local status=0
  mkdir "${tmp}/staging" "${tmp}/targets"
  local file="${tmp}/targets/script.sh"
  local link="${tmp}/targets/link.sh"

  printf 'prefix\t \000\n# >>> OBB:BEGIN variant=header\nOLD\n# <<< OBB:END\nlast line\t ' > "${file}"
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
    printf 'prefix\t \000\n# >>> OBB:BEGIN variant=header source=local version=local\n'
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

  run_and_capture env TMPDIR="${tmp}/staging" "${UPDATE_OBB}" "${file}"
  assert_status 0
  assert_str_contains "${CAPTURED_STDERR}" 'already up to date'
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

test_update_comparison_error() {
  local tmp="${TEST_DIR}"
  local status=0
  local real_cmp=''
  local cmp_status=''
  local actual=''
  mkdir "${tmp}/bin" "${tmp}/targets" "${tmp}/staging"
  local failed="${tmp}/targets/failed.sh"
  local changed="${tmp}/targets/changed.sh"
  local identical="${tmp}/targets/identical.sh"
  printf '%s\n' '# >>> OBB:BEGIN variant=header' OLD '# <<< OBB:END' > "${tmp}/original"
  cp "${tmp}/original" "${identical}"
  "${UPDATE_OBB}" "${identical}" > /dev/null
  cp -p "${identical}" "${tmp}/expected"

  cat <<'EOF' > "${tmp}/bin/cmp"
#!/usr/bin/env bash
if [[ ${@: -2:1} == "${FAIL_TARGET}" ]]; then
  exit "${CMP_STATUS}"
fi
exec "${REAL_CMP}" "$@"
EOF
  chmod +x "${tmp}/bin/cmp"
  real_cmp="$(command -v cmp)"

  for cmp_status in 2 42; do
    cp "${tmp}/original" "${failed}"
    cp "${tmp}/original" "${changed}"
    chmod 751 "${failed}"
    status=0
    PATH="${tmp}/bin:${PATH}" TMPDIR="${tmp}/staging" FAIL_TARGET="${failed}" \
      CMP_STATUS="${cmp_status}" REAL_CMP="${real_cmp}" \
      "${UPDATE_OBB}" "${failed}" "${identical}" "${changed}" > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
    assert_equal "${status}" 1
    assert_file_contains "${tmp}/stderr" "Cannot compare file: ${failed} (cmp status ${cmp_status})"
    assert_file_not_contains "${tmp}/stdout" "${failed}"
    assert_file_contains "${tmp}/stderr" "SKIPPED ${identical} (already up to date)"
    assert_file_contains "${tmp}/stdout" "UPDATED ${changed}"
    assert_file_contains "${tmp}/stdout" 'SUMMARY total=3 updated=1 skipped=1 failed=1'
    cmp -s "${failed}" "${tmp}/original" || fail "Comparison error changed target"
    cmp -s "${identical}" "${tmp}/expected" || fail "Identical target changed"
    cmp -s "${changed}" "${tmp}/expected" || fail "Different target was not updated"
    actual="$(stat -c '%a' "${failed}")"
    assert_equal "${actual}" 751
    actual="$(ls -A "${tmp}/targets")"
    assert_equal "${actual}" $'changed.sh\nfailed.sh\nidentical.sh'
    actual="$(ls -A "${tmp}/staging")"
    assert_equal "${actual}" ''
  done
}

test_update_target_conflict() {
  local tmp="${TEST_DIR}" mode='' status=0 original_inode='' actual='' real_cmp=''
  mkdir -- "${tmp}/bin" "${tmp}/targets" "${tmp}/staging"
  local target="${tmp}/targets/conflict.sh"
  local next="${tmp}/targets/next.sh"
  printf '%s\n' prefix '# >>> OBB:BEGIN variant=header' OLD '# <<< OBB:END' suffix > "${tmp}/original"
  cp -- "${tmp}/original" "${tmp}/expected"
  "${UPDATE_OBB}" "${tmp}/expected" > /dev/null

  # Intervene once after the output comparison, or during the final input comparison.
  cat <<'EOF' > "${tmp}/bin/cmp"
#!/usr/bin/env bash
set -euo pipefail
status=0
"${REAL_CMP}" "$@" || status=$?
if [[ ! -e ${CONFLICT_LOG} ]]; then
  if [[ ${CONFLICT_MODE} == late-edit ]]; then
    [[ ${@: -2:1} == "${CONFLICT_TARGET}" && ${@: -1} != */.obb-update.* ]] || exit "${status}"
  else
    [[ ${@: -1} == */.obb-update.* ]] || exit "${status}"
  fi
  case "${CONFLICT_MODE}" in
    edit|late-edit) printf 'USER CHANGE\n' >> "${CONFLICT_TARGET}" ;;
    replacement)
      # Identical bytes, different inode.
      cp -p -- "${CONFLICT_TARGET}" "${CONFLICT_TARGET}.new"
      mv -fT -- "${CONFLICT_TARGET}.new" "${CONFLICT_TARGET}"
      ;;
    *) exit 99 ;;
  esac
  printf 'conflict injected\n' > "${CONFLICT_LOG}"
fi
exit "${status}"
EOF
  chmod +x "${tmp}/bin/cmp"
  real_cmp="$(command -v cmp)"

  for mode in edit replacement late-edit; do
    cp -- "${tmp}/original" "${target}"
    cp -- "${tmp}/original" "${next}"
    chmod 751 "${target}"
    original_inode="$(stat -c '%d:%i' -- "${target}")"
    cp -- "${tmp}/original" "${tmp}/user-content"
    if [[ ${mode} != replacement ]]; then
      printf 'USER CHANGE\n' >> "${tmp}/user-content"
    fi

    status=0
    PATH="${tmp}/bin:${PATH}" TMPDIR="${tmp}/staging" REAL_CMP="${real_cmp}" \
      CONFLICT_MODE="${mode}" CONFLICT_TARGET="${target}" CONFLICT_LOG="${tmp}/conflict.log" \
      "${UPDATE_OBB}" "${target}" "${next}" > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
    assert_file_contains "${tmp}/conflict.log" 'conflict injected'
    rm -- "${tmp}/conflict.log"
    assert_equal "${status}" 1
    assert_file_contains "${tmp}/stderr" "Target changed during update: ${target}"
    assert_file_not_contains "${tmp}/stdout" "${target}"
    assert_file_contains "${tmp}/stdout" "UPDATED ${next}"
    assert_file_contains "${tmp}/stdout" 'SUMMARY total=2 updated=1 skipped=0 failed=1'
    cmp -s -- "${target}" "${tmp}/user-content" || fail "${mode} lost user content"
    cmp -s -- "${next}" "${tmp}/expected" || fail "${mode} prevented the next update"
    actual="$(stat -c '%a' -- "${target}")"
    assert_equal "${actual}" 751
    actual="$(stat -c '%d:%i' -- "${target}")"
    if [[ ${mode} == replacement ]]; then
      [[ ${actual} != "${original_inode}" ]] || fail 'Replacement retained original inode'
    else
      assert_equal "${actual}" "${original_inode}"
    fi
    actual="$(ls -A "${tmp}/targets")"
    assert_equal "${actual}" $'conflict.sh\nnext.sh'
    actual="$(ls -A "${tmp}/staging")"
    assert_equal "${actual}" ''
  done
}

test_updates_multiple_blocks_with_mixed_variants() {
  local tmp="${TEST_DIR}"
  local file=''
  local full_signature=''
  file="${tmp}/mixed-variants.sh"
  full_signature="$(set -e; read_template_line "${OBB_FULL_TEMPLATE}" '^if ! is_sourced; then$')"

  printf '%s\n' \
    'line-a' \
    '# >>> OBB:BEGIN variant=header source=local version=old' \
    'OLD_HEADER' \
    '# <<< OBB:END' \
    'line-b' \
    '# >>> OBB:BEGIN version=old source=local variant=full' \
    'OLD_FULL' \
    '# <<< OBB:END' \
    'line-c' > "${file}"

  run_and_capture "${UPDATE_OBB}" "${file}"
  assert_status "0"
  assert_file_contains "${file}" "# >>> OBB:BEGIN variant=header source=local version=local"
  assert_file_contains "${file}" "# >>> OBB:BEGIN variant=full source=local version=local"
  assert_file_contains "${file}" "${full_signature}"
}

test_cli_variant_overrides_marker_variant() {
  local tmp="${TEST_DIR}"
  local file=''
  file="${tmp}/override-variant.sh"

  printf '%s\n' \
    '# >>> OBB:BEGIN variant=header source=local version=old' \
    'OLD' \
    '# <<< OBB:END' > "${file}"

  run_and_capture "${UPDATE_OBB}" --variant full "${file}"
  assert_status "0"
  assert_file_contains "${file}" "# >>> OBB:BEGIN variant=full source=local version=local"
  assert_file_not_contains "${file}" "# >>> OBB:BEGIN variant=header source=local version=local"
}

test_missing_variant_without_override_fails() {
  local tmp="${TEST_DIR}"
  local file=''
  file="${tmp}/missing-variant.sh"

  printf '%s\n' \
    '# >>> OBB:BEGIN source=local version=old' \
    'OLD' \
    '# <<< OBB:END' > "${file}"

  run_and_capture "${UPDATE_OBB}" "${file}"
  assert_status "1"
  assert_str_contains "${CAPTURED_STDERR}" "missing variant for marked OBB block #1"

  run_and_capture "${UPDATE_OBB}" --variant header "${file}"
  assert_status "0"
  assert_file_contains "${file}" "# >>> OBB:BEGIN variant=header source=local version=local"
}

test_invalid_marker_variants() {
  local tmp="${TEST_DIR}" attributes='' file='' variant=''
  local -a options=()
  file="${tmp}/invalid-marker"

  for attributes in 'variant=fuller' 'badvariant=header' 'variant=header variant=full' \
    'variant=header variant=header' 'variant=' 'variant=unknown'; do
    printf '%s\n' '# >>> OBB:BEGIN variant=header' OLD '# <<< OBB:END' \
      "# >>> OBB:BEGIN ${attributes}" OLD '# <<< OBB:END' > "${tmp}/original"
    cp -- "${tmp}/original" "${file}"
    for variant in '' header; do
      # An unrelated attribute is equivalent to an omitted variant.
      [[ ${attributes} == badvariant=* && -n ${variant} ]] && continue
      options=()
      [[ -z ${variant} ]] || options=(--variant "${variant}")
      run_and_capture "${UPDATE_OBB}" "${options[@]}" "${file}"
      assert_status "1"
      assert_str_contains "${CAPTURED_STDOUT}" "failed=1"
      cmp -s -- "${tmp}/original" "${file}" || fail "Invalid marker changed ${file}: ${attributes}"
    done
  done
}

test_invalid_update_options() {
  local tmp="${TEST_DIR}" base_url='' option='' value='' status=0 staging_entries=''
  local -a options=() invalid_values=()
  mkdir -- "${tmp}/bin" "${tmp}/staging"
  cat <<'EOF' > "${tmp}/bin/curl"
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${CURL_LOG}"
exit 99
EOF
  chmod +x "${tmp}/bin/curl"
  printf '%s\n' '# >>> OBB:BEGIN variant=header' OLD '# <<< OBB:END' > "${tmp}/header.original"
  printf '%s\n' '# >>> OBB:BEGIN variant=full' OLD '# <<< OBB:END' > "${tmp}/full.original"
  cp -- "${tmp}/header.original" "${tmp}/header.sh"
  cp -- "${tmp}/full.original" "${tmp}/full.sh"

  for base_url in '' "file://${tmp}"; do
    for option in -u --use --variant; do
      invalid_values=('' --help -- -u --use --variant $' \t\n')
      if [[ ${option} == --variant ]]; then
        invalid_values+=(auto unknown fuller)
      else
        invalid_values+=(latest V1.3.0 v1.3 v1.3.0.1 v1.3.0/../v1.2.0 'v1.3.0?x' 'v1.3.0#x' $'v1.3.0\n'
          v1.3.0- v1.3.0+ v1.3.0-rc..1 v1.3.0+build. 'v1.3.0%2fother')
        if [[ -z ${base_url} ]]; then
          invalid_values+=(v1.3.0-rc.1 v1.3.0+build.1)
        fi
      fi
      for value in missing "${invalid_values[@]}"; do
        options=("${option}")
        [[ ${value} == missing ]] || options+=("${value}")
        status=0
        PATH="${tmp}/bin:${PATH}" CURL_LOG="${tmp}/curl.log" TMPDIR="${tmp}/staging" \
          OBB_REPO=octivi/bash-boilerplate OBB_RELEASE_BASE_URL="${base_url}" \
          "${UPDATE_OBB}" "${tmp}/header.sh" "${tmp}/full.sh" "${options[@]}" \
          > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
        [[ ${status} == 2 ]] || fail "${option} '${value}' returned ${status}"
        [[ ! -s ${tmp}/stdout ]] || fail "${option} '${value}' produced stdout"
        assert_file_contains "${tmp}/stderr" "${option}"
        [[ ! -e ${tmp}/curl.log ]] || fail "${option} '${value}' started a download"
        staging_entries=$(ls -A -- "${tmp}/staging")
        [[ -z ${staging_entries} ]] || fail "${option} '${value}' left temporary files"
        cmp -s -- "${tmp}/header.original" "${tmp}/header.sh" || fail "${option} changed header target"
        cmp -s -- "${tmp}/full.original" "${tmp}/full.sh" || fail "${option} changed full target"
      done
    done
  done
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
    '# >>> OBB:BEGIN variant=full source=local version=old' \
    'NO_END' > "${file}"

  run_and_capture "${UPDATE_OBB}" "${file}"
  assert_status "1"
  assert_str_contains "${CAPTURED_STDERR}" "OBB BEGIN marker without matching END marker"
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
  local tmp="${TEST_DIR}"
  local release_root=''
  local release_tag='v9.9.9'
  local release_dir=''
  local version='' tag=''
  local asset=''
  local other_asset=''
  local manifest=''
  local invalid_case=''
  local status=0
  local header_target=''
  local full_target=''
  release_root="${tmp}/release"
  release_dir="${release_root}/${release_tag}"
  create_local_release "${release_dir}" octivi-bash-boilerplate octivi-bash-boilerplate-header

  header_target="${tmp}/header.sh"
  full_target="${tmp}/full.sh"
  printf '%s\n' \
    '# >>> OBB:BEGIN variant=header source=local version=old' \
    'OLD' \
    '# <<< OBB:END' > "${tmp}/header.original"
  printf '%s\n' \
    '# >>> OBB:BEGIN variant=full source=local version=old' \
    'OLD' \
    '# <<< OBB:END' > "${tmp}/full.original"
  cp "${tmp}/header.original" "${header_target}"
  cp "${tmp}/full.original" "${full_target}"

  run_and_capture env OBB_RELEASE_BASE_URL="file://${release_root}" "${UPDATE_OBB}" -u 9.9.9 "${header_target}" "${full_target}"
  assert_status "0"
  assert_file_contains "${header_target}" "# >>> OBB:BEGIN variant=header source=github version=v9.9.9"
  assert_file_contains "${full_target}" "# >>> OBB:BEGIN variant=full source=github version=v9.9.9"
  assert_str_contains "${CAPTURED_STDOUT}" "SUMMARY total=2 updated=2 skipped=0 failed=0"

  for version in 1.3.0 v1.3.0 01.03.00 v1.3.0-rc.1 v1.3.0+build.2 1.3.0-rc.1+build.2 v1.3.0-rc.1+build.2; do
    tag="v${version#v}"
    if [[ ! -d ${release_root}/${tag} ]]; then
      cp -R -- "${release_dir}" "${release_root}/${tag}"
    fi
    cp -- "${tmp}/header.original" "${header_target}"
    cp -- "${tmp}/full.original" "${full_target}"
    run_and_capture env OBB_RELEASE_BASE_URL="file://${release_root}" "${UPDATE_OBB}" --use "${version}" "${header_target}" "${full_target}"
    assert_status 0
    assert_file_contains "${header_target}" "# >>> OBB:BEGIN variant=header source=github version=${tag}"
    assert_file_contains "${full_target}" "# >>> OBB:BEGIN variant=full source=github version=${tag}"
    assert_str_contains "${CAPTURED_STDOUT}" "SUMMARY total=2 updated=2 skipped=0 failed=0"
  done

  cp "${tmp}/full.original" "${full_target}"
  run_and_capture env OBB_RELEASE_BASE_URL="file://${release_root}" bash -s -- -u 9.9.9 "${full_target}" < "${UPDATE_OBB}"
  assert_status "0"
  assert_file_contains "${full_target}" "# >>> OBB:BEGIN variant=full source=github version=v9.9.9"

  for asset in octivi-bash-boilerplate octivi-bash-boilerplate-header; do
    other_asset=octivi-bash-boilerplate
    if [[ ${asset} == "${other_asset}" ]]; then
      other_asset=octivi-bash-boilerplate-header
    fi
    manifest="${release_dir}/${asset}.sha256"
    cp "${manifest}" "${tmp}/valid.sha256"
    cp "${release_dir}/${asset}" "${tmp}/valid-asset"
    for invalid_case in foreign-name multiple-records wrong-hash malformed-hash empty extra-blank-line tampered-asset; do
      case "${invalid_case}" in
        foreign-name)
          cp "${release_dir}/${other_asset}.sha256" "${manifest}"
          printf '\n# Corrupted asset\n' >> "${release_dir}/${asset}"
          ;;
        multiple-records) cat "${tmp}/valid.sha256" "${release_dir}/${other_asset}.sha256" > "${manifest}" ;;
        wrong-hash) printf '%064d  %s\n' 0 "${asset}" > "${manifest}" ;;
        malformed-hash) printf 'invalid  %s\n' "${asset}" > "${manifest}" ;;
        empty) : > "${manifest}" ;;
        extra-blank-line)
          cp "${tmp}/valid.sha256" "${manifest}"
          printf '\n' >> "${manifest}"
          ;;
        tampered-asset)
          cp "${tmp}/valid.sha256" "${manifest}"
          printf '\n# Corrupted asset\n' >> "${release_dir}/${asset}"
          ;;
        *) fail "Unknown checksum test case: ${invalid_case}" ;;
      esac
      cp "${tmp}/header.original" "${header_target}"
      cp "${tmp}/full.original" "${full_target}"
      status=0
      OBB_RELEASE_BASE_URL="file://${release_root}" "${UPDATE_OBB}" -u 9.9.9 "${header_target}" "${full_target}" \
        > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
      [[ ${status} == 1 ]] || fail "${asset}: ${invalid_case} returned ${status}"
      [[ ! -s "${tmp}/stdout" ]] || fail "${asset}: ${invalid_case} produced stdout"
      assert_file_contains "${tmp}/stderr" "${asset}.sha256"
      cmp -s "${tmp}/header.original" "${header_target}" || fail "${asset}: ${invalid_case} changed header target"
      cmp -s "${tmp}/full.original" "${full_target}" || fail "${asset}: ${invalid_case} changed full target"
      cp "${tmp}/valid-asset" "${release_dir}/${asset}"
    done
    cp "${tmp}/valid.sha256" "${manifest}"
  done
}

test_invalid_update_sources() {
  local tmp="${TEST_DIR}"
  local asset=''
  local invalid_case=''
  local mode=''
  local status=0
  local -a updater=()
  mkdir -p "${tmp}/v9.9.9"
  cp "${UPDATE_OBB}" "${tmp}/v9.9.9/"
  printf '%s\n' '# >>> OBB:BEGIN variant=header' 'OLD' '# <<< OBB:END' > "${tmp}/header.original"
  printf '%s\n' '# >>> OBB:BEGIN variant=full' 'OLD' '# <<< OBB:END' > "${tmp}/full.original"

  for mode in local release; do
    updater=("${tmp}/v9.9.9/octivi-bash-boilerplate-update")
    if [[ ${mode} == release ]]; then
      updater+=(--use 9.9.9)
    fi
    for asset in octivi-bash-boilerplate-header octivi-bash-boilerplate; do
      for invalid_case in empty directory unclosed-strip orphan-strip nested-strip stripped-code comments syntax incomplete missing-symbol; do
        if [[ ${mode} == release && ${invalid_case} == directory ]]; then
          continue
        fi
        cp "${OBB_HEADER_TEMPLATE}" "${tmp}/v9.9.9/"
        cp "${OBB_FULL_TEMPLATE}" "${tmp}/v9.9.9/"
        case "${invalid_case}" in
          empty) : > "${tmp}/v9.9.9/${asset}" ;;
          directory)
            rm "${tmp}/v9.9.9/${asset}"
            mkdir "${tmp}/v9.9.9/${asset}"
            ;;
          unclosed-strip) printf '# OBB:STRIP-BEGIN\n' >> "${tmp}/v9.9.9/${asset}" ;;
          orphan-strip) printf '# OBB:STRIP-END\n' >> "${tmp}/v9.9.9/${asset}" ;;
          nested-strip) printf '%s\n' '# OBB:STRIP-BEGIN' '# OBB:STRIP-BEGIN' '# OBB:STRIP-END' '# OBB:STRIP-END' >> "${tmp}/v9.9.9/${asset}" ;;
          stripped-code)
            [[ ${asset} == octivi-bash-boilerplate-header ]] || continue
            printf '%s\n' '# comment' '# OBB:STRIP-BEGIN' 'set -euo pipefail' '# OBB:STRIP-END' > "${tmp}/v9.9.9/${asset}"
            ;;
          comments) printf '# only a comment\n\n' > "${tmp}/v9.9.9/${asset}" ;;
          syntax) printf 'if\n' >> "${tmp}/v9.9.9/${asset}" ;;
          incomplete) printf 'echo incomplete\n' > "${tmp}/v9.9.9/${asset}" ;;
          missing-symbol)
            if [[ ${asset} == octivi-bash-boilerplate-header ]]; then
              sed -i '/^IFS=/d' "${tmp}/v9.9.9/${asset}"
            else
              sed -i 's/^function print()/function other_print()/' "${tmp}/v9.9.9/${asset}"
            fi
            ;;
          *) fail "Unknown source test case: ${invalid_case}" ;;
        esac
        if [[ ${mode} == release ]]; then
          (cd "${tmp}/v9.9.9" && sha256sum octivi-bash-boilerplate > octivi-bash-boilerplate.sha256 &&
            sha256sum octivi-bash-boilerplate-header > octivi-bash-boilerplate-header.sha256)
        fi
        cp "${tmp}/header.original" "${tmp}/header.sh"
        cp "${tmp}/full.original" "${tmp}/full.sh"
        status=0
        OBB_RELEASE_BASE_URL="file://${tmp}" "${updater[@]}" "${tmp}/header.sh" "${tmp}/full.sh" \
          > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
        [[ ${status} == 1 ]] || fail "${mode}: ${asset}: ${invalid_case} returned ${status}"
        [[ ! -s "${tmp}/stdout" ]] || fail "${asset}: ${invalid_case} produced stdout"
        assert_file_contains "${tmp}/stderr" "/${asset}"
        cmp -s "${tmp}/header.original" "${tmp}/header.sh" || fail "${asset}: ${invalid_case} changed header target"
        cmp -s "${tmp}/full.original" "${tmp}/full.sh" || fail "${asset}: ${invalid_case} changed full target"
        if [[ ${invalid_case} == directory ]]; then
          rmdir "${tmp}/v9.9.9/${asset}"
        fi
      done
    done
  done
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
  run_test "help_shows_variant_values" test_help_shows_variant_values
  run_test "updates_single_header_block" test_updates_single_header_block
  run_test "update_preserves_file_and_link" test_update_preserves_file_and_link
  run_test "update_write_failure_and_signal" test_update_write_failure_and_signal
  run_test "update_comparison_error" test_update_comparison_error
  run_test "update_target_conflict" test_update_target_conflict
  run_test "updates_multiple_blocks_with_mixed_variants" test_updates_multiple_blocks_with_mixed_variants
  run_test "cli_variant_overrides_marker_variant" test_cli_variant_overrides_marker_variant
  run_test "missing_variant_without_override_fails" test_missing_variant_without_override_fails
  run_test "invalid_marker_variants" test_invalid_marker_variants
  run_test "invalid_update_options" test_invalid_update_options
  run_test "target_names_with_dashes_and_spaces" test_target_names_with_dashes_and_spaces
  run_test "file_without_markers_is_skipped" test_file_without_markers_is_skipped
  run_test "orphan_end_marker_fails" test_orphan_end_marker_fails
  run_test "missing_end_marker_fails" test_missing_end_marker_fails
  run_test "nested_begin_marker_fails" test_nested_begin_marker_fails
  run_test "release_assets_from_local_file_url" test_release_assets_from_local_file_url
  run_test "invalid_update_sources" test_invalid_update_sources
  run_test "unreadable_target_file_fails" test_unreadable_target_file_fails
}
