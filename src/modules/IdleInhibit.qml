import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.src.core
import qs.src.services
import qs.src.components

// idle_inhibitor. Native wayland protocol, so unlike every other module here
// there is no process behind it at all.
BarItem {
    id: root
    name: "Caffeine"

    readonly property bool active: Caffeine.active
    // What the cup shows: on at once, but off only once its coffee has
    // drained, so a switch off empties the cup before it rolls away.
    readonly property bool cupOn: active || cup.poured > 0

    tooltip: !active ? "Caffeine off" : Caffeine.endsAt ? `Caffeine on until ${Caffeine.endsAt}` : "Caffeine on"
    popup: CaffeinePopup {}
    // Only worth a place on the bar while it is holding the screen awake.
    quiet: !cupOn
    // Hidden, there is nothing to watch drain.
    onVisibleChanged: if (!visible && cup.poured > cup.target) cup.poured = cup.target

    // A pixel less air on the left than the row gives (user's call).
    trimLeft: 1

    // Bound rather than read once: the bar's window does not exist yet when
    // this item completes. One per bar is harmless; any of them holds it.
    IdleInhibitor {
        enabled: root.active
        window: QsWindow.window
    }

    // The cup rolls in and out as it is switched, and holds coffee while on:
    // full for a turn with no end, and going down a row at a time as a timed
    // one runs out, the way the thermometer holds its reading. The coffee is
    // the solid cup cut at its level over the outline, the font's own two
    // drawings of the one cup, so it fills to their pixel without measuring.
    RollingGlyph {
        id: cup
        Layout.fillHeight: true
        text: root.cupOn ? Theme.glyph.idleOn : Theme.glyph.idleOff
        kind: root.cupOn ? "on" : "off"
        alternates: [Theme.glyph.idleOn, Theme.glyph.idleOff]
        fontSize: Theme.glyphSizeLarge

        // The straight rows inside the cup, under a row of headroom below the
        // rim: four steps. The curved row under them fills with any coffee
        // at all, since on its own it reads as a heavier base, not a sip.
        readonly property int rows: 4
        readonly property int target: root.active ? Math.max(1, Math.ceil(Caffeine.left * rows)) : 0
        // What is drawn: it pours up to the target a row at a time once the
        // cup is in and still. A switch off drains it the same way before
        // the cup rolls; a turn running out drops at once, a row in minutes.
        property int poured: 0
        onTargetChanged: if (Theme.reduceMotion || target < poured && (root.active || !root.visible)) poured = target

        readonly property var ink: Ink.boundsOf(Ink.keyOf(Theme.glyphFont, Font.Normal, fontSize, Theme.glyph.idleOn))
        // The base's inside row, under the ink's top: the rim is two rows,
        // and the cup's inside six below it.
        readonly property int floor: ink ? Math.ceil((height - (ink.bottom - ink.top + 1)) / 2) + 8 : 0

        Timer {
            interval: 55
            repeat: true
            running: cup.poured !== cup.target && !cup.rolling && root.visible
            onTriggered: cup.poured = Theme.reduceMotion ? cup.target : cup.poured + Math.sign(cup.target - cup.poured)
        }

        Item {
            y: cup.floor - cup.poured - 1
            width: cup.width
            height: cup.poured + 1
            visible: cup.ink !== null && cup.poured > 0 && cup.shownKind === "on" && !cup.rolling
            clip: true

            Glyph {
                y: -parent.y
                width: cup.width
                height: cup.height
                text: Theme.glyph.idleFull
                alternates: cup.alternates
                fontSize: cup.fontSize
            }
        }
    }

    // Left is the popup (BarItem.popupButton); right flips it.
    actions: ({
            [Qt.RightButton]: () => Caffeine.toggle()
        })
}
