#!/usr/bin/env bash
# Builds a signed universal release and publishes it on GitHub.
# Usage: scripts/release.sh            (uses the version in ./VERSION)
# Requires the private signing keychain in ../snipdot-signing (see its README.txt).
# Releases are always signed with the same certificate so macOS keeps the
# screen-recording permission across in-app updates.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(cat VERSION)"
SIGNING_DIR="${SIGNING_DIR:-$(cd .. && pwd)/snipdot-signing}"
KEYCHAIN="$SIGNING_DIR/signing.keychain-db"
[ -f "$KEYCHAIN" ] || { echo "Signing keychain not found at $KEYCHAIN"; exit 1; }
PASSWORD_FILE="$SIGNING_DIR/keychain-password.txt"
if [ -n "${SIGN_KEYCHAIN_PASSWORD:-}" ]; then
  security unlock-keychain -p "$SIGN_KEYCHAIN_PASSWORD" "$KEYCHAIN"
elif [ -f "$PASSWORD_FILE" ]; then
  security unlock-keychain -p "$(cat "$PASSWORD_FILE")" "$KEYCHAIN"
else
  security unlock-keychain "$KEYCHAIN"   # prompts for the password
fi

SIGN_KEYCHAIN="$KEYCHAIN" SIGN_IDENTITY="Snipdot Release Signing" VERSION="$VERSION" ./scripts/build.sh

TAG="v$VERSION"
NOTES_FILE="docs/release-notes/$TAG.md"
NOTES_ARGS=(--generate-notes)
[ -f "$NOTES_FILE" ] && NOTES_ARGS=(--notes-file "$NOTES_FILE")

# Also publish a copy with a stable name so github.com/.../releases/latest/download/Snipdot.dmg always works.
cp "dist/Snipdot-$VERSION.dmg" dist/Snipdot.dmg
gh release create "$TAG" "dist/Snipdot-$VERSION.dmg" "dist/Snipdot-$VERSION.dmg.sha256" dist/Snipdot.dmg \
  --target "$(git rev-parse HEAD)" --title "Snipdot $VERSION" "${NOTES_ARGS[@]}" --latest
echo "✓ Released $TAG"
