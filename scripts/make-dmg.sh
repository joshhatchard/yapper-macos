#!/bin/zsh
# Build a Release Yapper.app and package it as dist/Yapper-<version>.dmg.
#
# Usage: scripts/make-dmg.sh            (called by `make dmg`)
# Env:
#   SIGN_IDENTITY   codesign identity (name or hash), or "-" for ad-hoc. Default: a "Developer ID Application"
#                   identity if present, else the Apple Development identity matching
#                   Config/Signing.local.xcconfig (same certificate as `make run`), else ad-hoc.
#   NOTARY_PROFILE  notarytool keychain profile (default: yapper-notary). Notarisation is skipped when the
#                   profile is missing or the identity is not Developer ID.
#
# Builds go to build/release (gitignored), never the dev DerivedData, so the release app can't duplicate
# or replace the dev app. The app is built unsigned, then signed here, so Xcode can't hang on a keychain prompt.
set -euo pipefail

ROOT=${0:A:h:h}
cd "$ROOT"
BUILD=$ROOT/build/release
DIST=$ROOT/dist
NOTARY_PROFILE=${NOTARY_PROFILE:-yapper-notary}
ENTITLEMENTS=$ROOT/Config/Yapper.entitlements

die() { print -u2 -- "error: $*"; exit 1 }
# Run a command with a time limit (seconds) so a locked keychain can't hang the build.
with_timeout() { local secs=$1; shift; perl -e 'alarm shift; exec @ARGV' "$secs" "$@" }

# ---- 1. Pick a signing identity -------------------------------------------------------------------
identity=${SIGN_IDENTITY:-}
if [[ -z $identity ]]; then
  identity=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application:.*\)"/\1/p' | head -1)
fi
if [[ -z $identity && -f Config/Signing.local.xcconfig ]]; then
  team=$(sed -n 's/^DEVELOPMENT_TEAM *= *//p' Config/Signing.local.xcconfig | head -1)
  # Same certificate as the dev build, so macOS keeps Accessibility / Input Monitoring grants.
  identity=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development:.*\)"/\1/p' | head -1)
fi
identity=${identity:--}

if [[ $identity != - ]]; then
  # Probe-sign a throwaway file. A locked keychain (e.g. over SSH) fails or waits for a password prompt.
  probe=$(mktemp -t yapper-probe)
  cp /usr/bin/true "$probe"
  if ! with_timeout 20 codesign --force --sign "$identity" "$probe" >/dev/null 2>&1; then
    rm -f "$probe"
    die "cannot sign with '$identity': the keychain is locked or the key is unavailable (common over SSH).
Unlock it (security unlock-keychain ~/Library/Keychains/login.keychain-db) or run from Terminal on the Mac.
To build anyway with an ad-hoc signature: SIGN_IDENTITY=- make dmg"
  fi
  rm -f "$probe"
fi
if [[ $identity == - ]]; then
  print "Signing identity: ad-hoc (permissions must be re-granted per build; see README)"
else
  print "Signing identity: $identity"
fi

# ---- 2. Build Release, unsigned -------------------------------------------------------------------
rm -rf "$BUILD"
mkdir -p "$BUILD"
touch "$BUILD/.metadata_never_index"   # keep Spotlight / Launchpad from listing the build copy as a second Yapper
xcodebuild -quiet -project Yapper.xcodeproj -scheme Yapper -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath "$BUILD/DerivedData" \
  build CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
built=$BUILD/DerivedData/Build/Products/Release/Yapper.app
[[ -d $built ]] || die "Release build produced no Yapper.app"
# Sign in a scratch dir outside iCloud: on a synced Desktop the File Provider re-adds FinderInfo xattrs
# to the bundle, and codesign rejects them.
sign_dir=$(mktemp -d "${TMPDIR:-/tmp}/yapper-sign.XXXXXX")
trap 'rm -rf "$sign_dir"' EXIT
app=$sign_dir/Yapper.app
ditto --norsrc --noextattr "$built" "$app"
xattr -cr "$app"   # codesign rejects Finder info / resource forks

# ---- 3. Sign (hardened runtime + entitlements) ----------------------------------------------------
sign_args=(--force --sign "$identity" --options runtime --entitlements "$ENTITLEMENTS")
[[ $identity == - ]] || sign_args+=(--timestamp)
with_timeout 120 codesign "${sign_args[@]}" "$app"
codesign --verify --strict --verbose=2 "$app"

version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
dmg=$DIST/Yapper-$version.dmg
mkdir -p "$DIST"
rm -f "$dmg"

# ---- 4. Package the dmg ---------------------------------------------------------------------------
stage=$BUILD/dmg-stage
rm -rf "$stage"
mkdir -p "$stage"
ditto "$app" "$stage/Yapper.app"
ln -s /Applications "$stage/Applications"

# Volume icon from the app icon (iconset PNGs -> .icns).
iconset=$BUILD/VolumeIcon.iconset
icons=$ROOT/Yapper/Assets.xcassets/AppIcon.appiconset
rm -rf "$iconset"
mkdir -p "$iconset"
cp "$icons/icon_16.png"   "$iconset/icon_16x16.png"
cp "$icons/icon_32.png"   "$iconset/icon_16x16@2x.png"
cp "$icons/icon_32.png"   "$iconset/icon_32x32.png"
cp "$icons/icon_64.png"   "$iconset/icon_32x32@2x.png"
cp "$icons/icon_128.png"  "$iconset/icon_128x128.png"
cp "$icons/icon_256.png"  "$iconset/icon_128x128@2x.png"
cp "$icons/icon_256.png"  "$iconset/icon_256x256.png"
cp "$icons/icon_512.png"  "$iconset/icon_256x256@2x.png"
cp "$icons/icon_512.png"  "$iconset/icon_512x512.png"
cp "$icons/icon_1024.png" "$iconset/icon_512x512@2x.png"
iconutil -c icns "$iconset" -o "$BUILD/VolumeIcon.icns"

if command -v create-dmg >/dev/null 2>&1; then
  # Positioned icons; create-dmg drives Finder, so it needs a logged-in GUI session.
  create-dmg --volname Yapper --volicon "$BUILD/VolumeIcon.icns" \
    --window-size 540 360 --icon-size 112 \
    --icon Yapper.app 140 170 --app-drop-link 400 170 --hide-extension Yapper.app \
    "$dmg" "$stage"
else
  cp "$BUILD/VolumeIcon.icns" "$stage/.VolumeIcon.icns"
  SetFile -a C "$stage" 2>/dev/null || true
  hdiutil create -quiet -volname Yapper -srcfolder "$stage" -ov -format UDZO "$dmg"
fi
if [[ $identity != - ]]; then
  with_timeout 120 codesign --force --sign "$identity" --timestamp "$dmg"
fi

# ---- 5. Optional notarisation ---------------------------------------------------------------------
if [[ $identity != "Developer ID Application:"* ]]; then
  print "Notarisation skipped: needs a Developer ID Application identity."
elif ! with_timeout 30 xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
  print "Notarisation skipped: no working notarytool profile '$NOTARY_PROFILE'. See README > Building a release."
else
  xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$dmg"
fi

print ""
print "Built: $dmg"
print "Size:  $(du -h "$dmg" | cut -f1)"
