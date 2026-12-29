#!/usr/bin/env bash
set -eu

checkout=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
shell_dir=${OMARCHY_PATH:-/usr/share/omarchy}/shell

case "${1:-}" in
    "") payload='{}' ;;
    --icons) payload='{"previews":false}' ;;
    *) printf 'Usage: %s [--icons]\n' "$0" >&2; exit 2 ;;
esac

if [[ ! -d "$shell_dir/Commons" || -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    printf 'Run this from a terminal in an Omarchy Hyprland session.\n' >&2
    exit 1
fi

runner=$(mktemp -d)
trap 'rm -rf -- "$runner"' EXIT
ln -s -- "$shell_dir/Commons" "$shell_dir/Ui" "$shell_dir/services" "$runner/"
ln -s -- "$checkout" "$runner/ScrollOverview"
cat > "$runner/shell.qml" <<'EOF'
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "ScrollOverview" as Plugin

ShellRoot {
    id: runner
    property bool launched: false
    readonly property bool ready: Quickshell.screens.some(screen => screen.name === Hyprland.focusedMonitor?.name)

    function launch(): void {
        if (!ready || launched)
            return;
        launched = true;
        overview.open(Quickshell.env("SCROLL_OVERVIEW_PAYLOAD"));
    }

    Component.onCompleted: Qt.callLater(launch)
    onReadyChanged: Qt.callLater(launch)

    Timer {
        interval: 3000
        running: !runner.launched
        onTriggered: {
            console.error("Scroll Overview could not find a focused Hyprland monitor.");
            Qt.exit(1);
        }
    }

    Plugin.Overview {
        id: overview
        shell: QtObject {
            function hide(pluginId): void { Qt.quit(); }
        }
    }
}
EOF

SCROLL_OVERVIEW_PAYLOAD="$payload" qs -p "$runner/shell.qml"
