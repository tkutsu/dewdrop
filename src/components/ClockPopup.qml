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

    onOpenedChanged: {
        if (root.opened)
            Zones.ensure();
        else
            root.shift = 0;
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
        // The way in to setting another: the launcher, which takes any
        // duration or time of day.
        addable: true
        addName: "New timer or alarm"
        onAdd: Launcher.openWith(Launcher.taskPrefix)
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

    // What the map is pointing at: the city under the pointer, or else here,
    // with how far the map is from now while it is wheeled.
    PopupText {
        width: root.bodyWidth
        leftPadding: Theme.popupInset
        rightPadding: Theme.popupInset
        color: Theme.label2
        font.pixelSize: Theme.footnoteSize
        elide: Text.ElideRight
        text: map.hovered ? root.sayPlace(map.hovered) + (Zones.isPinned(map.hovered.zone) ? "" : " · Click to pin")
            : Zones.here ? root.sayPlace(Zones.here) + (root.shift !== 0 ? " · " + root.sayShift(root.shift) : "")
            : root.shift !== 0 ? root.sayShift(root.shift) : ""
    }

    PopupNote {
        visible: Zones.loaded && Zones.pinned.length === 0
        width: root.bodyWidth
        text: "Click the map to pin a city."
    }

    PopupNote {
        visible: !Zones.loaded && Zones.readAt > 0
        width: root.bodyWidth
        text: "Time zones unavailable."
        warn: true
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
                onTapped: Zones.toggle(row.modelData.zone)
            }
        }
    }
}
