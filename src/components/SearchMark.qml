import QtQuick
import QtQuick.Shapes
import qs.src.core

// The magnifying glass, drawn rather than taken from a file: a thin ring and
// a stub of a handle off its lower right. It stands the weight of the outlined
// glyphs beside it, where the font's own magnifier sat its lens off centre and
// pulled the box the other way with a long handle.
//
// Glyph draws one for any Theme.glyph entry spelled "search:", so every place
// that shows a glyph can show this too.
//
// Designed 12px square (the drawing it replaced, launcher.svg): a ring one
// pixel narrower than the ink and a handle reaching the far corner. The ring
// is as thin as the Wi-Fi mark's arcs, 1.5px at the bar's 13, and the handle
// a little heavier to hold it. The ring's outer edge falls on whole pixels at
// any size, so it comes out sharp rather than smeared.
Item {
    id: root

    // The ink's width and height.
    property int size: 12
    property color color: "white"

    readonly property real ringStroke: 1.5 * size / 13
    readonly property real handleStroke: 1.9 * size / 13
    // The ring's outer edge, as a radius about the ring's centre.
    readonly property real outer: (size - 1) / 2
    // At rest the handle starts where the ring's outer edge crosses the
    // diagonal and runs until its round cap touches the corner.
    readonly property real handleLength: (size - handleStroke / 2 - outer - outer * Math.SQRT1_2) * Math.SQRT2

    // bead() moves these: the ring's radius, its stroke and the handle's
    // length as parts of their resting size, and the bead's hop.
    property real ring: 1
    property real stroke: 1
    property real handle: 1
    property real lift: 0
    property var ringCurve: Theme.smooth
    property var handleCurve: Theme.snappy
    property var liftCurve: Theme.snappy

    // A bead nearly three ring strokes across (4px on the bar), which hops
    // its own height.
    readonly property real beadStroke: 2.8

    readonly property real radius: Math.max(0, (outer - ringStroke / 2) * ring)
    readonly property real inkStroke: ringStroke * stroke
    readonly property real edge: radius + inkStroke / 2
    // A ring tighter than half its stroke has no hole: it is drawn as a disc.
    readonly property bool beaded: radius < inkStroke / 2
    readonly property real joint: outer + edge * Math.SQRT1_2
    readonly property real handleEnd: joint + handleLength * handle * Math.SQRT1_2

    Behavior on ring {
        SpringAnimation { spring: root.ringCurve.spring; damping: root.ringCurve.damping }
    }
    Behavior on stroke {
        SpringAnimation { spring: root.ringCurve.spring; damping: root.ringCurve.damping }
    }
    Behavior on handle {
        SpringAnimation { spring: root.handleCurve.spring; damping: root.handleCurve.damping }
    }
    Behavior on lift {
        SpringAnimation { spring: root.liftCurve.spring; damping: root.liftCurve.damping }
    }

    // The ink gathers into a bead, which hops once and springs back out into
    // the glass. Each step sets its curve before its target, which the
    // Behavior's spring then runs to.
    function bead(): void {
        if (!Theme.reduceMotion)
            beading.restart();
    }

    SequentialAnimation {
        id: beading

        ScriptAction {
            script: {
                root.ringCurve = Theme.smooth;
                root.ring = 0;
                root.stroke = root.beadStroke;
                root.handle = 0;
            }
        }
        PauseAnimation { duration: 140 }
        ScriptAction {
            script: {
                root.liftCurve = Theme.snappy;
                root.lift = -root.beadStroke * root.ringStroke;
            }
        }
        PauseAnimation { duration: 90 }
        ScriptAction {
            script: {
                root.liftCurve = Theme.bouncy;
                root.lift = 0;
            }
        }
        PauseAnimation { duration: 90 }
        ScriptAction {
            script: {
                root.ringCurve = Theme.bouncy;
                root.ring = 1;
                root.stroke = 1;
            }
        }
        PauseAnimation { duration: 40 }
        ScriptAction { script: root.handle = 1 }
    }

    implicitWidth: size
    implicitHeight: size

    // Lifted inside the box, so the hop never moves what stands beside it.
    Item {
        width: root.size
        height: root.size
        y: root.lift

        Rectangle {
            visible: root.beaded
            x: root.outer - root.edge
            y: root.outer - root.edge
            width: 2 * root.edge
            height: width
            radius: width / 2
            color: root.color
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: root.beaded ? "transparent" : root.color
                strokeWidth: root.inkStroke
                fillColor: "transparent"

                PathAngleArc {
                    centerX: root.outer
                    centerY: root.outer
                    radiusX: root.radius
                    radiusY: radiusX
                    sweepAngle: 360
                }
            }

            // Hidden once it has drawn in, where its round cap alone would
            // leave a dot.
            ShapePath {
                strokeColor: root.handle > 0.02 ? root.color : "transparent"
                strokeWidth: root.handleStroke
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                startX: root.joint
                startY: root.joint

                PathLine {
                    x: root.handleEnd
                    y: root.handleEnd
                }
            }
        }
    }
}
