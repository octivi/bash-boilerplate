# shellcheck shell=bash
# Variables are supplied by tests/run and the shared helpers.
# shellcheck disable=SC2154
# SPDX-FileCopyrightText: 2026  IMAGIN sp. z o.o.
# SPDX-FileContributor: Marcin Engelmann <mengelmann@octivi.com>
# SPDX-License-Identifier: MIT
#
# Part of the Octivi Bash Boilerplate (OBB) project (https://github.com/octivi/bash-boilerplate)
# Maintained by Octivi's DevOps team (https://octivi.com/devops)

init_release_test_repository() {
  local root="$1"
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  mkdir -p -- "${root}/checkout"
  git init --quiet --initial-branch=main --bare "${root}/origin.git"
  cd -- "${root}/checkout"
  git init --quiet --initial-branch=main
  git config user.name 'Release Test'
  git config user.email 'release@example.invalid'
  git remote add origin "${root}/origin.git"
  cp -R -- "${__my_dir}/../scripts" "${__my_dir}/../skills" .
  cp -- "${OBB_FULL_TEMPLATE}" "${OBB_HEADER_TEMPLATE}" "${UPDATE_OBB}" "${__my_dir}/../README.md" "${__my_dir}/../.prettierrc.yml" .
  mkdir tests
  cp -- "${__my_dir}"/{check-embedded-obb,run,test_prettify,test_shell,test_yaml,validate-skills} tests/
  cp -- "${__my_dir}/../install" .
  printf '# Changelog\n' > CHANGELOG.md
  git add .
  git commit --quiet -m 'Initial commit'
  git push --quiet origin main
}

release_repository_state() {
  git rev-parse HEAD
  git show-ref
  git ls-files --stage
  git diff --binary
  git status --porcelain --untracked-files=all
  git ls-remote origin
}

test_stable_release_tags() {
  local tmp="${TEST_DIR}" tag='' before='' after=''
  local -a invalid_tags=(v01.02.03 v01.2.3 v1.02.3 v1.2.03 v1.2.3-rc.1
    v1.2.3-rc.1+build.2 v1.2.3+build.2 1.2.3 V1.2.3 v1.2 v1.2.3.4 $'v1.2.3\n')
  (
    init_release_test_repository "${tmp}"
    before=$(set -e; release_repository_state)
    run_and_capture ./scripts/release --help
    assert_status 0
    assert_str_contains "${CAPTURED_STDOUT}" 'push main and its annotated tag'
    run_and_capture ./scripts/release --help v1.2.3
    assert_status 2
    for tag in "${invalid_tags[@]}"; do
      run_and_capture ./scripts/release --check-tag "${tag}"
      assert_status 2
      assert_str_contains "${CAPTURED_STDERR}" 'stable vX.Y.Z'
      run_and_capture ./scripts/release --check-changelog "${tag}"
      assert_status 2
      assert_str_contains "${CAPTURED_STDERR}" 'stable vX.Y.Z'
    done
    run_and_capture ./scripts/release v1.2.3-rc.1
    assert_status 2
    assert_str_contains "${CAPTURED_STDERR}" 'stable vX.Y.Z'
    for tag in v0.0.0 v1.2.3 v10.20.30; do
      run_and_capture ./scripts/release --check-tag "${tag}"
      assert_status 0
    done
    after=$(set -e; release_repository_state)
    assert_equal "${after}" "${before}"
  )
}

test_invalid_release_changelogs() {
  local tmp="${TEST_DIR}" entry='' previous='' reference='' invalid_case='' notes='' links=''
  entry=$'## [1.2.3] - 2026-12-18\n\n- Fix a bug.\n'
  previous=$'## [1.2.2] - 2026-12-17\n\n- Previous release.\n'
  reference='[1.2.3]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.2.3'
  (
    init_release_test_repository "${tmp}"
    for invalid_case in missing-entry duplicate-entry duplicate-alternate-heading wrong-first-entry \
      missing-date malformed-date invalid-calendar-date empty-notes only-heading-and-reference \
      duplicate-tab-heading duplicate-indented-heading wrong-first-heading-format \
      only-comment only-multiline-comment category-and-comment multiple-comments \
      empty-list-markers empty-list-marker-with-comment notes-in-next-section \
      missing-reference hidden-reference wrong-reference foreign-reference duplicate-reference missing-file; do
      notes="${entry}"
      links="${reference}"
      case "${invalid_case}" in
        missing-entry) notes="${previous}" ;;
        duplicate-entry) notes+=$'\n'"${entry}" ;;
        duplicate-alternate-heading) notes+=$'\n'"${entry/\[1.2.3\]/v1.2.3}" ;;
        wrong-first-entry) notes="${previous}"$'\n'"${entry}" ;;
        missing-date) notes="${entry/ - 2026-12-18/}" ;;
        malformed-date) notes="${entry/2026-12-18/2026-2-3}" ;;
        invalid-calendar-date) notes="${entry/2026-12-18/2026-02-30}" ;;
        empty-notes) notes=$'## [1.2.3] - 2026-12-18\n\n  \n\n'"${previous}" ;;
        only-heading-and-reference) notes=$'## [1.2.3] - 2026-12-18\n\n### Fixed\n' ;;
        duplicate-tab-heading) notes+=$'\n'"${entry/\#\# /$'##\t'}" ;;
        duplicate-indented-heading) notes+=$'\n'"${entry/\#\# /  ##  }" ;;
        wrong-first-heading-format) notes="${entry/\#\# /$'##\t'}" ;;
        only-comment) notes=$'## [1.2.3] - 2026-12-18\n\n<!-- TODO -->\n' ;;
        only-multiline-comment) notes=$'## [1.2.3] - 2026-12-18\n\n<!-- TODO\n- Fix a bug.\n-->\n' ;;
        category-and-comment) notes=$'## [1.2.3] - 2026-12-18\n\n### Fixed\n\n<!-- TODO -->\n' ;;
        multiple-comments) notes=$'## [1.2.3] - 2026-12-18\n\n<!-- TODO --> <!-- More notes -->\n' ;;
        empty-list-markers) notes=$'## [1.2.3] - 2026-12-18\n\n-\n+\n*\n1.\n2)\n' ;;
        empty-list-marker-with-comment) notes=$'## [1.2.3] - 2026-12-18\n\n- <!-- TODO -->\n' ;;
        notes-in-next-section) notes=$'## [1.2.3] - 2026-12-18\n\n'"${previous/\#\# /$'##\t'}" ;;
        missing-reference) links='' ;;
        hidden-reference) links=$'<!--\n'"${reference}"$'\n-->' ;;
        foreign-reference) links="${reference/bash-boilerplate/unfbackup}" ;;
        wrong-reference) links="${reference/%v1.2.3/v1.2.2}" ;;
        duplicate-reference) links+=$'\n'"${reference}" ;;
        missing-file) ;;
        *) fail "Unknown invalid changelog case: ${invalid_case}" ;;
      esac
      printf '# Changelog\n\n%s\n%s\n' "${notes}" "${links}" > CHANGELOG.md
      if [[ ${invalid_case} == missing-file ]]; then
        rm -- CHANGELOG.md
      else
        cp -- CHANGELOG.md "${tmp}/expected-invalid-changelog"
      fi
      run_and_capture ./scripts/release --check-changelog v1.2.3
      assert_status 1
      assert_equal "${CAPTURED_STDOUT}" ''
      assert_str_contains "${CAPTURED_STDERR}" 'CHANGELOG.md'
      if [[ ${invalid_case} == missing-file ]]; then
        [[ ! -e CHANGELOG.md && ! -L CHANGELOG.md ]] || fail 'Changelog created during check'
      else
        cmp -s -- CHANGELOG.md "${tmp}/expected-invalid-changelog" || fail 'Changelog changed during check'
      fi
      # Exercise the full release once for each validation failure, with no staged notes.
      case "${invalid_case}" in
        duplicate-entry) assert_release_refused 'exactly one entry' ;;
        wrong-first-entry) assert_release_refused 'must start with' ;;
        invalid-calendar-date) assert_release_refused 'Invalid release date' ;;
        only-comment) assert_release_refused 'has no release notes' ;;
        hidden-reference) assert_release_refused 'link reference' ;;
        missing-file) assert_release_refused 'must be a regular file' ;;
        *) ;;
      esac
    done
  )
}

prepare_release_fixture() {
  init_release_test_repository "$1"
  cat > CHANGELOG.md <<'NOTES'
# Changelog

## [1.2.3] - 2026-12-18

### Fixed

<!-- Internal note
## [1.2.3]
[1.2.3]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.2.3
-->
- <!-- Issue context -->Fix a bug.<!-- More context -->

## [1.2.2] - 2026-12-17

- Previous release.

[1.2.3]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.2.3
[1.2.2]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.2.2
NOTES
  # Keep the expected release contents outside the working tree.
  ./scripts/prettify CHANGELOG.md > /dev/null
  cp -- CHANGELOG.md "$1/expected-changelog"
  # pipefail also propagates a failed sed.
  # shellcheck disable=SC2312
  sed -e '/^release_version=/s/=.*/=1.2.3/' \
    -e '/^    release_version:/s/: .*/: 1.2.3/' \
    -e '/^# >>> OBB:BEGIN variant=full source=github version=/s/version=.*/version=1.2.3/' \
    README.md | prettier --stdin-filepath README.md > "$1/expected-readme"
}

assert_release_refused() {
  local before actual message
  before=$(set -e; release_repository_state)
  run_and_capture ./scripts/release v1.2.3
  assert_status 1
  assert_equal "${CAPTURED_STDOUT}" ''
  for message in "$@"; do
    assert_str_contains "${CAPTURED_STDERR}" "${message}"
  done
  actual=$(set -e; release_repository_state)
  assert_equal "${actual}" "${before}"
  [[ ! -e .git/obb-release.lock ]] || fail 'Release lock was not removed'
}

assert_release_published() {
  local root="$1" commit tag_object actual
  run_and_capture ./scripts/release v1.2.3
  assert_status 0
  commit=$(git rev-parse HEAD)
  tag_object=$(git rev-parse 'v1.2.3^{tag}')
  actual=$(git rev-parse 'v1.2.3^{commit}')
  assert_equal "${actual}" "${commit}"
  actual=$(git --git-dir "${root}/origin.git" rev-parse main)
  assert_equal "${actual}" "${commit}"
  actual=$(git --git-dir "${root}/origin.git" rev-parse v1.2.3)
  assert_equal "${actual}" "${tag_object}"
  # pipefail also propagates a failed git show.
  # shellcheck disable=SC2312
  git show v1.2.3:CHANGELOG.md | cmp -s -- - "${root}/expected-changelog" || fail 'Published changelog differs'
  # shellcheck disable=SC2312
  git show v1.2.3:README.md | cmp -s -- - "${root}/expected-readme" || fail 'Published README differs'
  EXPECTED_TEMPLATE_VERSION=1.2.3 ./tests/check-embedded-obb
  actual=$(git status --porcelain --untracked-files=all)
  assert_equal "${actual}" ''
}

test_valid_release_changelog() {
  local root mode before actual
  for mode in unstaged staged committed; do
    root="${TEST_DIR}/${mode}"
    prepare_release_fixture "${root}"
    case "${mode}" in
      unstaged) ;;
      staged) git add CHANGELOG.md ;;
      committed) git add CHANGELOG.md; git commit --quiet -m 'Prepare release notes' ;;
      *) fail "Unknown changelog mode: ${mode}" ;;
    esac
    assert_release_published "${root}"
  done
  git checkout --quiet --detach v1.2.3
  before=$(set -e; release_repository_state)
  run_and_capture ./scripts/release --check-changelog v1.2.3
  assert_status 0
  assert_equal "${CAPTURED_STDOUT}" ''
  assert_equal "${CAPTURED_STDERR}" ''
  actual=$(set -e; release_repository_state)
  assert_equal "${actual}" "${before}"
  assert_release_refused 'Check out main first'
}

prepare_partial_changelog() {
  local root="$1" actual
  sed 's/Fix a bug./Staging-only text./' "${root}/expected-changelog" > CHANGELOG.md
  git add CHANGELOG.md
  cp -- "${root}/expected-changelog" CHANGELOG.md
  actual=$(git status --short -- CHANGELOG.md)
  assert_equal "${actual}" 'MM CHANGELOG.md'
  git show :CHANGELOG.md > "${root}/staged-changelog"
}

assert_partial_changelog_refused() {
  local root="$1"
  assert_release_refused 'git diff --cached -- CHANGELOG.md' 'git diff -- CHANGELOG.md'
  # pipefail also propagates a failed git show.
  # shellcheck disable=SC2312
  git show :CHANGELOG.md | cmp -s -- - "${root}/staged-changelog" || fail 'Staged changelog changed'
  cmp -s -- CHANGELOG.md "${root}/expected-changelog" || fail 'Working changelog changed'
}

test_partially_staged_changelog() {
  local root="${TEST_DIR}" original_head actual
  prepare_release_fixture "${root}"
  # Restore the worktree to the committed notes while keeping different staged notes.
  git add CHANGELOG.md
  git commit --quiet -m 'Prepare release notes'
  original_head=$(git rev-parse HEAD)
  prepare_partial_changelog "${root}"
  assert_partial_changelog_refused "${root}"
  git add CHANGELOG.md
  assert_release_published "${root}"
  actual=$(git rev-parse HEAD^)
  assert_equal "${actual}" "${original_head}"
}

test_release_changelog_status_failure() {
  local root="${TEST_DIR}" real_git before actual
  prepare_release_fixture "${root}"
  prepare_partial_changelog "${root}"
  real_git=$(command -v git)
  mkdir -- "${root}/bin"
  cat > "${root}/bin/git" <<'MOCK'
#!/usr/bin/env bash
if [[ "$*" == 'status --porcelain=v1 -- CHANGELOG.md' ]]; then
  exit 128
fi
exec "${REAL_GIT}" "$@"
MOCK
  chmod +x "${root}/bin/git"
  before=$(set -e; release_repository_state)
  run_and_capture env PATH="${root}/bin:${PATH}" REAL_GIT="${real_git}" ./scripts/release v1.2.3
  assert_status 1
  assert_equal "${CAPTURED_STDOUT}" ''
  assert_str_contains "${CAPTURED_STDERR}" 'Cannot check changes to CHANGELOG.md (Git exit 128)'
  actual=$(set -e; release_repository_state)
  assert_equal "${actual}" "${before}"
  # pipefail also propagates a failed git show.
  # shellcheck disable=SC2312
  git show :CHANGELOG.md | cmp -s -- - "${root}/staged-changelog" || fail 'Staged changelog changed'
  cmp -s -- CHANGELOG.md "${root}/expected-changelog" || fail 'Working changelog changed'
  [[ ! -e .git/obb-release.lock ]] || fail 'Release lock was not removed'
}

test_release_pending_readme() {
  local root="${TEST_DIR}"
  prepare_release_fixture "${root}"
  printf '\nUnrelated changes.\n' >> README.md
  assert_release_refused README.md
  cp -- "${root}/expected-readme" README.md
  git add README.md
  assert_release_refused 'staged changes to README.md'
  git restore --staged README.md
  chmod +x README.md
  assert_release_refused README.md
  chmod -x README.md
  assert_release_published "${root}"
}

test_release_unrelated_changes() {
  local root="${TEST_DIR}" before actual
  prepare_release_fixture "${root}"
  printf 'Unrelated file\n' > other.txt
  assert_release_refused 'changes outside CHANGELOG.md' 'other.txt'
  rm -- other.txt
  mkdir .git/obb-release.lock
  before=$(set -e; release_repository_state)
  run_and_capture ./scripts/release v1.2.3
  assert_status 1
  assert_str_contains "${CAPTURED_STDERR}" 'Cannot acquire the release lock at .git/obb-release.lock'
  actual=$(set -e; release_repository_state)
  assert_equal "${actual}" "${before}"
  rmdir .git/obb-release.lock
}

test_retry_after_rejected_commit() {
  local root="${TEST_DIR}" original_head original_index original_remote actual
  local template='skills/octivi-bash-boilerplate/assets/templates/header-only-script'
  prepare_release_fixture "${root}"
  git add CHANGELOG.md
  original_head=$(git rev-parse HEAD)
  original_index=$(git ls-files --stage)
  original_remote=$(git ls-remote origin)
  printf '#!/bin/sh\nexit 1\n' > .git/hooks/pre-commit
  chmod +x .git/hooks/pre-commit
  run_and_capture ./scripts/release v1.2.3
  assert_status 1
  assert_str_contains "${CAPTURED_STDERR}" 'Commit failed. Resolve the Git error and rerun release v1.2.3 to retry.'
  actual=$(git rev-parse HEAD)
  assert_equal "${actual}" "${original_head}"
  actual=$(git ls-files --stage)
  assert_equal "${actual}" "${original_index}"
  actual=$(git ls-remote origin)
  assert_equal "${actual}" "${original_remote}"
  cmp -s -- CHANGELOG.md "${root}/expected-changelog" || fail 'Changelog changed after failed commit'
  rm -- .git/hooks/pre-commit

  # Only version stamps may be carried forward from interrupted template generation.
  cp -- "${template}" "${root}/generated-template"
  printf '\n# User edit\n' >> "${template}"
  assert_release_refused "${template}"
  cp -- "${root}/generated-template" "${template}"
  git add "${template}"
  assert_release_refused 'staged changes to skill templates'
  git restore --staged "${template}"
  chmod +x "${template}"
  assert_release_refused 'changes to skill templates'
  chmod -x "${template}"
  printf 'Untracked\n' > "${template%/*}/other.txt"
  assert_release_refused 'other.txt'
  rm -- "${template%/*}/other.txt"
  # Restore one template in this test checkout to simulate a partially completed generation.
  git restore --worktree "${template}"
  prepare_partial_changelog "${root}"
  assert_partial_changelog_refused "${root}"
  git add CHANGELOG.md
  assert_release_published "${root}"
  actual=$(git rev-parse HEAD^)
  assert_equal "${actual}" "${original_head}"
}

test_retry_after_formatting_release_files() {
  local root="${TEST_DIR}" actual
  prepare_release_fixture "${root}"
  printf '\n## Formatting test\n\n-    Example.\n' >> README.md
  git add README.md
  git commit --quiet -m 'Unformatted README'
  printf '\n## Formatting test\n\n- Example.\n' >> "${root}/expected-readme"
  sed -i 's/^- <!-- Issue context/-    <!-- Issue context/' CHANGELOG.md
  git add CHANGELOG.md
  printf '#!/bin/sh\nexit 1\n' > .git/hooks/pre-commit
  chmod +x .git/hooks/pre-commit
  run_and_capture ./scripts/release v1.2.3
  assert_status 1
  assert_str_contains "${CAPTURED_STDERR}" 'Commit failed'
  actual=$(git status --short -- CHANGELOG.md)
  assert_equal "${actual}" 'MM CHANGELOG.md'
  cmp -s -- README.md "${root}/expected-readme" || fail 'README was not formatted'
  rm -- .git/hooks/pre-commit
  assert_release_published "${root}"
}

test_retry_after_failed_tag() {
  local root="${TEST_DIR}" commit actual
  prepare_release_fixture "${root}"
  git config tag.gpgSign true
  git config gpg.program false
  run_and_capture ./scripts/release v1.2.3
  [[ ${CAPTURED_STATUS} != 0 ]] || fail 'Tag creation unexpectedly succeeded'
  commit=$(git rev-parse HEAD)
  actual=$(git log -1 --format=%s)
  assert_equal "${actual}" 'chore: release v1.2.3'
  git config --unset tag.gpgSign
  git config --unset gpg.program
  git tag v1.2.3
  assert_release_refused 'lightweight tag'
  git tag -d v1.2.3
  git tag -a -m conflict v1.2.3 HEAD^
  assert_release_refused 'already points to a different commit'
  git tag -d v1.2.3
  assert_release_published "${root}"
  actual=$(git rev-parse HEAD)
  assert_equal "${actual}" "${commit}"
}

test_existing_tag_validation() {
  local root scenario subject
  for scenario in wrong-subject outdated-readme wrong-template; do
    root="${TEST_DIR}/${scenario}"
    prepare_release_fixture "${root}"
    sed -i -E 's/^(# >>> OBB:BEGIN .* version=)[^[:space:]]+$/\1''1.2.3/' skills/octivi-bash-boilerplate/assets/templates/*
    subject='chore: release v1.2.3'
    case "${scenario}" in
      wrong-subject)
        cp -- "${root}/expected-readme" README.md
        subject='Prepare release notes'
        ;;
      wrong-template)
        cp -- "${root}/expected-readme" README.md
        sed -i 's/version=1.2.3$/version=1.2.4/' skills/octivi-bash-boilerplate/assets/templates/*
        ;;
      *) ;;
    esac
    git add CHANGELOG.md README.md skills
    git commit --quiet -m "${subject}"
    git tag -a -m release v1.2.3
    if [[ ${scenario} == wrong-subject ]]; then
      assert_release_refused 'chore: release v1.2.3'
    elif [[ ${scenario} == wrong-template ]]; then
      assert_release_refused 'Expected template version 1.2.3'
    else
      assert_release_refused 'README.md' 'outdated release examples'
    fi
  done
}

test_retry_after_rejected_push() {
  local root="${TEST_DIR}" before actual commit tag_object
  prepare_release_fixture "${root}"
  # Reject only the tag. Atomic push must also leave main unchanged.
  # shellcheck disable=SC2016
  printf '#!/bin/sh\n[ "$1" != refs/tags/v1.2.3 ]\n' > "${root}/origin.git/hooks/update"
  chmod +x "${root}/origin.git/hooks/update"
  before=$(git ls-remote origin)
  run_and_capture ./scripts/release v1.2.3
  assert_status 1
  assert_str_contains "${CAPTURED_STDERR}" 'Push failed'
  actual=$(git ls-remote origin)
  assert_equal "${actual}" "${before}"
  commit=$(git rev-parse HEAD)
  tag_object=$(git rev-parse v1.2.3)
  printf '\n- More notes.\n' >> CHANGELOG.md
  assert_release_refused 'Release files have changed' 'CHANGELOG.md'
  git restore --worktree CHANGELOG.md
  rm -- "${root}/origin.git/hooks/update"
  assert_release_published "${root}"
  actual=$(git rev-parse HEAD)
  assert_equal "${actual}" "${commit}"
  actual=$(git rev-parse v1.2.3)
  assert_equal "${actual}" "${tag_object}"
  before=$(set -e; release_repository_state)
  assert_release_published "${root}"
  actual=$(set -e; release_repository_state)
  assert_equal "${actual}" "${before}"
}

# Execute the actual workflow body, without requiring GitHub or repository tags.
test_release_checksum_assets() {
  local workflow="${__my_dir}/../.github/workflows/release.yml"
  local tag artifact directory expected actual
  local -a assets=(octivi-bash-boilerplate{,-header,-update})
  assert_file_contains "${workflow}" 'id: checksums'
  # shellcheck disable=SC2016
  assert_file_contains "${workflow}" 'files: ${{ steps.checksums.outputs.files }}'
  assert_file_contains "${workflow}" 'fail_on_unmatched_files: true'
  awk '
    /^      - name: Generate SHA256 checksum$/ { step = 1; next }
    step && /^        run: \|$/ { body = 1; next }
    body && /^      - name:/ { exit }
    body { sub(/^          /, ""); print }
  ' "${workflow}" > "${TEST_DIR}/generate"
  [[ -s ${TEST_DIR}/generate ]] || fail 'Missing checksum generation step'
  for tag in v2.0.0 v2.0.1; do
    directory="${TEST_DIR}/${tag}"
    mkdir -- "${directory}"
    cp -- "${__my_dir}/../install" "${assets[@]/#/${__my_dir}/../}" "${directory}/"
    (
      cd -- "${directory}"
      GITHUB_REF_NAME="${tag}" GITHUB_OUTPUT="${TEST_DIR}/output-${tag}" \
        bash -e "${TEST_DIR}/generate"
      expected=$'files<<EOF\n./install'
      for artifact in "${assets[@]}"; do
        expected+=$'\n'"./${artifact}"$'\n'"./${artifact}.sha256sum"
        if [[ ${tag} == v2.0.0 ]]; then
          cmp -- "${artifact}.sha256sum" "${artifact}.sha256"
          expected+=$'\n'"./${artifact}.sha256"
        else
          [[ ! -e ${artifact}.sha256 ]] || fail 'Unexpected legacy checksum'
        fi
        sha256sum -- "${artifact}" > "${TEST_DIR}/expected-manifest"
        cmp -- "${TEST_DIR}/expected-manifest" "${artifact}.sha256sum"
      done
      expected+=$'\nEOF'
      actual=$(<"${TEST_DIR}/output-${tag}")
      assert_equal "${actual}" "${expected}"
      if [[ ${tag} == v2.0.0 ]]; then
        sha256sum -c -- *.sha256 *.sha256sum
      else
        sha256sum -c -- *.sha256sum
      fi
    )
  done
}

run_release_tests() {
  run_test test_release_checksum_assets
  run_test test_stable_release_tags
  run_test test_invalid_release_changelogs
  run_test test_valid_release_changelog
  run_test test_partially_staged_changelog
  run_test test_release_changelog_status_failure
  run_test test_release_pending_readme
  run_test test_release_unrelated_changes
  run_test test_retry_after_rejected_commit
  run_test test_retry_after_formatting_release_files
  run_test test_retry_after_failed_tag
  run_test test_existing_tag_validation
  run_test test_retry_after_rejected_push
}
