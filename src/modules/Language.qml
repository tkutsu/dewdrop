import QtQuick
import QtQuick.Layouts
import qs.src.core
import qs.src.components
import qs.src.services
import "../components/RollingSpring.js" as Spring

// custom/language: left click lists the layouts, right click and the wheel
// step through them.
BarItem {
    id: root
    name: "Keyboard layout"
    shows: Keyboard.short
    textPress: true
    tooltip: Keyboard.layout
    popup: LanguagePopup {}
    forceShown: showTimer.running || bounceDelay.running || bounce.running
    contentAnimating: bounce.running

    Connections {
        target: Keyboard

        function onSwitched() {
            const hidden = root.stowed;
            if (Settings.layoutChangeBounce) {
                showTimer.restart();
                // Let a hidden module unfold before its label leaves the line.
                if (hidden || bounceDelay.running)
                    bounceDelay.restart();
                else
                    bounce.restart();
            }
        }
    }

    Timer {
        id: showTimer
        interval: 3000
    }

    Timer {
        id: bounceDelay
        interval: Theme.foldLandMs
        onTriggered: bounce.restart()
    }

    Bounce {
        id: bounce
        loops: 1
        periodMs: Math.ceil(flightMs)
    }

    // With layoutCapsLock, Caps Lock on shows the shift mark in the label's
    // room and at its capitals' height, so the module keeps its size. The
    // two roll over as the key is pressed, with RollingGlyph's spring: a
    // word and a glyph, which one RollingGlyph cannot hold.
    Item {
        id: face
        readonly property bool capitals: Settings.layoutCapsLock && Keyboard.capsLock

        Layout.fillHeight: true
        implicitWidth: label.implicitWidth
        transform: Translate { y: bounce.offset }
        opacity: bounce.fade
        clip: rolling

        property real s: 1.45
        readonly property bool rolling: roll.running
        readonly property real b: rolling ? Spring.damped(s, 0.54, 1) : 1
        readonly property real g: rolling ? Spring.damped(s, 1, 0.65) : 1
        readonly property real travel: -0.34 * Theme.languageTextSize * 1.2

        onCapitalsChanged: if (root.visible && !Theme.reduceMotion)
            roll.restart()

        NumberAnimation {
            id: roll
            target: face
            property: "s"
            from: 0
            to: 1.45
            duration: Theme.rollMs * 1.45
        }

        BarText {
            id: label
            readonly property bool arriving: !face.capitals
            height: parent.height
            text: Keyboard.short
            fontSize: Theme.languageTextSize
            opacity: arriving ? face.g : 1 - face.g
            scale: arriving ? 0.4 + 0.6 * face.g : 1 - 0.6 * face.g
            y: arriving ? -face.travel * (1 - face.b) : face.travel * face.b
            // Two capitals in a row of glyphs: centred on their ink like the
            // glyphs, not on a cap height the glyphs do not have.
            opticalCentre: true
        }

        Glyph {
            id: shiftMark
            readonly property bool arriving: face.capitals
            x: Math.round((parent.width - width) / 2)
            // The row's height, as the label has: a Glyph's own default is
            // the pill's, which centred the mark above the label's middle.
            height: parent.height
            visible: opacity > 0
            opacity: arriving ? face.g : 1 - face.g
            scale: arriving ? 0.4 + 0.6 * face.g : 1 - 0.6 * face.g
            y: arriving ? -face.travel * (1 - face.b) : face.travel * face.b
            text: Theme.glyph.capsLock
            inkSize: label.inked ? label.inked.bottom - label.inked.top + 1 : Math.round(Theme.languageTextSize * 0.73)
        }
    }

    actions: ({
            [Qt.RightButton]: () => Keyboard.next()
        })

    scrolls: true
    Accessible.onScrollUpAction: scrollUp()
    Accessible.onScrollDownAction: scrollDown()
    onScrollUp: Keyboard.next()
    onScrollDown: Keyboard.prev()
}
