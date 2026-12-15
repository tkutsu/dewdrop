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
// at once. `grow` is how far in it is, for a gap cut round it to follow.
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
            enter.from = 0;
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
        duration: root.dot ? 300 : 420
        easing.type: Easing.OutBack
        easing.overshoot: root.dot ? 1.1 : 2.2
    }
    NumberAnimation {
        id: leave
        target: root
        property: "grow"
        to: 0
        duration: 160
        easing.type: Easing.InQuad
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

    // A dot that shows its count on hover (Settings.badgeDot) turns into it
    // in one move: the dot and the gap round it swell to the count's disc
    // while the dot pinches into the figures, one solid shape all the way
    // (badge.frag): crossfaded, they were read through a grey disc. The
    // pointer has to rest on the module a moment first (Theme.badgePeekMs),
    // so sweeping along the bar opens nothing. Leaving runs the same move
    // back from wherever it is.
    //
    // `morph` is how far open it is: 0 a dot, 1 a count. Size, gap and
    // shape read it, so none can be left behind by another.
    property bool _open: false
    property bool _ready: false
    property real morph: _open ? 1 : 0
    Behavior on morph {
        enabled: root._ready
        SpringAnimation {
            spring: Theme.smooth.spring
            damping: Theme.smooth.damping
            epsilon: 0.002
        }
    }

    readonly property bool morphing: morph > 0 && morph < 1

    Component.onCompleted: {
        root._open = !root.dot;
        root._ready = true;
    }

    onDotChanged: {
        if (!root._ready)
            return;
        if (root.dot) {
            peek.stop();
            root._open = false;
        } else if (root.morph > 0) {
            // Caught on its way back, it turns round from where it is.
            root._open = true;
        } else {
            peek.restart();
        }
    }

    Timer {
        id: peek
        interval: Theme.badgePeekMs
        onTriggered: root._open = true
    }

    readonly property real countWidth: Math.max(Theme.badgeSize, Math.ceil(label.implicitWidth) + pad * 2)
    implicitWidth: dotSize + (countWidth - dotSize) * morph
    implicitHeight: dotSize + (Theme.badgeSize - dotSize) * morph

    Item {
        id: body
        anchors.fill: parent
        scale: Math.max(0, root.grow)
        opacity: Math.max(0, Math.min(1, root.grow))

        Rectangle {
            anchors.fill: parent
            visible: !root.morphing
            radius: height / 2
            color: root.morph < 1 ? root.dotColor : root.clear ? "transparent" : root.fill
        }

        // The count's box with room for the shape to swell past it, in the
        // middle of the disc. While the badge opens or closes it is drawn
        // as the dot and the figures in one.
        Item {
            id: face
            readonly property int room: 4
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2
            width: root.countWidth + room * 2
            height: Theme.badgeSize + room * 2
            visible: root.morph > 0

            layer.enabled: root.morphing
            layer.smooth: true
            // Finer than the screen: figures this small go soft and dim when
            // they are scaled and cut from a texture of their own size.
            layer.textureSize: Qt.size(width * 4, height * 4)
            layer.effect: ShaderEffect {
                readonly property real morph: root.morph
                readonly property real zoom: root.width / root.countWidth
                readonly property size span: Qt.size(width, height)
                readonly property size disc: Qt.size(root.width, root.height)
                readonly property color ink: Theme.mix(root.dotColor, Theme.badgeFg, root.morph)
                fragmentShader: Qt.resolvedUrl("../../assets/shaders/badge.frag.qsb")
            }

            // An eight-row figure centred on its capitals in the ten-row
            // disc: a row over it and a row under.
            RollingText {
                id: label
                x: (face.width - width) / 2
                y: face.room
                text: root.text
                keepsPlaces: true
                columns: 3
                height: Theme.badgeSize
                color: Theme.badgeFg
                fontSize: Theme.badgeTextSize
                weight: Font.Bold
                // Measured on the ink, so the padding is the same 2px each side.
                tightWidth: true
            }
        }
    }
}
