import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.src.core
import qs.src.services

// What the audio module's tooltip could not be, and what pavucontrol was
// opened for: a volume the pointer can grab, which output is playing, one for
// each app that is making a sound, and the input. Laid out top to
// bottom: the output volume and devices under the title, then apps and input.
Popup {
    id: root

    // Without a tracker a node's volume and description stay empty; the
    // service only tracks the default output. These are only worth keeping
    // bound while there is a popup to show them.
    PwObjectTracker {
        objects: Audio.sinks.concat(Audio.outStreams, Audio.sources)
    }

    readonly property int bodyWidth: Theme.popupWidth

    PopupHeader {
        width: root.bodyWidth
        title: "Sound"

        // The output's mute, for the whole popup: an option, so the fill
        // says it is on and the word stays put.
        PopupButton {
            anchors.verticalCenter: parent.verticalCenter
            framed: true
            label: "Mute"
            glyph: Theme.glyph.audioOff
            name: Audio.muted ? "Unmute output" : "Mute output"
            lit: Audio.muted
            live: Audio.connected
            onTapped: Audio.toggleMute()
        }

        SettingsGear {
            page: "Media & System"
            section: "Sound"
        }
    }

    // The wheel moves whichever volume is under the pointer: an app's over
    // its row, the output's anywhere else, in Audio's five-percent steps:
    // up is louder, the same as the bar's vertical indicator. A gap
    // between parts counts as the one below it, and the Input heading carries the mic, so
    // the wheel over it moves the input. Accumulated
    // the same way BarItem does it, so a touchpad's fractions add up to notches
    // instead of each one being a step. A MouseArea under the contents rather
    // than a WheelHandler, which never saw a wheel event in here; taking no
    // buttons leaves clicks and drags to the slider on top of it.
    MouseArea {
        property real acc: 0

        width: content.width
        height: content.height
        acceptedButtons: Qt.NoButton

        onWheel: function (wheel) {
            // The app rows and the input section carry their nodes; the
            // outputs and master don't.
            const row = content.childAt(0, wheel.y) ?? content.childAt(0, wheel.y + content.spacing);
            const nodes = row?.nodes ?? [];
            const step = up => nodes.length > 0 ? Audio.stepNodes(nodes, up) : Audio.step(up);
            acc += wheel.angleDelta.y;
            while (acc >= 120) {
                acc -= 120;
                step(true);
            }
            while (acc <= -120) {
                acc += 120;
                step(false);
            }
        }

        Column {
            id: content
            spacing: Theme.popupSpacing

            VolumeRow {
                id: master
                width: root.bodyWidth
                icon: Audio.icon
                muted: Audio.muted
                volume: Audio.volume
                onMoved: value => Audio.setVolume(value)
                onMuteTapped: Audio.toggleMute()
            }

            PopupNote {
                width: root.bodyWidth
                visible: Audio.availableSinks.length === 0
                text: "No audio output"
            }

            Column {
                Repeater {
                    model: ScriptModel {
                        // Keep the selected device directly under its volume.
                        values: Audio.availableSinks.slice().sort((a, b) => Number(b === Audio.sink) - Number(a === Audio.sink))
                    }

                    delegate: ChoiceRow {
                        id: output

                        required property var modelData

                        width: root.bodyWidth
                        text: Audio.deviceName(modelData)
                        current: modelData === Audio.sink
                        onTapped: Audio.setDefault(output.modelData)
                    }
                }
            }

            PopupSection {
                visible: Audio.streams.length > 0
                width: root.bodyWidth
                title: "Apps"
            }

            // A row an app, or a stream where the app is a browser or the
            // grouping is off (Audio.appKey).
            Repeater {
                model: ScriptModel {
                    values: Audio.apps
                }

                delegate: Column {
                    id: app

                    required property string modelData
                    required property int index
                    readonly property var nodes: Audio.appStreams(modelData)
                    readonly property string name: Audio.rowName(nodes)
                    readonly property int volume: Audio.groupVolume(nodes)
                    readonly property bool muted: Audio.groupMuted(nodes)

                    // Air between one app and the next, so each name stays
                    // with its own slider; the first sits under the heading.
                    topPadding: index > 0 ? 6 : 0
                    spacing: 2

                    PopupText {
                        width: root.bodyWidth
                        leftPadding: 32
                        elide: Text.ElideRight
                        text: app.name
                        color: Theme.label2
                        font.pixelSize: Theme.captionSize
                    }

                    // The button is the app's mute, the way the bar's is
                    // the output's: struck through while it is silenced.
                    VolumeRow {
                        width: root.bodyWidth
                        name: app.name
                        icon: Audio.level(app.volume, app.muted)
                        muted: app.muted
                        volume: app.volume
                        onMoved: value => Audio.setGroupVolume(app.nodes, value)
                        onMuteTapped: Audio.setGroupMuted(app.nodes, !app.muted)
                    }
                }
            }

            // The input, laid out as the output is: the microphones to
            // choose from, then its level, the
            // mic glyph its mute. Each part carries the source as its node,
            // so the wheel over any of it moves the mic.
            PopupSection {
                readonly property var nodes: Audio.source ? [Audio.source] : []
                visible: Audio.availableSources.length > 0
                width: root.bodyWidth
                title: "Input"
            }

            Column {
                readonly property var nodes: Audio.source ? [Audio.source] : []
                visible: Audio.availableSources.length > 0

                Repeater {
                    model: ScriptModel {
                        values: Audio.availableSources
                    }

                    delegate: ChoiceRow {
                        id: input

                        required property var modelData

                        width: root.bodyWidth
                        text: Audio.deviceName(modelData)
                        current: modelData === Audio.source
                        onTapped: Audio.setDefaultSource(input.modelData)
                    }
                }
            }

            VolumeRow {
                readonly property var nodes: Audio.source ? [Audio.source] : []
                visible: Audio.source !== null && Audio.availableSources.includes(Audio.source)
                width: root.bodyWidth
                name: "Microphone"
                icon: Audio.micMuted ? Theme.glyph.micMuted : Theme.glyph.mic
                muted: Audio.micMuted
                volume: Audio.micVolume
                onMoved: value => {
                    if (Audio.source?.audio)
                        Audio.source.audio.volume = value;
                }
                onMuteTapped: Audio.toggleMic()
            }
        }
    }

}
