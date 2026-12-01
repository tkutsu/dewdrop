pragma Singleton

import QtQuick
import Quickshell
import qs.src.core

// The press the bar's glass answers: one at a time, the last one made. Where
// it landed and the icon it landed on, in its window's pixels, and how far
// the glass has taken it: `lit` comes up at once and goes slowly, `pop` is a
// gel spring that runs past on the way back. Every piece of glass in that
// window reads this and draws the press if it landed on it (Liquid.qml): the
// glass lights from where the press landed.
//
// A press is made and let go by PressGlass, which every pressable icon in the
// bar has.
Singleton {
    id: root

    property Item item: null
    property var window: null
    property point at: Qt.point(0, 0)
    property bool down: false
    // Whether the button is still held. A quick click lets go before the
    // glass has lit or the spring has run, so the glass stays down for at
    // least `minHold`, until the bouncy spring first reaches the press
    // (Theme.foldLandMs), and lets go after that if the button is up by then.
    property bool held: false
    readonly property int minHold: Theme.foldLandMs

    // The icon went while held (a tray app quit mid-press): its release
    // never comes, and the glass would glow there until the next press.
    onItemChanged: if (!root.item) {
        root.held = false;
        root.down = false;
    }

    Timer {
        id: hold
        interval: root.minHold
        onTriggered: if (!root.held)
            root.down = false
    }

    // Under Reduce motion the glass still lights, but the icon does not shrink.
    readonly property bool pops: !Theme.reduceMotion
    readonly property real iconShrink: 0.08

    property real lit: down ? 1 : 0
    Behavior on lit {
        NumberAnimation {
            duration: root.down ? 80 : 450
            easing.type: root.down ? Easing.OutQuad : Easing.OutCubic
        }
    }
    property real pop: down ? 1 : 0
    Behavior on pop {
        SpringAnimation {
            spring: Theme.bouncy.spring
            damping: Theme.bouncy.damping
            epsilon: 0.002
        }
    }

    // A press on `icon`, landing `at` in its window's pixels.
    function press(icon: Item, at: point): void {
        const win = icon.QsWindow.window;
        if (!win)
            return;
        root.item = icon;
        root.window = win;
        root.at = at;
        root.held = true;
        root.down = true;
        hold.restart();
    }

    function release(icon: Item): void {
        if (icon !== root.item)
            return;
        root.held = false;
        if (!hold.running)
            root.down = false;
    }

    // The bar's ink brightens under the press while the glass is lit
    // (Theme.barInk).
    Binding {
        target: Theme
        property: "pressedInk"
        value: root.lit > 0 ? root.item : null
    }
    Binding {
        target: Theme
        property: "pressedLift"
        value: root.lit
    }

    // How far `icon` is pressed in: the press's spring if it is the icon
    // pressed last, otherwise nothing.
    function popOf(icon: Item): real {
        return root.pops && icon === root.item ? root.pop : 0;
    }
}
