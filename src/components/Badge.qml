import QtQuick
import qs.src.core

// A count or attention dot on an icon's top right corner. Counts sit on a
// solid disc of their pill's glass (Theme.badgeBg) with a white number. It
// grows into a pill rather than staying round, because "20" and "99" have to
// fit the same badge a "2" does.
//
// The disc is opaque unless its owner says otherwise. It spends half its area
// over the icon's own white strokes, and anything it let through came up under
// the digit and ate into its contrast.
//
// The count rolls to its next value the way the timer's figures do
// (RollingText): up when it grows, down when it shrinks.
Item {
    id: root

    property alias text: label.text
    property bool dot: false
    property int dotSize: Theme.badgeDotSize
    property color fill: Theme.badgeBg(root)
    // A single digit fills the disc. Past that the badge becomes a capsule
    // with the same air at its ends.
    readonly property int pad: 3

    // What the count last was, for which way the next one rolls.
    property real was: 0
    onTextChanged: {
        const now = Number(text);
        label.countsDown = now < was;
        was = now;
    }

    implicitWidth: dot ? dotSize : Math.max(Theme.badgeSize, Math.ceil(label.implicitWidth) + pad * 2)
    implicitHeight: dot ? dotSize : Theme.badgeSize

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.dot ? Qt.rgba(1, 1, 1, 0.7) : root.fill
    }

    RollingText {
        id: label
        visible: !root.dot
        columns: 3
        anchors.horizontalCenter: parent.horizontalCenter
        // An eight-row figure centred on its capitals in the twelve-row disc:
        // two rows over it and two under.
        height: parent.height
        color: Theme.badgeFg
        fontSize: Theme.badgeTextSize
        weight: Font.Bold
        // Measured on the ink, so the padding is the same 3px each side.
        tightWidth: true
    }
}
