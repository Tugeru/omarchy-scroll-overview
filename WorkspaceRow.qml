pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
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
    required property real previewHeight
    required property real previewScale
    required property bool previewEnabled
    required property real viewTop
    required property real viewBottom
    required property var toplevelsByAddress
    required property string lastWindow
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

    readonly property int gap: Commons.Style.space(8)

    height: label.implicitHeight + 2 * gap + previewHeight
    radius: Commons.Style.cornerRadius
    color: root.dropHighlight ? Commons.Util.alpha(Commons.Color.accent, 0.08) : "transparent"
    border.color: root.dropHighlight ? Commons.Color.accent : "transparent"

    function revealSelection(): void {
        const index = root.selectedColumn >= 0 ? root.selectedColumn : Model.selectionFor(root.row, root.lastWindow).column;
        const column = columns.itemAt(index);
        if (!column)
            return;
        const center = windowRow.x + column.x + column.width / 2;
        strip.contentX = Math.max(0, Math.min(center - strip.width / 2, strip.contentWidth - strip.width));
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
        return Math.max(strip.contentX, Math.min(windowRow.x + rawX, strip.contentX + strip.width - barWidth));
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
        return col.y + Math.max(0, Math.min(rawY, col.height - barHeight));
    }

    onSelectedColumnChanged: if (selectedColumn >= 0) Qt.callLater(root.revealSelection)
    Component.onCompleted: Qt.callLater(root.revealSelection)

    Text {
        id: label
        anchors { top: parent.top; horizontalCenter: parent.horizontalCenter }
        width: Math.min(implicitWidth, parent.width)
        text: root.workspaceLabel
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.activeWorkspace || root.dropHighlight ? Commons.Color.accent : root.menuColors.text
        font.family: root.fonts.menuFamily
        font.pixelSize: root.fonts.body
        font.bold: root.activeWorkspace || root.selectedColumn >= 0 || root.dropHighlight
    }

    Rectangle {
        anchors.centerIn: strip
        width: Math.min(strip.width, root.previewHeight * 1.6)
        height: root.previewHeight
        visible: root.row.columns.length === 0
        radius: root.radius
        color: Commons.Util.alpha(root.menuColors.selectedBackground, 0.2)
        border.color: root.dropHighlight || root.selectedColumn >= 0 ? Commons.Color.accent : root.menuColors.border

        Text {
            anchors.centerIn: parent
            text: root.dropHighlight && root.dropHereLabel ? root.dropHereLabel : root.emptyLabel
            textFormat: Text.PlainText
            color: root.dropHighlight ? Commons.Color.accent : root.menuColors.text
            font.family: root.fonts.menuFamily
            font.pixelSize: root.fonts.body
        }
    }

    Flickable {
        id: strip
        anchors { top: label.bottom; left: parent.left; right: parent.right }
        anchors.topMargin: root.gap
        height: root.previewHeight
        clip: true
        contentWidth: Math.max(width, windowRow.implicitWidth)
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        LayoutMirroring.enabled: false
        LayoutMirroring.childrenInherit: true
        onWidthChanged: Qt.callLater(root.revealSelection)

        Row {
            id: windowRow
            x: Math.max(0, (strip.width - implicitWidth) / 2)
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
                    readonly property bool inViewport: windowRow.x + x + width > strip.contentX
                        && windowRow.x + x < strip.contentX + strip.width
                    readonly property var previewSize: Model.previewColumnSize(modelData.windows, root.previewScale,
                        strip.width, strip.height, spacing)
                    width: previewSize.width
                    anchors.verticalCenter: windowRow.verticalCenter
                    spacing: Commons.Style.space(4)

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
                            readonly property real previewTop: strip.y + windowColumn.y + y
                            readonly property bool inViewport: windowColumn.inViewport
                                && previewTop + height > root.viewTop && previewTop < root.viewBottom
                            readonly property var preview: previewLoader.item
                            readonly property bool hasPreview: preview?.hasContent ?? false
                            readonly property string appIcon: {
                                const entry = DesktopEntries.byId(modelData.appId);
                                return Quickshell.iconPath(entry?.icon || modelData.appId || "application-x-executable",
                                                           "application-x-executable");
                            }

                            height: windowColumn.previewSize.heights[index]
                            width: windowColumn.width
                            color: Qt.tint(Commons.Util.alpha(root.menuColors.background, 1),
                                Commons.Util.alpha(root.menuColors.text, 0.08))
                            radius: Commons.Style.cornerRadius
                            clip: true
                            opacity: tile.isDragSource ? 0.35 : 1

                            Behavior on opacity {
                                NumberAnimation { duration: Commons.Style.duration(120); easing.type: Easing.OutCubic }
                            }

                            Item {
                                id: imageArea
                                anchors.fill: parent
                                clip: true

                                Image {
                                    anchors.centerIn: parent
                                    width: Math.min(parent.width, parent.height, Commons.Style.space(48))
                                    height: width
                                    source: tile.inViewport ? tile.appIcon : ""
                                    fillMode: Image.PreserveAspectFit
                                    visible: !tile.hasPreview
                                }

                                Loader {
                                    id: previewLoader
                                    readonly property var toplevel: root.previewEnabled && tile.inViewport
                                        ? root.toplevelsByAddress.get(tile.modelData.address) : null
                                    readonly property var handle: toplevel?.wayland ?? null
                                    anchors.centerIn: parent
                                    active: !!handle

                                    sourceComponent: ScreencopyView {
                                        id: preview
                                        constraintSize: Qt.size(imageArea.width, imageArea.height)
                                        captureSource: previewLoader.handle
                                        visible: hasContent

                                        Timer {
                                            // Hyprland waits for damage between frames. The timer caps
                                            // how often a preview requests another full-size buffer.
                                            interval: tile.selected ? 33 : root.activeWorkspace ? 67 : 125
                                            repeat: true
                                            running: preview.hasContent && !!preview.captureSource && !tile.isDragSource
                                            onTriggered: preview.captureFrame()
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                height: title.implicitHeight + 2 * Commons.Style.space(5)
                                visible: parent.height >= height && (!tile.hasPreview || hover.hovered)
                                color: Commons.Util.alpha(root.menuColors.background, 0.9)

                                Text {
                                    id: title
                                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                                    anchors.leftMargin: Commons.Style.space(8)
                                    anchors.rightMargin: anchors.leftMargin
                                    text: tile.modelData.title || tile.modelData.appId || root.untitledLabel
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    color: root.menuColors.text
                                    font.family: root.fonts.menuFamily
                                    font.pixelSize: root.fonts.caption
                                }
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
            x: targetColumn ? windowRow.x + targetColumn.x : 0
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
