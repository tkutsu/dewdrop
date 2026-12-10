import QtQuick
import qs.src.core

// A caution set into a settings page, beside the setting it is about: a
// warning mark and a heading in the warning colour, and plain words under
// them, in a card of their own so they are read before the switch is.
//
//   { type: "notice", id, title, text, tone }
//
// `text` takes "\n\n" between paragraphs. `tone: "info"` makes it news
// rather than a warning (another app doing a job the bar can do): an
// information mark, in grey.
Item {
    id: root

    required property var setting
    readonly property bool info: root.setting.tone === "info"
    readonly property color ink: root.info ? Theme.label2 : Theme.warn

    implicitHeight: card.height + 8

    Rectangle {
        id: card

        x: Theme.popupInset
        y: 4
        width: parent.width - Theme.popupInset * 2
        height: words.implicitHeight + 20
        radius: Theme.selectionRadius + 4
        color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.08)
        border.width: 1
        border.color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, root.info ? 0.2 : 0.35)

        Glyph {
            id: mark

            x: 10
            y: 10 + Math.round((heading.implicitHeight - height) / 2)
            text: root.info ? Theme.glyph.info : Theme.glyph.warning
            fontSize: Theme.popupGlyphSize
            color: root.ink
        }

        Column {
            id: words

            x: mark.x + mark.width + 8
            y: 10
            width: parent.width - x - 12
            spacing: 6

            PopupText {
                id: heading

                width: parent.width
                text: root.setting.title
                wrapMode: Text.Wrap
                color: root.info ? Theme.fg : Theme.warn
                font.weight: Font.DemiBold
            }

            PopupText {
                width: parent.width
                text: root.setting.text ?? ""
                wrapMode: Text.Wrap
                font.pixelSize: Theme.captionSize
                lineHeight: 1.15
            }
        }
    }
}
