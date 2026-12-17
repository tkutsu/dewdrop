import QtQuick
import QtQuick.Effects
import qs.src.core
import "RollingSpring.js" as Spring

// Roll a whole icon with RollingText's spring, scale and focus, including SVGs.
//
// On the bar it is the symbol's Replace: given a `kind`, only a change of
// kind rolls (muted, plugged in, switched on), and a change within one (the
// next volume step, a battery tenth) swaps in place, so a roll stays news.
// Striking the icon through, or lifting the slash off it, never rolls: the
// slash draws across it instead (Glyph.strike). Nor does a face that melts
// into the next (Glyph.melt), nor turning into a near twin (`twins`): the
// two faces dissolve where they stand.
Item {
    id: root

    property string text: ""
    property int fontSize: Theme.glyphSize
    property int inkSize: 0
    property color color: Theme.fg
    property bool animate: true
    // Passed through to both glyphs (Glyph.alternates, Glyph.nudge), and
    // sized as the glyph on show is: with alternates, the widest one's room.
    property var alternates: []
    property real nudge: 0
    // Glyph.shifts, given to both faces so each keeps its own.
    property var shifts: ({})
    // Glyph.turn and Glyph.turnsFromTop, for both faces.
    property real turn: 0
    property bool turnsFromTop: false
    // What the icon says, as against how it draws it; "" rolls every change.
    property string kind: ""
    property string shownKind: ""
    // Kinds drawn as one picture with a part changed (the box shut and
    // open, the bulb dim and lit): a change between two of them dissolves
    // in place (Theme.twinMs), since the faces already differ by just that
    // part and a roll would move what they share. Anything else rolls.
    property var twins: []
    // Changing face, by either: rolling over or dissolving.
    readonly property bool rolling: roll.running || fade.running
    readonly property bool fading: fade.running
    // Rolling, or about to: a change waits a tick for its kind, or a
    // moment for typing to stop, before it rolls.
    readonly property bool changing: rolling || rekeying.running || debounce.running
    property bool ready: false
    property string shown: ""
    property string was: ""
    property real s: 1.45
    // How far a dissolve has gone, 0 to 1.
    property real d: 1
    readonly property bool _rolls: roll.running
    readonly property real b: _rolls ? Spring.damped(s, 0.54, 1) : 1
    readonly property real g: _rolls ? Spring.damped(s, 1, 0.65) : 1
    readonly property real f: _rolls ? Spring.damped(s, 0.85, 0.74) : 1
    readonly property real o: _rolls ? Spring.damped(s, 1, 0.46) : 1
    readonly property real travel: -0.34 * metrics.height

    implicitWidth: now.implicitWidth
    readonly property real inkWidth: now.inkWidth
    readonly property real footX: now.x + now.footX
    implicitHeight: Theme.barHeight
    clip: true

    FontMetrics {
        id: metrics
        font.family: Theme.bodyFont
        font.pixelSize: root.fontSize
        font.weight: Theme.bodyWeight
    }

    // Hidden icons swap immediately; fresh mounts start still.
    function settle() {
        debounce.stop();
        roll.stop();
        fade.stop();
        root.shown = root.text;
        root.shownKind = root.kind;
        root.was = "";
    }

    // A Replace needs two icons: one turning up from nothing, or going to
    // it, comes and goes with whatever holds it instead. So does the first
    // kind a keyed icon is given, once what it shows is known.
    function change() {
        if (!root.ready || !root.animate || !root.visible || root.shown === "" || root.text === ""
                || (root.kind !== "" && root.shownKind === "")) {
            root.settle();
            return;
        }
        if (root.text === root.shown)
            return;
        // The same face struck through, or its slash lifted, says only
        // that: the slash draws across the face where it stands
        // (Glyph.strike) rather than the icon rolling for another. A pair
        // that melts changes shape in place too (Glyph.melt).
        if (Theme.strikeFace(root.text) === Theme.strikeFace(root.shown) || Theme.melts(root.shown, root.text)) {
            root.settle();
            return;
        }
        const twin = root.kind !== "" && root.twins.includes(root.kind) && root.twins.includes(root.shownKind);
        roll.stop();
        fade.stop();
        root.was = root.shown;
        root.shown = root.text;
        root.shownKind = root.kind;
        if (twin)
            fade.restart();
        else
            roll.restart();
    }

    // A keyed icon decides once both bindings have moved: the text and the
    // kind come off the same state, in no promised order.
    function rekey() {
        if (root.kind !== root.shownKind)
            root.change();
        else if (root.ready)
            // Into a roll under way, rather than stopping it.
            root.shown = root.text;
    }

    // Keep the current icon through short-lived inferred modes while typing.
    onKindChanged: rekeying.restart()
    onTextChanged: {
        if (kind !== "")
            rekeying.restart();
        else if (!ready || !animate || !visible)
            settle();
        else if (text === shown)
            debounce.stop();
        else
            debounce.restart();
    }
    onAnimateChanged: if (!animate) settle()
    onVisibleChanged: if (!visible) settle()
    Component.onCompleted: {
        root.settle();
        root.ready = true;
    }

    // Rather than Qt.callLater, which still calls an icon its Loader has
    // just destroyed (the weather's sky when the format changes).
    Timer {
        id: rekeying
        interval: 0
        onTriggered: root.rekey()
    }

    Timer {
        id: debounce
        interval: 150
        onTriggered: root.change()
    }

    NumberAnimation {
        id: roll
        target: root
        property: "s"
        from: 0
        to: 1.45
        duration: Theme.rollMs * 1.45
    }

    NumberAnimation {
        id: fade
        target: root
        property: "d"
        from: 0
        to: 1
        duration: Theme.twinMs
        easing.type: Easing.InOutQuad
    }

    Glyph {
        id: now
        width: root.width
        height: root.height
        text: root.shown
        fontSize: root.fontSize
        inkSize: root.inkSize
        alternates: root.alternates
        nudge: root.nudge
        shifts: root.shifts
        turn: root.turn
        turnsFromTop: root.turnsFromTop
        color: root.color
        y: -root.travel * (1 - root.b)
        scale: 0.4 + 0.6 * root.g
        opacity: root.fading ? Math.min(1, 2 * root.d) : root.g
        readonly property real blur: 1 - root.f
        layer.enabled: blur > 0.02
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: Math.ceil(0.04 * metrics.height * 2)
            blur: now.blur
        }
    }

    Glyph {
        id: old
        width: root.width
        height: root.height
        text: root.was
        fontSize: root.fontSize
        inkSize: root.inkSize
        alternates: root.alternates
        nudge: root.nudge
        shifts: root.shifts
        turn: root.turn
        turnsFromTop: root.turnsFromTop
        color: root.color
        visible: root.rolling
        y: root.fading ? 0 : root.travel * root.b
        scale: root.fading ? 1 : 1 - 0.6 * root.g
        opacity: root.fading ? Math.min(1, 2 * (1 - root.d)) : 1 - root.g
        layer.enabled: visible && !root.fading && root.o > 0.02
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: Math.ceil(0.04 * metrics.height * 2)
            blur: root.o
        }
    }
}
