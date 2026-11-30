import QtQuick
import "../lib/FileUrl.js" as FileUrl
import Quickshell
import qs.src.core
import qs.src.services

// Where the parallax crop sits, in Settings > Appearance > Wallpaper while
// Parallax is on: the picture as the zoom frames it, with a frame round the
// part on screen. Pressing or dragging puts the frame's height where the
// pointer is; across is the workspace's to set. The track on its right is the
// zoom, with its percentage beside it. It takes no wheel, leaving that to the
// page.
Item {
    id: root

    property var setting: null

    readonly property var screen: QsWindow.window?.screen ?? null
    readonly property real screenAspect: root.screen ? root.screen.height / root.screen.width : 9 / 16
    // Its own air between the track and the picture.
    readonly property int air: 8
    readonly property int previewWidth: Math.min(Math.round(144 / root.screenAspect), root.width - zoomControl.width - root.air)
    readonly property int previewHeight: Math.round(root.previewWidth * root.screenAspect)
    readonly property real zoom: isNaN(zoomControl.draft) ? Settings.wallpaperParallaxZoom : zoomControl.draft
    readonly property real across: Wallpaper.backdrops[root.screen?.name]?.pan.fraction ?? 0.5
    readonly property string thumb: Wallpaper.current ? FileUrl.fromPath(Wallpaper.thumbOf(Wallpaper.current)) : ""
    readonly property real dpr: QsWindow.window?.devicePixelRatio ?? 1

    implicitWidth: zoomControl.width + root.air + Math.round(144 / root.screenAspect)
    implicitHeight: root.previewHeight

    Item {
        id: zoomControl

        x: root.previewWidth + root.air
        height: root.previewHeight
        width: 14 + 4 + readout.implicitWidth
        property real draft: NaN

        // Keep the preview responsive while batching writes to settings.
        Component.onDestruction: if (commit.running) commit.triggered()

        Item {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 14

            Slider {
                id: zoomSlider

                name: "Parallax zoom"
                anchors.centerIn: parent
                width: parent.height
                rotation: -90
                value: (root.zoom - 1) / 0.3
                wheelStep: 1 / 30
                onMoved: v => {
                    zoomControl.draft = Number((1 + Math.round(v * 30) * 0.01).toFixed(2));
                    commit.restart();
                }
            }
        }

        PopupText {
            id: readout

            anchors.right: parent.right
            y: Math.max(0, Math.min(parent.height - height, parent.height - zoomSlider.knobX - height / 2))
            text: Math.round(root.zoom * 100) + "%"
            color: Theme.label2
            font.pixelSize: Theme.footnoteSize
        }

        Timer {
            id: commit

            interval: 400
            onTriggered: {
                if (zoomControl.draft !== Settings.wallpaperParallaxZoom)
                    Settings.set("wallpaperParallaxZoom", zoomControl.draft);
                zoomControl.draft = NaN;
            }
        }
    }

    Item {
        id: preview

        width: root.previewWidth
        height: root.previewHeight

        // The rest of the picture, dimmed: in reach, but not on screen.
        Image {
            anchors.fill: parent
            source: root.thumb
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: Math.ceil(preview.width * root.dpr)
            opacity: 0.35
        }

        Item {
            id: frame

            // Whole pixels, or the clip shaves the border's far edges.
            width: Math.round(preview.width / root.zoom)
            height: Math.round(preview.height / root.zoom)
            x: Math.round((preview.width - width) * root.across)
            y: Math.round((preview.height - height) * Wallpaper.parallaxY)
            clip: true

            Image {
                x: -frame.x
                y: -frame.y
                width: preview.width
                height: preview.height
                source: root.thumb
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: Math.ceil(preview.width * root.dpr)
            }

            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: 1
                border.color: Theme.fg
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            // A grabbed picture keeps the drag; the page it sits on stays put.
            preventStealing: true

            function seek(y) {
                Wallpaper.setParallaxY(Math.max(0, Math.min(1, y / height)));
            }

            onPressed: mouse => seek(mouse.y)
            onPositionChanged: mouse => {
                if (pressed)
                    seek(mouse.y);
            }
        }
    }
}
