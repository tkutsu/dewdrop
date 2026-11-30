import QtQuick
import qs.src.core
import qs.src.services

// The flat colour, in Settings > Appearance > Wallpaper while Monochrome is
// on: a swatch over its code, and a track each for hue, saturation and value.
// Dragging applies straight away; a colour picker that needed confirming
// would be worse than the folder above it.
Row {
    id: root

    property var setting: null

    // Hue 0..360, saturation and value 0..100. HSV rather than RGB because the
    // three questions it asks — which colour, how strong, how bright — are the
    // ones being answered, and each has a track that can be painted with its
    // own answer.
    property var hsv: [0, 100, 100]
    // A typed or pasted code is kept as written: the whole-number HSV the
    // sliders hold cannot carry every hex, and a code that came back changed
    // would not be the one pasted. Moving a slider lets it go.
    property string typed: ""
    readonly property string hex: root.typed || root.toHex(root.hsv)

    readonly property int swatchWidth: 56
    readonly property int labelWidth: 12
    readonly property int readoutWidth: 30
    readonly property int trackSpacing: 6
    readonly property int sliderWidth: Math.max(80, Math.min(260, root.width - root.swatchWidth - root.spacing - root.labelWidth - root.readoutWidth - root.trackSpacing * 2))

    spacing: 8

    // "#3a7", "3a7", "#33aa77" or "33AA77", as "#33aa77"; "" for anything else.
    function parseHex(s) {
        const m = String(s).trim().match(/^#?([0-9a-f]{3}|[0-9a-f]{6})$/i);
        if (!m)
            return "";
        const d = m[1].toLowerCase();
        return "#" + (d.length === 3 ? d.split("").map(c => c + c).join("") : d);
    }

    function setHex(s) {
        const hex = root.parseHex(s);
        if (!hex)
            return;
        root.adopted = true;
        root.hsv = root.fromHex(hex);
        root.typed = hex;
        Wallpaper.setColor(hex);
    }

    // Reading the HSV back out of a hex means letting the colour type do the
    // conversion, which needs somewhere typed `color` to put it.
    property color parsed: "#000000"

    function toHex(c) {
        // 360 and 0 are the same hue; the modulo is what keeps the far end of
        // the track from falling off the end of the range Qt.hsva accepts.
        const q = Qt.hsva((c[0] % 360) / 360, c[1] / 100, c[2] / 100, 1);
        return "#" + [q.r, q.g, q.b].map(v => ("0" + Math.round(v * 255).toString(16)).slice(-2)).join("");
    }

    function fromHex(s) {
        root.parsed = s;
        // Whole numbers on the way in as on the way out. hsvHue is -1 on a
        // grey, which is a hue no track has.
        return [Math.round(Math.max(0, root.parsed.hsvHue) * 360), Math.round(root.parsed.hsvSaturation * 100), Math.round(root.parsed.hsvValue * 100)];
    }

    // Showing up on a colour should find the tracks where they were left,
    // which the wallpaper itself records. Only until one is moved, though:
    // re-reading our own writes would round-trip a grey back through a hue it
    // does not have, and walk the markers away under the pointer.
    property bool adopted: false

    function adopt() {
        const hex = Wallpaper.color;
        if (root.adopted || !hex)
            return;
        root.adopted = true;
        root.hsv = root.fromHex(hex);
        // The code as saved, not as the rounded tracks would spell it.
        root.typed = hex;
    }

    function setChannel(i, v) {
        root.adopted = true;
        // A copy rather than hsv[i] = v: mutating in place leaves the property
        // pointing at the same array, so nothing bound to it re-evaluates.
        const next = root.hsv.slice();
        next[i] = v;
        root.hsv = next;
        root.typed = "";
        Wallpaper.setColor(root.toHex(next));
    }

    Component.onCompleted: root.adopt()

    Connections {
        target: Wallpaper

        function onColorChanged() {
            root.adopt();
        }
    }

    // The three tracks. Each paints the outcome of moving it from where the
    // other two are sitting, so the hue strip is the colours that would
    // actually land on screen rather than a stock rainbow.
    QtObject {
        id: tracks

        readonly property real h: (root.hsv[0] % 360) / 360
        readonly property real s: root.hsv[1] / 100
        readonly property real v: root.hsv[2] / 100

        property Gradient hue: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0 / 6
                color: Qt.hsva(0 / 6, tracks.s, tracks.v, 1)
            }
            GradientStop {
                position: 1 / 6
                color: Qt.hsva(1 / 6, tracks.s, tracks.v, 1)
            }
            GradientStop {
                position: 2 / 6
                color: Qt.hsva(2 / 6, tracks.s, tracks.v, 1)
            }
            GradientStop {
                position: 3 / 6
                color: Qt.hsva(3 / 6, tracks.s, tracks.v, 1)
            }
            GradientStop {
                position: 4 / 6
                color: Qt.hsva(4 / 6, tracks.s, tracks.v, 1)
            }
            GradientStop {
                position: 5 / 6
                color: Qt.hsva(5 / 6, tracks.s, tracks.v, 1)
            }
            // Hue 1 is out of the range Qt.hsva takes; the wrap back to red is
            // hue 0 again.
            GradientStop {
                position: 6 / 6
                color: Qt.hsva(0, tracks.s, tracks.v, 1)
            }
        }

        property Gradient sat: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: Qt.hsva(tracks.h, 0, tracks.v, 1)
            }
            GradientStop {
                position: 1
                color: Qt.hsva(tracks.h, 1, tracks.v, 1)
            }
        }

        property Gradient val: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: Qt.hsva(tracks.h, tracks.s, 0, 1)
            }
            GradientStop {
                position: 1
                color: Qt.hsva(tracks.h, tracks.s, 1, 1)
            }
        }
    }

    Column {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Rectangle {
            width: root.swatchWidth
            height: 42
            radius: Theme.selectionRadius
            color: root.hex
            border.width: 1
            border.color: Theme.outline
        }

        // The code itself, to copy out or paste or type a colour in.
        SettingField {
            width: root.swatchWidth
            pad: 4
            horizontalAlignment: TextInput.AlignHCenter
            setting: ({
                    title: "Wallpaper colour code",
                    get: () => root.hex,
                    set: text => root.setHex(text),
                    validate: text => root.parseHex(text) ? "" : "Not a colour code"
                })
        }
    }

    Column {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Repeater {
            // The gradients ride along in the model because they are the one
            // thing that genuinely differs per channel.
            model: [
                {
                    name: "H",
                    max: 360,
                    track: tracks.hue
                },
                {
                    name: "S",
                    max: 100,
                    track: tracks.sat
                },
                {
                    name: "V",
                    max: 100,
                    track: tracks.val
                }
            ]

            delegate: Row {
                id: channel

                required property var modelData
                required property int index

                spacing: root.trackSpacing

                PopupText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.labelWidth
                    text: channel.modelData.name
                }

                Slider {
                    name: "Wallpaper " + channel.modelData.name
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.sliderWidth
                    height: 14
                    trackGradient: channel.modelData.track
                    value: root.hsv[channel.index] / channel.modelData.max
                    wheelStep: 0.05
                    onMoved: v => root.setChannel(channel.index, Math.round(v * channel.modelData.max))
                }

                PopupText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.readoutWidth
                    horizontalAlignment: Text.AlignRight
                    text: root.hsv[channel.index]
                }
            }
        }
    }
}
