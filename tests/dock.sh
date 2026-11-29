#!/usr/bin/env bash
# The dock keeps its room only while it can be seen, its app menu keeps it out, and a fresh install pins only apps
# that are installed. Reads the QML and Python as text, no Quickshell needed.
# shellcheck disable=SC2015  # ok/bad are if-then-else after a test and both exit
set -Euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dock="$root/quickshell/rice-desktop/Dock.qml"
apps="$root/quickshell/rice-desktop/DockApps.qml"
page="$root/quickshell/rice-settings/InterfacePage.qml"
n=0
ok() { n=$((n + 1)); printf 'ok %d - %s\n' "$n" "$1"; }
bad() { printf 'not ok %d - %s\n' "$n" "$1"; exit 1; }

# it keeps room only while it stays out: no hover-to-reveal, or held open with its pin (the pin and Pinned on startup
# stay: Settings > Dock, since V4.95)
grep -q 'readonly property bool reserve: on && config.reserve !== false && (!autoHide || pinned)' "$dock" \
  && ok "a dock that hides on hover reserves no room" || bad "the dock still reserves room while it hides"
grep -q 'reveal: on && !Infinite.hideUi && (!autoHide || pinned ||' "$dock" \
  && ok "the pin holds the dock out" || bad "the pin no longer holds the dock out"
grep -q 'onTriggered: if (!dockMouse.containsMouse && !dock.overPanelItems && !apps.overPanel)' "$dock" \
  && ok "the dock stays while the pointer is on its app menu" || bad "the app menu does not keep the dock out"
grep -q 'am.overPanel = hovered' "$apps" && ok "the app menu reports the pointer on its card" || bad "overPanel is not wired"
# the pointer on an icon: the panel's HoverHandler keeps it (dockMouse lost it there, so the dock hid and came back)
grep -q 'dock.overPanelItems = hovered' "$dock" && ok "the icons keep the dock out" || bad "the dock flickers over its icons"
( grep -q 'DesktopEntries.heuristicLookup(id) === null' "$page" && grep -q 'list.concat(gone)' "$page" ) \
  && ok "the pins list knows the apps that are gone" || bad "no gone pins"

# the default pins: only the apps that have a .desktop file. The script is run (not copied): a NameError at import,
# like desktop_id below DEFAULTS, gives an empty list and used to pass this check.
t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
mkdir -p "$t/a/applications" "$t/b/applications" "$t/home"
: >"$t/a/applications/kitty.desktop"; : >"$t/b/applications/steam.desktop"
if ! out="$(HOME="$t/home" XDG_DATA_DIRS="$t/a:$t/b" XDG_DATA_HOME="$t/none" "$root/bin/desktop-set" state 2>&1)"; then
  bad "desktop-set does not run: $out"
fi
out="$(printf '%s' "$out" | python3 -c 'import json, sys; print(" ".join(json.load(sys.stdin)["dock"]["apps"]))')"
[ "$out" = "kitty steam" ] && ok "a default pin needs its .desktop file" || bad "the default pins are: $out"

export HOME="$t/home" XDG_DATA_HOME="$t/none" XDG_DATA_DIRS="$t/a:$t/b"
ds="$root/bin/desktop-set"
"$ds" dock-layout '[["mod:pin","app:steam"],["app:steam","app:kitty"],["mod:search"]]'
"$ds" dock-unpin steam
"$ds" dock-pin steam
"$ds" dock-pin steam
"$ds" icons crop circle
if "$ds" dock-layout '[["mod:apps"]]' 2>/dev/null || "$ds" icons crop square 2>/dev/null; then
  bad "invalid dock layout or crop was accepted"
fi
if "$ds" state | python3 -c '
import json, sys
data = json.load(sys.stdin)
assert data["dock"]["apps"] == ["kitty", "steam"]
assert data["dock"]["pillGroups"] == [["mod:pin", "app:steam"], ["app:kitty"], ["mod:search"]]
assert data["icons"]["crop"] == "circle"
'; then
  ok "pin edits and crop preserve the saved pill layout without duplicate apps"
else
  bad "dock state changed unexpectedly"
fi
"$ds" dock-layout auto
"$ds" state | python3 -c 'import json, sys; assert json.load(sys.stdin)["dock"]["pillGroups"] is None' \
  && ok "reset restores the default dock grouping" || bad "reset did not clear the saved grouping"
