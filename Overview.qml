pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons as Commons
import qs.Ui as Omarchy
import "OverviewModel.js" as Model

Item {
    id: root

    readonly property var menuColors: Commons.Color.menu
    readonly property var fonts: Commons.Style.font

    property var shell
    property bool opened: false
    readonly property string pluginId: "tugeru.scroll-overview"
    property var output: null
    property var originWorkspace: null
    property int monitorId: -1
    property string originWindow: ""
    property var clients: []
    property var rows: []
    property int selectedRow: 0
    property int selectedColumn: 0
    property int selectedWindow: 0
    property bool loading: false
    property bool readFailed: false
    property bool previews: true
    property string pendingFocus: ""
    property bool opacityReady: false
    property var opacityStyle: Model.appearanceForWindowOpacity("")

    Commons.Translations {
        id: strings
        directory: Qt.resolvedUrl("i18n")
    }

    function open(payload): void {
        if (root.opened || root.pendingFocus)
            return;
        const monitor = Hyprland.focusedMonitor;
        if (!monitor)
            return;
        root.output = Quickshell.screens.find(screen => screen.name === monitor.name) ?? null;
        if (!root.output)
            return;
        root.monitorId = monitor.id;
        const active = monitor.activeWorkspace;
        root.originWorkspace = active ? { id: active.id, name: active.name } : null;
        root.originWindow = Model.addressKey(Hyprland.activeToplevel?.address);
        root.previews = true;
        try {
            root.previews = JSON.parse(payload || "{}")?.previews !== false;
        } catch (_) {
            // The optional payload only controls previews.
        }
        root.clients = [];
        root.rows = [];
        root.readFailed = false;
        root.loading = true;
        root.opacityReady = false;
        root.opened = true;
        opacityQuery.running = true;
        windowQuery.running = true;
    }

    function close(): void {
        root.opened = false;
        opacityQuery.running = false;
        windowQuery.running = false;
        refreshAfterClose.stop();
    }

    function dismiss(): void {
        root.close();
        if (root.shell)
            root.shell.hide(root.pluginId);
    }

    function rebuild(workspaceId, address): void {
        root.rows = Model.workspaceRows(root.clients, root.monitorId, root.originWorkspace);
        const row = root.rows.findIndex(candidate => candidate.id === workspaceId);
        root.selectRow(Math.max(0, row), address);
    }

    function selectRow(row, address): void {
        if (!root.rows[row])
            return;
        const selection = Model.selectionFor(root.rows[row], address);
        root.select(row, selection.column, selection.window);
    }

    function select(row: int, column: int, window: int): void {
        root.selectedRow = row;
        root.selectedColumn = column;
        root.selectedWindow = window;
        if (workspaceList.count > row)
            workspaceList.positionViewAtIndex(row, ListView.Contain);
    }

    function currentWindow() {
        return root.rows[root.selectedRow]?.columns[root.selectedColumn]?.windows[root.selectedWindow];
    }

    function moveColumn(delta: int): void {
        const columns = root.rows[root.selectedRow]?.columns;
        const column = root.selectedColumn + delta;
        if (columns?.[column])
            root.select(root.selectedRow, column, Math.min(root.selectedWindow, columns[column].windows.length - 1));
    }

    function moveVertical(delta: int): void {
        const window = root.selectedWindow + delta;
        const column = root.rows[root.selectedRow]?.columns[root.selectedColumn];
        if (column?.windows[window]) {
            root.select(root.selectedRow, root.selectedColumn, window);
            return;
        }
        const row = root.selectedRow + delta;
        if (root.rows[row])
            root.selectRow(row, "");
    }

    function activate(): void {
        if (root.loading || root.readFailed || root.pendingFocus)
            return;
        const row = root.rows[root.selectedRow];
        if (!row)
            return;
        const address = root.currentWindow()?.address;
        if (address) {
            const liveWindow = Hyprland.toplevels.values.find(toplevel => Model.addressKey(toplevel.address) === address);
            if (!liveWindow)
                return;
            root.pendingFocus = 'hl.dsp.focus({ window = "address:0x' + address + '" })';
        } else if (row.id > 0) {
            root.pendingFocus = "hl.dsp.focus({ workspace = " + row.id + " })";
        } else {
            root.dismiss();
            return;
        }

        root.close();
        // Release the exclusive layer focus before asking Hyprland to focus a client.
        focusAfterClose.start();
    }

    Timer {
        id: focusAfterClose
        interval: 60
        onTriggered: {
            Hyprland.dispatch(root.pendingFocus);
            root.pendingFocus = "";
            root.dismiss();
        }
    }

    Connections {
        target: Hyprland
        enabled: root.opened
        function onRawEvent(event): void {
            if (event.name === "configreloaded") {
                opacityQuery.running = true;
                return;
            }
            if (event.name !== "closewindow")
                return;
            const removed = Model.addressKey(event.data);
            if (!root.clients.some(client => Model.addressKey(client.address) === removed))
                return;
            root.clients = root.clients.filter(client => Model.addressKey(client.address) !== removed);
            refreshAfterClose.restart();
        }
    }

    Timer {
        id: refreshAfterClose
        interval: 100
        // Let a burst of closed windows settle before recreating any previews.
        onTriggered: root.rebuild(root.rows[root.selectedRow]?.id, root.currentWindow()?.address)
    }

    Connections {
        target: Quickshell
        function onScreensChanged(): void {
            if (root.opened && !Quickshell.screens.includes(root.output))
                root.dismiss();
        }
    }

    Process {
        id: opacityQuery
        command: ["omarchy", "hyprland", "window", "transparency"]
        stdout: StdioCollector { id: opacityOutput }
        onExited: function (code, status): void {
            if (root.opened)
                root.opacityStyle = Model.appearanceForWindowOpacity(code === 0 && status === 0 ? opacityOutput.text : "");
        }
        // This also fires when the command could not start.
        onRunningChanged: {
            if (!running && root.opened)
                root.opacityReady = true;
        }
    }

    Process {
        id: windowQuery
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector { id: windowOutput }
        onExited: function (code, status): void {
            if (!root.opened)
                return;
            root.loading = false;
            try {
                if (code !== 0 || status !== 0)
                    throw new Error("hyprctl failed");
                const result = JSON.parse(windowOutput.text);
                if (!Array.isArray(result))
                    throw new Error("Unexpected client list");
                root.clients = result;
                root.rebuild(root.originWorkspace?.id, root.originWindow);
            } catch (_) {
                root.readFailed = true;
            }
        }
    }

    Omarchy.OverlayWindow {
        id: panel
        shown: root.opened && root.opacityReady
        screen: root.output
        WlrLayershell.namespace: root.pluginId
        BackgroundEffect.blurRegion: shown && root.opacityStyle.blur ? backdropRegion : null
        onContentRevealedChanged: if (contentRevealed) body.forceActiveFocus()

        Region { id: backdropRegion; item: backdrop }

        ShortcutInhibitor {
            window: panel
            enabled: root.opened
        }

        Rectangle {
            id: backdrop
            anchors.fill: parent
            color: Commons.Util.alpha(root.menuColors.background, root.opacityStyle.backdropAlpha)
            MouseArea {
                anchors.fill: parent
                onClicked: root.dismiss()
            }
        }

        Item {
            id: body
            anchors.fill: parent
            anchors.margins: Commons.Style.space(30)
            focus: true
            scale: panel.contentRevealed ? 1 : 0.96
            Behavior on scale {
                NumberAnimation { duration: Commons.Style.duration(150); easing.type: Easing.OutCubic }
            }

            Keys.onPressed: function (event): void {
                const modifiers = event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier);
                const superOnly = modifiers === Qt.MetaModifier;
                const key = event.key;
                if (key === Qt.Key_Escape) root.dismiss();
                else if (superOnly && key === Qt.Key_A) root.moveColumn(-1);
                else if (superOnly && key === Qt.Key_D) root.moveColumn(1);
                else if (superOnly && key >= Qt.Key_0 && key <= Qt.Key_9) {
                    const id = Model.workspaceForDigit(key - Qt.Key_0);
                    const index = root.rows.findIndex(row => row.id === id);
                    if (index >= 0) root.selectRow(index, "");
                } else if (modifiers === 0 && key === Qt.Key_Left) root.moveColumn(-1);
                else if (modifiers === 0 && key === Qt.Key_Right) root.moveColumn(1);
                else if (modifiers === 0 && key === Qt.Key_Up) root.moveVertical(-1);
                else if (modifiers === 0 && key === Qt.Key_Down) root.moveVertical(1);
                else if (modifiers === 0 && (key === Qt.Key_Return || key === Qt.Key_Enter)) root.activate();
                else return;
                event.accepted = true;
            }

            Text {
                id: heading
                text: strings.t("title")
                textFormat: Text.PlainText
                color: root.menuColors.text
                font.family: root.fonts.menuFamily
                font.pixelSize: root.fonts.title
                font.bold: true
            }

            ListView {
                id: workspaceList
                anchors { top: heading.bottom; bottom: controls.top; left: parent.left; right: parent.right }
                anchors.topMargin: Commons.Style.space(16)
                anchors.bottomMargin: Commons.Style.space(16)
                clip: true
                spacing: Commons.Style.space(12)
                cacheBuffer: 0
                boundsBehavior: Flickable.StopAtBounds
                model: root.rows

                delegate: WorkspaceRow {
                    id: workspaceRow
                    required property int index
                    required property var modelData

                    width: workspaceList.width
                    row: modelData
                    activeWorkspace: modelData.id === root.originWorkspace?.id
                    selectedColumn: root.selectedRow === index ? root.selectedColumn : -1
                    selectedWindow: root.selectedWindow
                    backgroundAlpha: root.opacityStyle.workspaceAlpha
                    previewEnabled: root.opened && root.previews
                        && y + height > workspaceList.contentY && y < workspaceList.contentY + workspaceList.height
                    workspaceLabel: strings.t("workspace").arg(modelData.id > 0
                        ? Commons.I18n.formatNumber(modelData.id) : modelData.name)
                    emptyLabel: strings.t("empty")
                    untitledLabel: strings.t("untitled")
                    onChosen: function (column, window): void {
                        root.select(workspaceRow.index, column, window);
                        root.activate();
                    }
                }
            }

            Text {
                anchors.centerIn: workspaceList
                visible: workspaceList.count === 0
                text: strings.t(root.loading ? "loading" : root.readFailed ? "unavailable" : "noWorkspaces")
                textFormat: Text.PlainText
                color: root.menuColors.text
                font.family: root.fonts.menuFamily
                font.pixelSize: root.fonts.body
            }

            Text {
                id: controls
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                text: strings.t("controls")
                textFormat: Text.PlainText
                color: root.menuColors.text
                font.family: root.fonts.menuFamily
                font.pixelSize: root.fonts.caption
                wrapMode: Text.Wrap
            }
        }
    }
}
