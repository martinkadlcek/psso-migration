#!/bin/bash
# Builds dist/pSSO-Migration-<version>.pkg and .dmg.
#
# Optional environment variables:
#   APP_SIGN_IDENTITY   "Developer ID Application: ..."  (default: ad-hoc)
#   PKG_SIGN_IDENTITY   "Developer ID Installer: ..."    (default: unsigned)
#   NOTARY_PROFILE      notarytool keychain profile; needs both identities
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="pSSO Migration"
APP_SIGN_IDENTITY="${APP_SIGN_IDENTITY:--}"
PKG_SIGN_IDENTITY="${PKG_SIGN_IDENTITY:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
if [ -n "$NOTARY_PROFILE" ] && { [ "$APP_SIGN_IDENTITY" = "-" ] || [ -z "$PKG_SIGN_IDENTITY" ]; }; then
    echo "NOTARY_PROFILE needs APP_SIGN_IDENTITY and PKG_SIGN_IDENTITY" >&2
    exit 1
fi

setting() { sed -n "s/^$1 = //p" Config/Project.xcconfig; }
VERSION="$(setting MARKETING_VERSION)"
BUNDLE_ID="$(setting PRODUCT_BUNDLE_IDENTIFIER)"

work="$(mktemp -d -t psso-build)"
trap 'rm -rf "$work"' EXIT

echo "Building $APP_NAME $VERSION ($BUNDLE_ID)"
xcodebuild -project "$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration Release \
    -derivedDataPath "$work/derived" -destination "generic/platform=macOS" \
    CODE_SIGNING_ALLOWED=NO build -quiet

root="$work/root"
app="$root/Applications/$APP_NAME.app"
mkdir -p "$root/Applications" "$work/scripts" dist
ditto "$work/derived/Build/Products/Release/$APP_NAME.app" "$app"
# Debug symbols carry the paths of the build machine.
strip -S "$app/Contents/MacOS/$APP_NAME"
sign=(codesign --force --options runtime --entitlements Config/App.entitlements --sign "$APP_SIGN_IDENTITY")
[ "$APP_SIGN_IDENTITY" = "-" ] || sign+=(--timestamp)
"${sign[@]}" "$app"
codesign --verify --strict "$app"

base="dist/pSSO-Migration-$VERSION"
rm -f "$base.pkg" "$base.dmg"

install -m 755 scripts/postinstall "$work/scripts/postinstall"
# Without this, Installer may "upgrade" a copy of the app elsewhere on disk.
pkgbuild --analyze --root "$root" "$work/components.plist" >/dev/null
plutil -replace 0.BundleIsRelocatable -bool NO "$work/components.plist"
pkg=(pkgbuild --root "$root" --component-plist "$work/components.plist" --install-location /
     --scripts "$work/scripts" --identifier "$BUNDLE_ID" --version "$VERSION")
[ -z "$PKG_SIGN_IDENTITY" ] || pkg+=(--sign "$PKG_SIGN_IDENTITY")
"${pkg[@]}" "$base.pkg" >/dev/null

mkdir "$work/dmg"
ditto "$app" "$work/dmg/$APP_NAME.app"
ln -s /Applications "$work/dmg/Applications"
hdiutil create -quiet -volname "$APP_NAME $VERSION" -srcfolder "$work/dmg" -format UDZO "$base.dmg"

if [ -n "$NOTARY_PROFILE" ]; then
    codesign --sign "$APP_SIGN_IDENTITY" --timestamp "$base.dmg"
    for file in "$base.pkg" "$base.dmg"; do
        xcrun notarytool submit "$file" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$file"
    done
fi

(cd dist && shasum -a 256 "pSSO-Migration-$VERSION".{pkg,dmg} | tee "pSSO-Migration-$VERSION.sha256")
