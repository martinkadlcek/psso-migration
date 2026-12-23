# Configuration

Settings are ordinary macOS preferences in the domain of the app's bundle
identifier, `io.github.psso-migration` by default. For each key the app uses the
first value it finds:

1. a configuration profile from your MDM (recommended),
2. `/Library/Preferences/io.github.psso-migration.plist`, writable by root only,
3. the default.

User-level preferences are ignored. Invalid values fall back to the default and
are reported in `~/Library/Logs/pSSO Migration/migration.log`.

Start from [`examples/psso-migration.mobileconfig`](../examples/psso-migration.mobileconfig).
If your MDM asks for a preference domain and a plist instead of a profile (for
example Jamf Pro's "Application & Custom Settings"), use the domain above and
the keys below. Generate new `PayloadUUID` values with `uuidgen`.

## Branding

| Key | Type | Default | Meaning |
|---|---|---|---|
| `OrganizationName` | string | Your Organization | Shown in titles and dialog pictures. Use the name of your Entra tenant so the pictures match the real dialogs. |
| `EmailDomain` | string | example.com | Used to show the user's address when the account has none |
| `AccentColor` | string | 2563EB | RRGGBB |
| `LogoPath` | string | none | Absolute path of an image for the dark header, 32 pt high. Without it the organization name is shown. |
| `BackgroundImagePath` | string | none | Absolute path of a window background. Without it a gradient is used. |

Deploy the image files yourself, for example to `/Library/Application Support/YourOrg/`.

## Support contacts

Contacts that are not set are hidden.

| Key | Type | Example |
|---|---|---|
| `SupportPhone` | string | +1 555 0100 |
| `SupportEmail` | string | helpdesk@contoso.com |
| `SupportURL` | string | https://help.contoso.com |

## MDM

| Key | Type | Default | Meaning |
|---|---|---|---|
| `MDMProvider` | string | generic | `generic`, or `workspaceone` for "Sync" and "Reinstall profile" buttons through Intelligent Hub |
| `MDMName` | string | your MDM | Name used in the texts |
| `MDMAgentPath` | string | none | App the user can open to check in, such as `/Applications/Self Service.app` |

`workspaceone` fills in `MDMName` and `MDMAgentPath`; you can still override them.

## Behaviour

| Key | Type | Default | Meaning |
|---|---|---|---|
| `MigrationDeadline` | date | none | The footer counts down during the last 30 days. An ISO 8601 string also works. |
| `LockScreenAfterDeadline` | boolean | false | After the deadline, lock the screen each time the app starts on a Mac that is not migrated. Requires the Accessibility permission, which you can grant with a PPPC profile. |
| `PreventQuit` | boolean | false | Hide the window buttons and refuse Quit until the migration is done |
| `LaunchAtLogin` | boolean | true | Open at login until the migration is done |
| `ReminderIntervalHours` | number | 6 | Reopen the app at this interval while the Mac is bound or the account is mobile. 0 turns it off, minimum 0.25. |
| `RemoveAppWhenComplete` | boolean | true | Delete the app from `/Applications` at the end. Asks for an administrator password. |

`PreventQuit` and `LockScreenAfterDeadline` are intrusive. Announce them to users
before you turn them on.

## Changing the bundle identifier

Set `PRODUCT_BUNDLE_IDENTIFIER` in `Config/Project.xcconfig` and use the same
value as `PayloadType` in your profile. `make test-config` checks that the
example profile matches.
