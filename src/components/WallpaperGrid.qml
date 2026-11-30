pragma ComponentBehavior: Bound

import QtQuick
import "../lib/FileUrl.js" as FileUrl
import Quickshell
import Quickshell.Widgets
import qs.src.core
import qs.src.services

// The pictures in the wallpaper folder, a thumbnail each, in Settings >
// Appearance > Wallpaper. A click puts one on screen; the one there is ringed.
Item {
    id: root

    property var setting: null

    readonly property int gap: 4
    // As many cells of about the thumbnail script's 104 as fit the row, then
    // stretched to fill it in whole pixels.
    readonly property int columns: Math.max(1, Math.floor((root.width + root.gap) / (104 + root.gap)))
    readonly property int cellWidth: Math.max(1, Math.floor((root.width - (root.columns - 1) * root.gap) / root.columns))
    readonly property var screen: QsWindow.window?.screen ?? null
    readonly property int cellHeight: Math.round(root.cellWidth * (root.screen ? root.screen.height / root.screen.width : 9 / 16))
    // Past this many rows the thumbnails scroll rather than lengthen the page.
    readonly property int visibleRows: 3

    implicitWidth: 400
    implicitHeight: Wallpaper.files.length ? grid.height : empty.implicitHeight

    // Showing the thumbnails is the moment the folder is looked at rather
    // than stepped through, so it is worth a fresh read.
    Component.onCompleted: Wallpaper.rescan()

    PopupText {
        id: empty

        width: root.width
        visible: Wallpaper.files.length === 0
        text: "No pictures in this folder."
        color: Theme.label2
        font.pixelSize: Theme.captionSize
    }

    // Cells carry the gap on their right and bottom; the last ones fall
    // outside the view.
    Item {
        width: root.width
        height: grid.height
        clip: true

        GridView {
            id: grid

            // In the accessibility tree as a list to scroll, half a view a step.
            Accessible.role: Accessible.List
            Accessible.name: "Wallpapers"
            Accessible.onScrollUpAction: contentY = Math.max(originY, contentY - height / 2)
            Accessible.onScrollDownAction: contentY = Math.min(originY + Math.max(0, contentHeight - height), contentY + height / 2)

            readonly property int rows: Math.ceil(count / root.columns)

            width: root.columns * cellWidth
            height: Math.max(0, Math.min(rows, root.visibleRows) * cellHeight - root.gap)
            cellWidth: root.cellWidth + root.gap
            cellHeight: root.cellHeight + root.gap
            // The last row's gap is not there to scroll to.
            bottomMargin: -root.gap
            clip: true
            model: Wallpaper.files
            // Scrolls only when there is more than fits, so the wheel otherwise
            // falls through to the page.
            interactive: rows > root.visibleRows
            boundsBehavior: Flickable.StopAtBounds
            snapMode: GridView.SnapToRow

            // Open where the wallpaper on screen is, once there are cells to find.
            Component.onCompleted: Qt.callLater(() => {
                const index = Wallpaper.files.indexOf(Wallpaper.current);
                if (index >= 0)
                    grid.positionViewAtIndex(index, GridView.Contain);
            })

            delegate: ClippingRectangle {
                id: cell

                required property string modelData
                required property int index

                readonly property bool current: cell.modelData === Wallpaper.current

                width: root.cellWidth
                height: root.cellHeight
                radius: Theme.selectionRadius
                color: "transparent"

                Image {
                    anchors.fill: parent
                    // The kept thumbnail once there is one (Wallpaper.thumbs).
                    source: FileUrl.fromPath(Wallpaper.thumbOf(cell.modelData))
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    // Decoded at cell size: until the thumbnail exists this is
                    // all that stands between a cell and a 4K wallpaper in memory.
                    sourceSize.width: Math.ceil(root.cellWidth * (QsWindow.window?.devicePixelRatio ?? 1))
                    opacity: cell.current || cell.lit ? 1 : 0.6
                }

                Rectangle {
                    anchors.fill: parent
                    radius: cell.radius
                    color: "transparent"
                    border.width: 1
                    border.color: cell.current ? Theme.fg : (cell.lit ? Theme.outlineHover : "transparent")
                }

                HoverHandler {
                    id: hover
                }

                Accessible.role: Accessible.Button
                Accessible.name: "Wallpaper " + cell.modelData.split("/").pop()
                Accessible.onPressAction: if (enabled && visible)
                    Wallpaper.show(cell.index)

                // The settings' keys light a thumbnail as the pointer does.
                property bool keyed: false
                readonly property var keyPress: () => Wallpaper.show(cell.index)
                readonly property bool lit: QsWindow.window?.keyItem ? cell.keyed : hover.hovered

                TapHandler {
                    onTapped: Wallpaper.show(cell.index)
                }
            }
        }
    }
}
