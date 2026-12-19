pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons as Commons
import "OverviewModel.js" as Model

Rectangle {
    id: root

    readonly property var menuColors: Commons.Color.menu
    readonly property var fonts: Commons.Style.font

    required property var row
    required property bool activeWorkspace
    required property int selectedColumn
    required property int selectedWindow
    required property real backgroundAlpha
    required property bool previewEnabled
    required property string workspaceLabel
    required property string emptyLabel
    required property string untitledLabel
    property string dropHereLabel: ""
    property bool dragActive: false
    property string dragSourceAddress: ""
    property bool horizontalScrolling: true
    property bool dropHighlight: false
    property int dropColumnSlot: -1
    property int dropStackColumn: -1
    property int dropStackSlot: -1

    readonly property int padding: Commons.Style.space(12)
    readonly property int gap: Commons.Style.space(10)

    height: Commons.Style.space(232)
    radius: Commons.Style.cornerRadius
    color: Commons.Util.alpha(root.menuColors.background, root.backgroundAlpha)
    border.color: root.dropHighlight || root.selectedColumn >= 0 ? Commons.Color.accent : root.menuColors.border
    border.width: root.dropHighlight || root.selectedColumn >= 0 ? 2 : 1

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Commons.Util.alpha(Commons.Color.accent, 0.08)
        visible: root.dropHighlight
    }

    function revealSelection(): void {
        const column = columns.itemAt(root.selectedColumn);
        if (!column)
            return;
        const maximum = Math.max(0, strip.contentWidth - strip.width);
        if (column.x < strip.contentX)
            strip.contentX = Math.min(column.x, maximum);
        else if (column.x + column.width > strip.contentX + strip.width)
            strip.contentX = Math.max(0, Math.min(column.x + column.width - strip.width, maximum));
    }

    function columnRects() {
        const rects = [];
        for (let i = 0; i < columns.count; i++) {
            const col = columns.itemAt(i);
            if (!col)
                continue;
            rects.push({
                x: col.x,
                width: col.width,
                floating: !!col.modelData?.floating,
                windowCount: col.modelData?.windows?.length || 0
            });
        }
        return rects;
    }

    function hitTest(rowX: real, rowY: real): var {
        if (root.row.columns.length === 0)
            return { kind: "emptyWorkspace", workspaceId: root.row.id };

        const stripPt = root.mapToItem(strip, rowX, rowY);
        if (stripPt.x < 0 || stripPt.x > strip.width || stripPt.y < 0 || stripPt.y > strip.height)
            return null;

        const contentPt = root.mapToItem(windowRow, rowX, rowY);
        for (let ci = 0; ci < columns.count; ci++) {
            const col = columns.itemAt(ci);
            if (!col || contentPt.x < col.x || contentPt.x > col.x + col.width)
                continue;
            for (let wi = 0; wi < col.tileCount; wi++) {
                const tile = col.tileItemAt(wi);
                if (!tile)
                    continue;
                const tileY = col.y + tile.y;
                if (contentPt.y >= tileY && contentPt.y <= tileY + tile.height) {
                    const data = tile.modelData;
                    return {
                        kind: "tile",
                        workspaceId: root.row.id,
                        columnIndex: ci,
                        windowIndex: wi,
                        address: data.address,
                        title: data.title,
                        appId: data.appId,
                        appIcon: tile.appIcon,
                        ratio: data.ratio,
                        floating: !!data.floating,
                        grouped: !!data.grouped,
                        width: tile.width,
                        height: tile.height
                    };
                }
            }
        }
        return null;
    }

    function dropTargetAt(rowX: real, rowY: real, dragSource): var {
        if (!dragSource)
            return null;
        if (root.row.columns.length === 0) {
            if (dragSource.workspaceId === root.row.id)
                return null;
            return { workspaceId: root.row.id, kind: "workspace", slot: 0, columnIndex: -1 };
        }

        const sameWorkspace = dragSource.workspaceId === root.row.id;
        const canReorder = root.horizontalScrolling && !dragSource.floating && !dragSource.grouped && root.row.tiledLayout === "scrolling";
        if (!canReorder) {
            return sameWorkspace ? null : { workspaceId: root.row.id, kind: "workspace", slot: -1, columnIndex: -1 };
        }

        const contentPt = root.mapToItem(windowRow, rowX, rowY);
        if (sameWorkspace) {
            const srcCol = columns.itemAt(dragSource.columnIndex);
            if (srcCol && srcCol.tileCount > 1) {
                const edgeMargin = Math.min(Commons.Style.space(28), srcCol.width * 0.22);
                if (contentPt.x >= srcCol.x + edgeMargin && contentPt.x <= srcCol.x + srcCol.width - edgeMargin) {
                    const tileRects = [];
                    for (let wi = 0; wi < srcCol.tileCount; wi++) {
                        const tile = srcCol.tileItemAt(wi);
                        if (tile)
                            tileRects.push({ y: srcCol.y + tile.y, height: tile.height });
                    }
                    return {
                        workspaceId: root.row.id,
                        kind: "stackGap",
                        columnIndex: dragSource.columnIndex,
                        slot: Model.stackInsertSlot(tileRects, contentPt.y)
                    };
                }
            }
        }

        const slot = Model.columnInsertSlot(root.columnRects(), contentPt.x);
        return {
            workspaceId: root.row.id,
            kind: "columnGap",
            columnIndex: -1,
            slot
        };
    }

    function stripScrollDelta(rowX: real): real {
        if (strip.contentWidth <= strip.width)
            return 0;
        const stripPt = root.mapToItem(strip, rowX, strip.y + strip.height / 2);
        const zone = Commons.Style.space(48);
        const maxStep = Commons.Style.space(14);
        if (stripPt.x < zone)
            return -Math.max(2, maxStep * (1 - Math.max(0, stripPt.x) / zone));
        if (stripPt.x > strip.width - zone)
            return Math.max(2, maxStep * (1 - Math.max(0, strip.width - stripPt.x) / zone));
        return 0;
    }

    function panBy(deltaX: real): bool {
        const maximum = Math.max(0, strip.contentWidth - strip.width);
        const next = Math.max(0, Math.min(strip.contentX + deltaX, maximum));
        if (Math.abs(next - strip.contentX) < 0.5)
            return false;
        strip.contentX = next;
        return true;
    }

    function columnBarX(slot: int, barWidth: real): real {
        const count = columns.count;
        if (count === 0 || slot < 0)
            return 0;
        let rawX = 0;
        if (slot <= 0) {
            const first = columns.itemAt(0);
            rawX = (first ? first.x : 0) - barWidth / 2;
        } else if (slot >= count) {
            const last = columns.itemAt(count - 1);
            rawX = (last ? last.x + last.width : 0) + root.gap / 2 - barWidth / 2;
        } else {
            const prev = columns.itemAt(slot - 1);
            const curr = columns.itemAt(slot);
            if (prev && curr)
                rawX = prev.x + prev.width + (curr.x - (prev.x + prev.width)) / 2 - barWidth / 2;
        }
        return Math.max(strip.contentX, Math.min(rawX, strip.contentX + strip.width - barWidth));
    }

    function stackBarY(colIndex: int, slot: int, barHeight: real): real {
        const col = columns.itemAt(colIndex);
        if (!col || col.tileCount === 0 || slot < 0)
            return 0;
        let rawY = 0;
        if (slot <= 0) {
            const first = col.tileItemAt(0);
            rawY = (first ? first.y : 0) - barHeight / 2;
        } else if (slot >= col.tileCount) {
            const last = col.tileItemAt(col.tileCount - 1);
            rawY = (last ? last.y + last.height : col.height) - barHeight / 2;
        } else {
            const prev = col.tileItemAt(slot - 1);
            const curr = col.tileItemAt(slot);
            if (prev && curr)
                rawY = prev.y + prev.height + (curr.y - (prev.y + prev.height)) / 2 - barHeight / 2;
        }
        return Math.max(0, Math.min(rawY, col.height - barHeight));
    }

    onSelectedColumnChanged: Qt.callLater(root.revealSelection)
    Component.onCompleted: Qt.callLater(root.revealSelection)

    Text {
        id: label
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: root.padding }
        text: root.workspaceLabel
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.activeWorkspace || root.dropHighlight ? Commons.Color.accent : root.menuColors.text
        font.family: root.fonts.menuFamily
        font.pixelSize: root.fonts.body
        font.bold: root.activeWorkspace || root.selectedColumn >= 0 || root.dropHighlight
    }

    Text {
        anchors.centerIn: parent
        visible: root.row.columns.length === 0
        text: root.dropHighlight && root.dropHereLabel ? root.dropHereLabel : root.emptyLabel
        textFormat: Text.PlainText
        color: root.dropHighlight ? Commons.Color.accent : root.menuColors.text
        font.family: root.fonts.menuFamily
        font.pixelSize: root.fonts.body
    }

    Flickable {
        id: strip
        anchors { top: label.bottom; bottom: parent.bottom; left: parent.left; right: parent.right }
        anchors.margins: root.padding
        clip: true
        contentWidth: windowRow.implicitWidth
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        LayoutMirroring.enabled: false
        LayoutMirroring.childrenInherit: true
        onWidthChanged: Qt.callLater(root.revealSelection)

        Row {
            id: windowRow
            height: strip.height
            spacing: root.gap

            Repeater {
                id: columns
                model: root.row.columns

                delegate: Column {
                    id: windowColumn
                    required property int index
                    required property var modelData
                    readonly property int columnIndex: index
                    readonly property int tileCount: tiles.count
                    readonly property bool canPreview: root.previewEnabled
                        && x + width > strip.contentX && x < strip.contentX + strip.width
                    width: Math.max(1, Math.min(strip.width, Commons.Style.space(320),
                                    Math.max(Commons.Style.space(116), strip.height * modelData.windows[0].ratio)))
                    height: windowRow.height
                    spacing: 4

                    function tileItemAt(i: int): var {
                        return tiles.itemAt(i);
                    }

                    Repeater {
                        id: tiles
                        model: windowColumn.modelData.windows

                        delegate: Rectangle {
                            id: tile
                            required property int index
                            required property var modelData
                            readonly property bool selected: root.selectedColumn === windowColumn.columnIndex
                                && root.selectedWindow === index
                            readonly property bool isDragSource: root.dragActive
                                && modelData.address === root.dragSourceAddress
                            readonly property string appIcon: {
                                const entry = DesktopEntries.byId(modelData.appId);
                                return Quickshell.iconPath(entry?.icon || modelData.appId || "application-x-executable",
                                                           "application-x-executable");
                            }

                            height: Math.max(1, (windowColumn.height
                                - windowColumn.spacing * (windowColumn.modelData.windows.length - 1))
                                / windowColumn.modelData.windows.length)
                            width: windowColumn.width
                            color: root.menuColors.selectedBackground
                            radius: Commons.Style.cornerRadius
                            clip: true
                            opacity: tile.isDragSource ? 0.35 : 1

                            Behavior on opacity {
                                NumberAnimation { duration: Commons.Style.duration(120); easing.type: Easing.OutCubic }
                            }

                            Item {
                                id: imageArea
                                anchors { top: parent.top; bottom: title.top; left: parent.left; right: parent.right }
                                clip: true

                                Image {
                                    anchors.centerIn: parent
                                    width: Math.min(parent.width, parent.height, Commons.Style.space(32))
                                    height: width
                                    source: tile.appIcon
                                    fillMode: Image.PreserveAspectFit
                                    visible: !preview.hasContent
                                }

                                ScreencopyView {
                                    id: preview
                                    readonly property var toplevel: windowColumn.canPreview && imageArea.height > 0
                                        ? Hyprland.toplevels.values.find(candidate =>
                                            Model.addressKey(candidate.address) === tile.modelData.address)
                                        : null
                                    anchors.centerIn: parent
                                    constraintSize: Qt.size(imageArea.width, imageArea.height)
                                    captureSource: toplevel?.wayland ?? null
                                    visible: hasContent
                                }
                            }

                            Text {
                                id: title
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                anchors.margins: Commons.Style.space(6)
                                text: tile.modelData.title || tile.modelData.appId || root.untitledLabel
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                visible: parent.height > font.pixelSize + Commons.Style.space(12)
                                color: root.menuColors.selectedText
                                font.family: root.fonts.menuFamily
                                font.pixelSize: root.fonts.caption
                            }

                            Rectangle {
                                anchors.fill: parent
                                color: "transparent"
                                radius: parent.radius
                                border.color: Commons.Color.accent
                                border.width: 2
                                visible: !!root && (root.dragActive ? tile.isDragSource : (tile.selected || hover.hovered))
                            }

                            HoverHandler { id: hover }
                        }
                    }
                }
            }
        }

        Rectangle {
            id: stackDropBar
            z: 10
            readonly property var targetColumn: columns.itemAt(root.dropStackColumn)
            height: Math.max(4, Commons.Style.space(4))
            width: targetColumn ? targetColumn.width : 0
            radius: height / 2
            color: Commons.Color.accent
            visible: root.dropStackColumn >= 0 && root.dropStackSlot >= 0 && !!targetColumn
            x: targetColumn ? targetColumn.x : 0
            y: root.stackBarY(root.dropStackColumn, root.dropStackSlot, height)
        }
    }

    Rectangle {
        id: columnDropBar
        z: 10
        width: Math.max(4, Commons.Style.space(4))
        height: strip.height + Commons.Style.space(8)
        radius: width / 2
        color: Commons.Color.accent
        visible: root.dropColumnSlot >= 0
        x: strip.x + root.columnBarX(root.dropColumnSlot, width) - strip.contentX
        y: strip.y - Commons.Style.space(4)
    }
}
