#!/bin/bash
# Tests the menu entry of the Linux package, see ci/README.md:
#   ci/test_install_desktop.sh <package>.tar.gz
# Needs desktop-file-validate (desktop-file-utils) and gio (libglib2.0-bin).

PACKAGE=$1
[ -f "$PACKAGE" ] || { echo "Usage: $0 <package>.tar.gz"; exit 1; }
TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT
export XDG_DATA_HOME=$TMP/data
ENTRY=$XDG_DATA_HOME/applications/mios_studio.desktop

fail() { echo "[FAILED] $*"; [ -f "$ENTRY" ] && cat "$ENTRY"; exit 1; }

for name in 'MIOS_Studio' 'My $MIDI `x` "q" \b'; do
  dir=$TMP/$name
  # (not tar -C: GNU tar interprets backslashes in the folder name)
  mkdir -p "$dir" && (cd "$dir" && tar -xz) < "$PACKAGE" || fail "$name: can't unpack"
  [ -x "$dir/MIOS_Studio" ] || fail "$name: no MIOS_Studio"
  # dummy: only shows that the desktop finds and starts the right file
  printf '#!/bin/sh\nprintf "%%s" "$0" > "%s"\n' "$TMP/started" > "$dir/MIOS_Studio"
  rm -f "$TMP/started"

  "$dir/install_desktop.sh" || fail "$name: install_desktop.sh"
  desktop-file-validate "$ENTRY" || fail "$name: invalid desktop entry"
  gio launch "$ENTRY" || fail "$name: can't be started"
  for i in 1 2 3 4 5 6 7 8 9 10; do [ -s "$TMP/started" ] && break; sleep 0.5; done
  [ "$(cat "$TMP/started" 2>/dev/null)" = "$dir/MIOS_Studio" ] || fail "$name: wrong or no application started"
  echo "[passed] $name"
done

mv "$dir" "$TMP/100%"
dir=$TMP/100%
"$dir/install_desktop.sh" 2>/dev/null && fail "folder name with % not refused"
echo "[passed] folder name with % is refused"

"$dir/install_desktop.sh" --uninstall || fail "uninstall"
[ -z "$(find "$XDG_DATA_HOME" -name 'mios_studio.*')" ] || fail "uninstall: files left"
echo "[passed] uninstall"
