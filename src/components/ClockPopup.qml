import QtQuick
import Quickshell
import qs.src.core
import qs.src.components
import qs.src.services
import "../lib/Zones.js" as Lib

// The time's popup: what is set to go off, and the world at this moment.
//
// Timers come first while there are any, because a ringing alarm should not
// sit under a picture. The map below is lit where the sun is up; pointing at
// it reads the nearest city's time, a click pins that city to the list under
// it, and the wheel moves the whole thing through the day, for working out
// when a call suits everyone. Closing it comes back to now.
Popup {
    id: root

    readonly property int bodyWidth: Theme.popupWideWidth

    // How far the map has been wheeled from now, in minutes.
    property int shift: 0
    readonly property double moment: Math.floor(clock.date.getTime() / 60000) * 60000 + root.shift * 60000
    readonly property int localOffset: -new Date(root.moment).getTimezoneOffset()

    // A city's name as typed under the map, and what it could mean.
    property string typed: ""
    readonly property var found: root.typed.trim().length >= 2 ? Zones.search(root.typed) : []

    onOpenedChanged: {
        if (root.opened)
            Zones.ensure();
        else {
            root.shift = 0;
            root.typed = "";
        }
    }

    function plain(text: string): string {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    function pinFound(place: var): void {
        if (!Zones.isPinned(place))
            Zones.toggle(place);
        root.typed = "";
    }

    // The results' rows, top to bottom.
    function resultRows(): var {
        const rows = [];
        for (let i = 0; i < results.count; i++)
            if (results.itemAt(i))
                rows.push(results.itemAt(i));
        return rows;
    }

    // Up or Down while typing: into the results from their near end (Down
    // the first, Up the last), not from the top or bottom of the popup, then
    // through them; Up off the first goes back to the field. Anything else is
    // the popup's ordinary key travel.
    function stepResults(step: int): bool {
        const rows = root.resultRows();
        if (root.typed.trim() === "" || rows.length === 0)
            return false;
        const at = rows.indexOf(root.keyItem);
        if (at < 0)
            root.setKey(step > 0 ? rows[0] : rows[rows.length - 1]);
        else if (at + step < 0)
            root.setKey(null);
        else if (at + step < rows.length)
            root.setKey(rows[at + step]);
        else
            return false;
        return true;
    }

    // Enter in the field: the result the keys are on, or else the first.
    function pinChosen(): void {
        const rows = root.resultRows();
        const at = rows.indexOf(root.keyItem);
        if (at >= 0)
            root.pinFound(root.found[at]);
        else if (root.found.length)
            root.pinFound(root.found[0]);
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // One line about a place at the moment shown: its city, its time, how
    // far its clock is from this one, and its day when that is not today.
    function sayPlace(place: var): string {
        return [place.city, Settings.sayTime(Lib.wall(root.moment, place.offset)),
            Lib.gap(place.offset, root.localOffset), Lib.dayWord(root.moment, place.offset)]
            .filter(Boolean).join(" · ");
    }

    // "in 3h 15m" or "2h ago", for how far the map is from now.
    function sayShift(minutes: int): string {
        const size = Math.abs(minutes);
        const text = [Math.floor(size / 60) ? Math.floor(size / 60) + "h" : "", size % 60 ? size % 60 + "m" : ""]
            .filter(Boolean).join(" ");
        return minutes > 0 ? "in " + text : text + " ago";
    }

    PopupHeader {
        width: root.bodyWidth
        title: "Clock"

        // The moment as Unix seconds, for logs, APIs and the like. Left of
        // New, which keeps the far end.
        PopupButton {
            id: stamp
            anchors.verticalCenter: parent.verticalCenter
            framed: true
            label: "Timestamp"
            glyph: Theme.glyph.copy
            alternates: [Theme.glyph.check]
            // The copy mark fills half again as much of its box as the plus
            // beside it; drawn about the size of the plus's ink instead.
            glyphInk: Math.round(Theme.captionSize * 0.75)
            name: "Copy Unix timestamp"
            onTapped: {
                Quickshell.clipboardText = String(Math.floor(Date.now() / 1000));
                stamp.confirm();
            }
        }

        // The way in to setting another: the launcher, which takes any
        // duration or time of day.
        PopupButton {
            anchors.verticalCenter: parent.verticalCenter
            framed: true
            label: "New"
            glyph: Theme.glyph.plus
            name: "New timer or alarm"
            onTapped: Launcher.openWith(Launcher.taskPrefix)
        }

        SettingsGear {
            page: "Clock & Weather"
            section: "Time on the Bar"
        }
    }

    PopupNote {
        visible: Zones.synced === false
        width: root.bodyWidth
        text: "This computer's clock is not synced, so times may be off."
        warn: true
        font.pixelSize: Theme.footnoteSize
    }

    PopupNote {
        visible: Timers.phoneWarning !== ""
        width: root.bodyWidth
        text: Timers.phoneWarning
        warn: true
        font.pixelSize: Theme.footnoteSize
    }

    PopupSection {
        visible: !timers.empty
        width: root.bodyWidth
        title: "Timers"
        ruled: false
    }

    TimerList {
        id: timers
        visible: !timers.empty
        bodyWidth: root.bodyWidth
        listMax: Math.max(120, Math.min(300, (root.screen?.height ?? 900) - 420))
    }

    PopupSection {
        width: root.bodyWidth
        title: "World Clock"
        ruled: !timers.empty
        // What the map is pointing at: the city under the pointer, or else
        // here, with how far the map is from now while it is wheeled.
        caption: map.hovered ? root.sayPlace(map.hovered) + (Zones.isPinned(map.hovered) ? "" : " · Click to pin")
            : Zones.here ? root.sayPlace(Zones.here) + (root.shift !== 0 ? " · " + root.sayShift(root.shift) : "")
            : root.shift !== 0 ? root.sayShift(root.shift) : ""

        PopupButton {
            visible: root.shift !== 0
            anchors.verticalCenter: parent.verticalCenter
            framed: true
            label: "Now"
            glyph: Theme.glyph.now
            name: "Back to now"
            onTapped: root.shift = 0
        }
    }

    WorldMap {
        id: map
        width: root.bodyWidth
        moment: root.moment
        // A week either way is as far as planning goes.
        onScrolled: notches => root.shift = Math.max(-10080, Math.min(10080, root.shift + notches * 15))
    }

    PopupNote {
        visible: !Zones.loaded && Zones.readAt > 0
        width: root.bodyWidth
        text: "Time zones unavailable."
        warn: true
    }

    // Another city by name: any it goes by, old or in another language
    // ("Constantinople", "Αθήνα"), from GeoNames' list. Enter takes the
    // first, or the one the arrow keys are on. Its box spans the body as the
    // map and a row's fill do, and its text starts where the rows' does.
    Item {
        width: root.bodyWidth
        height: 30

        Rectangle {
            width: parent.width
            height: parent.height
            radius: Theme.selectionRadius
            color: Theme.well
            border.width: Theme.pillBorder
            border.color: field.focus ? Theme.outline : "transparent"

            TextInput {
                id: field
                Accessible.name: "Add a city"
                anchors.fill: parent
                anchors.leftMargin: Theme.popupInset
                anchors.rightMargin: Theme.popupInset
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.fg
                selectionColor: Theme.textSelection
                selectedTextColor: Theme.fg
                cursorDelegate: TextCaret { textInput: field }
                font.family: Theme.bodyFont
                font.pixelSize: Theme.captionSize
                selectByMouse: true
                clip: true
                text: root.typed
                onTextEdited: root.typed = text
                // The bar hands the popup its keys (the popup itself is never
                // the active window); the field takes them once clicked.
                onFocusChanged: root.keyInput = focus ? field : null
                Keys.onEscapePressed: event => {
                    event.accepted = root.typed !== "";
                    root.typed = "";
                }
                Keys.onReturnPressed: root.pinChosen()
                Keys.onEnterPressed: root.pinChosen()
                Keys.onDownPressed: event => event.accepted = root.stepResults(1)
                Keys.onUpPressed: event => event.accepted = root.stepResults(-1)
                TextMenu { frame: field.parent }

                PopupText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: field.text === ""
                    text: "Add a city"
                    color: Theme.label3
                    font.pixelSize: Theme.captionSize
                }
            }
        }
    }

    // Under the field, so typing swaps it for results without moving the field.
    PopupNote {
        visible: Zones.loaded && Zones.pinned.length === 0 && root.typed === ""
        width: root.bodyWidth
        text: "Click the map, or type a city's name above."
    }

    PopupNote {
        visible: root.typed.trim().length >= 2 && root.found.length === 0 && Zones.cities.length > 0
        width: root.bodyWidth
        text: "No city by that name."
    }

    Repeater {
        id: results
        model: root.found

        delegate: PopupRow {
            id: result

            required property var modelData
            // A zone outside zone1970.tab has no offset until it is pinned.
            readonly property var offset: Zones.offsetOf(result.modelData.zone)

            width: root.bodyWidth
            height: 22
            name: "Pin " + result.modelData.city
            onTapped: root.pinFound(result.modelData)

            PopupText {
                anchors {
                    left: parent.left
                    leftMargin: Theme.popupInset
                    right: resultWhen.left
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                textFormat: Text.StyledText
                text: root.plain(result.modelData.city) + `<font color="${Theme.label2}"> · ${root.plain(result.modelData.country)}</font>`
                elide: Text.ElideRight
            }

            PopupText {
                id: resultWhen
                anchors {
                    right: parent.right
                    rightMargin: Theme.popupInset
                    verticalCenter: parent.verticalCenter
                }
                color: Theme.label2
                text: result.offset === null ? "" : [Lib.gap(result.offset, root.localOffset),
                    Settings.sayTime(Lib.wall(root.moment, result.offset))].filter(Boolean).join(" · ")
            }
        }
    }

    Repeater {
        model: Zones.pinned

        delegate: PopupRow {
            id: row

            required property var modelData
            readonly property date there: Lib.wall(root.moment, row.modelData.offset)

            width: root.bodyWidth
            height: 22
            acceptsTap: false

            Glyph {
                x: Theme.popupInset
                anchors.verticalCenter: parent.verticalCenter
                text: Lib.daylight(row.modelData, root.moment) ? Theme.glyph.daytime : Theme.glyph.nighttime
                fontSize: Theme.popupGlyphSize
                implicitHeight: 22
                color: Theme.label2
            }

            PopupText {
                anchors {
                    left: parent.left
                    leftMargin: 24
                    right: when.left
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                text: row.modelData.city
                elide: Text.ElideRight
            }

            // The day and the gap, in grey, before the time itself.
            PopupText {
                id: when
                anchors {
                    right: time.left
                    rightMargin: 8
                    verticalCenter: parent.verticalCenter
                }
                color: Theme.label2
                text: [Lib.dayWord(root.moment, row.modelData.offset), Lib.gap(row.modelData.offset, root.localOffset)]
                    .filter(Boolean).join(" · ")
            }

            PopupText {
                id: time
                anchors {
                    right: unpin.left
                    rightMargin: 6
                    verticalCenter: parent.verticalCenter
                }
                textFormat: Text.RichText
                text: Settings.timeMarkup(Settings.hourDisplay(row.there), Theme.popupTextSize)
            }

            PopupButton {
                id: unpin
                anchors.right: parent.right
                anchors.rightMargin: Theme.popupInset
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 22
                glyph: Theme.glyph.close
                name: "Unpin " + row.modelData.city
                onTapped: Zones.toggle(row.modelData)
            }
        }
    }
}
