import QtQuick
import qs.src.core

// A count or attention dot on an icon's top right corner, a white number on
// a disc that grows into a capsule rather than staying round, because "20"
// and "99" have to fit the same badge a "2" does.
//
// On the bar the disc is `clear`: its owner cuts the disc's shape out of the
// icon beneath (BadgedGlyph), so the figure sits on the pill's own glass like
// any other text on the bar. A disc painted to look like the glass read as a
// cloudy patch on the real thing. Off the bar (a notification card) the disc
// is solid (Theme.badgeBg): over the icon's own white strokes anything it let
// through came up under the digit and ate into its contrast.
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
    readonly property bool leaving: leave.running

    property string text: ""
    property bool dot: false
    property int dotSize: Theme.badgeDotSize
    property color fill: Theme.badgeBg(root)
    property bool clear: false
    // A dot is drawn in its icon's ink (Glyph.inkColor), so it lifts and
    // fades with the icon on press and while the popup is open.
    property color dotColor: Theme.barInk(root, Theme.fg, true)
    Behavior on dotColor {
        ColorAnimation { duration: Theme.fadeMs; easing.type: Easing.InOutQuad }
    }
    // A single digit fills the disc. Past that the badge becomes a capsule
    // with the same air at its ends.
    readonly property int pad: 2

    // What the count last was, for which way the next one rolls.
    property real was: 0
    onTextChanged: {
        const now = Number(text);
        label.countsDown = now < was;
        was = now;
    }

    // A dot that shows its count on hover (Settings.badgeDot) opens in two
    // steps. The pointer has to rest on the module a moment first
    // (Theme.badgePeekMs), so sweeping along the bar opens nothing. Then the
    // dot swells into the disc on the smooth spring, never running past,
    // taking the disc's colour in its first third (a clear one empties into
    // its gap), so it spends no time as a grey blob. Once the disc is nearly
    // open the figures roll up into it together, as a changing count rolls,
    // on the whole pixels where they will rest. Closing runs the other way:
    // the figures fade out quickly, then the disc shrinks to the dot. Under
    // Reduce motion the size changes in place and the figures fade in.
    //
    // Leaving always takes the figures away, whatever step it catches: one
    // that only shut the disc left a figure that had just started standing
    // on the dot.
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
    readonly property real tint: Math.max(0, Math.min(1, morph / 0.35))
    // How far open before the figures come: late enough that a two-digit
    // capsule has most of its width, early enough that they rise while the
    // disc is still opening rather than after it.
    readonly property real roomy: 0.7
    onMorphChanged: if (root._open && !root._legible && root.morph >= root.roomy)
        root._reveal()

    Component.onCompleted: {
        root._open = !root.dot;
        root._legible = !root.dot;
        label.opacity = root._legible ? 1 : 0;
        root._ready = true;
    }

    onDotChanged: {
        if (!root._ready)
            return;
        if (!root.dot) {
            // Caught on its way back, it turns round from where it is.
            if (root._open || root.morph > 0) {
                root._open = true;
                if (root.morph >= root.roomy)
                    root._reveal();
            } else {
                peek.restart();
            }
        } else {
            peek.stop();
            root._conceal();
        }
    }

    // The figures roll up from nothing; under Reduce motion they fade in.
    function _reveal(): void {
        hide.stop();
        if (root._legible && label.opacity > 0) {
            label.opacity = 1;
            return;
        }
        // Seen before the figures arrive, or they would swap in rather
        // than roll (RollingText rolls only what is on screen).
        label.countsDown = false;
        if (Theme.reduceMotion)
            show.start();
        else
            label.opacity = 1;
        root._legible = true;
    }
    // The figures go first, and the disc shuts once they are gone.
    function _conceal(): void {
        show.stop();
        if (label.opacity > 0) {
            hide.start();
        } else {
            root._legible = false;
            root._open = false;
        }
    }

    NumberAnimation {
        id: show
        target: label
        property: "opacity"
        from: 0
        to: 1
        duration: Theme.fadeMs
        easing.type: Easing.OutQuad
    }
    NumberAnimation {
        id: hide
        target: label
        property: "opacity"
        to: 0
        duration: Theme.fadeMs / 2
        easing.type: Easing.InQuad
        onFinished: {
            root._legible = false;
            if (root.dot)
                root._open = false;
        }
    }

    // A style change from settings is no hover: only a dot opening waits.
    Timer {
        id: peek
        interval: Theme.badgePeekMs
        onTriggered: root._open = true
    }

    // Where the count's own box will be, in this box's terms, while it is
    // opening or closing; its owner says, since it is the one moving it
    // (BadgedGlyph). The figures wait there rather than riding the disc.
    property point settle: Qt.point(0, 0)

    readonly property real countWidth: Math.max(Theme.badgeSize, Math.ceil(measure.implicitWidth) + pad * 2)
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
            // A clear count's dot fades out to the gap it sits in.
            color: root.clear ? Qt.rgba(root.dotColor.r, root.dotColor.g, root.dotColor.b, root.dotColor.a * (1 - root.tint))
                : Theme.mix(root.dotColor, root.fill, root.tint)

            RollingText {
                id: label
                visible: opacity > 0
                opacity: 0
                text: root._legible ? root.text : ""
                keepsPlaces: true
                columns: 3
                // As wide as the whole count before its figures arrive, and
                // they keep their places, so each one rolls straight up where
                // it will rest.
                width: measure.implicitWidth
                x: root.settle.x + (root.countWidth - width) / 2
                y: root.settle.y
                // An eight-row figure centred on its capitals in the ten-row disc:
                // a row over it and a row under.
                height: Theme.badgeSize
                color: Theme.badgeFg
                fontSize: Theme.badgeTextSize
                weight: Font.Bold
                // Measured on the ink, so the padding is the same 2px each side.
                tightWidth: true
            }
        }
    }

    // The disc is sized by the whole count, not by the figures showing:
    // they roll in after it has opened to hold them. After the disc, so
    // the disc stays the badge's first child.
    RollingText {
        id: measure
        visible: false
        columns: 3
        text: root.text
        height: Theme.badgeSize
        fontSize: Theme.badgeTextSize
        weight: Font.Bold
        tightWidth: true
    }
}
