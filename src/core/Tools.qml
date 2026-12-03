pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Which of the optional programs are installed, for the code that has to know
// before it runs one. Process.onExited never fires for a program that could not
// start, so a service waiting on it waits for ever, and a button for it does
// nothing at all. Anything run through sh or timeout reports a failed exit
// instead, and needs nothing from here.
//
// Everything counts as installed until the answer arrives, a few milliseconds
// after startup, so that nothing appears only to be taken away again. Installed
// later, a program counts from the next pacman transaction, from the moment
// Install's terminal closes, or from a restart.
Singleton {
    id: root

    // Tried in this order when the terminal setting is empty. Each takes
    // --title=<title> and -e <command>.
    readonly property var terminals: ["kitty", "foot", "alacritty", "ghostty"]

    // Where each comes from: an Arch package, or a page for what has none.
    // `needs` names the package, so the line says what Install installs.
    // packageNames in the settings renames them for other systems.
    readonly property var sources: ({
            "blueman-manager": "blueman",
            "btop": "btop",
            "checkupdates": "pacman-contrib",
            "ddcutil": "ddcutil",
            "brightnessctl": "brightnessctl",
            "fd": "fd",
            "git": "git",
            "gnome-disks": "gnome-disk-utility",
            "gnome-power-statistics": "gnome-power-manager",
            "powerprofilesctl": "power-profiles-daemon",
            "hyprsunset": "hyprsunset",
            "nm-connection-editor": "network-manager-applet",
            "notify-send": "libnotify",
            "python3": "python",
            "qalc": "libqalculate",
            "rg": "ripgrep",
            "kitty": "kitty",
            "foot": "foot",
            "alacritty": "alacritty",
            "ghostty": "ghostty",
            "themis": "https://github.com/tkutsu/themis-icons"
        })
    readonly property var labels: ({
            "themis": "Themis Icons"
        })

    // How Install gets what has no package, in the terminal like a package.
    // Each clones with git. Themis goes where icon themes live.
    readonly property var scripts: ({
            "themis": 'dir="${XDG_DATA_HOME:-$HOME/.local/share}/icons/themis"
                git clone --depth 1 https://github.com/tkutsu/themis-icons "$dir" || exit
                ! command -v gtk-update-icon-cache >/dev/null || gtk-update-icon-cache -f -t "$dir"'
        })

    // Qt reads the icon theme once, when the bar starts, so a Themis installed
    // since shows only after a restart. Set from the first look.
    property bool themisAtStart: true

    readonly property var programs: [
        "blueman-manager", "brightnessctl", "btop", "checkupdates", "ddcutil", "fd", "git", "gnome-disks", "hyprsunset",
        "nm-connection-editor", "notify-send", "pacman", "powerprofilesctl", "python3", "qalc", "rg", ...root.terminals, Settings.values.terminal ?? "",
        Settings.program(Settings.networkCommand), Settings.program(Settings.bluetoothCommand), Settings.program(Settings.disksCommand),
        Settings.program(Settings.batteryCommand), Settings.program(Settings.monitorCommand)
    ].filter((name, index, all) => name !== "" && all.indexOf(name) === index)
    property var found: null

    // The setting, or the first terminal installed. Empty when there is none.
    readonly property string terminal: (Settings.values.terminal ?? "").trim()
        || root.terminals.find(name => root.found === null || root.found.includes(name)) || ""
    readonly property bool hasTerminal: root.terminal !== "" && root.has(root.terminal)

    // Install runs this with the package names after it, in the terminal.
    readonly property string installCommand: (Settings.values.installCommand ?? "").trim()
        || (root.has("pacman") ? "sudo pacman -S --needed" : "")
    readonly property bool canInstall: root.installCommand !== "" && root.hasTerminal

    function has(name: string): bool {
        return root.found === null || root.found.includes(name);
    }

    function missing(names: var): var {
        return names.filter(name => !root.has(name));
    }

    // The command is set here, from the list as it is now, rather than bound:
    // started from programs' own change signal, a bound command could still
    // hold the list from before it.
    function refresh(): void {
        root.probedList = JSON.stringify(root.programs);
        probe.command = probe.script.concat(root.programs);
        probe.running = true;
    }

    // The list last looked for. `programs` is built afresh on every write to
    // the settings, whichever key changed, and only a different list (a new
    // terminal or Right Click app) needs looking for again.
    property string probedList: ""
    Component.onCompleted: root.refresh()
    onProgramsChanged: {
        if (JSON.stringify(root.programs) !== root.probedList)
            root.refresh();
    }

    function source(name: string): string {
        return (Settings.values.packageNames ?? {})[name] ?? root.sources[name] ?? "";
    }

    function label(name: string): string {
        if (name === "")
            return "a terminal";
        const source = root.source(name);
        return root.labels[name] ?? (source && !source.includes("/") ? source : name);
    }

    // Whether Install can get it: by its script, or as a package.
    function installable(name: string): bool {
        if (name in root.scripts)
            return root.hasTerminal && root.has("git");
        const source = root.source(name);
        return source !== "" && !source.includes("/") && root.canInstall;
    }

    // What a feature lacks, as a rich-text line: "Weather needs python.", and
    // a link that installs it, or opens the page of what Install cannot get.
    // Empty when nothing is missing. Grey links, as every UI link is.
    function needs(feature: string, names: var, linkColor: string): string {
        const link = (href, text) => ` <a href="${href}" style="color: ${linkColor}">${text}</a>`;
        if (names.includes("themis") && root.has("themis") && !root.themisAtStart)
            return root.label("themis") + " shows after the bar restarts." + link("restart", "Restart");
        const lacking = root.missing(names);
        if (lacking.length === 0)
            return "";
        const escape = text => text.replace(/&/g, "&amp;").replace(/</g, "&lt;");
        const list = lacking.map(name => escape(root.label(name)));
        const words = (feature ? feature + " needs " : "Needs ") + (list.length > 1 ? list.slice(0, -1).join(", ") + " and " + list[list.length - 1] : list[0]) + ".";
        const pages = lacking.map(root.source).filter(src => src.includes("/"));
        if (lacking.every(root.installable))
            return words + link("install", "Install");
        if (pages.length === 1 && lacking.length === 1)
            return words + link(pages[0], "Get");
        return words;
    }

    // The link in a `needs` line.
    function follow(link: string, names: var): void {
        if (link === "install")
            root.install(names);
        else if (link === "restart")
            restarter.running = true;
        else
            Qt.openUrlExternally(link);
    }

    function install(names: var): void {
        const lacking = root.missing(names).filter(root.installable);
        if (lacking.length === 0 || installer.running)
            return;
        const scripts = lacking.filter(name => name in root.scripts).map(name => root.scripts[name]);
        const packages = lacking.filter(name => !(name in root.scripts)).map(root.source);
        const lines = [...scripts, ...(packages.length > 0 ? [root.installCommand + ' "$@"'] : [])];
        installer.command = Settings.inTerminal(["sh", "-c", lines.join("\n"), "sh", ...packages], "Install (floating)", true);
        installer.running = true;
    }

    Process {
        id: probe

        // The programs (after it, from refresh), and then the icon theme,
        // found by its index file in the folders an icon theme lives in.
        readonly property var script: ["sh", "-c", 'for program; do command -v "$program" >/dev/null && echo "$program"; done
            IFS=:
            for dir in "${XDG_DATA_HOME:-$HOME/.local/share}" ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do
                [ -e "$dir/icons/themis/index.theme" ] && echo themis && break
            done
            true', "sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.split("\n").filter(line => line !== "");
                if (root.found === null)
                    root.themisAtStart = found.includes("themis");
                root.found = found;
            }
        }
    }

    // The terminal closes when the install is done, or given up on; either
    // way, look again.
    Process {
        id: installer

        onExited: root.refresh()
    }

    // Restart: Hyprland starts the bar again (start_bar in hypr/dewdrop.lua,
    // which waits for this one to go), and then this one quits. Without
    // start_bar, it stays up.
    Process {
        id: restarter

        command: ["hyprctl", "dispatch", "start_bar()"]
        onExited: code => {
            if (code === 0)
                Qt.quit();
        }
    }
}
