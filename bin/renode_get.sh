#!/bin/bash
###############################################################################
# renode_get.sh: installs the Renode emulator for the virtual prototype tests
# (make test-virtual) and prints the path of its executable
#
# SYNTAX: renode_get.sh
#
#   The version is pinned (RENODE_VERSION below), so all developers and the CI
#   run the same emulator. It is installed once into
#     ${MIOS32_RENODE_DIR:-$HOME/.cache/mios32}/renode-<version>
#   and reused afterwards. Progress messages go to stderr, the path of the
#   renode executable to stdout.
#
#   MIOS32_RENODE=<path of a renode executable> skips the download and uses
#   this one (e.g. a Renode installed with a package manager).
#
# Supported hosts: macOS on Apple silicon (arm64), Linux x86_64 and arm64.
# Windows: not yet (see .github/instructions/mios32.todo.instructions.md).
###############################################################################

set -eu

RENODE_VERSION=1.17.1
URL=https://github.com/renode/renode/releases/download/v$RENODE_VERSION

if [[ -n "${MIOS32_RENODE:-}" ]]; then
  [[ -x "$MIOS32_RENODE" ]] || { echo "ERROR: MIOS32_RENODE=$MIOS32_RENODE isn't executable" >&2; exit 1; }
  echo "$MIOS32_RENODE"
  exit 0
fi

DIR="${MIOS32_RENODE_DIR:-$HOME/.cache/mios32}/renode-$RENODE_VERSION"

case "$(uname -s)-$(uname -m)" in
  Darwin-arm64)  PKG=renode-$RENODE_VERSION.osx-arm64-portable.dmg; EXE="$DIR/Renode.app/Contents/MacOS/renode" ;;
  Linux-x86_64)  PKG=renode-$RENODE_VERSION.linux-portable.tar.gz;  EXE="$DIR/renode" ;;
  Linux-aarch64|Linux-arm64)
                 PKG=renode-$RENODE_VERSION.linux-arm64-portable.tar.gz; EXE="$DIR/renode" ;;
  *) echo "ERROR: no Renode package for $(uname -s) $(uname -m) yet" >&2; exit 1 ;;
esac

if [[ -x "$EXE" ]]; then
  echo "$EXE"
  exit 0
fi

echo "Installing Renode $RENODE_VERSION into $DIR ..." >&2
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
curl -fsSL -o "$TMP/$PKG" "$URL/$PKG"
rm -rf "$DIR"
mkdir -p "$DIR"
case "$PKG" in
  *.dmg)
    hdiutil attach -quiet -nobrowse -readonly -mountpoint "$TMP/mnt" "$TMP/$PKG"
    cp -R "$TMP/mnt/Renode.app" "$DIR/" || { hdiutil detach -quiet "$TMP/mnt"; exit 1; }
    hdiutil detach -quiet "$TMP/mnt"
    ;;
  *.tar.gz)
    # the archive has one top folder (renode_<version>_portable)
    tar -xzf "$TMP/$PKG" -C "$DIR" --strip-components=1
    ;;
esac

[[ -x "$EXE" ]] || { echo "ERROR: $EXE not found after the installation" >&2; exit 1; }
echo "Renode $RENODE_VERSION installed." >&2
echo "$EXE"
