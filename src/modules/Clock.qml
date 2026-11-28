import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.src.core
import qs.src.components
import qs.src.services

// The time opens the clock: timers and alarms, and the world map.
BarItem {
    id: root
    name: "Clock"
    shows: timeText.text
    settingsKey: "time"
    textPress: true
    trimLeft: 1
    trimRight: 1

    popup: ClockPopup {}

    // The pinned places, each at its own time.
    tooltip: Zones.pinned.map(place => `${place.city} · ${Settings.sayTime(Zones.at(place.zone, WallClock.now))}`).join("\n")

    SystemClock {
        id: clock
        // By the minute unless the format shows seconds: at Seconds this
        // re-evaluated the time, on every bar, sixty times for each time it
        // could possibly have mattered.
        precision: /s/.test(Settings.timeFormat.replace(/'(?:[^']|'')*'/g, "")) ? SystemClock.Seconds : SystemClock.Minutes
    }

    // Its countdown stops while the machine sleeps, so after a wake it still
    // shows the time it went down at until that runs out. Turned off and on,
    // it reads the clock again and schedules from now.
    Connections {
        target: WallClock

        function onWokeUp(): void {
            clock.enabled = false;
            clock.enabled = true;
        }
    }

    RollingText {
        id: timeText
        Layout.fillHeight: true
        tightWidth: true
        readonly property var display: Settings.clockDisplay(clock.date)
        text: display.text
        smallRanges: display.smallRanges
    }

    // Left is the clock (BarItem.popupButton); right copies the moment.
    actions: ({
            [Qt.RightButton]: () => {
                // Not clock.date: that one only moves on the minute, and a
                // timestamp is the one thing here that wants the seconds.
                const stamp = Qt.formatDateTime(new Date(), "yyyy-MM-dd HH:mm:ss");
                Quickshell.clipboardText = stamp;
                Notify.send("Copied timestamp", stamp);
            }
        })
}
