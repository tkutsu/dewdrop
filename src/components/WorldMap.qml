import QtQuick
import qs.src.core
import qs.src.services
import "../lib/Zones.js" as Lib

// The world as dots, lit where the sun is up at `moment` (worldmap.frag).
// Pointing at it finds the nearest zone's city; a click pins or unpins it;
// the wheel moves `moment` a quarter of an hour a notch, later going up, the
// way every wheel on the bar goes.
Item {
    id: root

    property double moment: Date.now()
    // The zone under the pointer, or null.
    readonly property var hovered: area.containsMouse ? root.nearest : null
    property var nearest: null

    signal scrolled(int notches)

    implicitWidth: Theme.popupWideWidth
    implicitHeight: Math.round(implicitWidth * Lib.rows / Lib.cols)

    readonly property var sun: Lib.sun(root.moment)

    function point(place: var): point {
        const at = Lib.spot(place);
        return Qt.point(at.x * root.width, at.y * root.height);
    }

    Image {
        id: mask
        source: Qt.resolvedUrl("../../assets/map/world-mask.png")
        visible: false
        smooth: false
    }

    ShaderEffect {
        anchors.fill: parent
        fragmentShader: Qt.resolvedUrl("../../assets/shaders/worldmap.frag.qsb")
        property var mask: mask
        property size size: Qt.size(width, height)
        property size grid: Qt.size(Lib.cols, Lib.rows)
        property real north: Lib.north
        property real south: Lib.south
        property point sun: Qt.point(root.sun.lat * Math.PI / 180, root.sun.lon * Math.PI / 180)
        property real dotRadius: 1.3
        property color dayInk: Theme.label2
        property color nightInk: Qt.rgba(1, 1, 1, 0.16)
        property color shadeInk: Qt.rgba(1, 1, 1, 0.035)
        property real radius: Theme.selectionRadius
    }

    // A pinned city is a filled mark; here is a ring; the city the pointer
    // has found, a fainter ring.
    Repeater {
        model: Zones.pinned

        delegate: Rectangle {
            required property var modelData
            readonly property point at: root.point(modelData)
            x: Math.round(at.x - width / 2)
            y: Math.round(at.y - height / 2)
            width: 5
            height: 5
            radius: 2.5
            color: Theme.fg
        }
    }

    Rectangle {
        readonly property point at: Zones.here ? root.point(Zones.here) : Qt.point(0, 0)
        visible: Zones.here !== null
        x: Math.round(at.x - width / 2)
        y: Math.round(at.y - height / 2)
        width: 9
        height: 9
        radius: 4.5
        color: "transparent"
        border.width: 1.5
        border.color: Theme.fg
    }

    Rectangle {
        readonly property point at: root.hovered ? root.point(root.hovered) : Qt.point(0, 0)
        visible: root.hovered !== null && root.hovered !== Zones.here
        x: Math.round(at.x - width / 2)
        y: Math.round(at.y - height / 2)
        width: 9
        height: 9
        radius: 4.5
        color: "transparent"
        border.width: 1
        border.color: Theme.label2
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        Accessible.role: Accessible.Graphic
        Accessible.name: "World map"

        // Within ten degrees of a city, so the open sea finds nothing.
        function find(x: real, y: real): var {
            return Lib.nearest(Zones.zones, Lib.place(x / width, y / height), 10);
        }
        onPositionChanged: mouse => root.nearest = area.find(mouse.x, mouse.y)
        onClicked: mouse => {
            root.nearest = area.find(mouse.x, mouse.y);
            if (root.nearest)
                Zones.toggle(root.nearest);
        }
        // A touchpad sends many small steps: they add up to a notch.
        property real wheel: 0
        onWheel: wheel => {
            area.wheel += wheel.angleDelta.y || wheel.angleDelta.x;
            const notches = Math.trunc(area.wheel / 120);
            if (notches !== 0) {
                area.wheel -= notches * 120;
                root.scrolled(notches);
            }
        }
    }
}
