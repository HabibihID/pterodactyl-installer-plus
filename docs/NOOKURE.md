# Nookure Panel fork

Nookure is installed by this project as a **full Pterodactyl Panel fork
update**. It is not a Blueprint extension and it is intentionally separate
from the Blueprint theme manager.

## Official source and compatibility

The updater downloads only the `panel.tar.gz` asset from the official
[`Nookure/NookTheme`](https://github.com/Nookure/NookTheme) GitHub release:

<https://github.com/Nookure/NookTheme/releases/latest/download/panel.tar.gz>

The upstream installation guide documents PHP 8.2+, maintenance mode,
Composer, cache clearing, migrations, permissions, queue restart, and leaving
maintenance mode:

<https://github.com/Nookure/NookTheme/blob/main/README.md>

The existing Panel must be Pterodactyl v1.x. Panel v2 is rejected. Composer
must be installed, and the updater uses the PHP binary available on the host
when `/usr/bin/php8.3` is not present.

## Commands

Update an existing Panel using the latest Nookure release:

```bash
sudo bash install.sh --nookure
```

Select a specific Nookure release tag:

```bash
sudo bash install.sh --nookure --nookure-version theme-1.4.0-1.15.2
```

The GitHub release asset digest is used automatically. To explicitly pin a
known digest, pass a 64-character SHA-256 value:

```bash
sudo bash install.sh --nookure \
  --nookure-version theme-1.4.0-1.15.2 \
  --nookure-sha256 <sha256>
```

Nookure releases follow the official Panel with a delay. If the release is based
on an older version than the installed Panel, the updater stops before it changes
anything. To accept the downgrade and the loss of newer security fixes:

```bash
sudo bash install.sh --nookure --allow-downgrade
```

`--theme nookure` does the same as `--nookure`.

The interactive main menu has a separate **Install/update Nookure Panel fork**
entry, and the theme menu lists Nookure too. Both ask for the release tag and
confirmation before starting.

## Update behavior

Before changing the Panel, the updater:

1. verifies that an existing Panel v1 installation is present;
2. checks PHP 8.2+ and Composer;
3. resolves the official GitHub release and verifies its SHA-256 digest;
4. rejects absolute, backslash, and `..` paths in the tar archive;
5. refuses to replace a newer Panel version without your consent;
6. creates a mandatory `nookure-panel-backup-*.tar.gz` archive;
7. attempts a MariaDB/MySQL dump unless `SKIP_DB_BACKUP=true`;
8. enters Laravel maintenance mode;
9. extracts the release without overwriting `.env`, and resets Blueprint if it was
   installed;
10. runs Composer, clears view/config caches, and runs migrations/seeding;
11. restores Panel ownership and restarts the Laravel queue;
12. leaves maintenance mode.

If a step fails after this run entered maintenance mode, the installer attempts
`php artisan up` before exiting. If the Panel was already in maintenance mode,
that state is preserved.

Backups are written under
`/var/backups/pterodactyl-installer` by default. Override the location with
`BACKUP_DIR`; override the Panel path with `PANEL_DIR`.

## Nookure and Blueprint themes

Blueprint themes work on a Nookure Panel, but the order matters. Nookure replaces
the files that Blueprint patched, so an update removes installed Blueprint themes.
The updater names them; install them again afterwards.

## Licensing and attribution

This repository does not bundle Nookure release files. Nookure and its
upstream Pterodactyl code retain their own licenses and attribution. Nookure
is not affiliated with the official Pterodactyl Project. This installer
project remains an unofficial GPLv3 project.
