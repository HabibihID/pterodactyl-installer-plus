# Blueprint themes

The theme manager installs Blueprint and Blueprint extensions on an existing
Pterodactyl Panel v1.x installation. It is deliberately separate from the
panel and Wings installers so an already-running panel can be backed up and
themed without reinstalling it.

Nookure is not a Blueprint theme. It is a full Panel fork update with its own
installer flow; see [`NOOKURE.md`](NOOKURE.md).

## Compatibility

- Pterodactyl Panel v1.x is required.
- Pterodactyl Panel v2 is rejected because Blueprint targets the v1 frontend.
- The bundled Blueprint installation flow tracks the latest Blueprint release.
- The release used while this catalog was prepared (`beta-2026-08`) is tested
  through Pterodactyl v1.15.1. A newer v1 release is allowed with a warning,
  but should be tested before production use.

## Catalog

| ID | Theme | Type | Source |
| --- | --- | --- | --- |
| `nebula` | Nebula | Paid | User-supplied purchased `nebula.blueprint` |
| `darkenate` | Darkenate | Free | `blueprint-community/extension-darkenate` |
| `lumen` | Lumen | Free | `luminare-dev/lumen-pterodactyl-theme` |
| `lutheme` | Lutheme | Free | `lucas11222/lutheme` |
| `techtyl` | Techtyl | Free | `theredstonee/Techtyl` |
| `custom` | Custom | User supplied | Any valid `.blueprint` archive |
| `blueprint` | Blueprint | Framework | Blueprint framework only |

Free catalog releases are pinned to a known release and SHA-256 digest in
`lib/themes.sh`. Pass `--theme-version latest` or a release tag to opt into a
different GitHub release. A custom checksum can be supplied with
`--sha256`.

### Nebula licensing

Nebula is a paid product. This repository does not include, mirror, or bypass
its license. Purchase it from the vendor, download the licensed file, and pass
that file to the installer:

```bash
bash install.sh --theme nebula --theme-file /root/nebula.blueprint
```

Purchase links:

- <https://www.sourcexchange.net/products/nebula>
- <https://builtbybit.com/resources/nebula.32442>

## Commands

Install a free catalog theme:

```bash
bash install.sh --theme darkenate
bash install.sh --theme lumen --theme-version latest
```

Install a local or HTTPS custom package:

```bash
bash install.sh --theme custom --theme-file /root/my-theme.blueprint
bash install.sh --theme custom --theme-file https://example.test/my-theme.blueprint
```

Inspect the catalog:

```bash
bash install.sh --list-themes
```

The interactive menu also supports installing Blueprint only, listing
installed extensions, updating Blueprint, making a backup, and removing an
extension.

## Backup behavior

Before an install, update, or removal, the manager creates a `tar.gz` backup
under `/var/backups/pterodactyl-installer` by default. It excludes generated
`node_modules`, `vendor`, `.git`, and runtime cache/log files. A MariaDB/MySQL
dump is attempted unless `SKIP_DB_BACKUP=true` is set.

Use `--no-backup` only when an independent rollback exists:

```bash
bash install.sh --theme custom --theme-file /root/my-theme.blueprint --no-backup
```

Override locations with `PANEL_DIR` and `BACKUP_DIR`.

## Archive validation

Before it changes the panel, the installer:

1. verifies the ZIP structure;
2. rejects absolute paths, backslash paths, and `..` path components;
3. requires `conf.yml`;
4. reads the lowercase alphabetic extension identifier;
5. requires a catalog package identifier to match its selected ID;
6. verifies the supplied or catalog SHA-256 digest when one is available.

Blueprint is then called from the panel directory. Installed status is checked
against Blueprint's `installed_extensions` database.
