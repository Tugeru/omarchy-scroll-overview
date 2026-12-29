pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

ShellRoot {
    id: session

    readonly property bool reusable: Quickshell.env("SCROLL_OVERVIEW_REUSABLE") === "1"
    readonly property bool ready: Quickshell.screens.some(screen => screen.name === Hyprland.focusedMonitor?.name)

    PersistentProperties {
        id: lifecycle
        reloadableId: "overview-session"
        property bool showOverview: true
    }

    function openWhenReady(): void {
        if (!lifecycle.showOverview || !session.ready || overview.opened || overview.pendingFocus)
            return;
        overview.open(Quickshell.env("SCROLL_OVERVIEW_PAYLOAD"));
    }

    Component.onCompleted: Qt.callLater(session.openWhenReady)
    onReadyChanged: Qt.callLater(session.openWhenReady)

    IpcHandler {
        target: "scrollOverview"

        function toggle(): string {
            lifecycle.showOverview = !lifecycle.showOverview;
            if (lifecycle.showOverview)
                session.openWhenReady();
            else
                overview.dismiss();
            return "ok";
        }
    }

    Timer {
        interval: 3000
        running: lifecycle.showOverview && !session.ready && !overview.opened
        onTriggered: {
            console.error("Scroll Overview could not find a focused Hyprland monitor.");
            Qt.exit(1);
        }
    }

    Timer {
        interval: 45000
        running: session.reusable && !lifecycle.showOverview && !overview.opened && !overview.pendingFocus
        onTriggered: Qt.quit()
    }

    Overview {
        id: overview

        onPendingFocusChanged: Qt.callLater(session.openWhenReady)
        shell: QtObject {
            function hide(pluginId): void {
                lifecycle.showOverview = false;
                if (!session.reusable)
                    Qt.quit();
            }
        }
    }
}
