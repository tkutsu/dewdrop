import QtQuick
import qs.src.core
import qs.src.services

// The keyboard layouts to switch between, the one in use ticked, and what the
// bar calls each at the right edge.
Popup {
    id: root

    readonly property int bodyWidth: Theme.popupWidth

    PopupHeader {
        width: root.bodyWidth
        title: "Keyboard"

        SettingsGear {
            page: "Bar"
            section: "Keyboard Layout"
        }
    }

    Column {
        Repeater {
            model: Keyboard.layouts

            delegate: ChoiceRow {
                id: row

                required property var modelData
                required property int index

                width: root.bodyWidth
                text: modelData.name
                current: row.index === Keyboard.index
                onTapped: Keyboard.select(row.index)

                PopupText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.short
                    color: Theme.label2
                    font.pixelSize: Theme.captionSize
                }
            }
        }
    }
}
