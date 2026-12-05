#!/usr/bin/env bash
set -euo pipefail

# installs anyzig as `zig` and anyzls as `zls` into ~/.local/bin. both read
# the project's zig version from build.zig.zon and fetch that zig (and a zls
# built for it) on first use
# usage: install-anyzig.sh [--force]    --force reinstalls the pinned release

SCRIPT_DIR="${BASH_SOURCE%/*}"
# shellcheck source=/dev/null
source "$SCRIPT_DIR/../_lib/common.sh"

ANYZIG_RELEASE="v2026_11_12"
# the zig used outside a project (`zig fmt` on a stray file); set on first install only
AD_HOC_ZIG_VERSION="0.17.1"

BIN_DIR="$HOME/.local/bin"
FORCE="${1:-}"

case "$(uname -s)" in
    Darwin) os="macos" ;;
    Linux) os="linux" ;;
    *)
        warn "anyzig: unsupported OS $(uname -s), skipping."
        exit 0
        ;;
esac
case "$(uname -m)" in
    arm64 | aarch64) arch="aarch64" ;;
    x86_64) arch="x86_64" ;;
    *)
        warn "anyzig: unsupported arch $(uname -m), skipping."
        exit 0
        ;;
esac

installed_release() {
    "$BIN_DIR/$1" any version 2>/dev/null || true
}

# usage: install_asset anyzig zig
install_asset() {
    local asset="$1" exe="$2"

    if [[ "$FORCE" != "--force" ]] && [[ "$(installed_release "$exe")" == "$ANYZIG_RELEASE" ]]; then
        echo "any$exe $ANYZIG_RELEASE already installed."
        return 0
    fi

    local tmp
    tmp="$(mktemp -d)"
    # shellcheck disable=SC2064
    trap "rm -rf '$tmp'" RETURN

    local url="https://github.com/marler8997/anyzig/releases/download/$ANYZIG_RELEASE/$asset-$arch-$os.tar.gz"
    echo "Downloading $asset $ANYZIG_RELEASE..."
    if ! curl -fL --retry 2 -o "$tmp/$asset.tar.gz" "$url"; then
        warn "Failed to download $asset (network issue?). Skipping."
        return 1
    fi
    if ! tar -xzf "$tmp/$asset.tar.gz" -C "$tmp" "$exe"; then
        warn "Failed to extract $exe from $asset. Skipping."
        return 1
    fi

    mkdir -p "$BIN_DIR"
    install -m 755 "$tmp/$exe" "$BIN_DIR/$exe"
    success "Installed $asset $ANYZIG_RELEASE as $BIN_DIR/$exe"
}

first_install=0
[[ -z "$(installed_release zig)" ]] && first_install=1

install_asset anyzig zig || exit 0
install_asset anyzls zls || exit 0

if [[ $first_install -eq 1 ]]; then
    "$BIN_DIR/zig" any set-ad-hoc-version "$AD_HOC_ZIG_VERSION" ||
        warn "Could not set the anyzig ad-hoc version; run: zig any set-ad-hoc-version $AD_HOC_ZIG_VERSION"
fi
