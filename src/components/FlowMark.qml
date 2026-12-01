import QtQuick
import qs.src.core

// Spring motion and glass geometry for horizontal selections.
Liquid {
    id: root
    property bool held: false
    property bool resetWhenHidden: false
    readonly property bool animating: liftSpring.running || leftSpring.running || rightSpring.running || rise.running || dive.running
    property real slabY: 0
    required property real slabHeight

    property int inset: Theme.markInset
    property int verticalInset: inset

    // How the ends run: smooth, because what overshoot a long run carried
    // would take the head out through the pill's own end.
    property var curve: Theme.smooth

    // How far the glass has come up off the pill, 0..1: a press held
    // on an icon lifts it a pixel towards the pill's edges and
    // lights it a step, and letting go drops it back on the spring.
    // A pixel, because the bar's surface ends at the pill's foot and
    // the mark cannot swell past it the way a lens on a phone does.
    property real lift: root.held ? 1 : 0

    Behavior on lift {
        SpringAnimation {
            id: liftSpring
            spring: Theme.snappy.spring
            damping: Theme.snappy.damping
        }
    }

    readonly property real edge: verticalInset - lift
    readonly property real baseTop: root.slabY + edge
    readonly property real baseThickness: root.slabHeight - edge * 2

    // How far the mark is from resting in the pill, the way a music pill
    // comes back from its popover (Drops.morph): 0 at rest, 1 gathered
    // into a drop as tall as the mark, 2 sunk through the pill's foot and
    // gone. A mark that appears rises as a drop from below the pill under
    // what it marks and springs out to its width, a little past it; one
    // that goes gathers and sinks back the way it came.
    property real surface: 0
    readonly property bool surfacing: rise.running || dive.running
    readonly property bool gone: root.surface >= 2 && !root.surfacing

    function pop(): void {
        dive.stop();
        rise.stop();
        if (Theme.reduceMotion) {
            root.surface = 0;
            return;
        }
        risePart.duration = root.surface > 1 ? 120 * (root.surface - 1) : 0;
        rise.start();
    }

    function sink(): void {
        rise.stop();
        dive.stop();
        if (Theme.reduceMotion) {
            root.surface = 2;
            return;
        }
        gatherPart.duration = root.surface < 1 ? Theme.morphGatherMs * (1 - Math.max(0, root.surface)) : 0;
        dive.start();
    }

    SequentialAnimation {
        id: rise
        NumberAnimation { id: risePart; target: root; property: "surface"; to: 1; easing.type: Easing.OutQuad }
        NumberAnimation {
            target: root
            property: "surface"
            to: 0
            duration: Theme.reduceMotion ? 0 : 300
            easing.type: Easing.OutBack
            easing.overshoot: 1.2
        }
    }
    SequentialAnimation {
        id: dive
        NumberAnimation { id: gatherPart; target: root; property: "surface"; to: 1; easing.type: Easing.InOutCubic }
        NumberAnimation { target: root; property: "surface"; to: 2; duration: 90; easing.type: Easing.InQuad }
    }

    readonly property real gathered: Math.min(1, root.surface)
    readonly property real sunk: Math.max(0, (root.surface - 0.5) / 1.5)
    readonly property real slabTop: root.baseTop + root.baseThickness * root.sunk
    readonly property real thickness: root.baseThickness
    readonly property color tone: Theme.mix(Theme.selectionStrong, Theme.markLifted, lift)

    property real wantLeft: 0
    property real wantRight: 0

    // Each end runs from wherever it is to where the mark belongs, so
    // a switch made mid-run picks both ends up where they are rather
    // than snapping them together first. Not until the mark has been
    // placed once, or it would flow in from the screen's edge.
    property bool placed: false

    // A hidden selector can reset; workspaces retain motion through IPC gaps.
    onVisibleChanged: {
        if (visible && !placed)
            Qt.callLater(() => { if (root.visible) root.placed = true; });
        else if (!visible && root.resetWhenHidden)
            root.placed = false;
    }

    property real headLeft: wantLeft
    property real headRight: wantRight

    // Follow layout changes directly at rest; an ongoing spring keeps moving
    // towards the updated destination.
    property bool resizing: false
    readonly property bool _following: resizing && !leftSpring.running && !rightSpring.running

    Behavior on headLeft {
        enabled: root.placed && !root._following
        SpringAnimation {
            id: leftSpring
            spring: root.curve.spring
            damping: root.curve.damping
        }
    }
    Behavior on headRight {
        enabled: root.placed && !root._following
        SpringAnimation {
            id: rightSpring
            spring: root.curve.spring
            damping: root.curve.damping
        }
    }

    // The pill's ends, as walls for the head. A pixel short of the
    // slab's edge, so the pill's rim stays in view outside the glass
    // pressed against it. Only at the first and last workspace: in
    // the middle of the strip the overshoot has room to run.
    property bool atFirst: false
    property bool atLast: false
    required property real wallLeft
    // The pill keeps its old width briefly after an empty workspace leaves.
    required property real wallRight

    // A long jump can overshoot by more than a narrow workspace's width.
    readonly property real baseLeft: Math.min(atFirst ? Math.max(headLeft - lift, wallLeft) : headLeft - lift, atLast ? wallRight : Infinity)
    readonly property real baseRight: Math.max(baseLeft, atLast ? Math.min(headRight + lift, wallRight) : headRight + lift)
    // Where it rises from and sinks back to: the middle of what it marks,
    // which at the pill's round end is not the middle of the mark.
    property real growFrom: NaN
    readonly property real middle: isNaN(root.growFrom) ? (root.baseLeft + root.baseRight) / 2
        : Math.max(root.baseLeft, Math.min(root.baseRight, root.growFrom))
    // Gathered, it is a drop as wide as it is tall, round its middle and
    // kept inside the pill's ends; it spreads from there to its own ends,
    // and a little past them on the way out (OutBack).
    readonly property real spread: root.surface >= 2 ? 0 : 1 - root.gathered
    readonly property real dropLeft: Math.max(root.wallLeft, Math.min(root.middle - root.baseThickness / 2, root.wallRight - root.baseThickness))
    readonly property real dropRight: Math.min(root.wallRight, root.dropLeft + root.baseThickness)
    readonly property real frontLeft: root.surface === 0 ? root.baseLeft : root.surface >= 2 ? root.middle : root.dropLeft + (root.baseLeft - root.dropLeft) * root.spread
    readonly property real frontRight: root.surface === 0 ? root.baseRight : root.surface >= 2 ? root.middle : root.dropRight + (root.baseRight - root.dropRight) * root.spread

    box0: Qt.vector4d(frontLeft, slabTop, frontRight - frontLeft, thickness)
    reach: 0
    // The strong step, not a popup row's hover: on a pill this thin
    // over a bright wallpaper, the row fill was barely there.
    fill: Qt.vector4d(tone.r, tone.g, tone.b, tone.a)
    rimTop: Qt.vector4d(Theme.markRimTop.r, Theme.markRimTop.g, Theme.markRimTop.b, Theme.markRimTop.a)
    rimFrom: slabTop
    rimTo: slabTop + thickness
}
