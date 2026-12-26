#!/bin/zsh
# Makes the disk image for a first installation: the app, a shortcut to Applications and our background.
# Updates from inside the app use the zip, so a release has both.
# Usage: scripts/make_dmg.sh path/to/Sno.app path/to/output.dmg
# Finder lays out the window, so macOS may ask once whether the terminal may control it.
set -euo pipefail
app=$1 out=$2
root=${0:A:h}/..
work=$(mktemp -d)
name="Install Sno"
trap '[[ -d "/Volumes/$name" ]] && hdiutil detach -quiet "/Volumes/$name" || true; rm -rf "$work"' EXIT
[[ -d "/Volumes/$name" ]] && { echo "Eject the disk '$name' first." >&2; exit 1 }

mkdir -p "$work/content/.background"
ditto "$app" "$work/content/Sno.app"
ln -s /Applications "$work/content/Applications"
cp "$root/assets/dmg-background.tiff" "$work/content/.background/background.tiff"
hdiutil create -quiet -fs HFS+ -volname "$name" -srcfolder "$work/content" -format UDRW "$work/rw.dmg"
hdiutil attach -quiet -noautoopen "$work/rw.dmg"

# The window is 660 x 400 and its title bar.
osascript <<APPLESCRIPT
tell application "Finder"
    tell disk "$name"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set bounds of container window to {200, 120, 860, 548}
        set options to icon view options of container window
        set arrangement of options to not arranged
        set icon size of options to 104
        set text size of options to 13
        set background picture of options to file ".background:background.tiff"
        set position of item "Sno.app" of container window to {180, 205}
        set position of item "Applications" of container window to {480, 205}
        close
        -- Once more, since the first size is not always kept.
        open
        delay 1
        set bounds of container window to {200, 120, 861, 548}
        set bounds of container window to {200, 120, 860, 548}
        delay 1
        close
    end tell
end tell
APPLESCRIPT

sync
hdiutil detach -quiet "/Volumes/$name"
rm -f "$out"
hdiutil convert -quiet "$work/rw.dmg" -format UDZO -o "$out"
