# shellcheck shell=bash
# Variables are supplied by tests/run and the shared helpers.
# shellcheck disable=SC2154
# SPDX-FileCopyrightText: 2026  IMAGIN sp. z o.o.
# SPDX-FileContributor: Marcin Engelmann <mengelmann@octivi.com>
# SPDX-License-Identifier: MIT
#
# Part of the Octivi Bash Boilerplate (OBB) project (https://github.com/octivi/bash-boilerplate)
# Maintained by Octivi's DevOps team (https://octivi.com/devops)

prepare_installer_fixture() {
  local tmp="${TEST_DIR}"
  local release_dir="${tmp}/release/v2.0.1" older_release_dir="${tmp}/release/v2.0.0"
  local asset='' physical_tmp=''
  mkdir -p "${tmp}/bin" "${tmp}/dest" "${tmp}/staging"
  create_local_release "${release_dir}" octivi-bash-boilerplate octivi-bash-boilerplate-header octivi-bash-boilerplate-update

  cp -R "${release_dir}" "${older_release_dir}"
  for asset in octivi-bash-boilerplate octivi-bash-boilerplate-header octivi-bash-boilerplate-update; do
    printf '\n# Older release\n' >> "${older_release_dir}/${asset}"
    (cd "${older_release_dir}" && sha256sum "${asset}" > "${asset}.sha256sum")
  done

  # Rewrite the destination in a private copy and verify it before any installer invocation.
  # shellcheck disable=SC2016
  sed 's|^  local destination="/usr/local/share"$|  local destination="${INSTALL_DEST}"|' \
    "${__my_dir}/../install" > "${tmp}/install"
  assert_file_contains "${tmp}/install" "  local destination=\"\${INSTALL_DEST}\""
  assert_file_not_contains "${tmp}/install" '/usr/local/share'
  physical_tmp="$(CDPATH='' cd -- "${tmp}" && pwd -P)"
  INSTALL_DEST="$(CDPATH='' cd -- "${tmp}/dest" && pwd -P)"
  [[ ! -L "${tmp}/dest" && ${INSTALL_DEST} == "${physical_tmp}/dest" && ${INSTALL_DEST} != /usr/local/share ]] \
    || fail 'Unsafe installation test destination'

  cp -- "${tmp}/install" "${release_dir}/install"
  cp -- "${tmp}/install" "${older_release_dir}/install"

  # Simulate the latest-release redirect and resolve downloads to local files.
  cat <<'MOCK' > "${tmp}/bin/curl"
#!/usr/bin/env bash
set -euo pipefail
printf 'curl\n' >> "${CURL_LOG}"
if [[ ${*: -1} == */releases/latest ]]; then
  printf 'latest\n' >> "${LATEST_LOG}"
  printf '%s' 'https://github.com/octivi/bash-boilerplate/releases/tag/v2.0.1'
else
  args=()
  for arg in "$@"; do
    case "${arg}" in
      https://github.com/octivi/bash-boilerplate/releases/latest/download/install)
        [[ ${FAIL_FETCH_INSTALL:-} != 1 ]] || exit 22
        args+=("file://${RELEASE_ROOT}/v2.0.1/install")
        ;;
      https://github.com/octivi/bash-boilerplate/releases/download/v*/install)
        [[ ${FAIL_FETCH_INSTALL:-} != 1 ]] || exit 22
        args+=("file://${RELEASE_ROOT}/${arg#*/releases/download/}")
        ;;
      https://github.com/octivi/bash-boilerplate/releases/download/*)
        args+=("file://${RELEASE_ROOT}/${arg#*/releases/download/}")
        ;;
      *) args+=("${arg}") ;;
    esac
  done
  exec "${REAL_CURL}" --proto '=file' "${args[@]}"
fi
MOCK
  cat <<'MOCK' > "${tmp}/bin/sudo"
#!/usr/bin/env bash
set -euo pipefail
printf 'sudo\n' >> "${SUDO_LOG}"
[[ $1 == install && ${EUID} != 0 ]]
exec "$@"
MOCK
  cat <<'MOCK' > "${tmp}/bin/install"
#!/usr/bin/env bash
set -euo pipefail
target="${*: -1}"
# Permit only the three exact paths under the checked test destination, even as root.
case "${target}" in
  "${INSTALL_DEST}/octivi-bash-boilerplate"|"${INSTALL_DEST}/octivi-bash-boilerplate-header"|"${INSTALL_DEST}/octivi-bash-boilerplate-update") ;;
  *) printf 'Unsafe test install path: %s\n' "${target}" >&2; exit 1 ;;
esac
printf '%s\n' "${target}" >> "${INSTALL_LOG}"
if [[ ${FAIL_INSTALL:-} == second && ${target} == */octivi-bash-boilerplate-header ]]; then
  exit 73
fi
exec "${REAL_INSTALL}" "$@"
MOCK
  chmod +x "${tmp}/bin/"*
  REAL_CURL="$(command -v curl)"
  REAL_INSTALL="$(command -v install)"
  export REAL_CURL REAL_INSTALL INSTALL_DEST
  export RELEASE_ROOT="${tmp}/release" INSTALL_LOG="${tmp}/install.log" LATEST_LOG="${tmp}/latest.log"
  export CURL_LOG="${tmp}/curl.log" SUDO_LOG="${tmp}/sudo.log"
  export TMPDIR="${tmp}/staging" PATH="${tmp}/bin:${PATH}"
  unset OBB_VERSION FAIL_INSTALL FAIL_FETCH_INSTALL
}

assert_installed_release() {
  local release_dir="$1"
  local asset='' mode='' expected_mode='' entries=''
  for asset in octivi-bash-boilerplate octivi-bash-boilerplate-header octivi-bash-boilerplate-update; do
    cmp -s "${release_dir}/${asset}" "${INSTALL_DEST}/${asset}" || fail "Installer did not install ${asset} from ${release_dir}"
    expected_mode=644
    if [[ ${asset} == octivi-bash-boilerplate-update ]]; then
      expected_mode=755
    fi
    mode="$(stat -c '%a' "${INSTALL_DEST}/${asset}")"
    assert_equal "${mode}" "${expected_mode}"
  done
  entries="$(LC_ALL=C ls -A "${INSTALL_DEST}")"
  assert_equal "${entries}" $'octivi-bash-boilerplate\noctivi-bash-boilerplate-header\noctivi-bash-boilerplate-update'
  entries="$(ls -A "${TMPDIR}")"
  assert_equal "${entries}" ''
}

test_installer_help() {
  local tmp="${TEST_DIR}" option version
  prepare_installer_fixture
  for version in invalid 2.0.1 latest; do
    for option in -h --help; do
      run_and_capture env OBB_VERSION="${version}" bash "${tmp}/install" "${option}"
      assert_status 0
      assert_equal "${CAPTURED_STDERR}" ''
      assert_str_contains "${CAPTURED_STDOUT}" 'OBB_VERSION=X.Y.Z'
      assert_str_contains "${CAPTURED_STDOUT}" "${INSTALL_DEST}"
      assert_str_contains "${CAPTURED_STDOUT}" 'sudo'
      assert_str_contains "${CAPTURED_STDOUT}" 'partial installation'
      assert_str_contains "${CAPTURED_STDOUT}" 'octivi-bash-boilerplate-update'
      run_and_capture env OBB_VERSION="${version}" bash -s -- "${option}" < "${tmp}/install"
      assert_status 0
      assert_equal "${CAPTURED_STDERR}" ''
      assert_str_contains "${CAPTURED_STDOUT}" 'latest'
    done
    run_and_capture env OBB_VERSION="${version}" bash "${tmp}/install" --unknown
    assert_status 2
    assert_equal "${CAPTURED_STDOUT}" ''
    assert_str_contains "${CAPTURED_STDERR}" '--help'
    run_and_capture env OBB_VERSION="${version}" bash -s -- --help extra < "${tmp}/install"
    assert_status 2
    assert_equal "${CAPTURED_STDOUT}" ''
    assert_str_contains "${CAPTURED_STDERR}" '--help'
  done
  [[ ! -e ${CURL_LOG} && ! -e ${SUDO_LOG} && ! -e ${INSTALL_LOG} ]] || fail 'Help or bad arguments triggered installation'
}

test_installer_validates_downloads() {
  local tmp="${TEST_DIR}"
  local release_dir="${tmp}/release/v2.0.1"
  local invalid_case='' entries='' asset=octivi-bash-boilerplate-update
  prepare_installer_fixture

  local version
  for version in invalid v2.0.1 2.0 2.0.1-rc.1 2.0.1+build; do
    run_and_capture env OBB_VERSION="${version}" bash "${tmp}/install"
    assert_status 2
    assert_str_contains "${CAPTURED_STDERR}" "Invalid release version: ${version}"
    assert_equal "${CAPTURED_STDOUT}" ''
    [[ ! -e ${CURL_LOG} && ! -e ${SUDO_LOG} && ! -e ${INSTALL_LOG} ]] || fail 'Installer acted with invalid version'
  done

  # Corrupt the last artifact or its manifest to prove all checks precede any write.
  cp "${release_dir}/${asset}.sha256sum" "${tmp}/valid.sha256sum"
  cp "${tmp}/valid.sha256sum" "${release_dir}/${asset}.sha256"
  cp "${release_dir}/${asset}" "${tmp}/valid-asset"
  for invalid_case in foreign-name multiple-records wrong-hash uppercase binary no-lf empty missing-manifest empty-asset bad-syntax; do
    cp "${tmp}/valid.sha256sum" "${release_dir}/${asset}.sha256sum"
    cp "${tmp}/valid-asset" "${release_dir}/${asset}"
    case "${invalid_case}" in
      foreign-name) cp "${release_dir}/octivi-bash-boilerplate.sha256sum" "${release_dir}/${asset}.sha256sum" ;;
      multiple-records) cat "${tmp}/valid.sha256sum" >> "${release_dir}/${asset}.sha256sum" ;;
      wrong-hash) printf '%064d  %s\n' 0 "${asset}" > "${release_dir}/${asset}.sha256sum" ;;
      uppercase) sed -i -E 's/^[0-9a-f]{64}/\U&/' "${release_dir}/${asset}.sha256sum" ;;
      binary) sed -i 's/  / */' "${release_dir}/${asset}.sha256sum" ;;
      no-lf) truncate -s -1 "${release_dir}/${asset}.sha256sum" ;;
      empty) : > "${release_dir}/${asset}.sha256sum" ;;
      missing-manifest) rm "${release_dir}/${asset}.sha256sum" ;;
      empty-asset|bad-syntax)
        : > "${release_dir}/${asset}"
        if [[ ${invalid_case} == bad-syntax ]]; then
          printf 'if\n' > "${release_dir}/${asset}"
        fi
        (cd "${release_dir}" && sha256sum "${asset}" > "${asset}.sha256sum")
        ;;
      *) fail "Unknown installer test case: ${invalid_case}" ;;
    esac
    run_and_capture env OBB_VERSION=2.0.1 bash < "${tmp}/install"
    [[ ${CAPTURED_STATUS} != 0 ]] || fail "Installer accepted ${invalid_case}"
    assert_str_not_contains "${CAPTURED_STDOUT}" ' installed.'
    [[ ! -s ${INSTALL_LOG} ]] || fail "Installer wrote files with ${invalid_case}"
    entries="$(ls -A "${INSTALL_DEST}")"
    assert_equal "${entries}" ''
    entries="$(ls -A "${TMPDIR}")"
    assert_equal "${entries}" ''
  done
}

test_installer_from_local_file_url() {
  local tmp="${TEST_DIR}"
  prepare_installer_fixture

  # Start in an ordinary shell and ensure the subshell leaves its options alone.
  local command='(set -o pipefail; curl -fsSL https://github.com/octivi/bash-boilerplate/releases/latest/download/install | bash)'
  # shellcheck disable=SC2016
  local caller='set +o pipefail; '"${command}"'; status=$?; [[ ! -o pipefail ]] || exit 99; exit "${status}"'
  run_and_capture env FAIL_FETCH_INSTALL=1 bash -c "${caller}"
  assert_status 22
  [[ ! -s ${INSTALL_LOG} ]] || fail 'Failed installer download wrote files'
  run_and_capture env FAIL_INSTALL=second bash -c "${caller}"
  assert_status 73
  assert_str_contains "${CAPTURED_STDERR}" 'Installation may be incomplete.'

  : > "${LATEST_LOG}"
  run_and_capture bash -c "${caller}"
  assert_status 0
  assert_str_contains "${CAPTURED_STDOUT}" 'Octivi Bash Boilerplate 2.0.1 installed.'
  assert_str_not_contains "${CAPTURED_STDOUT}" ': OK'
  assert_str_contains "${CAPTURED_STDOUT}" "Updater: ${INSTALL_DEST}/octivi-bash-boilerplate-update"
  assert_installed_release "${RELEASE_ROOT}/v2.0.1"
  assert_equal "$(<"${LATEST_LOG}")" latest

  run_and_capture env OBB_VERSION=2.0.0 bash < "${tmp}/install"
  assert_status 0
  assert_str_contains "${CAPTURED_STDOUT}" 'Octivi Bash Boilerplate 2.0.0 installed.'
  assert_installed_release "${RELEASE_ROOT}/v2.0.0"
  assert_equal "$(<"${LATEST_LOG}")" latest
}

test_installer_rejects_collisions() {
  local tmp="${TEST_DIR}"
  local last_asset=octivi-bash-boilerplate-update asset='' collision='' link_target='' actual_link='' entries=''
  prepare_installer_fixture
  cp -- "${RELEASE_ROOT}/v2.0.0/octivi-bash-boilerplate" "${RELEASE_ROOT}/v2.0.0/octivi-bash-boilerplate-header" "${INSTALL_DEST}/"

  # A collision in the last path must be detected before the first write.
  for collision in directory symlink dangling-symlink; do
    case "${collision}" in
      directory) mkdir "${INSTALL_DEST}/${last_asset}" ;;
      symlink|dangling-symlink)
        link_target="${RELEASE_ROOT}/v2.0.0/${last_asset}"
        if [[ ${collision} == dangling-symlink ]]; then
          link_target="${tmp}/missing"
        fi
        ln -s "${link_target}" "${INSTALL_DEST}/${last_asset}"
        ;;
      *) fail "Unknown collision: ${collision}" ;;
    esac
    run_and_capture env OBB_VERSION=2.0.1 bash "${tmp}/install"
    assert_status 1
    assert_str_contains "${CAPTURED_STDERR}" "Invalid installation path: ${INSTALL_DEST}/${last_asset}"
    assert_str_not_contains "${CAPTURED_STDOUT}" ' installed.'
    [[ ! -s ${INSTALL_LOG} ]] || fail "Installer wrote files with ${collision}"
    for asset in octivi-bash-boilerplate octivi-bash-boilerplate-header; do
      cmp -s "${RELEASE_ROOT}/v2.0.0/${asset}" "${INSTALL_DEST}/${asset}" || fail "Collision changed ${asset}"
    done
    if [[ ${collision} == directory ]]; then
      rmdir "${INSTALL_DEST}/${last_asset}"
    else
      actual_link="$(readlink -- "${INSTALL_DEST}/${last_asset}")"
      assert_equal "${actual_link}" "${link_target}"
      rm -- "${INSTALL_DEST}/${last_asset}"
    fi
    entries="$(ls -A "${TMPDIR}")"
    assert_equal "${entries}" ''
  done
}

test_installer_retries_failed_write() {
  local tmp="${TEST_DIR}"
  local asset='' entries=''
  prepare_installer_fixture
  run_and_capture env OBB_VERSION=2.0.0 bash "${tmp}/install"
  assert_status 0
  : > "${INSTALL_LOG}"

  run_and_capture env OBB_VERSION=latest FAIL_INSTALL=second bash "${tmp}/install"
  assert_status 73
  assert_str_not_contains "${CAPTURED_STDOUT}" ' installed.'
  assert_str_contains "${CAPTURED_STDERR}" "Cannot install ${INSTALL_DEST}/octivi-bash-boilerplate-header"
  local retry='(set -o pipefail; curl -fsSL https://github.com/octivi/bash-boilerplate/releases/download/v2.0.1/install | OBB_VERSION=2.0.1 bash)'
  assert_str_contains "${CAPTURED_STDERR}" "${retry}"
  assert_equal "$(<"${INSTALL_LOG}")" "${INSTALL_DEST}/octivi-bash-boilerplate"$'\n'"${INSTALL_DEST}/octivi-bash-boilerplate-header"
  cmp -s "${RELEASE_ROOT}/v2.0.1/octivi-bash-boilerplate" "${INSTALL_DEST}/octivi-bash-boilerplate" || fail 'First write was not completed'
  for asset in octivi-bash-boilerplate-header octivi-bash-boilerplate-update; do
    cmp -s "${RELEASE_ROOT}/v2.0.0/${asset}" "${INSTALL_DEST}/${asset}" || fail "Failed write changed ${asset}"
  done
  entries="$(ls -A "${TMPDIR}")"
  assert_equal "${entries}" ''

  run_and_capture bash -c "set +o pipefail; ${retry}"
  assert_status 0
  assert_str_contains "${CAPTURED_STDOUT}" 'Octivi Bash Boilerplate 2.0.1 installed.'
  assert_str_not_contains "${CAPTURED_STDOUT}" ': OK'
  assert_str_contains "${CAPTURED_STDOUT}" "Updater: ${INSTALL_DEST}/octivi-bash-boilerplate-update"
  assert_installed_release "${RELEASE_ROOT}/v2.0.1"
  assert_equal "$(<"${LATEST_LOG}")" latest
}

run_install_tests() {
  run_test test_installer_help
  run_test test_installer_validates_downloads
  run_test test_installer_from_local_file_url
  run_test test_installer_rejects_collisions
  run_test test_installer_retries_failed_write
}
