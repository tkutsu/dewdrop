import "../lib/KeyTargets.js" as KeyTargets
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Services.SystemTray
import qs.src.core
import qs.src.bar
import qs.src.components
import qs.src.services

// The settings window: pages down the left, the open page's settings on the
// right, a filter line over the pages that searches all of them.
//
// Everything on a page is data. A page is sections, a section is a heading,
// a few words on what it is for and its settings, and a setting is the plain
// object SettingRow describes: a type that picks its control, words, and a
// get and a set onto wherever the value lives. Adding one is adding an
// object to `pages` below; nothing else here changes.
//
// On OverlayWindow like the launcher rather than a bar popup, because a bar
// popup takes no keyboard, and the launcher's page is every app there is.
OverlayWindow {
    id: root

    // The launcher's layer namespace, for its blur rule in hypr/dewdrop.lua:
    // the same box on the same terms.
    name: "launcher"
    shown: Preferences.shown
    inputItem: box
    onDismissed: Preferences.hide()

    // Match the launcher's width bounce and defocus without scaling the controls.
    property alias widthRatio: motion.widthRatio
    property alias contentAlpha: motion.contentAlpha
    property alias exitBlur: motion.exitBlur
    readonly property real extraWidth: root.boxWidth * (root.widthRatio - 1)
    readonly property bool presenting: root.opened || root.contentAlpha > 0

    LauncherMotion {
        id: motion
        opened: root.opened
        dismissMs: Preferences.dismissMs
    }


    property int page: 0
    property string query: ""
    // Whether a flat colour is the wallpaper, for its Colour row, and whether
    // a picture is, for its Framing: the colour itself changes on every step
    // of a drag, and the pages are rebuilt from whatever they read.
    readonly property bool monochrome: Wallpaper.color !== ""
    readonly property bool framed: Wallpaper.parallax && Wallpaper.current !== ""
    // And whether there is a picture to go back to, which Monochrome needs
    // to turn off.
    readonly property bool pictures: Wallpaper.files.length > 0

    // The list's rows. The pages are rebuilt whole on any change, and
    // ScriptModel matches rebuilt objects by position, so a row unfolding
    // mid-page read as every row under it changing. The model holds one
    // object per entry id instead, kept for as long as the window is, so a
    // page with a row more is an insert where that row is: the rows round
    // it keep their delegates and slide (the list's transitions). Each
    // delegate shows its entry from `live`, which follows the pages.
    readonly property var live: {
        const out = {};
        for (const e of root.entries)
            out[e.id] = e;
        return out;
    }
    // Filled in place, never reassigned, so reading it is no dependency.
    readonly property var kept: ({})
    readonly property var rows: root.entries.map(e => {
        if (!root.kept[e.id])
            root.kept[e.id] = { id: e.id };
        return root.kept[e.id];
    })

    // --- the keys ------------------------------------------------------------
    // The search keeps the keys while you type. With it empty, Up and Down
    // walk the tabs and Right goes over to the page; with words in it, Left
    // and Right are the caret's and Down goes over to what they found. On the
    // page the arrows walk its controls the way a popup's do (Popup.qml):
    // Return or Space presses one, a field or pop-up button keeps the keys
    // until Return or Escape hands them back, and Left with nothing further
    // left comes back to the tabs. Typing on the page goes to the search.
    property Item keyItem: null

    // What a date and time format takes: the clock's, and the lock's.
    readonly property string dateTokens: "Date and time tokens can be combined.\nH/HH: 24h hour. h/hh: 12h hour with AP/ap.\nm/mm: minutes. s/ss: seconds.\nAP/ap: upper/lowercase AM/PM.\nd/dd: day. ddd/dddd: short/full weekday.\nM/MM: month. MMM/MMMM: short/full month name.\nyy/yyyy: year. Names use your locale.\nz/zzz: fractional seconds. t: time zone.\ntt/ttt: UTC offset without/with colon.\ntttt: full time zone name.\nPut literal text in single quotes.\nHour Format rewrites the hours here."
    // Why a weather format is refused: a braced word that is none of `tokens`
    // (a typo would show as typed), or no token at all unless they are
    // `optional`.
    function formatProblem(text: string, tokens: var, optional: var): string {
        const named = tokens.map(t => `{${t}}`);
        const list = named.slice(0, -1).join(", ") + " or " + named[named.length - 1];
        const stray = (text.match(/\{[^{}\s]*\}/g) ?? []).find(t => !named.includes(t));
        if (stray)
            return `${stray} isn't a token. Use ${list}.`;
        return optional || named.some(t => text.includes(t)) ? "" : `Include ${list}.`;
    }
    // A field or pop-up button chosen by Return or Space, entered on that
    // key's release: a pop-up button would take the release as a pick.
    property Item entering: null

    function keyTargets(): var {
        return KeyTargets.targets(list.contentItem, t => typeof t.keyPress === "function" || typeof t.keyStep === "function" || typeof t.keyFocus === "function");
    }

    function setKey(item: Item): void {
        if (root.keyItem && root.keyItem.keyed !== undefined)
            root.keyItem.keyed = false;
        root.keyItem = item;
        if (!item)
            return;
        if (item.keyed !== undefined)
            item.keyed = true;
        // Into view, clear of the faded edges; its top first if it is taller.
        const y = item.mapToItem(list.contentItem, 0, 0).y;
        list.cancelFlick();
        list.contentY = Math.min(y - list.topMargin, Math.max(list.contentY, y + item.height + list.bottomMargin - list.height));
    }

    // Over to the page, onto its first control in sight.
    function enterPage(): void {
        const all = root.keyTargets();
        const top = list.contentY + list.topMargin;
        const first = all.find(t => t.mapToItem(list.contentItem, 0, 0).y >= top) ?? all[0];
        if (!first)
            return;
        content.forceActiveFocus();
        root.setKey(first);
    }

    // Every key the box's controls pass on reaches here, the search's too.
    function pageKey(event: var): bool {
        const k = event.key;
        // From a field or pop-up button on the page, which is done with it.
        const passed = !content.activeFocus && !filter.activeFocus;
        // Escape closes the window, unless it is leaving a field the keys
        // brought you into (one putting its text back keeps it).
        if (k === Qt.Key_Escape && !(passed && root.keyItem)) {
            Preferences.hide();
            return true;
        }
        if (filter.activeFocus)
            return false;
        // The page takes the keys back from a control they brought you into,
        // or from the list once that control went away; one clicked into
        // keeps them. A field keeps Left and Right at either end.
        if (passed) {
            const focused = content.Window.activeFocusItem;
            if (!root.keyItem && focused !== list)
                return false;
            if (focused?.cursorPosition !== undefined && (k === Qt.Key_Left || k === Qt.Key_Right))
                return true;
            content.forceActiveFocus();
            if (k === Qt.Key_Escape || k === Qt.Key_Return || k === Qt.Key_Enter)
                return true;
        }
        const t = root.keyItem;
        switch (k) {
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            if (typeof t?.keyFocus === "function")
                root.entering = t;
            else if (typeof t?.keyPress === "function")
                t.keyPress();
            return true;
        case Qt.Key_Left:
        case Qt.Key_Right:
            if (typeof t?.keyStep === "function") {
                t.keyStep(k === Qt.Key_Right ? 1 : -1);
                return true;
            }
            break;
        case Qt.Key_Up:
        case Qt.Key_Down:
        case Qt.Key_Tab:
        case Qt.Key_Backtab:
            break;
        default:
            if (!/^[^\x00-\x1f\x7f]+$/.test(event.text) || event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                return false;
            filter.forceActiveFocus();
            filter.insert(filter.cursorPosition, event.text);
            return true;
        }
        const next = KeyTargets.neighbour(root.keyTargets(), t, k, list.contentItem);
        if (next)
            root.setKey(next);
        else if (k === Qt.Key_Left)
            filter.forceActiveFocus();
        return true;
    }

    function pageKeyReleased(event: var): bool {
        const t = root.entering;
        if (!t || event.isAutoRepeat || ![Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key))
            return false;
        root.entering = null;
        if (t === root.keyItem)
            t.keyFocus();
        return true;
    }

    // Weather Model lists each model's temperature now. Closing leaves the
    // page and its scroll for the next opening (Preferences.page).
    onOpenedChanged: {
        if (root.opened) {
            Weather.compareModels();
            return;
        }
        Preferences.page = root.pages[root.page]?.title ?? "";
        Preferences.scroll = root.query ? 0 : list.contentY - list.originY + list.topMargin;
    }

    function resume(): void {
        const page = root.pages.findIndex(p => p.title === Preferences.page);
        if (page < 0)
            return;
        list.resumeAt = Preferences.scroll;
        root.page = page;
        list.swap();
    }

    readonly property int boxWidth: 780
    readonly property int boxHeight: 620
    readonly property int boxPad: Theme.panelPadding
    readonly property int sideWidth: 168

    // --- opening on a popup's section ------------------------------------------
    // A popup's gear (SettingsGear) leaves its page and section in
    // Preferences.target: the window opens there, scrolled to the section,
    // and lights it twice. Asked again while open, it moves and lights again.
    property var flash: null
    property real flashLevel: 0

    function flashes(entry: var): bool {
        return root.flash !== null && !root.query && entry.page === root.flash.page
            && (!root.flash.section || entry.section === root.flash.section);
    }

    function takeTarget(): void {
        const target = Preferences.target;
        if (!target)
            return;
        Preferences.target = null;
        const page = root.pages.findIndex(p => p.title === target.page);
        if (page < 0)
            return;
        filter.text = "";
        root.page = page;
        root.flash = target;
        // After the page change has drawn its rows and put them at the top.
        flashTimer.restart();
    }

    Component.onCompleted: Preferences.target ? root.takeTarget() : root.resume()

    Connections {
        target: Preferences

        function onTargetChanged(): void {
            root.takeTarget();
        }
    }

    Timer {
        id: flashTimer

        interval: 30
        onTriggered: {
            const at = root.entries.findIndex(e => e.heading !== undefined && root.flashes(e));
            if (at > 0)
                list.positionViewAtIndex(at, ListView.Beginning);
            else
                list.resetPosition();
            flashing.restart();
        }
    }

    SequentialAnimation {
        id: flashing

        // Once the window has come in.
        PauseAnimation { duration: 180 }
        NumberAnimation { target: root; property: "flashLevel"; to: 1; duration: 160; easing.type: Easing.OutCubic }
        PauseAnimation { duration: 220 }
        NumberAnimation { target: root; property: "flashLevel"; to: 0.25; duration: 260; easing.type: Easing.InOutCubic }
        NumberAnimation { target: root; property: "flashLevel"; to: 1; duration: 160; easing.type: Easing.OutCubic }
        PauseAnimation { duration: 320 }
        NumberAnimation { target: root; property: "flashLevel"; to: 0; duration: 700; easing.type: Easing.InOutCubic }
        ScriptAction { script: root.flash = null }
    }

    // --- the pages -----------------------------------------------------------

    // Module mode controls, shared by both pills.
    readonly property var modules: ({
            audio: { title: "Volume", glyph: Theme.glyph.vol[Theme.glyph.vol.length - 1] },
            email: { title: "Mail", glyph: Theme.glyph.mailUnread },
            tasks: { title: "Tasks", glyph: Theme.glyph.tasks },
            updater: { title: "Updates", glyph: Theme.glyph.update },
            feeds: { title: "Feeds", glyph: Theme.glyph.feeds },
            bell: { title: "Notifications", glyph: Theme.glyph.notif },
            idle: { title: "Caffeine", glyph: Theme.glyph.idleOff },
            night: { title: "Night Mode", glyph: Theme.glyph.nightOff },
            sys: { title: "System", glyph: Theme.glyph.gauge },
            drives: { title: "Disks", glyph: Theme.glyph.drive },
            energy: { title: Energy.battery ? "Battery" : "Energy", glyph: Energy.battery ? Theme.glyph.battery[10] : Theme.glyph.plug },
            bluetooth: { title: "Bluetooth", glyph: Theme.glyph.bluetooth },
            network: { title: "Network", glyph: Theme.glyph.wifiStrength[Theme.glyph.wifiStrength.length - 1] },
            tray: { title: "Tray", glyph: Theme.glyph.tray },
            language: { title: "Keyboard Layout", glyph: Theme.glyph.keyboard },
            date: { title: "Date", glyph: Theme.glyph.calendar },
            time: { title: "Clock", glyph: Theme.glyph.clock },
            weather: { title: "Weather", glyph: Theme.glyph.weather },
            privacy: { title: "Privacy", glyph: Theme.glyph.mic },
            countdown: { title: "Timers", glyph: Theme.glyph.timer }
        })

    readonly property var pinOptions: [
        { value: "auto", label: "Auto" },
        { value: "pinned", label: "Pinned" },
        { value: "drawer", label: "Drawer" }
    ]

    // A module's fuller app (Settings.networkCommand and the rest), in that
    // module's section: what its right click and its popup's button open.
    function helperRow(key: string, text: string): var {
        return { type: "text", id: key, title: "Open With", text, keywords: "right click app", tooltip: "Opens on a right click on the module, and from its popup's button. Empty hides the button.",
            placeholder: "Not configured", get: () => Settings.values[key] ?? "", set: v => Settings.set(key, v.trim()),
            needs: { programs: Settings[key] ? [Settings.program(Settings[key])] : [] } };
    }

    // What each module is missing without these, said under its row with an
    // Install link: the ones that hide for want of a program, and the ones
    // whose right click opens one.
    readonly property var moduleNeeds: ({
            weather: ["python3"],
            updater: Settings.updateCheckCommand ? [] : ["checkupdates"],
            night: [NightMode.needs, "hyprsunset"].filter(name => name !== ""),
            network: Settings.networkCommand ? [Settings.program(Settings.networkCommand)] : [],
            bluetooth: Settings.bluetoothCommand ? [Settings.program(Settings.bluetoothCommand)] : [],
            drives: Settings.disksCommand ? [Settings.program(Settings.disksCommand)] : [],
            energy: ["powerprofilesctl", ...(Energy.battery && Settings.batteryCommand ? [Settings.program(Settings.batteryCommand)] : [])],
            sys: Settings.monitorCommand ? [Settings.program(Settings.monitorCommand), Tools.terminal] : [],
            email: ["notify-send"]
        })

    // What a module needs that Install cannot give: a service running when
    // the bar starts.
    readonly property var moduleNotes: ({
            network: Network.present ? "" : "Hidden: needs NetworkManager running when the bar starts."
        })

    function placement(key: string): var {
        const m = root.modules[key];
        return { type: "choice", id: "pin:" + key, title: m.title, glyph: m.glyph, options: root.pinOptions, get: () => DrawerPins.mode(key), set: v => DrawerPins.setMode(key, v),
            text: root.moduleNotes[key] ?? "", needs: { programs: root.moduleNeeds[key] ?? [] } };
    }

    function badgeSwitch(key: string): var {
        const m = root.modules[key];
        return { type: "toggle", id: key + "Badge", title: m.title, glyph: m.glyph,
            get: () => Settings.badgeShown(key), set: v => Settings.set(key + "Badge", v) };
    }

    // Running now, and kept in but not running, so it can still be let out.
    readonly property var trayRows: {
        const items = SystemTray.items.values.filter(item => !/^(blueman|nm-applet)/.test(item.id));
        const rows = items.map(item => root.trayRow(item.id, item.title || root.trayName(item.id), item.icon));
        for (const key of Object.keys(DrawerPins.pins))
            if (key.startsWith("tray:") && !items.some(item => "tray:" + item.id === key))
                rows.push(root.trayRow(key.slice(5), root.trayName(key.slice(5)) + " (not running)", ""));
        return rows.sort((a, b) => a.title.localeCompare(b.title));
    }

    // An app's name from its tray id, for one with no title. Not the tooltip,
    // which is the app's state ("DL speed: 5.3 MiB/s", "Connected. Athens");
    // Electron apps register as "<name>_status_icon_<n>".
    function trayName(id: string): string {
        return id.replace(/_status_icon_\d+$/, "");
    }

    function trayRow(id: string, title: string, icon: string): var {
        const key = "tray:" + id;
        return { type: "toggle", id: key, title, icon, glyph: Theme.glyph.tray, get: () => !DrawerPins.kept(key), set: v => DrawerPins.setMode(key, v ? "auto" : "drawer") };
    }

    // A row for anything the launcher can be told to leave out, under the id
    // Launcher filters on (see Settings.hiddenApps).
    function shownInLauncher(id: string, title: string, look: var): var {
        return Object.assign({ type: "toggle", id: "launcher:" + id, title, get: () => !Settings.hiddenApps.includes(id), set: v => {
                if (v === Settings.hiddenApps.includes(id))
                    Settings.toggleIn("hiddenApps", id);
            } }, look);
    }

    readonly property var appRows: {
        const rows = [];
        for (const e of DesktopEntries.applications.values.slice().sort((a, b) => a.name.localeCompare(b.name))) {
            const icon = AppIcons.themed(e.icon);
            rows.push(root.shownInLauncher(e.id, e.name, { icon: icon }));
            if (!Settings.showDesktopActions)
                continue;
            for (const a of e.actions ?? [])
                rows.push(root.shownInLauncher(e.id + ":" + a.id, e.name + " · " + a.name, { icon: a.icon || icon }));
        }
        return rows;
    }

    // The symbol that starts each launcher mode. Cleared, a field goes back to
    // its default. Built from a fixed list rather than Launcher.modes, which
    // changes with every symbol saved and would rebuild the field being typed in.
    readonly property var modeRows: [
        { key: "clipboard", title: "Clipboard", glyph: Theme.glyph.clipboard },
        { key: "windows", title: "Windows", glyph: Theme.glyph.launcherWindow },
        { key: "files", title: "Files", glyph: Theme.glyph.folder },
        { key: "text", title: "Text in Files", glyph: Theme.glyph.launcherText },
        { key: "tasks", title: "Plan", glyph: Theme.glyph.tasks },
        { key: "web", title: "Web Search", glyph: Theme.glyph.launcherWeb },
        { key: "music", title: "Music", glyph: Theme.glyph.launcherMusic },
        { key: "calc", title: "Calculator", glyph: Theme.glyph.launcherCalc },
        { key: "mail", title: "Mail", glyph: Theme.glyph.mailUnread },
        { key: "emoji", title: "Emoji", glyph: Theme.glyph.launcherEmoji },
        { key: "power", title: "Power", glyph: Theme.glyph.launcherPower },
        { key: "help", title: "Help", glyph: Theme.glyph.launcherHelp }
    ].map(mode => {
        const fallback = Settings.defaults.launcherPrefixes?.[mode.key] ?? "";
        const symbol = v => v.trim() || fallback;
        return { type: "text", id: "launcherPrefix:" + mode.key, title: mode.title, glyph: mode.glyph, fieldWidth: 36, placeholder: fallback,
            get: () => Settings.launcherPrefixes[mode.key],
            validate: v => Settings.launcherPrefixProblem(mode.key, symbol(v)),
            set: v => Settings.setLauncherPrefix(mode.key, symbol(v)) };
    })

    // Named for what they do rather than by Launcher's own titles, which
    // say which way they would flip right now ("Turn Wi-Fi off").
    readonly property var controlRows: [
        root.shownInLauncher("desktop:settings", "Settings", { glyph: Theme.glyph.settings }),
        root.shownInLauncher("desktop:mute", "Mute Sound", { glyph: Theme.glyph.vol[Theme.glyph.vol.length - 1] }),
        root.shownInLauncher("desktop:night", "Night Mode", { glyph: Theme.glyph.nightOff }),
        root.shownInLauncher("desktop:wifi", "Wi-Fi", { glyph: Theme.glyph.wifiStrength[Theme.glyph.wifiStrength.length - 1] }),
        root.shownInLauncher("desktop:bluetooth-power", "Bluetooth", { glyph: Theme.glyph.bluetooth })
    ]

    // A section for each module whose few settings need no page of their own,
    // under the name its popup goes by, A to Z: where the popup's gear opens.
    readonly property var moduleSections: [
        {
            title: Energy.battery ? "Battery" : "Energy",
            text: "The display turns off, then the machine sleeps, after this long without input. Caffeine and playing video hold both off.",
            rows: [
                { type: "dropdown", id: "displayOffMinutes", title: "Turn Display Off", options: Energy.waits(Energy.displayOffStops, Settings.displayOffMinutes),
                    get: () => Settings.displayOffMinutes, set: v => Settings.set("displayOffMinutes", v) },
                { type: "dropdown", id: "sleepMinutes", title: "Sleep", options: Energy.waits(Energy.sleepStops, Settings.sleepMinutes),
                    get: () => Settings.sleepMinutes, set: v => Settings.set("sleepMinutes", v) },
                root.helperRow("batteryCommand", Energy.battery ? "" : "Only on a machine with a battery.")
            ]
        },
        { title: "Bluetooth", rows: [root.helperRow("bluetoothCommand", "")] },
        { title: "Disks", rows: [root.helperRow("disksCommand", "")] },
        {
            title: "Display",
            rows: [
                { type: "text", id: "displayBus", title: "Monitor Bus", text: "Empty uses the first monitor.", tooltip: "The DDC/CI bus from ddcutil detect. A laptop's panel does not use this.", keywords: "brightness ddc",
                    placeholder: "Not configured", get: () => Settings.values.displayBus ?? "", set: v => Settings.set("displayBus", v.trim()) }
            ]
        },
        { title: "Network", rows: [root.helperRow("networkCommand", "")] },
        {
            // Ranges that cannot cross, so neither slider has to push the
            // other along.
            title: "System",
            text: "The thermometer is empty at Minimum and full at Maximum. Past Maximum it turns the warning colour and leaves the drawer.",
            rows: [
                { type: "slider", id: "thermometerMin", title: "Minimum", keywords: "temperature thermometer cpu scale cool",
                    from: 20, to: 60, step: 5, format: v => v + "°", get: () => Settings.thermometerMin, set: v => Settings.set("thermometerMin", v) },
                { type: "slider", id: "thermometerMax", title: "Maximum", keywords: "temperature thermometer cpu scale hot warning",
                    from: 65, to: 100, step: 5, format: v => v + "°", get: () => Settings.thermometerMax, set: v => Settings.set("thermometerMax", v) },
                root.helperRow("monitorCommand", "Runs in the terminal.")
            ]
        },
        {
            // The switch is these two buttons' alone, so it sits with them
            // and names them.
            title: "Updates",
            text: "How updates are found, and the Upgrade and Clean Up buttons in the updates popup.",
            rows: [
                { type: "text", id: "updateCheckCommand", title: "Check Command", text: "Prints one pending update per line. Empty uses checkupdates and yay.", placeholder: "checkupdates", get: () => Settings.updateCheckCommand, set: v => Settings.set("updateCheckCommand", v.trim()) },
                { type: "text", id: "updateCommand", title: "Upgrade Command", text: "Empty uses your package manager.", placeholder: "yay", get: () => Settings.values.updateCommand ?? "", set: v => Settings.set("updateCommand", v.trim()) },
                { type: "text", id: "cleanupCommand", title: "Clean Up Command", text: "Empty hides the Clean Up button.", placeholder: "Not configured", get: () => Settings.cleanupCommand, set: v => Settings.set("cleanupCommand", v.trim()) },
                { type: "toggle", id: "commandsInTerminal", title: "Open In Terminal", text: "Runs Upgrade and Clean Up in your terminal. Turn off when they open their own, like a dropdown.", get: () => Settings.commandsInTerminal, set: v => Settings.set("commandsInTerminal", v) }
            ]
        }
    ].sort((a, b) => a.title.localeCompare(b.title))

    readonly property var powerRows: Power.actions.map(p => root.shownInLauncher("power:" + p.key, p.name, { glyph: p.glyph }))

    // The feed's Look Back stops, in days: one to three weeks, one to eleven
    // months, a year.
    readonly property var lookBacks: [7, 14, 21, 30, 60, 90, 120, 150, 180, 210, 240, 270, 300, 330, 365]

    function lookBackLabel(stop: int): string {
        return stop < 3 ? `${stop + 1} wk` : stop < 14 ? `${stop - 2} mo` : "1 yr";
    }

    function feedAddressProblem(value: string): string {
        return /^https?:\/\/[^\s/?#]+(?:[/?#][^\s]*)?$/.test(value)
            ? "" : "Enter a full http:// or https:// feed address.";
    }

    function channelProblem(value: string): string {
        return /^(?:@[\w.-]+|UC[\w-]{22})$/.test(value)
            || /^https?:\/\/(?:www\.|m\.)?youtube\.com\/(?:@[\w.-]+|channel\/UC[\w-]{22})(?:[/?#][^\s]*)?$/.test(value)
            ? "" : "Enter a YouTube @handle, channel ID or channel link.";
    }

    // Gmail's inbox tabs, by the names its search takes (category:updates).
    readonly property var mailRows: [["primary", "Primary"], ["updates", "Updates"], ["promotions", "Promotions"], ["social", "Social"], ["forums", "Forums"]].map(([key, title]) => ({
                type: "toggle", id: "mail:" + key, title, get: () => Settings.mailCategories.includes(key), set: v => {
                    if (v !== Settings.mailCategories.includes(key))
                        Settings.toggleIn("mailCategories", key);
                }
            }))

    readonly property var connectedScreens: Quickshell.screens.map(s => s.name).filter(name => name)
    readonly property var displayRows: {
        const selected = Array.from(Settings.screens);
        const connected = root.connectedScreens;
        const active = selected.filter(name => connected.includes(name));
        const rows = [{ type: "toggle", id: "screens", title: "All Displays", enabled: connected.length > 0,
            get: () => Settings.screens.length === 0,
            set: v => Settings.set("screens", v ? [] : root.connectedScreens.slice()) }];
        if (selected.length)
            for (const name of [...new Set([...connected, ...selected])])
                rows.push({ type: "toggle", id: "screen:" + name, title: name + (connected.includes(name) ? "" : " (Disconnected)"),
                    enabled: !selected.includes(name) || (selected.length > 1 && (!connected.includes(name) || active.length > 1)),
                    get: () => Settings.screenOn(name), set: v => root.setDisplay(name, v) });
        return rows;
    }

    // Keep a selected display connected so editing visibility cannot hide every bar.
    function setDisplay(name: string, shown: bool): void {
        const selected = Array.from(Settings.screens);
        const next = shown ? [...new Set([...selected, name])] : selected.filter(n => n !== name);
        if (next.length && (!root.connectedScreens.length || next.some(n => root.connectedScreens.includes(n))))
            Settings.set("screens", next);
    }

    readonly property var layoutRows: [...new Set(Keyboard.layouts.map(l => l.name))].map(name => ({
        type: "text", id: "layout:" + name, title: name, placeholder: name.slice(0, 2).toUpperCase(),
        get: () => Settings.layoutNames[name] ?? "",
        set: v => {
            const names = Object.assign({}, Settings.layoutNames);
            if (v.trim()) names[name] = v.trim();
            else delete names[name];
            Settings.set("layoutNames", names);
        }
    }))

    readonly property var fontFamilies: Qt.fontFamilies().slice().sort((a, b) => a.localeCompare(b))

    // Keep a saved family selectable even if its font is currently missing.
    function fontOptions(current: string): var {
        const options = root.fontFamilies.map(name => ({ value: name, label: name }));
        if (!root.fontFamilies.includes(current))
            options.unshift({ value: current, label: current ? current + " (Unavailable)" : "Default" });
        return options;
    }

    function webApp(key: string): var {
        return { type: "dropdown", id: "webApp:" + key, title: "Open With", keywords: Settings.webAppDefinitions[key].title,
            tooltip: "Automatic uses an installed Chromium app when available, then the website.",
            options: Settings.webAppOptions(key), get: () => Settings.webApps[key] || "",
            set: v => Settings.set("webApps", Object.assign({}, Settings.webApps, { [key]: v })) };
    }

    readonly property var pages: [
        {
            title: "Bar",
            sections: [
                {
                    title: "Displays",
                    rows: root.displayRows
                },
                {
                    title: "Workspaces",
                    rows: [
                        { type: "toggle", id: "groupWindows", title: "Group Windows by App", tooltip: "A dot marks a group; click it to expand its windows.", get: () => Settings.groupWindows, set: v => Settings.set("groupWindows", v) }
                    ]
                }
            ]
        },
        {
            title: "Modules",
            sections: [
                {
                    title: "Module Visibility",
                    text: "Auto shows active modules. Pinned always shows them. Drawer keeps them behind the chevron.",
                    rows: [...ModulePlaces.centre, ...ModulePlaces.right].filter(k => root.modules[k]).map(k => root.placement(k))
                },
                {
                    title: "Tray Icons",
                    text: "Off keeps an icon in the drawer.",
                    rows: root.trayRows
                },
                ...root.moduleSections
            ]
        },
        {
            title: "Indicators",
            sections: [
                {
                    title: "Count Indicators",
                    text: "A dot marks a module with something waiting. Show Count puts the number in its place.",
                    rows: [
                        { type: "choice", id: "badgeCount", title: "Show Count",
                            options: [{ value: "never", label: "Never" }, { value: "hover", label: "On Hover" }, { value: "always", label: "Always" }],
                            get: () => Settings.badgeCount, set: v => Settings.set("badgeCount", v) },
                        ...Settings.badgeKeys.map(key => root.badgeSwitch(key))
                    ]
                }
            ]
        },
        {
            title: "Keyboard",
            sections: [
                {
                    title: "Keyboard Layout",
                    rows: [
                        { type: "toggle", id: "layoutChangeBounce", title: "Show And Bounce For 3s", tooltip: "Shows the module for three seconds and bounces once.", get: () => Settings.layoutChangeBounce, set: v => Settings.set("layoutChangeBounce", v) },
                        { type: "toggle", id: "layoutCapsLock", title: "Show Caps Lock", text: "The shift mark stands in for the label while it is on.", get: () => Settings.layoutCapsLock, set: v => Settings.set("layoutCapsLock", v) }
                    ]
                },
                {
                    title: "Keyboard Labels",
                    rows: root.layoutRows
                }
            ]
        },
        {
            title: "Appearance",
            sections: [
                {
                    title: "Fonts",
                    rows: [
                        { type: "dropdown", id: "font", title: "Interface Font", options: root.fontOptions(Settings.font), get: () => Settings.font, set: v => Settings.set("font", v) },
                        { type: "dropdown", id: "monoFont", title: "Monospaced Font", options: root.fontOptions(Settings.monoFont), get: () => Settings.monoFont, set: v => Settings.set("monoFont", v) }
                    ]
                },
                {
                    title: "Bar",
                    rows: [
                        { type: "slider", id: "pillDarkness", title: "Darken Pills", keywords: "dark darkness tint opacity glass", tooltip: "0% is the standard glass, 100% a solid dark pill. Popups keep their own glass.",
                            from: 0, to: 100, step: 5, format: v => v + "%", get: () => Math.round(Settings.pillDarkness * 100), set: v => Settings.set("pillDarkness", v) }
                    ]
                },
                {
                    title: "Wallpaper",
                    rows: [
                        // What only Monochrome or Parallax uses unfolds under its switch.
                        { type: "toggle", id: "wallpaperMonochrome", title: "Monochrome", text: root.monochrome && !root.pictures ? "On until the folder has a picture." : "A flat colour instead of a picture.",
                            enabled: !root.monochrome || root.pictures, get: () => Wallpaper.color !== "", set: v => Wallpaper.setMonochrome(v) },
                        ...(root.monochrome ? [{ type: "colour", id: "wallpaperColour", title: "Colour", keywords: "hex hue saturation value" }] : []),
                        { type: "text", id: "wallpaperDir", title: "Image Folder", placeholder: Settings.defaults.wallpaperDir, get: () => Settings.values.wallpaperDir, set: v => Settings.set("wallpaperDir", v.trim() || Settings.defaults.wallpaperDir) },
                        // The thumbnails and the framing speak for themselves, so
                        // no titles: each reads as part of the setting above it.
                        { type: "wallpapers", id: "wallpaperPicture", title: "", keywords: "picture image background thumbnails" },
                        { type: "toggle", id: "wallpaperParallax", title: "Parallax", text: "The picture pans as you switch workspaces.",
                            get: () => Wallpaper.parallax, set: v => Wallpaper.setParallax(v) },
                        ...(root.framed ? [{ type: "framing", id: "wallpaperFraming", title: "", keywords: "parallax framing zoom crop height" }] : [])
                    ]
                },
                // Only until the bar shows it: the bar asks for Themis by name
                // (shell.qml), and falls back to plain icons without it. One
                // installed since the bar started waits for a restart.
                ...(Tools.has("themis") && Tools.themisAtStart ? [] : [{
                    title: "Icons",
                    rows: [
                        { type: "info", id: "themis", title: "App Icons", needs: { feature: "The bar's monochrome look", programs: ["themis"] } }
                    ]
                }])
            ]
        },
        {
            title: "Lock Screen",
            sections: [
                {
                    title: "Show",
                    text: "What the glass shows over the password.",
                    rows: [
                        { type: "toggle", id: "lockClock", title: "Time", get: () => Settings.lockClock, set: v => Settings.set("lockClock", v) },
                        { type: "toggle", id: "lockNotifications", title: "Notifications", tooltip: "The latest three, and how many more.", get: () => Settings.lockNotifications, set: v => Settings.set("lockNotifications", v) },
                        { type: "toggle", id: "lockPreviews", title: "Show Previews", text: "Off shows only the app and when.", enabled: Settings.lockNotifications, get: () => Settings.lockPreviews, set: v => Settings.set("lockPreviews", v) },
                        { type: "toggle", id: "lockPower", title: "Sleep, Restart and Shut Down", text: "Buttons along the foot of the screen.", tooltip: "Restart and Shut Down ask for a second press. Anyone at the computer can use them, as with its power button.", get: () => Settings.lockPower, set: v => Settings.set("lockPower", v) }
                    ]
                },
                {
                    title: "Date and Time",
                    rows: [
                        { type: "choice", id: "lockTwelveHour", title: "Hour Format", tooltip: "Rewrites the hours in Time Format.", enabled: Settings.lockClock,
                            options: [{ value: false, label: "24h" }, { value: true, label: "12h" }], get: () => Settings.lockTwelveHour, set: v => Settings.setLockTwelveHour(v) },
                        { type: "toggle", id: "lockSmallAmPm", title: "Smaller AM/PM", enabled: Settings.lockClock && Settings.lockTwelveHour,
                            get: () => Settings.lockSmallAmPm, set: v => Settings.set("lockSmallAmPm", v) },
                        { type: "text", id: "lockDateLine", title: "Date and Weather", text: "Over the time. Blank shows neither.", fieldWidth: 250,
                            tooltip: "The date first, in date tokens; the weather from the first word with a weather token on, once a location is set.\n\n"
                                + "Weather tokens:\n{icon}: this hour's weather icon. {temp}: the temperature now.\n{avgicon} and {worsticon}: the next six hours' average and worst icons.\n{avgtemp} and {avgdesc}: the next six hours' average temperature and sky in words.\n{desc}: the sky in words, such as Partly cloudy.\n{high} and {low}: today's.\nTemperatures are bare numbers; add ° or a unit as you like.\nAfter the first, other text appears as typed.\n\n"
                                + root.dateTokens.replace(/\nHour Format rewrites the hours here\.$/, "") + "\n\nExample: ddd d  {icon} {temp}°  {desc}",
                            validate: v => root.formatProblem(v, Settings.lockWeatherTokens, true),
                            get: () => Settings.lockDateLine, set: v => Settings.set("lockDateLine", v) },
                        { type: "text", id: "lockTimeFormat", title: "Time Format", tooltip: root.dateTokens, enabled: Settings.lockClock,
                            get: () => Settings.lockTimeFormat, set: v => Settings.set("lockTimeFormat", v) },
                        { type: "choice", id: "lockCase", title: "Letter Case",
                            options: [{ value: "normal", label: "Default" }, { value: "uppercase", label: "UPPER" }, { value: "lowercase", label: "lower" }], get: () => Settings.lockCase, set: v => Settings.set("lockCase", v) }
                    ]
                },
                {
                    title: "Password",
                    rows: [
                        { type: "toggle", id: "lockAsTyped", title: "PIN Mode",
                            text: Settings.lockAsTyped && !Settings.lockPasswordLength ? "Type your password's length below to start." : "Unlocks without Return, like a phone's PIN.",
                            tooltip: "Return still works. Wrong tries count toward the system's lockout, as with Return.\nAfter one, from a typo or a length that no longer fits, the lock waits for Return until you are in.",
                            get: () => Settings.lockAsTyped, set: v => Settings.set("lockAsTyped", v) },
                        // The risk, while it is taken.
                        ...(Settings.lockAsTyped ? [{ type: "notice", id: "lockPinRisk", title: "PIN Mode Gives Away Your Password's Length",
                            text: "Anyone at your computer can tell how long your password is, by counting the keys until it checks. That makes a short one easier to guess."
                                + "\n\nFine with a password of 12 characters or more on a computer that stays at home. Leave it off on a laptop you take out." }] : []),
                        { type: "text", id: "lockPasswordLength", title: "Password Length", fieldWidth: 56,
                            tooltip: "Kept in plain text in this computer's settings.json.",
                            enabled: Settings.lockAsTyped,
                            validate: v => v === "" || /^[0-9]+$/.test(v) && Number(v) >= 1 && Number(v) <= 256 ? "" : "A number of characters, like 12.",
                            get: () => Settings.lockPasswordLength || "", set: v => Settings.set("lockPasswordLength", Number(v) || 0) }
                    ]
                }
            ]
        },
        {
            title: "Date & Time",
            // GeoNames' licence (CC BY 4.0) asks for a visible credit: the
            // clock's city search.
            credit: { text: "City names by GeoNames.org", url: "https://www.geonames.org/" },
            sections: [
                {
                    title: "Display",
                    rows: [
                        { type: "choice", id: "twelveHour", title: "Hour Format", tooltip: "Every time the shell shows: the clock, alarms, the calendar, mail, weather and Night Mode.", options: [{ value: false, label: "24h" }, { value: true, label: "12h" }], get: () => Settings.twelveHour, set: v => Settings.setTwelveHour(v) },
                        { type: "toggle", id: "smallAmPm", title: "Smaller AM/PM", tooltip: "For 12h times on the bar and in popups.", get: () => Settings.smallAmPm, set: v => Settings.set("smallAmPm", v) },
                        { type: "choice", id: "dateOrder", title: "Date Order", tooltip: "How a typed date reads, as in the launcher's , line.\nWithout a year it is the next one to come.\n2026-11-20 always reads the same.", options: [{ value: "dmy", label: "D/M/Y" }, { value: "mdy", label: "M/D/Y" }, { value: "ymd", label: "Y/M/D" }], get: () => Settings.dateOrder, set: v => Settings.set("dateOrder", v) }
                    ]
                },
                {
                    // The date module and its calendar popup.
                    title: "Date",
                    text: "The date on the bar, and the app its calendar opens.",
                    rows: [
                        { type: "text", id: "dateFormat", title: "Custom Format", tooltip: root.dateTokens, placeholder: Settings.defaults.dateFormat, get: () => Settings.dateFormat, set: v => Settings.set("dateFormat", v || Settings.defaults.dateFormat) },
                        { type: "choice", id: "dateCase", title: "Letter Case", options: [{ value: "normal", label: "Default" }, { value: "capitalize", label: "Capitalize" }, { value: "uppercase", label: "UPPER" }, { value: "lowercase", label: "lower" }], get: () => Settings.dateCase, set: v => Settings.set("dateCase", v) },
                        root.webApp("calendar")
                    ]
                },
                {
                    title: "Clock",
                    text: "The time on the bar.",
                    rows: [
                        { type: "text", id: "timeFormat", title: "Custom Format", tooltip: root.dateTokens, placeholder: Settings.defaults.timeFormat, get: () => Settings.timeFormat, set: v => Settings.set("timeFormat", v || Settings.defaults.timeFormat) },
                        { type: "choice", id: "timeCase", title: "Letter Case", tooltip: "Also sets AM/PM's case wherever a time shows.", options: [{ value: "normal", label: "Default" }, { value: "uppercase", label: "UPPER" }, { value: "lowercase", label: "lower" }], get: () => Settings.timeCase, set: v => Settings.set("timeCase", v) }
                    ]
                }
            ]
        },
        {
            title: "Weather",
            // Open-Meteo's licence (CC BY 4.0) asks for a visible credit.
            credit: { text: "Weather data by Open-Meteo.com", url: "https://open-meteo.com/" },
            sections: [
                {
                    title: "Location",
                    text: "Used for weather and automatic Night Mode.",
                    rows: [{ type: "location", id: "weatherLocation", title: "Change Location", keywords: "city postal code sunrise sunset" }]
                },
                {
                    title: "Display",
                    rows: [
                        { type: "choice", id: "weatherDisplay", title: "Bar Forecast", tooltip: "Average weights the next six hours by duration. Worst shows the conditions and temperature at the worst hour. Today uses a daylight icon and the day's average temperature. Temperatures follow Feels Like.",
                            options: [{ value: "hour", label: "Current Weather" }, { value: "average", label: "Next 6 Hours Average" }, { value: "worst", label: "Next 6 Hours Worst" }, { value: "day", label: "Today" }],
                            get: () => Settings.weatherDisplay, set: v => Settings.set("weatherDisplay", v) },
                        { type: "text", id: "weatherFormat", title: "Custom Format", tooltip: "{icon}: weather icon. {temp}: temperature.\nUse either token on its own, or both in either order. Other text appears as typed.\n{temp} is the bare number; add ° or a unit as you like.\nExamples: {icon} {temp}°, {temp}°C {icon}.",
                            placeholder: "{icon}{temp}°", validate: v => root.formatProblem(v, ["icon", "temp"]),
                            get: () => Settings.weatherFormat, set: v => Settings.set("weatherFormat", v) },
                        { type: "choice", id: "weatherUnit", title: "Temperature Unit",
                            options: [{ value: "celsius", label: "Celsius" }, { value: "fahrenheit", label: "Fahrenheit" }, { value: "kelvin", label: "Kelvin" }],
                            get: () => Settings.weatherUnit, set: v => Settings.set("weatherUnit", v) }
                    ]
                },
                {
                    title: "Forecast",
                    rows: [
                        { type: "choice", id: "weatherModel", title: "Weather Model", text: Weather.modelAbout,
                            tooltip: "Each model shows its temperature this hour. Pick the one closest to a thermometer near you.",
                            options: Weather.modelOptions, get: () => Weather.model, set: v => Settings.set("weatherModel", v) }
                    ]
                }
            ]
        },
        {
            title: "Launcher",
            sections: [
                {
                    title: "Mode Symbols",
                    text: "The character that starts each mode.",
                    rows: [
                        { type: "choice", id: "launcherHints", title: "Show in Search Field", tooltip: "While nothing is typed. Cycle shows a few at a time; All shows every one, in place of Search when they need the room.",
                            options: [{ value: "off", label: "Off" }, { value: "cycle", label: "Cycle" }, { value: "all", label: "All" }],
                            get: () => Settings.launcherHints, set: v => Settings.set("launcherHints", v) },
                        { type: "toggle", id: "launcherHelpHint", title: "Show Help", tooltip: "Includes ? help, which lists every mode and your keybinds. With the symbols off, it is shown on its own.",
                            get: () => Settings.launcherHelpHint, set: v => Settings.set("launcherHelpHint", v) }
                    ].concat(root.modeRows)
                },
                {
                    title: "File Search",
                    rows: [
                        { type: "text", id: "fileSearchIgnore", title: "Ignore File", tooltip: "Extra patterns in fd's ignore-file format. Empty uses fd's normal rules.", placeholder: "No extra ignore file", get: () => Settings.values.fileSearchIgnore ?? "", set: v => Settings.set("fileSearchIgnore", v.trim()) }
                    ]
                },
                {
                    title: "Controls",
                    rows: root.controlRows
                },
                {
                    title: "Power",
                    rows: root.powerRows
                }
            ]
        },
        {
            title: "Web Search",
            sections: [
                {
                    title: "Web Search",
                    rows: [
                        { type: "shortcuts", id: "webShortcuts", title: "Web Shortcuts", text: "Type the web search symbol plus a character to choose a shortcut. Use %s in the URL for your search text.",
                            tooltip: "Leave Character blank on one entry to make it the default search. Otherwise the first entry is used. URLs without %s open directly.",
                            get: () => Settings.webShortcuts, set: v => Settings.set("webShortcuts", v) }
                    ]
                }
            ]
        },
        {
            title: "Launcher Apps",
            sections: [
                {
                    title: "Desktop Actions",
                    rows: [
                        { type: "toggle", id: "showDesktopActions", title: "Include App Shortcuts", tooltip: "App actions such as New Private Window.", get: () => Settings.showDesktopActions, set: v => Settings.set("showDesktopActions", v) }
                    ]
                },
                {
                    title: "Apps",
                    text: "Off hides an app or shortcut from launcher results.",
                    rows: root.appRows
                }
            ]
        },
        {
            title: "Default Apps",
            sections: [
                {
                    title: "Default Apps",
                    rows: [
                        { type: "text", id: "terminal", title: "Terminal", text: "Empty uses the first of kitty, foot, alacritty and ghostty installed.", tooltip: "Must accept --title=<title> and -e <command>.",
                            placeholder: Tools.terminal || "None found", get: () => Settings.values.terminal ?? "", set: v => Settings.set("terminal", v.trim()),
                            needs: { programs: [Tools.terminal] } },
                        { type: "text", id: "editor", title: "Editor", placeholder: Quickshell.env("EDITOR") || "nvim", get: () => Settings.values.editor ?? "", set: v => Settings.set("editor", v.trim()) },
                        { type: "text", id: "fileManager", title: "File Manager", tooltip: "Flags may follow the program name.", placeholder: Settings.defaults.fileManager, get: () => Settings.values.fileManager, set: v => Settings.set("fileManager", v.trim() || Settings.defaults.fileManager) }
                    ]
                },
                {
                    title: "Other Commands",
                    rows: [
                        { type: "text", id: "sessionSaveCommand", title: "Session Save Command", text: "Runs before logging out.", placeholder: "Not configured", get: () => Settings.sessionSaveCommand, set: v => Settings.set("sessionSaveCommand", v.trim()) },
                        { type: "text", id: "installCommand", title: "Install Command", text: "Install runs it with package names after it: Arch's, unless packageNames renames them.", placeholder: Tools.installCommand || "Not configured", get: () => Settings.values.installCommand ?? "", set: v => Settings.set("installCommand", v.trim()) }
                    ]
                }
            ]
        },
        {
            title: "Notifications",
            sections: [
                {
                    title: "Notifications",
                    rows: [
                        { type: "list", id: "ephemeralNotificationApps", title: "Ephemeral Apps", text: "Notifications from these apps disappear when their notice ends.",
                            tooltip: "Use the app name shown in a notification. Letter case is ignored. Opening a notification in the centre keeps it for later.",
                            placeholder: "App name", get: () => Settings.ephemeralNotificationApps, set: v => Settings.set("ephemeralNotificationApps", v) },
                        { type: "list", id: "ephemeralNotificationSummaries", title: "Ephemeral Titles", text: "Notifications whose title contains one of these disappear the same way.",
                            tooltip: "For programs that speak through the terminal they run in, so the app name is the terminal's. Letter case is ignored.",
                            placeholder: "Words in the title", get: () => Settings.ephemeralNotificationSummaries, set: v => Settings.set("ephemeralNotificationSummaries", v) }
                    ]
                }
            ]
        },
        {
            title: "Music",
            sections: [
                {
                    title: "Music",
                    rows: [
                        { type: "toggle", id: "showMpris", title: "Show Now Playing", tooltip: "Media from browsers and other MPRIS apps.", get: () => Settings.showMpris, set: v => Settings.set("showMpris", v) },
                        { type: "toggle", id: "scrollMusicTitles", title: "Scroll Long Titles", get: () => Settings.scrollMusicTitles, set: v => Settings.set("scrollMusicTitles", v) },
                        { type: "text", id: "mpdSocket", title: "MPD Socket", placeholder: Settings.defaults.mpdSocket, get: () => Settings.values.mpdSocket, set: v => Settings.set("mpdSocket", v.trim() || Settings.defaults.mpdSocket) },
                        { type: "text", id: "mpdConfig", title: "MPD Config", tooltip: "Applying equalizer changes backs up this file and briefly restarts MPD.", placeholder: Settings.defaults.mpdConfig, get: () => Settings.values.mpdConfig, set: v => Settings.set("mpdConfig", v.trim() || Settings.defaults.mpdConfig) }
                    ]
                }
            ]
        },
        {
            title: "Tasks",
            sections: [
                {
                    title: "Tasks",
                    rows: [
                        root.webApp("tasks"),
                        { type: "dropdown", id: "defaultTaskList", title: "Default List", tooltip: "Unavailable lists fall back to the first list.", placeholder: "No task lists available", options: Tasks.lists.map(l => ({ value: l.id, label: l.title })), get: () => Tasks.defaultList.id, set: v => Settings.set("defaultTaskList", v) }
                    ]
                }
            ]
        },
        {
            title: "Feeds",
            sections: [
                {
                    title: "Feeds",
                    text: "Your YouTube subscriptions are followed already. Add extra channels or RSS and Atom feeds below.",
                    rows: [
                        { type: "list", id: "feedChannels", title: "Extra YouTube Channels", placeholder: "@handle or channel link", validate: root.channelProblem, get: () => Settings.feedChannels, set: v => Settings.set("feedChannels", v) },
                        { type: "slider", id: "feedDays", title: "Look Back", tooltip: "How old a video can be and still be listed.", from: 0, to: root.lookBacks.length - 1, step: 1, format: root.lookBackLabel,
                            get: () => root.lookBacks.reduce((best, days, i) => Math.abs(days - Settings.feedDays) < Math.abs(root.lookBacks[best] - Settings.feedDays) ? i : best, 0),
                            set: v => Settings.set("feedDays", root.lookBacks[v]) },
                        { type: "list", id: "feedUrls", title: "RSS Feeds", tooltip: "RSS or Atom feed addresses, shown under the videos. Leave a title blank to use the feed's own title.", placeholder: "https://example.com/feed.xml", validate: root.feedAddressProblem, get: () => Settings.feedUrls, set: v => Settings.set("feedUrls", v),
                            getTitle: url => Settings.feedTitles[url] ?? "", setTitle: (url, title) => Settings.setFeedTitle(url, title) }
                    ]
                }
            ]
        },
        {
            title: "Mail",
            sections: [
                {
                    title: "Mail",
                    rows: [
                        root.webApp("gmail"),
                        { type: "text", id: "downloadsDir", title: "Downloads Folder", placeholder: Settings.defaults.downloadsDir, get: () => Settings.values.downloadsDir || Settings.defaults.downloadsDir, set: v => Settings.set("downloadsDir", v.trim() || Settings.defaults.downloadsDir) }
                    ]
                },
                {
                    title: "Mail Inbox Tabs",
                    text: "Count and announce unread mail from these tabs. None selected includes the whole inbox; other tabs fold into Other.",
                    rows: root.mailRows
                }
            ]
        },
        {
            title: "Accessibility",
            sections: [
                {
                    title: "Transparency",
                    rows: [
                        { type: "toggle", id: "reduceTransparency", title: "Reduce Transparency", text: "Use thick frosted glass instead of clear glass.", get: () => Settings.reduceTransparency, set: v => Settings.set("reduceTransparency", v) }
                    ]
                }
            ]
        }
    ]

    // The list as drawn: the open page, or with a filter typed, whatever
    // matches it on any page. The sections' words stand aside while
    // filtering, so the hits sit close together.
    readonly property var entries: {
        const terms = root.query.toLowerCase().split(/\s+/).filter(t => t);
        const out = [];
        root.pages.forEach((page, p) => {
            if (!terms.length && p !== root.page)
                return;
            for (const section of page.sections) {
                const rows = terms.length ? section.rows.filter(r => {
                    const labels = r.type === "choice" ? r.options.map(o => o.label) : [];
                    const words = [page.title, section.title, r.title, r.text ?? "", r.tooltip ?? "", r.keywords ?? "", ...labels].join(" ").toLowerCase();
                    return terms.every(t => words.includes(t));
                }) : section.rows;
                if (!rows.length)
                    continue;
                const title = terms.length ? page.title + " · " + section.title : section.title;
                out.push({ id: "#" + page.title + "/" + section.title, heading: title, text: terms.length ? "" : (section.text ?? ""), page: page.title, section: section.title });
                rows.forEach((r, i) => out.push({ id: page.title + "/" + r.id, setting: r, last: i === rows.length - 1, page: page.title, section: section.title }));
            }
        });
        return out;
    }

    // --- the box -------------------------------------------------------------

    BackdropProbe {
        id: under

        screen: root.screen
        area: Qt.rect(Math.round((root.width - root.boxWidth) / 2), Math.round((root.height - root.boxHeight) / 2), root.boxWidth, root.boxHeight)
        active: true
    }

    RectangularShadow {
        x: box.x
        y: box.y
        width: box.width
        height: box.height
        visible: root.presenting
        opacity: root.contentAlpha
        offset.y: Theme.shadowY
        radius: box.radius
        blur: Theme.shadowBlur
        color: Theme.shadow
    }

    Rectangle {
        id: box

        x: Math.round((root.width - root.boxWidth - root.extraWidth) / 2)
        y: Math.round((root.height - root.boxHeight) / 2)
        width: Math.round(root.boxWidth + root.extraWidth)
        height: root.boxHeight
        visible: root.presenting
        clip: true
        radius: Theme.panelRadius
        color: Theme.frostOver(under.luma)

        // Keep the glass above the compositor's blur cutoff until the final fade.
        layer.enabled: root.exitBlur > 0
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 16
            blur: root.exitBlur
            opacity: 1 - Math.max(0, (root.exitBlur - 0.4) / 0.6)
        }

        Rim {
            anchors.fill: parent
            radius: box.radius
            z: 10
        }

        // Clicks on the box stay on it rather than dismissing it.
        MouseArea {
            anchors.fill: parent
        }

        Item {
            id: content

            // Animate the surrounding glass without rewrapping the settings text.
            x: Math.round((box.width - width) / 2)
            width: root.boxWidth
            height: root.boxHeight
            opacity: root.contentAlpha

            // The page's keys (pageKey above), with the focus here while they
            // walk it, and Escape from anywhere in the box.
            Keys.onPressed: event => event.accepted = root.pageKey(event)
            Keys.onReleased: event => event.accepted = root.pageKeyReleased(event)

            // The pointer moving takes the page back from the keys, as in a
            // popup. Moved, not merely re-reported as the page scrolls under it.
            HoverHandler {
                property point last

                onPointChanged: {
                    const p = point.scenePosition;
                    if (p.x === last.x && p.y === last.y)
                        return;
                    last = p;
                    if (root.keyItem)
                        root.setKey(null);
                }
            }

            // --- the sidebar ---------------------------------------------

            Column {
                x: root.boxPad
                y: root.boxPad
                width: root.sideWidth - 2 * root.boxPad
                spacing: 2

                Rectangle {
                    id: filterBox
                    width: parent.width
                    height: 26
                    radius: Theme.selectionRadius
                    color: Theme.well

                    Glyph {
                        x: Theme.popupInset
                        height: parent.height
                        text: Theme.glyph.launcher
                        fontSize: Theme.captionSize
                        color: Theme.label2
                    }

                    TextInput {
                        id: filter
                        Accessible.name: "Search settings"

                        anchors.fill: parent
                        anchors.leftMargin: 26
                        anchors.rightMargin: 8
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        color: Theme.fg
                        selectionColor: Theme.textSelection
                        selectedTextColor: Theme.fg
                        cursorDelegate: TextCaret { textInput: filter }
                        selectByMouse: true
                        font.family: Theme.bodyFont
                        font.pixelSize: Theme.popupTextSize
                        focus: true
                        onTextChanged: root.query = text
                        onActiveFocusChanged: if (activeFocus)
                            root.setKey(null)
                        Component.onCompleted: forceActiveFocus()

                        TextMenu {
                            frame: filterBox
                        }

                        PopupText {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !filter.text
                            text: "Search"
                            color: Theme.label3
                        }

                        Keys.onPressed: function (event) {
                            if (event.key === Qt.Key_Escape && filter.text) {
                                filter.text = "";
                            } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                                filter.text = "";
                                root.page = (root.page + (event.key === Qt.Key_Tab ? 1 : root.pages.length - 1)) % root.pages.length;
                            } else if ((event.key === Qt.Key_Up || event.key === Qt.Key_Down) && !filter.text) {
                                root.page = Math.max(0, Math.min(root.pages.length - 1, root.page + (event.key === Qt.Key_Down ? 1 : -1)));
                            } else if (event.key === Qt.Key_Right && !filter.text || event.key === Qt.Key_Down) {
                                root.enterPage();
                            } else {
                                return;
                            }
                            event.accepted = true;
                        }
                    }
                }

                Item {
                    width: 1
                    height: 8
                }

                Flickable {
                    id: sidebar

                    width: parent.width
                    height: root.boxHeight - 2 * root.boxPad - y
                    contentHeight: tabsColumn.height
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    SmoothScroll { view: sidebar }
                    Controls.ScrollBar.vertical: SettingsScrollBar {
                        id: tabScroll
                        Accessible.name: "Settings tabs"
                    }

                    // Keyboard tab changes keep the selected tab within view.
                    function revealPage(): void {
                        const tab = tabs.itemAt(root.page);
                        if (!tab) return;
                        sidebar.cancelFlick();
                        sidebar.contentY = Math.max(0, Math.min(sidebar.contentHeight - sidebar.height,
                            tab.y < sidebar.contentY ? tab.y : Math.max(sidebar.contentY, tab.y + tab.height - sidebar.height)));
                    }

                    Connections {
                        target: root
                        function onPageChanged(): void { Qt.callLater(sidebar.revealPage); }
                    }

                    Column {
                        id: tabsColumn
                        width: sidebar.width - 8
                        spacing: 2

                        Repeater {
                            id: tabs
                            model: root.pages

                            PopupRow {
                                id: tab

                                required property var modelData
                                required property int index
                                readonly property bool open: root.page === index && !root.query

                                name: tab.modelData.title
                                width: parent.width
                                height: 26
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: {
                                    filter.text = "";
                                    root.page = index;
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Theme.selectionRadius
                                    color: Theme.selectionStrong
                                    visible: tab.open
                                }

                                PopupText {
                                    x: Theme.popupInset
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: tab.modelData.title
                                    font.weight: tab.open ? Font.DemiBold : Font.Normal
                                    color: tab.open ? Theme.fg : Theme.label2
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                x: root.sideWidth
                width: Theme.pillBorder
                height: parent.height
                color: Theme.stroke
            }

            // --- the page ------------------------------------------------

            ListView {
                id: list

                // In the accessibility tree as a list to scroll, half a view a step.

                Accessible.role: Accessible.List

                Accessible.name: "Settings"

                Accessible.onScrollUpAction: contentY = Math.max(originY, contentY - height / 2)

                Accessible.onScrollDownAction: contentY = Math.min(originY + Math.max(0, contentHeight - height), contentY + height / 2)

                x: root.sideWidth + Theme.pillBorder + root.boxPad
                // The whole height, padded inside rather than out, so the
                // list scrolls on under the box's edges instead of stopping
                // short of them.
                width: content.width - x - root.boxPad
                height: root.boxHeight
                topMargin: root.boxPad
                bottomMargin: root.boxPad
                clip: true
                layer.enabled: contentHeight + topMargin + bottomMargin > height
                layer.effect: ScrollEdges {
                    view: list
                }
                boundsBehavior: Flickable.StopAtBounds
                // The page's keys are pageKey's, even when the focus falls back
                // here from a control that went away.
                keyNavigationEnabled: false

                SmoothScroll { view: list }
                Controls.ScrollBar.vertical: SettingsScrollBar {
                    id: pageScroll
                    parent: content
                    anchors.top: list.top
                    anchors.bottom: list.bottom
                    anchors.right: parent.right
                    anchors.rightMargin: 3
                    anchors.topMargin: root.boxPad
                    anchors.bottomMargin: root.boxPad
                    Accessible.name: "Settings page"
                }

                // A page, and a new search, start at their top, and swap
                // their rows without the motion below.
                Connections {
                    target: root

                    function onPageChanged(): void {
                        list.swap();
                    }

                    function onQueryChanged(): void {
                        list.swap();
                    }
                }

                function swap(): void {
                    list.swapping = true;
                    swapped.restart();
                    Qt.callLater(list.resetPosition);
                }

                // Rows that come and go while the page stays (what a switch
                // unfolds, PIN Mode's warning) fade in and out, and the rows
                // under them slide to make room. The view sets its transitions
                // up at its next layout, which comes after `swapping` is set.
                property bool swapping: false

                Timer {
                    id: swapped
                    interval: 250
                    onTriggered: list.swapping = false
                }

                add: Transition {
                    enabled: !list.swapping
                    NumberAnimation {
                        property: "opacity"
                        from: 0
                        to: 1
                        duration: Theme.fadeMs
                        easing.type: Easing.InOutQuad
                    }
                }

                remove: Transition {
                    enabled: !list.swapping
                    NumberAnimation {
                        property: "opacity"
                        to: 0
                        duration: Theme.fadeMs / 2
                        easing.type: Easing.InOutQuad
                    }
                }

                displaced: Transition {
                    enabled: !list.swapping
                    NumberAnimation {
                        property: "y"
                        duration: Theme.fadeMs
                        easing.type: Easing.InOutQuad
                    }
                    // An entry caught mid-fade by another change ends whole.
                    NumberAnimation {
                        property: "opacity"
                        to: 1
                        duration: Theme.fadeMs
                    }
                }

                // ScriptModel changes can move the origin; position after its
                // rows settle. At the top, or on opening where the last
                // opening left off (resume).
                property real resumeAt: 0

                function resetPosition(): void {
                    list.cancelFlick();
                    list.forceLayout();
                    list.positionViewAtBeginning();
                    const end = Math.max(0, list.contentHeight + list.topMargin + list.bottomMargin - list.height);
                    list.contentY = list.originY - list.topMargin + Math.min(list.resumeAt, end);
                    list.resumeAt = 0;
                }

                model: ScriptModel {
                    values: root.rows
                }

                // Whom a page's data comes from, after its last row at the
                // right, as a link to them (Weather's Open-Meteo).
                footer: Item {
                    readonly property var credit: root.query ? null : root.pages[root.page]?.credit ?? null

                    width: list.width
                    height: credit ? 24 + creditText.implicitHeight : 0
                    visible: !!credit

                    PopupText {
                        id: creditText
                        anchors.right: parent.right
                        anchors.rightMargin: Theme.popupInset
                        anchors.bottom: parent.bottom
                        textFormat: Text.RichText
                        text: parent.credit ? `<a href="${parent.credit.url}" style="color: ${Theme.label2}">${parent.credit.text}</a>` : ""
                        color: Theme.label2
                        font.pixelSize: Theme.footnoteSize
                        onLinkActivated: link => Qt.openUrlExternally(link)
                    }
                }

                delegate: Loader {
                    id: entry

                    required property var modelData

                    // The entry as the pages have it now, and the last one
                    // while it fades out after leaving them.
                    readonly property var current: root.live[entry.modelData.id] ?? null
                    property var shown: current
                    onCurrentChanged: if (current)
                        shown = current

                    width: list.width
                    sourceComponent: shown.heading !== undefined ? heading
                        : shown.setting.type === "location" ? weatherLocation
                        : shown.setting.type === "notice" ? notice : row

                    // The flashed section's band, drawn a piece per entry: the
                    // heading's rounds its top, the last row's its foot.
                    Rectangle {
                        readonly property bool head: entry.shown.heading !== undefined
                        readonly property int air: 6

                        z: -1
                        visible: opacity > 0
                        opacity: root.flashes(entry.shown) ? root.flashLevel : 0
                        y: head ? (entry.item?.topPadding ?? 0) - air : 0
                        width: parent.width
                        height: entry.height - y + (entry.shown.last ? air : 0)
                        topLeftRadius: head ? Theme.selectionRadius : 0
                        topRightRadius: topLeftRadius
                        bottomLeftRadius: entry.shown.last ? Theme.selectionRadius : 0
                        bottomRightRadius: bottomLeftRadius
                        color: Theme.selection
                    }

                    Component {
                        id: weatherLocation
                        WeatherLocation { width: list.width }
                    }

                    Component {
                        id: notice
                        SettingNotice {
                            width: list.width
                            setting: entry.shown.setting
                        }
                    }

                    Component {
                        id: heading

                        // Sections stand apart the way System Settings' groups
                        // do: four times the air above a heading as under it,
                        // so each heading reads with its own rows.
                        Column {
                            // Whole pixels, so a flashed section's band meets
                            // its first row without a seam.
                            height: Math.ceil(implicitHeight)
                            topPadding: entry.shown.id === root.entries[0]?.id ? 0 : 24
                            bottomPadding: 6
                            spacing: 3

                            PopupText {
                                x: Theme.popupInset
                                text: entry.shown.heading
                                font.weight: Font.DemiBold
                            }

                            PopupText {
                                x: Theme.popupInset
                                width: list.width - Theme.popupInset * 2
                                visible: !!entry.shown.text
                                text: entry.shown.text
                                wrapMode: Text.Wrap
                                color: Theme.label2
                                font.pixelSize: Theme.captionSize
                                lineHeight: 1.15
                            }
                        }
                    }

                    Component {
                        id: row

                        SettingRow {
                            width: list.width
                            setting: entry.shown.setting
                        }
                    }
                }
            }

            // The keys' mark on a control that draws no highlight of its own,
            // the ring a popup draws (Popup.qml), carried with the page as it
            // scrolls and clipped to it.
            Rectangle {
                readonly property rect area: {
                    const t = root.keyItem;
                    void list.contentY;
                    return t ? t.mapToItem(list, 0, 0, t.width, t.height) : Qt.rect(0, 0, 0, 0);
                }

                parent: list
                visible: root.keyItem !== null && root.keyItem.keyed === undefined
                x: area.x - 2
                y: area.y - 2
                width: area.width + 4
                height: area.height + 4
                z: 2
                radius: Theme.selectionRadius
                color: "transparent"
                border.width: 1.5
                border.color: Theme.outlineHover
            }
        }
    }
}
