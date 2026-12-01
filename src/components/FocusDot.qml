import QtQuick
import qs.src.core

// The dot under an icon that says it is the one in front: the focused
// window's app in the workspaces, the module whose popup is open in the
// other pills. On one line from the pill's top in every pill, the way a
// dock marks the running app, and one size but for a pixel: see `even`.
//
// It comes and goes where it stands rather than travelling: it says what is
// in front, and nothing comes from anywhere. In, it springs from nothing
// with the badge dot's slight overshoot (Badge), since a fade from a little
// smaller, on three pixels, was over before it could be seen; out, it
// shrinks and fades. Under Reduce motion it only fades. `grow` is how far
// in it is, for the gap it cuts in the icon (DotCut).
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

    onShownChanged: {
        enter.stop();
        leave.stop();
        if (root.shown) {
            enter.from = Theme.reduceMotion ? root.grow : 0;
            enter.start();
        } else {
            leave.start();
        }
    }

    NumberAnimation {
        id: enter
        target: root
        property: "grow"
        to: 1
        duration: Theme.reduceMotion ? 150 : 300
        easing.type: Theme.reduceMotion ? Easing.Linear : Easing.OutBack
        easing.overshoot: 1.1
    }
    NumberAnimation {
        id: leave
        target: root
        property: "grow"
        to: 0
        duration: 160
        easing.type: Theme.reduceMotion ? Easing.Linear : Easing.InQuad
    }

    // Under ink an even number of pixels across, the middle falls between
    // two pixels, and a three-pixel dot stood half a pixel to one side of
    // it; there it is four across, and grows up from the same foot.
    readonly property bool even: Math.abs(root.centreX - Math.round(root.centreX)) < 0.25

    width: Theme.focusDotSize + (root.even ? 1 : 0)
    height: width
    radius: width / 2
    x: Math.round(root.centreX - width / 2)
    y: Math.round(Theme.pillTop(parent ? parent.height : 0) + Theme.focusDotLine - Theme.focusDotSize / 2) + Theme.focusDotSize - height
    color: Theme.fg
    opacity: Math.max(0, Math.min(1, root.grow))
    scale: Theme.reduceMotion ? 1 : Math.max(0, root.grow)
    visible: root.grow > 0
}
