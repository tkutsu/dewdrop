import QtQuick
import qs.src.core

// The dot under an icon that says it is the one in front: the focused
// window's app in the workspaces, the module whose popup is open in the
// other pills. On one line from the pill's top in every pill, the way a
// dock marks the running app, and one size everywhere.
//
// It comes and goes the way a module does in place (BarItem), SF Symbols'
// Appear Up and Disappear Down, only quieter: in, it fades in drifting up
// the last two pixels to its line; out, it fades sinking back. Growing it
// from nothing did not read, on three pixels; the modules' four-pixel sink
// started it at the pill's edge and read as a jump. Under Reduce motion it
// only fades. `grow` is how far in it is, for the gap it cuts in the icon
// (DotCut), which rises with it.
Rectangle {
    id: root

    property bool shown: false
    // Where its middle goes across; the line is the same everywhere.
    property real centreX: 0
    // Set once from `shown`, so a dot already in front when it is made is
    // simply there; after that only the animations below move it. Not a
    // binding on `shown`: that put the dot all the way in, or out, for a
    // frame before each animation took over.
    property real grow: 0
    Component.onCompleted: grow = shown ? 1 : 0

    // Turned back partway, it goes on from where it is.
    onShownChanged: {
        enter.stop();
        leave.stop();
        (root.shown ? enter : leave).start();
    }

    NumberAnimation {
        id: enter
        target: root
        property: "grow"
        to: 1
        // The popup's own curve (Popup), Apple's decelerate: close to a
        // spring with no bounce, gentle off the mark and long to settle.
        duration: Theme.reduceMotion ? 150 : 500
        easing.type: Theme.reduceMotion ? Easing.Linear : Easing.BezierSpline
        easing.bezierCurve: [0.2, 0, 0.2, 1, 1, 1]
    }
    // Out with the popup, in its exit's time.
    NumberAnimation {
        id: leave
        target: root
        property: "grow"
        to: 0
        duration: Theme.reduceMotion ? 150 : 160
        easing.type: Theme.reduceMotion ? Easing.Linear : Easing.InOutQuad
    }

    // How far below its line it is, gone as it comes in. Not rounded, so
    // the drift glides rather than steps; at rest it is whole.
    readonly property real rise: 2
    readonly property real drop: Theme.reduceMotion ? 0 : root.rise * (1 - Math.max(0, Math.min(1, root.grow)))

    // Under ink an even number of pixels across, the middle falls between
    // two pixels and the dot leans half a pixel right of it. A four-pixel
    // dot there was centred, but two sizes side by side read as two marks.
    width: Theme.focusDotSize
    height: width
    radius: width / 2
    x: Math.round(root.centreX - width / 2)
    y: Math.round(Theme.pillTop(parent ? parent.height : 0) + Theme.focusDotLine - height / 2) + root.drop
    color: Theme.fg
    opacity: Math.max(0, Math.min(1, root.grow))
    visible: root.grow > 0
}
