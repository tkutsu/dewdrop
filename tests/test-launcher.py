#!/usr/bin/env python3
"""Exercise launcher discovery and dispatch with desktop services isolated."""

import ast
import json
import os
from pathlib import Path
from test_support import fixture_root
import re
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]

MOCKS = {
    "MailAddresses": '''property var entries: []
        property bool more: false
        property int scanned: 0
        property string trouble: ""
        function ensure() {}''',
    "Preferences": "property bool shown: false",
    "Hyprland": '''property var toplevels: ({values: []})
        property string launched: ""
        function dispatch(command) {
            if (!command.startsWith("hl.dsp.exec_cmd("))
                throw new Error("Unexpected window activation: " + command);
            launched = command;
        }''',
    "AppIcons": '''function resolve(windowClass, entry) { return ""; }
        function themed(icon) { return icon; }''',
    "Audio": '''property bool muted: false
        property var sink: ({audio: {}})
        property string icon: "sound"
        function toggleMute() { muted = !muted; }''',
    "NightMode": '''property bool on: false
        property string icon: "display"
        function toggle() { on = !on; }''',
    "Network": '''property bool wifiOn: true
        property var wifi: ({})
        property string icon: "network"
        function toggleWifi() { wifiOn = !wifiOn; }''',
    "Bluetooth": '''property bool present: true
        property bool on: true
        property string icon: "bluetooth"
        property var devices: []
        property int activations: 0
        property var failed: ({})
        function connectFailed(device) { return !device.connected && !!failed[device.address]; }
        function connecting(device) { return device.state === BlueZ.BluetoothDeviceState.Connecting; }
        function toggle() { on = !on; }
        function activate(device) {
            activations++;
            if (device.connected) device.disconnect();
            else device.connect();
        }''',
    "Power": '''property var ran: []
        property var actions: [
            {key: "suspend", name: "Sleep", glyph: "sleep", arg: "--suspend", confirm: false},
            {key: "shutdown", name: "Shut Down", question: "Are you sure you want to shut down your computer now?", glyph: "power", arg: "--poweroff", confirm: true},
            {key: "lock", name: "Lock Screen", glyph: "lock", arg: "--lock", confirm: false}
        ]
        function run(arg) { ran = ran.concat([arg]); }''',
    "LauncherMusic": '''property var rows: []
        property var open: ({})
        property var lastFold: ({})
        property int folds: 0
        property int rights: 0
        property int lefts: 0
        property bool leftTakes: false
        property int activations: 0
        property string activated: ""
        function cancel() {}
        function route(inMode, rest) {}
        function results(query) { return rows; }
        function toggle(index) { folds++; }
        function right() { rights++; return rows[Launcher.index]?.foldable === true; }
        function left() { lefts++; return leftTakes; }
        function activate(row, mode) { activations++; activated = mode || "queue"; return false; }''',
    "Mpd": '''property bool connected: true
        property string state: "play"''',
    "Email": '''property var threads: []
        readonly property string web: "https://mail.google.com/mail/u/0/"
        property bool configured: true
        property bool loaded: true
        property bool loading: false
        property string trouble: ""
        property var bodies: ({})
        property var found: null
        property string composed: ""
        property string opened: ""
        function compose(subject) { composed = subject; }
        function open(thread) { opened = thread.id; }
        function read(thread) {}
        function markRead(thread) {}
        function sayWhen(at) { return "10:00"; }
        property int searches: 0
        function search(query, all) { searches++; }''',
    "Tasks": '''property bool configured: false
        property string syntax: "task text"
        readonly property var planKinds: ["task", "timer", "alarm", "event"]
        property var ordered: []
        function commit() {}
        function plan(text) {
            const t = Timers.parse(text.trim());
            return t.ok ? { ok: true, kind: t.kind === "alarm" ? "alarm" : "timer", timer: t, event: null } : { ok: false, kind: "task", error: "" };
        }''',
    "Timers": '''property var entries: []
        property string syntax: "25m or 7:30"
        function parse(text) { return Parse.parse(text); }
        function brief(text) { return text; }''',
    "Google": 'property string setup: "test-sign-in"',
}

TEST = '''import QtQuick
import Quickshell
import "src/lib/Fuzzy.js" as Fuzzy
import Quickshell.Bluetooth as BlueZ
import QtTest
import qs.src.core
import qs.src.services

ShellRoot {
    id: test
    property string adopted: ""
    property var launcher: Launcher
    TestCase { id: fileKeys; when: false }

    QtObject {
        id: headphones
        property string address: "AA:BB:CC:DD:EE:01"
        property string name: "Sony WH-1000XM5"
        property string icon: "audio-headset"
        property bool paired: true
        property bool connected: false
        property bool pairing: false
        property int state: BlueZ.BluetoothDeviceState.Disconnected
        function connect() { state = BlueZ.BluetoothDeviceState.Connecting; }
        function disconnect() { state = BlueZ.BluetoothDeviceState.Disconnecting; }
    }
    QtObject {
        id: keyboard
        property string address: "AA:BB:CC:DD:EE:02"
        property string name: "Desk keyboard"
        property string icon: "input-keyboard"
        property bool paired: true
        property bool connected: true
        property bool pairing: false
        property int state: BlueZ.BluetoothDeviceState.Connected
    }

    Connections {
        target: Launcher
        function onQueryReplaced(text) { test.adopted = text; }
    }

    function check(ok, message) {
        if (!ok) throw new Error(message);
    }
    function desktop(key) {
        return Launcher.desktopMatches([]).find(x => x.row.action.key === key)?.row;
    }
    function activateDesktop(key) {
        Launcher.query = desktop(key).title;
        const at = Launcher.results.findIndex(r => r.kind === "desktop" && r.action.key === key);
        check(at >= 0, "searchable desktop action " + key);
        Launcher.activate(at);
    }

    function bluetoothRow() {
        return Launcher.results.find(r => r.kind === "bluetooth" && r.address === headphones.address);
    }
    function activateHeadphones() {
        const at = Launcher.results.findIndex(r => r.kind === "bluetooth" && r.address === headphones.address);
        check(at >= 0, "headphones are searchable");
        Launcher.activate(at);
    }

    function checkBluetooth() {
        Bluetooth.devices = [headphones, keyboard];
        Bluetooth.on = true;
        Launcher.show();
        for (const query of ["Sony", "WH-1000", "headphones", "connect headphones", "disconnect headphones", "bluetooth"]) {
            Launcher.query = query;
            check(bluetoothRow()?.title === "Connect Sony WH-1000XM5", "device alias " + query);
        }
        Launcher.query = "headphones";
        check(!Launcher.results.some(r => r.kind === "bluetooth" && r.address === keyboard.address), "headphone alias excludes keyboards");
        Settings.disabled = ({bluetooth: true});
        check(!!bluetoothRow(), "device action works independently of bar module");
        Settings.disabled = ({});
        Launcher.query = "bluetooth";
        const deviceOrder = Launcher.results.filter(r => r.kind === "bluetooth").map(r => r.address).join(",");
        Launcher.index = Launcher.results.findIndex(r => r.kind === "bluetooth" && r.address === headphones.address);
        const staleConnect = bluetoothRow();
        Launcher.activate(Launcher.index);
        check(Bluetooth.activations === 1 && headphones.state === BlueZ.BluetoothDeviceState.Connecting && Launcher.shown, "connect delegates and keeps launcher open");
        check(bluetoothRow().subtitle.includes("Connecting…"), "connecting state shown without typing");
        check(Launcher.selected?.address === headphones.address, "busy device stays selected");
        Launcher.activate(Launcher.index);
        check(Bluetooth.activations === 1, "connecting ignores repeated activation");
        headphones.connected = true;
        headphones.state = BlueZ.BluetoothDeviceState.Connected;
        check(bluetoothRow().title === "Disconnect Sony WH-1000XM5", "connected device updates action without typing");
        check(Launcher.selected?.address === headphones.address && Launcher.results.filter(r => r.kind === "bluetooth").map(r => r.address).join(",") === deviceOrder, "connection keeps device order and selection");
        Launcher.actions.bluetooth(staleConnect, 0);
        check(Bluetooth.activations === 1, "stale connect cannot disconnect device");
        const staleDisconnect = bluetoothRow();
        Launcher.query = "disconnect headphones";
        activateHeadphones();
        check(Bluetooth.activations === 2 && headphones.state === BlueZ.BluetoothDeviceState.Disconnecting && Launcher.shown, "disconnect delegates and keeps launcher open");
        check(bluetoothRow().subtitle.includes("Disconnecting…"), "disconnect query retains busy row");
        activateHeadphones();
        check(Bluetooth.activations === 2, "disconnecting ignores repeated activation");
        headphones.connected = false;
        headphones.state = BlueZ.BluetoothDeviceState.Disconnected;
        check(bluetoothRow().title === "Connect Sony WH-1000XM5", "disconnected device updates action");
        Bluetooth.failed = ({[headphones.address]: true});
        check(bluetoothRow().subtitle.includes("Couldn't connect") && bluetoothRow().warn, "failed connect says so in warn");
        Bluetooth.failed = ({});
        check(!bluetoothRow().warn && bluetoothRow().subtitle.includes("Disconnected"), "cleared failure reads disconnected");
        Launcher.actions.bluetooth(staleDisconnect, 0);
        check(Bluetooth.activations === 2, "stale disconnect cannot reconnect device");
        headphones.pairing = true;
        activateHeadphones();
        check(Bluetooth.activations === 2, "pairing device ignores activation");
        headphones.pairing = false;
        headphones.paired = false;
        check(!bluetoothRow(), "unpaired device excluded");
        Launcher.actions.bluetooth(staleConnect, 0);
        check(Bluetooth.activations === 2, "stale row cannot pair a device");
        headphones.paired = true;
        Bluetooth.devices = [keyboard];
        check(!bluetoothRow(), "removed device disappears");
        Launcher.actions.bluetooth(staleConnect, 0);
        check(Bluetooth.activations === 2, "removed device ignored");
        Bluetooth.devices = [headphones, keyboard];
        Bluetooth.present = false;
        check(!bluetoothRow(), "missing adapter excludes devices");
        Launcher.actions.bluetooth(staleConnect, 0);
        check(Bluetooth.activations === 2, "missing adapter ignores stale action");
        Bluetooth.present = true;
        Bluetooth.on = false;
        for (const query of ["headphones", "Sony"]) {
            Launcher.query = query;
            check(!bluetoothRow(), "powered-off device excluded");
            check(Launcher.results.some(r => r.kind === "desktop" && r.action.key === "bluetooth-power"), "power-on offered for " + query);
        }
        Launcher.actions.bluetooth(staleConnect, 0);
        check(Bluetooth.activations === 2, "powered-off adapter ignores stale action");
        activateDesktop("bluetooth-power");
        check(Bluetooth.on && Launcher.shown, "power-on keeps launcher open");
        Launcher.query = "Sony";
        check(!!bluetoothRow(), "device appears after power-on");
        activateHeadphones();
        headphones.state = BlueZ.BluetoothDeviceState.Disconnected;
        check(bluetoothRow().title === "Connect Sony WH-1000XM5" && bluetoothRow().subtitle.includes("Disconnected"), "failed connection returns to disconnected");
        activateHeadphones();
        check(Bluetooth.activations === 4, "failed connection can be retried");
        headphones.state = BlueZ.BluetoothDeviceState.Disconnected;
        Bluetooth.devices = [];
        check(!bluetoothRow(), "empty device list has no action");
    }

    function checkBluetoothHistory() {
        const order = () => Launcher.results.filter(r => r.kind === "bluetooth").map(r => r.address);
        const counted = () => Launcher.db["bluetooth:" + headphones.address]?.count ?? 0;
        Launcher.hide();
        Launcher.db = ({});
        Bluetooth.devices = [headphones, keyboard];
        Launcher.show();
        Launcher.query = "bluetooth";
        check(order()[0] === keyboard.address, "unused devices sort by name");
        Launcher.index = Launcher.results.findIndex(r => r.address === headphones.address);
        Launcher.activate(Launcher.index);
        check(counted() === 0 && order()[0] === keyboard.address && Launcher.selected?.address === headphones.address, "a device pick leaves the open list in place");
        Launcher.hide();
        check(counted() === 1 && Launcher.heldBumps.length === 0, "a device pick counts once the box closes");
        Launcher.show();
        Launcher.query = "bluetooth";
        check(order()[0] === headphones.address, "the used device leads the next opening");
        headphones.state = BlueZ.BluetoothDeviceState.Disconnected;
        Bluetooth.devices = [];
    }

    function run() {
        try {
            check(Launcher.results.length === 0, "a closed launcher computes nothing");
            Launcher.show();
            const directPath = Quickshell.env("LAUNCHER_TEST_PATH");
            LauncherFiles.pathCache = [];
            Launcher.query = directPath;
            fileKeys.wait(400);
            check(Launcher.results[0]?.kind === "path" && Launcher.results[0].path === directPath, "absolute file outside home is actionable without history");
            Launcher.activate(0);
            fileKeys.wait(200);
            check(!Launcher.shown, "opening an absolute file closes the launcher");
            Launcher.show();
            for (const [query, path, dir] of [
                [directPath + ".missing", "", false],
                [Quickshell.env("LAUNCHER_TEST_SPACED_PATH"), Quickshell.env("LAUNCHER_TEST_SPACED_PATH"), false],
                [Settings.home + "/", Settings.home, true],
                ["~/notes.txt", Settings.home + "/notes.txt", false],
                ["/ notes", Settings.home + "/notes.txt", false]
            ]) {
                Launcher.query = query;
                fileKeys.wait(400);
                if (path)
                    check(Launcher.results[0]?.path === path && Launcher.results[0].dir === dir, "direct path lookup " + query);
                else
                    check(!Launcher.results.some(row => row.path === directPath), "missing file cannot reuse a stale exact result");
            }
            const deep = "_projects/_personal/qmk/splitkb_userspace/keyboards/splitkb/halcyon/ferris/keymaps/vial_hlc";
            for (const [query, path, dir] of [
                [deep + "/autocorrect_dictionary.txt", Settings.home + "/" + deep + "/autocorrect_dictionary.txt", false],
                [deep + "/", Settings.home + "/" + deep, true],
                ["/ " + deep + "/a file's $(touch should-not-exist).txt", Settings.home + "/" + deep + "/a file's $(touch should-not-exist).txt", false]
            ]) {
                Launcher.query = query;
                fileKeys.wait(400);
                const row = Launcher.results[0];
                check(Launcher.results.length === 1 && row?.path === path && row.dir === dir && !row.dim, "home-relative path resolves directly beyond search depth: " + query);
            }
            check(Launcher.classifyQuery("/ notes").text === "notes", "explicit file search still strips its prefix");
            for (const query of ["/ automate-phone-test", ".plans/automate-phone-test.md", "/ quickshell automate-phone-test"]) {
                Launcher.query = query;
                fileKeys.wait(400);
                check(Launcher.results.some(row => row.path === Settings.home + "/.config/quickshell/.plans/automate-phone-test.md"), "Git-ignored plan is searchable: " + query);
            }
            for (const name of ["excluded-plan.md", "local-only-plan.md"]) {
                Launcher.query = "/ " + name;
                fileKeys.wait(400);
                check(!Launcher.results.some(row => row.path?.endsWith("/" + name)), "file-search exclusions still apply: " + name);
            }
            const plan = Settings.home + "/.config/quickshell/.plans/automate-phone-test.md";
            Launcher.query = Launcher.textPrefix + "fixture plan";
            fileKeys.wait(600);
            const planHit = Launcher.results.find(row => row.path === plan);
            check(Launcher.textMode && planHit?.line === 1 && planHit.title === "fixture plan" && planHit.subtitle.endsWith("automate-phone-test.md:1"), "text search finds a git-ignored plan at its line");
            for (const text of ["excluded by search settings", "excluded by .ignore"]) {
                Launcher.query = Launcher.textPrefix + text;
                fileKeys.wait(600);
                check(Launcher.results.length === 1 && Launcher.results[0].kind === "note", "text search exclusions still apply: " + text);
            }
            Launcher.query = Launcher.textPrefix + "fi";
            check(Launcher.results.length === 1 && Launcher.results[0].kind === "note", "text search waits for three characters");
            const parsed = LauncherText.parse("/h/b/deep/x\x1f4\x1fb:c\n/h/a\x1f2\x1fone\x1ftwo\n/h/a\x1f1\x1fz\n");
            check(parsed.map(h => h.path + ":" + h.line).join(" ") === "/h/a:1 /h/a:2 /h/b/deep/x:4" && parsed[1].text === "one\x1ftwo" && parsed[2].text === "b:c", "text hits sort shallow first and keep the line whole");
            Launcher.query = Launcher.textPrefix + "fixture plan";
            fileKeys.wait(600);
            Launcher.activate(Launcher.results.findIndex(row => row.path === plan));
            fileKeys.wait(100);
            check(!Launcher.shown, "opening a text hit closes the launcher");
            Launcher.show();
            LauncherMusic.rows = [{kind: "music", title: "first"}, {kind: "music", title: "last"}];
            Launcher.query = "#";
            Launcher.index = 1;
            LauncherMusic.rows = LauncherMusic.rows.slice(0, 1);
            check(Launcher.index === 0 && Launcher.selected.title === "first", "selection clamps when rows disappear");
            LauncherMail.open = {message: "new", messages: [{id: "old", from: "Ann", at: 1}, {id: "new", from: "Bob", at: 2}]};
            Email.bodies = ({old: "earlier reply", new: "latest reply"});
            check(LauncherMail.text.includes("earlier reply") && LauncherMail.text.includes("latest reply"), "reader shows unread conversation");
            LauncherMail.open = null;
            Launcher.db = ({});
            Email.found = null;
            check(LauncherMail.results("")[0].title === "Reading inbox…", "bare mail query reports pending inbox");
            Email.found = {q: LauncherMail.recentMail, rows: [], trouble: "mail fetch failed"};
            check(LauncherMail.results("")[0].title === "mail fetch failed", "bare mail query reports failed inbox");
            Email.found = {q: LauncherMail.recentMail, rows: [], trouble: ""};
            Email.loading = true;
            check(LauncherMail.results("")[0].title === "Reading inbox…", "cached empty inbox stays marked while reloading");
            Email.loading = false;
            Email.trouble = "Google needs reconnecting";
            check(LauncherMail.results("")[0].title === Email.trouble, "cached empty inbox shows expired sign-in");
            Email.trouble = "";
            Launcher.rankingNow = Date.now();
            Launcher.db = ({aged: {count: 2, last: Launcher.rankingNow}});
            check(Launcher.frecency("aged") === 8, "recent launch weight");
            Launcher.rankingNow += 25 * 3600000;
            check(Launcher.frecency("aged") === 2, "ranking decays when clock advances");
            Launcher.db = ({});
            Launcher.show();
            check(!Launcher.results.some(r => r.kind === "desktop"), "no unused desktop actions on home");
            check(!Launcher.results.some(r => r.kind === "mode"), "modes stay in the hint line, not the list");
            check(Launcher.results.some(r => r.kind === "app"), "home opens full of apps without history");
            check(!Launcher.results.some(r => r.kind === "power"), "no power actions on home");
            check(Launcher.noteRow("g", "title").subtitle === "", "note rows default to no subtitle");
            const stableResults = Launcher.results;
            Audio.icon = "different-volume";
            Network.icon = "different-signal";
            check(Launcher.results === stableResults, "volume and network icons do not rebuild launcher results");
            Email.found = {q: LauncherMail.recentMail, at: Date.now(), rows: [], trouble: ""};
            Launcher.query = "@";
            Launcher.query = "@ ";
            check(Email.searches === 0, "fresh recent-mail search is reused");
            Launcher.query = ".y cats";
            check(Launcher.results[0].badge === ".y", "explicit engine key selects YouTube");
            for (const query of [".cats", ". cats", "  .cats"]) {
                Launcher.query = query;
                check(Launcher.results[0]?.badge === "." && Launcher.results[0].url === "https://www.google.com/search?q=cats",
                    "dot prefix selects Google: " + query);
            }
            const originalShortcuts = Settings.webShortcuts;
            Settings.webShortcuts = [{key: "z", name: "Custom", url: "https://example.com/?q=%s"}, {key: "", name: "Default", url: "https://example.org/%s"}];
            Launcher.query = ".z a & b";
            check(Launcher.results[0].url === "https://example.com/?q=a%20%26%20b", "custom character and encoded query apply immediately");
            Launcher.query = ".cats";
            check(Launcher.results[0].url === "https://example.org/cats", "blank character selects custom default");
            Settings.webShortcuts = [{key: "z", name: "Custom", url: "https://example.com/"}];
            check(Launcher.engineResults(".", "cats")[0].url === "https://example.com/", "first shortcut is the fallback and static URLs open directly");
            Settings.webShortcuts = [];
            check(Launcher.results[0].kind === "note", "empty shortcuts give an actionable note");
            Settings.webShortcuts = originalShortcuts;
            check(Launcher.classifyQuery("%y cats").mode !== Launcher.enginePrefix, "percent no longer selects web mode");
            for (const query of [".5*2", ".5 / 2", ".5 kg to g"])
                check(Launcher.classifyQuery(query).math, "dot decimals retain calculator inference: " + query);
            for (const query of ["./notes.txt", "../notes.txt", ".plans/automate-phone-test.md"])
                check(Launcher.classifyQuery(query).mode === Launcher.pathPrefix, "dot paths retain file inference: " + query);
            Launcher.query = "";
            check(!Launcher.results.some(r => r.kind === "desktop"), "no unused toggles on home");

            const popupKeys = ["sound", "display", "network", "bluetooth", "notifications"];
            for (const query of ["", " ", "brightness", "volume", "wifi", "bluetooth", "notifications"]) {
                Launcher.query = query;
                check(!Launcher.results.some(r => r.kind === "desktop" && popupKeys.includes(r.action.key)), "no popover-only actions for " + query);
            }
            for (const [query, key] of [["volume", "mute"], ["wifi", "wifi"], ["bluetooth", "bluetooth-power"], ["night mode", "night"]]) {
                Launcher.query = query;
                check(Launcher.results.some(r => r.kind === "desktop" && r.action.key === key), "alias " + query);
            }
            check(Launcher.classifyQuery(" ").mode === "main", "space retains full app listing");
            for (const mode of Launcher.modes) {
                check(Launcher.classifyQuery(mode.prefix).mode === mode.prefix, "prefix " + mode.prefix);
            }
            Hyprland.toplevels = {values: [{title: "Firefox test window", address: "123", workspace: {id: 1, name: "1"}, lastIpcObject: {class: "firefox"}}]};
            for (const query of ["_", "_firefox", "_ firefox", "  _firefox", "_\tFirefox"]) {
                check(Launcher.classifyQuery(query).mode === Launcher.windowPrefix, "explicit window mode " + query);
            }
            check(Launcher.classifyQuery("_ firefox").text === "firefox", "explicit window query strips its prefix");
            Launcher.query = "_firefox";
            check(Launcher.results[0]?.kind === "window" && Launcher.results[0].address === "123", "compact underscore query offers the matching window");
            Hyprland.toplevels = {values: [
                {address: "111", wayland: {appId: "chrome-test-Default"}},
                {address: "222", wayland: {appId: "chromium"}}
            ]};
            check(LauncherFiles.browserWindows("/tmp/index.html") === "chrome-test-Default 111\nchromium 222", "HTML lists windows by app");
            check(LauncherFiles.browserWindows("/tmp/index.XHTML").includes("chromium 222"), "XHTML lists windows too");
            check(LauncherFiles.browserWindows("/tmp/notes.txt") === "", "text files do not change browser focus");
            Hyprland.toplevels = {values: []};
            check(LauncherFiles.browserWindows("/tmp/index.html") === "", "HTML supports no open window");
            check(Launcher.classifyQuery("_projects").mode === "main", "unmatched underscore query falls back");
            Launcher.query = "_zzmissingwindow";
            check(Launcher.results[0]?.kind === "url" && Launcher.results[0].badge === ".", "unmatched window query reaches web fallback");
            const htmlPath = "_projects/_personal/liquidglass/launcher/prototypes/index.html";
            for (const query of [htmlPath, "  " + htmlPath, "~/" + htmlPath, "/home/test/" + htmlPath, "./" + htmlPath]) {
                const classified = Launcher.classifyQuery(query);
                check(classified.mode === Launcher.pathPrefix && classified.text.includes("_projects"), "filepath keeps underscore " + query);
            }
            LauncherFiles.fdHits = {q: htmlPath, list: [{path: Settings.home + "/" + htmlPath, dir: false}]};
            Launcher.query = htmlPath;
            check(Launcher.pathMode && Launcher.results[0]?.path === Settings.home + "/" + htmlPath, "relative HTML path produces an actionable file row");
            Hyprland.toplevels = {values: []};
            check(Launcher.classifyQuery("_firefox").mode === "main", "closing the matching window enables fallback");
            check(Launcher.classifyQuery("_").mode === Launcher.windowPrefix, "bare underscore keeps empty window mode open");
            Launcher.query = "https://example.com";
            check(Launcher.results[0].kind === "url", "automatic URL precedence");
            check(Launcher.classifyQuery("example.com/docs").url?.host === "example.com", "URL paths keep URL precedence");
            for (const address of ["person@example.com", "First.Last+tag@sub.example.co.uk"]) {
                Launcher.query = address;
                check(!Launcher.pathMode && Launcher.classification.email === address, "address inference takes precedence over file suffix");
                check(Launcher.results[0]?.url === Email.web + "#search/" + encodeURIComponent(address), "address offers encoded Gmail search");
            }
            for (const invalid of ["name@", "@example.com", "a..b@example.com", "a b@example.com", "name@example..com"])
                check(!Launcher.parseEmail(invalid), "incomplete address stays ordinary input");
            check(Launcher.classifyQuery("2/3").math, "division keeps calculator precedence");
            Launcher.calcAnswer = {expr: "2+2", text: "4"};
            Launcher.query = "2+2";
            check(Launcher.results[0].kind === "calc", "automatic calculator precedence");

            Launcher.db = ({"desktop:display": {count: 100, last: Date.now()}, "desktop:mute": {count: 10, last: Date.now()}, "desktop:night": {count: 2, last: Date.now()}});
            Launcher.query = "";
            check(Launcher.results[0].action.key === "mute", "history ranking");
            check(!Launcher.results.some(r => r.kind === "desktop" && popupKeys.includes(r.action.key)), "old popover history cannot restore removed actions");
            const ids = Launcher.results.filter(r => r.kind === "desktop").map(r => r.action.key);
            check(new Set(ids).size === ids.length, "home actions do not duplicate history");
            const app = Launcher.appIndex.find(a => a.entry.name === "Launcher regression app");
            check(!!app, "fixture desktop app indexed");
            const history = {};
            history[app.entry.id] = {count: 20, last: Date.now()};
            Launcher.db = history;
            check(Launcher.results[0].kind === "app" && Launcher.results[0].entry.id === app.entry.id, "frequent apps included on home");
            Launcher.query = "zzlauncher";
            check(Launcher.results[0].kind === "app", "application matching remains first for exact app keywords");
            const companion = Launcher.results.findIndex(r => r.kind === "app" && r.id === "launcher-continuity");
            check(companion > 0, "selection fixture starts below the frequent app");
            Launcher.index = companion;
            Launcher.query = "continuity";
            check(Launcher.index === 0, "narrowing selects the first match");
            Launcher.query = "zzlauncher";
            check(Launcher.index === 0 && Launcher.selected?.id === app.id, "broadening selects the first match instead of retaining the old app");
            Launcher.query = "regression";
            check(Launcher.index === 0 && Launcher.selected?.id !== "launcher-continuity", "missing selection falls back to first match");
            Launcher.query = "#";
            check(Launcher.index === 0, "mode changes reset selection");
            Launcher.query = "";
            Settings.disabled = ({night: true});
            check(!!desktop("night"), "direct action works independently of bar module");
            Settings.disabled = ({});
            Bluetooth.present = false;
            check(!desktop("bluetooth") && !desktop("bluetooth-power"), "absent Bluetooth excluded");
            Bluetooth.present = true;
            Network.wifi = null;
            check(!desktop("wifi"), "Wi-Fi action unavailable without Wi-Fi device");
            Network.wifi = ({});
            Audio.sink = null;
            check(!desktop("mute"), "mute unavailable without audio");
            Audio.sink = ({audio: {}});

            Launcher.show();
            activateDesktop("settings");
            check(Preferences.shown && !Launcher.shown, "Settings opens shell preferences and closes launcher");
            Preferences.shown = false;
            Launcher.show();
            activateDesktop("mute");
            check(Audio.muted && !Launcher.shown && desktop("mute").title === "Unmute Sound", "mute changes state and label");
            check(Launcher.db["desktop:mute"].count === 1, "action usage recorded");
            Launcher.show();
            activateDesktop("night");
            check(NightMode.on, "night action delegates to service");
            Launcher.show();
            activateDesktop("wifi");
            check(!Network.wifiOn, "Wi-Fi action delegates to service");
            Launcher.show();
            activateDesktop("bluetooth-power");
            check(!Bluetooth.on && !Launcher.shown, "Bluetooth power-off delegates and closes");
            checkBluetooth();
            checkBluetoothHistory();

            Launcher.db = ({});
            Launcher.show();
            check(!Launcher.results.some(r => r.action), "unused desktop actions stay off home");
            check(!Launcher.appIndex.some(a => a.entry.id === "launcher-hidden"), "hidden apps are not indexed");
            Settings.showDesktopActions = false;
            Launcher.db = ({"launcher-regression:private": {count: 100, last: Date.now()}});
            for (const query of ["", "regression priv"]) {
                Launcher.query = query;
                check(!Launcher.results.some(r => r.kind === "app" && r.action), "desktop-action switch hides history and search for " + query);
            }
            check(Launcher.appIndex.some(a => a.entry.id === "launcher-regression"), "desktop-action switch keeps the app");
            Settings.showDesktopActions = true;
            Settings.hiddenApps = ["launcher-hidden", "launcher-regression:private"];
            check(!Launcher.appIndex.some(a => a.id === "launcher-regression:private"), "enabled desktop actions still respect individual exclusions");
            Settings.hiddenApps = ["launcher-hidden"];
            Launcher.db = ({});
            Launcher.query = "regression priv";
            const priv = Launcher.results.findIndex(r => r.kind === "app" && r.action?.name === "Private window");
            check(priv === 0 && Launcher.results[0].subtitle === "Launcher regression app", "desktop action found by app and action name");
            Launcher.activate(priv);
            check(Launcher.db["launcher-regression:private"]?.count === 1 && !Launcher.shown, "desktop action launches and is ranked");
            Launcher.show();
            check(Launcher.results.some(r => r.action?.name === "Private window"), "used desktop action joins home");
            Launcher.query = "launcher regression app";
            Launcher.index = Launcher.results.findIndex(r => r.kind === "app" && !r.action);
            check(Launcher.rowActions.map(a => a.key + (a.shown === false ? "-" : "")).join() === "activate,aside-", "Open Aside is a shortcut, not a button");
            check(Launcher.runShortcut("shift+return") && Hyprland.launched === `hl.dsp.exec_cmd("'/usr/bin/true'", { workspace = "empty silent" })` && !Launcher.shown, "Shift+Enter opens an app on an empty workspace, silently: " + Hyprland.launched);
            Launcher.show();
            Launcher.query = "launcher regression app";
            Launcher.activate(Launcher.results.findIndex(r => r.kind === "app" && !r.action));
            check(Hyprland.launched === `hl.dsp.exec_cmd("'/usr/bin/true'", {})` && !Launcher.shown, "Enter opens an app through Hyprland, clear of the bar's environment: " + Hyprland.launched);
            Launcher.show();
            Launcher.db = ({});

            LauncherMusic.rows = [{kind: "music-track", title: "Track", subtitle: ""}];
            Launcher.query = "#track";
            Launcher.activate(0, "queue");
            check(LauncherMusic.activated === "queue" && Launcher.shown, "Enter queues without closing");
            Launcher.activate(0, "play");
            check(LauncherMusic.activated === "play", "Ctrl+Enter play dispatch preserved");

            const addressEntry = (address, name, at) => ({address, name, at,
                fields: Fuzzy.prepFields([[address, 1], [name, 0.8]])});
            MailAddresses.entries = [
                addressEntry("rsample@example.com", "Robin Sample", 20),
                addressEntry("unrelated@example.com", "Other Person", 10)
            ];
            Launcher.query = "@sampl";
            check(Launcher.results[0]?.kind === "mail-address" && Launcher.results[0].address === "rsample@example.com",
                "partial mailbox addresses appear before pending message results");
            const thread = {id: "address-thread", subject: "A matching message", from: "Robin", at: 0};
            Email.found = {q: "sampl", rows: [thread]};
            check(Launcher.results.map(r => r.kind).join(",") === "mail-address,mail", "address suggestions precede matching mail threads");
            Launcher.query = "@rsmpl";
            check(Launcher.results[0]?.address === "rsample@example.com", "address matching accepts non-contiguous letters");
            Launcher.query = "@robin";
            check(Launcher.results[0]?.address === "rsample@example.com", "mailbox display names also find their addresses");
            Launcher.activate(0, "queue");
            check(Launcher.query === '@from:"rsample@example.com"' && test.adopted === Launcher.query && Launcher.shown,
                "choosing an address fills a sender search and keeps the launcher open");
            check(!Launcher.results.some(r => r.kind === "mail-address"), "Gmail operators suppress address suggestions");
            Launcher.query = "@sampl";
            Email.found = {q: "sampl", rows: [thread]};
            MailAddresses.trouble = "Offline";
            check(Launcher.results[0]?.kind === "mail-address" && Launcher.results.some(r => r.kind === "mail"),
                "an address-index failure preserves cached suggestions and message results");
            MailAddresses.trouble = "";
            Launcher.query = "@";
            check(!Launcher.results.some(r => r.kind === "mail-address"), "bare at-sign keeps the unread-mail view");
            MailAddresses.entries = [];
            Email.found = null;

            Launcher.query = "shutdown";
            const off = Launcher.results.findIndex(r => r.kind === "power" && r.action.key === "shutdown");
            check(off >= 0, "existing power search preserved");
            Launcher.index = off;
            Launcher.activate(off);
            check(Launcher.armed === "shutdown" && Launcher.shown && !Power.ran.length, "first press arms shut down without running it");
            check(Launcher.results[off].armed && Launcher.results[off].glyph === Theme.glyph.powerConfirm && Launcher.results[off].subtitle.startsWith("Are you sure"), "armed row shows the tick and the question");
            Launcher.activate(off);
            check(Power.ran.join() === "--poweroff" && !Launcher.shown, "second press runs it and closes");
            Power.ran = [];

            Launcher.show();
            Launcher.query = "!";
            check(Launcher.classification.mode === "!" && Launcher.queryIcon === Theme.glyph.launcherPower, "! is the power mode");
            check(Launcher.results.map(r => r.action.key).join() === "suspend,shutdown,lock", "! lists every power action in menu order");
            Launcher.index = 1;
            Launcher.activate(1);
            check(Launcher.armed === "shutdown", "! rows arm too");
            Launcher.index = 2;
            check(Launcher.armed === "" && !Launcher.results[1].armed, "moving off a row disarms it");
            Launcher.index = 1;
            Launcher.activate(1);
            Launcher.query = "!s";
            check(Launcher.armed === "", "typing disarms");
            Launcher.activate(Launcher.results.findIndex(r => r.action.key === "suspend"));
            check(Power.ran.join() === "--suspend" && !Launcher.shown, "sleep runs at once");
            Power.ran = [];
            Launcher.openWith("!");
            Launcher.query = "!lo";
            check(Launcher.results[0]?.action.key === "lock", "! narrows by what is typed");
            Launcher.activate(0);
            check(Power.ran.join() === "--lock" && !Launcher.shown, "lock runs at once");
            Power.ran = [];
            Launcher.openWith("!");
            check(Launcher.shown && Launcher.query === "!", "right-click opens on the power rows");
            Launcher.openWith("!");
            check(!Launcher.shown, "a second right-click closes it");

            Launcher.db = ({});
            Launcher.show();
            check(Launcher.modes.some(mode => mode.prefix === ":" && mode.hint === "emoji"), "the emoji mode is in the hints");
            check(Launcher.modes.some(mode => mode.prefix === ">" && mode.hint === "run"), "the run mode is in the hints");
            check(Launcher.queryHints.map(h => h.prefix + h.hint).join() === "?help", "by default the empty field hints help alone");
            Settings.launcherHelpHint = false;
            check(Launcher.queryHints.length === 0, "help off too, it hints nothing");
            Settings.launcherHelpHint = true;
            Settings.launcherHints = "all";
            Settings.launcherHelpHint = false;
            check(Launcher.queryHints.map(h => h.prefix).join("") === '.@:#_>!=,\"/*', "help off leaves it out of all");
            Settings.launcherHelpHint = true;
            Settings.launcherHints = "off";
            Settings.launcherHints = "all";
            check(Launcher.queryHints.map(h => h.prefix).join("") === '.@:#_>!?=,\"/*', "all hints every mode, in the groups' order");
            Settings.launcherHints = "cycle";
            check(Launcher.queryHints === Launcher.hintGroups[0], "cycling, an empty query hints the first group of modes");
            Launcher.query = ",";
            check(Launcher.queryHints.map(h => h.prefix).join() === "task,timer,alarm,event,event", "a bare plan symbol hints what a line makes");
            Launcher.query = ", 25m";
            check(Launcher.queryHints.length === 0, "typing takes the hint away");
            // Notes are a button on the row (Launcher.planActions), not a hint.
            Launcher.query = ",call bank";
            check(Launcher.queryHints.length === 0, "a task line has no hint of its own");
            Launcher.query = "?";
            check(Launcher.classification.mode === "?" && Launcher.queryIcon === Theme.glyph.launcherHelp, "? is help");
            const helpRows = () => Launcher.results.filter(r => r.kind === "help");
            const bindRows = () => Launcher.results.filter(r => r.kind === "keybind");
            check(helpRows().length === Launcher.modes.length - 1 && helpRows().every(r => r.prefix !== "?"), "help lists every other mode");
            check(Launcher.results.find(r => r.prefix === ",").title.includes("alarms"), "help spells out what the plan word covers");
            const hyprRows = () => bindRows().filter(r => r.title.startsWith("Hyprland: "));
            for (let i = 0; i < 40 && !hyprRows().length; i++)
                fileKeys.wait(50);
            check(Launcher.results.findIndex(r => r.kind === "keybind") === helpRows().length, "keybinds follow the modes");
            check(bindRows().slice(0, Launcher.launcherKeys.length).every(r => r.title.startsWith("Launcher: "))
                && bindRows()[0].subtitle === "Tab / Shift + Tab", "the launcher's own keys come first");
            check(JSON.stringify(hyprRows().map(r => [r.title, r.subtitle])) === JSON.stringify([["Hyprland: Open the launcher", "Super + L"], ["Hyprland: Move focus left", "Super + I / ←"], ["Hyprland: Move window", "Super + Left Drag"], ["Hyprland: Resize left", "resize  ·  Shift + H"]]), "keybinds read as their description and keys: " + JSON.stringify(hyprRows().map(r => [r.title, r.subtitle])));
            const lastHelp = Launcher.results[Launcher.results.length - 1];
            check(lastHelp.kind === "note" && lastHelp.title === "1 keybind has no description", "binds without a description are counted, and click listeners are not binds");
            Launcher.query = "?focus";
            check(helpRows().length === 0 && bindRows().length === 1 && bindRows()[0].title === "Hyprland: Move focus left" && Launcher.results.length === 1, "help searches the keybinds too");
            Launcher.activate(0);
            check(Launcher.shown && Launcher.query === "?focus", "Enter on a keybind leaves the cheatsheet up");
            Launcher.query = "?hypr";
            check(helpRows().length === 0 && bindRows().length === 4, "?hypr narrows to the keybinds");
            Launcher.query = "?music";
            check(helpRows().length === 1 && Launcher.results[0].badge === Launcher.musicPrefix, "help narrows by what is typed");
            Launcher.activate(0);
            check(Launcher.shown && Launcher.query === Launcher.musicPrefix, "Enter on a help row goes to that mode");
            Launcher.query = "";
            Launcher.query = ">echo test";
            check(Launcher.classification.mode === ">" && Launcher.results[0].kind === "command" && Launcher.results[0].title === "echo test", "> offers to run what is typed");
            for (const query of ["lol", "greece"]) {
                Launcher.query = query;
                check(Launcher.classification.mode === "main" && !Launcher.results.some(r => r.kind === "emoji"), "emoji stay in their own mode for " + query);
            }
            Launcher.query = ":lol";
            check(Launcher.classification.mode === ":" && Launcher.classification.text === "lol", "a colon asks for emoji");
            Launcher.query = "/";


            console.log("PASS: launcher discovery, ranking, prefixes and direct actions");
            Qt.quit();
        } catch (error) {
            fail(error);
        }
    }
    function fail(error) {
        console.log("FAIL: " + error + "\\n" + error.stack);
        Qt.quit();
    }
    Timer { interval: 100; running: true; onTriggered: test.run() }
}
'''


def check_file_dispatch(target):
    """Run the launcher's file-opening command with a harmless default opener."""
    source = (ROOT / "src/services/LauncherFiles.qml").read_text()
    match = re.search(r'Quickshell\.execDetached\(\["sh", "-c", (\x27[^\n]+?\x27), "sh", r\.path', source)
    script = ast.literal_eval(match.group(1))
    bin_dir = target / "bin"
    bin_dir.mkdir()
    opener = bin_dir / "xdg-open"
    opener.write_text('#!/bin/sh\nif [ -n "$LAUNCHER_TEST_OPEN_LOG" ]; then printf "%s\\n" "$1" > "$LAUNCHER_TEST_OPEN_LOG"; fi\nprintf "default\\n%s\\n" "$1"\n')
    opener.chmod(0o700)
    mime = bin_dir / "xdg-mime"
    mime.write_text('#!/bin/sh\nprintf "%s\\n" "$LAUNCHER_TEST_HANDLER"\n')
    mime.chmod(0o700)
    focus = bin_dir / "hyprctl"
    focus.write_text('#!/bin/sh\nprintf "%s\\n%s\\n" "$1" "$2" > "$LAUNCHER_TEST_FOCUS"\n')
    focus.chmod(0o700)
    focus_log = target / "focus.log"
    env = dict(os.environ, PATH=str(bin_dir) + os.pathsep + os.environ["PATH"], LAUNCHER_TEST_HANDLER="chromium.desktop", LAUNCHER_TEST_FOCUS=str(focus_log))
    windows = "chrome-test-Default 111\nchromium 222"
    browser = 'hl.dsp.focus({ window = "address:0x222" })'
    cases = [
        ("index.html", b"<!doctype html><title>Test</title>", "default"),
        ("index.htm", b"<html><title>Test</title></html>", "default"),
        ("index.HTML", b"<html><title>Test</title></html>", "default"),
        ("index.xhtml", b'<html xmlns="http://www.w3.org/1999/xhtml"/>', "default"),
        ("empty.html", b"", "default"),
        ("page with 'quotes'.html", b"<html/>", "default"),
        ("notes.txt", b"ordinary text", "editor"),
        ("empty.txt", b"", "editor"),
        ("image.bin", b"\x00\x01\x02\xff", "default"),
    ]
    for name, content, expected in cases:
        if focus_log.exists():
            focus_log.unlink()
        path = target / name
        path.write_bytes(content)
        result = subprocess.run(
            ["sh", "-c", script, "sh", str(path), windows, "/usr/bin/printf", "editor\\n%s\\n", str(path)],
            env=env, capture_output=True, text=True, timeout=5, check=True,
        )
        assert result.stdout == f"{expected}\n{path}\n", f"{name}: {result.stdout!r}"
        html = path.suffix.lower() in (".htm", ".html", ".xhtml")
        assert focus_log.exists() == html, f"{name}: browser focus is only used for HTML"
        if html:
            assert focus_log.read_text() == f"dispatch\n{browser}\n"
    path = target / "index.html"
    for handler, open_windows in [("firefox.desktop", windows), ("chromium.desktop", "")]:
        result = subprocess.run(
            ["sh", "-c", script, "sh", str(path), open_windows, "/usr/bin/true"],
            env=dict(env, LAUNCHER_TEST_HANDLER=handler), capture_output=True, text=True, timeout=5, check=True,
        )
        assert result.stdout == f"default\n{path}\n" and not focus_log.exists(), "a default browser with no open window opens without changing focus"
    subprocess.run(
        ["sh", "-c", script, "sh", str(path), "chromium 222\nFirefox 333", "/usr/bin/true"],
        env=dict(env, LAUNCHER_TEST_HANDLER="firefox.desktop"), capture_output=True, text=True, timeout=5, check=True,
    )
    assert focus_log.read_text() == 'dispatch\nhl.dsp.focus({ window = "address:0x333" })\n', "another default browser is focused by its own window"
    print("PASS: HTML/XHTML use default applications; text and binary dispatch preserved")


MENU_TEST = '''import QtQuick
import QtQuick.Window
import "src/lib/Fuzzy.js" as Fuzzy
import QtTest
import Quickshell
import qs.src.core
import qs.src.services
import qs.src.modules
ShellRoot {
    LauncherMenu { id: menu }
    TestCase { id: keys; when: false }
    property bool trackEntrance: true
    property bool sawWide: false
    property bool sawNarrow: false
    property bool geometryChanged: false
    Timer { interval: 16; repeat: true; running: Launcher.shown && trackEntrance; onTriggered: {
        const box = keys.findChild(menu, "box"), input = keys.findChild(menu, "input");
        sawWide = sawWide || box.width > 680;
        sawNarrow = sawNarrow || box.width < 680;
        geometryChanged = geometryChanged || box.height !== 54 || box.radius !== Theme.panelRadius || Math.abs(box.x + box.width / 2 - menu.width / 2) > 1 || input.scale !== 1 || input.font.pixelSize !== Theme.queryTextSize;
    } }
    function check(ok, message) { if (!ok) throw new Error(message); }
    function checkActionSelection(input) {
        const thread = {id: "action-mail", subject: "Mail", from: "Sender Name", address: "sender@example.org", at: 0, unread: false, messages: []};
        Email.threads = [thread];
        input.adopt("@"); keys.wait(10);
        check(Launcher.actionIndex === 0, "mail initially selects open in gmail");
        check(Launcher.rowActions[3].key === "search-sender" && Launcher.rowActions[3].live,
            "mail offers search sender as an optional action");
        MailAddresses.entries = [{address: "rsample@example.com", name: "Robin", at: 0,
            fields: Fuzzy.prepFields([["rsample@example.com", 1], ["Robin", 0.8]])}];
        input.adopt("@sampl"); keys.wait(10);
        check(Launcher.rowActions[0].label === "Search Sender" && Launcher.actionIndex === 0 && !Launcher.rowActions[1].live,
            "matching addresses select search sender and disable the inline reader");
        menu.accept(false); keys.wait(10);
        check(input.text === '@from:"rsample@example.com"' && Launcher.shown && input.activeFocus,
            "Enter on an address adopts its sender search and keeps typing focused");
        MailAddresses.entries = [];
        input.adopt("@"); keys.wait(10);
        menu.runAction(1); keys.wait(10);
        check(!!LauncherMail.open, "sender search is also available from the inline reader");
        Launcher.moveAction(1); Launcher.moveAction(1);
        check(Launcher.chosenAction === "search-sender", "action navigation reaches search sender");
        menu.accept(false); keys.wait(10);
        check(input.text === '@from:"sender@example.org"' && Launcher.shown && input.activeFocus && !LauncherMail.open,
            "search sender uses the address rather than the display name and returns to search");
        input.adopt("@"); keys.wait(10);
        Email.threads = [Object.assign({}, thread, {address: ""})]; keys.wait(10);
        check(!Launcher.rowActions[3].live, "mail without a sender address cannot search sender");
        Launcher.chosenAction = "activate";
        Email.threads = [];
        Email.found = {q: LauncherMail.recentMail, rows: [], at: Date.now()};
        keys.wait(10);
        check(Launcher.actionIndex === 2 && Launcher.chosenAction === "activate", "empty mail falls back to new mail without forgetting open in gmail");
        Email.threads = [thread]; keys.wait(10);
        check(Launcher.actionIndex === 0, "mail restores open in gmail when results return");
        Launcher.moveAction(1);
        check(Launcher.chosenAction === "mail-fold", "read is the remembered mail action");
        input.adopt("@missing");
        Email.found = {q: "missing", rows: []}; keys.wait(10);
        check(Launcher.actionIndex === 2 && Launcher.chosenAction === "mail-fold", "unmatched search falls back without forgetting read");
        input.adopt("@matching");
        Email.found = {q: "matching", rows: [thread]}; keys.wait(10);
        check(Launcher.actionIndex === 1, "typing a matching query restores read");
        input.adopt("@waiting"); keys.wait(10);
        check(Launcher.actionIndex === 2, "pending mail search also selects new mail");
        Launcher.moveAction(1);
        input.adopt("@"); keys.wait(10);
        check(Launcher.actionIndex === 2 && Launcher.chosenAction === "play", "explicitly choosing the fallback replaces the old preference");
        Email.threads = [];
        Email.found = null;

        input.adopt("#artist");
        const artist = {kind: "music-artist", key: "artist:0", title: "Artist", subtitle: "", foldable: true, opened: false, opens: "Albums"};
        const track = {kind: "music-track", title: "Track", subtitle: ""};
        LauncherMusic.rows = [artist, track]; keys.wait(10);
        Launcher.moveAction(-1);
        check(Launcher.chosenAction === "music-fold", "music remembers the tree action");
        Launcher.index = 1; keys.wait(10);
        check(Launcher.actionIndex === 0 && Launcher.chosenAction === "music-fold", "a track falls back to queue without forgetting expand");
        Launcher.index = 0; keys.wait(10);
        check(Launcher.actionIndex === 2, "returning to an artist restores expand");
        LauncherMusic.rows = []; keys.wait(10);
        check(Launcher.actionIndex === -1, "empty music has no selected action");
        input.adopt("#matching"); LauncherMusic.rows = [artist]; keys.wait(10);
        check(Launcher.actionIndex === 2, "music restores expand after an empty search");

        input.adopt("/"); keys.wait(30);
        const path = {path: Settings.home + "/notes.txt", dir: false, fields: Fuzzy.prepFields([["notes.txt", 1]])};
        LauncherFiles.pathCache = [path]; keys.wait(10);
        Launcher.moveAction(1); Launcher.moveAction(1);
        check(Launcher.chosenAction === "copy-path", "files remember copy path");
        LauncherFiles.pathCache = []; keys.wait(10);
        check(Launcher.actionIndex === -1, "empty files have no selected action");
        LauncherFiles.pathCache = [path]; keys.wait(10);
        check(Launcher.actionIndex === 2, "files restore copy path when results return");
        LauncherFiles.pathCache = [];

        input.adopt(Launcher.textPrefix + "zzfixture"); keys.wait(10);
        LauncherText.hits = {q: "zzfixture", list: [{path: Settings.home + "/notes.txt", line: 1, text: "zzfixture", depth: 3}]}; keys.wait(10);
        const textKeys = Launcher.rowActions.map(action => action.key);
        check(textKeys.includes("copy-path") && !textKeys.includes("complete-path"), "text hits copy their path but have none to complete");
        LauncherText.hits = null;

        input.adopt('"'); keys.wait(30);
        const clip = {id: "action-clip", line: "1\\tfixture", text: "fixture", fields: [["fixture", 1]]};
        LauncherClipboard.clipEntries = [clip]; keys.wait(10);
        Launcher.moveAction(1);
        check(Launcher.chosenAction === "forget", "clipboard remembers delete");
        LauncherClipboard.clipEntries = []; keys.wait(10);
        check(Launcher.actionIndex === -1, "empty clipboard has no selected action");
        LauncherClipboard.clipEntries = [clip]; keys.wait(10);
        check(Launcher.actionIndex === 1, "clipboard restores delete when results return");
        LauncherClipboard.clipEntries = [];
        Launcher.openWith("@"); keys.wait(10);
        check(input.text === "@" && Launcher.chosenAction === "activate", "external mode changes reset the remembered action");
        input.adopt(""); keys.wait(10);
        check(Launcher.chosenAction === "activate", "changing mode resets the remembered action");
    }
    Timer { interval: 150; running: true; onTriggered: {
        try {
            Launcher.db = ({});
            Launcher.show();
            menu.requestActivate(); keys.wait(20);
            keys.wait(400);
            const box = keys.findChild(menu, "box");
            const input = keys.findChild(menu, "input");
            if (Quickshell.env("LAUNCHER_TEST_ACTIONS")) {
                checkActionSelection(input);
                console.log("PASS: launcher menu action fallback and restoration");
                Qt.quit();
                return;
            }
            const hint = keys.findChild(menu, "hint");
            const list = keys.findChild(menu, "list");
            const divider = keys.findChild(menu, "divider");
            const modes = keys.findChild(menu, "modeHints");
            const placeholder = keys.findChild(menu, "placeholder");
            const searchIcon = keys.findChild(menu, "searchIcon");
            const actionBar = keys.findChild(menu, "actionBar");
            const actionButtons = keys.findChild(menu, "actionButtons");
            trackEntrance = false;
            check(sawWide && sawNarrow && !geometryChanged && box.width === 680, "lateral spring settles without scaling text, height or corners");
            check(box.height === 54 && box.radius === Theme.panelRadius && !list.enabled, "starts with field only and existing radius");
            check(divider.opacity === 0 && hint.visible && placeholder.visible && searchIcon.visible, "compact field shows Search, magnifier and mode hints without divider");
            check(Launcher.hintGroups.map(group => group.map(mode => mode.prefix).join("")).join(" ") === '.@:# _>!? =,\"/*', "requested hint groups: look up, the session, your own things");
            check([].concat(...Launcher.hintGroups).length === Launcher.modes.length && Launcher.modes.every(mode => [].concat(...Launcher.hintGroups).includes(mode)), "every mode is in one group");
            check(Launcher.hintPage === 0 && Launcher.queryHints === Launcher.hintGroups[0], "an opening starts on the first group");
            keys.tryVerify(() => Launcher.hintPage === 1, hint.turnMs + 1000);
            keys.tryVerify(() => modes.opacity === 1, 1000);
            check(Launcher.queryHints === Launcher.hintGroups[1] && hint.visible, "the field turns to the next group and fades back in");
            // The row lays a new group out a frame later; measure once it has.
            const showing = page => modes.children.filter(c => c.modelData).map(c => c.modelData.prefix).join("") === Launcher.hintGroups[page].map(m => m.prefix).join("");
            Launcher.hintPage = 2;
            keys.tryVerify(() => showing(2), 500);
            keys.wait(30);
            check(Launcher.queryHints === Launcher.hintGroups[2] && hint.room >= hint.implicitWidth && hint.visible, "the longest group fits");
            Launcher.hintPage = 3;
            check(Launcher.queryHints === Launcher.hintGroups[0], "and after the last, the first again");
            Launcher.hintPage = 0;
            keys.tryVerify(() => showing(0), 500);
            keys.wait(30);
            Settings.launcherHints = "off";
            keys.tryVerify(() => modes.children.filter(c => c.modelData).length === 1, 500);
            keys.wait(30);
            check(hint.visible && placeholder.visible && modes.children.find(c => c.modelData)?.modelData.hint === "help", "off with help on keeps ? help beside Search");
            Settings.launcherHelpHint = false;
            check(!hint.visible && placeholder.visible, "both off hide the line and leave Search");
            Settings.launcherHelpHint = true;
            Settings.launcherHints = "all";
            keys.tryVerify(() => modes.children.filter(c => c.modelData).length === Launcher.modes.length, 500);
            keys.wait(30);
            check(hint.visible && hint.room >= hint.implicitWidth, "every mode's hint fits the empty field");
            check(placeholder.visible === (hint.implicitWidth <= hint.bare - placeholder.implicitWidth) && !placeholder.visible, "Search gives way to the whole line");
            input.adopt("x"); keys.wait(30);
            check(!hint.visible && !placeholder.visible, "typing takes the line away");
            input.adopt(""); keys.wait(30);
            Settings.launcherHints = "cycle";
            keys.tryVerify(() => hint.visible && showing(0) && placeholder.visible, 500);
            keys.wait(30);
            // Wider symbols leave the hint under a pixel to spare at rest, and the
            // open spring narrows the box by eight.
            const defaultPrefixes = Settings.launcherPrefixes;
            const defaultHintWidth = modes.implicitWidth;
            Settings.launcherPrefixes = Object.assign({}, defaultPrefixes, {web: "@", mail: "%"});
            keys.tryVerify(() => modes.implicitWidth > defaultHintWidth, 500);
            console.log("MEASURE: hint wants " + hint.implicitWidth + " of " + hint.room);
            for (const ratio of [1012 / 960, 948 / 960, 1.03, 1]) {
                menu.widthRatio = ratio;
                check(hint.visible, "the hint holds through the spring at " + ratio);
            }
            Settings.launcherPrefixes = defaultPrefixes;
            keys.tryVerify(() => modes.implicitWidth === defaultHintWidth, 500);
            check(!keys.findChild(menu, "disclosure"), "chevron removed");
            const files = modes.children.find(child => child.modelData?.prefix === ".");
            check(files.children[0].font.bold && files.children[1].font.pixelSize < files.children[0].font.pixelSize, "mode symbols are bold and labels smaller");
            checkActionSelection(input);
            for (const [query, icon] of [
                ["", Theme.glyph.launcher], ["zzlauncher", Theme.glyph.launcher],
                ["=", Theme.glyph.launcherCalc], ["2+2", Theme.glyph.launcherCalc], ["2/3", Theme.glyph.launcherCalc],
                ['"', Theme.glyph.clipboard], ["_", Theme.glyph.launcherWindow],
                ["/", Theme.glyph.folder], ["~/docs", Theme.glyph.folder],
                [",", Theme.glyph.tasks], [",call mum", Theme.glyph.tasks], [",0m", Theme.glyph.tasks],
                [",25m tea", Theme.glyph.timer], [",7:30 wake up", Theme.glyph.alarm], [",8pm dinner", Theme.glyph.alarm],
                ["#", Theme.glyph.launcherMusic], [".", Theme.glyph.launcherWeb], [".y cats", Theme.glyph.launcherWeb],
                ["example.com/docs", Theme.glyph.launcherWeb], ["no-fixture-can-match-this", Theme.glyph.launcherWeb],
                ["_zzmissingwindow", Theme.glyph.launcherWeb],
                ["@", Theme.glyph.mailUnread], ["person@example.com", Theme.glyph.mailUnread],
                ["!", Theme.glyph.launcherPower], ["?", Theme.glyph.launcherHelp], [":", Theme.glyph.launcherEmoji], [">", Theme.glyph.launcherCommand],
                ["", Theme.glyph.launcher]
            ]) {
                input.adopt(query); keys.wait(30);
                check(searchIcon.text === icon && searchIcon.y === 0, "query icon and vertical offset for " + query);
            }
            keys.wait(Theme.rollMs * 1.45 + 180);
            const arrivingIcon = keys.findChild(searchIcon, "arrivingIcon");
            const departingIcon = keys.findChild(searchIcon, "departingIcon");
            input.adopt(".cats"); keys.wait(Theme.rollMs * 1.45 + 210);
            input.adopt(""); keys.wait(40);
            check(searchIcon.shown === Theme.glyph.launcherWeb && !searchIcon.rolling, "brief empty query does not flash or roll to the magnifier");
            input.adopt("=2+2"); keys.wait(80);
            check(searchIcon.shown === Theme.glyph.launcherWeb && !searchIcon.rolling, "new mode waits for the icon choice to settle");
            keys.wait(100);
            check(searchIcon.rolling && searchIcon.shown === Theme.glyph.launcherCalc && searchIcon.was === Theme.glyph.launcherWeb, "stable calculator rolls directly from web without the intermediate magnifier");
            keys.wait(Theme.rollMs * 1.45 + 30);
            input.adopt(".cats"); keys.wait(40);
            input.adopt("=2+3"); keys.wait(180);
            check(searchIcon.shown === Theme.glyph.launcherCalc && !searchIcon.rolling, "returning to the displayed mode cancels the pending icon change");
            input.adopt(""); keys.wait(Theme.rollMs * 1.45 + 210);
            input.adopt("=2+2"); keys.wait(195);
            check(searchIcon.rolling && searchIcon.was === Theme.glyph.launcher && searchIcon.shown === Theme.glyph.launcherCalc, "mode change rolls from SVG magnifier to calculator");
            check(departingIcon.visible && departingIcon.y < 0 && arrivingIcon.y > 0 && arrivingIcon.scale < 1 && departingIcon.scale < 1, "icons roll up, shrink and grow like the numbers");
            const rollTime = searchIcon.s;
            input.adopt("=2+3"); keys.wait(30);
            check(searchIcon.s > rollTime && searchIcon.was === Theme.glyph.launcher, "typing within one mode leaves the roll running");
            input.adopt(".cats"); keys.wait(190);
            check(searchIcon.rolling && searchIcon.shown === Theme.glyph.launcherWeb && searchIcon.was === Theme.glyph.launcherCalc, "interrupted mode roll follows the latest icon");
            keys.wait(Theme.rollMs * 1.45 + 30);
            check(!searchIcon.rolling && arrivingIcon.y === 0 && arrivingIcon.scale === 1 && arrivingIcon.opacity === 1 && !arrivingIcon.layer.enabled && !departingIcon.visible, "roll settles sharp at its original position");
            input.adopt("/"); keys.wait(190);
            keys.wait(Theme.rollMs * 1.45 + 30);
            input.adopt("2+2"); keys.wait(30);
            Launcher.calcAnswer = {expr: "2+2", text: "4"}; keys.wait(30);
            check(searchIcon.text === Theme.glyph.launcherCalc, "calculator icon stays stable when the answer arrives");
            input.adopt(".cats"); keys.wait(30);
            Launcher.index = 1; keys.wait(30);
            check(searchIcon.text === Theme.glyph.launcherWeb, "result selection keeps the query-mode icon");
            input.adopt(""); keys.wait(250);
            input.adopt("W"); keys.wait(250);
            const queryLine = menu.contentItem;
            const iconPosition = searchIcon.mapToItem(queryLine, 0, 0);
            const iconLeft = Math.round(iconPosition.x);
            const iconTop = Math.round(iconPosition.y);
            const textLeft = Math.round(input.mapToItem(queryLine, 0, 0).x + input.leftPadding);
            const iconArea = keys.grabImage(queryLine);
            const queryRow = input.parent;
            const queryTop = box.y;
            const shortHeight = queryRow.height;
            const longText = "W".repeat(160);
            input.adopt(longText); keys.wait(55);
            check(queryRow.height > shortHeight && queryRow.height < queryRow.targetHeight, "wrapped query grows through intermediate heights");
            keys.wait(250);
            check(input.contentWidth <= input.width && input.height > menu.inputHeight * 2, "unbroken long query wraps onto multiple lines");
            check(queryRow.height === queryRow.targetHeight && box.height === box.restHeight, "field and glass settle around every wrapped line: " + queryRow.height + "/" + queryRow.targetHeight + " box=" + box.height + "/" + box.restHeight);
            check(box.y === queryTop && searchIcon.height === menu.inputHeight && searchIcon.mapToItem(queryLine, 0, 0).y === iconPosition.y, "growth keeps the top edge and icon fixed");
            check(divider.y >= queryRow.y + queryRow.height && input.cursorRectangle.y + input.cursorRectangle.height <= input.height, "results sit below the field and the last-line caret remains visible");
            const longQuery = keys.grabImage(queryLine);
            for (let y = iconTop; y < iconTop + menu.inputHeight; y++) {
                for (let x = iconLeft; x < textLeft; x++)
                    check(longQuery.pixel(x, y) === iconArea.pixel(x, y), "wrapped query stays out of the left icon area");
            }
            const queryCapture = Quickshell.env("LAUNCHER_QUERY_CAPTURE");
            if (queryCapture) longQuery.save(queryCapture + "/wrapped.png");
            menu.requestActivate(); input.forceActiveFocus(); keys.wait(20);
            keys.keyClick(Qt.Key_A, Qt.ControlModifier);
            check(input.selectedText === longText, "Ctrl+A selects across wrapped lines");
            keys.keyClick(Qt.Key_C, Qt.ControlModifier);
            input.adopt("");
            keys.keyClick(Qt.Key_V, Qt.ControlModifier);
            check(input.text === longText, "Ctrl+C copies the full wrapped query");
            keys.keyClick(Qt.Key_A, Qt.ControlModifier);
            keys.keyClick(Qt.Key_X, Qt.ControlModifier);
            check(input.text === "" && Launcher.query === "", "Ctrl+X cuts the full wrapped query");
            keys.keyClick(Qt.Key_V, Qt.ControlModifier);
            check(input.text === longText && Launcher.query === longText, "Ctrl+V restores the full wrapped query");
            keys.keyClick(Qt.Key_Z, Qt.ControlModifier);
            check(input.text === "", "undo reverts the paste");
            keys.keyClick(Qt.Key_Z, Qt.ControlModifier | Qt.ShiftModifier);
            check(input.text === longText, "redo restores the paste");
            keys.wait(250);
            input.cursorPosition = input.text.length;
            keys.keyClick(Qt.Key_Up, Qt.ShiftModifier);
            check(input.selectedText.length > 1, "Shift+Up selects into the preceding wrapped line");
            input.deselect();
            input.cursorPosition = 0;
            keys.keyClick(Qt.Key_End, Qt.ShiftModifier);
            check(input.selectedText.length > 1 && input.selectedText.length < input.text.length, "Shift+End selects to the visual line end");
            input.deselect();
            const start = input.positionToRectangle(2);
            const end = input.positionToRectangle(input.text.length - 2);
            keys.mousePress(input, start.x + 1, start.y + start.height / 2);
            keys.mouseMove(input, end.x, end.y + end.height / 2, 40);
            keys.mouseRelease(input, end.x, end.y + end.height / 2);
            check(input.selectedText.length > 80, "mouse drag selects across wrapped lines");
            input.deselect();
            input.cursorPosition = input.text.length;
            keys.keyClick(Qt.Key_A);
            check(input.text === longText + "a" && Launcher.query === input.text, "typing continues the wrapped query and updates search");
            const wrappedHeight = queryRow.height;
            input.adopt("short"); keys.wait(55);
            check(queryRow.height < wrappedHeight && queryRow.height > menu.inputHeight, "shortening animates the field closed");
            input.adopt(",call bank"); keys.wait(20);
            keys.keyClick(Qt.Key_Return, Qt.ShiftModifier);
            keys.keyClick(Qt.Key_B);
            check(input.text === ",call bank\nb" && Launcher.query === input.text, "Shift+Return starts a task's notes on the line below");
            input.adopt("short"); keys.wait(20);
            keys.wait(250);
            check(input.height === menu.inputHeight && queryRow.height === menu.inputHeight, "short query returns to one line");
            input.adopt("words with spaces ".repeat(12)); keys.wait(250);
            check(input.contentHeight > menu.inputHeight && input.contentWidth <= input.width, "ordinary words wrap within the field");
            input.adopt("short"); keys.wait(35);
            input.adopt(longText); keys.wait(250);
            check(queryRow.height === queryRow.targetHeight && box.height === box.restHeight, "interrupted resize settles at the latest query height");
            input.adopt(""); keys.wait(250);
            Launcher.hide();
            list.model = [{kind: "info", title: "Hidden result below the compact box"}];
            keys.wait(60);
            const compactExit = keys.grabImage(menu.contentItem);
            const stripY = Math.round(box.y + box.height + 10);
            let brightStrip = 0;
            for (let x = Math.round(box.x + 20); x < box.x + box.width - 20; x++) {
                const pixel = compactExit.pixel(x, stripY);
                if (Math.min(pixel.r, pixel.g, pixel.b) > 0.24)
                    brightStrip++;
            }
            check(brightStrip < box.width / 2, "compact exit does not expose the hidden result highlight below the glass");
            Launcher.show(); keys.wait(400);
            menu.requestActivate(); input.forceActiveFocus();
            if (Quickshell.env("LAUNCHER_TEST_GPU")) {
                console.log("PASS: launcher menu wrapping, selection, clipboard and fixed icon");
                Qt.quit();
                return;
            }
            const pinned = box.y;
            input.forceActiveFocus();
            keys.keyClick(Qt.Key_Up);
            check(Launcher.index === 0 && !menu.expanded, "Up does not navigate hidden results");
            keys.keyClick(Qt.Key_Return); keys.wait(240);
            check(menu.frecencyOpen && Launcher.shown && box.height > 54, "empty Enter discloses without launching");
            check(box.y === pinned && list.enabled, "expansion pins the query and enables results");
            check(divider.opacity === 1 && hint.visible, "empty expanded list shows mode hints and divider");
            keys.keyClick(Qt.Key_Escape); keys.wait(250);
            keys.keyClick(Qt.Key_Down); keys.wait(240);
            check(menu.frecencyOpen && Launcher.index === 0, "first Down discloses without skipping the first result");
            keys.keyClick(Qt.Key_Down);
            check(Launcher.index === 1, "next Down navigates");
            keys.keyClick(Qt.Key_Escape); keys.wait(250);
            check(!menu.expanded && box.height === 54 && hint.visible, "Escape folds to the search field and keeps hints");
            input.adopt("zzlauncher"); keys.wait(240);
            const companion = Launcher.results.findIndex(r => r.id === "launcher-continuity");
            Launcher.index = companion;
            input.adopt("continuity"); keys.wait(240);
            check(Launcher.index === 0 && list.currentIndex === 0, "view selects the first match after typing");
            input.adopt("zzlauncher"); keys.wait(240);
            check(Launcher.index === 0 && list.currentIndex === 0, "view resets selection when search broadens");
            input.adopt("/"); keys.wait(240);
            check(Launcher.pathMode && box.width > 680 && !hint.visible && !placeholder.visible, "file mode keeps preview structure without hints");
            input.adopt("#"); keys.wait(240);
            check(Launcher.musicMode && box.width > 680, "music preview structure preserved");
            LauncherMusic.rows = [{kind: "music-track", title: "Track", subtitle: ""}];
            keys.wait(30);
            check(actionBar.visible && actionBar.y >= input.height && Launcher.rowActions.map(action => action.label).join(",") === "Queue,Play", "music actions appear below the input");
            const musicCaret = input.cursorPosition;
            keys.keyClick(Qt.Key_Tab);
            check(Launcher.chosenAction === "play" && input.activeFocus && input.cursorPosition === musicCaret, "Tab selects play without moving focus or the caret");
            keys.keyClick(Qt.Key_Return);
            check(LauncherMusic.activated === "play", "Enter runs the selected play action");
            keys.keyClick(Qt.Key_Tab);
            check(Launcher.chosenAction === "activate", "Tab wraps to queue");
            keys.keyClick(Qt.Key_Return);
            check(LauncherMusic.activated === "queue", "Enter queues after changing the action");
            keys.keyClick(Qt.Key_Backtab, Qt.ShiftModifier);
            check(Launcher.chosenAction === "play", "Shift+Tab cycles backward to play");
            keys.keyClick(Qt.Key_Home);
            check(Launcher.chosenAction === "play" && input.cursorPosition === 0, "Home moves the caret, not the action");
            keys.keyClick(Qt.Key_End);
            check(input.cursorPosition === input.text.length, "End moves the caret back");
            keys.keyClick(Qt.Key_Return, Qt.ControlModifier);
            check(LauncherMusic.activated === "play", "Ctrl+Enter still plays");
            const playButton = actionButtons.children.find(child => child.label === "Play");
            keys.keyClick(Qt.Key_Tab);
            keys.mouseClick(playButton, playButton.width / 2, playButton.height / 2);
            check(LauncherMusic.activated === "play" && input.activeFocus, "clicking play runs the action and keeps typing focused");
            LauncherMusic.rows = [
                {kind: "music-queue", title: "Current track", subtitle: "", glyph: Theme.glyph.paused},
                {kind: "music-queue", title: "Other track", subtitle: "", glyph: ""}
            ];
            keys.wait(30);
            check(Launcher.rowActions.length === 0 && !actionBar.visible, "queue playback has no buttons under the input");
            const pauseControl = keys.findChild(list.itemAtIndex(0), "queueControl");
            check(pauseControl.visible && pauseControl.name === "Pause Current track", "the right icon exposes a pause action");
            check(!keys.findChild(list.itemAtIndex(1), "queueControl").visible, "other tracks have no playback icon click target");
            const clicksBefore = LauncherMusic.activations;
            keys.mouseClick(pauseControl, pauseControl.width / 2, pauseControl.height / 2);
            check(LauncherMusic.activations === clicksBefore + 1 && Launcher.shown, "the icon click activates playback once without also clicking the row");
            LauncherMusic.rows = [{kind: "music-queue", title: "Current track", subtitle: "", glyph: Theme.glyph.playing}];
            keys.wait(30);
            const resumeControl = keys.findChild(list.itemAtIndex(0), "queueControl");
            check(resumeControl.name === "Play Current track", "a paused row exposes the play action instead");
            keys.mouseClick(resumeControl, resumeControl.width / 2, resumeControl.height / 2);
            check(LauncherMusic.activations === clicksBefore + 2, "the play icon also activates playback once");
            keys.keyClick(Qt.Key_Return);
            check(LauncherMusic.activations === clicksBefore + 3 && input.activeFocus, "Enter still controls the selected queue track");
            input.adopt("#artist"); keys.wait(30);
            LauncherMusic.rows = [{kind: "music-artist", key: "artist:0", title: "Artist", subtitle: "", foldable: true, opened: false, opens: "Albums"}];
            keys.wait(30);
            check(Launcher.rowActions[2].label === "Show Albums", "music tree action is available as a button, named for what it shows");
            check(menu.treeShown, "a list with an artist keeps the chevron column");
            const rights = LauncherMusic.rights;
            keys.keyClick(Qt.Key_Right);
            check(LauncherMusic.rights === rights + 1, "Right at the query's end walks the music tree");
            const caret = input.cursorPosition;
            keys.keyClick(Qt.Key_Left);
            check(LauncherMusic.lefts === 1 && input.cursorPosition === caret - 1, "Left with nothing to close moves the cursor");
            keys.keyClick(Qt.Key_End);
            LauncherMusic.leftTakes = true;
            keys.keyClick(Qt.Key_Left);
            check(LauncherMusic.lefts === 2 && input.cursorPosition === caret, "Left with something to close keeps the cursor at the end");
            LauncherMusic.leftTakes = false;
            check(Launcher.actionsFor({kind: "music-artist", key: "artist:0", foldable: true, opened: true, opens: "Albums"})[2]?.label === "Hide Albums",
                "an open artist's button hides its albums");
            check(Launcher.actionsFor({kind: "music-album", key: "album:0", foldable: true, opened: false, opens: "Tracks"})[2]?.label === "Show Tracks",
                "a record's button shows its tracks");
            check(!Launcher.actionsFor({kind: "music-track", key: "artist:0/track:1", indent: 1}).some(a => a.key === "music-fold"),
                "a row inside a tree has no button for its parent");
            check(Launcher.chosenAction === "play", "typing within music preserves the chosen action");
            keys.keyClick(Qt.Key_Tab);
            keys.keyClick(Qt.Key_Return);
            check(LauncherMusic.folds === 1, "selected expand button dispatches to the music tree");
            input.adopt("@subject"); keys.wait(30);
            check(Launcher.actionIndex === 2 && Launcher.rowActions[2].label === "New Mail", "mail without a result selects the first available action");
            keys.keyClick(Qt.Key_Tab);
            check(Launcher.chosenAction === "play", "action navigation skips unavailable mail actions");
            keys.keyClick(Qt.Key_Return);
            check(Email.composed === "subject" && !Launcher.shown, "selected new mail action uses the query as its subject");
            Launcher.show(); menu.requestActivate(); input.forceActiveFocus();
            Email.threads = [{id: "button-mail", subject: "Mail", from: "sender", at: 0, unread: false, messages: []}];
            input.adopt("@"); keys.wait(30);
            keys.keyClick(Qt.Key_Tab); keys.keyClick(Qt.Key_Return);
            check(LauncherMail.open?.id === "button-mail" && Launcher.rowActions[1].label === "Back to List", "read button opens the inline reader");
            keys.keyClick(Qt.Key_Return);
            check(!LauncherMail.open, "back to list button closes the inline reader");
            Email.threads = [];
            input.adopt("/"); keys.wait(30);
            LauncherFiles.pathCache = [{path: Settings.home + "/notes.txt", dir: false, fields: Fuzzy.prepFields([["notes.txt", 1], [Settings.home + "/notes.txt", 0.5]])}];
            keys.wait(30);
            check(Launcher.rowActions.map(action => action.key).join(",") === "activate,play,copy-path,complete-path", "file shortcuts have matching buttons: " + JSON.stringify(Launcher.selected));
            keys.keyClick(Qt.Key_Backtab, Qt.ShiftModifier); keys.keyClick(Qt.Key_Return);
            check(input.text === "~/notes.txt" && input.activeFocus, "complete path button fills the query");
            input.adopt('"'); keys.wait(30);
            LauncherClipboard.clipEntries = [{id: "1", line: "1\\tfixture", text: "fixture", fields: [["fixture", 1]]}];
            keys.wait(30);
            check(Launcher.rowActions[1]?.key === "forget", "clipboard deletion has a button");
            input.adopt("#"); keys.wait(30);
            check(Launcher.chosenAction === "activate", "changing modes resets the action to the primary one");
            LauncherMusic.rows = Array.from({length: 12}, (_, i) => ({kind: "music", title: "row " + i}));
            keys.wait(240);
            const openedMode = Qt.createComponent(Qt.resolvedUrl("src/modules/LauncherMenu.qml")).createObject(null);
            keys.wait(110);
            const initialList = keys.findChild(openedMode, "list");
            const initialBox = keys.findChild(openedMode, "box");
            const highlight = initialList.highlightItem;
            const leftInset = initialList.mapToItem(initialBox, highlight.x, 0).x;
            const rightInset = Math.round(openedMode.boxWidth + openedMode.extraWidth) - leftInset - highlight.width;
            check(leftInset === openedMode.boxPad && rightInset === leftInset, "result highlight has equal frame insets");
            check(initialBox.radius - leftInset === highlight.radius, "result highlight and frame have concentric corners");
            check(initialList.itemAtIndex(0).opacity > initialList.itemAtIndex(6).opacity && initialList.itemAtIndex(6).opacity < 1, "a launcher created in a mode visibly cascades its rows");
            keys.wait(70);
            check(initialList.itemAtIndex(0).opacity === 1 && initialList.itemAtIndex(6).opacity <= 0.15, "cascade remains distinct after the first row has settled");
            const rowMotion = keys.findChild(openedMode, "rowEntrance");
            rowMotion.pause();
            const earlyRows = keys.grabImage(openedMode.contentItem);
            // Sample inside the flat part of the inset highlight, away from its corner.
            const rowPosition = initialList.mapToItem(openedMode.contentItem, openedMode.boxPad + Theme.selectionRadius + 1, 6 * menu.rowHeight);
            const left = Math.round(rowPosition.x), top = Math.round(rowPosition.y);
            const background = earlyRows.pixel(left + 220, top + 14);
            let earlyInk = 0;
            for (let y = top; y < top + menu.rowHeight; y++) {
                for (let x = left; x < left + 200; x++)
                    if (earlyRows.pixel(x, y) !== background) earlyInk++;
            }
            check(earlyInk === 0, "later row is absent from the rendered frame during the cascade");
            rowMotion.resume();
            keys.wait(330);
            const settledRows = keys.grabImage(openedMode.contentItem);
            let changedPixels = 0;
            for (let y = top; y < top + menu.rowHeight; y++) {
                for (let x = left; x < left + 200; x++)
                    if (earlyRows.pixel(x, y) !== settledRows.pixel(x, y)) changedPixels++;
            }
            check(changedPixels > 20, "rendered later row visibly arrives after earlier rows");
            const capture = Quickshell.env("LAUNCHER_REVEAL_CAPTURE");
            if (capture) {
                earlyRows.save(capture + "/early.png");
                settledRows.save(capture + "/settled.png");
            }
            openedMode.destroy();
            menu.requestActivate(); input.forceActiveFocus();
            LauncherMusic.rows = Array.from({length: 20}, (_, i) => ({kind: "music", title: "row " + i}));
            input.adopt(""); keys.wait(250);
            input.adopt("#"); keys.wait(70);
            check(list.itemAtIndex(0).opacity > list.itemAtIndex(6).opacity && list.itemAtIndex(6).opacity < 1, "opening visibly reveals earlier rows before later rows");
            keys.wait(500);
            menu.rowsReveal = 0.6; keys.wait(240);
            check(list.itemAtIndex(8).opacity < list.itemAtIndex(7).opacity, "row reveal staggers rows below the eighth instead of showing them together");
            menu.animateRows(); keys.wait(520);
            check(list.itemAtIndex(11).opacity === 1, "all visible rows finish fully opaque");
            Launcher.index = 3; keys.wait(150);
            list.contentY = 3 * menu.rowHeight; keys.wait(30);
            check(list.topFadeReach === 0, "selected row at top edge stays solid");
            Launcher.index = 14; keys.wait(150);
            check(list.bottomFadeReach === 0, "selected row at bottom edge stays solid");
            input.adopt("no-fixture-can-match-this"); keys.wait(240);
            check(Launcher.results.every(r => r.kind !== "app"), "no-match path remains valid");
            input.adopt(""); keys.wait(250);
            check(box.height === 54, "clearing typed search returns to compact");
            check(divider.opacity === 0 && hint.visible, "collapse removes divider and restores hints");
            keys.keyClick(Qt.Key_Return); keys.wait(45); keys.keyClick(Qt.Key_Escape); keys.wait(30); keys.keyClick(Qt.Key_Return); keys.wait(250);
            check(menu.expanded && box.height === box.restHeight, "interrupted expansion settles at current intent");
            Launcher.hide(); keys.wait(120); Launcher.show(); keys.wait(400);
            check(!menu.frecencyOpen && box.height === 54 && box.width === 680 && menu.contentAlpha === 1 && menu.exitBlur === 0 && !box.layer.enabled, "reopening during exit restores compact geometry and sharp rendering");
            const closingHeight = box.height;
            const closingCenter = box.y + box.height / 2;
            const closingGlass = box.color.a;
            Launcher.hide(); keys.wait(80);
            check(box.height === closingHeight && box.width > 680, "chosen exit gently expands sideways at fixed height");
            check(Math.abs(box.y + box.height / 2 - closingCenter) <= 1 && input.scale === 1, "exit keeps the baseline fixed without scaling text");
            check(menu.exitBlur > 0 && box.layer.enabled, "exit defocuses the glass");
            check(box.color.a === closingGlass && box.opacity === 1, "exit keeps the frost fill intact before the final fade");
            check(menu.contentAlpha > 0.5, "text remains readable in the first part of the exit");
            keys.wait(100);
            check(Launcher.active && menu.presenting && box.height > 0, "window survives past the old 160ms cutoff");
            keys.wait(100);
            check(!Launcher.active && !menu.presenting && menu.contentAlpha === 0 && menu.exitBlur === 1 && Math.abs(menu.widthRatio - 1.03) < .0001, "exit finishes before the window is released");

            // The ! veil.
            Launcher.show(); keys.wait(400);
            const catcher = keys.findChild(menu, "veilCatch");
            check(catcher && !menu.veiled && !catcher.Window.window.visible, "searching leaves the screen alone");
            input.adopt("!"); keys.wait(20);
            check(menu.veiled && catcher.Window.window.visible, "! mode puts the veil up");
            keys.mouseClick(catcher, 5, 5); keys.wait(20);
            check(!Launcher.shown && !catcher.Window.window.visible, "a click on the veil closes the launcher");
            keys.wait(400);
            Launcher.show(); keys.wait(400);
            input.adopt("!"); keys.wait(20);
            menu.requestActivate(); input.forceActiveFocus(); keys.wait(20);
            keys.keyClick(Qt.Key_Backspace); keys.wait(20);
            check(!menu.veiled && !catcher.Window.window.visible, "leaving ! mode lifts the veil");
            check(Launcher.shown && menu.active && input.activeFocus,
                "Backspace out of power mode keeps the launcher focused");
            keys.keyClick(Qt.Key_S); keys.wait(20);
            check(input.text === "s" && Launcher.query === "s",
                "typing continues after Backspace out of power mode");
            input.adopt("!"); keys.wait(250);
            Launcher.index = Launcher.results.findIndex(r => r.action?.key === "suspend");
            menu.accept(false);
            keys.wait(20);
            check(Power.ran.join() === "--suspend" && !Launcher.shown, "a power row runs at once and closes the launcher");
            Power.ran = [];
            keys.wait(400);
            console.log("PASS: launcher menu disclosure, modes, selection reset and interrupted motion");
        } catch (error) { console.log("FAIL: " + error); }
        Qt.quit();
    } }
}
'''


def offscreen(source):
    """Offscreen Qt has no layer shell: keep the window, drop its placement."""
    source = re.sub(r'\n    anchors \{.*?\n    \}\n', '\n', source, flags=re.DOTALL)
    keep = [line for line in source.splitlines()
            if not re.match(r'\s*(WlrLayershell\.|exclusionMode:|mask:|screen:|import Quickshell\.(Wayland|Hyprland))', line)]
    source = '\n'.join(keep).replace('PanelWindow {', 'Window {\n    width: 100; height: 100; visible: true', 1)
    return 'import QtQuick.Window\n' + source


def check_menu(target, env):
    """Exercise real launcher UI and theme with only desktop surfaces isolated."""
    modules = target / "src/modules"
    modules.mkdir()
    source = (ROOT / "src/modules/LauncherMenu.qml").read_text()
    source = re.sub(r'^    WlrLayershell.keyboardFocus:.*\n        :.*\n', '', source, flags=re.MULTILINE)
    for name in ("box", "input", "hint", "list", "divider", "modeHints", "placeholder", "searchIcon", "listEdges", "rowEntrance", "actionBar", "actionButtons", "queueControl"):
        source = source.replace(f"id: {name}\n", f'id: {name}\n                objectName: "{name}"\n')
    (modules / "LauncherMenu.qml").write_text(source)
    veil = (ROOT / "src/modules/PowerVeil.qml").read_text().replace("id: catcher\n", 'id: catcher\n        objectName: "veilCatch"\n')
    (modules / "PowerVeil.qml").write_text(offscreen(veil))
    (target / "src/core/Theme.qml").write_text((ROOT / "src/core/Theme.qml").read_text())
    settings = target / "src/core/Settings.qml"
    settings.write_text(settings.read_text().replace("property var disabled:", 'property string font: "Inter"; property string monoFont: "monospace"; property bool reduceTransparency: false; property var disabled:').replace('property string launcherHints: "off"', 'property string launcherHints: "cycle"'))
    components = target / "src/components"
    (components / "Rim.qml").write_text((ROOT / "src/components/Rim.qml").read_text())
    (components / "TextCaret.qml").write_text((ROOT / "src/components/TextCaret.qml").read_text())
    (components / "TextMenu.qml").write_text((ROOT / "src/components/TextMenu.qml").read_text())
    for name in ("PopupButton", "PopupText", "PressGlass", "ClickArea", "LauncherMotion", "LauncherRow", "SmoothScroll"):
        component_source = (ROOT / f"src/components/{name}.qml").read_text()
        if name == "LauncherRow":
            component_source = component_source.replace('id: queueControl\n', 'id: queueControl\n            objectName: "queueControl"\n')
        (components / f"{name}.qml").write_text(component_source)
    (target / "src/components/GlassPress.qml").write_text((ROOT / "src/components/GlassPress.qml").read_text())
    rolling = (ROOT / "src/components/RollingGlyph.qml").read_text()
    rolling = rolling.replace("id: now\n", 'id: now\n        objectName: "arrivingIcon"\n')
    rolling = rolling.replace("id: old\n", 'id: old\n        objectName: "departingIcon"\n')
    (components / "RollingGlyph.qml").write_text(rolling)
    (components / "RollingSpring.js").write_text((ROOT / "src/components/RollingSpring.js").read_text())
    stubs = {
        "OverlayWindow": 'import QtQuick\nimport QtQuick.Window\nWindow { required property bool shown; required property string name; required property Item inputItem; signal dismissed; readonly property bool opened: shown; width: 1100; height: 800; visible: true; color: "#333333" }',
        "BackdropProbe": 'import QtQuick\nItem { required property var screen; required property rect area; property bool active; property real luma: 0.5 }',
        "FilePreview": 'import QtQuick\nItem { property string path; property int line; function scroll(dir) {} }',
        "CoverArt": 'import QtQuick\nItem { property string dir; property string title; property string subtitle; property string glyph }',
        "Glyph": 'import QtQuick\nItem { property real inkBase; property string text; property real fontSize: 16; property int inkSize: 0; property color color; property real turn: 0; property bool turnsFromTop: false; property var shifts: ({}); property var alternates: []; property real nudge: 0; property real inkWidth: 0 }',
    }
    for name, source in stubs.items():
        (components / f"{name}.qml").write_text(source)
    (components / "ScrollEdges.qml").write_text((ROOT / "src/components/ScrollEdges.qml").read_text())
    (target / "assets/shaders").mkdir(parents=True, exist_ok=True)
    (target / "assets/shaders/edge.frag.qsb").write_bytes((ROOT / "assets/shaders/edge.frag.qsb").read_bytes())
    music = target / "src/services/LauncherMusic.qml"
    music.write_text(music.read_text().replace('property var rows:', 'property string coverDir: ""; property var rows:'))
    (target / "shell.qml").write_text(MENU_TEST)
    if os.environ.get("LAUNCHER_TEST_GPU"):
        env = dict(env, QT_QUICK_BACKEND="rhi", QSG_RHI_BACKEND="opengl", QT_OPENGL="software", LIBGL_ALWAYS_SOFTWARE="1")
    result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=env, capture_output=True, text=True, timeout=30)
    output = result.stdout + result.stderr
    print(output, end="")
    return result.returncode == 0 and "PASS: launcher menu" in output and all(message not in output for message in ("FAIL:", "Binding loop", "Unable to assign", "Failed to load"))


def main():
    """Run the real launcher with mocked services and temporary state."""
    with tempfile.TemporaryDirectory(prefix="quickshell-launcher-test-") as folder:
        target = fixture_root(folder)
        check_file_dispatch(target)
        services = target / "src/services"
        components = target / "src/components"
        services.mkdir()
        components.mkdir()
        source = (ROOT / "src/services/Launcher.qml").read_text()
        file_source = (ROOT / "src/services/LauncherFiles.qml").read_text()
        file_command = re.search(r'^        command: .*fd\.arg.*$', file_source, re.MULTILINE).group(0)
        file_source = re.sub(r"^(\s*)command:.*?(,?)$", r'\1command: ["/usr/bin/true"]\2', file_source, flags=re.MULTILINE)
        file_source = file_source.replace('QueuedProcess {\n        id: fd', 'FileQuery {\n        id: fd')
        file_source = re.sub(r'(id: fd.*?)(        command: [^\n]+)', lambda match: match.group(1) + file_command, file_source, count=1, flags=re.DOTALL)
        file_source = file_source.replace("import Quickshell.Hyprland", "import qs.src.services as TestDesktop").replace("Hyprland.", "TestDesktop.Hyprland.")
        (services / "LauncherFiles.qml").write_text(file_source)
        # The real rg, run against the fixture home through the real queue.
        text_source = (ROOT / "src/services/LauncherText.qml").read_text()
        (services / "LauncherText.qml").write_text(text_source.replace("QueuedProcess {\n        id: rg", "FileQuery {\n        id: rg"))
        clip_source = (ROOT / "src/services/LauncherClipboard.qml").read_text()
        clip_source = re.sub(r"^(\s*)command:.*?(,?)$", r'\1command: ["/usr/bin/true"]\2', clip_source, flags=re.MULTILINE)
        (services / "LauncherClipboard.qml").write_text(clip_source)
        source = re.sub(r"^(\s*)command:.*?(,?)$", r'\1command: ["/usr/bin/true"]\2', source, flags=re.MULTILINE)
        source = source.replace("import Quickshell.Hyprland", "import qs.src.services as TestDesktop")
        source = source.replace("Hyprland.", "TestDesktop.Hyprland.")
        (services / "Launcher.qml").write_text(source)
        (services / "LauncherMail.qml").write_text((ROOT / "src/services/LauncherMail.qml").read_text())
        (services / "LauncherEmoji.qml").write_text((ROOT / "src/services/LauncherEmoji.qml").read_text())
        (services / "LauncherCommands.qml").write_text((ROOT / "src/services/LauncherCommands.qml").read_text().replace("import Quickshell.Hyprland", "import qs.src.services as TestDesktop").replace("Hyprland.dispatch", "TestDesktop.Hyprland.dispatch"))
        # Hyprland's bind list, as hyprctl binds -j gives it on a Lua config.
        bind = lambda key, modmask=64, description="", **extra: dict({"key": key, "modmask": modmask, "keycode": 0, "submap": "", "mouse": False, "release": False, "non_consuming": False, "catch_all": False, "has_description": bool(description), "description": description, "dispatcher": "function: 0x1", "arg": "20"}, **extra)
        (target / "binds.json").write_text(json.dumps([
            bind("L", description="Open the launcher"),
            bind("I", description="Move focus left"),
            bind("Left", description="Move focus left"),
            bind("Q", 68),
            bind("mouse:272", 0, non_consuming=True),
            bind("mouse:272", description="Move window", mouse=True),
            bind("H", 1, description="Resize left", submap="resize"),
        ]))
        keys_source = (ROOT / "src/services/LauncherKeys.qml").read_text()
        assert 'command: ["hyprctl", "binds", "-j"]' in keys_source
        (services / "LauncherKeys.qml").write_text(keys_source.replace('command: ["hyprctl", "binds", "-j"]', "command: " + json.dumps(["cat", str(target / "binds.json")])))
        for name, body in MOCKS.items():
            imports = {"Timers": 'import "TimersParse.js" as Parse\n', "Bluetooth": 'import Quickshell.Bluetooth as BlueZ\n'}.get(name, "")
            (services / (name + ".qml")).write_text("pragma Singleton\nimport QtQuick\n" + imports + "QtObject {\n" + body + "\n}\n")
        (services / "TimersParse.js").write_text((ROOT / "src/services/TimersParse.js").read_text())
        for name in ("src/lib/Fuzzy.js", "src/lib/HyprExec.js", "src/lib/EmailText.js", "src/lib/EmailEntities.js", "src/components/Linger.qml"):
            (target / name).parent.mkdir(exist_ok=True)
            (target / name).write_text((ROOT / name).read_text())
        (target / "src/core/OpenPopup.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { function dismiss() {} }\n')
        (target / "src/core/Settings.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { property var disabled: ({}); property var hiddenApps: ["launcher-hidden"]; property bool showDesktopActions: true; property string launcherHints: "off"; property bool launcherHelpHint: true; property string home: "/tmp"; property string editor: "/usr/bin/true"; property string fileSearchIgnore: ""; function inTerminal(command) { return command; } function screenOn(name) { return true; } function moduleOn(key) { return !disabled[key]; } function expand(path) { return path.replace(/^~(?=\\/|$)/, home); } }\n')
        defaults = json.loads(re.search(r'"webShortcuts": (\[.*?\n    \])', (ROOT / "settings.default.json").read_text(), re.S).group(1))
        settings = target / "src/core/Settings.qml"
        prefixes = json.loads(re.search(r'"launcherPrefixes": (\{.*?\n    \})', (ROOT / "settings.default.json").read_text(), re.S).group(1))
        settings.write_text(settings.read_text().replace("property var disabled:", "property var webShortcuts: " + json.dumps(defaults) + "; property var launcherPrefixes: " + json.dumps(prefixes) + "; property var disabled:"))
        (target / "src/core/Paths.qml").write_text('pragma Singleton\nimport QtQuick\nimport Quickshell\nQtObject { function state(name) { return Quickshell.shellPath("state/" + name); } function script(name) { return "/tmp/unused/" + name; } }\n')
        (target / "src/core/Tools.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { property bool hasTerminal: true; property string terminal: "kitty"; function has(name) { return true; } function label(name) { return name; } }\n')
        (target / "src/core/StateFile.qml").write_text((ROOT / "src/core/StateFile.qml").read_text())
        (target / "src/core/Theme.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject { property int revealMs: 10; property var glyph: ({lock: "", alarm: "alarm", timer: "timer", tasks: "tasks", launcher: "apps", launcherCalc: "calc", clipboard: "clip", launcherWindow: "windows", folder: "files", launcherMusic: "music", launcherWeb: "web", launcherPower: "power-mode", launcherHelp: "help", launcherEmoji: "emoji", launcherCommand: "command", launcherText: "text", mailUnread: "mail", powerShutdown: "power", powerConfirm: "tick", keyboard: "keys", vol: ["sound"], wifiStrength: ["network"]}) }\n')
        (components / "QueuedProcess.qml").write_text('import QtQuick\nQtObject { property string want: ""; property string arg: ""; property int interval: 60; property var command: []; signal result(arg: string, text: string); function cancel() { want = ""; } }\n')
        (components / "FileQuery.qml").write_text((ROOT / "src/components/QueuedProcess.qml").read_text())
        (target / "shell.qml").write_text(TEST)
        runtime = target / "runtime"
        runtime.mkdir(mode=0o700)
        applications = target / "data/applications"
        applications.mkdir(parents=True, exist_ok=True)
        (applications / "launcher-regression.desktop").write_text("[Desktop Entry]\nType=Application\nName=Launcher regression app\nKeywords=zzlauncher;\nExec=/usr/bin/true\nActions=private;\n\n[Desktop Action private]\nName=Private window\nExec=/usr/bin/true\n")
        (applications / "launcher-continuity.desktop").write_text("[Desktop Entry]\nType=Application\nName=Launcher continuity companion\nKeywords=zzlauncher;\nExec=/usr/bin/true\n")
        (applications / "launcher-hidden.desktop").write_text("[Desktop Entry]\nType=Application\nName=Launcher hidden app\nExec=/usr/bin/true\n")
        env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", XDG_RUNTIME_DIR=str(runtime), XDG_STATE_HOME=str(target / "state"), XDG_DATA_HOME=str(target / "data"))
        fixture_home = target / "home"
        fixture_home.mkdir()
        (fixture_home / "notes.txt").write_text("fixture")
        deep = fixture_home / "_projects/_personal/qmk/splitkb_userspace/keyboards/splitkb/halcyon/ferris/keymaps/vial_hlc"
        deep.mkdir(parents=True, exist_ok=True)
        (deep / "autocorrect_dictionary.txt").write_text("fixture")
        (deep / "a file's $(touch should-not-exist).txt").write_text("fixture")
        repository = fixture_home / ".config/quickshell"
        plans = repository / ".plans"
        plans.mkdir(parents=True, exist_ok=True)
        subprocess.run(["git", "init", "-q", str(repository)], check=True)
        (repository / ".git/info/exclude").write_text("/.plans/\n")
        (plans / "automate-phone-test.md").write_text("fixture plan\n")
        (plans / "excluded-plan.md").write_text("excluded by search settings\n")
        (plans / "local-only-plan.md").write_text("excluded by .ignore\n")
        (repository / ".ignore").write_text("local-only-plan.md\n")
        spaced_path = target / "image with 'quotes' $(touch should-not-exist).bin"
        spaced_path.write_bytes(b"\x00\x01\xff")
        (target / "bin/fasd").write_text("#!/bin/sh\nexit 0\n")
        (target / "bin/fasd").chmod(0o700)
        (target / "ignore").write_text("excluded-plan.md\n")
        paths = target / "src/core/Paths.qml"
        paths.write_text(paths.read_text().replace('return "/tmp/unused/" + name;', f'return "{target / "ignore"}";'))
        settings = target / "src/core/Settings.qml"
        settings.write_text(settings.read_text().replace('home: "/tmp"', f'home: "{fixture_home}"'))
        settings.write_text(settings.read_text().replace('fileSearchIgnore: ""', f'fileSearchIgnore: "{target / "ignore"}"'))
        env["PATH"] = str(target / "bin") + os.pathsep + env["PATH"]
        env["LAUNCHER_TEST_PATH"] = os.environ.get("LAUNCHER_TEST_PATH", str(target / "image.bin"))
        env["LAUNCHER_TEST_SPACED_PATH"] = str(spaced_path)
        opened = target / "opened.log"
        env["LAUNCHER_TEST_OPEN_LOG"] = str(opened)
        env.pop("WAYLAND_DISPLAY", None)
        env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
        result = subprocess.run(["qs", "-p", str(target), "--no-color"], env=env, capture_output=True, text=True, timeout=15)
        output = result.stdout + result.stderr
        print(output, end="")
        passed = result.returncode == 0 and "PASS: launcher discovery" in output and "FAIL:" not in output
        if passed:
            assert opened.read_text() == env["LAUNCHER_TEST_PATH"] + "\n", "absolute binary file reaches the default opener"
        return 0 if passed and check_menu(target, env) else 1


if __name__ == "__main__":
    raise SystemExit(main())
