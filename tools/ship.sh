#!/bin/zsh
# One command to publish a release: build, sign, notarize, staple, make the Sparkle feed, tag, push, create the GitHub release.
# The version bump itself (Info.plist, CHANGELOG.md, notes/<version>.md, commit) must already be done; see CLAUDE.md.
#
#   tools/ship.sh           full pipeline
#   tools/ship.sh --reuse   skip the build and notarization when dist/Router.zip is already this version
set -e
cd "$(dirname "$0")/.."
REUSE=0; [[ "$1" == "--reuse" ]] && REUSE=1
die() { echo "ship: $*" >&2; exit 1; }

VERSION=$(plutil -extract CFBundleShortVersionString raw -o - Info.plist)
BUILD=$(plutil -extract CFBundleVersion raw -o - Info.plist)
TAG="v$VERSION"

# --- preflight: fail before spending minutes on notarization ---
[[ "$(git branch --show-current)" == "main" ]] || die "not on main"
[[ -z "$(git status --porcelain)" ]] || die "uncommitted changes: commit the version bump first"
[[ -f notes/$VERSION.md ]] || die "notes/$VERSION.md is missing"
grep -q "^## \[$VERSION\]" CHANGELOG.md || die "CHANGELOG.md has no [$VERSION] section"
git rev-parse "$TAG" >/dev/null 2>&1 && die "tag $TAG already exists: bump the version first"
gh release view "$TAG" >/dev/null 2>&1 && die "GitHub release $TAG already exists"
LAST=$(gh release view --json tagName -q .tagName 2>/dev/null || true)
if [[ -n "$LAST" ]]; then
  LAST_BUILD=$(git show "$LAST:Info.plist" | plutil -extract CFBundleVersion raw -o - -)
  (( BUILD > LAST_BUILD )) || die "CFBundleVersion $BUILD must be higher than $LAST's $LAST_BUILD (Sparkle compares it)"
fi
[[ -f release.local.env ]] || die "release.local.env missing (signing and notary credentials)"

# --- build, sign, notarize, staple ---
if (( REUSE )) && [[ -f dist/Router.zip ]] && \
   [[ "$(unzip -p dist/Router.zip Router.app/Contents/Info.plist | plutil -extract CFBundleShortVersionString raw -o - -)" == "$VERSION" ]]; then
  echo "ship: reusing dist/Router.zip ($VERSION)"
else
  pkill -x Router 2>/dev/null || true
  ./build.sh release
fi

# --- sanity check the artifact ---
ZV=$(unzip -p dist/Router.zip Router.app/Contents/Info.plist | plutil -extract CFBundleShortVersionString raw -o - -)
[[ "$ZV" == "$VERSION" ]] || die "dist/Router.zip is $ZV, expected $VERSION"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
ditto -x -k dist/Router.zip "$T"
xcrun stapler validate "$T/Router.app" >/dev/null || die "notarization ticket not stapled"
spctl -a -t exec "$T/Router.app" 2>&1 | grep -q "accepted" || die "Gatekeeper rejected the app"

# --- Sparkle feed ---
tools/make-appcast.sh
grep -q "<sparkle:shortVersionString>$VERSION<" dist/appcast.xml || die "appcast.xml doesn't list $VERSION"

# --- publish ---
git tag "$TAG"
git push origin main "$TAG"
gh release create "$TAG" dist/Router.zip dist/appcast.xml --title "Router $VERSION" --notes-file notes/$VERSION.md
echo
echo "Shipped Router $VERSION (build $BUILD): $(gh release view "$TAG" --json url -q .url)"
echo "Feed: https://github.com/os7borne/router/releases/latest/download/appcast.xml"
