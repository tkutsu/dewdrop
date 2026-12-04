import QtQuick
import qs.src.core

// One setting in the settings window: what it is on the left, a line or two
// on what it does under that, and its control on the right.
//
// A setting is a plain object, which is all a page has to write to add one:
//
//   type      "toggle", "choice", "dropdown", "slider", "text", "list",
//             "shortcuts" or "search"; "info" for words alone. ("notice", a caution
//             card above a setting, is SettingNotice's.)
//   title     its name; empty for a full-width control that needs none
//   text      what it does, optional
//   tooltip   extra help shown on info-icon hover, optional
//   needs     { feature, programs }: what it is missing, with an Install
//             link, shown under the text while one is (NeedsNote); optional
//   icon      an icon name or path, or glyph, a Theme.glyph value; optional
//   get, set  read and write the value, wherever it lives (Settings,
//             DrawerPins, ...). `get` is read in a binding, so whatever it
//             reads keeps the control current.
//
// and, by type:
//
//   choice, dropdown    options: [{ value, label }]; a choice of more than
//             three, or with a long label, is drawn as a dropdown
//   slider    from, to, step, and format(value) for the readout
//   text      placeholder, optional fieldWidth,
//             optional validate(value): an error message or an empty string
//   list      placeholder, validate(value): an error message or an empty string
//             optional getTitle(value), setTitle(value, title) for named entries
//   shortcuts [{ key, name, url }], with one character per key or a blank default
//   search    placeholder; a field over its section's rows, with no title,
//             whose `set` takes every keystroke
//   wallpapers, framing, colour
//             the wallpaper's thumbnails, its parallax framing and its flat
//             colour, which read and write services/Wallpaper themselves
//
// A new kind of control is one file beside this one, taking `setting`, and
// one line in `controls` below. A toggle row answers to a click anywhere on
// it, the way a list of ticks does.
Item {
    id: root

    required property var setting
    enabled: root.setting.enabled ?? true
    opacity: enabled ? 1 : 0.45

    Accessible.role: Accessible.CheckBox
    Accessible.name: root.setting.title
    Accessible.ignored: root.setting.type !== "toggle"
    Accessible.checked: root.setting.type === "toggle" && root.setting.get() === true
    Accessible.onPressAction: if (root.setting.type === "toggle" && root.enabled && root.visible)
        root.setting.set(!root.setting.get())
    Accessible.onToggleAction: if (root.setting.type === "toggle" && root.enabled && root.visible)
        root.setting.set(!root.setting.get())

    readonly property var controls: ({
            toggle: "SettingSwitch.qml",
            choice: "SettingChoice.qml",
            dropdown: "SettingDropdown.qml",
            slider: "SettingSlider.qml",
            text: "SettingField.qml",
            list: "SettingList.qml",
            shortcuts: "SettingShortcuts.qml",
            search: "SettingSearch.qml",
            wallpapers: "WallpaperGrid.qml",
            framing: "WallpaperFraming.qml",
            colour: "WallpaperColour.qml"
        })

    // Up to three short options sit side by side in a capsule; more, or
    // longer, go behind a pop-up button.
    function fitsCapsule(options: var): bool {
        return options.length <= 3 && options.every(option => String(option.label).length <= 8);
    }
    readonly property string kind: root.setting.type === "choice" && !root.fitsCapsule(root.setting.options) ? "dropdown" : root.setting.type
    onKindChanged: control.load()

    // A field's refusal takes the place of the line on what it does.
    readonly property string trouble: control.item?.trouble ?? ""
    readonly property string note: root.trouble || (root.setting.text ?? "")

    readonly property bool hasMark: !!(root.setting.icon || root.setting.glyph)
    readonly property int lead: root.hasMark ? 32 : Theme.popupInset
    // Under their words and as wide as the row, rather than beside them.
    readonly property bool listControl: ["list", "shortcuts", "search", "wallpapers", "framing", "colour"].includes(root.kind)
    readonly property bool stacked: root.listControl || control.implicitWidth > (root.width - root.lead - 24) / 2

    // Words above a stacked control, when it has any.
    readonly property int wordsRoom: words.implicitHeight > 0 ? words.implicitHeight + 8 : 0

    implicitHeight: Math.max(28, words.implicitHeight + (root.note || needs.visible ? 12 : 8),
        root.stacked ? root.wordsRoom + control.height + 12 : control.height + 12)

    Rectangle {
        anchors.fill: parent
        radius: Theme.selectionRadius
        color: hover.hovered ? Theme.selection : "transparent"
        visible: root.setting.type === "toggle"
    }

    HoverHandler {
        id: hover
    }

    HoverPopup {
        anchorItem: info
        anchorHeight: info.height
        hovered: infoHover.containsMouse && root.visible && root.enabled
        text: root.setting.tooltip ?? ""
        // Settings help sits over other text, so its fill must hide what is behind it.
        onItemChanged: if (item)
            item.chromeItem.color = Qt.binding(() => Theme.solid)
    }

    TapHandler {
        id: rowTap

        enabled: root.setting.type === "toggle"
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.setting.set(!root.setting.get())
    }

    // The thing itself, as the launcher and the bar draw it.
    Item {
        x: Theme.popupInset
        width: 16
        height: 16
        y: words.y + Math.round((title.implicitHeight - 16) / 2)
        visible: root.hasMark

        Image {
            id: icon

            anchors.centerIn: parent
            width: 16
            height: 16
            sourceSize: Qt.size(32, 32)
            source: !root.setting.icon ? "" : String(root.setting.icon).includes("/") ? root.setting.icon : "image://icon/" + root.setting.icon
            visible: status === Image.Ready
        }

        Glyph {
            anchors.centerIn: parent
            visible: !icon.visible
            text: root.setting.glyph ?? Theme.glyph.window
            fontSize: Theme.popupGlyphSize
        }
    }

    Column {
        id: words

        x: root.lead
        y: root.stacked ? 6 : Math.round((root.height - height) / 2)
        width: root.stacked ? root.width - x - Theme.popupInset : control.x - 16 - x
        spacing: 2

        Item {
            width: parent.width
            height: Math.max(title.implicitHeight, info.visible ? info.height : 0)
            visible: !!root.setting.title

            PopupText {
                id: title

                width: Math.min(implicitWidth, parent.width - (info.visible ? 22 : 0))
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: root.setting.title
            }

            Item {
                id: info

                x: title.width + 6
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                visible: !!root.setting.tooltip

                Glyph {
                    anchors.centerIn: parent
                    height: parent.height
                    text: "\u{f02fd}" // nf-md-information_outline
                    fontSize: Theme.popupGlyphSize
                    color: Theme.label2
                }

                ClickArea {
                    id: infoHover

                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    hoverEnabled: true
                    hovers: true
                    name: root.setting.title + " help"
                    hint: root.setting.tooltip ?? ""
                }
            }
        }

        PopupText {
            width: parent.width
            visible: !!root.note
            text: root.note
            wrapMode: Text.Wrap
            color: root.trouble ? Theme.warn : Theme.label2
            font.pixelSize: Theme.captionSize
            lineHeight: 1.15
        }

        NeedsNote {
            id: needs

            width: parent.width
            leftPadding: 0
            rightPadding: 0
            font.pixelSize: Theme.captionSize
            lineHeight: 1.15
            dismisses: false
            feature: root.setting.needs?.feature ?? ""
            programs: root.setting.needs?.programs ?? []
        }
    }

    Loader {
        id: control

        x: root.stacked ? root.lead : root.width - width - Theme.popupInset
        y: root.stacked ? words.y + root.wordsRoom : Math.round((root.height - height) / 2)
        width: root.listControl ? root.width - root.lead - Theme.popupInset : Math.min(implicitWidth, root.width - root.lead - Theme.popupInset)
        // Created with its setting already in hand, so it starts in its
        // state instead of springing there from empty as a page opens.
        function load(): void {
            control.setSource(root.controls[root.kind] ?? "", { setting: root.setting });
        }
        Component.onCompleted: control.load()
        onLoaded: {
            item.setting = Qt.binding(() => root.setting);
            // A switch stretches its knob while the row is pressed.
            if (root.setting.type === "toggle")
                item.held = Qt.binding(() => rowTap.pressed);
        }
    }
}
