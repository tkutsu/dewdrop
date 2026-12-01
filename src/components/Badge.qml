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
//
// Set `shown` rather than `visible` to have it come and go: it springs in
// from nothing, a count with a strong overshoot and a dot with half of it,
// since on five pixels a big one reads as a twitch; it scales down and fades
// out on the way, so its going reads as an answer rather than a blink. Not
// in the first seconds after a start, when every badge on the bar would pop
// at once. Under Reduce motion it only fades. `grow` is how far in it is,
// for a gap cut round it to follow.
Item {
    id: root

    property bool shown: true
    property real grow: shown ? 1 : 0
    visible: root.shown || root.grow > 0

    property bool _settled: false
    Timer {
        interval: 3000
        running: true
        onTriggered: root._settled = true
    }

    onShownChanged: {
        enter.stop();
        leave.stop();
        if (!root._settled) {
            root.grow = root.shown ? 1 : 0;
        } else if (root.shown) {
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
        duration: Theme.reduceMotion ? 150 : root.dot ? 300 : 420
        easing.type: Theme.reduceMotion ? Easing.Linear : Easing.OutBack
        easing.overshoot: root.dot ? 1.1 : 2.2
    }
    NumberAnimation {
        id: leave
        target: root
        property: "grow"
        to: 0
        duration: 160
        easing.type: Theme.reduceMotion ? Easing.Linear : Easing.InQuad
    }

    property alias text: label.text
    property bool dot: false
    property int dotSize: Theme.badgeDotSize
    property color fill: Theme.badgeBg(root)
    // A dot is drawn in its icon's ink (Glyph.inkColor), so it lifts and
    // fades with the icon on press and while the popup is open.
    property color dotColor: Theme.barInk(root, Theme.fg, true)
    Behavior on dotColor {
        ColorAnimation { duration: Theme.fadeMs; easing.type: Easing.InOutQuad }
    }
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

    // How far the dot has opened into the count: 0 a dot, 1 a count. A dot
    // that shows its count on hover (Settings.badgeDot) swells into the
    // disc on the snappy spring, taking the glass's colour as it goes, and
    // the figure comes up once there is room for it; it closes the same way.
    // Under Reduce motion it changes in place.
    property real morph: dot ? 0 : 1
    Behavior on morph {
        enabled: !Theme.reduceMotion
        SpringAnimation {
            spring: Theme.snappy.spring
            damping: Theme.snappy.damping
            epsilon: 0.002
        }
    }
    readonly property real _shut: Math.max(0, Math.min(1, morph))

    readonly property real countWidth: Math.max(Theme.badgeSize, Math.ceil(label.implicitWidth) + pad * 2)
    implicitWidth: dotSize + (countWidth - dotSize) * morph
    implicitHeight: dotSize + (Theme.badgeSize - dotSize) * morph

    Item {
        id: body
        anchors.fill: parent
        scale: Theme.reduceMotion ? 1 : Math.max(0, root.grow)
        opacity: Math.max(0, Math.min(1, root.grow))

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Theme.mix(root.dotColor, root.fill, root._shut)
        }

        RollingText {
            id: label
            visible: root.morph > 0
            opacity: Math.max(0, root._shut * 2 - 1)
            columns: 3
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            // An eight-row figure centred on its capitals in the twelve-row disc:
            // two rows over it and two under.
            height: Theme.badgeSize
            color: Theme.badgeFg
            fontSize: Theme.badgeTextSize
            weight: Font.Bold
            // Measured on the ink, so the padding is the same 3px each side.
            tightWidth: true
        }
    }
}
