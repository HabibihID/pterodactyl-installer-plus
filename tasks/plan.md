# Nookure Panel Fork Installer Plan

## Goal

Add Nookure as a separate Panel-fork update flow. It must not be represented as
a Blueprint theme or share the Blueprint package installer.

## Constraints

- Preserve the existing Panel, Wings, combined, canary, uninstall, and
  Blueprint-theme flows.
- Require an existing Pterodactyl Panel v1 installation.
- Create a mandatory Panel archive backup before changing files.
- Keep the panel in maintenance mode only during the update and restore it on
  success or failure.
- Download only the official `Nookure/NookTheme` `panel.tar.gz` release asset,
  validate its archive paths, and verify the GitHub-provided or user-provided
  SHA-256 digest.
- Do not bundle Nookure Panel files in this repository.
- Keep the flow hermetic-testable without a live Panel or network download.

## Slices

1. **Contract and tests**
   - Add CLI/menu contract assertions and a hermetic Nookure update fixture.
   - Cover mandatory backup, command order, checksum/archive validation, and
     maintenance restoration on failure.
2. **Installer implementation**
   - Add Nookure release resolution, secure archive handling, Panel validation,
     backup, maintenance-mode lifecycle, Composer/cache/database/permission/
     queue steps, and failure cleanup.
   - Add an interactive UI entrypoint and CLI wiring.
3. **Documentation**
   - Document Nookure separately in English and Indonesian docs, including its
     fork semantics, source, compatibility, backup behavior, and commands.
   - Update changelog and contribution/testing notes.
4. **Verification**
   - Run Bash syntax checks, ShellCheck, the hermetic suite, and a diff/secret
     review.

## Acceptance criteria

- `bash install.sh --help` documents `--nookure`.
- The interactive menu has a distinct Nookure Panel-fork action.
- `bash install.sh --nookure` updates an existing Panel only after a backup.
- Remote downloads are restricted to the official HTTPS release asset and are
  checksum-verified.
- A failed update attempts `artisan up` if this run entered maintenance mode.
- Existing tests continue to pass and new tests pass without network access.
