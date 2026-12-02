import QtQuick
import qs.src.core

// The gap a dot cuts in the icon beside it: the dot's shape plus the
// clearance, round the dot's middle, growing and shrinking with it so the
// icon never shows a gap with nothing in it. A count's capsule cuts a
// capsule. Not drawn: a CutOut reads it as the mask. `around` is the dot's
// box, in the masked item's terms.
Rectangle {
    property rect around: Qt.rect(0, 0, 0, 0)
    property real grow: 1
    property real clearance: Theme.focusDotClearance

    readonly property real _grow: Math.max(0, Math.min(1, grow))
    visible: around.width > 0
    width: (around.width + clearance * 2) * _grow
    height: (around.height + clearance * 2) * _grow
    radius: height / 2
    x: around.x + around.width / 2 - width / 2
    y: around.y + around.height / 2 - height / 2
}
