pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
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
    property var allWorkspaces: []
    property var workspaceLayouts: ({})
    property var workspaceLastWindows: ({})
    property var monitorBlocks: ({})
    property bool horizontalScrolling: true
    property var rows: []
    property int selectedRow: 0
    property int selectedColumn: 0
    property int selectedWindow: 0
    property bool loading: false
    property bool readFailed: false
    property bool previews: true
    property string pendingFocus: ""
    property var opacityStyle: Model.appearanceForWindowOpacity("")
    property bool opacityReady: false
    property bool opacityQueried: false
    property bool clientsLoaded: false
    property bool workspacesLoaded: false
    property int queryGeneration: 0
    property var pendingRebuildTarget: null
    property bool inFlightMove: false
    property int moveGeneration: 0
    property int overlayKeyboardFocus: WlrKeyboardFocus.Exclusive
    property var pendingMoveLaunch: null
    property var pendingDrag: null
    property bool dragActive: false
    property real dragPointerX: 0
    property real dragPointerY: 0
    property real dragPressX: 0
    property real dragPressY: 0
    property real dragGrabX: 0
    property real dragGrabY: 0
    property var activeDropPlan: null
    property int dropRowIndex: -1
    property int dropWorkspaceId: 0
    property int dropColumnSlot: -1
    property int dropStackColumn: -1
    property int dropStackSlot: -1
    property bool deferredCloseRefresh: false

    readonly property var toplevelsByAddress: {
        const index = new Map();
        if (root.opened && root.previews) {
            for (const toplevel of Hyprland.toplevels.values)
                index.set(Model.addressKey(toplevel.address), toplevel);
        }
        return index;
    }

    readonly property var workspaceDropTargets: root.dragActive
        ? Model.workspaceDropTargets(root.rows, root.monitorId, root.output?.name || "", root.originWorkspace,
            root.allWorkspaces, root.clients, root.monitorBlocks)
        : null

    Commons.Translations {
        id: strings
        directory: Qt.resolvedUrl("i18n")
    }

    FileView {
        id: monitorBlocksFile
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitors/workspaces"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.monitorBlocks = Model.parseMonitorBlocks(text())
        onLoadFailed: root.monitorBlocks = ({})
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
        root.cancelDrag();
        root.horizontalScrolling = true;
        root.readFailed = false;
        root.loading = true;
        root.inFlightMove = false;
        root.moveGeneration++;
        root.overlayKeyboardFocus = WlrKeyboardFocus.Exclusive;
        root.pendingMoveLaunch = null;
        root.deferredCloseRefresh = false;
        // A reusable viewer keeps the style from its last query, so it can show at once.
        // A fresh process waits for the query instead of flashing the default style.
        root.opacityReady = root.opacityQueried;
        root.opened = true;
        monitorBlocksFile.reload();
        opacityQuery.running = true;
        scrollingDirectionQuery.running = true;
        root.refreshState(root.originWorkspace?.id, root.originWindow);
    }

    function close(): void {
        root.opened = false;
        root.cancelDrag();
        opacityQuery.running = false;
        scrollingDirectionQuery.running = false;
        windowQuery.running = false;
        workspaceQuery.running = false;
        root.queryGeneration++;
        refreshAfterClose.stop();
        moveAfterFocusRelease.stop();
        root.inFlightMove = false;
        root.moveGeneration++;
        root.overlayKeyboardFocus = WlrKeyboardFocus.Exclusive;
        root.pendingMoveLaunch = null;
        root.deferredCloseRefresh = false;
        root.rows = [];
        root.clients = [];
        root.allWorkspaces = [];
        root.workspaceLayouts = ({});
        root.workspaceLastWindows = ({});
        root.pendingRebuildTarget = null;
    }

    function dismiss(): void {
        root.close();
        if (root.shell)
            root.shell.hide(root.pluginId);
    }

    function refreshState(workspaceId, address): void {
        root.queryGeneration++;
        root.pendingRebuildTarget = { workspaceId, address };
        root.clientsLoaded = false;
        root.workspacesLoaded = false;
        windowQuery.running = false;
        workspaceQuery.running = false;
        windowQuery.running = true;
        workspaceQuery.running = true;
    }

    function finishRefreshIfReady(): void {
        if (!root.opened || !root.clientsLoaded || !root.workspacesLoaded)
            return;
        root.loading = false;
        root.inFlightMove = false;
        root.deferredCloseRefresh = false;
        const target = root.pendingRebuildTarget || { workspaceId: root.originWorkspace?.id, address: root.originWindow };
        root.pendingRebuildTarget = null;
        if (root.readFailed)
            root.rows = [];
        else
            root.rebuild(target.workspaceId, target.address);
    }

    function rebuild(workspaceId, address): void {
        root.rows = Model.workspaceRows(root.clients, root.monitorId, root.originWorkspace, root.workspaceLayouts);
        const row = root.rows.findIndex(candidate => candidate.id === workspaceId);
        root.selectRow(Math.max(0, row), address);
        Qt.callLater(root.revealSelectedWorkspace);
    }

    function clearDropState(): void {
        root.activeDropPlan = null;
        root.dropRowIndex = -1;
        root.dropWorkspaceId = 0;
        root.dropColumnSlot = -1;
        root.dropStackColumn = -1;
        root.dropStackSlot = -1;
    }

    function cancelDrag(): void {
        root.pendingDrag = null;
        root.dragActive = false;
        root.clearDropState();
        if (root.deferredCloseRefresh && root.opened && !root.inFlightMove) {
            root.deferredCloseRefresh = false;
            refreshAfterClose.restart();
        }
    }

    function containsPointer(item, bodyX: real, bodyY: real): bool {
        return !!item && item.visible && item.contains(body.mapToItem(item, bodyX, bodyY));
    }

    function listItemAt(bodyX: real, bodyY: real): var {
        const contentPt = body.mapToItem(workspaceList.contentItem, bodyX, bodyY);
        return workspaceList.itemAt(contentPt.x, contentPt.y);
    }

    function rowItemAt(bodyX: real, bodyY: real): var {
        if (!root.containsPointer(workspaceList, bodyX, bodyY))
            return null;
        const rowItem = root.listItemAt(bodyX, bodyY)?.rowItem;
        return root.containsPointer(rowItem, bodyX, bodyY) ? rowItem : null;
    }

    function hitTestAt(bodyX: real, bodyY: real): var {
        const rowItem = root.rowItemAt(bodyX, bodyY);
        if (!rowItem)
            return null;
        const rowPt = body.mapToItem(rowItem, bodyX, bodyY);
        return rowItem.hitTest(rowPt.x, rowPt.y);
    }

    function ghostWidthFor(hit): real {
        return hit ? Math.min(Commons.Style.space(280), Math.max(Commons.Style.space(120), hit.width)) : 0;
    }

    function ghostHeightFor(hit): real {
        return hit ? Math.min(Commons.Style.space(180), Math.max(Commons.Style.space(76), hit.height)) : 0;
    }

    function updateDropTarget(): void {
        const x = root.dragPointerX;
        const y = root.dragPointerY;
        if (!root.dragActive || !root.pendingDrag || !root.containsPointer(workspaceList, x, y)) {
            root.clearDropState();
            return;
        }

        const entry = root.listItemAt(x, y);
        const footerBox = workspaceList.footerItem?.dropBox;
        const workspaceId = root.containsPointer(footerBox, x, y)
            ? footerBox.workspaceId
            : (entry?.dropWorkspaceAt(x, y) ?? 0);
        const rowItem = entry?.rowItem;
        let target = null;
        if (workspaceId > 0) {
            target = { workspaceId, kind: "newWorkspace" };
        } else if (root.containsPointer(rowItem, x, y)) {
            const rowPt = body.mapToItem(rowItem, x, y);
            target = rowItem.dropTargetAt(rowPt.x, rowPt.y, root.pendingDrag);
        }
        const plan = Model.planDrop(root.rows, root.pendingDrag, target);
        if (!plan) {
            root.clearDropState();
            return;
        }

        root.activeDropPlan = plan;
        root.dropWorkspaceId = workspaceId;
        root.dropRowIndex = workspaceId > 0 ? -1 : entry.index;
        root.dropColumnSlot = target.kind === "columnGap" ? target.slot : -1;
        root.dropStackColumn = target.kind === "stackGap" ? target.columnIndex : -1;
        root.dropStackSlot = target.kind === "stackGap" ? target.slot : -1;
    }

    function launchMove(spec): void {
        if (!spec || !root.opened || !root.inFlightMove || spec.generation !== root.moveGeneration)
            return;
        const proc = moveProcessComponent.createObject(root, spec);
        if (!proc) {
            root.overlayKeyboardFocus = WlrKeyboardFocus.Exclusive;
            root.inFlightMove = false;
            root.pendingMoveLaunch = null;
            root.refreshState(spec.fallbackWorkspaceId, spec.fallbackAddress);
        }
    }

    function executePlan(plan, sourceWorkspaceId): void {
        const lua = plan ? Model.buildMoveLua(plan) : null;
        if (!plan || !lua)
            return;
        const targetWorkspaceId = plan.type === "moveWorkspace" ? plan.toWorkspaceId : plan.workspaceId;
        const needsFocus = plan.type !== "moveWorkspace" || (Number.isInteger(plan.targetTiledSlot) && plan.targetTiledSlot >= 0);
        root.inFlightMove = true;
        root.moveGeneration++;
        const spec = {
            command: ["hyprctl", "eval", lua],
            generation: root.moveGeneration,
            targetWorkspaceId,
            targetAddress: plan.address,
            fallbackWorkspaceId: sourceWorkspaceId,
            fallbackAddress: plan.address
        };
        if (needsFocus) {
            // Hyprland ignores hl.dsp.focus while an overlay holds exclusive keyboard focus.
            root.pendingMoveLaunch = spec;
            root.overlayKeyboardFocus = WlrKeyboardFocus.None;
            moveAfterFocusRelease.restart();
            return;
        }
        root.launchMove(spec);
    }

    function commitDrop(): void {
        const plan = root.activeDropPlan;
        const sourceWorkspaceId = root.pendingDrag ? root.pendingDrag.workspaceId : root.originWorkspace?.id;
        root.cancelDrag();
        root.executePlan(plan, sourceWorkspaceId);
    }

    function moveSelectedHorizontal(delta: int): void {
        if (root.loading || root.readFailed || root.inFlightMove || root.dragActive || !root.horizontalScrolling)
            return;
        const sourceWorkspaceId = root.rows[root.selectedRow]?.id;
        const plan = Model.planKeyboardMoveHorizontal(
            root.rows, root.selectedRow, root.selectedColumn, root.selectedWindow, delta
        );
        root.executePlan(plan, sourceWorkspaceId);
    }

    function transferSelectedToWorkspace(digit: int): void {
        if (root.loading || root.readFailed || root.inFlightMove || root.dragActive)
            return;
        const targetId = Model.workspaceIdForDigit(
            digit, root.output?.name || "", root.originWorkspace, root.monitorBlocks
        );
        const sourceWorkspaceId = root.rows[root.selectedRow]?.id;
        const plan = Model.planKeyboardMoveToWorkspace(
            root.rows, root.allWorkspaces, root.monitorId,
            root.selectedRow, root.selectedColumn, root.selectedWindow, targetId
        );
        root.executePlan(plan, sourceWorkspaceId);
    }

    function selectRow(row, address): void {
        if (!root.rows[row])
            return;
        const selection = Model.selectionFor(root.rows[row], address || root.workspaceLastWindows[root.rows[row].id]);
        root.select(row, selection.column, selection.window);
    }

    function select(row: int, column: int, window: int): void {
        const changedWorkspace = row !== root.selectedRow;
        root.selectedRow = row;
        root.selectedColumn = column;
        root.selectedWindow = window;
        if (changedWorkspace)
            root.revealSelectedWorkspace();
    }

    function revealSelectedWorkspace(): void {
        if (root.opened && workspaceList.count > root.selectedRow && workspaceList.height > 0) {
            workspaceList.cancelFlick();
            workspaceList.forceLayout();
            workspaceList.positionViewAtIndex(root.selectedRow, ListView.Center);
        }
    }

    function panWorkspaces(delta: real): bool {
        const minY = workspaceList.originY;
        const maxY = minY + Math.max(0, workspaceList.contentHeight - workspaceList.height);
        const nextY = Math.max(minY, Math.min(maxY, workspaceList.contentY + delta));
        if (Math.abs(nextY - workspaceList.contentY) < 0.5)
            return false;
        workspaceList.cancelFlick();
        workspaceList.contentY = nextY;
        return true;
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
        if (root.loading || root.readFailed || root.pendingFocus || root.inFlightMove || root.dragActive)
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
                scrollingDirectionQuery.running = true;
                return;
            }
            if (event.name !== "closewindow")
                return;
            const removed = Model.addressKey(event.data);
            if (!root.clients.some(client => Model.addressKey(client.address) === removed))
                return;
            root.clients = root.clients.filter(client => Model.addressKey(client.address) !== removed);
            if (root.pendingDrag?.address === removed) {
                root.cancelDrag();
            }
            if (root.dragActive || root.pendingDrag || root.inFlightMove) {
                root.deferredCloseRefresh = true;
                return;
            }
            refreshAfterClose.restart();
        }
    }

    Timer {
        id: refreshAfterClose
        interval: 100
        // Let a burst of closed windows settle before recreating any previews.
        onTriggered: {
            if (root.dragActive || root.pendingDrag || root.inFlightMove) {
                root.deferredCloseRefresh = true;
                return;
            }
            root.rebuild(root.rows[root.selectedRow]?.id, root.currentWindow()?.address);
        }
    }

    Timer {
        id: moveAfterFocusRelease
        interval: 50
        onTriggered: {
            const spec = root.pendingMoveLaunch;
            root.pendingMoveLaunch = null;
            root.launchMove(spec);
        }
    }

    Timer {
        id: autoScrollTimer
        interval: 16
        repeat: true
        running: root.dragActive
        onTriggered: {
            if (!root.dragActive)
                return;
            let scrolled = false;
            const listPt = body.mapToItem(workspaceList, root.dragPointerX, root.dragPointerY);
            const zone = Commons.Style.space(48);
            const maxStep = Commons.Style.space(14);
            if (listPt.x >= 0 && listPt.x <= workspaceList.width) {
                let deltaY = 0;
                if (listPt.y < zone)
                    deltaY = -Math.max(2, maxStep * (1 - Math.max(0, listPt.y) / zone));
                else if (listPt.y > workspaceList.height - zone)
                    deltaY = Math.max(2, maxStep * (1 - Math.max(0, workspaceList.height - listPt.y) / zone));
                if (deltaY !== 0)
                    scrolled = root.panWorkspaces(deltaY);
            }

            const rowItem = root.rowItemAt(root.dragPointerX, root.dragPointerY);
            if (rowItem) {
                const rowPt = body.mapToItem(rowItem, root.dragPointerX, root.dragPointerY);
                const deltaX = rowItem.stripScrollDelta(rowPt.x);
                if (deltaX !== 0 && rowItem.panBy(deltaX))
                    scrolled = true;
            }

            if (scrolled)
                root.updateDropTarget();
        }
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
        command: ["omarchy-hyprland-window-transparency"]
        stdout: StdioCollector { id: opacityOutput }
        onExited: function (code, status): void {
            if (root.opened) {
                root.opacityStyle = Model.appearanceForWindowOpacity(code === 0 && status === 0 ? opacityOutput.text : "");
                root.opacityQueried = true;
                root.opacityReady = true;
            }
        }
    }

    // If the transparency command never starts or exits, show the overview with
    // the default style rather than leaving it hidden.
    Timer {
        id: opacityReadyTimer
        interval: 2000
        running: root.opened && !root.opacityReady
        onTriggered: root.opacityReady = true
    }

    Process {
        id: scrollingDirectionQuery
        command: ["hyprctl", "repl", 'return tostring(hl.get_config("scrolling.direction"))']
        stdout: StdioCollector { id: scrollingDirectionOutput }
        onExited: function (code, status): void {
            if (!root.opened || code !== 0 || status !== 0)
                return;
            const dir = scrollingDirectionOutput.text.trim();
            root.horizontalScrolling = dir !== "up" && dir !== "down";
        }
    }

    Process {
        id: windowQuery
        property int generation: 0
        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector { id: windowOutput }
        onStarted: generation = root.queryGeneration
        onExited: function (code, status): void {
            if (!root.opened || generation !== root.queryGeneration)
                return;
            try {
                if (code !== 0 || status !== 0)
                    throw new Error("hyprctl failed");
                const result = JSON.parse(windowOutput.text);
                if (!Array.isArray(result))
                    throw new Error("Unexpected client list");
                root.clients = result;
                root.readFailed = false;
            } catch (_) {
                root.readFailed = true;
            }
            root.clientsLoaded = true;
            root.finishRefreshIfReady();
        }
    }

    Process {
        id: workspaceQuery
        property int generation: 0
        command: ["hyprctl", "-j", "workspaces"]
        stdout: StdioCollector { id: workspaceOutput }
        onStarted: generation = root.queryGeneration
        onExited: function (code, status): void {
            if (!root.opened || generation !== root.queryGeneration)
                return;
            const layouts = {};
            const lastWindows = {};
            let list = [];
            try {
                if (code !== 0 || status !== 0)
                    throw new Error("hyprctl workspaces failed");
                const result = JSON.parse(workspaceOutput.text);
                if (!Array.isArray(result))
                    throw new Error("Unexpected workspace list");
                list = result;
                for (const ws of result) {
                    if (Number.isInteger(ws?.id)) {
                        if (typeof ws.tiledLayout === "string")
                            layouts[ws.id] = ws.tiledLayout;
                        lastWindows[ws.id] = Model.addressKey(ws.lastwindow);
                    }
                }
            } catch (_) {
                // Keep empty layouts map so jumping still works while scrolling reorders fail closed.
            }
            root.allWorkspaces = list;
            root.workspaceLayouts = layouts;
            root.workspaceLastWindows = lastWindows;
            root.workspacesLoaded = true;
            root.finishRefreshIfReady();
        }
    }

    Component {
        id: moveProcessComponent

        Process {
            id: oneShotMove
            property int generation: 0
            property var targetWorkspaceId: null
            property string targetAddress: ""
            property var fallbackWorkspaceId: null
            property string fallbackAddress: ""
            stdout: StdioCollector { id: moveOutput }
            stderr: StdioCollector { id: moveError }
            Component.onCompleted: running = true
            onExited: function (code, status): void {
                const output = moveOutput.text.trim();
                const succeeded = code === 0 && status === 0 && output === "ok";
                if (!succeeded)
                    console.warn("Scroll Overview move failed:", code, output, moveError.text.trim());
                if (root.opened && root.inFlightMove && oneShotMove.generation === root.moveGeneration) {
                    root.overlayKeyboardFocus = WlrKeyboardFocus.Exclusive;
                    body.forceActiveFocus();
                    if (succeeded)
                        root.refreshState(oneShotMove.targetWorkspaceId, oneShotMove.targetAddress);
                    else
                        root.refreshState(oneShotMove.fallbackWorkspaceId, oneShotMove.fallbackAddress);
                }
                oneShotMove.destroy();
            }
        }
    }

    component WorkspaceDropBox: Rectangle {
        id: dropBox

        required property int workspaceId
        readonly property bool highlighted: root.dropWorkspaceId === workspaceId

        height: Commons.Style.space(88)
        radius: Commons.Style.cornerRadius
        color: highlighted ? Commons.Util.alpha(Commons.Color.accent, 0.14)
            : Commons.Util.alpha(root.menuColors.background, root.opacityStyle.workspaceAlpha)
        border.color: highlighted ? Commons.Color.accent : root.menuColors.border
        border.width: highlighted ? 2 : 1

        Text {
            anchors.centerIn: parent
            text: strings.t("newWorkspace").arg(Commons.I18n.formatNumber(dropBox.workspaceId))
            textFormat: Text.PlainText
            color: dropBox.highlighted ? Commons.Color.accent : root.menuColors.text
            font.family: root.fonts.menuFamily
            font.pixelSize: root.fonts.body
            font.bold: dropBox.highlighted
        }
    }

    Omarchy.OverlayWindow {
        id: panel
        shown: root.opened && root.opacityReady
        shownKeyboardFocus: root.overlayKeyboardFocus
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
            anchors.margins: Commons.Style.space(16)
            focus: true
            scale: panel.contentRevealed ? 1 : 0.96
            Behavior on scale {
                NumberAnimation { duration: Commons.Style.duration(150); easing.type: Easing.OutCubic }
            }

            Keys.onPressed: function (event): void {
                const modifiers = event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier);
                const superOnly = modifiers === Qt.MetaModifier;
                const superShift = modifiers === (Qt.MetaModifier | Qt.ShiftModifier);
                const key = event.key;
                if (key === Qt.Key_Escape) {
                    if (root.dragActive)
                        root.cancelDrag();
                    else
                        root.dismiss();
                    event.accepted = true;
                    return;
                }
                if (root.dragActive || root.inFlightMove) {
                    event.accepted = true;
                    return;
                }
                if (superOnly && key === Qt.Key_A) root.moveColumn(-1);
                else if (superOnly && key === Qt.Key_D) root.moveColumn(1);
                else if (superShift && key === Qt.Key_A) {
                    if (!event.isAutoRepeat) root.moveSelectedHorizontal(-1);
                } else if (superShift && key === Qt.Key_D) {
                    if (!event.isAutoRepeat) root.moveSelectedHorizontal(1);
                } else if (superShift) {
                    const digit = Model.digitForKeyEvent(key, event.nativeScanCode);
                    if (digit < 0) return;
                    if (!event.isAutoRepeat) root.transferSelectedToWorkspace(digit);
                } else if (superOnly && key >= Qt.Key_0 && key <= Qt.Key_9) {
                    const id = Model.workspaceIdForDigit(
                        key - Qt.Key_0, root.output?.name || "", root.originWorkspace, root.monitorBlocks
                    );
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

            ListView {
                id: workspaceList
                readonly property real previewHeight: Math.max(1, height * 0.44)
                readonly property real previewScale: previewHeight / Math.max(1, root.output?.height ?? height)
                readonly property real endPadding: Math.max(0, (height - previewHeight) / 2
                    - Commons.Style.space(8) - root.fonts.body / 2)

                anchors { top: parent.top; bottom: controls.top; left: parent.left; right: parent.right }
                anchors.bottomMargin: Commons.Style.space(8)
                clip: true
                spacing: Commons.Style.space(24)
                cacheBuffer: 0
                boundsBehavior: Flickable.StopAtBounds
                onHeightChanged: Qt.callLater(root.revealSelectedWorkspace)
                model: root.rows

                Controls.ScrollBar.vertical: Controls.ScrollBar {
                    id: workspaceScrollBar
                    // Stay above dragInput (z: 5) so the thumb can be dragged
                    // even where a window tile reaches the right edge.
                    z: 10
                    policy: Controls.ScrollBar.AsNeeded
                }

                header: Item {
                    width: workspaceList.width
                    height: workspaceList.count > 0 ? workspaceList.endPadding : 0
                }

                footer: Item {
                    property alias dropBox: footerBox

                    width: workspaceList.width
                    height: (workspaceList.count > 0 ? workspaceList.endPadding : 0)
                        + (footerBox.visible ? footerBox.y + footerBox.height : 0)

                    WorkspaceDropBox {
                        id: footerBox
                        width: workspaceList.width
                        y: workspaceList.spacing
                        workspaceId: root.workspaceDropTargets?.footerId ?? 0
                        visible: workspaceId > 0
                    }
                }

                delegate: Column {
                    id: entry
                    required property int index
                    required property var modelData
                    property alias rowItem: workspaceRow

                    width: workspaceList.width
                    spacing: workspaceList.spacing

                    function dropWorkspaceAt(x: real, y: real): int {
                        for (let i = 0; i < dropBoxes.count; i++) {
                            const box = dropBoxes.itemAt(i);
                            if (root.containsPointer(box, x, y))
                                return box.workspaceId;
                        }
                        return 0;
                    }

                    WorkspaceRow {
                        id: workspaceRow
                        readonly property real contentTop: entry.y + y

                        width: entry.width
                        row: entry.modelData
                        activeWorkspace: row.id === root.originWorkspace?.id
                        selectedColumn: root.selectedRow === entry.index ? root.selectedColumn : -1
                        selectedWindow: root.selectedWindow
                        previewHeight: workspaceList.previewHeight
                        previewScale: workspaceList.previewScale
                        previewEnabled: root.opened && root.previews && panel.contentRevealed
                        viewTop: workspaceList.contentY - contentTop
                        viewBottom: viewTop + workspaceList.height
                        toplevelsByAddress: root.toplevelsByAddress
                        lastWindow: root.workspaceLastWindows[row.id] || ""
                        workspaceLabel: strings.t("workspace").arg(row.id > 0 ? Commons.I18n.formatNumber(row.id) : row.name)
                        emptyLabel: strings.t("empty")
                        dropHereLabel: strings.t("dropHere")
                        untitledLabel: strings.t("untitled")
                        dragActive: root.dragActive
                        dragSourceAddress: root.dragActive && root.pendingDrag ? root.pendingDrag.address : ""
                        horizontalScrolling: root.horizontalScrolling
                        dropHighlight: root.dragActive && root.dropRowIndex === entry.index
                        dropColumnSlot: dropHighlight ? root.dropColumnSlot : -1
                        dropStackColumn: dropHighlight ? root.dropStackColumn : -1
                        dropStackSlot: dropHighlight ? root.dropStackSlot : -1
                    }

                    Repeater {
                        id: dropBoxes
                        model: root.workspaceDropTargets?.afterRow[entry.modelData.id] ?? []

                        delegate: WorkspaceDropBox {
                            required property int modelData
                            width: entry.width
                            workspaceId: modelData
                        }
                    }
                }
            }

            MouseArea {
                id: dragInput
                anchors.fill: workspaceList
                z: 5
                acceptedButtons: Qt.LeftButton
                preventStealing: true

                onWheel: function (wheel): void {
                    const hasSteps = wheel.angleDelta.x !== 0 || wheel.angleDelta.y !== 0;
                    const wheelStep = Commons.Style.space(144) / 120;
                    const useSteps = hasSteps && (wheel.phase === Qt.NoScrollPhase
                        || (wheel.pixelDelta.x === 0 && wheel.pixelDelta.y === 0));
                    const dx = useSteps ? wheel.angleDelta.x * wheelStep : wheel.pixelDelta.x;
                    const dy = useSteps ? wheel.angleDelta.y * wheelStep : wheel.pixelDelta.y;
                    const horizontal = (wheel.modifiers & Qt.ShiftModifier) || Math.abs(dx) > Math.abs(dy);
                    if (horizontal) {
                        const point = dragInput.mapToItem(body, wheel.x, wheel.y);
                        root.rowItemAt(point.x, point.y)?.panBy(-(dx || dy));
                    } else {
                        root.panWorkspaces(-dy);
                    }
                    if (root.dragActive)
                        root.updateDropTarget();
                    wheel.accepted = true;
                }

                onPressed: function (mouse): void {
                    if (!root.opened || root.loading || root.readFailed || root.inFlightMove) {
                        mouse.accepted = false;
                        return;
                    }
                    // The scrollbar sits above this area, but never start a tile
                    // drag from its track if it still reaches this handler.
                    if (workspaceScrollBar.width > 0 && workspaceScrollBar.size < 1
                        && mouse.x >= workspaceList.width - workspaceScrollBar.width) {
                        mouse.accepted = false;
                        return;
                    }
                    const bodyPt = dragInput.mapToItem(body, mouse.x, mouse.y);
                    const hit = root.hitTestAt(bodyPt.x, bodyPt.y);
                    if (!hit) {
                        mouse.accepted = false;
                        return;
                    }
                    root.pendingDrag = hit;
                    root.dragPressX = bodyPt.x;
                    root.dragPressY = bodyPt.y;
                    root.dragPointerX = bodyPt.x;
                    root.dragPointerY = bodyPt.y;
                    root.dragActive = false;
                    root.clearDropState();
                    if (hit.kind === "tile") {
                        root.dragGrabX = root.ghostWidthFor(hit) / 2;
                        root.dragGrabY = root.ghostHeightFor(hit) / 2;
                    }
                    mouse.accepted = true;
                }

                onPositionChanged: function (mouse): void {
                    if (!root.pendingDrag || root.pendingDrag.kind !== "tile")
                        return;
                    const bodyPt = dragInput.mapToItem(body, mouse.x, mouse.y);
                    root.dragPointerX = bodyPt.x;
                    root.dragPointerY = bodyPt.y;
                    if (!root.dragActive) {
                        if (Math.hypot(bodyPt.x - root.dragPressX, bodyPt.y - root.dragPressY) < Commons.Style.space(6))
                            return;
                        root.dragActive = true;
                    }
                    root.updateDropTarget();
                }

                onReleased: function (mouse): void {
                    const hit = root.pendingDrag;
                    if (!hit)
                        return;
                    if (!root.dragActive) {
                        root.cancelDrag();
                        const rowIndex = root.rows.findIndex(row => row.id === hit.workspaceId);
                        if (rowIndex >= 0) {
                            root.select(rowIndex, hit.columnIndex || 0, hit.windowIndex || 0);
                            root.activate();
                        }
                        return;
                    }
                    const bodyPt = dragInput.mapToItem(body, mouse.x, mouse.y);
                    root.dragPointerX = bodyPt.x;
                    root.dragPointerY = bodyPt.y;
                    root.updateDropTarget();
                    root.commitDrop();
                }

                onCanceled: root.cancelDrag()
            }

            Rectangle {
                id: dragGhost
                z: 20
                visible: root.dragActive && !!root.pendingDrag && root.pendingDrag.kind === "tile"
                width: visible ? root.ghostWidthFor(root.pendingDrag) : 0
                height: visible ? root.ghostHeightFor(root.pendingDrag) : 0
                x: Math.max(0, Math.min(body.width - width, root.dragPointerX - root.dragGrabX))
                y: Math.max(workspaceList.y, Math.min(workspaceList.y + workspaceList.height - height, root.dragPointerY - root.dragGrabY))
                color: root.menuColors.selectedBackground
                radius: Commons.Style.cornerRadius
                border.color: Commons.Color.accent
                border.width: 2
                clip: true
                opacity: root.dragActive ? 0.8 : 0
                scale: root.dragActive ? 1.03 : 1

                Behavior on opacity {
                    NumberAnimation { duration: Commons.Style.duration(120); easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: Commons.Style.duration(120); easing.type: Easing.OutCubic }
                }

                Item {
                    id: ghostImageArea
                    anchors { top: parent.top; bottom: ghostTitle.top; left: parent.left; right: parent.right; margins: 2 }
                    clip: true

                    Image {
                        anchors.centerIn: parent
                        width: Math.min(parent.width, parent.height, Commons.Style.space(32))
                        height: width
                        source: root.pendingDrag?.appIcon || ""
                        fillMode: Image.PreserveAspectFit
                        visible: !ghostPreview.hasContent
                    }

                    ScreencopyView {
                        id: ghostPreview
                        readonly property var toplevel: root.dragActive
                            ? root.toplevelsByAddress.get(root.pendingDrag?.address) : null
                        anchors.centerIn: parent
                        constraintSize: Qt.size(Math.max(1, ghostImageArea.width), Math.max(1, ghostImageArea.height))
                        captureSource: toplevel?.wayland ?? null
                        visible: hasContent
                    }
                }

                Text {
                    id: ghostTitle
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    anchors.margins: Commons.Style.space(6)
                    text: root.pendingDrag ? (root.pendingDrag.title || root.pendingDrag.appId || strings.t("untitled")) : ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.menuColors.selectedText
                    font.family: root.fonts.menuFamily
                    font.pixelSize: root.fonts.caption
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
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
            }
        }
    }
}
