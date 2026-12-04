import QtQuick
import QtQuick.Shapes
import qs.src.core

// The VPN padlock, drawn rather than taken from the font, so its shackle
// can move: the font's shut and open locks are two pictures, and between
// them the shackle could only dissolve. Shutting, the shackle swings round
// on its long right leg, which stays seated in the body, and then drops
// home on the snappy spring; opening, it lifts, then swings back out.
// The swing is a turn about the leg seen face on: the shackle narrows to
// the leg and widens out on the far side, mirrored (xScale -1 to 1).
//
// In the same hand as the bar's outlined glyphs: 1.5px strokes, round
// corners on the body, a keyhole dot. Body and keyhole stand still.
Item {
    id: root
    transform: ModuleIconScale { icon: root }

    property bool shut: false
    property color color: Theme.fg
    readonly property color ink: Theme.barInk(root, root.color, true)

    // Changing state, for BarItem to wait on (RollingGlyph.changing).
    readonly property bool changing: shutting.running || opening.running

    readonly property real stroke: 1.5
    // The body, on whole pixels about the bar's middle; the shackle's crown
    // stands 4.5px over it.
    readonly property real bodyWidth: 10
    readonly property real bodyHeight: 9
    readonly property real bodyTop: Math.round(height / 2) - 2
    readonly property real crown: bodyTop - 4.5
    // The legs' middles, the shackle's turning axis on the right.
    readonly property real leftLeg: 2.95
    readonly property real rightLeg: 7.05
    readonly property real lifted: 2.6

    // The body's room; an open shackle hangs into the gap on its right,
    // as the badge does past an icon (BadgedGlyph).
    implicitWidth: bodyWidth
    implicitHeight: Theme.barHeight
    readonly property real footX: bodyWidth / 2

    property real lift: shut ? 0 : lifted
    property real swing: shut ? 1 : -1

    // Whatever it starts as, it starts still; and a hidden lock changes
    // in place.
    property bool _moves: false
    Component.onCompleted: _moves = true
    onShutChanged: {
        shutting.stop();
        opening.stop();
        if (!_moves || !visible) {
            lift = shut ? 0 : lifted;
            swing = shut ? 1 : -1;
        } else if (shut) {
            swingShut.duration = swingMs * (1 - swing) / 2;
            shutting.start();
        } else {
            liftOpen.duration = liftMs * (1 - lift / lifted);
            swingOpen.duration = swingMs * (1 + swing) / 2;
            opening.start();
        }
    }

    // Each step as long as the way it has left, read as the motion starts,
    // so turning back partway retraces it without standing still.
    readonly property int swingMs: 260
    readonly property int liftMs: 140
    SequentialAnimation {
        id: shutting
        NumberAnimation { id: swingShut; target: root; property: "swing"; to: 1; easing.type: Easing.InOutCubic }
        SpringAnimation { target: root; property: "lift"; to: 0; spring: Theme.snappy.spring; damping: Theme.snappy.damping; epsilon: 0.001 }
    }
    SequentialAnimation {
        id: opening
        NumberAnimation { id: liftOpen; target: root; property: "lift"; to: root.lifted; easing.type: Easing.OutCubic }
        NumberAnimation { id: swingOpen; target: root; property: "swing"; to: -1; easing.type: Easing.InOutCubic }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        transform: Scale {
            origin.x: root.rightLeg
            xScale: root.swing
        }

        ShapePath {
            id: shackle
            strokeColor: root.ink
            strokeWidth: root.stroke
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap

            // Down into the body a little, so the legs meet its top edge
            // without a seam; the right leg stays seated as the rest lifts.
            readonly property real arcY: root.crown + root.stroke / 2 + (root.rightLeg - root.leftLeg) / 2 - root.lift
            startX: root.leftLeg
            startY: root.bodyTop + 0.4 - root.lift
            PathLine { x: root.leftLeg; y: shackle.arcY }
            PathArc {
                x: root.rightLeg
                y: shackle.arcY
                radiusX: (root.rightLeg - root.leftLeg) / 2
                radiusY: radiusX
            }
            PathLine { x: root.rightLeg; y: root.bodyTop + 0.4 }
        }
    }

    Rectangle {
        y: root.bodyTop
        width: root.bodyWidth
        height: root.bodyHeight
        radius: 1.8
        color: "transparent"
        border.color: root.ink
        border.width: root.stroke
        antialiasing: true

        Rectangle {
            anchors.centerIn: parent
            width: 2.2
            height: 2.2
            radius: 1.1
            color: root.ink
        }
    }
}
