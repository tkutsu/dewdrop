import QtQuick
import qs.src.core

// Spring motion and glass geometry for horizontal selections.
Liquid {
    id: root
    property bool held: false
    property bool resetWhenHidden: false
    readonly property bool animating: liftSpring.running || leftSpring.running || rightSpring.running || growXSpring.running || growYSpring.running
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

    // How far the mark has come out of its middle, across and up, 1 at
    // rest. A mark that appears grows out of the middle of what it marks
    // and wraps round it, running a little wide on the liquid's spring
    // while its height comes up on the snappy one; a mark that goes draws
    // back into the middle. Both jump unless `grows` (see pop, sink).
    property real growX: 1
    property real growY: 1
    property bool grows: false
    readonly property bool growing: growXSpring.running || growYSpring.running

    Behavior on growX {
        enabled: root.grows
        SpringAnimation {
            id: growXSpring
            spring: Theme.bouncy.spring
            damping: Theme.bouncy.damping
            epsilon: 0.002
        }
    }
    Behavior on growY {
        enabled: root.grows
        SpringAnimation {
            id: growYSpring
            spring: Theme.snappy.spring
            damping: Theme.snappy.damping
            epsilon: 0.002
        }
    }

    // Out of nothing in the middle of where the mark belongs.
    function pop(): void {
        root.grows = false;
        root.growX = 0;
        root.growY = 0;
        root.grows = true;
        root.growX = 1;
        root.growY = 1;
    }

    // Back into its middle; `gone` once it is.
    function sink(): void {
        root.grows = true;
        root.growX = 0;
        root.growY = 0;
    }
    readonly property bool gone: root.growX <= 0.001 && root.growY <= 0.001 && !root.growing

    readonly property real slabTop: root.baseTop + root.baseThickness * (1 - root.growY) / 2
    readonly property real thickness: root.baseThickness * root.growY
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
    // Where it grows from and draws back to: the middle of what it marks,
    // which at the pill's round end is not the middle of the mark.
    property real growFrom: NaN
    readonly property real middle: isNaN(root.growFrom) ? (root.baseLeft + root.baseRight) / 2
        : Math.max(root.baseLeft, Math.min(root.baseRight, root.growFrom))
    readonly property real frontLeft: root.middle - (root.middle - root.baseLeft) * root.growX
    readonly property real frontRight: root.middle + (root.baseRight - root.middle) * root.growX

    box0: Qt.vector4d(frontLeft, slabTop, frontRight - frontLeft, thickness)
    reach: 0
    // The strong step, not a popup row's hover: on a pill this thin
    // over a bright wallpaper, the row fill was barely there.
    fill: Qt.vector4d(tone.r, tone.g, tone.b, tone.a)
    rimTop: Qt.vector4d(Theme.markRimTop.r, Theme.markRimTop.g, Theme.markRimTop.b, Theme.markRimTop.a)
    rimFrom: slabTop
    rimTo: slabTop + thickness
}
