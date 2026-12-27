#!/bin/sh
################################################################################
# Adds MIOS Studio to the application menu of the Linux desktop (for the
# current user, no root permissions needed):
#
#   ./install_desktop.sh              add or update the menu entry
#   ./install_desktop.sh --uninstall  remove it again
#
# MIOS_Studio stays in this folder. If you move the folder, run the script
# again. To pin MIOS Studio to the Ubuntu Dock: start it, right-click on its
# icon in the dock and select "Pin to Dash".
################################################################################

DATA=${XDG_DATA_HOME:-$HOME/.local/share}
DESKTOP=$DATA/applications/mios_studio.desktop
ICON=$DATA/icons/hicolor/128x128/apps/mios_studio.png

case "$1" in
  "") ;;
  --uninstall)
    rm -f "$DESKTOP" "$ICON" || exit 1
    echo "MIOS Studio has been removed from the application menu"
    exit 0 ;;
  *) sed -n '3,/^####/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'; exit 1 ;;
esac

DIR=$(cd "$(dirname "$0")" && pwd) || exit 1
if [ ! -x "$DIR/MIOS_Studio" ] || [ ! -f "$DIR/mios_studio.png" ]; then
  echo "ERROR: MIOS_Studio or mios_studio.png not found in $DIR" >&2
  exit 1
fi

# "=" isn't allowed in the program path of a desktop entry, and GNOME doesn't
# find a program with "%" in its path
case "$DIR" in
  *[%=]*)
    echo "ERROR: the folder name must not contain % or =: $DIR" >&2
    exit 1 ;;
esac

# special characters in Exec: quoted string (" ` $ \ need a backslash), which
# is itself escaped as a string (\ doubled)
EXEC=$(printf '%s' "$DIR/MIOS_Studio" | sed -e 's/[\\"`$]/\\&/g' -e 's/\\/\\\\/g')

mkdir -p "$(dirname "$DESKTOP")" "$(dirname "$ICON")" &&
cp "$DIR/mios_studio.png" "$ICON" &&
cat > "$DESKTOP" <<EOF || exit 1
[Desktop Entry]
Type=Application
Name=MIOS Studio
Comment=Control and manage your MIDIbox
Exec="$EXEC"
Icon=mios_studio
Terminal=false
Categories=AudioVideo;Audio;Midi;
StartupWMClass=MIOS Studio
EOF

# refresh the caches of the desktop (optional, not available everywhere)
touch "$DATA/icons/hicolor"
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q "$DATA/applications"

echo "MIOS Studio has been added to the application menu ($DESKTOP)"
