pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Other apps doing a job the bar can do itself: drawing the wallpaper, showing
// notifications, asking for administrator passwords, locking the screen. Each
// is the app's name, or "" when none was found. Settings says so beside the
// bar's own switch for that job.
//
// The daemons are looked for among the running programs. A locker runs only
// while the screen is locked, so it is looked for in what hypridle runs to
// lock instead; Hyprland's Lua binds hide their commands from `hyprctl binds`.
//
// Looked for when asked (Settings asks as it opens), not watched: through sh,
// so a missing ps answers nothing rather than never answering.
Singleton {
    id: root

    property string wallpaper: ""
    property string notifications: ""
    property string polkit: ""
    property string lock: ""
    // Whether the first look has answered, so nothing is said before it has.
    property bool ready: false
    // Each look's answer is in, changed or not.
    signal looked

    // Program names, as they run, and the name each goes by when it differs.
    readonly property var daemons: ({
            wallpaper: ["hyprpaper", "swww-daemon", "awww-daemon", "swaybg", "wpaperd", "mpvpaper", "wbg"],
            notifications: ["mako", "dunst", "swaync", "fnott", "xfce4-notifyd", "notification-daemon", "lxqt-notificationd", "mate-notification-daemon", "deadd-notification-center"],
            polkit: ["polkit-kde-authentication-agent-1", "hyprpolkitagent", "polkit-gnome-authentication-agent-1", "polkit-mate-authentication-agent-1", "lxpolkit", "lxqt-policykit-agent", "xfce-polkit", "soteria"]
        })
    readonly property var lockers: ["hyprlock", "swaylock", "gtklock", "waylock"]
    readonly property var names: ({
            "swww-daemon": "swww",
            "awww-daemon": "awww",
            "polkit-kde-authentication-agent-1": "polkit-kde",
            "polkit-gnome-authentication-agent-1": "polkit-gnome",
            "polkit-mate-authentication-agent-1": "mate-polkit"
        })

    function refresh(): void {
        look.running = true;
    }

    function read(text: string): void {
        const [programs, hypridle] = text.split("\n--- hypridle\n");
        const running = new Set((programs ?? "").split("\n").map(line => line.trim().split(/\s+/)[0].replace(/.*\//, "")));
        const first = job => root.daemons[job].find(name => running.has(name)) ?? "";
        const named = name => root.names[name] ?? name;
        root.wallpaper = named(first("wallpaper"));
        root.notifications = named(first("notifications"));
        root.polkit = named(first("polkit"));
        // Without comments, which may name the locker a line replaced.
        const commands = (hypridle ?? "").replace(/#.*/g, "");
        root.lock = root.lockers.find(name => new RegExp(`(^|[\\s/;|&])${name}\\b`, "m").test(commands)) ?? "";
        root.ready = true;
        root.looked();
    }

    Process {
        id: look

        command: ["sh", "-c", 'ps -eo args=; echo "--- hypridle"; sed -n "s/^[[:space:]]*\\(lock_cmd\\|before_sleep_cmd\\)[[:space:]]*=//p" "${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hypridle.conf" 2>/dev/null; true']
        stdout: StdioCollector {
            onStreamFinished: root.read(this.text)
        }
    }
}
