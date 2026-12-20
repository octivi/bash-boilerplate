# Changelog

## [2.0.0] - 2026-12-20

### Changed

- **Breaking:** Print log arguments literally, including backslashes and percent signs, joining them
  with a single space regardless of `IFS`. Pass actual newlines or preformat messages with `printf`.
  ([`c65b659`](https://github.com/octivi/bash-boilerplate/commit/c65b659)) (Marcin Engelmann)
- **Breaking:** Require exactly one `variant=header` or `variant=full` attribute in each BEGIN
  marker. Use the marker to select the replacement block.
  ([`f421019`](https://github.com/octivi/bash-boilerplate/commit/f421019),
  [`fef974a`](https://github.com/octivi/bash-boilerplate/commit/fef974a)) (Marcin Engelmann)
- **Breaking:** Use `X.Y.Z` in version arguments and markers, with `vX.Y.Z` reserved for tags and
  download URLs. ([`8eb068d`](https://github.com/octivi/bash-boilerplate/commit/8eb068d)) (Marcin
  Engelmann)
- **Breaking:** Require the complete canonical `sha256sum` record for the expected artifact,
  including its basename and final newline, in a `.sha256sum` file. Publish byte-identical `.sha256`
  copies for v2.0.0 only to allow migration with the 1.3.0 updater.
  ([`b37abc7`](https://github.com/octivi/bash-boilerplate/commit/b37abc7),
  [`5ed30ac`](https://github.com/octivi/bash-boilerplate/commit/5ed30ac),
  [`57efcf6`](https://github.com/octivi/bash-boilerplate/commit/57efcf6),
  [`457c107`](https://github.com/octivi/bash-boilerplate/commit/457c107)) (Marcin Engelmann)
- **Breaking:** Update regular text files without NUL bytes with a single writer per target. Reject
  symbolic links and replace changed files atomically, preserving metadata and bytes outside the
  blocks. Unchanged files retain their inode, and other hard links retain the old content.
  ([`ad255e3`](https://github.com/octivi/bash-boilerplate/commit/ad255e3),
  [`8d8ad0b`](https://github.com/octivi/bash-boilerplate/commit/8d8ad0b)) (Marcin Engelmann)
- **Breaking:** Require an explicit readable `OBB_PATH` in the full-source template and accept an
  optional name in both full templates. Refresh template blocks with the updater.
  ([`f421019`](https://github.com/octivi/bash-boilerplate/commit/f421019),
  [`85bbde0`](https://github.com/octivi/bash-boilerplate/commit/85bbde0)) (Marcin Engelmann)
- Document migration from 1.x to 2.0.0, including how to install the new updater, normalize version
  markers and review calls to changed functions.
  ([`f5d9364`](https://github.com/octivi/bash-boilerplate/commit/f5d9364)) (Marcin Engelmann)
- Limit security updates to the 2.x series and end support for 1.x and earlier releases.
  ([`a68fbb8`](https://github.com/octivi/bash-boilerplate/commit/a68fbb8)) (Marcin Engelmann)

### Added

- Add an `install` release asset for the latest or a pinned version, with help and installation
  paths. Verify all three artifacts and check destination collisions before writing. A failed write
  can leave a partial installation, with a command to retry the resolved version. Propagate
  installer download failures in the documented commands.
  ([`8ed4fd9`](https://github.com/octivi/bash-boilerplate/commit/8ed4fd9),
  [`5c41350`](https://github.com/octivi/bash-boilerplate/commit/5c41350),
  [`3f548bb`](https://github.com/octivi/bash-boilerplate/commit/3f548bb),
  [`80bbfb5`](https://github.com/octivi/bash-boilerplate/commit/80bbfb5)) (Marcin Engelmann)
- Support execution from stdin and `bash -c`, leaving file constants empty when there is no script
  path and preserving direct execution and sourcing behavior. Allow fallback help text in `usage`
  and return status 1 when no help is available.
  ([`1ab632d`](https://github.com/octivi/bash-boilerplate/commit/1ab632d),
  [`aa778d2`](https://github.com/octivi/bash-boilerplate/commit/aa778d2)) (Marcin Engelmann)
- Add `stop_spin` to stop and reap background spinners safely under strict mode, including those
  that have already exited. ([`2621270`](https://github.com/octivi/bash-boilerplate/commit/2621270))
  (Marcin Engelmann)
- Add a release command that validates stable tags and dated changelog entries, stamps README
  examples and skill templates, formats README and changelog with Prettier, creates an annotated tag
  and atomically pushes it with `main`. Support retrying interrupted releases. Prettier is required
  to prepare a release. ([`76cd4b7`](https://github.com/octivi/bash-boilerplate/commit/76cd4b7),
  [`6634fe9`](https://github.com/octivi/bash-boilerplate/commit/6634fe9),
  [`7782061`](https://github.com/octivi/bash-boilerplate/commit/7782061),
  [`d383275`](https://github.com/octivi/bash-boilerplate/commit/d383275),
  [`a80536b`](https://github.com/octivi/bash-boilerplate/commit/a80536b),
  [`d7c2bc6`](https://github.com/octivi/bash-boilerplate/commit/d7c2bc6),
  [`8a55eda`](https://github.com/octivi/bash-boilerplate/commit/8a55eda)) (Marcin Engelmann)

### Removed

- **Breaking:** Remove the updater's `--variant` option and `OBB_REPO` setting. Set the variant in
  each marker and use `OBB_RELEASE_BASE_URL` to override the complete download base URL.
  ([`f421019`](https://github.com/octivi/bash-boilerplate/commit/f421019),
  [`8eb068d`](https://github.com/octivi/bash-boilerplate/commit/8eb068d)) (Marcin Engelmann)
- **Breaking:** Remove `scripts/generate-skill-templates` and its automation. Refresh embedded
  template blocks with the updater and validate their contents in CI.
  ([`f421019`](https://github.com/octivi/bash-boilerplate/commit/f421019),
  [`e255da6`](https://github.com/octivi/bash-boilerplate/commit/e255da6)) (Marcin Engelmann)

### Fixed

- Preserve empty, whitespace-only and unterminated piped log lines and propagate logging write
  errors. Keep the requested nonzero exit status of `die` if logging fails, and print help comments
  literally. ([`e04ff6a`](https://github.com/octivi/bash-boilerplate/commit/e04ff6a),
  [`780de66`](https://github.com/octivi/bash-boilerplate/commit/780de66),
  [`aa778d2`](https://github.com/octivi/bash-boilerplate/commit/aa778d2)) (Marcin Engelmann)
- Avoid consuming terminal input during spinner animation and skip animation when the necessary
  terminal is unavailable. ([`29736a5`](https://github.com/octivi/bash-boilerplate/commit/29736a5),
  [`2621270`](https://github.com/octivi/bash-boilerplate/commit/2621270)) (Marcin Engelmann)
- Reject malformed updater options and markers before changing the affected files, and prepare both
  readable, nonempty block sources with paired header strip markers before updating any target.
  ([`215aa85`](https://github.com/octivi/bash-boilerplate/commit/215aa85),
  [`fef974a`](https://github.com/octivi/bash-boilerplate/commit/fef974a),
  [`c23ae00`](https://github.com/octivi/bash-boilerplate/commit/c23ae00),
  [`8eb068d`](https://github.com/octivi/bash-boilerplate/commit/8eb068d)) (Marcin Engelmann)
- Keep targets intact on comparison or replacement failures, clean up staged files after failure or
  signals, and report updated, skipped and failed targets.
  ([`ad255e3`](https://github.com/octivi/bash-boilerplate/commit/ad255e3),
  [`d0a487a`](https://github.com/octivi/bash-boilerplate/commit/d0a487a),
  [`8d8ad0b`](https://github.com/octivi/bash-boilerplate/commit/8d8ad0b)) (Marcin Engelmann)
- Source libraries using paths beginning with a dash in the full-source template.
  ([`85bbde0`](https://github.com/octivi/bash-boilerplate/commit/85bbde0)) (Marcin Engelmann)

## [1.3.0] - 2026-12-17

### Fixed

- Resolve script paths that start with `-` correctly, ignore `CDPATH` when locating scripts, and
  stop if `dirname` fails ([#17](https://github.com/octivi/bash-boilerplate/issues/17))
  ([`1a869cd`](https://github.com/octivi/bash-boilerplate/commit/1a869cd)) (Marcin Engelmann)
- Report write errors when updating embedded OBB blocks and keep the affected scripts intact
  ([`0ccee62`](https://github.com/octivi/bash-boilerplate/commit/0ccee62)) (Marcin Engelmann)
- Return an error from `usage()` when it cannot read the script and from `print()` when it cannot
  generate a timestamp ([`0ccee62`](https://github.com/octivi/bash-boilerplate/commit/0ccee62))
  (Marcin Engelmann)

## [1.2.0] - 2026-07-30

### Added

- Add an installable OBB skill with ready-to-use templates for AI agents
  ([`e7917cf`](https://github.com/octivi/bash-boilerplate/commit/e7917cf),
  [`53f5d03`](https://github.com/octivi/bash-boilerplate/commit/53f5d03),
  [`14379aa`](https://github.com/octivi/bash-boilerplate/commit/14379aa)) (Marcin Engelmann)

### Fixed

- Correct the `OBB:BEGIN` marker in `octivi-bash-boilerplate-update` so embedded header updates are
  recognized ([`c0b6959`](https://github.com/octivi/bash-boilerplate/commit/c0b6959)) (Marcin
  Engelmann)

## [1.1.0] - 2026-02-19

### Changed

- Rename updater command from `update-octivi-bash-boilerplate` to `octivi-bash-boilerplate-update`
  and align update/install paths for distributed artifacts
  ([`743c2c5`](https://github.com/octivi/bash-boilerplate/commit/743c2c5)) (Marcin Engelmann)
- Improve portability and runtime compatibility by keeping support for older Bash variants and
  removing dependency on external `sleep` in spinner timing
  ([`ea14437`](https://github.com/octivi/bash-boilerplate/commit/ea14437),
  [`debbaf1`](https://github.com/octivi/bash-boilerplate/commit/debbaf1),
  [`4a15d17`](https://github.com/octivi/bash-boilerplate/commit/4a15d17),
  [`b4f1fec`](https://github.com/octivi/bash-boilerplate/commit/b4f1fec)) (Marcin Engelmann)

### Added

- Add a minimalistic boilerplate variant for scripts that need only the core header block
  ([`39d80a8`](https://github.com/octivi/bash-boilerplate/commit/39d80a8)) (Marcin Engelmann)
- Add helpers to detect whether the script is sourced and whether the shell session is interactive
  ([#3](https://github.com/octivi/bash-boilerplate/issues/3))
  ([`08cb93b`](https://github.com/octivi/bash-boilerplate/commit/08cb93b),
  [`e56dade`](https://github.com/octivi/bash-boilerplate/commit/e56dade)) (Marcin Engelmann)
- Add spinner support with multiple styles and associative lookup for spinner definitions
  ([#4](https://github.com/octivi/bash-boilerplate/issues/4))
  ([`c4feeb2`](https://github.com/octivi/bash-boilerplate/commit/c4feeb2),
  [`3a8793f`](https://github.com/octivi/bash-boilerplate/commit/3a8793f),
  [`afe1523`](https://github.com/octivi/bash-boilerplate/commit/afe1523)) (Marcin Engelmann)
- Add an option to execute scripts directly by calling `main()` and add updater support for embedded
  (copy-pasted) OBB blocks ([`6c4e9a6`](https://github.com/octivi/bash-boilerplate/commit/6c4e9a6),
  [`b279b7e`](https://github.com/octivi/bash-boilerplate/commit/b279b7e)) (Marcin Engelmann)
- Add startup Bash version validation and fail early when running below Bash 4.4
  ([`b60b1ac`](https://github.com/octivi/bash-boilerplate/commit/b60b1ac)) (Marcin Engelmann)

### Fixed

- Log `ERROR` in `die()` only when the exit code is non-zero
  ([`6473cd9`](https://github.com/octivi/bash-boilerplate/commit/6473cd9)) (Marcin Engelmann)
- Silence TTY errors in `spin()` when running without an attached TTY
  ([`1c40146`](https://github.com/octivi/bash-boilerplate/commit/1c40146)) (Marcin Engelmann)
- Fix executable permission on `octivi-bash-boilerplate-update` so the updater can run directly
  after installation ([`afbb03d`](https://github.com/octivi/bash-boilerplate/commit/afbb03d))
  (Marcin Engelmann)

## [1.0.0] - 2025-12-16

### Added

- Publish the first public release of Octivi Bash Boilerplate
  ([`7813171`](https://github.com/octivi/bash-boilerplate/commit/7813171),
  [`8e830c5`](https://github.com/octivi/bash-boilerplate/commit/8e830c5)) (Marcin Engelmann)

[2.0.0]: https://github.com/octivi/bash-boilerplate/releases/tag/v2.0.0
[1.3.0]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.3.0
[1.2.0]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.2.0
[1.1.0]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.1.0
[1.0.0]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.0.0
