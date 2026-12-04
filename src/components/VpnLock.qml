import QtQuick
import QtQuick.Shapes
import qs.src.core

// The VPN padlock: the font's two locks (nf-md-lock_outline and
// nf-md-lock_open_variant_outline) traced at the size the tray drew them,
// so its shackle can move between them. The open one is the shut one's
// shackle turned half round on its right leg, so turning is all it takes:
// the shackle rises, turns about that leg, and drops home on the snappy
// spring, both ways.
//
// Measured in the font's units (2048 to the em), scaled to the 15px the
// glyphs stood at. The shackle is a band 172 wide on a 342 radius; turning,
// its arch is seen as an ellipse as wide as the turn's cosine, legs keeping
// their width, so edge on it is one leg. The leg it turns on stays seated.
Item {
    id: root
    transform: ModuleIconScale { icon: root }

    property bool shut: false
    property color color: Theme.fg
    readonly property color ink: Theme.barInk(root, root.color, true)

    // Changing state, for BarItem to wait on (RollingGlyph.changing).
    readonly property bool changing: moving.running

    readonly property real unit: (Theme.trayGlyphSize - 1) / 2048
    readonly property real wall: 172 * unit
    readonly property real bodyWidth: 1368 * unit
    readonly property real bodyHeight: 1192 * unit
    // Where the font's stood: the ink's middle, 614 up from the baseline,
    // half a pixel over the bar's (Glyph's nudge of -1, optically centred).
    readonly property real bodyTop: height / 2 - 0.5 - 296 * unit
    // The shackle's middle line: its radius, the arch's centre above the
    // body, and the leg it turns on.
    readonly property real bend: 342 * unit
    readonly property real archRise: 172 * unit
    readonly property real axis: 1026 * unit
    readonly property real lifted: 2

    // The body's room; an open shackle hangs into the gap on its right,
    // as the badge does past an icon (BadgedGlyph).
    implicitWidth: bodyWidth
    implicitHeight: Theme.barHeight
    readonly property real footX: bodyWidth / 2

    // Raised by, and turned through (0 shut, 180 open).
    property real lift: 0
    property real angle: 180

    // Whatever it starts as, it starts still; and a hidden lock changes
    // in place. Turning back partway retraces what it has done.
    property bool _moves: false
    Component.onCompleted: {
        angle = shut ? 0 : 180;
        _moves = true;
    }
    onShutChanged: {
        moving.stop();
        const to = shut ? 0 : 180;
        if (!_moves || !visible) {
            lift = 0;
            angle = to;
            return;
        }
        raise.duration = raiseMs * (1 - lift / lifted);
        turn.to = to;
        turn.duration = turnMs * Math.abs(to - angle) / 180;
        moving.start();
    }

    readonly property int raiseMs: 110
    readonly property int turnMs: 280
    SequentialAnimation {
        id: moving
        NumberAnimation { id: raise; target: root; property: "lift"; to: root.lifted; easing.type: Easing.OutCubic }
        NumberAnimation { id: turn; target: root; property: "angle"; easing.type: Easing.InOutSine }
        SpringAnimation { target: root; property: "lift"; to: 0; spring: Theme.snappy.spring; damping: Theme.snappy.damping; epsilon: 0.001 }
    }

    // One outline, filled by winding as the font's glyph is one: the body
    // and the shackle clockwise, the keyhole and the inside against, so
    // where the legs reach into the body's top wall it is filled once and
    // a dimmed lock shows no seam.
    readonly property string outline: {
        const p = (x, y) => x.toFixed(3) + " " + y.toFixed(3);
        const r = wall;
        const top = bodyTop;
        const right = bodyWidth;
        const bottom = bodyTop + bodyHeight;
        const body = "M " + p(r, top) + " L " + p(right - r, top)
            + " A " + p(r, r) + " 0 0 1 " + p(right, top + r) + " L " + p(right, bottom - r)
            + " A " + p(r, r) + " 0 0 1 " + p(right - r, bottom) + " L " + p(r, bottom)
            + " A " + p(r, r) + " 0 0 1 " + p(0, bottom - r) + " L " + p(0, top + r)
            + " A " + p(r, r) + " 0 0 1 " + p(r, top) + " Z"
            + " M " + p(r, top + r) + " L " + p(r, bottom - r) + " L " + p(right - r, bottom - r)
            + " L " + p(right - r, top + r) + " Z";
        const hole = 684 * unit;
        const holeY = top + 596 * unit;
        const keyhole = " M " + p(hole + r, holeY) + " A " + p(r, r) + " 0 1 0 " + p(hole - r, holeY)
            + " A " + p(r, r) + " 0 1 0 " + p(hole + r, holeY) + " Z";

        // The shackle, left to right whichever way it is turned. Its feet
        // reach halfway into the top wall when they stand over the body; an
        // open one's free leg hangs beside it, as long as the font's.
        const k = Math.cos(angle * Math.PI / 180);
        const half = wall / 2;
        const outer = bend * Math.abs(k) + half;
        const inner = bend * Math.abs(k) - half;
        const centre = axis - bend * k;
        const arch = top - archRise - lift;
        const seated = top + half;
        const free = (k > 0 ? seated : top) - lift;
        const leftFoot = k >= 0 ? free : seated;
        const rightFoot = k >= 0 ? seated : free;
        let shackle = " M " + p(centre - outer, leftFoot) + " L " + p(centre - outer, arch)
            + " A " + p(outer, bend + half) + " 0 0 1 " + p(centre + outer, arch)
            + " L " + p(centre + outer, rightFoot);
        if (inner > 0) {
            shackle += " L " + p(centre + inner, rightFoot) + " L " + p(centre + inner, arch)
                + " A " + p(inner, bend - half) + " 0 0 0 " + p(centre - inner, arch)
                + " L " + p(centre - inner, leftFoot);
        } else {
            // Nearly edge on, the legs overlap and the arch closes: the
            // longer leg steps down past the shorter.
            const step = centre + (k >= 0 ? 1 : -1) * inner;
            shackle += " L " + p(step, rightFoot) + " L " + p(step, leftFoot);
        }
        return body + keyhole + shackle + " Z";
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            fillColor: root.ink
            fillRule: ShapePath.WindingFill
            PathSvg { path: root.outline }
        }
    }
}
