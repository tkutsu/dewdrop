import QtQuick
import QtQuick.Layouts
import qs.src.core
import qs.src.components
import qs.src.services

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
    // room and at its capitals' height, so the module keeps its size.
    Item {
        id: face
        readonly property bool capitals: Settings.layoutCapsLock && Keyboard.capsLock

        Layout.fillHeight: true
        implicitWidth: label.implicitWidth
        transform: Translate { y: bounce.offset }
        opacity: bounce.fade

        BarText {
            id: label
            height: parent.height
            text: Keyboard.short
            fontSize: Theme.languageTextSize
            opacity: parent.capitals ? 0 : 1
            // Two capitals in a row of glyphs: centred on their ink like the
            // glyphs, not on a cap height the glyphs do not have.
            opticalCentre: true
        }

        Glyph {
            id: shiftMark
            x: Math.round((parent.width - width) / 2)
            visible: parent.capitals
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
