import QtQuick.Effects

// An item with gaps cut out of it where its maskSource is drawn: the
// clearance round a dot (DotCut), so the dot stands clear of the icon the
// way a badge is knocked out of the glyph beneath it.
MultiEffect {
    autoPaddingEnabled: false
    maskEnabled: true
    maskInverted: true
    maskThresholdMin: 0.5
    maskSpreadAtMin: 1
}
