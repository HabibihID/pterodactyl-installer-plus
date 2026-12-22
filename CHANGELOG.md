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
