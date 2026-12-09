import QtQuick
import qs.src.core

// A mute, normalized volume slider and percentage, as wide as it is set.
//
// The mute is the speaker itself, struck through while the sound is off, a
// size up from the text so it reads as something to press rather than as
// the slider's label.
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

    // On the lists' grid (ChoiceRow): the speaker centred on the tick's
    // column, the track starting where the names do. A fixed box with the
    // glyph centred in it: the struck-out speaker is not the width of the
    // others, and must not shift anything when it comes or goes.
    Item {
        id: mute
        x: Theme.popupInset
        anchors.verticalCenter: parent.verticalCenter
        width: 18
        height: 22

        Glyph {
            anchors.centerIn: parent
            height: parent.height
            text: volumeRow.icon
            // 16, even, so the symbol font lands on the pixel grid.
            fontSize: 16
        }

        Accessible.role: Accessible.Button
        Accessible.name: (volumeRow.muted ? "Unmute " : "Mute ") + volumeRow.name.toLowerCase()
        Accessible.onPressAction: if (enabled && visible)
            volumeRow.muteTapped()
        readonly property var keyPress: () => volumeRow.muteTapped()

        TapHandler {
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: volumeRow.muteTapped()
        }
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
