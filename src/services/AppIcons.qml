pragma Singleton

import Quickshell
import Quickshell.Io
import qs.src.core

Singleton {
    id: root

    // The names Themis draws itself. Asking Qt only says whether some theme
    // answers, and Themis inherits hicolor, so an app's own colour artwork
    // would pass for Themis's. Null until read, or when Themis is not
    // installed, and then nothing is judged against it.
    property var themisNames: null

    // Read once, like Qt reads the theme: where icon themes live, as Tools
    // looks for it, skipping hidden folders inside it.
    Process {
        running: true
        command: ["sh", "-c", 'IFS=:
            for dir in "${XDG_DATA_HOME:-$HOME/.local/share}" ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do
                [ -e "$dir/icons/themis/index.theme" ] || continue
                find "$dir/icons/themis/" -mindepth 1 -name ".*" -prune -o \\( -name "*.svg" -o -name "*.png" \\) -printf "%f\\n"
                break
            done']
        stdout: StdioCollector {
            onStreamFinished: if (text !== "")
                root.themisNames = new Set(text.split("\n").map(file => file.replace(/\.(svg|png)$/, "")))
        }
    }

    // Games never name themselves. Steam gives each window steam_app_<id>,
    // gamescope (how jc141 launches them) answers to its own name, and Wine
    // takes the .exe's. Asked first, so a Steam game cannot fuzzy-match its
    // way to Steam's own icon.
    function isGame(windowClass: string): bool {
        return /^(steam_app_\d+|gamescope)$|\.exe$/i.test(windowClass);
    }

    // A Steam game's own drawing goes by the name Steam gives its shortcuts'
    // icons, steam_icon_<id>; the rest share the controller.
    function gameIcon(windowClass: string): string {
        const own = windowClass.replace(/^steam_app_(\d+)$/i, "steam_icon_$1");
        return own !== windowClass && Quickshell.hasThemeIcon(own) ? own : Theme.gameIcon;
    }

    // Waydroid writes each Android app's entry with Icon= its own PNG and
    // rewrites it every session start, so the theme can only step in here:
    // an icon named after the package (com.android.vending) wins over the PNG.
    function themed(icon: string): string {
        const pkg = /\/waydroid\/data\/icons\/([^/]+)\.png$/.exec(icon)?.[1];
        return pkg && Quickshell.hasThemeIcon(pkg) ? pkg : icon;
    }

    // Prefer overrides and desktop metadata, then try the window class as a theme name.
    function resolve(windowClass: string, entry: var): string {
        const override = Theme.appIconOverride[windowClass];
        if (override)
            return override;
        if (isGame(windowClass))
            return gameIcon(windowClass);
        if (entry?.icon)
            return themed(entry.icon);
        for (const candidate of [windowClass, windowClass.toLowerCase()])
            if (candidate && Quickshell.hasThemeIcon(candidate))
                return candidate;
        return "";
    }
}
