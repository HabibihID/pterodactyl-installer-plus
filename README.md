# pterodactyl-installer-plus

[![ShellCheck and tests](https://github.com/HabibihID/pterodactyl-installer-plus/actions/workflows/shellcheck.yml/badge.svg)](https://github.com/HabibihID/pterodactyl-installer-plus/actions/workflows/shellcheck.yml)
[![License: GPL v3](https://img.shields.io/github/license/HabibihID/pterodactyl-installer-plus)](LICENSE)

An unofficial, complete Bash installer for **Pterodactyl Panel**, **Wings**,
the Nookure Panel fork, uninstallation, and Blueprint themes. It is a GPLv3 fork/modification of
[`pterodactyl-installer`](https://github.com/pterodactyl-installer/pterodactyl-installer).
This project is **not associated with the official Pterodactyl Project**.

## Features

- Installs the Panel, its dependencies, database, Nginx, cronjob, and pteroq.
- Installs Wings, Docker, and the systemd service.
- Chains Panel and Wings installation on one host.
- Supports stable/canary menu entries and Panel/Wings uninstallation.
- Updates an existing Pterodactyl v1 Panel to the official Nookure Panel fork,
  with a mandatory backup and maintenance-mode cleanup.
- Installs Blueprint and nine free Blueprint themes: Darkenate, Lumen, Lutheme,
  Techtyl, Abyss Purple, Emerald Abyss, Crimson Abyss, Amber Abyss, NeverPanel,
  and user-supplied custom extensions.
- Updates installed free themes to their latest release.
- Installs Nebula from a purchased `.blueprint` file supplied by the user.
- Creates a Panel archive and optionally a MariaDB/MySQL dump before theme
  changes.
- Verifies Panel compatibility, SHA-256 digests, and ZIP archive paths.

## Quick start

Run the installer as `root` from a local checkout:

```bash
sudo bash install.sh
```

After publishing this repository, the public one-liner is:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/HabibihID/pterodactyl-installer-plus/main/install.sh)
```

For a fork, update the repository URLs with:

```bash
bash scripts/set-github-repo.sh username/pterodactyl-installer-plus
```

Review the resulting diff before committing and pushing.

## Theme commands

List the catalog:

```bash
bash install.sh --list-themes
```

Install a free theme:

```bash
bash install.sh --theme darkenate
bash install.sh --theme lumen --theme-version latest
```

Update every installed free theme to its latest release:

```bash
bash install.sh --update-themes
```

Install a custom Blueprint package:

```bash
bash install.sh --theme custom --theme-file /root/my-theme.blueprint
bash install.sh --theme custom --theme-file https://example.test/my-theme.blueprint
```

The interactive theme menu also supports installing Blueprint only, listing
installed extensions, updating Blueprint, creating a backup, and removing an
extension.

## Nookure Panel fork

Nookure is a full Panel fork, not a Blueprint extension. Update an existing
Pterodactyl v1 Panel with the official Nookure release:

```bash
bash install.sh --nookure
bash install.sh --nookure --nookure-version theme-1.4.0-1.15.2
```

The updater requires PHP 8.2+ and Composer, creates a mandatory Panel backup,
verifies the official GitHub release digest, preserves `.env`, runs the
upstream update steps, and leaves maintenance mode even when an update step
fails. It rejects Panel v2.

Nookure releases follow the official Panel with a delay. If the release is based
on an older Panel than the installed one, the update stops, because it would undo
newer security fixes. Pass `--allow-downgrade` to install it anyway.

See [`docs/NOOKURE.md`](docs/NOOKURE.md) for the
full behavior and source links.

### Nebula licensing

Nebula is a paid product. This project does **not** bundle, mirror, or bypass
its license. Purchase it, download your licensed `nebula.blueprint`, and pass
it to the installer:

```bash
bash install.sh --theme nebula --theme-file /root/nebula.blueprint
```

Purchase links:

- <https://www.sourcexchange.net/products/nebula>
- <https://builtbybit.com/resources/nebula.32442>

## Theme compatibility and safety

Blueprint themes require Pterodactyl Panel v1.x. Panel v2 is rejected because
it has a different frontend. The Blueprint release used for the catalog was
tested through Panel v1.15.1; newer v1 versions are allowed with a warning and
should be tested before production use.

Before a theme changes the Panel, the installer:

1. validates the ZIP archive;
2. rejects absolute paths, backslash paths, and `..` path components;
3. requires and parses `conf.yml`;
4. matches a catalog package's identifier to its selected ID;
5. verifies a pinned or user-provided SHA-256 digest when available.

See [`docs/THEMES.md`](docs/THEMES.md) for the full catalog, backup behavior,
environment variables, and custom package details.

## Supported operating systems

The upstream Panel/Wings support matrix is retained:

| Distribution | Supported versions |
| --- | --- |
| Ubuntu | 22.04, 24.04, 26.04 |
| Debian | 12, 13 |
| Rocky Linux | 8, 9, 10 |
| AlmaLinux | 8, 9, 10 |

## Development and testing

The hermetic test suite uses mock Blueprint/Nookure commands and temporary fake
Panel fixtures. It does not run a real Blueprint build, Composer update, or
Nookure release update:

```bash
sudo bash tests/run-tests.sh
```

Run ShellCheck locally:

```bash
shellcheck -e SC1091 install.sh lib/*.sh installers/*.sh ui/*.sh tests/*.sh scripts/*.sh
```

GitHub Actions runs both ShellCheck and the hermetic tests.

## License and attribution

The upstream code remains under the GNU GPL v3. `LICENSE`, upstream copyright
notices, and attribution are retained. This project is an independent,
unofficial fork/modification.
