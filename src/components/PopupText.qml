import QtQuick
import qs.src.core

// The label preset every popup body was spelling out by hand: white, the body
// face, at the tooltip size style.css gave them. Anything that differs — mono
// figures, a bold header, a dimmed line — says only what differs.
//
// Weight is deliberately left alone. The popups all asked for Font.Normal by
// name, which is Text's own default, and a weight set here would be a second
// opinion for `font.bold` to argue with in the few places that want one.
//
// Plain text, said out loud: Text's own default guesses, and a title, a file
// name or a copied line that looks like markup would be drawn as markup, down
// to fetching the image it names. What writes its own markup (NeedsNote, a
// notification's body) sets the format it wrote.
Text {
    id: root

    textFormat: Text.PlainText
    color: Theme.fg
    font.family: Theme.bodyFont
    font.pixelSize: Theme.popupTextSize
    // Tabular figures, so a readout keeps its width as it counts — which is
    // what the monospace face used to be here for.
    font.features: Theme.figures

    // On the accessibility bus, for screen readers and on-screen search: Qt
    // publishes a Text only when it is told what it is, so without this a
    // popup's words were missing from its tree. The name is the words alone,
    // markup taken out and entities read back.
    Accessible.role: Accessible.StaticText
    Accessible.name: root.textFormat === Text.PlainText ? root.text : root.spoken(root.text)

    function spoken(markup: string): string {
        const character = (entity, code) => {
            const point = /^x/i.test(code) ? parseInt(code.slice(1), 16) : Number(code);
            return point > 0 && point <= 0x10ffff ? String.fromCodePoint(point) : entity;
        };
        return markup.replace(/<br\s*\/?>/gi, " ").replace(/<[^>]*>/g, "").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&apos;/g, "'").replace(/&nbsp;/g, " ").replace(/&#(x[\da-f]+|\d+);/gi, character).replace(/&amp;/g, "&").replace(/\s+/g, " ").trim();
    }

    // The pointing hand over a link, the only place it shows; elsewhere
    // whatever lies under the text keeps its own cursor.
    HoverHandler {
        enabled: root.textFormat !== Text.PlainText
        cursorShape: root.hoveredLink ? Qt.PointingHandCursor : undefined
    }
}
