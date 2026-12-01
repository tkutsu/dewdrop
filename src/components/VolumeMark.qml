import QtQuick
import QtQuick.Shapes

// The speaker, drawn rather than cut out of the font: Material's
// volume_high, measured and set on whole pixels, its two waves lit one after
// the other as the volume rises, so every level stands the same size and only
// the light moves. Muted is the level struck through, which Glyph draws over
// it, as it does any face.
//
// Glyph draws one for any Theme.glyph entry spelled "volume:<level>", so
// every place that shows a glyph can show this too.
//
// The body's straight edges fall on pixel edges, so it comes out sharp
// where the font's, scaled to the glyph size, landed between pixels.
Item {
    id: root

    // Audio.level's steps, 0 to 6.
    property int level: 6
    // The height of the ink, top of the outer wave to its foot.
    property int size: 12
    property color color: "white"

    // Designed 12px tall, the font's speaker at the bar's glyph size.
    readonly property real unit: size / 12
    // As thin as the Wi-Fi fan's arcs at the same height.
    readonly property real stroke: 1.5 * size / 13
    readonly property real centreY: size / 2

    // The body: a box for the magnet, then the cone flaring out at 45°.
    readonly property int neckTop: Math.round(centreY - 2 * unit)
    readonly property int mouthTop: Math.round(centreY - 5 * unit)
    readonly property int neck: Math.round(3 * unit)
    readonly property int mouth: neck + neckTop - mouthTop
    readonly property var body: [
        Qt.point(0, neckTop), Qt.point(neck, neckTop), Qt.point(mouth, mouthTop),
        Qt.point(mouth, size - mouthTop), Qt.point(neck, size - neckTop), Qt.point(0, size - neckTop)
    ]

    // Both waves stand on one upright, a gap clear of the mouth.
    readonly property real waveX: mouth + 1.4 * unit
    readonly property real outerReach: 4.6 * unit

    implicitHeight: size
    implicitWidth: Math.ceil(waveX + outerReach)

    // Half an ellipse on the upright, top to foot, in enough steps to read
    // as a curve at these sizes.
    function halfEllipse(radiusX: real, radiusY: real): var {
        const steps = 16;
        return Array.from({ length: steps + 1 }, (_, step) => {
            const angle = Math.PI * (step / steps - 0.5);
            return Qt.point(waveX + radiusX * Math.cos(angle), centreY + radiusY * Math.sin(angle));
        });
    }

    // The inner wave is a half-moon; the outer, a thin arc from the top of
    // the ink to its foot.
    readonly property var inner: halfEllipse(1.7 * unit, 2.75 * unit)
    readonly property var outer: halfEllipse(outerReach, centreY)
        .concat(halfEllipse(outerReach - stroke, centreY - stroke).reverse())

    // Part 0 is the body, 1 the inner wave, 2 the outer. Each wave comes up
    // from a quarter over three steps, the inner one first.
    function ink(part: int): color {
        const steps = part === 0 ? 3 : Math.min(3, Math.max(0, level - 3 * (part - 1)));
        return Qt.rgba(color.r, color.g, color.b, color.a * (0.25 + 0.25 * steps));
    }

    // Made once, so a change of level relights them rather than making them
    // again.
    Repeater {
        model: [root.body, root.inner, root.outer]

        Shape {
            id: piece
            required property var modelData
            required property int index
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.ink(piece.index)

                PathPolyline {
                    path: piece.modelData
                }
            }
        }
    }
}
