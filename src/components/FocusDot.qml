import QtQuick
import qs.src.core

// The dot under an icon that says it is the one in front: the focused
// window's app in the workspaces, the module whose popup is open in the
// other pills. On one line from the pill's top in every pill, the way a
// dock marks the running app, and one size everywhere.
//
// It comes and goes the way a module does in place (BarItem), SF Symbols'
// Appear Up and Disappear Down: in, it fades in rising the module's sink
// to its line; out, it fades sinking back. Growing it from nothing did not
// read: on three pixels a change of size is too small to see. Under Reduce
// motion it only fades. `grow` is how far in it is, for the gap it cuts in
// the icon (DotCut), which rises with it.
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
        duration: Theme.reduceMotion ? 150 : 350
        easing.type: Theme.reduceMotion ? Easing.Linear : Easing.OutCubic
    }
    NumberAnimation {
        id: leave
        target: root
        property: "grow"
        to: 0
        duration: Theme.reduceMotion ? 150 : 200
        easing.type: Theme.reduceMotion ? Easing.Linear : Easing.InQuad
    }

    // How far below its line it is: the sink, gone as it comes in. Not
    // rounded, so four pixels glide rather than step; at rest it is whole.
    readonly property real drop: Theme.reduceMotion ? 0 : Theme.moduleSink * (1 - Math.max(0, Math.min(1, root.grow)))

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
