import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.src.core
import qs.src.components
import qs.src.services

// The date opens the calendar.
BarItem {
    id: root
    name: "Calendar"
    shows: dateText.text
    settingsKey: "date"
    textPress: true
    trimLeft: 1
    trimRight: 1

    popup: Calendar {}

    // Keep the date visible, then give each event that has yet to start a line.
    tooltip: {
        const now = WallClock.now;
        return [Qt.formatDate(new Date(now), "dddd d MMMM yyyy"), ...Agenda.todays
            .filter(ev => ev.start > now)
            .map(ev => `${Agenda.sayTime(ev)} · ${ev.title}`)]
            .join("\n");
    }

    // Up is the next month and down the one before, the way round every
    // wheel on the bar goes.
    scrolls: true
    Accessible.onScrollUpAction: scrollUp()
    Accessible.onScrollDownAction: scrollDown()
    onScrollUp: if (popupItem)
        popupItem.offset++
    onScrollDown: if (popupItem)
        popupItem.offset--

    // Singletons are lazy, and nothing reads Agenda until the popup opens —
    // so without this the calendar would not be fetched until the first click,
    // and would open on "Connecting…" every time the shell started.
    Component.onCompleted: Agenda.ensure(new Date())

    SystemClock {
        id: clock
        // By the minute unless the format shows seconds.
        precision: /s/.test(Settings.dateFormat.replace(/'(?:[^']|'')*'/g, "")) ? SystemClock.Seconds : SystemClock.Minutes
    }

    // Its countdown stops while the machine sleeps, so after a wake it still
    // shows the day it went down on until that runs out. Turned off and on,
    // it reads the clock again and schedules from now.
    Connections {
        target: WallClock

        function onWokeUp(): void {
            clock.enabled = false;
            clock.enabled = true;
        }
    }

    // Date format letters use Qt's localized weekday and month names.
    RollingText {
        id: dateText
        Layout.fillHeight: true
        tightWidth: true
        readonly property var display: Settings.dateDisplay(clock.date)
        text: display.text
        smallRanges: display.smallRanges
    }

    // Left is the calendar (BarItem.popupButton); right is the app.
    actions: ({
            [Qt.RightButton]: () => {
                OpenPopup.dismiss();
                Quickshell.execDetached(Settings.webApp("calendar", "", "https://calendar.google.com/"));
            }
        })
}
