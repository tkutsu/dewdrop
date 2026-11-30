#!/usr/bin/env python3
"""Exercise weather day slides and midnight rollover in an isolated Qt window."""

import os
from pathlib import Path
from test_support import fixture_root
import subprocess
import tempfile


from test_support import copy_shell, shell_env

ROOT = Path(__file__).resolve().parents[1]


def main():
    with tempfile.TemporaryDirectory(prefix="quickshell-weather-reel-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        components = target / "src/components"
        services = target / "src/services"
        components.mkdir(exist_ok=True)
        services.mkdir(exist_ok=True)
        source = (ROOT / "src/components/WeatherPopup.qml").read_text()
        for name in ("reel", "outgoing", "incoming", "slide", "daily", "dailyIcons", "current", "currentSky"):
            source = source.replace(f"id: {name}\n", f'id: {name}\n        objectName: "{name}"\n')
        (components / "WeatherPopup.qml").write_text(source)
        for name in ("WeatherGraph.qml", "PopupText.qml", "PopupRow.qml"):
            source = (ROOT / "src/components" / name).read_text()
            if name == "WeatherGraph.qml":
                source = source.replace("id: strip\n", 'id: strip\n            objectName: "strip"\n')
                for item in ("seriesTitle", "plot"):
                    source = source.replace(f"id: {item}\n", f'id: {item}\n                        objectName: "{item}"\n')
                source = source.replace('id: readoutTime\n', 'id: readoutTime\n                objectName: "readoutTime"\n')
                source = source.replace('text: plot.marked ?', 'objectName: "reading"\n                                text: plot.marked ?')
                source = source.replace('y: plots.y + 2\n', 'objectName: "cursorLine"\n        y: plots.y + 2\n', 1)
                source = source.replace('id: plots\n', 'id: plots\n            objectName: "plots"\n')
                source = source.replace('text: Math.round(', 'objectName: "axisTick"\n                            text: Math.round(')
            (components / name).write_text(source)
        (components / "Popup.qml").write_text('''import QtQuick
Item {
    property bool acceptsKeyboard: false
    property bool requestedVisible: true
    property alias spacing: body.spacing
    default property alias content: body.data
    width: body.implicitWidth; height: body.implicitHeight
    Column { id: body }
}
''')
        (components / "PopupHeader.qml").write_text('import QtQuick\nRow { property string title: ""; height: 24 }\n')
        (components / "PopupButton.qml").write_text('''import QtQuick
Item { property bool framed: false; property bool lit: false; property bool live: true; property bool warn: false
    property string label: ""; property string name: label; property string glyph: ""; property var alternates: []
    function spin() {} function confirm() {} signal tapped; width: 70; height: 24 }
''')
        (components / "Glyph.qml").write_text('import QtQuick\nText { property real inkBase; property color inkColor; property real turn; property int inkSize; property var alternates: []; property int fontSize: 16; font.pixelSize: fontSize }\n')
        (components / "QueuedProcess.qml").write_text('''import QtQuick
QtObject { property string want: ""; property string arg: ""; property int interval: 0
    property bool running: false; property var command: []; signal result(arg: string, text: string) }
''')
        (services / "Weather.qml").write_text((ROOT / "src/services/Weather.qml").read_text())
        (services / "WallClock.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { property double now: Date.now(); signal wokeUp }\n')
        (services / "Network.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { property bool online: false }\n')
        (target / "src/core/Paths.qml").write_text('''pragma Singleton
import QtQuick
import Quickshell
QtObject { function state(name) { return Quickshell.shellPath(name); }
    function cache(name) { return Quickshell.shellPath(name); } }
''')
        (target / "src/core/OpenPopup.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { function dismiss() {} }\n')
        (target / "src/core/Theme.qml").write_text('''pragma Singleton
import QtQuick
QtObject {
    property int popupInset: 6
    property int foldMs: 360; property int selectionRadius: 4; property int pillBorder: 1
    property int captionSize: 12; property int footnoteSize: 10; property int popupTextSize: 14
    property int popupGlyphSize: 16; property int iconSize: 20; property int figureTextSize: 34
    property string bodyFont: "sans-serif"
    property var figures: ({}); property var glyph: ({ refresh: "r", warning: "!", check: "c" })
    property color fg: "white"; property color label2: "grey"
    property color selection: "#333333"; property color selectionStrong: "#444444"
    property color stroke: "#666666"; property color warn: "orange"
}
''')
        (target / "shell.qml").write_text('''import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import qs.src.core
import qs.src.components
import qs.src.services
ShellRoot {
    Window {
        visible: true; width: 600; height: 700
        WeatherPopup { id: popup }
        TestCase {
            id: test; when: false
            function check(ok, message) { if (!ok) throw Error(message); }
            function named(item, name, index) {
                if (item.objectName === name && (index === undefined || item.index === index)) return item;
                for (const child of item.children || []) {
                    const found = named(child, name, index);
                    if (found) return found;
                }
                return null;
            }
            function clickDay(index) {
                const row = named(popup, "daily", index);
                mouseClick(row, row.width / 2, row.height / 2);
                wait(70);
            }
            function namedAll(item, name) {
                let found = item.objectName === name ? [item] : [];
                for (const child of item.children || [])
                    found = found.concat(namedAll(child, name));
                return found;
            }
            function coloredAt(image, x, y) {
                for (let row = Math.max(0, y - 3); row <= Math.min(image.height - 1, y + 3); row++) {
                    const color = image.pixel(x, row);
                    if (Math.max(color.r, color.g, color.b) - Math.min(color.r, color.g, color.b) > 0.03)
                        return true;
                }
                return false;
            }
            function midnightLines(graph) {
                const midnight = Weather.allHours.find(hour => hour.at === graph.end);
                check(!!midnight, "fixture includes the next midnight forecast");
                for (const plot of namedAll(graph, "plot")) {
                    const key = plot.parent.parent.modelData.key;
                    const position = plot.mapToItem(popup, 0, 0);
                    const x = Math.round(position.x + plot.width) - 1;
                    const y = Math.round(position.y + 2 + (plot.high - midnight[key]) / (plot.high - plot.low) * (plot.height - 4));
                    const image = grabImage(popup);
                    check(coloredAt(image, x, y), key + " curve reaches the next day's midnight point at the plot edge");
                }
            }
            function joinedLines(reel, outgoing, incoming) {
                const earlier = outgoing.start < incoming.start ? outgoing : incoming;
                const later = earlier === outgoing ? incoming : outgoing;
                if (earlier.end !== later.start)
                    return;
                const slide = findChild(popup, "slide");
                slide.pause();
                wait(30);
                const image = grabImage(popup);
                for (const plot of namedAll(earlier, "plot")) {
                    const key = plot.parent.parent.modelData.key;
                    const position = plot.mapToItem(popup, 0, 0);
                    const seam = Math.round(position.x + plot.width);
                    const y = Math.round(position.y + 2 + (plot.high - later.hours[0][key]) / (plot.high - plot.low) * (plot.height - 4));
                    for (const offset of [-1, 0, 1])
                        check(coloredAt(image, seam + offset, y), key + " curve stays unbroken across the moving day seam");
                }
                const plots = named(outgoing, "plots");
                const firstSeries = named(outgoing, "plot").parent.parent;
                const gapY = firstSeries.y + firstSeries.height + outgoing.spacing / 2;
                for (const graph of [outgoing, incoming]) {
                    mouseMove(plots, graph.plotLeft + (graph.plotWidth + graph.contentOffset) / 2, gapY);
                    wait(20);
                    check(graph.hoveredHour !== null && named(graph, "cursorLine").visible, "cursor line follows the forecast under the pointer during the slide");
                    const time = named(graph, "readoutTime"), line = named(graph, "cursorLine");
                    const timeCentre = time.mapToItem(graph, time.width / 2, 0);
                    check(time.visible && time.text === Weather.sayHour(graph.hoveredHour), "the hovered day's time follows the cursor during the slide");
                    check(Math.abs(timeCentre.x - line.x) <= 1 && timeCentre.y >= line.y + line.height, "the time sits at the foot of the cursor line during the slide");
                }
                slide.resume();
            }
            function missingMidnight(graph) {
                const image = grabImage(popup);
                for (const plot of namedAll(graph, "plot")) {
                    const key = plot.parent.parent.modelData.key;
                    const last = graph.hours[graph.hours.length - 1];
                    const position = plot.mapToItem(popup, 0, 0);
                    const x = Math.round(position.x + plot.width) - 1;
                    const y = Math.round(position.y + 2 + (plot.high - last[key]) / (plot.high - plot.low) * (plot.height - 4));
                    check(!coloredAt(image, x, y), key + " curve does not invent a midnight sample");
                }
            }
            function day(date, at, temperature) {
                return {date: date, high: temperature, low: temperature - 5, rain: 0, icon: "",
                    hours: Array.from({length: 24}, (_, i) => ({at: at + i * 3600,
                        time: i + ":00", temperature: temperature, feelsLike: temperature - 2,
                        wind: 10, windDirection: 0, rain: 20, icon: "", severity: 0, description: "Clear"}))};
            }
            function moving(reel, direction, oldDate, newDate) {
                const outgoing = named(reel, "outgoing"), incoming = named(reel, "incoming");
                check(reel.progress > 0 && reel.progress < 1, "day change animates between endpoints");
                check(reel.direction === direction, "slide follows date order");
                check(reel.displayedDay.date === oldDate && reel.incomingDay.date === newDate, "both day forecasts survive during the slide");
                check(direction * outgoing.contentOffset < 0 && direction * incoming.contentOffset > 0, "old day exits as new day enters from the opposite edge");
                check(Math.abs(Math.abs(incoming.contentOffset - outgoing.contentOffset) - outgoing.plotWidth) < 0.01, "plots form a continuous reel with no gap");
                check(outgoing.x === 0 && incoming.x === 0, "graph frames stay in place");
                const title = named(outgoing, "seriesTitle"), tick = named(outgoing, "axisTick");
                const titlePosition = title.mapToItem(reel, 0, 0), tickPosition = tick.mapToItem(reel, 0, 0);
                check(title.visible && tick.visible && !named(incoming, "seriesTitle").visible && !named(incoming, "axisTick").visible, "one stationary set of Y-axis labels is visible");
                const outgoingPlot = named(outgoing, "plot"), incomingPlot = named(incoming, "plot");
                check(outgoingPlot.parent.clip && outgoingPlot.parent.x === outgoing.plotLeft, "plot viewport clips moving data away from the axes");
                check(outgoingPlot.low === incomingPlot.low && outgoingPlot.high === incomingPlot.high, "both forecasts share the stationary axis scale");
                check(outgoing.implicitHeight === incoming.implicitHeight, "forecast rows remain aligned across different day ranges");
                wait(70);
                check(title.mapToItem(reel, 0, 0).x === titlePosition.x && title.mapToItem(reel, 0, 0).y === titlePosition.y, "Y-axis legend does not move during the slide");
                check(tick.mapToItem(reel, 0, 0).x === tickPosition.x && tick.mapToItem(reel, 0, 0).y === tickPosition.y, "Y-axis tick labels do not move during the slide");
                check(reel.clip && outgoing.enabled && incoming.cursor === outgoing.cursor, "moving graphs stay clipped and share cursor tracking");
                check(reel.height > 0 && Number.isFinite(reel.height), "transition retains a valid popup height");
                joinedLines(reel, outgoing, incoming);
            }
            function settled(reel, date) {
                wait(420);
                check(reel.displayedDay.date === date && reel.incomingDay === null && reel.progress === 0, "slide settles on the selected date");
                check(named(reel, "outgoing").contentOffset === 0 && named(reel, "outgoing").enabled, "settled graph restores position and hover");
            }
            function run() {
                Weather.location = {label: "Fixture", latitude: 0, longitude: 0, timezone: "UTC"};
                Weather.now = 10000;
                Weather.updatedAt = 10000;
                const forecast = [day("2026-10-08", 0, 20), day("2026-10-09", 86400, 40), day("2026-10-10", 172800, 15)];
                forecast[0].icon = "\\u{f0599}";
                forecast[0].description = "Clear";
                forecast[0].severeIcon = "\\u{f0597}";
                forecast[0].severeDescription = "Rain";
                forecast[0].hours[2].icon = "\\u{f0591}";
                forecast[1].icon = forecast[1].severeIcon = "\\u{f0590}";
                Weather.days = forecast;
                wait(60);
                const reel = named(popup, "reel");
                check(reel.displayedDay.date === "2026-10-08" && reel.progress === 0, "initial day appears without sliding");
                midnightLines(named(reel, "outgoing"));
                const current = named(popup, "current");
                check(current.text === "20°", "header leads with the current temperature");
                const firstDay = named(popup, "daily", 0);
                const icons = named(firstDay, "dailyIcons");
                const pair = icons.children.filter(child => child.text !== undefined);
                check(pair.length === 2 && pair[0].text === forecast[0].icon && pair[1].text === forecast[0].severeIcon, "daily icons put predominant daylight first and most severe second");
                check(icons.width <= firstDay.width && icons.x >= 0, "both daily icons fit inside their day");
                const matching = named(named(popup, "daily", 1), "dailyIcons");
                check(matching.children.filter(child => child.text !== undefined).length === 1, "matching daily conditions show one icon");
                check(named(popup, "currentSky").text === "\\u{f0591}", "current-hour fog stays separate from the daily rain icon");
                Weather.feelsLike = true;
                wait(40);
                check(current.text === "18°", "header switches to feels like");
                check(Qt.colorEqual(Weather.tint("\\u{f0597}"), "#86b8f0") && Qt.colorEqual(Weather.tint(""), Theme.fg), "icons take their weather's colour, unknown ones stay plain");
                midnightLines(named(reel, "outgoing"));
                Weather.feelsLike = false;
                wait(40);
                const graph = named(reel, "outgoing");
                const plots = named(graph, "plots");
                mouseMove(popup, 1, 1);
                for (const [now, at] of [[8940, 7200], [9000, 10800], [9060, 10800], [10800, 10800], [84600, 86400]]) {
                    Weather.now = now;
                    wait(20);
                    check(graph.hoveredHour === null && graph.selectedHour.at === at,
                        "default dots advance at half past, including midnight: " + now);
                    for (const plot of namedAll(graph, "plot"))
                        check(Math.abs(plot.markX - (at - graph.start) / (graph.end - graph.start) * plot.width) < 0.01,
                            "every dot moves to the selected hourly tick");
                    const time = named(graph, "readoutTime");
                    check(time.visible && time.text === "Now" && time.mapToItem(graph, 0, 0).y > plots.y + plots.height,
                        "idle, Now sits under the plots");
                    check(Weather.thisHour.at === Math.floor(now / 3600) * 3600,
                        "rounding the graph does not advance the shared current hour");
                }
                Weather.now = 10000;
                wait(20);
                for (const [unit, actual, apparent, daily, topTick, title, hot] of [
                    ["fahrenheit", "68°", "64°", "68° / 59°", "104", "Fahrenheit · °F", "95°F"],
                    ["kelvin", "293 K", "291 K", "293 K / 288 K", "313", "Kelvin · K", "308 K"],
                    ["celsius", "20°", "18°", "20° / 15°", "40", "Celsius · °C", "35°C"]
                ]) {
                    Settings.set("weatherUnit", unit);
                    wait(40);
                    const unitSeries = named(graph, "plot").parent.parent;
                    check(current.text === actual, "current temperature uses " + unit);
                    check(Array.from(firstDay.content).some(child => child.text === daily), "daily high and low use " + unit);
                    check(graph.reading("temperature", graph.hours[0]) === actual, "graph readout uses " + unit);
                    check(named(unitSeries, "seriesTitle").text === title && named(unitSeries, "axisTick").text === topTick, "graph axis and legend use " + unit);
                    check(Weather.summarize([Object.assign({}, graph.hours[0], {temperature: 35})]).includes(hot), "summary converts units while preserving heat thresholds for " + unit);
                    check(unitSeries.isSevere(35) && unitSeries.isSevere(0) && !unitSeries.isSevere(20), "temperature thresholds stay in Celsius for " + unit);
                    Weather.feelsLike = true;
                    wait(30);
                    check(current.text === apparent && graph.reading("feelsLike", graph.hours[0]) === apparent, "feels like uses " + unit);
                    check(Array.from(firstDay.content).some(child => child.text === apparent + " / " + apparent), "daily high and low follow feels like in " + unit);
                    check(Weather.summarize([Object.assign({}, graph.hours[0], {feelsLike: 35})]).includes(hot), "summary follows feels like in " + unit);
                    check(Weather.highLow({high: 1, low: 0, hours: [{feelsLike: null}]}) === "- / -", "a day with no feels like reads as unknown in " + unit);
                    Weather.feelsLike = false;
                    wait(30);
                }
                const firstSeries = named(graph, "plot").parent.parent;
                const gapY = firstSeries.y + firstSeries.height + graph.spacing / 2;
                const secondSeries = namedAll(graph, "plot")[1].parent.parent;
                mouseMove(plots, graph.plotLeft + graph.plotWidth / 3, secondSeries.y + secondSeries.height + graph.spacing / 2);
                wait(30);
                check(graph.hoveredHour !== null && named(graph, "cursorLine").visible, "gap between wind and rain retains the cursor readout and vertical line");
                mouseMove(plots, graph.plotLeft + graph.plotWidth / 2, gapY);
                wait(30);
                check(graph.hoveredHour !== null && named(graph, "cursorLine").visible, "gaps between graphs retain the cursor readout and vertical line");
                mouseMove(graph.cursor, graph.contentOffset + graph.plotWidth - 1, gapY);
                wait(30);
                check(graph.hoveredHour?.at === graph.end, "hovering the right edge picks the plotted midnight endpoint");
                const strip = named(graph, "strip");
                mouseMove(strip, strip.width / 4, strip.height / 2);
                wait(30);
                check(graph.hoveredHour === graph.hours[6] && named(graph, "readoutTime").text === Weather.sayHour(graph.hours[6]) && Weather.sayHour(graph.hours[6]) === "06:00", "hovering the icon ranges picks their hour for the time under the line");
                check(namedAll(graph, "reading").length === 3, "every plot has a reading");
                for (const reading of namedAll(graph, "reading")) {
                    const plot = reading.parent;
                    check(reading.visible && reading.text === graph.reading(plot.parent.parent.modelData.key, graph.hours[6]), "each plot reads the hovered hour");
                    check(reading.y + reading.height <= plot.markY - 3 || reading.y >= plot.markY + 3, "a reading stays clear of its dot");
                }
                mouseWheel(plots, graph.plotLeft + graph.plotWidth / 2, gapY, 0, -120, Qt.NoButton);
                check(popup.selected === 1, "scrolling between graphs selects the next day");
                wait(70);
                moving(reel, 1, "2026-10-08", "2026-10-09");
                settled(reel, "2026-10-09");
                check(graph.hoveredHour !== null && named(graph, "cursorLine").visible, "stationary cursor in a gap remains active after changing days");
                mouseWheel(plots, graph.plotLeft + graph.plotWidth / 2, gapY, 0, 120, Qt.NoButton);
                settled(reel, "2026-10-08");
                for (const plot of namedAll(graph, "plot")) {
                    mouseWheel(plot, plot.width / 2, plot.height / 2, 0, 120, Qt.NoButton);
                    check(popup.selected === 0, "scroll up stays at the first forecast day");
                    mouseWheel(plot, plot.width / 2, plot.height / 2, 0, -120, Qt.NoButton);
                    check(popup.selected === 1, "scroll down over each graph selects the next day");
                    settled(reel, "2026-10-09");
                    mouseWheel(plot, plot.width / 2, plot.height / 2, 0, 120, Qt.NoButton);
                    check(popup.selected === 0, "scroll up over each graph selects the previous day");
                    settled(reel, "2026-10-08");
                }
                const plot = named(graph, "plot");
                mouseMove(plot, plot.width / 2, plot.height / 2);
                wait(30);
                check(graph.hoveredHour !== null, "wheel area preserves graph hover readouts");
                for (let i = 0; i < 2; i++) {
                    mouseWheel(plot, plot.width / 2, plot.height / 2, 0, -40, Qt.NoButton);
                    check(popup.selected === 0, "partial wheel notches do not skip days");
                }
                mouseWheel(plot, plot.width / 2, plot.height / 2, 0, -40, Qt.NoButton);
                wait(70);
                moving(reel, 1, "2026-10-08", "2026-10-09");
                mouseWheel(reel, reel.width / 2, reel.height / 2, 0, -120, Qt.NoButton);
                check(popup.selected === 2, "wheel input continues during a slide");
                mouseWheel(reel, reel.width / 2, reel.height / 2, 0, -120, Qt.NoButton);
                check(popup.selected === 2, "scroll down stays at the last forecast day");
                wait(760);
                check(reel.displayedDay.date === "2026-10-10" && reel.incomingDay === null, "rapid scrolling settles on the latest selection");
                mouseWheel(plot, plot.width / 2, plot.height / 2, 0, 240, Qt.NoButton);
                settled(reel, "2026-10-08");
                mouseWheel(firstDay, firstDay.width / 2, 10, 0, -60, Qt.NoButton);
                check(popup.selected === 0, "partial wheel input on a day button waits for a full notch");
                const lastDay = named(popup, "daily", 2);
                mouseWheel(lastDay, lastDay.width / 2, 50, 0, -60, Qt.NoButton);
                check(popup.selected === 1, "scrolling across day buttons advances from the selected day");
                settled(reel, "2026-10-09");
                mouseWheel(lastDay, lastDay.width / 2, 50, 0, -240, Qt.NoButton);
                check(popup.selected === 2, "day button scrolling stops at the last forecast");
                settled(reel, "2026-10-10");
                mouseWheel(firstDay, firstDay.width / 2, 10, 0, 360, Qt.NoButton);
                check(popup.selected === 0, "day button scrolling goes backwards and stops at the first forecast");
                settled(reel, "2026-10-08");
                clickDay(1);
                moving(reel, 1, "2026-10-08", "2026-10-09");
                settled(reel, "2026-10-09");
                clickDay(0);
                moving(reel, -1, "2026-10-09", "2026-10-08");
                settled(reel, "2026-10-08");
                clickDay(1);
                clickDay(2);
                wait(760);
                check(reel.displayedDay.date === "2026-10-10" && reel.incomingDay === null, "rapid clicks settle on the latest selection");
                clickDay(0);
                settled(reel, "2026-10-08");
                const lastRow = named(popup, "daily", 2), middleRow = named(popup, "daily", 1);
                mouseMove(lastRow, lastRow.width / 2, lastRow.height / 2);
                wait(30);
                check(popup.selected === 0 && popup.day.date === "2026-10-10", "hovering a day previews it and keeps the clicked one selected");
                settled(reel, "2026-10-10");
                mouseMove(middleRow, middleRow.width + 2, middleRow.height / 2);
                wait(30);
                check(popup.day.date === "2026-10-09", "the gap after a day still previews that day");
                settled(reel, "2026-10-09");
                mouseMove(popup, 1, 1);
                wait(30);
                check(popup.hoveredDay === -1 && popup.day.date === "2026-10-08", "leaving the week returns to the clicked day");
                settled(reel, "2026-10-08");
                const refreshed = day("2026-10-08", 0, 22);
                Weather.days = [refreshed].concat(Weather.days.slice(1));
                wait(60);
                check(reel.displayedDay === refreshed && reel.incomingDay === null, "same-date refresh updates without sliding");
                clickDay(0);
                check(reel.incomingDay === null, "clicking the selected day does not slide");
                Weather.now = 86400;
                // Midnight clock and forecast replacement may land in the same event loop.
                Weather.days = Weather.days.slice(1);
                wait(70);
                moving(reel, 1, "2026-10-08", "2026-10-09");
                settled(reel, "2026-10-09");
                popup.picked = "2026-10-10";
                wait(70);
                Weather.choose({label: "New fixture", latitude: 1, longitude: 1, timezone: "UTC"});
                wait(60);
                check(reel.displayedDay === null && reel.incomingDay === null && reel.progress === 0,
                    "changing location from settings clears the previous city's transition");
                Weather.now = 10000;
                const missing = day("2026-10-09", 86400, 20);
                for (const key of ["temperature", "feelsLike", "rain", "wind"])
                    missing.hours[0][key] = null;
                Weather.days = [day("2026-10-08", 0, 20), missing];
                popup.picked = "";
                wait(40);
                wait(60);
                missingMidnight(named(reel, "outgoing"));
                missing.hours = missing.hours.slice(1);
                Weather.days = [Weather.days[0], missing];
                wait(60);
                missingMidnight(named(reel, "outgoing"));
                Weather.now = 84600;
                wait(20);
                check(named(reel, "outgoing").currentHour.at === 82800,
                    "dots keep the last available hour when the next tick has no forecast");
                function dryDay(date, at) {
                    const d = day(date, at, 20);
                    d.hours.forEach(hour => hour.rain = 0);
                    return d;
                }
                Weather.now = 10000;
                Weather.days = [day("2026-10-08", 0, 20), dryDay("2026-10-09", 86400)];
                popup.picked = "";
                wait(60);
                const keys = () => namedAll(named(reel, "outgoing"), "plot").map(plot => plot.parent.parent.modelData.key).join(",");
                check(keys() === "temperature,wind,rain", "rain is the last of the graphs");
                const heightWet = named(reel, "outgoing").implicitHeight;
                popup.picked = "2026-10-09";
                wait(500);
                const rainPlot = namedAll(named(reel, "outgoing"), "plot")[2];
                check(!rainPlot.visible && rainPlot.parent.children.some(child => child.text === "No rain" && child.visible), "a dry day in a wet week keeps its rain band and says No rain");
                check(named(reel, "outgoing").implicitHeight === heightWet, "a dry day keeps the wet day's height");
                Weather.days = [dryDay("2026-10-08", 0), dryDay("2026-10-09", 86400)];
                wait(60);
                check(keys() === "temperature,wind", "a dry week drops the rain graph");
                console.log("PASS: weather header, weather reel, graph and gap scrolling, fixed cursor readout, continuous curves, fixed axes, rapid clicks, refresh and midnight rollover");
            }
        }
    }
    Timer {
        interval: 100; running: true
        onTriggered: {
            try { test.run(); } catch (error) { console.log("FAIL: " + error); }
            Qt.quit();
        }
    }
}
''')
        runtime = target / "runtime"
        runtime.mkdir(mode=0o700, exist_ok=True)
        env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", XDG_RUNTIME_DIR=str(runtime))
        env = shell_env(target, **{key: value for key, value in env.items() if key == "PATH" or key.startswith("QS_")})
        for key in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
            env.pop(key, None)
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=env,
                                capture_output=True, text=True, timeout=15)
        output = result.stdout + result.stderr
        print(output, end="")
        return 0 if result.returncode == 0 and "PASS: weather header, weather reel" in output and "FAIL:" not in output else 1


if __name__ == "__main__":
    raise SystemExit(main())
