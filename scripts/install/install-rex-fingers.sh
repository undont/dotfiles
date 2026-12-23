#!/usr/bin/env bash
set -euo pipefail

# installs the rex-fingers plugin where rex/lua/fingers.lua loads it from.
# macOS only: there is no linux release
# usage: install-rex-fingers.sh [--force]    --force reinstalls the pinned release

SCRIPT_DIR="${BASH_SOURCE%/*}"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/../_lib/common.sh"

# the checksums are in the release's SHA256SUMS; change them with the version
VERSION="v0.8.2"
SHA256_ARM64="66ff4423b625a1d286c158b20bd84f985a2db6986ac382cef208a276691a1504"
SHA256_AMD64="f96cf07c3a72a82b35337c9b888bbce4d51b7871e99e543415036a4b03dcc314"

REX_DIR="$HOME/.config/rex"
DEST="$REX_DIR/plugins/rex-fingers"
FORCE="${1:-}"

if ! is_macos; then
    echo "rex-fingers: no release for $(uname -s), skipping."
    exit 0
fi
case "$(uname -m)" in
    arm64) arch="arm64" sha256="$SHA256_ARM64" ;;
    x86_64) arch="amd64" sha256="$SHA256_AMD64" ;;
    *)
        warn "rex-fingers: unsupported arch $(uname -m), skipping."
        exit 0
        ;;
esac

# creating it here would block the symlink
if [[ ! -d "$REX_DIR" ]]; then
    warn "rex-fingers: $REX_DIR is not linked, skipping."
    exit 0
fi
if [[ -e "$DEST/.git" ]]; then
    echo "rex-fingers: $DEST is a git clone, leaving it alone."
    exit 0
fi
if [[ "$FORCE" != "--force" ]] && [[ "$("$DEST/bin/rex-fingers" version 2>/dev/null || true)" == "$VERSION" ]]; then
    echo "rex-fingers $VERSION already installed."
    exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

asset="rex-fingers-$VERSION-darwin-$arch.tar.gz"
echo "Downloading rex-fingers $VERSION..."
if ! curl -fL --retry 2 -o "$tmp/$asset" "https://github.com/xeind/rex-fingers/releases/download/$VERSION/$asset"; then
    warn "Failed to download rex-fingers (network issue?). Skipping."
    exit 0
fi
if ! echo "$sha256  $tmp/$asset" | shasum -a 256 -c - >/dev/null 2>&1; then
    error "rex-fingers: checksum mismatch for $asset, not installing it."
    exit 1
fi
tar -xzf "$tmp/$asset" -C "$tmp"

mkdir -p "${DEST%/*}"
rm -rf "$DEST"
mv -f "$tmp/rex-fingers" "$DEST"
success "Installed rex-fingers $VERSION. Reload the rex config to use it."
