import QtQuick
import qs.src.core

// A mute button, normalized volume slider and percentage, as wide as it is set.
//
// The mute is a round button, the way Control Center draws a toggle: filled
// while the sound is off, with the speaker struck through. A bare glyph read
// as a label for the slider rather than a control.
Item {
    id: volumeRow

    property string icon
    property int volume
    property bool muted: false
    property string name: "Output"
    property alias wheelStep: slider.wheelStep
    property alias wheelSnap: slider.wheelSnap
    signal moved(real value)
    signal muteTapped

    implicitHeight: 22

    // On the lists' grid (ChoiceRow): the button centred on the tick's
    // column, the track starting where the names do.
    PopupButton {
        id: mute
        x: Theme.popupInset + 9 - width / 2
        anchors.verticalCenter: parent.verticalCenter
        width: 22
        height: 22
        framed: true
        round: true
        lit: volumeRow.muted
        glyph: volumeRow.icon
        glyphSize: Theme.popupTextSize
        name: (volumeRow.muted ? "Unmute " : "Mute ") + volumeRow.name.toLowerCase()
        onTapped: volumeRow.muteTapped()
    }

    Slider {
        id: slider
        x: 32
        anchors.verticalCenter: parent.verticalCenter
        width: readout.x - 12 - x
        name: volumeRow.name + " volume"
        value: volumeRow.volume / 100
        // PipeWire takes the change directly — no pamixer round trip,
        // so the track keeps up with the drag.
        onMoved: value => volumeRow.moved(value)
    }

    PopupText {
        id: readout
        anchors.right: parent.right
        anchors.rightMargin: Theme.popupInset
        anchors.verticalCenter: parent.verticalCenter
        width: 34
        horizontalAlignment: Text.AlignRight
        text: volumeRow.volume + "%"
    }
}
