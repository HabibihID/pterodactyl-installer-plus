# Contributing

Contributions are welcome through a pull request. Keep changes focused,
preserve the upstream GPLv3 notices, and do not add bundled paid themes or
licensed files.

Before opening a pull request:

```bash
sudo bash tests/run-tests.sh
shellcheck -e SC1091 install.sh lib/*.sh installers/*.sh ui/*.sh tests/*.sh scripts/*.sh
git diff --check
```

Theme changes should include hermetic tests using the mock Blueprint command.
Nookure changes should use the mock Panel/PHP/Composer fixtures. Never test
against a production Panel without an independent backup.

Please state the user-visible behavior, operating-system assumptions, and
validation performed in the pull request description. This project is an
unofficial fork and is not associated with the official Pterodactyl Project.
