import QtQuick
import qs.src.core

// The dot under an icon that says it is the one in front: the focused
// window's app in the workspaces, the module whose popup is open in the
// other pills. On one line from the pill's top in every pill, the way a
// dock marks the running app, and one size but for a pixel: see `even`. It fades in place, settling up from
// a little smaller, rather than travelling: it says what is in front, and
// nothing comes from anywhere. `grow` is how far in it is, for the gap it
// cuts in the icon (DotCut).
Rectangle {
    id: root

    property bool shown: false
    // Where its middle goes across; the line is the same everywhere.
    property real centreX: 0
    property real grow: shown ? 1 : 0

    Behavior on grow {
        NumberAnimation {
            duration: Theme.markMs * 0.6
            easing.type: Easing.OutCubic
        }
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
    opacity: root.grow
    scale: Theme.reduceMotion ? 1 : 0.6 + 0.4 * root.grow
    visible: root.grow > 0
}
