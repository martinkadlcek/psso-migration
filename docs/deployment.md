# Deployment

## Build and sign

```sh
make dist
```

creates `dist/pSSO-Migration-<version>.pkg` and `.dmg`. By default the app is
signed ad hoc and the package is unsigned. MDMs differ in whether they accept
unsigned packages; Apple's `InstallEnterpriseApplication` command requires a
signed one. With an Apple Developer ID:

```sh
APP_SIGN_IDENTITY="Developer ID Application: Your Org (TEAMID)" \
PKG_SIGN_IDENTITY="Developer ID Installer: Your Org (TEAMID)" \
NOTARY_PROFILE="your-notarytool-profile" \
make dist
```

## Order

1. Company Portal
2. Platform SSO profile (`com.apple.extensiblesso`)
3. The settings profile for this app, see [configuration.md](configuration.md)
4. The app package, scoped to a pilot group first

Install the settings before the app, because the package opens the app right away.

## What it changes

| Step | Change |
|---|---|
| Demobilize | Removes AD values from the account's `AuthenticationAuthority` and the mobile-account attributes, and adds the user to the local `admin` group. Password, SecureToken, keychain and home folder stay as they are. |
| Disconnect | Runs `dsconfigad -leave`; if the Mac is still bound, `dsconfigad -force -remove` with placeholder credentials. Then removes AD leftovers from all local accounts. |
| Finish | Removes the login item and the reminder, and the app itself if configured |

Every converted user becomes a local administrator. Remove the right afterwards
with your MDM if you do not want that.

**The computer record stays in Active Directory.** Delete stale records there
once the Macs are migrated.

## Scripts on their own

`psso-demobilize.sh` also works without the app, run as root:

```sh
psso-demobilize.sh --dry-run --cleanup-all   # log what would change
psso-demobilize.sh --cleanup-all             # clean Macs that are already unbound
psso-demobilize.sh --check <user>            # prints "mobile" or "local"
```

This helps on Macs where Company Portal keeps rejecting the password with
OpenDirectory error 5200 because AD values were left on the account.

## Logs

- `~/Library/Logs/pSSO Migration/migration.log`: the app
- `/var/log/psso-migration.log`: account conversion and unbind

## Rollback

Before each conversion the account record is saved to
`/Library/Application Support/pSSO Migration/backups/` (root only). If the local
password hash is missing after the change, the script restores the previous
values by itself. To return to Active Directory, bind the Mac again and sign in
with the domain account.

The backups contain account details. Delete them when the migration is finished.
