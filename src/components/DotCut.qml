import QtQuick
import qs.src.core

// The gap a dot cuts in the icon beside it: a disc the dot's size plus
// the clearance, round the dot's middle, growing and shrinking with it so
// the icon never shows a gap with nothing in it. Not drawn: a CutOut reads
// it as the mask. `around` is the dot's box, in the masked item's terms.
Rectangle {
    property rect around: Qt.rect(0, 0, 0, 0)
    property real grow: 1
    property real clearance: Theme.focusDotClearance

    visible: around.width > 0
    width: (around.width + clearance * 2) * Math.max(0, Math.min(1, grow))
    height: width
    radius: width / 2
    x: around.x + around.width / 2 - width / 2
    y: around.y + around.height / 2 - height / 2
}
