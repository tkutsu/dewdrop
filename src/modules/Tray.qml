import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray
import qs.src.core
import qs.src.components
import qs.src.services

// tray: icon-size 12, spacing 13. Tooltips and menus are per icon rather than
// per module, so this one does its own hover handling instead of BarItem's.
BarItem {
    id: root

    readonly property var entries: SystemTray.items.values
        // Passive is the SNI way of saying "nothing worth showing right now".
        .filter(item => item.status !== Status.Passive)
        // The bar's own Bluetooth and Network modules say what these would.
        // blueman's applet comes back whenever its manager is opened (D-Bus
        // starts it as the pairing agent), and its icon would be a second
        // Bluetooth rune in the row.
        .filter(item => !/^(blueman|nm-applet)/.test(item.id))
        // Registration order is whatever the race at login happened to produce;
        // sorting by service id keeps the bar stable across restarts.
        .sort((a, b) => a.id.localeCompare(b.id))

    // Nothing in the tray takes it off the closed bar, rather than leaving an
    // empty one holding its gap in the row; the open drawer still lists it.
    present: entries.length > 0

    // Icons the settings window keeps in the drawer ("tray:<id>" in
    // DrawerPins) fold out of the row while it is closed, one by one; with
    // every icon kept in, the tray as a whole is quiet and folds with the
    // rest. Pinning the tray brings them all out. Middle click stays the
    // icons' own.
    property bool drawerOut: false
    readonly property bool tucks: entries.some(item => DrawerPins.kept("tray:" + item.id))
    quiet: entries.every(item => DrawerPins.kept("tray:" + item.id))
    middlePins: false

    // The focus dot stands under the icon whose menu is open.
    dotUnder: OpenPopup.owner?.tray === root ? OpenPopup.owner : null

    // Where the theme's artwork is at odds with the bar, the bar draws its own
    // in its place. (nm-applet and blueman were the first two; the bar has
    // its own Network and Bluetooth modules now.) Anything unmatched keeps
    // its artwork where Themis draws it (plain, below); this is a
    // correction, not a reimplementation of somebody else's tray icon.
    //
    // A VPN app (Mullvad, Proton, a WireGuard front end) is the outlined
    // padlock, shut while the internet goes through a tunnel, whichever app
    // made it (Vpn). Mullvad hands over a bare pixmap, a solid padlock
    // filling its box, and the others their own logos.
    function isVpn(item): bool {
        return /vpn|wireguard/i.test(item.id);
    }

    // Tray artwork too busy for the bar, redrawn on the tray's pixel grid
    // (assets/icons) and drawn 1:1, by tray id. qBittorrent hands over a
    // bare pixmap, so there is no name to theme, and Sunshine hands over
    // file paths into its own package.
    readonly property var drawings: ({
        steam: "steam-tray",
        qBittorrent: "qbittorrent-tray",
        Sunshine: "sunshine-tray"
    })

    // Tray icons drawn as a glyph from the bar's own font, by tray id, in
    // the ring's place (plain). AntiMicroX's is a gamepad Themis draws only
    // under its old name; a corded mouse says what it is for.
    readonly property var glyphs: ({
        antimicrox: Theme.glyph.mouseCorded
    })

    // KTorrent, Transmission and Deluge, the other torrent clients with a
    // tray icon in wide use, take qBittorrent's magnet as a plain icon,
    // known by the name in their tray id; the theme has no artwork for
    // them. Only qBittorrent's fills: nobody asks the others how far
    // their downloads have come.
    function drawingFor(id: string): string {
        return root.drawings[id] ?? (/torrent|transmission|deluge/i.test(id) ? "qbittorrent-tray" : "");
    }

    // Everything else is Themis's artwork or the ring the taskbar stands in
    // with (AppIcon): an app that sends no icon, a pixmap or file, or a name
    // Themis lacks, which hicolor would answer with the app's own colour logo.
    function plain(icon: string): bool {
        if (icon === "")
            return true;
        if (AppIcons.themisNames === null)
            return false;
        const name = /^image:\/\/icon\/([^/?][^?]*)/.exec(icon)?.[1];
        return !name || !AppIcons.themisNames.has(name);
    }

    // An empty tray still has a place in the open drawer, so it can be moved.
    Glyph {
        visible: root.entries.length === 0
        Layout.fillHeight: true
        text: Theme.glyph.tray
        fontSize: Theme.trayGlyphSize - 1
    }

    Repeater {
        // Diffed rather than replaced: an item joining or leaving the tray
        // otherwise rebuilt every icon, its tooltip and any open menu with it.
        model: ScriptModel {
            values: root.entries
        }

        delegate: Item {
            id: entry

            required property var modelData
            required property int index
            readonly property bool inkLit: true
            readonly property bool isSteam: modelData.id === "steam"
            readonly property string drawing: root.drawingFor(modelData.id)

            // A tray menu is one of the bar's popups like any other: one up at
            // a time, closed by a click elsewhere, handed over as the pointer
            // browses the bar (OpenPopup).
            readonly property bool menuOpen: OpenPopup.owner === entry
            // Read off the open menu's owner: the module it belongs to, for
            // the dot, and the pill, for the wheel stepping along the bar's
            // popups (Pill.step), which stops at each icon as at a module.
            readonly property Item tray: root
            readonly property Item pill: root.pill
            readonly property real footX: entry.vpn ? lock.x + lock.footX
                : entry.marked ? mark.x + mark.footX : icon.x + icon.footX

            // SNI has a status for this, but Telegram — the one app here that
            // ever asks — says it by swapping its icon for the attention
            // variant instead, so both spellings are read.
            readonly property bool attention: modelData.status === Status.NeedsAttention
                || String(modelData.icon).includes("-attention")

            // Drawn as the padlock rather than the app's own artwork.
            readonly property bool vpn: root.isVpn(modelData)

            // Drawn as a glyph: the app's own from the bar's font, or the
            // ring rather than artwork the bar cannot vouch for.
            readonly property string glyph: root.glyphs[modelData.id] ?? ""
            readonly property bool marked: !vpn && !drawing && (glyph !== "" || root.plain(String(modelData.icon ?? "")))

            // A tray app says it is switched off by renaming its icon —
            // blueman-disabled, nm-no-connection, anything wired "-offline" —
            // and the bar says the same by dimming it, as it does with a
            // module that is off or has nothing loaded yet. A VPN app's
            // open lock stands for the same thing.
            readonly property bool off: /disabled|offline|no-connection|-off\b/.test(String(modelData.icon))
                || vpn && !Vpn.up

            // Where the icon is drawn against its line, bouncing for attention.
            readonly property real shift: bounce.offset

            // Each icon rides the pill's stretch at its own place, so the
            // gaps between tray icons open and close like those between modules.
            transform: Translate {
                x: root.shiftWithin(entry)
            }

            // A click lights the glass under it.
            PressGlass {
                id: press
                icon: entry
                area: pointer
                down: pointer.acting
            }

            // Kept in the drawer and the drawer shut: folded out of the row.
            readonly property bool tucked: DrawerPins.kept("tray:" + modelData.id) && !root.drawerOut && !DrawerPins.pinned(root.visibilityKey)
            property real out: tucked ? 0 : 1

            Behavior on out {
                NumberAnimation {
                    duration: Theme.foldMs
                    easing.type: Easing.InOutCubic
                }
            }

            visible: out > 0
            clip: out < 1
            opacity: (entry.off ? Theme.dimOpacity : 1) * out

            Behavior on opacity {
                enabled: !entry.tucked && entry.out === 1
                NumberAnimation {
                    duration: Theme.fadeMs
                }
            }

            // Laid out on the ink, like every Glyph on the bar, and spaced by
            // the row's own gap. The artwork's box used to set the width, with
            // a guessed 3px of margin inside it taken back out of the gap
            // either side; blueman's drawing carries 4px, so the tray stood a
            // pixel further from its left neighbour than from its right.
            Layout.fillHeight: true
            // The lock's slot is the open one's, its shackle hanging out to
            // the right, so a pixel either side is given back to the gaps.
            Layout.leftMargin: entry.vpn ? -1 : 0
            Layout.rightMargin: entry.vpn ? -1 : 0
            implicitWidth: Math.round((entry.vpn ? lock.implicitWidth : entry.marked ? mark.implicitWidth : entry.slot) * entry.out)

            // An app changes its artwork with its state too (Telegram's
            // attention variant), and one drawing's ink need not span what
            // the next one's does. Nobody lists what an app might send, so
            // the icon keeps the widest ink it has shown and stands in the
            // middle of that. Measured ink only: until then the icon reports
            // its whole box, which would be the widest for good.
            property int widest: 0
            readonly property int measured: icon.span ? icon.inkWidth : 0
            onMeasuredChanged: widest = Math.max(widest, measured)
            readonly property int slot: Math.max(widest, measured) || icon.inkWidth

            FittedIcon {
                id: icon
                x: Math.floor((entry.slot - inkWidth) / 2) - inkX
                anchors.verticalCenter: parent.verticalCenter
                visible: !entry.vpn && !entry.marked
                source: entry.vpn || entry.marked ? "" : entry.drawing
                    ? Theme.panel(entry.drawing)
                    : entry.modelData.icon
                opacity: Theme.barInk(entry, Qt.rgba(1, 1, 1, 1)).a
                Behavior on opacity {
                    NumberAnimation { duration: Theme.fadeMs; easing.type: Easing.InOutQuad }
                }
                // Everything here used to be drawn at one size, on the theme's
                // promise that a panel icon brings its own margin — with a
                // guess knocked off for apps publishing a pixmap, which hand
                // over a full-bleed logo and kept that promise least. The ink
                // is measured now, so the guess and the exception both go: an
                // icon that fills its box is drawn smaller whoever sent it.
                ink: Theme.iconInk
                // Shrinks with the module as it folds, like a Glyph does.
                transform: [
                    ModuleIconScale { icon: icon },
                    Translate { y: entry.shift }
                ]

                // qBittorrent's magnet fills as its downloads come in, the way
                // water runs through a U-tube: down the left leg from under its
                // pole, along beneath the gap, up the right leg. Eighteen steps
                // over the inside of the U on the drawing's 12-unit grid, a pixel
                // each at 1:1 (5 rows, 8 columns two deep, 5 rows): a step over
                // the outline would change nothing. Faint (30%), whole while
                // downloads come in faster than a trickle; once every torrent
                // is complete the body is solid, corners and all. The poles
                // stay out of it. Each run shows the solid magnet, measured as
                // the outline so the two coincide. Inside the icon, so it
                // presses, folds and bounces with it.
                // The grid is the drawing's own, 4 units into its 20-unit
                // viewBox, set where FittedIcon centres the artwork: the
                // measured ink takes in the corners' antialiasing, half a
                // pixel more, and put each run a row too high.
                Item {
                    id: fill
                    readonly property bool mine: entry.modelData.id === "qBittorrent"
                    readonly property int target: mine ? Math.round(18 * Math.max(0, Torrents.progress)) : 0
                    // The steps drawn, walked one at a time towards the
                    // target, so a jump pours along the U and a drop (a
                    // download done, the next one starting) drains back
                    // towards the top left. The body goes solid only once
                    // the pour has reached the end.
                    property int steps: 0
                    readonly property bool whole: mine && Torrents.complete && steps === 18
                    readonly property real unit: icon.drawn / 20
                    visible: !entry.vpn
                    opacity: whole || mine && Torrents.fast ? 1 : 0.3
                    x: Math.floor((icon.implicitWidth - icon.drawn) / 2) + Math.round(4 * unit)
                    y: Math.floor((icon.implicitHeight - icon.drawn) / 2) + Math.round(4 * unit)

                    // A run as {x, y, w, h} on the grid, empty until reached:
                    // the left leg, the bottom, then the right leg.
                    function run(index: int): var {
                        const n = fill.steps;
                        const none = {x: 0, y: 0, w: 0, h: 0};
                        if (fill.whole)
                            return index === 0 ? {x: 0, y: 4, w: 12, h: 8} : none;
                        if (index === 0)
                            return {x: 0, y: 4, w: 4, h: Math.min(n, 5)};
                        if (index === 1)
                            return {x: 2, y: 9, w: Math.max(0, Math.min(n - 5, 8)), h: 2};
                        const up = Math.max(0, Math.min(n - 13, 5));
                        return {x: 8, y: 9 - up, w: 4, h: up};
                    }

                    Timer {
                        interval: 35
                        repeat: true
                        running: fill.steps !== fill.target
                        onTriggered: fill.steps += Math.sign(fill.target - fill.steps)
                    }

                    Repeater {
                        model: 3
                        delegate: Item {
                            id: run
                            required property int index
                            readonly property var r: fill.run(index)
                            x: Math.round(r.x * fill.unit)
                            y: Math.round(r.y * fill.unit)
                            width: Math.round((r.x + r.w) * fill.unit) - x
                            height: Math.round((r.y + r.h) * fill.unit) - y
                            visible: width > 0 && height > 0
                            clip: true

                            FittedIcon {
                                x: -fill.x - run.x
                                y: -fill.y - run.y
                                source: run.visible ? Theme.panel("qbittorrent-tray-full") : ""
                                layoutSource: icon.layoutSource
                                ink: Theme.iconInk
                            }
                        }
                    }
                }
            }

            // Full height rather than centred: a Glyph centres its ink against
            // its own height, and the bar's is what every other glyph on it is
            // centred against. The two locks dissolve into each other where
            // they stand as the tunnel comes up or goes down (RollingGlyph.twins).
            RollingGlyph {
                id: lock
                height: parent.height
                visible: entry.vpn
                text: Vpn.up ? Theme.glyph.vpn : Theme.glyph.vpnOff
                kind: text
                // Both locks, so the tunnel coming up does not move the row.
                alternates: [Theme.glyph.vpn, Theme.glyph.vpnOff]
                twins: alternates
                // Centred in the open lock's wider slot, the shut one's body
                // would stand a pixel right of the open one's; drawn back,
                // only the shackle changes as they dissolve.
                shifts: ({ [Theme.glyph.vpn]: -1 })
                fontSize: Theme.trayGlyphSize - 1
                nudge: -1
                transform: Translate {
                    y: entry.shift
                }
            }

            // The app's glyph, or the taskbar's ring, at the taskbar's glyph
            // size, so the ring is one mark wherever it stands in.
            Glyph {
                id: mark
                height: parent.height
                visible: entry.marked
                text: entry.glyph || Theme.glyph.window
                fontSize: Theme.glyphSizeLarge
                transform: Translate {
                    y: entry.shift
                }
            }

            Bounce {
                id: bounce
                running: entry.attention
            }

            HoverPopup {
                anchorItem: entry
                hovered: pointer.containsMouse && !entry.menuOpen && !root.pillDragging
                pressed: pointer.pressed
                // Not the id when the app gives neither: a service name
                // ("chrome_status_icon_1") tells nobody anything.
                text: entry.modelData.tooltipTitle || entry.modelData.title
            }

            // Null for an item with no menu, which leaves every button that
            // would have opened one doing nothing.
            readonly property var toggleMenu: modelData.hasMenu ? () => OpenPopup.toggle(entry) : null

            // In the bar's selection mode the menu opens on the icon, the way
            // the pointer browses to it; Return activates one without a menu.
            readonly property bool keyOpens: modelData.hasMenu
            readonly property var keyPress: modelData.hasMenu ? null : () => modelData.activate()

            // Cover half the gap either side, like a module's own padding:
            // the gap between two tray icons is split between them rather
            // than clicking on nothing.
            ClickArea {
                id: pointer
                name: entry.modelData.title || entry.modelData.tooltipTitle || entry.modelData.id || "Tray item"
                anchors.fill: parent
                anchors.leftMargin: -Theme.gap / 2
                anchors.rightMargin: -Theme.gap / 2
                hoverEnabled: true
                cursorShape: Qt.ArrowCursor

                onContainsMouseChanged: if (entry.modelData.hasMenu)
                    OpenPopup.browse(entry, containsMouse && !root.pillDragging)

                // Steam has no activation method; its Library URL supplies
                // the left click. Other menu-only items use every button.
                actions: ({
                        [Qt.LeftButton]: entry.isSteam ? () => Qt.openUrlExternally("steam://open/games")
                            : entry.modelData.onlyMenu ? entry.toggleMenu : () => entry.modelData.activate(),
                        [Qt.RightButton]: entry.toggleMenu,
                        [Qt.MiddleButton]: entry.modelData.onlyMenu ? entry.toggleMenu : () => entry.modelData.secondaryActivate()
                    })
                eagerButtons: entry.modelData.onlyMenu
                    ? (entry.isSteam ? Qt.RightButton | Qt.MiddleButton : acceptedButtons) : Qt.RightButton

                onWheel: function (wheel) {
                    if (wheel.angleDelta.y !== 0)
                        entry.modelData.scroll(wheel.angleDelta.y, false);
                    if (wheel.angleDelta.x !== 0)
                        entry.modelData.scroll(wheel.angleDelta.x, true);
                }

                // One notch each way, as the wheel sends it.
                scrolls: true
                Accessible.onScrollUpAction: entry.modelData.scroll(120, false)
                Accessible.onScrollDownAction: entry.modelData.scroll(-120, false)
            }

            Linger {
                id: menuLifetime
                shown: entry.menuOpen && entry.modelData.hasMenu
                hold: menuLoader.item?.exitMs ?? 160
            }

            Loader {
                id: menuLoader
                active: menuLifetime.active

                sourceComponent: MenuPopup {
                    id: menu

                    anchorItem: entry
                    handle: entry.modelData.menu
                    requestedVisible: menuLifetime.shown

                    // Steam lists what it ran last, and it runs Proton and
                    // its Linux Runtime under every game, so they crowd the
                    // games out of the list.
                    hides: entry.isSteam ? e => /^(Proton|Steam Linux Runtime)\b/.test(e.text) : null

                    // A menu too wide for the room to its right comes back
                    // until it ends where the pill does. The compositor's own
                    // slide would keep the whole window on screen, shadow's
                    // room and all, and stop short of that. Read again when
                    // the rows come in and set the width.
                    readonly property int slide: {
                        const boxWidth = menu.implicitWidth - menu.shadowSide * 2;
                        const boxLeft = entry.mapToItem(null, 0, 0).x - menu.hPadding;
                        return Math.max(0, Math.ceil(boxLeft + boxWidth + Theme.barMargin - entry.QsWindow.window.width));
                    }

                    // Flush under the icon and hung from its left edge, the
                    // way a menu drops from a menu bar —
                    // rather than centred on it and a margin's worth lower.
                    // Out by the box's padding, so a row's fill rather than
                    // the box starts under the icon. Out by the shadow's room
                    // on the left and up by its room on top, so the box rather
                    // than its window is what lines up with it.
                    anchor.rect: Qt.rect(-menu.shadowSide - menu.hPadding - menu.slide, 0, entry.width, entry.height - Theme.barInset + Theme.popupGap - menu.shadowTop)
                    anchor.edges: Edges.Bottom | Edges.Left
                    anchor.gravity: Edges.Bottom | Edges.Right
                    anchor.adjustment: PopupAdjustment.None

                    onDismissed: OpenPopup.close(entry)
                }
            }
        }
    }
}
