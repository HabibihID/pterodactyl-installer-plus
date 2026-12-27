# Changelog

This project follows [Semantic Versioning](https://semver.org/).

## next-release

Reserved for changes after the initial public release.

### Added

- Separate Nookure Panel-fork updater sourced from the official
  `Nookure/NookTheme` release asset.
- Mandatory Panel backups, release SHA-256 verification, tar path validation,
  maintenance-mode restoration, Composer/cache/database/permission/queue steps,
  and hermetic Nookure tests.
- `--update-themes` and a menu entry to update installed free themes.
- Free themes Abyss Purple, Emerald Abyss, Crimson Abyss, Amber Abyss and
  NeverPanel.
- `--allow-downgrade` for `--nookure`.
- Nookure in the theme menu and as `--theme nookure`.

### Removed

- Nebula is no longer in the theme catalogue.

### Changed

- Panel v2 is installed from its latest stable release instead of the
  `2.0-develop` branch. Set `PTERODACTYL_PANEL_COMMIT` for a development build.
- Nookure stops when its release is based on an older Panel than the installed
  one.
- The Blueprint theme prompt is no longer shown after a Panel v2 installation.

### Fixed

- `--nookure` always failed with "must contain a top-level artisan file", and
  Techtyl usually failed with "must contain conf.yml", although both archives
  were valid.
- `--nookure` waited for an answer from Composer while the Panel was offline.
- Updating Blueprint removed all installed themes and could leave the Panel in
  maintenance mode.
- Installing a Blueprint theme after Nookure had replaced Blueprint broke the
  Panel.
- A failed frontend build was reported as a successful theme installation.
- Custom theme URLs that redirect, such as GitHub release downloads, failed.
- Declining telemetry still enabled it on Panel v1.
- Logging in was impossible when the Let's Encrypt certificate failed and the
  Panel fell back to HTTP.
- An error in the theme menu closed the installer, and a failed theme cancelled a
  combined Wings installation.
- The main menu looped forever without a terminal, and the combined canary entry
  named the wrong menu numbers.
- `scripts/set-github-repo.sh` did not change anything.

## v1.0.0 (2026-12-22)

### Added

- Complete Panel, Wings, combined-install, canary, and uninstall flows retained
  from the upstream installer baseline.
- Local checkout mode so `bash install.sh` works before the repository is
  published.
- Interactive and non-interactive Blueprint theme management.
- Blueprint installation with dependency checks, release digest validation,
  ownership configuration, and shortcut repair.
- Catalog support for Nebula, Darkenate, Lumen, Lutheme, Techtyl, custom
  `.blueprint` packages, and Blueprint-only installation.
- Panel archive backups, optional MariaDB/MySQL dumps, and rollback-oriented
  defaults before theme changes.
- SHA-256 validation and ZIP path-traversal checks for theme packages.
- English and Indonesian documentation, repository URL helper, ShellCheck CI,
  and hermetic installer tests.

### Changed

- Branding, repository defaults, and menu now identify
  `pterodactyl-installer-plus`.
- The original GPLv3 license, copyright notices, and unofficial-project
  disclaimer remain in place.

### Important

- Nebula is paid software. The installer never bundles or pirates it; users
  must supply a purchased `nebula.blueprint`.
- Blueprint themes support Pterodactyl Panel v1.x only. Panel v2 is rejected.
