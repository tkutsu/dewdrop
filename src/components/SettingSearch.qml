import QtQuick
import qs.src.core

// A search field over the rows of its section, filtering them as you type:
// the sidebar's field, magnifier and all, with the clear button a search
// field shows once there is something to clear. Escape clears it too, and
// with nothing to clear is left to the window (which closes on it).
//
// What it filters is the page's: `set` takes the text on every keystroke.
Rectangle {
    id: root

    property var setting: null
    // How the settings window's keys know it (SettingsMenu.pageKey).
    readonly property bool searchField: true

    implicitWidth: 240
    implicitHeight: 26
    radius: Theme.selectionRadius
    color: Theme.well
    border.width: Theme.pillBorder
    border.color: input.activeFocus ? Theme.outline : "transparent"

    // The settings window's keys (SettingsMenu.qml) hand it the typing.
    function keyFocus(): void {
        input.forceActiveFocus();
        input.selectAll();
    }

    Glyph {
        x: Theme.popupInset
        height: parent.height
        text: Theme.glyph.launcher
        fontSize: Theme.captionSize
        color: Theme.label2
    }

    TextInput {
        id: input
        Accessible.name: root.setting?.placeholder ?? "Search"

        anchors.fill: parent
        anchors.leftMargin: 26
        anchors.rightMargin: clear.visible ? clear.width + 4 : 8
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: Theme.fg
        selectionColor: Theme.textSelection
        selectedTextColor: Theme.fg
        cursorDelegate: TextCaret { textInput: input }
        selectByMouse: true
        font.family: Theme.bodyFont
        font.pixelSize: Theme.popupTextSize

        // Follows the query wherever it is cleared from (a page change).
        readonly property string stored: String(root.setting?.get() ?? "")
        onStoredChanged: if (text !== stored)
            text = stored
        Component.onCompleted: text = stored
        onTextEdited: root.setting.set(text)

        Keys.onEscapePressed: function (event) {
            event.accepted = text !== "";
            if (event.accepted)
                root.setting.set("");
        }

        TextMenu { frame: root }

        PopupText {
            anchors.verticalCenter: parent.verticalCenter
            visible: !input.text
            text: root.setting?.placeholder ?? "Search"
            color: Theme.label3
        }
    }

    Item {
        id: clear
        Accessible.role: Accessible.Button
        Accessible.name: "Clear"
        Accessible.onPressAction: root.setting.set("")

        anchors.right: parent.right
        width: parent.height
        height: parent.height
        visible: input.text !== ""

        Glyph {
            anchors.centerIn: parent
            height: parent.height
            text: Theme.glyph.clearField
            fontSize: Theme.captionSize
            color: clearHover.hovered ? Theme.label2 : Theme.label3
        }

        HoverHandler {
            id: clearHover
            cursorShape: Qt.ArrowCursor
        }

        // Cleared, the field keeps the focus for the next try.
        TapHandler {
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: {
                root.setting.set("");
                input.forceActiveFocus();
            }
        }
    }
}
