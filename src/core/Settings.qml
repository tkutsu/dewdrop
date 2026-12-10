pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Everything that differs from one machine to the next: which monitors,
// the clock's format, fonts, the apps the bar opens, where the
// wallpapers and the music are.
//
// Two files beside shell.qml. settings.default.json is in the repo: every
// setting with its default and a comment on what it does, which makes it the
// documentation as well as the fallback. settings.json is the machine's own
// (git ignores it), starts as a copy of the defaults, and wins key by key.
// Both may carry // comments and trailing commas, which are stripped before
// parsing. Edits are picked up on save.
//
// Shared settings live at the root for use by components and services.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")

    property var defaults: ({})
    property var user: ({})
    readonly property var values: Object.assign({}, root.defaults, root.user)

    // --- values --------------------------------------------------------------
    readonly property var screens: root.values.screens ?? []
    readonly property bool groupWindows: root.values.groupWindows === true
    readonly property bool groupAppSound: root.values.groupAppSound !== false
    // The focus dot (FocusDot) under the focused window's app, and under the
    // module whose popup is open.
    readonly property bool windowFocusDot: root.values.windowFocusDot !== false
    readonly property bool moduleFocusDot: root.values.moduleFocusDot === true
    readonly property string weatherDisplay: ["hour", "average", "worst", "day"].includes(root.values.weatherDisplay)
        ? root.values.weatherDisplay : "hour"
    readonly property string weatherFormat: root.values.weatherFormat || "{icon}{temp}°"
    // The weather format cut at its tokens: each part is a token or literal
    // text. Text typed straight after {temp} (the ° in {temp}°) is its `unit`,
    // drawn in one piece with the figures so they keep the font's own spacing.
    readonly property var weatherParts: {
        const parts = [];
        for (const token of root.weatherFormat.split(/(\{icon\}|\{temp\})/)) {
            if (token === "")
                continue;
            const last = parts[parts.length - 1];
            const literal = token !== "{icon}" && token !== "{temp}";
            const unit = literal && last?.token === "{temp}" ? token.match(/^\S+/)?.[0] ?? "" : "";
            if (unit)
                last.unit = unit;
            if (token.length > unit.length)
                parts.push({ token: token.slice(unit.length) });
        }
        return parts;
    }
    readonly property string weatherUnit: ["celsius", "fahrenheit", "kelvin"].includes(root.values.weatherUnit)
        ? root.values.weatherUnit : "celsius"
    // Checked against the models the Weather service offers.
    readonly property string weatherModel: root.values.weatherModel ?? "best_match"
    readonly property string dateFormat: root.values.dateFormat ?? "ddd d MMM"
    readonly property string dateCase: ["normal", "uppercase", "lowercase", "capitalize"].includes(root.values.dateCase) ? root.values.dateCase : "normal"
    readonly property string timeFormat: root.values.timeFormat ?? "HH:mm"
    // Alarm readouts use the same casing and hour notation as the time.
    readonly property string timeCase: ["normal", "uppercase", "lowercase"].includes(root.values.timeCase) ? root.values.timeCase : "normal"
    // Cities pinned to the clock's world map: {city, zone, lat, lon}, or a tz
    // name alone ("Asia/Tokyo") for that zone's own city.
    readonly property var worldClocks: Array.isArray(root.values.worldClocks)
        ? root.values.worldClocks.filter(pin => typeof pin === "string" ? pin !== "" : typeof pin?.zone === "string" && typeof pin?.city === "string") : []
    readonly property string dateOrder: ["dmy", "mdy", "ymd"].includes(root.values.dateOrder) ? root.values.dateOrder : "dmy"
    readonly property bool smallAmPm: root.values.smallAmPm === true
    readonly property bool twelveHour: /AP|ap/.test(root.timeFormat.replace(/'(?:[^']|'')*'/g, ""))
    readonly property var layoutNames: root.values.layoutNames ?? ({})
    readonly property bool layoutChangeBounce: root.values.layoutChangeBounce === true
    readonly property bool layoutCapsLock: root.values.layoutCapsLock === true
    readonly property string font: root.values.font ?? ""
    readonly property string monoFont: root.values.monoFont ?? ""
    // The setting, or the first terminal installed (Tools.terminals).
    readonly property string terminal: Tools.terminal
    readonly property string editor: root.values.editor || Quickshell.env("EDITOR") || "nvim"
    readonly property string fileManager: root.values.fileManager ?? ""
    readonly property string updateCommand: (root.values.updateCommand ?? "").trim() || root.upgradeFallback
    // The first package manager installed upgrades, yay and paru with the AUR.
    readonly property string upgradeFallback: [
        ["yay", "yay"], ["paru", "paru"], ["pacman", "sudo pacman -Syu"], ["dnf", "sudo dnf upgrade"],
        ["apt", "sudo apt update && sudo apt upgrade"], ["zypper", "sudo zypper update"]
    ].map(([program, command], i) => `${i === 0 ? "if" : "elif"} command -v ${program} >/dev/null; then ${command}`).join("; ") + "; fi"
    // Prints one pending update per line, for the updates module. Empty uses
    // checkupdates and yay.
    readonly property string updateCheckCommand: (root.values.updateCheckCommand ?? "").trim()
    readonly property string cleanupCommand: (root.values.cleanupCommand ?? "").trim()
    readonly property bool commandsInTerminal: root.values.commandsInTerminal !== false
    readonly property string sessionSaveCommand: (root.values.sessionSaveCommand ?? "").trim()
    // What a right click on Network, Bluetooth, Disks, Battery or System
    // opens, and the button in its popup. Empty hides the button. The
    // monitor runs in the terminal.
    readonly property string networkCommand: (root.values.networkCommand ?? "").trim()
    readonly property string bluetoothCommand: (root.values.bluetoothCommand ?? "").trim()
    readonly property string disksCommand: (root.values.disksCommand ?? "").trim()
    readonly property string batteryCommand: (root.values.batteryCommand ?? "").trim()
    // The idle timers (services/Energy.qml): minutes without input before
    // the display turns off, and before the machine sleeps. 0 is never.
    readonly property int displayOffMinutes: root.minutes(root.values.displayOffMinutes)
    readonly property int sleepMinutes: root.minutes(root.values.sleepMinutes)
    readonly property string monitorCommand: (root.values.monitorCommand ?? "").trim()
    // The thermometer's scale in °C (services/Sys.qml): empty at the minimum,
    // full at the maximum, a warning past it. Kept at least five apart.
    readonly property int thermometerMin: Math.round(Number(root.values.thermometerMin) || 35)
    readonly property int thermometerMax: Math.max(root.thermometerMin + 5, Math.round(Number(root.values.thermometerMax) || 85))
    readonly property string fileSearchIgnore: root.expand(root.values.fileSearchIgnore ?? "")
    readonly property var hiddenApps: root.values.hiddenApps ?? []
    readonly property bool showDesktopActions: root.values.showDesktopActions === true
    // The launcher's mode hints: off, a group at a time, or all at once.
    readonly property string launcherHints: ["cycle", "all"].includes(root.values.launcherHints) ? root.values.launcherHints : "off"
    // Whether ? help is among them, and on its own when they are off.
    readonly property bool launcherHelpHint: root.values.launcherHelpHint !== false
    readonly property var launcherPrefixes: Object.assign({}, root.defaults.launcherPrefixes, root.user.launcherPrefixes)
    readonly property var webShortcuts: root.values.webShortcuts ?? []
    readonly property string defaultTaskList: root.values.defaultTaskList ?? ""
    readonly property var mailCategories: root.values.mailCategories ?? []
    readonly property var ephemeralNotificationApps: root.values.ephemeralNotificationApps ?? []
    readonly property var ephemeralNotificationSummaries: root.values.ephemeralNotificationSummaries ?? []
    readonly property var feedChannels: root.values.feedChannels ?? []
    readonly property int feedDays: Math.max(1, Math.round(Number(root.values.feedDays ?? 30) || 30))
    readonly property var feedUrls: root.values.feedUrls ?? []
    readonly property var feedTitles: root.values.feedTitles ?? ({})
    readonly property var webApps: root.values.webApps ?? ({})
    // Written by dragging and by the placement choices (ModulePlaces,
    // DrawerPins), read like any other setting.
    readonly property var modulePlaces: root.values.modulePlaces ?? ({})
    readonly property var drawerPins: root.values.drawerPins ?? ({})
    readonly property string downloadsDir: root.expand(root.values.downloadsDir || "~/Downloads")
    readonly property string wallpaperDir: root.expand(root.values.wallpaperDir ?? "")
    readonly property string wallpaperCommand: (root.values.wallpaperCommand ?? "").trim()
    readonly property real wallpaperParallaxZoom: Math.max(1, Number(root.values.wallpaperParallaxZoom ?? 1) || 1)
    // Jobs the bar can leave to another app (Rivals.qml says which it finds).
    readonly property bool wallpaperEnabled: root.values.wallpaperEnabled !== false
    readonly property bool notificationsEnabled: root.values.notificationsEnabled !== false
    readonly property bool polkitEnabled: root.values.polkitEnabled !== false
    // The lock screen: what the glass shows, whether the picture follows the
    // pointer, and PIN Mode: whether the password is checked without Return
    // once it is lockPasswordLength long.
    readonly property bool lockEnabled: root.values.lockEnabled !== false
    readonly property bool lockClock: root.values.lockClock !== false
    readonly property bool lockNotifications: root.values.lockNotifications !== false
    readonly property bool lockPreviews: root.values.lockPreviews === true
    readonly property bool lockPower: root.values.lockPower !== false
    readonly property bool lockAsTyped: root.values.lockAsTyped === true
    readonly property int lockPasswordLength: Math.max(0, Math.floor(Number(root.values.lockPasswordLength) || 0))
    // The line over the lock's time, in one format: the date in Date & Time's
    // tokens, then the weather from the first word holding a weather token on,
    // its other text as typed. Blank shows no line. A blank time follows
    // Hour Format.
    readonly property var lockWeatherTokens: ["icon", "temp", "avgicon", "worsticon", "avgtemp", "desc", "avgdesc", "high", "low"]
    readonly property string lockDateLine: root.values.lockDateLine ?? "ddd d  {icon} {temp}°"
    readonly property int lockWeatherAt: root.lockDateLine.search(new RegExp(`\\S*\\{(?:${root.lockWeatherTokens.join("|")})\\}`))
    readonly property string lockDateFormat: (root.lockWeatherAt < 0 ? root.lockDateLine : root.lockDateLine.slice(0, root.lockWeatherAt)).trim()
    readonly property string lockWeatherFormat: root.lockWeatherAt < 0 ? "" : root.lockDateLine.slice(root.lockWeatherAt).trim()
    readonly property string lockTimeFormat: root.values.lockTimeFormat || root.hourFormat
    readonly property bool lockTwelveHour: /AP|ap/.test(root.lockTimeFormat.replace(/'(?:[^']|'')*'/g, ""))
    readonly property bool lockSmallAmPm: root.values.lockSmallAmPm !== false
    readonly property string lockCase: ["normal", "uppercase", "lowercase"].includes(root.values.lockCase) ? root.values.lockCase : "normal"
    readonly property bool reduceTransparency: root.values.reduceTransparency === true
    // How much darker than standard the pills are, 0 to 1 (stored as a percent).
    readonly property real pillDarkness: Math.max(0, Math.min(100, Number(root.values.pillDarkness) || 0)) / 100
    readonly property bool scrollMusicTitles: root.values.scrollMusicTitles === true
    readonly property bool showMpris: root.values.showMpris !== false
    readonly property string mpdSocket: root.expand(root.values.mpdSocket ?? "")
    readonly property string mpdConfig: root.expand(root.values.mpdConfig ?? "~/.config/mpd/mpd.conf")

    // A whole number of minutes, 0 for anything that is not one.
    function minutes(value: var): int {
        return Math.max(0, Math.round(Number(value) || 0));
    }

    // The settings window's way in: one key into settings.json. The file is
    // written back whole as plain JSON, so comments typed into it by hand go;
    // every setting is documented in settings.default.json instead. Whatever
    // the file already said wins over the defaults as before, and the watcher
    // below reads the new file back like any other edit.
    function set(key: string, value: var): void {
        // Writing now would replace the file that did not parse, and every
        // setting in it, with the last ones that did (none, at startup).
        if (root.userBroken) {
            Notify.send("Setting not saved", "settings.json did not parse. Fix it first, so this change does not replace it.");
            return;
        }
        const user = Object.assign({}, root.user, { [key]: value });
        root.user = user;
        userFile.setText("// This machine's settings over settings.default.json, which documents\n// each one. The settings window rewrites this file.\n" + JSON.stringify(user, null, 4) + "\n");
    }

    // An empty override restores the title supplied by the feed.
    function setFeedTitle(url: string, title: string): void {
        const titles = Object.assign({}, root.feedTitles);
        if (title.trim())
            titles[url] = title.trim();
        else
            delete titles[url];
        root.set("feedTitles", titles);
    }

    // Why `value` cannot start this launcher mode, or nothing if it can. A
    // letter or a digit would take over the start of an app's name; comparing
    // cases finds letters in any script, which QML's regexes cannot.
    function launcherPrefixProblem(key: string, value: string): string {
        if (value.length !== 1 || /[\s\d]/.test(value) || value.toLowerCase() !== value.toUpperCase())
            return "Use one symbol, not a letter or number.";
        const prefixes = root.launcherPrefixes;
        return Object.keys(prefixes).some(k => k !== key && prefixes[k] === value) ? "Another mode uses this symbol." : "";
    }

    function setLauncherPrefix(key: string, value: string): void {
        root.set("launcherPrefixes", Object.assign({}, root.launcherPrefixes, { [key]: value }));
    }

    // The modules with a count indicator, each switched on or off on its own.
    readonly property var badgeKeys: ["email", "tasks", "countdown", "bell", "updater", "feeds"]

    // When a badge shows its count instead of a dot, for every module:
    // "never", "hover" or "always". Before the switches, each module had its
    // own style (emailBadgeStyle: "badge", "dot", "hover", "hide" for off);
    // the first shown one stands in until this is set. "underdot" is what the
    // dot was called when it sat under the icon.
    readonly property string badgeCount: {
        const legacy = root.badgeKeys.map(key => root.user[key + "BadgeStyle"]).find(style => style && style !== "hide");
        const count = root.user.badgeCount ?? ({ badge: "always", hover: "hover", dot: "never", underdot: "never" })[legacy] ?? root.defaults.badgeCount;
        return ["hover", "always"].includes(count) ? count : "never";
    }

    function badgeShown(key: string): bool {
        const legacy = root.user[key + "BadgeStyle"];
        const shown = root.user[key + "Badge"] ?? (legacy === undefined ? root.defaults[key + "Badge"] : legacy !== "hide");
        return shown !== false;
    }

    // Whether a badge is a dot just now: unless it always counts, and for
    // "hover" until the pointer is over the module, when it opens into the
    // count.
    function badgeDot(hovered: bool): bool {
        return root.badgeCount === "never" || root.badgeCount === "hover" && !hovered;
    }

    // Apply casing to the complete label before it is drawn in character columns.
    function applyCase(text: string, mode: string): string {
        switch (mode) {
        case "uppercase":
            return text.toLocaleUpperCase();
        case "lowercase":
            return text.toLocaleLowerCase();
        case "capitalize":
            return text.toLocaleLowerCase().replace(/(^|\s)(\S)/g,
                (_, space, first) => space + first.toLocaleUpperCase());
        default:
            return text;
        }
    }

    function clockDisplay(date: date): var {
        return root.timeDisplay(date, root.timeFormat);
    }

    function dateDisplay(date: date): var {
        return root.timeDisplay(date, root.dateFormat, undefined, root.dateCase);
    }

    // The formatted time, with the ranges RollingText draws two-thirds size on
    // the baseline: with Smaller AM/PM, the AM/PM tokens, closed up to the
    // time. Quoted literals stay as typed. Each AM/PM is marked with
    // private-use characters before formatting and found again after it.
    function timeDisplay(date: date, timeFormat: string, small: var, textCase: var): var {
        const smallAmPm = small ?? root.smallAmPm;
        const mode = textCase ?? root.timeCase;
        const format = !smallAmPm ? timeFormat
            : timeFormat.replace(/'(?:[^']|'')*'|AP|ap/g, token => token[0] === "'" ? token : "\uE000" + token + "\uE001");
        const marked = Qt.formatDateTime(date, format);
        const markers = /[\uE000\uE001]/g;
        const cased = root.applyCase(marked.replace(markers, ""), mode);

        let text = "";
        let offset = 0;
        const smallRanges = [];
        const runs = /\uE000([^\uE001]*)\uE001/g;
        let match;
        while ((match = runs.exec(marked)) !== null) {
            // Casing can change a string's length (\u00DF to SS), so a run's place
            // is counted in the cased text.
            const before = marked.slice(0, match.index).replace(markers, "");
            const start = root.applyCase(before, mode).length;
            const end = root.applyCase(before + match[1], mode).length;
            text += cased.slice(offset, start).replace(/\s+$/, "");
            const at = text.length;
            text += cased.slice(start, end);
            smallRanges.push({ start: at, end: text.length });
            offset = end;
        }
        text += cased.slice(offset);
        return { text, smallRanges };
    }

    // A time of day as everything outside the clock says it: the Hour Format,
    // with the clock's letter case and Smaller AM/PM. Plain text gets the
    // closed-up AM/PM; timeMarkup draws it small.
    readonly property string hourFormat: root.twelveHour ? "h:mm AP" : "HH:mm"

    function hourDisplay(date: date): var {
        return root.timeDisplay(date, root.hourFormat);
    }

    function sayTime(date: date): string {
        return root.hourDisplay(date).text;
    }

    // For a time kept as hours and minutes rather than a moment.
    function sayHourMinute(hour: int, minute: int): string {
        return root.sayTime(new Date(2000, 0, 1, hour, minute));
    }

    // A timeDisplay as rich text for a line `pixelSize` tall, its small runs
    // at the bar's two-thirds size, on the baseline.
    function timeMarkup(display: var, pixelSize: int, ratio: var): string {
        const escape = text => text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        const small = Math.max(1, Math.round(pixelSize * (ratio ?? 2 / 3)));
        let markup = "";
        let offset = 0;
        for (const range of display.smallRanges) {
            markup += escape(display.text.slice(offset, range.start))
                + `<span style="font-size: ${small}px">${escape(display.text.slice(range.start, range.end))}</span>`;
            offset = range.end;
        }
        return markup + escape(display.text.slice(offset));
    }

    // Switch hour notation while preserving custom separators, literals and other tokens.
    function setTwelveHour(enabled: bool): void {
        if (enabled !== root.twelveHour)
            root.set("timeFormat", root.withTwelveHour(root.timeFormat, enabled));
    }

    function setLockTwelveHour(enabled: bool): void {
        if (enabled !== root.lockTwelveHour)
            root.set("lockTimeFormat", root.withTwelveHour(root.lockTimeFormat, enabled));
    }

    function withTwelveHour(current: string, enabled: bool): string {
        if (/^(?:HH|h):mm(?::ss)?(?: [Aa][Pp])?$/.test(current)) {
            const seconds = current.includes(":ss");
            return enabled ? (seconds ? "h:mm:ss AP" : "h:mm AP") : (seconds ? "HH:mm:ss" : "HH:mm");
        }
        let format = current.replace(/'(?:[^']|'')*'|H{1,2}|h{1,2}/g,
            token => token[0] === "'" ? token : enabled ? "h".repeat(token.length) : "H".repeat(token.length));
        if (enabled)
            format += " AP";
        else
            format = format.replace(/'(?:[^']|'')*'|\s*(?:AP|ap)/g, token => token[0] === "'" ? token : "");
        return format.trim();
    }

    // A list setting with `item` put in or taken out.
    function toggleIn(key: string, item: string): void {
        const list = Array.from(root.values[key] ?? []);
        const at = list.indexOf(item);
        if (at >= 0)
            list.splice(at, 1);
        else
            list.push(item);
        root.set(key, list);
    }

    function screenOn(name: string): bool {
        return root.screens.length === 0 || root.screens.includes(name);
    }

    // "~" and "$XDG_RUNTIME_DIR" as the shell would read them.
    function expand(path: string): string {
        return path.replace(/^~(?=\/|$)/, root.home).replace("$XDG_RUNTIME_DIR", Quickshell.env("XDG_RUNTIME_DIR"));
    }

    // A command in the chosen terminal. `--title=` in the joined form every
    // common terminal accepts, and a held window is a prompt rather than a
    // flag, because only kitty has --hold.
    function inTerminal(command: var, title: string, hold: bool): var {
        const run = hold ? ["sh", "-c", '"$@"; printf "\\nPress Enter to close. "; read _', "sh", ...command] : command;
        return [root.terminal, ...(title ? ["--title=" + title] : []), "-e", ...run];
    }

    // The program a command line starts, for Tools to look for.
    function program(command: string): string {
        return root.expand(command.trim().split(/\s+/)[0] ?? "");
    }

    // A right click's app (networkCommand and the rest), ready to run. Empty
    // when it is not set or not installed, and the popup says which.
    function helper(command: string, inTerminal: bool): var {
        const program = root.program(command);
        if (!program || !Tools.has(program) || (inTerminal && !Tools.hasTerminal))
            return [];
        return inTerminal ? root.inTerminal(["sh", "-c", command], program.split("/").pop() + " (floating)") : ["sh", "-c", command];
    }

    // Upgrade's or Clean Up's command: in the chosen terminal, unless the
    // commands open their own.
    function commandLine(command: string, title: string): var {
        return root.commandsInTerminal ? root.inTerminal(["sh", "-c", command], title, true) : ["sh", "-c", command];
    }

    // A folder in the chosen file manager. The setting may carry flags after
    // the program, as "dolphin --new-window" does: without it Dolphin hands a
    // folder it already has open to that window, wherever it is hidden.
    function inFileManager(path: string): var {
        return [...root.fileManager.split(/\s+/).filter(s => s), path];
    }

    readonly property var webAppDefinitions: ({
        gmail: { title: "Gmail", appId: "fmgjjmmmlfnkbppncabfkddbjimcfncm" },
        calendar: { title: "Google Calendar", appId: "kjbdgfilnfhdoflbpgamdcdgpehopbep" },
        tasks: { title: "Google Tasks", appId: "okhfeehhillipaleckndoboggdkcebmo" }
    })
    readonly property var desktopApps: DesktopEntries.applications.values

    // Chromium's site-derived app id is stable across profiles and app names.
    function automaticWebApp(key: string): var {
        const definition = root.webAppDefinitions[key];
        return definition ? root.desktopApps.find(e => e.id.startsWith(`chrome-${definition.appId}-`)) ?? null : null;
    }

    // An unavailable explicit choice falls back to the website.
    function webAppEntry(key: string): var {
        const chosen = root.webApps[key] || "";
        if (chosen === "browser") return null;
        return chosen ? DesktopEntries.byId(chosen) : root.automaticWebApp(key);
    }

    // Offer every installed app so other browsers' PWAs can be selected too.
    function webAppOptions(key: string): var {
        const automatic = root.automaticWebApp(key);
        const options = [
            { value: "", label: automatic ? `Automatic (${automatic.name})` : "Automatic (Website)" },
            { value: "browser", label: "Website" },
            ...root.desktopApps.slice().sort((a, b) => a.name.localeCompare(b.name)).map(e => ({ value: e.id, label: e.name }))
        ];
        const chosen = root.webApps[key];
        if (chosen && !options.some(o => o.value === chosen))
            options.push({ value: chosen, label: chosen + " (Unavailable)" });
        return options;
    }

    // Preserve direct links to threads, compose windows and calendar days.
    function webApp(key: string, url: string, home: string): var {
        const entry = root.webAppEntry(key);
        if (!entry || !entry.command.length) return ["xdg-open", url || home];
        const command = entry.command.slice();
        if (url) command.push(command.some(arg => arg.startsWith("--app-id="))
            ? `--app-launch-url-for-shortcuts-menu-item=${url}` : url);
        const run = entry.runInTerminal ? root.inTerminal(command, entry.name, false) : command;
        return entry.workingDirectory ? { command: run, workingDirectory: entry.workingDirectory } : run;
    }

    // --- the files -----------------------------------------------------------
    // JSON plus // comments and trailing commas. The comment stripper walks
    // the text rather than using a regex so that a "//" inside a string — a
    // URL, say — is left alone.
    function parse(text: string): var {
        let out = "";
        let quoted = false;
        for (let i = 0; i < text.length; i++) {
            const c = text[i];
            if (quoted) {
                out += c;
                if (c === "\\")
                    out += text[++i] ?? "";
                else if (c === '"')
                    quoted = false;
            } else if (c === '"') {
                quoted = true;
                out += c;
            } else if (c === "/" && text[i + 1] === "/") {
                while (i + 1 < text.length && text[i + 1] !== "\n")
                    i++;
            } else if (c === "}" || c === "]") {
                out = out.replace(/,\s*$/, "");
                out += c;
            } else {
                out += c;
            }
        }
        return JSON.parse(out);
    }

    // A file that does not parse keeps the last settings that did, and says
    // so where it will be seen: whoever saved it is looking at the screen.
    // Qt's JSON.parse names no line ("Parse error" and nothing else), so the
    // notice points at the edit instead.
    // Whether settings.json, as it is on disk, is one that did not parse.
    property bool userBroken: false

    function loadUser(): void {
        // An editor that truncates before it writes shows an empty file for
        // a moment. Its write comes next; until then nothing is saved over it.
        if (userFile.text().trim() === "") {
            root.userBroken = true;
            return;
        }
        const user = root.load(userFile, "settings.json");
        root.userBroken = user === null;
        if (user)
            root.user = user;
    }

    function load(view: var, name: string): var {
        try {
            return root.parse(view.text());
        } catch (e) {
            console.warn(`${name}: ${e.message}`);
            Notify.send(`${name} did not parse`, "Look for a missing comma or quote in the last change. The bar keeps the settings it had.");
            return null;
        }
    }

    // Both read here, before anything that asked for a setting has finished
    // being built, so the bar starts on the real values rather than on none
    // and again a moment later. `loaded` is too late for that: it comes after
    // the first reader has already been handed "" — the wallpaper service
    // scanned `find ""` at boot, found nothing, and restored nothing. text()
    // on a blocking view reads the file on the spot instead. A missing
    // settings.json is left to onLoadFailed below rather than reported as
    // one that did not parse.
    Component.onCompleted: {
        root.defaults = root.load(defaultFile, "settings.default.json") ?? root.defaults;
        userFile.text();
        if (userFile.loaded)
            root.loadUser();
    }

    // After startup these keep the values current: an edit to settings.json
    // lands here.
    FileView {
        id: defaultFile

        path: Quickshell.shellPath("settings.default.json")
        blockLoading: true
        onLoaded: root.defaults = root.load(defaultFile, "settings.default.json") ?? root.defaults
    }

    FileView {
        id: userFile

        path: Quickshell.shellPath("settings.json")
        blockLoading: true
        printErrors: false
        // watchChanges only signals: text() goes on returning what was read
        // at startup, and `loaded` never fires again, until reload().
        watchChanges: true
        onFileChanged: userFile.reload()
        onLoaded: root.loadUser()
        // First run: the defaults, comments and all, as the file to edit.
        onLoadFailed: userFile.setText(defaultFile.text())
    }
}
