import QtQuick
import QtQuick.Shapes

// The magnifying glass, drawn rather than taken from a file: a thin ring and
// a stub of a handle off its lower right. It stands the weight of the outlined
// glyphs beside it, where the font's own magnifier sat its lens off centre and
// pulled the box the other way with a long handle.
//
// Glyph draws one for any Theme.glyph entry spelled "search:", so every place
// that shows a glyph can show this too.
//
// Designed 12px square (the drawing it replaced, launcher.svg): a 1.75px ring
// one pixel narrower than the ink and a 2.25px handle reaching the far corner.
// The ring's outer edge falls on whole pixels at any size, so it comes out
// sharp rather than smeared.
Item {
    id: root

    // The ink's width and height.
    property int size: 12
    property color color: "white"

    readonly property real unit: size / 12
    readonly property real ringStroke: 1.75 * unit
    readonly property real handleStroke: 2.25 * unit
    // The ring's outer edge, as a radius about the ring's centre.
    readonly property real outer: (size - 1) / 2
    // The handle starts where the ring's outer edge crosses the diagonal and
    // runs until its round cap touches the corner.
    readonly property real handleFrom: outer + outer * Math.SQRT1_2
    readonly property real handleTo: size - handleStroke / 2

    implicitWidth: size
    implicitHeight: size

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.color
            strokeWidth: root.ringStroke
            fillColor: "transparent"

            PathAngleArc {
                centerX: root.outer
                centerY: root.outer
                radiusX: root.outer - root.ringStroke / 2
                radiusY: radiusX
                sweepAngle: 360
            }
        }

        ShapePath {
            strokeColor: root.color
            strokeWidth: root.handleStroke
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            startX: root.handleFrom
            startY: root.handleFrom

            PathLine {
                x: root.handleTo
                y: root.handleTo
            }
        }
    }
}
