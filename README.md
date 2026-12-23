# pSSO Migration

A macOS app that walks users through moving their Mac from an Active Directory
binding to **Platform SSO with Microsoft Entra ID**, without a visit from IT and
without losing their local account, files or keychain.

![The registration step of the wizard](docs/screenshot.png)

The wizard:

1. checks that Microsoft Company Portal is installed,
2. waits for the Platform SSO profile from your MDM,
3. guides the user through the Entra ID registration, with pictures of each dialog,
4. converts the AD mobile account to a local account,
5. removes the Active Directory binding and any leftovers,
6. cleans up after itself.

The interface is in English and Czech. It works with any MDM and has extra
shortcuts for Workspace ONE.

## Try it

Demo mode shows the whole wizard and never changes the Mac:

```sh
make demo                                 # with examples/demo-config.plist
scripts/run-demo.sh ~/my-config.plist     # with your own settings
```

## Requirements

- macOS 14 or later on the Macs being migrated
- Users who are local administrators while they migrate
- Company Portal and a Platform SSO profile, both deployed by your MDM
- Xcode 16 or later to build

## Set it up

1. Copy `examples/psso-migration.mobileconfig` and fill in your organization's
   name, support contacts and MDM. All settings are described in
   [docs/configuration.md](docs/configuration.md). No rebuild is needed.
2. Deploy that profile with your MDM.
3. Deploy the `.pkg`. It opens the app for the logged-in user.

See [docs/deployment.md](docs/deployment.md) for signing, deployment order,
cleanup of the AD computer records, logs and rollback.

> **Test on a spare Mac first.** The app edits account records and removes the
> domain binding. Read [What it changes](docs/deployment.md#what-it-changes).

## Security

- The app contains no credentials and needs none for your domain. The unbind is
  local, so the computer record stays in Active Directory for you to delete.
- The user's password goes only to `sudo` through standard input. It is never
  logged or written to disk.
- Settings are read only from managed preferences or a root-owned file, so users
  cannot change them.

Please report vulnerabilities as described in [SECURITY.md](SECURITY.md).

## Development

```sh
make check   # shellcheck, tests, build
make dist    # dist/*.pkg and dist/*.dmg
```

| Path | Contents |
|---|---|
| `pSSO Migration/Logic` | configuration, state detection, migration actions |
| `pSSO Migration/Views` | wizard, theme, dialog pictures |
| `pSSO Migration/Resources` | scripts that do the system changes, translations |
| `Config/Project.xcconfig` | bundle identifier and version |
| `tests` | script tests with fake system tools, configuration tests |

## Limitations

- Only Microsoft Entra ID through Company Portal is supported.
- macOS does not report whether the registration notification is visible, so the
  app asks the user to look for it.

## License

[MIT](LICENSE). Not affiliated with Apple or Microsoft. Product names are
trademarks of their owners.
