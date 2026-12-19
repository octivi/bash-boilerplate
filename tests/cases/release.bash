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
  mkdir -p -- "${root}/checkout"
  git init --quiet --initial-branch=main --bare "${root}/origin.git"
  cd -- "${root}/checkout"
  git init --quiet --initial-branch=main
  git config user.name 'Release Test'
  git config user.email 'release@example.invalid'
  git remote add origin "${root}/origin.git"
  cp -R -- "${__my_dir}/../scripts" "${__my_dir}/../skills" .
  cp -- "${OBB_FULL_TEMPLATE}" "${OBB_HEADER_TEMPLATE}" "${UPDATE_OBB}" "${__my_dir}/../README.md" .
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
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    init_release_test_repository "${tmp}"
    before=$(set -e; release_repository_state)
    for tag in "${invalid_tags[@]}"; do
      run_and_capture ./scripts/release "${tag}"
      assert_status 2
      assert_str_contains "${CAPTURED_STDERR}" 'stable vX.Y.Z'
      run_and_capture ./scripts/release --check-tag "${tag}"
      assert_status 2
      assert_str_contains "${CAPTURED_STDERR}" 'stable vX.Y.Z'
      run_and_capture ./scripts/release --check-changelog "${tag}"
      assert_status 2
      assert_str_contains "${CAPTURED_STDERR}" 'stable vX.Y.Z'
    done
    for tag in v0.0.0 v1.2.3 v10.20.30; do
      run_and_capture ./scripts/release --check-tag "${tag}"
      assert_status 0
    done
    after=$(set -e; release_repository_state)
    assert_equal "${after}" "${before}"
  )
}

test_invalid_release_changelogs() {
  local tmp="${TEST_DIR}" entry='' previous='' reference='' invalid_case='' before='' actual='' option='' notes='' links='' status=''
  local -a args=()
  entry=$'## [1.2.3] - 2026-12-18\n\n- Fix a bug.\n'
  previous=$'## [1.2.2] - 2026-12-17\n\n- Previous release.\n'
  reference='[1.2.3]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.2.3'
  (
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    init_release_test_repository "${tmp}"
    printf '# Changelog\n\n%s\n%s\n' "${entry}" "${reference}" > CHANGELOG.md
    git add CHANGELOG.md
    for invalid_case in missing-entry duplicate-entry duplicate-alternate-heading wrong-first-entry \
      missing-date malformed-date invalid-calendar-date empty-notes only-heading-and-reference \
      duplicate-tab-heading duplicate-indented-heading wrong-first-heading-format \
      only-comment only-multiline-comment category-and-comment multiple-comments \
      empty-list-markers empty-list-marker-with-comment notes-in-next-section \
      missing-reference wrong-reference duplicate-reference missing-file; do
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
        wrong-reference) links="${reference/%v1.2.3/v1.2.2}" ;;
        duplicate-reference) links+=$'\n'"${reference}" ;;
        missing-file) ;;
        *) fail "Unknown invalid changelog case: ${invalid_case}" ;;
      esac
      printf '# Changelog\n\n%s\n%s\n' "${notes}" "${links}" > CHANGELOG.md
      if [[ ${invalid_case} == missing-file ]]; then
        rm -- CHANGELOG.md
      fi
      before=$(set -e; release_repository_state)
      for option in check release; do
        args=(v1.2.3)
        if [[ ${option} == check ]]; then
          args=(--check-changelog v1.2.3)
        fi
        status=0
        ./scripts/release "${args[@]}" > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
        [[ ${status} -eq 1 ]] || fail "Expected release validation to fail: ${invalid_case} (${option})"
        [[ ! -s ${tmp}/stdout ]] || fail "Unexpected stdout: ${invalid_case} (${option})"
        assert_file_contains "${tmp}/stderr" 'CHANGELOG.md'
        actual=$(set -e; release_repository_state)
        assert_equal "${actual}" "${before}"
        [[ ! -e .git/obb-release.lock ]] || fail 'Release lock was not removed'
      done
    done
  )
}

test_valid_release_changelog() {
  local tmp="${TEST_DIR}" mode='' commit='' before='' actual='' tag_object='' readme_expected='' original_head='' status=''
  local entry=$'# Changelog\n\n## [1.2.3] - 2026-12-18\n\n### Fixed\n\n<!-- Internal note\n## [1.2.3]\n-->\n- <!-- Issue context -->Fix a bug.<!-- More context -->\n\n## [1.2.2] - 2026-12-17\n\n- Previous release.\n\n[1.2.3]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.2.3\n[1.2.2]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.2.2\n'
  for mode in unstaged staged committed partially-staged pending-readme retry-commit retry-tag retry-push; do
    (
      export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
      init_release_test_repository "${tmp}/${mode}"
      original_head=$(git rev-parse HEAD)
      printf '%s' "${entry}" > CHANGELOG.md
      readme_expected=$(sed -e '/^release_tag=/s/=.*/=v1.2.3/' \
        -e '/^    release_tag:/s/: .*/: v1.2.3/' \
        -e '/^# >>> OBB:BEGIN variant=full source=github version=/s/version=.*/version=v1.2.3/' README.md)
      case "${mode}" in
        unstaged | partially-staged) ;;
        staged) git add CHANGELOG.md ;;
        committed) git add CHANGELOG.md; git commit --quiet -m 'Prepare release notes' ;;
        pending-readme)
          # An unrelated README change must be rejected before stamping templates.
          printf '\nUnrelated changes.\n' >> README.md
          before=$(set -e; release_repository_state)
          run_and_capture ./scripts/release v1.2.3
          assert_status 1
          assert_str_contains "${CAPTURED_STDERR}" README.md
          actual=$(set -e; release_repository_state)
          assert_equal "${actual}" "${before}"
          # The exact generated update is safe to reuse.
          printf '%s\n' "${readme_expected}" > README.md
          git add README.md
          before=$(set -e; release_repository_state)
          run_and_capture ./scripts/release v1.2.3
          assert_status 1
          assert_str_contains "${CAPTURED_STDERR}" 'staged changes to README.md'
          actual=$(set -e; release_repository_state)
          assert_equal "${actual}" "${before}"
          git restore --staged README.md
          chmod +x README.md
          before=$(set -e; release_repository_state)
          run_and_capture ./scripts/release v1.2.3
          assert_status 1
          assert_str_contains "${CAPTURED_STDERR}" README.md
          actual=$(set -e; release_repository_state)
          assert_equal "${actual}" "${before}"
          chmod -x README.md
          ;;
        retry-commit)
          local template='skills/octivi-bash-boilerplate/assets/templates/header-only-script'
          git add CHANGELOG.md
          local original_index original_remote
          original_index=$(git ls-files --stage)
          original_remote=$(git ls-remote origin)
          printf '#!/bin/sh\nexit 1\n' > .git/hooks/pre-commit
          chmod +x .git/hooks/pre-commit
          run_and_capture ./scripts/release v1.2.3
          assert_status 1
          actual=$(git rev-parse HEAD)
          assert_equal "${actual}" "${original_head}"
          actual=$(git ls-files --stage)
          assert_equal "${actual}" "${original_index}"
          actual=$(git ls-remote origin)
          assert_equal "${actual}" "${original_remote}"
          actual=$(cat CHANGELOG.md)
          assert_equal "${actual}" "${entry%$'\n'}"
          rm -- .git/hooks/pre-commit
          cp -- "${template}" "${tmp}/generated-template"
          printf '\n# User edit\n' >> "${template}"
          before=$(set -e; release_repository_state)
          run_and_capture ./scripts/release v1.2.3
          assert_status 1
          actual=$(set -e; release_repository_state)
          assert_equal "${actual}" "${before}"
          cp -- "${tmp}/generated-template" "${template}"
          git add "${template}"
          before=$(set -e; release_repository_state)
          run_and_capture ./scripts/release v1.2.3
          assert_status 1
          actual=$(set -e; release_repository_state)
          assert_equal "${actual}" "${before}"
          git restore --staged "${template}"
          # Also accept an interrupted generation with only some files stamped.
          git restore --worktree "${template}"
          ;;
        retry-tag)
          # An interrupted tag creation leaves the release commit on main.
          git config tag.gpgSign true
          git config gpg.program false
          run_and_capture ./scripts/release v1.2.3
          [[ ${CAPTURED_STATUS} != 0 ]] || fail "Tag creation unexpectedly succeeded"
          commit=$(git rev-parse HEAD)
          actual=$(git log -1 --format=%s)
          assert_equal "${actual}" 'chore: release v1.2.3'
          git config --unset tag.gpgSign
          git config --unset gpg.program
          git tag -a -m conflict v1.2.3 HEAD^
          before=$(set -e; release_repository_state)
          run_and_capture ./scripts/release v1.2.3
          assert_status 1
          actual=$(set -e; release_repository_state)
          assert_equal "${actual}" "${before}"
          git tag -d v1.2.3
          ;;
        retry-push)
          printf '#!/bin/sh\nexit 1\n' > "${tmp}/${mode}/origin.git/hooks/pre-receive"
          chmod +x "${tmp}/${mode}/origin.git/hooks/pre-receive"
          before=$(git ls-remote origin)
          run_and_capture ./scripts/release v1.2.3
          assert_status 1
          assert_str_contains "${CAPTURED_STDERR}" 'Push failed'
          actual=$(git ls-remote origin)
          assert_equal "${actual}" "${before}"
          commit=$(git rev-parse HEAD)
          tag_object=$(git rev-parse v1.2.3)
          rm -- "${tmp}/${mode}/origin.git/hooks/pre-receive"
          ;;
        *) fail "Unknown release test mode: ${mode}" ;;
      esac
      if [[ ${mode} == partially-staged || ${mode} == retry-commit ]]; then
        printf '%s' "${entry/Fix a bug./Staging-only text.}" > CHANGELOG.md
        git add CHANGELOG.md
        printf '%s' "${entry}" > CHANGELOG.md
        actual=$(git status --short -- CHANGELOG.md)
        assert_equal "${actual}" 'MM CHANGELOG.md'
        git show :CHANGELOG.md > "${tmp}/staged-changelog"
        cp -- CHANGELOG.md "${tmp}/working-changelog"
        before=$(set -e; release_repository_state)

        if [[ ${mode} == partially-staged ]]; then
          local diff_layer real_git
          real_git=$(command -v git)
          mkdir -- "${tmp}/bin"
          cat > "${tmp}/bin/git" <<'EOF'
#!/usr/bin/env bash
case "${FAIL_DIFF_LAYER}:$*" in
  'staged:diff --cached --quiet -- CHANGELOG.md' | 'unstaged:diff --quiet -- CHANGELOG.md') exit 128 ;;
esac
exec "${REAL_GIT}" "$@"
EOF
          chmod +x "${tmp}/bin/git"
          for diff_layer in staged unstaged; do
            status=0
            PATH="${tmp}/bin:${PATH}" REAL_GIT="${real_git}" FAIL_DIFF_LAYER="${diff_layer}" \
              ./scripts/release v1.2.3 > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
            assert_equal "${status}" 1
            [[ ! -s ${tmp}/stdout ]] || fail 'Unexpected stdout after Git diff failure'
            assert_file_contains "${tmp}/stderr" "Cannot check ${diff_layer} changes to CHANGELOG.md (Git exit 128)"
            actual=$(set -e; release_repository_state)
            assert_equal "${actual}" "${before}"
            [[ ! -e .git/obb-release.lock ]] || fail 'Release lock was not removed'
          done
        fi

        status=0
        ./scripts/release v1.2.3 > "${tmp}/stdout" 2> "${tmp}/stderr" || status=$?
        assert_equal "${status}" 1
        [[ ! -s ${tmp}/stdout ]] || fail 'Unexpected stdout for partially staged changelog'
        assert_file_contains "${tmp}/stderr" 'git diff --cached -- CHANGELOG.md'
        assert_file_contains "${tmp}/stderr" 'git diff -- CHANGELOG.md'
        # The runner enables pipefail to propagate a failed git show.
        # shellcheck disable=SC2312
        git show :CHANGELOG.md | cmp -s -- - "${tmp}/staged-changelog" || fail 'Staged changelog changed'
        cmp -s -- CHANGELOG.md "${tmp}/working-changelog" || fail 'Working changelog changed'
        actual=$(set -e; release_repository_state)
        assert_equal "${actual}" "${before}"
        [[ ! -e .git/obb-release.lock ]] || fail 'Release lock was not removed'

        # Reconcile the two versions before retrying the release.
        git add CHANGELOG.md
      fi
      before=$(set -e; release_repository_state)
      run_and_capture ./scripts/release --check-changelog v1.2.3
      assert_status 0
      assert_equal "${CAPTURED_STDOUT}" ''
      assert_equal "${CAPTURED_STDERR}" ''
      actual=$(set -e; release_repository_state)
      assert_equal "${actual}" "${before}"

      run_and_capture ./scripts/release v1.2.3
      assert_status 0
      if [[ ${mode} == retry-tag ]]; then
        actual=$(git rev-parse HEAD)
        assert_equal "${actual}" "${commit}"
      fi
      if [[ ${mode} == partially-staged || ${mode} == retry-commit ]]; then
        actual=$(git rev-parse HEAD^)
        assert_equal "${actual}" "${original_head}"
      fi
      if [[ ${mode} == retry-push ]]; then
        actual=$(git rev-parse HEAD)
        assert_equal "${actual}" "${commit}"
        actual=$(git rev-parse v1.2.3)
        assert_equal "${actual}" "${tag_object}"
      fi
      commit=$(git rev-parse HEAD)
      actual=$(git cat-file -t v1.2.3)
      assert_equal "${actual}" tag
      actual=$(git rev-parse 'v1.2.3^{commit}')
      assert_equal "${actual}" "${commit}"
      actual=$(git --git-dir "${tmp}/${mode}/origin.git" rev-parse main)
      assert_equal "${actual}" "${commit}"
      actual=$(git --git-dir "${tmp}/${mode}/origin.git" rev-parse 'v1.2.3^{commit}')
      assert_equal "${actual}" "${commit}"
      actual=$(git show v1.2.3:CHANGELOG.md)
      assert_equal "${actual}" "${entry%$'\n'}"
      actual=$(git show v1.2.3:README.md)
      assert_equal "${actual}" "${readme_expected}"
      assert_file_contains README.md 'release_tag=v1.2.3'
      assert_file_contains README.md '    release_tag: v1.2.3'
      assert_file_contains README.md '# >>> OBB:BEGIN variant=full source=github version=v1.2.3'
      ./scripts/generate-skill-templates --check --version v1.2.3
      tag_object=$(git rev-parse v1.2.3)
      actual=$(git --git-dir "${tmp}/${mode}/origin.git" rev-parse v1.2.3)
      assert_equal "${actual}" "${tag_object}"
      git checkout --quiet --detach v1.2.3
      before=$(set -e; release_repository_state)
      run_and_capture ./scripts/release --check-changelog v1.2.3
      assert_status 0
      actual=$(set -e; release_repository_state)
      assert_equal "${actual}" "${before}"
    )
  done
}

run_release_tests() {
  run_test "stable_release_tags" test_stable_release_tags
  run_test "invalid_release_changelogs" test_invalid_release_changelogs
  run_test "valid_release_changelog" test_valid_release_changelog
}
