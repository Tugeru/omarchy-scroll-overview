import QtQuick
import Quickshell.Io

Item {
    id: root

    property var shell
    property bool opened: false

    function open(payload): void {
        if (root.opened)
            return;
        root.opened = true;
        const script = decodeURIComponent(Qt.resolvedUrl("run-overview").toString().replace(/^file:\/\//, ""));
        viewer.command = ["/bin/bash", script, "--payload", payload || "{}"];
        viewer.running = true;
        Qt.callLater(root.checkViewer);
    }

    function close(): void {
        root.opened = false;
        viewer.running = false;
    }

    function checkViewer(): void {
        if (!root.opened || viewer.running)
            return;
        root.opened = false;
        root.shell?.hide("tugeru.scroll-overview");
    }

    // Hyprland can disconnect the screencopy client when a captured window closes.
    Process {
        id: viewer
        onRunningChanged: Qt.callLater(root.checkViewer)
        onExited: function (code, status): void {
            if (root.opened && (code !== 0 || status !== 0))
                console.warn("Scroll Overview exited:", code, status, output.text.trim());
        }
        stderr: StdioCollector { id: output }
    }
}
