# Setup And Reference

Start with the [installation steps in the README](../README.md#install). Run the commands below from the repository directory.

## Requirements And Hyprland Integration

- Quickshell 0.3.2 or newer, built against the Qt you have installed. I run it on Qt 6.12.
- Hyprland 0.56 or newer with a Lua config (`hyprland.lua`). The shell talks to Hyprland in Lua, so the old `hyprland.conf` format will not work.
- PipeWire with `pactl` and `pw-play`, `notify-send`, `xdg-open`, ImageMagick (`magick`), `file` and GNU coreutils.
- systemd for the power actions, and a terminal. With `terminal` empty in settings, the bar uses the first of kitty, foot, alacritty and ghostty it finds. Popups hide the buttons that need one you do not have, and say so.
- Fonts: Symbols Nerd Font for the icons, plus Inter and IosevkaTerm Nerd Font Mono by default. You can change the last two in settings.

The bar needs a few things from Hyprland: click events so popups close, layer rules and blur for the glass, popup fades, a rule that floats the terminals the bar opens, and the functions behind scrolling and dragging workspaces. They are all in `hypr/dewdrop.lua`. Load it near the top of `hyprland.lua`, so your own settings win where they overlap:

```lua
dofile(os.getenv("HOME") .. "/.config/quickshell/hypr/dewdrop.lua")
```

That file also renumbers numbered workspaces to close gaps as they empty, and names workspace 10 "0". It returns the workspace module, for keybinds you want on the same ring of workspaces as the bar. Load it only once, because it hooks Hyprland's events. To use the module from another file, store it where `require` finds it:

```lua
package.loaded.dewdrop = dofile(os.getenv("HOME") .. "/.config/quickshell/hypr/dewdrop.lua")
-- then, in keybinds.lua:
local workspaces = require("dewdrop")
```

### Escape and close keybinds

The launcher and the settings window keep the keyboard while they are open, even when a shortcut moves focus to another window or workspace, or the pointer moves with `follow_mouse = 1`. A click outside closes them and focuses the window you clicked (`focus_under_cursor` in `dewdrop.lua`). They are drawn above other overlays, such as kitty's quick access terminal.

They are layers, not windows, so while one is open `hl.get_active_window()` still returns the window behind it. Hyprland binds run before the launcher sees a key, so a bind that acts on the active window will act on that window instead:

- If you bind Escape for an app, return `{ ok = false }` from the bind while a layer named `quickshell:launcher` is mapped (check with `hl.get_layers()`). The launcher and settings then receive every Escape.
- In a close shortcut, run `qs ipc call launcher dismiss`, then `qs ipc call settings dismiss`, before closing a window. Each command closes its window if it is open and prints `true`, or prints `false` if there was nothing to close. Stop at the first `true`.

Keep the top of `gaps_out` at 8, which is `Theme.barMargin`. The bar reserves its strip counting on that gap, so another value changes the space under the bar.

### Polkit agent

Dewdrop is your polkit agent, and only one agent can run per session. Remove the line that starts your old one, wherever your config keeps its exec lines: `hyprland.lua` itself, or a file it loads such as `exec.lua`. Common agents are `polkit-kde-authentication-agent-1`, `hyprpolkitagent`, `polkit-gnome-authentication-agent-1` and `lxpolkit`. If a package such as `hyprpolkitagent` runs as a systemd user service instead, turn it off:

```sh
systemctl --user disable --now hyprpolkitagent
```

To keep your agent instead, turn off Settings > Apps > Ask for Passwords ([Keeping other apps](#keeping-other-apps)).

### Lock screen and hypridle

Dewdrop's lock screen takes over from hyprlock or any other locker. If the bar crashes while the screen is locked, it starts again and locks again. If you use hypridle, replace its `lock_cmd` (often `pidof hyprlock || hyprlock`) so idle locking and `loginctl lock-session` use Dewdrop too, and lock before sleep so a wake never opens on the desktop:

```ini
# ~/.config/hypr/hypridle.conf, under general
lock_cmd = qs ipc call lock lock
before_sleep_cmd = loginctl lock-session
```

Dewdrop turns the display off and puts the machine to sleep on its own timers, set under When Idle in the energy popup or in Settings > Lock Screen > When Idle. Set both to Never to leave them to hypridle. Remove hypridle's `listener` blocks that run `dpms off` or `systemctl suspend`, or whichever timer is shorter wins. Sleep from Dewdrop covers the screen before the machine goes down and locks as it wakes, with or without hypridle; `before_sleep_cmd` covers sleeps that start elsewhere, such as closing the lid or `systemctl suspend`. Apps that hold the screen awake through Wayland, such as browsers and mpv playing video, pause both timers; apps that only ask over D-Bus, such as Steam, do not, so use Caffeine for those.

### Keeping other apps

Each of the bar's desktop-wide jobs can be left to the app you already use, with a switch in Settings:

| Job | Switch | Other apps |
| --- | --- | --- |
| Wallpaper | Appearance > Wallpaper > Show on Desktop | hyprpaper, swww, swaybg, wpaperd, mpvpaper |
| Lock screen | Lock Screen > Locking > Require Password | hyprlock, swaylock, gtklock |
| Notifications | Notifications > Notification Centre > Show Notifications | mako, dunst, swaync, fnott |
| Password prompts | Apps > Administrator Passwords > Ask for Passwords | polkit-kde, hyprpolkitagent, polkit-gnome, lxpolkit |

When Settings finds one of these running, or in hypridle's `lock_cmd`, it names it under the switch. With the wallpaper left to another app, the lock screen still shows the picture picked in Settings, and the bar's glass shows a plain tint, since it can only see through to a wallpaper it draws itself. Only one app can take notifications or password prompts, so whichever starts first gets them. Once the other app quits, the bar takes notifications at once, and password prompts the next time you open Settings.

## Icons

Dewdrop does not require Themis. The SVGs used for its own controls are bundled in `assets/icons/`; other interface glyphs use Symbols Nerd Font. Application icons in the left bar, the launcher and notifications come from an icon theme, and missing icons fall back to a generic glyph.

The bar asks for [Themis Icons](https://github.com/tkutsu/themis-icons) by name, whatever your system's icon theme is, because its monochrome icons are what the bar is drawn around. The README's install steps clone it into `~/.local/share/icons/themis`; `/usr/share/icons/themis` works too. Until it is there, the bar uses plain hicolor icons, and Settings > Appearance offers Install, which clones it in your terminal (it needs `git`). Qt reads the icon theme when the bar starts, so the row then offers Restart. To use another theme in the bar, change `//@ pragma IconTheme themis` at the top of `shell.qml` to that theme's name.

## Optional features

Each of these turns on when its tools are installed. Without them the rest of the shell keeps working. Where a program is missing, the popup that would use it says which package it needs, and Settings says the same under the module. The launcher's calculator and file search say it in their results, where Return installs it. The Install link beside it runs `sudo pacman -S --needed` with that package in your terminal, and the feature appears once the terminal closes, with no restart. Set `installCommand` to install some other way; package names are Arch's unless `packageNames` renames them (see [Other distributions](#other-distributions)).

| Feature | Needs |
| --- | --- |
| Wi-Fi | NetworkManager running when the bar starts; the Network module hides without it. `nm-connection-editor` opens the full settings from the popup and a right click (`networkCommand`) |
| Bluetooth | BlueZ (`busctl`), and `blueman-manager` for the button and right click that open the full settings (`bluetoothCommand`) |
| Brightness | On a monitor: `ddcutil`, the `i2c-dev` kernel module and access to `/dev/i2c-*` (usually the `i2c` group). On a laptop panel: `brightnessctl`. The Display module hides without them. |
| Night mode tint | `hyprsunset` running in your session. Without it, night mode only dims the screen. |
| Lock Screen | Nothing for the lock itself. To lock on idle and before sleep, `hypridle` with `lock_cmd = qs ipc call lock lock` and `before_sleep_cmd = loginctl lock-session` |
| Energy | `power-profiles-daemon` for the energy modes; without it the popup has no mode picker. On a laptop, UPower for the battery, and `gnome-power-statistics` (gnome-power-manager) for the right click that opens battery history (`batteryCommand`). Idle display-off and sleep need nothing extra. |
| Disks | UDisks2 (`udisksctl`), UPower. `gnome-disks` (gnome-disk-utility) opens Disk Utility, for formatting and the rest, by a right click (`disksCommand`) |
| Music | MPD and `mpc`, with MPD listening on the socket set in `mpdSocket`. Starting and stopping music from the launcher needs a user `mpd.service` with `mpd.socket` disabled, or the bar's reconnect wakes MPD straight back up. The popup's waveform needs Python 3 and FFmpeg. |
| Music equalizer | Python 3, FFmpeg, and a user `mpd.service`. The config at `mpdConfig` must have one FFmpeg EQ filter attached to an output and a `state_file` to preserve the queue. Apply saves a `.quickshell-eq.bak` backup and briefly restarts MPD. |
| Launcher file search | `fd`, and `fasd` for recent files |
| Launcher text search | `rg` (ripgrep) |
| File previews | `file`; `pdftoppm` (poppler) for PDFs, `ffmpeg` for videos, LibreOffice (`soffice`) for office documents. ImageMagick handles additional image formats, and `jq` indents JSON and JSON Lines. Any text file previews as text except private keys. Missing renderers leave a generic icon. |
| Calculator | `qalc` |
| Clipboard history | `cliphist`, `wl-clipboard`, and `wl-paste --watch cliphist store` running in your session |
| Package updates | On Arch, `checkupdates` (pacman-contrib), and `yay` to include the AUR. Elsewhere, a command of your own in `updateCheckCommand`. The module hides without either. |
| GPU stats | NVIDIA only: `nvidia-smi` |
| Full system monitor | `btop` in your terminal, opened from the system popup and by a right click (`monitorCommand`) |
| Weather | Python 3, no account needed. The module hides without it. |
| Google Tasks, Calendar, Gmail | Your own Google Cloud OAuth client and one sign-in. Install `curl` for background recovery when a read stalls. See [Google setup](#google-setup). |
| YouTube in Feeds | The same OAuth client and a second sign-in for the account that holds your subscriptions. See [Google setup](#google-setup). The RSS feeds need nothing. |
| Phone alarms | Android Automate and Python 3. Direct home Wi-Fi delivery; follow the [Automate setup tutorial](automate-setup.md). See [phone-alarms.md](phone-alarms.md) for configuration and protocol details. |

## Google setup

Tasks, Calendar, Gmail and the YouTube half of Feeds talk to Google with your own OAuth client, so there is no shared app to trust. Set it up once in the [Google Cloud console](https://console.cloud.google.com/) before running `scripts/gtasks-auth`.

1. Create a project, or pick one you already have.
2. Under APIs & Services, enable the APIs for what you use: Google Tasks API, Google Calendar API and Gmail API for the main sign-in, and YouTube Data API v3 for Feeds. Signing in does not enable them. A popup that says an API is not enabled means this step was missed; the error names the project.
3. Under Google Auth Platform, fill in the Branding page: app name, user support email and developer contact email. The app domain links can stay empty.
4. Under Audience, choose External and publish the app to In production. While it is in Testing, Google expires its refresh tokens after 7 days and the bar asks you to reconnect every week. Do not submit it for verification; you are its only user.
5. Under Clients, create an OAuth client of type Desktop app. Keep the client ID and client secret; the script asks for them the first time.

Then sign in:

```sh
scripts/gtasks-auth            # Tasks, Calendar and Gmail
scripts/gtasks-auth --youtube  # Feeds, only if you want your YouTube subscriptions
```

Each run opens your browser on Google's account chooser. For the first, pick the account with your mail. For the second, pick the account or YouTube channel that holds your subscriptions. A brand account works here, but not for the first sign-in, because it has no Gmail. Google then warns that it has not verified the app: choose Advanced, then Go to your app. The script waits up to 15 minutes for the browser and saves the tokens to `~/.local/share/quickshell/gtasks.json` and `youtube.json`, readable only by you. The second run reuses the client from the first.

`scripts/gtasks-auth --check` and `scripts/gtasks-auth --youtube --check` test the saved sign-ins and list what they can reach. After the first sign-in, the Reconnect and Connect YouTube buttons in the popups run the script for you.

## Commands you can set

Settings > Updates holds the update and install commands, Settings > Apps > Before Logging Out the session save, and Settings > Bar > Displays the brightness bus. Each popup's gear opens its own section. `settings.default.json` documents them too.

| Setting | What it does | When empty |
| --- | --- | --- |
| Check (`updateCheckCommand`) | Prints the pending updates, one per line, for the updates module | `checkupdates` and `yay -Qua` |
| Upgrade (`updateCommand`) | Runs from the Upgrade button in the updates popup | The first of `yay`, `paru`, `sudo pacman -Syu`, `sudo dnf upgrade`, `sudo apt update && sudo apt upgrade` and `sudo zypper update` that is installed |
| Clean Up (`cleanupCommand`) | Runs from the Clean Up button beside it | The button is hidden |
| Open in Terminal (`commandsInTerminal`) | On by default: Upgrade and Clean Up run in your terminal. Turn it off when those two commands open their own, like a dropdown | |
| Run Command (`sessionSaveCommand`) | Runs before logging out, to save your windows | Nothing is saved |
| Install Command (`installCommand`) | Runs from an Install link, in the terminal, with the package names after it | `sudo pacman -S --needed` where pacman is installed, or else no Install links |
| `packageNames` | Renames the package a program comes from, for a system that names it differently from Arch. Only in `settings.json` | Arch's names |
| Brightness Bus (`displayBus`) | The DDC/CI bus from `ddcutil detect`, which is quicker than searching for the monitor | The first monitor |

Settings > Apps > Opened by Right Click sets what a right click on Network, Bluetooth, Disks, System Monitor and, on a laptop, Battery opens: `networkCommand` (`nm-connection-editor`), `bluetoothCommand` (`blueman-manager`), `disksCommand` (`gnome-disks`), `monitorCommand` (`btop`, run in the terminal) and `batteryCommand` (`gnome-power-statistics`). An empty one hides the button in that popup, and a right click opens the popup instead.

Power and brightness run the bundled `scripts/power.sh` and `scripts/display.sh`. A keybind can call `scripts/display.sh` too, with `up`, `down` or `toggle`.

Settings > Launcher > File Search accepts an optional fd ignore file, which can also be shared with a terminal file picker. Text search reads the same file through ripgrep.

Gmail, Google Calendar and Google Tasks open their installed Chromium PWAs when available, or their websites otherwise. Open With under Mail and Tasks in Settings > Mail, Tasks & Feeds, and Calendar App in Settings > Clock & Weather > Date on the Bar, let you choose another installed app or always use the website. Mail also has its attachments folder. Settings > Appearance has fonts, the glass and the wallpaper: its folder, a thumbnail of each picture in it, parallax with its framing and zoom, and a flat colour. The music directory is read directly from MPD when it connects.

## Other distributions

Only Arch is tested, but only three things assume it, and each has a setting:

- **Updates.** `checkupdates` and `yay` count them, and the module hides without `checkupdates`. Set `updateCheckCommand` to a command that prints one pending update per line, name first, and exits 0. Upgrade already uses dnf, apt or zypper when there is no pacman.
- **Install links.** They appear only where pacman is. Set `installCommand` to your own, such as `sudo dnf install`.
- **Package names.** They are Arch's. Most match elsewhere; rename the ones that do not in `packageNames`.

On Debian or Ubuntu, for example:

```jsonc
"updateCheckCommand": "apt list --upgradable 2>/dev/null | awk -F'[/ ]' 'NR > 1 { print $1, $3 }'",
"installCommand": "sudo apt install",
"packageNames": { "python3": "python3", "qalc": "qalc", "nm-connection-editor": "network-manager-gnome", "notify-send": "libnotify-bin" }
```

Debian's `fd-find` installs the program as `fdfind`; file search needs it as `fd`, so link it into your `PATH`.

On Fedora:

```jsonc
"updateCheckCommand": "dnf -q check-update | awk 'NF == 3 { print $1, $2 }'",
"installCommand": "sudo dnf install",
"packageNames": { "python3": "python3", "qalc": "qalculate", "nm-connection-editor": "nm-connection-editor", "fd": "fd-find" }
```

## Testing on a fresh install

`tests/fresh-install-test` boots the official Arch cloud image in a throwaway KVM virtual machine. It installs Hyprland, Quickshell and the requirements above, and nothing else, then logs in to Hyprland with a `hyprland.lua` that loads `hypr/dewdrop.lua` and starts the bar from your checkout. A minute later it brings back a screenshot and the bar's log, and lists the log's errors. It needs `qemu-system-x86_64`, `qemu-img` and access to `/dev/kvm`. Results go to `~/.cache/dewdrop-fresh-test/runs/`.

## Launcher Reference


Apps by default, ranked by match and frecency. Shift+Enter opens an app on an empty workspace and leaves you where you are. Sums get answered, and anything else falls back to a web search.

Starts with a magnifier, Search field and `? help`; `launcherHints` adds the mode hints beside it. Press Down or Enter with an empty query to browse frecency. Typing hides the hints, reveals matches, and selects the first match. Email addresses offer a Gmail search. The query stays pinned while the list opens and its shadow deepens. Rows fade and move up in sequence, 32 ms apart, including when opening directly into a mode.

The launcher opens with a sideways spring: its width settles while text, height and corners keep their size. Closing retracts the sides.

Long queries scroll horizontally with a soft fade at the hidden edges. The search icon stays fixed, the caret stays clear, and the full query remains editable and selectable.

When the selected row can do more than one thing (open a file or show it in its folder, queue a song or play it), its actions sit as buttons under the query. Enter runs the chosen one, and Tab and Shift+Tab choose another, in every mode. A few have a key of their own as well: Ctrl+Enter for the second action (Play, Show in Folder, New Mail), Ctrl+Delete to delete a clipboard entry, Shift+Enter to open an app on an empty workspace. `?` lists them.

In music mode an artist or a record opens in place, with a chevron at the end of its row. With the cursor at the end of the query, → opens the selected one and, once it is open, steps into it; ← steps back out to the row above and, on an open row, closes it. Clicking the chevron, or the Show Tracks button, does the same. Page Up and Page Down jump to the next row at the same level.

| Prefix | Mode |
| --- | --- |
| `/` | Files, with preview. Ctrl+Enter shows the file in its folder, Ctrl+C copies its path |
| `*` | Text inside files under your home folder. Enter opens the file at that line in your editor; the preview shows the lines around it |
| `_` | Open windows; `_firefox` searches them, then falls back if none match |
| `"` | Clipboard history |
| `.` | Web search (`.y lofi` for YouTube, also ChatGPT, Claude, Translate, Maps) |
| `@` | Gmail: unread, read in place, search |
| `,` | Google task, timer, alarm or calendar event (see below) |
| `#` | MPD library and playlists |
| `=` | Calculator |
| `:` | Emoji, by name or keyword (`:lol`, `:puppy`, `:thumbs`); Enter copies it |
| `>` | Run a command in a terminal (see below) |
| `?` | These modes; Enter goes to the selected one |

Settings > Launcher > Mode Symbols changes these characters. The rest of this section uses the defaults.

`?` also lists the launcher's own keys and your Hyprland keybinds under the modes, and typing searches them all. It reads `hyprctl binds -j` each time it opens, and lists a bind only if it has a description:

```lua
hl.bind("SUPER + L", hl.dsp.exec_cmd("qs ipc call launcher toggle"), { description = "Open the launcher" })
```

Binds that share a description and modifiers share a row (`Super + I / ←`). A note at the end counts the binds without one.

In `>` mode the first row is the command as typed, and Enter runs it. Under it are the closest commands from your shell's history (fish, bash or zsh), then installed programs. Enter on one runs it, and → puts it in the query to change first. It opens your terminal (Settings > Apps > Terminal) and runs the command in your login shell, as if you had typed it there, so you are left at the prompt. Its window title ends in `(floating)`, for a Hyprland window rule to match. Commands that span several lines are left out of the list.

In `@` mode, names and email addresses match fuzzily above message results. For example, `@sampl` can suggest `rsample@example.com`; selecting it fills a `from:` search. Gmail search operators still work as typed.

The first `@` starts a background scan of sender and recipient headers across the mailbox, including Spam and Trash. Suggestions fill in as the scan progresses. Its SQLite cache under `$XDG_CACHE_HOME/quickshell/gmail-addresses.sqlite` (normally `~/.cache/quickshell/`) keeps addresses and scan progress across restarts. Later scans use Gmail's change history; an expired history cursor restarts the listing without rereading headers already indexed. Discovered addresses stay available after their messages are deleted. This uses the existing Gmail permission and does not require Google Contacts access.

The more of a time a `,` line gives, the bigger the thing it makes, and the query line shows the forms while it holds only the `,`. Events last an hour and go on the primary calendar.

| Typed | Makes |
| --- | --- |
| `, call bank` | task in the default task list |
| `, work call bank` | task in the Work task list |
| `, fri call bank` | task due Friday |
| `, 25m tea` | timer |
| `, 15:00 call bank` | alarm at 15:00 |
| `, today 15:00 call bank` | event today 15:00-16:00 |
| `, fri 15:00 call bank` | event Friday 15:00-16:00 |
| `, 2026-11-03 9:30 dentist` | event on that date |

That is the guess. The buttons under the query are Add Task, Start Timer, Set Alarm, Add Event and Add Notes, with the guess chosen and the ones the line can also be read as live; Tab picks another. `, 15:00 call bank` can be an event today, `, fri call bank` an all-day event, `, today 15:00 call bank` an alarm. Add Notes, or Shift+Enter, opens a line under a task or event for its notes or description.

Right-clicking a day in the calendar opens the launcher with that day typed in.

Paths also select file mode automatically. Names starting with `_` try windows first.
HTML/XHTML files open in the default application; other text files open in the editor.
File search includes hidden and Git-ignored files, while respecting `.ignore` files and the optional ignore file in Settings > Launcher > File Search.
Settings > Launcher Results > Apps > Include App Shortcuts shows or hides all app shortcuts together. They start hidden.
