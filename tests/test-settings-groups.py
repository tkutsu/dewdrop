#!/usr/bin/env python3
"""Exercise settings discovery, display selection and the newly exposed values."""

from pathlib import Path
from test_support import fixture_root
import json
import os
import re
import subprocess
import tempfile

from test_support import copy_shell, shell_env


QML = '''import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.src.core
import qs.src.modules
import qs.src.services
ShellRoot {
    SettingsMenu { id: menu }
    FileView { id: saved; path: Quickshell.shellPath("settings.json"); blockLoading: true }
    property int shots: 0
    TestCase {
        id: test
        when: false
        function check(ok, message) { if (!ok) throw Error(message); console.log("PASS: " + message); }
        function rows() { return menu.pages.reduce((out, p) => out.concat(...p.sections.map(s => s.rows)), []); }
        function row(id) { const r = rows().find(r => r.id === id); if (!r) throw Error("Missing setting " + id); return r; }
        function find(item, predicate) {
            if (predicate(item)) return item;
            for (const child of item.children ?? []) { const hit = find(child, predicate); if (hit) return hit; }
            return null;
        }
        function hits(query) { menu.query = query; return menu.entries.filter(e => e.setting).map(e => e.setting.id); }
        function run() {
            menu.contentAlpha = 1; menu.widthRatio = 1;
            saved.reload();
            check(saved.text().trim() === "{}", "opening settings does not write effective defaults");
            check(menu.pages.map(p => p.title).join("|") === "Bar|Bar Items|Media & System|Appearance|Clock & Weather|Lock Screen|Notifications|Launcher|Launcher Results|Mail, Tasks & Feeds|Apps|Updates", "twelve tabs appear in the agreed order");
            const ids = rows().map(r => r.id);
            check(new Set(ids).size === ids.length, "settings and generated rows appear once");
            const covered = new Set(ids.concat(["layoutNames", "launcherPrefixes", "hiddenApps", "webApps", "mailCategories", "feedTitles", "wallpaperParallaxZoom", "worldClocks", "packageNames", "drawerPins", "modulePlaces"], Energy.battery ? [] : ["batteryCommand"]));
            const missing = Object.keys(Settings.defaults).filter(key => !covered.has(key));
            check(missing.length === 0, "every default preference is reachable (missing: " + missing.join(", ") + ")");
            function sections(title) { return menu.pages.find(p => p.title === title).sections.map(s => s.title).join("|"); }
            check(sections("Bar") === "Displays|Workspaces|Focus Dot|Keyboard Layout|Keyboard Layout Labels", "Bar: " + sections("Bar"));
            check(sections("Media & System") === "Now Playing|Sound|Thermometer", "Media & System: " + sections("Media & System"));
            check(sections("Bar Items") === "Shown on the Bar|Tray Icons", "Bar Items holds the long lists alone");
            check(sections("Apps") === "Default Apps|Opened by Right Click|Music Player Daemon|Administrator Passwords|Before Logging Out" && sections("Lock Screen") === "Locking|On the Lock Screen|Lock Screen Clock|Password|When Idle", "module settings join the pages they belong to");
            function sectionRows(page, section) { return menu.pages.find(p => p.title === page).sections.find(s => s.title === section).rows.map(r => r.id).join("|"); }
            check(sectionRows("Apps", "Opened by Right Click") === ["networkCommand", "bluetoothCommand", "disksCommand", "monitorCommand", ...(Energy.battery ? ["batteryCommand"] : [])].join("|"), "right-click apps sit together");
            check(row("monitorCommand").title === "System Monitor" && row("networkCommand").title === "Network", "each right-click app is named by its module");
            check(sectionRows("Clock & Weather", "Weather") === "weatherLocation|weatherDisplay|weatherFormat|weatherUnit|weatherModel", "weather is one section: " + sectionRows("Clock & Weather", "Weather"));
            check(menu.pages.every(p => p.sections.every(s => s.title !== p.title)), "no section repeats its page's title");
            const notes = menu.pages.reduce((out, p) => out.concat(...p.sections.map(s => [s.text ?? "", ...s.rows.map(r => r.text ?? "")])), []);
            const long = notes.filter(t => t.length > 120 || t.includes("\\n"));
            check(long.length === 0, "every note fits two lines: " + long.join(" / "));
            check(row("weatherDisplay").options.map(o => o.value).join("|") === "hour|average|worst|day", "weather offers current, six-hour average, worst and today forecasts");
            check(!row("weatherFormat").validate("{temp} {icon}") && row("weatherFormat").validate("nothing"), "weather format requires an icon or temperature token");
            check(row("weatherFormat").validate("{icon} {tmp}°") === "{tmp} isn't a token. Use {icon} or {temp}.", "weather format names a mistyped token");
            check(row("lockDateLine").validate("ddd d {icon} {hi}") && !row("lockDateLine").validate("ddd d {desc} {high}/{low}") && !row("lockDateLine").validate("dddd d MMMM"), "the lock's date line refuses a mistyped token but needs no weather");
            function password() { return menu.pages.find(p => p.title === "Lock Screen").sections.find(s => s.title === "Password").rows.map(r => r.id).join("|"); }
            check(password() === "lockAsTyped|lockPasswordLength", "PIN Mode off shows no warning");
            Settings.set("lockAsTyped", true); wait(30);
            check(password() === "lockAsTyped|lockPinRisk|lockPasswordLength", "PIN Mode on shows its warning under the switch");
            Settings.set("lockAsTyped", false); wait(30);
            check(rows().every(r => r.id !== "centrePillAnchor"), "the centre pill centres its pinned modules, with no anchor setting");
            check(!rows().some(r => r.id === "pin:bell" || r.id === "pin:countdown"), "the fused bell and timers have no visibility mode");
            check(hits("gfs").includes("weatherModel"), "search finds the forecast model by its options");
            check(hits("sunrise").includes("weatherLocation"), "search finds the location used for Auto Night Mode");
            wait(80);
            check(find(menu.contentItem, item => item.choosing !== undefined) !== null, "the relocated location picker renders inside Settings");
            check(sections("Launcher") === "Search Field|Mode Symbols|File Search|Web Search" && /^Quick Controls[|]Power Commands[|]Apps([|]Hidden[|]Shown)?$/.test(sections("Launcher Results")), "the launcher's short settings, then what its results show, the hidden apps apart");
            check(sections("Mail, Tasks & Feeds") === "Mail|Inbox Tabs|Tasks|Feeds", "mail preferences stay together");
            check(hits("accessibility").includes("reduceTransparency") && hits("system monitor").includes("monitorCommand") && hits("right click").includes("networkCommand"), "search finds moved rows by what they were");
            check(hits("mail primary").includes("mail:primary"), "search includes section context");
            check(hits("music socket").includes("mpdSocket"), "search finds a service by feature");
            check(hits("wallpaper folder").includes("wallpaperDir"), "short labels retain their section context");
            check(hits("24h").includes("twelveHour"), "search includes choice labels");
            check(hits("gmail").includes("webApp:gmail"), "search finds the app name behind Open With");
            menu.page = menu.pages.findIndex(p => p.title === "Clock & Weather"); menu.query = "";
            check(menu.entries.filter(e => e.setting).length === 13, "clearing search restores the Clock & Weather settings: " + menu.entries.filter(e => e.setting).length);
            check(ids.includes("dateFormat") && ids.includes("timeFormat") && !ids.includes("datetimeFormat"), "the date and the time have a format each");
            check(sections("Clock & Weather") === "All Dates and Times|Date on the Bar|Time on the Bar|Weather", "date, clock and weather sections: " + sections("Clock & Weather"));
            check(!ids.includes("worldClocks") && menu.pages.find(p => p.title === "Clock & Weather").credits.map(c => c.url).join("|") === "https://www.geonames.org/|https://open-meteo.com/", "pinned cities live in the clock; the page credits GeoNames and Open-Meteo");
            row("timeCase").set("normal");
            check(Settings.timeCase === "normal" && row("timeCase").get() === "normal", "Default preserves the formatter's letter case");
            row("dateCase").set("capitalize");
            check(Settings.dateCase === "capitalize" && row("dateCase").get() === "capitalize", "the date also takes Capitalize");
            row("dateCase").set("normal");

            check(hits("ephemeral").includes("ephemeralNotificationApps"), "search finds the ephemeral app list");
            wait(80);
            const ephemeral = find(menu.contentItem, i => i.setting?.id === "ephemeralNotificationApps" && i.commit !== undefined);
            check(ephemeral && ephemeral.values().includes("Gmail") && ephemeral.values().includes("Email"), "both mail senders are ephemeral by default");
            const added = ephemeral.values().length;
            ephemeral.add(); wait(30);
            const appInput = find(ephemeral, i => i.index === added && i.input !== undefined).input;
            appInput.text = "Fixture App"; appInput.textEdited(); appInput.editingFinished();
            check(Settings.ephemeralNotificationApps.includes("Fixture App"), "the list editor saves another ephemeral app");
            ephemeral.remove(ephemeral.values().indexOf("Gmail"));
            check(!Settings.ephemeralNotificationApps.includes("Gmail") && Settings.ephemeralNotificationApps.includes("Email"), "removing one app preserves the other entries");

            menu.query = "weather model"; wait(80);
            const weatherModel = () => find(menu.contentItem, i => i.setting?.id === "weatherModel" && i.controls !== undefined);
            check(weatherModel().setting.text.includes("Open-Meteo picks"), "Auto's summary is under the weather model");
            // A list of like rows (modules, displays, tabs) is explained once, by its section;
            // the launcher's apps, split into Hidden and Shown, by the Apps section above them.
            const bare = [].concat(...menu.pages.map(p => [].concat(...p.sections.filter(s => !s.text && !["Hidden", "Shown"].includes(s.title)).map(s => s.rows))))
                .filter(r => r.title && r.type !== "notice" && !r.text).map(r => r.id);
            check(bare.length === 0, "every titled setting says what it does: " + bare.join(", "));
            row("weatherModel").set("gfs_seamless"); wait(80);
            check(weatherModel().setting.text.includes("US National Weather Service"), "choosing a model shows who runs it");
            Settings.set("weatherModel", "best_match");

            row("screens").set(false);
            check(Settings.screens.join("|") === "DP-1|HDMI-A-1", "specific display mode starts with connected displays");
            row("screen:HDMI-A-1").set(false);
            check(Settings.screens.join("|") === "DP-1" && !row("screen:DP-1").enabled, "the last connected bar display cannot be unchecked");
            menu.query = "DP-1"; wait(80);
            const display = find(menu.contentItem, i => i.setting?.id === "screen:DP-1" && i.controls !== undefined);
            check(display !== null && !display.enabled, "the final display control is disabled in the UI");
            mouseClick(display, display.width / 2, display.height / 2);
            check(Settings.screens.join("|") === "DP-1", "clicking the disabled control preserves display selection");
            menu.setDisplay("DP-1", false);
            check(Settings.screens.join("|") === "DP-1", "display setter also protects the final connected display");
            Settings.set("screens", ["DP-1", "OLD-DISPLAY"]);
            check(row("screen:OLD-DISPLAY").get() && !row("screen:DP-1").enabled, "disconnected display choices remain saved without weakening the connected-display guard");
            row("screen:OLD-DISPLAY").set(false);
            row("screens").set(true);
            check(Settings.screens.length === 0 && menu.displayRows.length === 1, "All Displays restores the empty-array default");

            check(!rows().some(r => r.id === "groupWindowBadgeStyle"), "the group dot comes with grouping, with no switch of its own");

            Settings.set("font", "Unavailable Test Family");
            check(row("font").options.some(o => o.value === "Unavailable Test Family" && o.label.endsWith("(Unavailable)")), "missing saved font remains selectable");
            row("font").set(Settings.defaults.font);
            check(menu.layoutRows.map(r => r.id).join("|") === "layout:Greek|layout:English (US)", "keyboard labels show only configured layouts in keyboard order");
            Settings.set("layoutNames", {Greek: "GR", Offline: "ZZ"});
            row("layout:Greek").set("EL");
            check(Settings.layoutNames.Greek === "EL" && Settings.layoutNames.Offline === "ZZ", "editing one keyboard label preserves other saved labels");
            row("layout:Greek").set("");
            check(!("Greek" in Settings.layoutNames) && row("layout:Greek").placeholder === "GR", "clearing a label restores abbreviation fallback");
            check(!rows().some(r => r.id === "layout:Offline") && Settings.layoutNames.Offline === "ZZ", "unused layout labels stay saved without adding settings rows");
            Keyboard.layouts = [];
            check(menu.layoutRows.length === 0, "no configured layouts produces no label rows");
            Keyboard.layouts = [{name: "Greek"}, {name: "English (US)"}];
            row("layoutChangeBounce").set(true);
            check(Settings.layoutChangeBounce, "keyboard feedback preference remains editable");
            row("editor").set("");
            check(Settings.values.editor === "" && Settings.editor === (Quickshell.env("EDITOR") || "nvim"), "editor fallback is displayed without storing its resolved value");

            // Exercise the actual text controls and field commits across relocated sections.
            for (const [id, value] of [["terminal", "test-terminal"], ["editor", "test-editor"], ["fileManager", "test-files --new-window"],
                    ["mpdSocket", "$XDG_RUNTIME_DIR/test mpd.sock"], ["downloadsDir", "~/test attachments"],
                    ["updateCommand", "printf should-not-run"], ["cleanupCommand", "printf should-not-run"],
                    ["sessionSaveCommand", "printf should-not-run"], ["displayBus", "7"]]) {
                menu.query = row(id).title;
                wait(80);
                const field = find(menu.contentItem, i => i.stored !== undefined && i.parent?.setting?.id === id);
                check(field !== null, "text control renders: " + id);
                field.text = value; field.editingFinished();
                check(Settings.values[id] === value, "text control saves raw value: " + id);
            }
            check(Settings.mpdSocket.endsWith("/test mpd.sock") && !Settings.mpdSocket.includes("$XDG_RUNTIME_DIR"), "socket path expansion is preserved");
            Wallpaper.parallax = false; Wallpaper.color = ""; wait(30);
            check(!rows().some(r => r.id === "wallpaperFraming" || r.id === "wallpaperColour"), "framing and colour stay folded while their switches are off");
            Wallpaper.parallax = true; Wallpaper.current = "fixture.png"; wait(30);
            check(hits("parallax zoom").includes("wallpaperFraming"), "the framing unfolds under Parallax while a picture is up");
            Wallpaper.current = ""; Wallpaper.color = "#123456"; wait(30);
            check(!hits("parallax zoom").includes("wallpaperFraming") && hits("wallpaper hue").includes("wallpaperColour"), "a colour folds the framing and unfolds its own tracks");
            Wallpaper.parallax = false; Wallpaper.color = ""; wait(30);

            // Appearance: Bar over Wallpaper, Monochrome first, the thumbnails untitled.
            check(sections("Appearance").startsWith("Fonts|Glass|Wallpaper"), "Glass sits over Wallpaper: " + sections("Appearance"));
            const wallRows = () => menu.pages.find(p => p.title === "Appearance").sections.find(s => s.title === "Wallpaper").rows.filter(r => r.type !== "notice").map(r => r.id).join("|");
            check(wallRows() === "wallpaperEnabled|wallpaperMonochrome|wallpaperDir|wallpaperPicture|wallpaperParallax|wallpaperCommand", "Show on Desktop, then Monochrome, head the wallpaper rows: " + wallRows());
            menu.query = ""; menu.page = menu.pages.findIndex(p => p.title === "Appearance"); wait(40);
            const entry = id => find(menu.contentItem, i => i.modelData?.id === "Appearance/" + id && i.item);
            check(entry("wallpaperDir")?.opacity === 1, "a new page shows its rows at once");
            wait(300);
            check(find(entry("wallpaperPicture"), i => i.text === "Picture") === null && hits("picture").includes("wallpaperPicture"), "the thumbnails have no title, and search still finds them");
            menu.query = ""; wait(400);
            // A row unfolding fades in while the rows under it slide down.
            const folder = entry("wallpaperDir"), folderY = folder.y;
            Wallpaper.color = "#123456"; wait(60);
            const colourEntry = entry("wallpaperColour");
            check(colourEntry && colourEntry.opacity > 0 && colourEntry.opacity < 1, "the unfolding colour fades in: " + colourEntry?.opacity);
            check(folder.y > folderY && folder.y < colourEntry.y + colourEntry.height, "the folder row slides down rather than jumping: " + folderY + " -> " + folder.y);
            wait(400);
            check(colourEntry.opacity === 1 && Math.abs(folder.y - (colourEntry.y + colourEntry.height)) < 1, "and both settle");
            Wallpaper.color = ""; wait(60);
            check(folder.y > folderY && folder.y < colourEntry.y + colourEntry.height, "a folding row's place closes smoothly: " + folder.y);
            wait(400);
            check(folder.y === folderY, "and the folder row is back where it was");
            Settings.set("wallpaperParallaxZoom", 1.22);
            menu.connectedScreens = [];
            check(!row("screens").enabled, "display selection is disabled when no connected display is known");
            menu.connectedScreens = ["DP-1", "HDMI-A-1"];
            wait(200); saved.reload();
            tryVerify(() => {
                const persisted = Settings.parse(saved.text());
                return persisted.editor === "test-editor" && persisted.layoutNames?.Offline === "ZZ" && persisted.wallpaperParallaxZoom === 1.22;
            }, 2000);
            check(true, "new preference shapes persist alongside one another");
            menu.query = "";

            // Each popup's gear names a page there is, a section of it, and
            // a row of that section.
            for (const t of GEAR_TARGETS) {
                const page = menu.pages.find(p => p.title === t.page);
                const section = page?.sections.find(x => t.sections.includes(x.title));
                check(page && (!t.sections.length || section) && (!t.row || section.rows.some(r => r.id === t.row)),
                    "the gear in " + t.file + " opens a section there is: " + t.page + " " + t.sections.join("/") + " " + t.row);
            }
            menu.page = 0;
            Preferences.open("Updates", "Update Commands", ""); wait(30);
            check(Preferences.target === null && menu.pages[menu.page].title === "Updates", "a gear opens its page and takes its target");
            const lit = menu.entries.filter(e => menu.flashes(e));
            check(lit.length === 5 && lit.every(e => e.section === "Update Commands") && lit[4].last, "only the gear's section is lit, heading to last row");
            tryVerify(() => menu.flashLevel > 0.5, 1500);
            tryVerify(() => menu.flash === null && menu.flashLevel === 0, 4000);
            check(true, "the section flashes, then settles");
            Preferences.open("Apps", "Opened by Right Click", "networkCommand"); wait(30);
            const litRow = menu.entries.filter(e => menu.flashes(e));
            check(menu.pages[menu.page].title === "Apps" && litRow.length === 1 && litRow[0].setting.id === "networkCommand", "a gear naming a row lights that row alone");
            tryVerify(() => menu.flash === null && menu.flashLevel === 0, 4000);
            Preferences.open("Notifications", "", ""); wait(30);
            check(menu.entries.length > 0 && menu.entries.every(e => menu.flashes(e)), "a gear naming only a page lights all of it");
            // Previews need the window up, past the flash.
            if (Quickshell.env("SETTINGS_PREVIEW_DIR")) { tryVerify(() => menu.flash === null, 4000); capture(); }
            else { Preferences.hide(); console.log("PASS: settings groups complete"); Qt.quit(); }
        }
        function capture() {
            if (shots === menu.pages.length) { console.log("PASS: settings groups complete"); Qt.quit(); return; }
            menu.page = shots; wait(300);
            const labels = [];
            function collect(item) {
                if (item.text === menu.pages[shots].title && item.font !== undefined) labels.push(item);
                for (const c of item.children ?? []) collect(c);
            }
            collect(menu.contentItem);
            check(labels.some(i => i.implicitWidth <= i.parent.width - i.x), "sidebar title fits: " + menu.pages[shots].title);
            menu.auditBox.grabToImage(result => {
                result.saveToFile(Quickshell.env("SETTINGS_PREVIEW_DIR") + "/settings-" + shots + ".png");
                shots++; capture();
            });
        }
    }
    Timer { interval: 150; running: true; onTriggered: { try { test.run(); } catch(e) { console.log("FAIL: " + e + "\\n" + e.stack); Qt.quit(); } } }
}'''


def gear_targets():
    """Every popup's SettingsGear: its page, and the section names it may take."""
    targets = []
    for path in sorted((Path(__file__).resolve().parents[1] / "src/components").glob("*.qml")):
        for block in re.findall(r"SettingsGear \{(.*?)\n\s*\}", path.read_text(), re.S):
            page = re.search(r'page: "([^"]+)"', block).group(1)
            section = re.search(r"section: (.+)", block)
            row = re.search(r'row: "([^"]+)"', block)
            targets.append({"file": path.name, "page": page, "sections": re.findall(r'"([^"]+)"', section.group(1)) if section else [],
                            "row": row.group(1) if row else ""})
    assert len(targets) >= 16, targets
    return targets


def main():
    with tempfile.TemporaryDirectory(prefix="qs-settings-groups-") as folder:
        target = fixture_root(folder)
        copy_shell(target)
        menu = target / "src/modules/SettingsMenu.qml"
        source = menu.read_text().replace('    id: root', '    id: root\n    property alias auditBox: box', 1)
        source = source.replace('readonly property var connectedScreens: Quickshell.screens.map(s => s.name).filter(name => name)',
                                'property var connectedScreens: ["DP-1", "HDMI-A-1"]')
        # Software rendering cannot draw the existing scroll-edge shader.
        source = source.replace('layer.enabled: contentHeight + topMargin + bottomMargin > height', 'layer.enabled: false')
        menu.write_text(source)
        (target / "src/components/OverlayWindow.qml").write_text('import QtQuick\nimport QtQuick.Window\nWindow { required property bool shown; required property string name; required property Item inputItem; signal dismissed; readonly property bool opened: shown; width: 1100; height: 800; visible: true }')
        (target / "src/components/BackdropProbe.qml").write_text('import QtQuick\nItem { property var screen; property rect area; property bool active; property bool ringOnly: false; property real luma: 0.5 }')
        (target / "src/services/Keyboard.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { property var layouts: [{name: "Greek"}, {name: "English (US)"}] }')
        (target / "src/services/Power.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { property var actions: [{key: "lock", name: "Lock", glyph: ""}] }')
        (target / "src/services/Tasks.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { property var lists: [{id: "list", title: "My Tasks"}]; property var defaultList: ({id: "list"}) }')
        (target / "shell.qml").write_text(QML.replace("GEAR_TARGETS", json.dumps(gear_targets())))
        preview = os.environ.get("SETTINGS_PREVIEW_DIR", "")
        if preview:
            Path(preview).mkdir(parents=True, exist_ok=True)
        result = subprocess.run(["qs", "-p", str(target), "--no-color"],
            env=shell_env(target, SETTINGS_PREVIEW_DIR=preview), capture_output=True, text=True, timeout=20)
        output = result.stdout + result.stderr
        print(output, end="")
        assert result.returncode == 0 and "PASS: settings groups complete" in output and not any(
            error in output for error in ("FAIL:", "TypeError:", "ReferenceError:", "Unable to assign", "Binding loop")), output
        # Check committed values survive a fresh Settings singleton, not just its in-memory cache.
        (target / "shell.qml").write_text('''import QtQuick
import Quickshell
import qs.src.core
ShellRoot { Timer { interval: 100; running: true; onTriggered: {
    const ok = Settings.values.terminal === "test-terminal" && Settings.values.editor === "test-editor"
        && Settings.layoutNames.Offline === "ZZ" && Settings.layoutChangeBounce && Settings.wallpaperParallaxZoom === 1.22
        && Settings.ephemeralNotificationApps.includes("Fixture App")
        && !Settings.ephemeralNotificationApps.includes("Gmail") && Settings.ephemeralNotificationApps.includes("Email");
    console.log(ok ? "PASS: settings reopen" : "FAIL: settings reopen"); Qt.quit();
} } }''')
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=shell_env(target), capture_output=True, text=True, timeout=5)
        output = result.stdout + result.stderr
        print(output, end="")
        assert result.returncode == 0 and "PASS: settings reopen" in output and "FAIL:" not in output, output


if __name__ == "__main__":
    main()
