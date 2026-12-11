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
    signal chosen(column: int, window: int)

    readonly property int padding: Commons.Style.space(12)
    readonly property int gap: Commons.Style.space(10)

    height: Commons.Style.space(232)
    radius: Commons.Style.cornerRadius
    color: Commons.Util.alpha(root.menuColors.background, root.backgroundAlpha)
    border.color: root.selectedColumn >= 0 ? Commons.Color.accent : root.menuColors.border
    border.width: root.selectedColumn >= 0 ? 2 : 1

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

    onSelectedColumnChanged: Qt.callLater(root.revealSelection)
    Component.onCompleted: Qt.callLater(root.revealSelection)

    Text {
        id: label
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: root.padding }
        text: root.workspaceLabel
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.activeWorkspace ? Commons.Color.accent : root.menuColors.text
        font.family: root.fonts.menuFamily
        font.pixelSize: root.fonts.body
        font.bold: root.activeWorkspace || root.selectedColumn >= 0
    }

    Text {
        anchors.centerIn: parent
        visible: root.row.columns.length === 0
        text: root.emptyLabel
        textFormat: Text.PlainText
        color: root.menuColors.text
        font.family: root.fonts.menuFamily
        font.pixelSize: root.fonts.body
        MouseArea {
            anchors.fill: parent
            onClicked: root.chosen(0, 0)
        }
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
                    readonly property bool canPreview: root.previewEnabled
                        && x + width > strip.contentX && x < strip.contentX + strip.width
                    width: Math.max(1, Math.min(strip.width, Commons.Style.space(320),
                                    Math.max(Commons.Style.space(116), strip.height * modelData.windows[0].ratio)))
                    height: windowRow.height
                    spacing: 4

                    Repeater {
                        model: windowColumn.modelData.windows

                        delegate: Rectangle {
                            id: tile
                            required property int index
                            required property var modelData
                            readonly property bool selected: root.selectedColumn === windowColumn.columnIndex
                                && root.selectedWindow === index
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
                                visible: tile.selected || hover.hovered
                            }

                            HoverHandler { id: hover }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.chosen(windowColumn.columnIndex, tile.index)
                            }
                        }
                    }
                }
            }
        }
    }
}
