# shellcheck shell=bash
# Variables are supplied by tests/run and the shared helpers.
# shellcheck disable=SC2154
# SPDX-FileCopyrightText: 2026  IMAGIN sp. z o.o.
# SPDX-FileContributor: Marcin Engelmann <mengelmann@octivi.com>
# SPDX-License-Identifier: MIT
#
# Part of the Octivi Bash Boilerplate (OBB) project (https://github.com/octivi/bash-boilerplate)
# Maintained by Octivi's DevOps team (https://octivi.com/devops)

test_installer_from_local_file_url() {
  local tmp="${TEST_DIR}"
  local release_dir=''
  local older_release_dir=''
  local asset=''
  local invalid_case=''
  local real_curl=''
  local real_install=''
  local real_bash='' real_mv=''
  local failure='' initial='' status=0 dest_entries=''
  local mode=''
  local expected_mode=''
  local staging_entries=''
  local -a installer=()
  release_dir="${tmp}/release/v9.9.9"
  older_release_dir="${tmp}/release/v9.9.8"
  mkdir -p "${tmp}/bin" "${tmp}/dest" "${tmp}/staging"
  create_local_release "${release_dir}" octivi-bash-boilerplate octivi-bash-boilerplate-header octivi-bash-boilerplate-update

  cp -R "${release_dir}" "${older_release_dir}"
  printf '\n# Older release\n' >> "${older_release_dir}/octivi-bash-boilerplate"
  (cd "${older_release_dir}" && sha256sum octivi-bash-boilerplate > octivi-bash-boilerplate.sha256)

  # Simulate the latest-release redirect and keep privileged writes in the test directory.
  cat <<'EOF' > "${tmp}/bin/curl"
#!/usr/bin/env bash
if [[ ${*: -1} == */releases/latest ]]; then
  printf '%s' 'https://github.com/octivi/bash-boilerplate/releases/tag/v9.9.9'
else
  args=()
  for arg in "$@"; do
    case "${arg}" in
      https://github.com/octivi/bash-boilerplate/releases/download/*)
        args+=("file://${RELEASE_ROOT}/${arg#*/releases/download/}")
        ;;
      *) args+=("${arg}") ;;
    esac
  done
  exec "${REAL_CURL}" "${args[@]}"
fi
EOF
  cat <<'EOF' > "${tmp}/bin/sudo"
#!/usr/bin/env bash
exec "$@"
EOF
  cat <<'EOF' > "${tmp}/bin/bash"
#!/bin/bash
# Redirect only the transaction's fixed system destination, including when tests run as root.
if [[ ${1:-} == -c && ${4:-} == /usr/local/share ]]; then
  exec "${REAL_BASH}" "${@:1:3}" "${INSTALL_DEST}" "${@:5}"
fi
exec "${REAL_BASH}" "$@"
EOF
  cat <<'EOF' > "${tmp}/bin/install"
#!/usr/bin/env bash
set -euo pipefail
[[ ${*: -1} == "${INSTALL_DEST}/.obb-install/new/"* ]]
printf '%s\n' "${@: -1}" >> "${INSTALL_LOG}"
if [[ ${FAIL_MODE:-} == staging && ${*: -1} == */octivi-bash-boilerplate-header ]]; then
  exit 73
fi
exec "${REAL_INSTALL}" "$@"
EOF
  cat <<'EOF' > "${tmp}/bin/mv"
#!/usr/bin/env bash
set -euo pipefail
source_path="${@: -2:1}"
if [[ ${source_path} == */.obb-install/new/* ]]; then
  case "${FAIL_MODE:-}:${source_path##*/}" in
    second:octivi-bash-boilerplate-header|third:octivi-bash-boilerplate-update|rollback:octivi-bash-boilerplate-update)
      exit 73
      ;;
    term:octivi-bash-boilerplate-header)
      "${REAL_MV}" "$@"
      kill -TERM "${PPID}"
      exit 0
      ;;
    parent-term:octivi-bash-boilerplate-header)
      "${REAL_MV}" "$@"
      kill -TERM "${INSTALL_PARENT}"
      sleep 0.3
      exit 0
      ;;
  esac
elif [[ ${FAIL_MODE:-} == rollback && ${source_path} == */.obb-install/backup/octivi-bash-boilerplate ]]; then
  exit 74
fi
exec "${REAL_MV}" "$@"
EOF
  chmod +x "${tmp}/bin/"*
  real_curl="$(command -v curl)"
  real_install="$(command -v install)"
  real_bash="$(command -v bash)"
  real_mv="$(command -v mv)"
  installer=(env -u OBB_VERSION PATH="${tmp}/bin:${PATH}" REAL_CURL="${real_curl}" REAL_INSTALL="${real_install}"
    REAL_BASH="${real_bash}" REAL_MV="${real_mv}" INSTALL_LOG="${tmp}/install.log" INSTALL_DEST="${tmp}/dest" TMPDIR="${tmp}/staging"
    RELEASE_ROOT="${tmp}/release")

  run_and_capture bash -o pipefail -c 'curl -fsSL "$1" | "${@:2}" bash' _ "file://${__my_dir}/../install" "${installer[@]}"
  assert_status "0"
  assert_str_contains "${CAPTURED_STDOUT}" "Octivi Bash Boilerplate v9.9.9 installed."
  for asset in octivi-bash-boilerplate octivi-bash-boilerplate-header octivi-bash-boilerplate-update; do
    cmp -s "${release_dir}/${asset}" "${tmp}/dest/${asset}" || fail "Installer did not install ${asset}"
    expected_mode=644
    if [[ ${asset} == octivi-bash-boilerplate-update ]]; then
      expected_mode=755
    fi
    mode="$(stat -c '%a' "${tmp}/dest/${asset}")"
    assert_equal "${mode}" "${expected_mode}"
  done
  staging_entries="$(ls -A "${tmp}/staging")"
  assert_equal "${staging_entries}" ""

  run_and_capture bash -o pipefail -c 'curl -fsSL "$1" | "${@:2}" OBB_VERSION=v9.9.8 bash' _ "file://${__my_dir}/../install" "${installer[@]}"
  assert_status "0"
  assert_str_contains "${CAPTURED_STDOUT}" "Octivi Bash Boilerplate v9.9.8 installed."
  for asset in octivi-bash-boilerplate octivi-bash-boilerplate-header octivi-bash-boilerplate-update; do
    cmp -s "${older_release_dir}/${asset}" "${tmp}/dest/${asset}" || fail "Installer did not select the specified version of ${asset}"
  done

  # Give every old artifact distinct content and non-default permissions.
  mkdir "${tmp}/original"
  for asset in octivi-bash-boilerplate octivi-bash-boilerplate-header octivi-bash-boilerplate-update; do
    printf 'Old %s\n' "${asset}" > "${tmp}/original/${asset}"
    chmod 640 "${tmp}/original/${asset}"
  done

  for initial in existing fresh; do
    for failure in staging second third term parent-term; do
      rm -f -- "${tmp}/dest/"*
      if [[ ${initial} == existing ]]; then
        cp -p -- "${tmp}/original/"* "${tmp}/dest/"
      fi

      status=0
      "${installer[@]}" OBB_VERSION=v9.9.9 FAIL_MODE="${failure}" \
        bash -c 'export INSTALL_PARENT=$$; exec "$@"' _ "${__my_dir}/../install" \
        > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
      if [[ ${failure} == *term ]]; then
        assert_equal "${status}" 143
      else
        assert_equal "${status}" 73
      fi
      assert_file_not_contains "${tmp}/stdout" ' installed.'
      if [[ ${initial} == existing ]]; then
        for asset in octivi-bash-boilerplate octivi-bash-boilerplate-header octivi-bash-boilerplate-update; do
          cmp -s "${tmp}/original/${asset}" "${tmp}/dest/${asset}" || fail "${failure} changed ${asset}"
          mode="$(stat -c '%a' "${tmp}/dest/${asset}")"
          assert_equal "${mode}" 640
        done
        dest_entries="$(ls -A "${tmp}/dest")"
        assert_equal "${dest_entries}" $'octivi-bash-boilerplate\noctivi-bash-boilerplate-header\noctivi-bash-boilerplate-update'
      else
        dest_entries="$(ls -A "${tmp}/dest")"
        assert_equal "${dest_entries}" ''
      fi
      staging_entries="$(ls -A "${tmp}/staging")"
      assert_equal "${staging_entries}" ''
      [[ -s "${tmp}/stderr" ]] || fail "Missing diagnostic for ${failure}"

      # A successful retry installs the entire release.
      run_and_capture "${installer[@]}" OBB_VERSION=v9.9.9 "${__my_dir}/../install"
      assert_status 0
      assert_str_contains "${CAPTURED_STDOUT}" 'v9.9.9 installed.'
      for asset in octivi-bash-boilerplate octivi-bash-boilerplate-header octivi-bash-boilerplate-update; do
        cmp -s "${release_dir}/${asset}" "${tmp}/dest/${asset}" || fail "Retry did not install ${asset}"
        expected_mode=644
        if [[ ${asset} == octivi-bash-boilerplate-update ]]; then
          expected_mode=755
        fi
        mode="$(stat -c '%a' "${tmp}/dest/${asset}")"
        assert_equal "${mode}" "${expected_mode}"
      done
      dest_entries="$(ls -A "${tmp}/dest")"
      assert_equal "${dest_entries}" $'octivi-bash-boilerplate\noctivi-bash-boilerplate-header\noctivi-bash-boilerplate-update'
      staging_entries="$(ls -A "${tmp}/staging")"
      assert_equal "${staging_entries}" ''
    done
  done

  # A collision in the last path must leave earlier paths and the collision untouched.
  asset=octivi-bash-boilerplate-update
  cp -p -- "${tmp}/original/"* "${tmp}/dest/"
  rm -- "${tmp}/dest/${asset}"
  for invalid_case in directory symlink dangling-symlink transaction; do
    case "${invalid_case}" in
      directory) mkdir "${tmp}/dest/${asset}" ;;
      symlink) ln -s "${tmp}/original/${asset}" "${tmp}/dest/${asset}" ;;
      dangling-symlink) ln -s "${tmp}/missing" "${tmp}/dest/${asset}" ;;
      transaction)
        mkdir "${tmp}/dest/.obb-install"
        printf 'existing transaction\n' > "${tmp}/dest/.obb-install/sentinel"
        ;;
      *) fail "Unknown collision: ${invalid_case}" ;;
    esac
    status=0
    "${installer[@]}" OBB_VERSION=v9.9.9 "${__my_dir}/../install" \
      > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
    assert_equal "${status}" 1
    assert_file_not_contains "${tmp}/stdout" ' installed.'
    for asset in octivi-bash-boilerplate octivi-bash-boilerplate-header; do
      cmp -s "${tmp}/original/${asset}" "${tmp}/dest/${asset}" || fail "Collision changed ${asset}"
      mode="$(stat -c '%a' "${tmp}/dest/${asset}")"
      assert_equal "${mode}" 640
    done
    asset=octivi-bash-boilerplate-update
    case "${invalid_case}" in
      directory) rmdir "${tmp}/dest/${asset}" ;;
      symlink|dangling-symlink)
        [[ -L "${tmp}/dest/${asset}" ]] || fail "Installer replaced symlink"
        dest_entries="$(readlink -- "${tmp}/dest/${asset}")"
        if [[ ${invalid_case} == symlink ]]; then
          assert_equal "${dest_entries}" "${tmp}/original/${asset}"
        else
          assert_equal "${dest_entries}" "${tmp}/missing"
        fi
        rm -- "${tmp}/dest/${asset}"
        ;;
      transaction)
        assert_file_contains "${tmp}/dest/.obb-install/sentinel" 'existing transaction'
        rm -- "${tmp}/dest/.obb-install/sentinel"
        rmdir "${tmp}/dest/.obb-install"
        ;;
      *) fail "Unknown collision: ${invalid_case}" ;;
    esac
    [[ ! -e "${tmp}/dest/.obb-install" ]] || fail "Collision left transaction files"
    staging_entries="$(ls -A "${tmp}/staging")"
    assert_equal "${staging_entries}" ''
  done

  # If rollback itself fails, report it and keep the original file available for recovery.
  cp -p -- "${tmp}/original/"* "${tmp}/dest/"
  status=0
  "${installer[@]}" OBB_VERSION=v9.9.9 FAIL_MODE=rollback "${__my_dir}/../install" \
    > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
  assert_equal "${status}" 73
  assert_file_not_contains "${tmp}/stdout" ' installed.'
  assert_file_contains "${tmp}/stderr" 'Failed to restore installation path'
  assert_file_contains "${tmp}/stderr" 'Installation recovery files retained'
  cmp -s "${tmp}/original/octivi-bash-boilerplate" "${tmp}/dest/.obb-install/backup/octivi-bash-boilerplate" \
    || fail "Rollback failure lost original library"
  cmp -s "${tmp}/original/octivi-bash-boilerplate-header" "${tmp}/dest/octivi-bash-boilerplate-header" \
    || fail "Rollback failure prevented restoring the header"
  mv -fT -- "${tmp}/dest/.obb-install/backup/octivi-bash-boilerplate" "${tmp}/dest/octivi-bash-boilerplate"
  rm -rf -- "${tmp}/dest/.obb-install"
  staging_entries="$(ls -A "${tmp}/staging")"
  assert_equal "${staging_entries}" ''

  : > "${tmp}/install.log"
  run_and_capture "${installer[@]}" OBB_VERSION=invalid "${__my_dir}/../install"
  assert_status "2"
  assert_str_contains "${CAPTURED_STDERR}" "Invalid release version"
  [[ ! -s "${tmp}/install.log" ]] || fail "Installer wrote files with invalid version"

  # Fail on the last artifact to prove that earlier verified files are not installed.
  asset=octivi-bash-boilerplate-update
  cp "${release_dir}/${asset}.sha256" "${tmp}/valid.sha256"
  cp "${release_dir}/${asset}" "${tmp}/valid-asset"
  for invalid_case in foreign-name multiple-records wrong-hash empty missing-manifest empty-asset bad-syntax; do
    cp "${tmp}/valid.sha256" "${release_dir}/${asset}.sha256"
    cp "${tmp}/valid-asset" "${release_dir}/${asset}"
    case "${invalid_case}" in
      foreign-name) cp "${release_dir}/octivi-bash-boilerplate.sha256" "${release_dir}/${asset}.sha256" ;;
      multiple-records) cat "${tmp}/valid.sha256" >> "${release_dir}/${asset}.sha256" ;;
      wrong-hash) printf '%064d  %s\n' 0 "${asset}" > "${release_dir}/${asset}.sha256" ;;
      empty) : > "${release_dir}/${asset}.sha256" ;;
      missing-manifest) rm "${release_dir}/${asset}.sha256" ;;
      empty-asset|bad-syntax)
        : > "${release_dir}/${asset}"
        if [[ ${invalid_case} == bad-syntax ]]; then
          printf 'if\n' > "${release_dir}/${asset}"
        fi
        (cd "${release_dir}" && sha256sum "${asset}" > "${asset}.sha256")
        ;;
      *) fail "Unknown installer test case: ${invalid_case}" ;;
    esac
    : > "${tmp}/install.log"
    run_and_capture "${installer[@]}" OBB_VERSION=v9.9.9 bash < "${__my_dir}/../install"
    [[ ${CAPTURED_STATUS} != 0 ]] || fail "Installer accepted ${invalid_case}"
    [[ ! -s "${tmp}/install.log" ]] || fail "Installer wrote files with ${invalid_case}"
    staging_entries="$(ls -A "${tmp}/staging")"
    assert_equal "${staging_entries}" ""
  done
}

run_install_tests() {
  run_test "installer_from_local_file_url" test_installer_from_local_file_url
}
