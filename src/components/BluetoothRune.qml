import QtQuick
import qs.src.core

// The Bluetooth rune, with a dot drawn either side of it while a device is
// connected. The font's connected rune is a second glyph, so connecting
// could only dissolve the whole icon into its twin; drawn, the rune stands
// still and the dots spring in on the snappy spring, the left one first,
// and go the same way.
//
// Scaled as one icon (ModuleIconScale), as BadgedGlyph is with its badge,
// so the dots shrink and sink with the rune rather than each about itself.
Item {
    id: root
    transform: ModuleIconScale { icon: root }

    property bool on: true
    property bool connected: false
    property int fontSize: Theme.trayGlyphSize

    // Room for the font's connected rune, as before the dots were drawn,
    // so the modules beside it stand where they did.
    implicitWidth: rune.implicitWidth
    implicitHeight: Theme.barHeight
    readonly property real footX: rune.x + rune.footX
    readonly property bool changing: rune.changing

    RollingGlyph {
        id: rune
        height: root.height
        text: root.on ? Theme.glyph.bluetooth : Theme.glyph.bluetoothOff
        kind: text
        alternates: [Theme.glyph.bluetooth, Theme.glyph.bluetoothOff, Theme.glyph.bluetoothConnected]
        fontSize: root.fontSize
    }

    // Rhombi 5px corner to corner at the height of the crossing, each the
    // same air clear of the rune's ink. Drawn, the arms reach a pixel further
    // left of the spine than the arrowheads do right, so the pair centres on
    // the ink a pixel left of the spine. Their middles sit on pixel centres
    // so the four points land on whole pixels; off them, a rhombus this
    // small blurs into a round dot.
    readonly property real diagonal: 5
    readonly property real middle: Math.floor(rune.width / 2) - 0.5
    readonly property real waist: Math.round(height / 2) - 0.5
    readonly property real reach: 6

    Repeater {
        model: [-1, 1]

        Rectangle {
            id: dot
            required property int modelData
            required property int index
            property real k: root.connected ? 1 : 0
            property bool _springs: false

            width: root.diagonal / Math.SQRT2
            height: width
            rotation: 45
            antialiasing: true
            color: Theme.barInk(dot, Theme.fg, true)
            x: root.middle + modelData * root.reach - width / 2
            y: root.waist - height / 2
            scale: k
            opacity: Math.min(1, k * 1.6)
            visible: k > 0

            // A fresh mount or a hidden icon starts where it rests.
            Component.onCompleted: _springs = true
            Behavior on k {
                enabled: dot._springs && root.visible
                SequentialAnimation {
                    PauseAnimation {
                        duration: 70 * dot.index
                    }
                    SpringAnimation {
                        spring: Theme.snappy.spring
                        damping: Theme.snappy.damping
                        epsilon: 0.001
                    }
                }
            }
        }
    }
}
