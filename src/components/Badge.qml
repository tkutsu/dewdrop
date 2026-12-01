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

    // A dot that shows its count on hover (Settings.badgeDot) opens as a
    // container revealing what it holds, the shape first and the figure
    // after. The pointer has to rest on the module a moment first
    // (Theme.badgePeekMs), so sweeping along the bar opens nothing. The dot
    // then swells into the disc on the smooth spring, never running past,
    // and takes the glass's colour in its first third, so it spends no time
    // as a grey blob over the icon. Once it is nearly open the figure fades
    // in over fadeMs, still, on the whole pixels where it will rest.
    // Closing runs the other way: the figure fades
    // out quickly, then the disc shrinks back to the dot. Under Reduce
    // motion the shape changes in place and only the figure fades.
    //
    // `morph` is how far open it is: 0 a dot, 1 a count.
    property bool _open: false
    property bool _legible: false
    property bool _ready: false
    property real morph: _open ? 1 : 0
    Behavior on morph {
        enabled: root._ready && !Theme.reduceMotion
        SpringAnimation {
            spring: Theme.smooth.spring
            damping: Theme.smooth.damping
            epsilon: 0.002
        }
    }
    readonly property real _tint: Math.max(0, Math.min(1, morph / 0.35))
    // How far open before the figure starts to show: late enough that a
    // two-digit capsule has nearly its width, so no figure is seen cut by
    // its own disc.
    readonly property real roomy: 0.85
    onMorphChanged: if (root._open && root.morph >= root.roomy)
        root._legible = true

    Component.onCompleted: {
        root._open = !root.dot;
        root._legible = !root.dot;
        root._ready = true;
    }

    onDotChanged: {
        if (!root._ready)
            return;
        if (!root.dot) {
            if (root._open)
                root._legible = root.morph >= root.roomy;
            else
                peek.restart();
        } else {
            peek.stop();
            if (label.opacity > 0)
                root._legible = false;
            else
                root._close();
        }
    }
    // The figure goes before the disc closes over where it was.
    function _close(): void {
        root._legible = false;
        root._open = false;
    }

    // A style change from settings is no hover: only a dot opening waits.
    Timer {
        id: peek
        interval: Theme.badgePeekMs
        onTriggered: root._open = true
    }

    // Where the count's own box will be, in this box's terms, while it is
    // opening or closing; its owner says, since it is the one moving it
    // (BadgedGlyph). The figure waits there rather than riding the disc.
    property point settle: Qt.point(0, 0)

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
            color: Theme.mix(root.dotColor, root.fill, root._tint)

            RollingText {
                id: label
                visible: opacity > 0
                opacity: root._legible ? 1 : 0
                onOpacityChanged: if (opacity === 0 && root.dot && root._open)
                    root._close()
                Behavior on opacity {
                    enabled: root._ready
                    NumberAnimation {
                        duration: root._legible ? Theme.fadeMs : Theme.fadeMs / 2
                        easing.type: root._legible ? Easing.OutQuad : Easing.InQuad
                    }
                }
                columns: 3
                x: root.settle.x + (root.countWidth - width) / 2
                y: root.settle.y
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
}
