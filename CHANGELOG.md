# Changelog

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

- Add an installable OBB skill with ready-to-use templates for AI agents ([`e7917cf`](https://github.com/octivi/bash-boilerplate/commit/e7917cf), [`53f5d03`](https://github.com/octivi/bash-boilerplate/commit/53f5d03), [`14379aa`](https://github.com/octivi/bash-boilerplate/commit/14379aa)) (Marcin Engelmann)

### Fixed

- Correct the `OBB:BEGIN` marker in `octivi-bash-boilerplate-update` so embedded header updates are recognized ([`c0b6959`](https://github.com/octivi/bash-boilerplate/commit/c0b6959)) (Marcin Engelmann)

## [1.1.0] - 2026-02-19

### Changed

- Rename updater command from `update-octivi-bash-boilerplate` to `octivi-bash-boilerplate-update` and align update/install paths for distributed artifacts ([`743c2c5`](https://github.com/octivi/bash-boilerplate/commit/743c2c5)) (Marcin Engelmann)
- Improve portability and runtime compatibility by keeping support for older Bash variants and removing dependency on external `sleep` in spinner timing ([`ea14437`](https://github.com/octivi/bash-boilerplate/commit/ea14437), [`debbaf1`](https://github.com/octivi/bash-boilerplate/commit/debbaf1), [`4a15d17`](https://github.com/octivi/bash-boilerplate/commit/4a15d17), [`b4f1fec`](https://github.com/octivi/bash-boilerplate/commit/b4f1fec)) (Marcin Engelmann)

### Added

- Add a minimalistic boilerplate variant for scripts that need only the core header block ([`39d80a8`](https://github.com/octivi/bash-boilerplate/commit/39d80a8)) (Marcin Engelmann)
- Add helpers to detect whether the script is sourced and whether the shell session is interactive ([#3](https://github.com/octivi/bash-boilerplate/issues/3)) ([`08cb93b`](https://github.com/octivi/bash-boilerplate/commit/08cb93b), [`e56dade`](https://github.com/octivi/bash-boilerplate/commit/e56dade)) (Marcin Engelmann)
- Add spinner support with multiple styles and associative lookup for spinner definitions ([#4](https://github.com/octivi/bash-boilerplate/issues/4)) ([`c4feeb2`](https://github.com/octivi/bash-boilerplate/commit/c4feeb2), [`3a8793f`](https://github.com/octivi/bash-boilerplate/commit/3a8793f), [`afe1523`](https://github.com/octivi/bash-boilerplate/commit/afe1523)) (Marcin Engelmann)
- Add an option to execute scripts directly by calling `main()` and add updater support for embedded (copy-pasted) OBB blocks ([`6c4e9a6`](https://github.com/octivi/bash-boilerplate/commit/6c4e9a6), [`b279b7e`](https://github.com/octivi/bash-boilerplate/commit/b279b7e)) (Marcin Engelmann)
- Add startup Bash version validation and fail early when running below Bash 4.4 ([`b60b1ac`](https://github.com/octivi/bash-boilerplate/commit/b60b1ac)) (Marcin Engelmann)

### Fixed

- Log `ERROR` in `die()` only when the exit code is non-zero ([`6473cd9`](https://github.com/octivi/bash-boilerplate/commit/6473cd9)) (Marcin Engelmann)
- Silence TTY errors in `spin()` when running without an attached TTY ([`1c40146`](https://github.com/octivi/bash-boilerplate/commit/1c40146)) (Marcin Engelmann)
- Fix executable permission on `octivi-bash-boilerplate-update` so the updater can run directly after installation ([`afbb03d`](https://github.com/octivi/bash-boilerplate/commit/afbb03d)) (Marcin Engelmann)

## [1.0.0] - 2025-12-16

### Added

- Publish the first public release of Octivi Bash Boilerplate ([`7813171`](https://github.com/octivi/bash-boilerplate/commit/7813171), [`8e830c5`](https://github.com/octivi/bash-boilerplate/commit/8e830c5)) (Marcin Engelmann)

[1.3.0]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.3.0
[1.2.0]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.2.0
[1.1.0]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.1.0
[1.0.0]: https://github.com/octivi/bash-boilerplate/releases/tag/v1.0.0
