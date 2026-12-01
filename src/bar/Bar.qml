import "../lib/KeyTargets.js" as KeyTargets
import "../lib/Drops.js" as Drops
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.src.core
import qs.src.bar
import qs.src.components
import qs.src.modules
import qs.src.services as Services

PanelWindow {
    id: bar

    // The bar materializes where it rests, the way Liquid Glass comes on
    // screen: the pills fade in, their contents grow the last few percent
    // to size and the glass's refraction comes up, so the glass condenses
    // in place rather than arriving from anywhere. Nothing came or went, so
    // nothing travels or bounces; the bubble and the drops are for that.
    // Reduce Motion shows the bar at once.
    //
    // It waits for the wallpaper behind it, which this shell draws too:
    // glass that came up first showed whatever was there before, then went
    // dark until the strip under it had been read. A flat colour has no
    // strip to read; a wallpaper that never comes is waited for only so long.
    property real materialized: 0
    readonly property real materialZoom: 0.96 + 0.04 * bar.materialized
    readonly property real materialBend: Theme.glassBend * bar.materialized * bar.materialized
    contentItem.opacity: bar.materialized
    readonly property bool backdropReady: wallpaperImage.renderer?.ready === true
        && (wallpaperImage.sampled || !wallpaperImage.renderer.front.glass)
    function materialize(): void {
        if (bar.materialized === 0 && !materializing.running)
            materializing.start();
    }
    onBackdropReadyChanged: if (bar.backdropReady)
        bar.materialize()
    Timer {
        interval: Theme.materializeWaitMs
        running: true
        onTriggered: bar.materialize()
    }
    NumberAnimation {
        id: materializing
        target: bar
        property: "materialized"
        from: 0
        to: 1
        duration: Theme.reduceMotion ? 0 : Theme.materializeMs
        easing.type: Easing.OutCubic
    }

    readonly property var drops: Drops.geometry(Theme)
    required property var modelData
    screen: modelData

    // hypr/dewdrop.lua blurs layers by namespace; this needs a matching rule there
    // for the bar to get blurred. The rule ignores anything under 0.3 alpha,
    // which is what keeps the blur to the pills instead of spreading it across
    // the transparent strip they float on.
    WlrLayershell.namespace: "quickshell:bar"
    // Below windows, so one dragged up over the bar passes over it; tiled
    // windows never reach it anyway, the exclusive zone keeps them clear. The
    // popups are xdg popups of this surface and share its layer, so while one
    // is up, or the pointer is on the bar where a tooltip may open, the bar
    // comes up to Top or the popups would drop behind the windows under them.
    // A drag starts with a click, which closes the open popup first.
    WlrLayershell.layer: raise.active ? WlrLayer.Top : WlrLayer.Bottom

    // Held through a popup's fade out, which is drawn on this layer too.
    Linger {
        id: raise

        shown: OpenPopup.owner !== null || barHover.hovered || PopupPointer.hovered > 0
    }

    // Acquire focus for a click-opened popup, then let outside clicks focus their target.
    readonly property bool keyed: (OpenPopup.keyed.length > 0 && OpenPopup.owner?.QsWindow.window === bar) || OpenPopup.selected?.QsWindow.window === bar
    property bool acquiringFocus: false
    onKeyedChanged: bar.acquiringFocus = bar.keyed && !keyReceiver.activeFocus
    // Exclusive focus during mouse-down cancels Wayland's ongoing pointer grab.
    WlrLayershell.keyboardFocus: bar.keyed && bar.acquiringFocus
        && !clockPill.reorderPressed && !rightPill.reorderPressed ? WlrKeyboardFocus.Exclusive
        : bar.keyed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    PopupKeyRelay {
        id: keyReceiver
        onActiveFocusChanged: if (activeFocus && bar.acquiringFocus)
            Qt.callLater(() => bar.acquiringFocus = false)
        input: OpenPopup.keyed.length ? OpenPopup.keyed[OpenPopup.keyed.length - 1].keyInput : null
    }

    // Selection mode's keys while they are on the bar rather than in a popup
    // (see OpenPopup.select).
    function selectKey(event: var): bool {
        const item = OpenPopup.selected;
        switch (event.key) {
        case Qt.Key_Escape:
            OpenPopup.dismiss();
            return true;
        case Qt.Key_Left:
        case Qt.Key_Right:
            {
                // Round from one end to the other, the way a menu bar goes.
                const stops = bar.stops();
                const step = event.key === Qt.Key_Right ? 1 : -1;
                const at = stops.indexOf(item);
                const next = at < 0 ? stops[step > 0 ? 0 : stops.length - 1] : stops[(at + step + stops.length) % stops.length];
                if (next)
                    OpenPopup.select(next);
                return true;
            }
        case Qt.Key_Down:
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            if (item.keyOpens)
                OpenPopup.enter();
            else if (event.key !== Qt.Key_Down)
                item.keyPress();
            return true;
        }
        return false;
    }

    // The items selection mode stops at, left to right: whatever has a
    // popup to open or a press to make (OpenPopup.select), and is on the
    // bar rather than folded away.
    function stops(): var {
        const found = KeyTargets.collect(bar.contentItem, child => (child.keyOpens === true || typeof child.keyPress === "function") && child.width > 0);
        const at = new Map(found.map(s => [s, s.mapToItem(bar.contentItem, s.width / 2, 0).x]));
        return found.sort((a, b) => at.get(a) - at.get(b));
    }

    // The launcher puts popups away as it opens; the settings window wants
    // the keyboard as well, so it ends selection mode.
    readonly property bool overlayUp: Services.Preferences.active
    onOverlayUpChanged: if (overlayUp && OpenPopup.selected?.QsWindow.window === bar)
        OpenPopup.dismiss()

    anchors {
        top: true
        left: true
        right: true
    }
    // The pills with their air above and below. The air below is mostly
    // Hyprland's own window gap (general:gaps_out), the same gap that puts a
    // tiled window's left edge level with the left pill, so the bar reserves
    // only what that gap does not already give: the inset less the gap, which
    // at a 4px inset and an 8px gap stops four pixels short of the pills' foot.
    //
    // A lone or fullscreen window goes edge to edge on the other three sides
    // but keeps that top gap (the smart-gaps rules in hypr/configs/tags.lua),
    // so every window's top edge lands on the same line and the reserve never
    // changes. It used to, with the bar guessing which rule Hyprland applied,
    // and a tooltip opening as a window of its own made it guess wrong for a
    // frame and bounced the window under it.
    readonly property int stripHeight: Theme.barHeight + 2 * Theme.barInset
    readonly property int reserved: bar.stripHeight - Theme.barMargin
    exclusiveZone: bar.reserved
    // The whole strip, gaps or not: for the glass to bulge into as a drop
    // pours into its neighbour (Drops.js bulge). Clicks below the pills' foot go through to
    // whatever is under them.
    implicitHeight: bar.stripHeight
    mask: Region {
        width: bar.width
        height: Math.max(bar.reserved, Theme.barInset + Theme.barHeight)
    }
    color: "transparent"

    // The air between pills turns the same wheel as the workspace strip.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        enabled: workspaces.enabled
        onWheel: wheel => workspaces.wheel(wheel)
    }

    // Anywhere on the bar, pills or the air between them. The drawer stays
    // open while the pointer is here or down in one of the bar's popups, and
    // the glass catches its light (GlassLight).
    HoverHandler {
        id: barHover

        onPointChanged: if (hovered)
            GlassLight.track(bar, point.position)
        onHoveredChanged: {
            PopupPointer.bars += hovered ? 1 : -1;
            if (!hovered)
                GlassLight.leave(bar);
        }
        Component.onDestruction: if (hovered)
            PopupPointer.bars--
    }

    // "fixed-center": true — the centre pill is centred on the bar, not on
    // whatever space the left and right pills happen to leave behind. Three
    // separately anchored islands do that; a single RowLayout would not. Each
    // one places itself from its `side`, which is the same thing that tells it
    // whether it backs onto a screen edge and owes the margin a hit area.
    // The left pill and what the bar draws over it are one bubble, for as long
    // as the strip has something to show (Workspaces.occupied). It blows up from
    // a bead, narrower than it is tall, runs a little past its size going wide
    // and flat, and wobbles to rest. It leaves by bursting: a last swell, and
    // nothing, holding its opacity until the end of it.
    Item {
        anchors.fill: parent
        visible: workspaces.pop > 0
        opacity: Math.min(1, 3 * workspaces.pop) * (1 - workspaces.burst * workspaces.burst)
        transform: Scale {
            readonly property real swing: Theme.reduceMotion ? 0 : workspaces.pop - 1
            readonly property real swell: Theme.reduceMotion ? 0 : 0.1 * workspaces.burst
            origin.x: leftPill.x + leftPill.width / 2
            origin.y: leftPill.y + leftPill.height / 2
            xScale: 1 + (swing > 0 ? 0.12 : 0.4) * swing + swell
            yScale: 1 + (swing > 0 ? -0.06 : 0.3) * swing + swell
        }

        Pill {
            id: leftPill

            side: Pill.Side.Left
            marksPresses: false
            backdrop: wallpaperImage
            glassBend: bar.materialBend
            contentZoom: bar.materialZoom

            Workspaces {
                id: workspaces
                drawsMark: !glassMark.active
                badgeLayer: workspaceBadges
            }
        }

        // The workspace mark's glass, over the pill it moves in, which it bends.
        GlassMark {
            id: glassMark
            x: leftPill.x - swell
            y: leftPill.y - swell
            width: leftPill.width + 2 * swell
            height: leftPill.height + 2 * swell
            mark: workspaces.markItem
            slabItem: leftPill.slabItem
            inkItem: leftPill.moduleHost
            wallpaperItem: wallpaperImage
        }

        Item {
            id: workspaceBadges
            x: leftPill.x
            y: leftPill.y
            width: leftPill.width
            height: leftPill.height
        }
    }

    // Glass and badge colours follow the desktop's exact wallpaper blend.
    WallpaperStrip {
        id: wallpaperImage
        anchors.fill: parent
        screen: bar.screen
        atTop: bar.anchors.top
        visible: false
    }

    // The modules the two pills order. The date, the time, Weather and Privacy never
    // leave the centre pill (ModulePlaces.fixedCentre; Privacy is declared
    // there, recordingNote); the bell, timers and alarms are fused to its right
    // end instead, where they trade places the way the media notes do on its
    // left.
    readonly property var movableModules: [day, clock, weather, audio, email, tasks, updater, feeds,
        idle, night, sys, drives, energy, bluetooth, network, tray, language]
    // Everything with a drawer mode, in either pill.
    readonly property var drawerModules: [...bar.movableModules, recordingNote]
    readonly property var centreKeys: ModulePlaces.centre

    // Reparent live modules without rebuilding their controls or service state.
    function placeModules(): void {
        for (const item of bar.movableModules) {
            const key = item.settingsKey;
            item.settingsKey = key;
            item.visibilityKey = key;
            item.parent = Qt.binding(() => bar.centreKeys.includes(key) ? clockPill.moduleHost : rightPill.moduleHost);
            item.pinKey = key;
            item.stowed = Qt.binding(() => !item.showsClosed && !drawer.out);
            item.marksPin = Qt.binding(() => drawer.out);
            item.listedAbsent = true;
        }
    }
    Component.onCompleted: {
        bar.placeModules();
        if (bar.backdropReady)
            bar.materialize();
    }

    // Split inside the clock's straight middle: each glass supports four boxes,
    // while this group can contain the clock and four independent side pills.
    readonly property real glassSplit: Math.round(clockPill.x + clockPill.width / 2)
    // Whichever pill is against the clock's left end, whose drop pushes it out.
    readonly property Item clockNeighbour: bar.leftOrder.find(item => item.reveal > 0) ?? bar.leftOrder[bar.leftOrder.length - 1]
    readonly property real clockNeighbourReveal: bar.clockNeighbour === music ? musicPill.dropReveal : bar.clockNeighbour.reveal
    readonly property real leftLip: Theme.reduceMotion ? 0 : bar.drops.lip(bar.clockNeighbourReveal, bar.clockNeighbour.stowed) * clockPill.recoilStrength
    // Right of the clock it is timers, then alarms, then the notice: only the
    // first one out pushes on the clock's end.
    readonly property real rightLip: Theme.reduceMotion ? 0 : (bar.drops.lip(countdownPill.dropReveal, countdown.stowed) + (countdown.reveal > 0 ? 0 : bar.drops.lip(alarmPill.dropReveal, alarm.stowed) + (alarm.reveal > 0 ? 0 : bar.drops.lip(noticePill.dropReveal, notice.stowed)))) * clockPill.recoilStrength
    readonly property vector4d clockGlass: Qt.vector4d(clockPill.x - leftLip, Theme.barInset, clockPill.width + leftLip + rightLip, Theme.barHeight)

    // The centre glass, both halves, for the centre pill's mark to bend.
    Item {
        id: centreGlass
        anchors.fill: parent

        Item {
            width: bar.glassSplit
            height: bar.height
            clip: true

            Liquid {
                id: leftGlass
                width: bar.width
                height: bar.height
                backdrop: wallpaperImage
                bend: bar.materialBend
                box0: bar.clockGlass
                box1: bar.recordingDrop
                box2: bar.musicDrop
                box3: bar.nowPlayingDrop
                overflow: Qt.vector4d(0, 1, 1, 0)
                // The clock's end swells with whatever goes into it; bulge1 is
                // for a drop going into another pill, which two would only want
                // at once if both left together.
                bulge0: bar.drops.bulge(bar.clockLeft - bar.leftLip, -1, bar.clockNeighbourReveal, bar.clockNeighbour.stowed)
                bulge1: bar.leftOrder.slice(bar.leftOrder.indexOf(bar.clockNeighbour) + 1).map(bar.leftBulge).find(bulge => bulge.z > 0)
                    ?? Qt.vector4d(0, 0, 0, 0)
                reaches: Qt.vector4d(0, bar.drops.dropReach(recording.reveal, recording.stowed), bar.drops.dropReach(musicPill.dropReveal, music.stowed), bar.drops.dropReach(nowPlaying.reveal, nowPlaying.stowed))
            }
        }

        Item {
            x: bar.glassSplit
            width: bar.width - x
            height: bar.height
            clip: true

            Liquid {
                id: rightGlass
                x: -parent.x
                width: bar.width
                height: bar.height
                backdrop: wallpaperImage
                bend: bar.materialBend
                box0: bar.clockGlass
                box1: bar.countdownDrop
                box2: bar.alarmDrop
                box3: bar.noticeDrop
                overflow: Qt.vector4d(0, 1, 1, 0)
                // The end the leaving pill goes into: the clock's (pushed out by
                // its lip) when nothing is out between them.
                bulge1: countdown.stowed && countdown.reveal > 0
                    ? bar.drops.bulge(bar.clockRight + bar.rightLip, 1, countdownPill.dropReveal, true)
                    : alarm.stowed && alarm.reveal > 0
                    ? bar.drops.bulge(bar.alarmEdge + (countdown.reveal > 0 ? 0 : bar.rightLip), 1, alarmPill.dropReveal, true)
                    : bar.drops.bulge(bar.noticeEdge + (countdown.reveal > 0 || alarm.reveal > 0 ? 0 : bar.rightLip), 1, noticePill.dropReveal, notice.stowed)
                reaches: Qt.vector4d(0, bar.drops.dropReach(countdownPill.dropReveal, countdown.stowed),
                    bar.drops.dropReach(alarmPill.dropReveal, alarm.stowed), bar.drops.dropReach(noticePill.dropReveal, notice.stowed))
            }
        }
    }

    Pill {
        id: clockPill

        drawsSlab: false
        glassMarked: clockMark.active
        backdrop: wallpaperImage
        contentZoom: bar.materialZoom
        side: Pill.Side.Centre
        moduleGap: rightPill.moduleGap
        place: "centre"
        reorderPeer: rightPill
        transferableKeys: ModulePlaces.movable
        readonly property var clockItems: shown.filter(item => order.includes(item.settingsKey))
        // What the screen's centre line goes through: the middle of the
        // pinned modules, from the far content edge of the first to that of
        // the last. The fused notes either end and anything that only comes
        // out when needed grow the pill round that span without moving it.
        readonly property var pinnedItems: clockItems.filter(item => DrawerPins.pinned(item.visibilityKey))
        centreAt: {
            if (pinnedItems.length === 0)
                return width / 2;
            let left = Infinity;
            let right = -Infinity;
            for (const item of pinnedItems) {
                left = Math.min(left, item.x + item.keyBox.x);
                right = Math.max(right, item.x + item.keyBox.x + item.keyBox.width);
            }
            return (left + right) / 2;
        }
        // Clearing folds the bell without turning its width change into a recoil.
        animatePosition: !Theme.reduceMotion && (Services.Notifications.list.includes(Services.Notifications.latest)
            || (!bell.animating && !notice.animating))
        recoilStrength: 0.35
        // Mirror a leading media slot's displacement through Pill's existing centring motion.
        centreShift: !Theme.reduceMotion
            && notice.mergedIcon === bell.keyBox.children[0]
            ? -(bell.width + (bell.visible ? Math.floor(moduleGap / 2) - Theme.pillPad : 0)) : 0

        // Privacy: one of the centre pill's own modules, ordered, pinned and
        // kept in the drawer like Date & Time and Weather, and never moved to
        // the right pill. Quiet captures rest here once the recording pill
        // has merged into it; while that pill is out, it carries the icon.
        BarItem {
            id: recordingNote
            name: "Recording"
            settingsKey: "privacy"
            pinKey: "privacy"
            quiet: !Services.Privacy.active
            marksPin: drawer.out
            tooltip: Services.Privacy.summary || "No active captures"
            stowed: !recording.iconInCentre || (!showsClosed && !drawer.out)
            onStowedChanged: if (stowed)
                OpenPopup.close(recordingNote)
            // The last capture ending closes its controls, pinned or not.
            onQuietChanged: if (quiet)
                OpenPopup.close(recordingNote)
            handedOver: recording.iconHandoff.progress < 1
            implicitWidth: Math.round(_fullWidth * _fold * recording.iconHandoff.progress)
            popup: PrivacyPopup {}

            Glyph {
                id: recordingNoteIcon
                opacity: recording.iconHandoff.progress
                transform: [
                    ModuleIconScale { icon: recordingNoteIcon },
                    Translate { x: recording.iconHandoff.targetX }
                ]
                Layout.fillHeight: true
                text: Theme.glyph.micMuted
            }
        }

        // Paused or dismissed MPRIS players leave their app icon beside the music note.
        BarItem {
            id: nowPlayingNote
            leadingControl: true
            tooltip: nowPlaying.label
            // Keep the central icon through the shared handoff path.
            stowed: !Settings.showMpris || nowPlaying.player === null || !nowPlaying.iconInCentre
            // The last absorbed icon occupies the outside edge of the pair.
            onStowedChanged: if (!stowed && nowPlaying.stowed && pill)
                pill.putOutside(nowPlayingNote)
            handedOver: nowPlaying.iconHandoff.progress < 1
            implicitWidth: Math.round(_fullWidth * _fold * nowPlaying.iconHandoff.progress)

            AppIcon {
                id: nowPlayingNoteIcon
                opacity: nowPlaying.iconHandoff.progress
                transform: [
                    ModuleIconScale { icon: nowPlayingNoteIcon },
                    Translate { x: nowPlaying.iconHandoff.targetX }
                ]
                Layout.fillHeight: true
                tightWidth: true
                windowClass: nowPlaying.shownApp
            }

            actions: ({
                    [Qt.LeftButton]: () => {
                        bar.openFromClock(nowPlaying);
                        nowPlaying.expand();
                    },
                    [Qt.RightButton]: nowPlaying.player?.canQuit ? () => nowPlaying.closePlayer() : null
                })
        }

        // The note follows the same handoff as the MPRIS app icon.
        BarItem {
            id: musicNote
            leadingControl: true
            tooltip: Services.Mpd.label
            stowed: !Services.Mpd.connected || !music.iconInCentre
            onStowedChanged: if (!stowed && music.stowed && pill)
                pill.putOutside(musicNote)
            handedOver: music.iconHandoff.progress < 1
            implicitWidth: Math.round(_fullWidth * _fold * music.iconHandoff.progress)

            Glyph {
                id: musicNoteIcon
                opacity: music.iconHandoff.progress
                transform: [
                    ModuleIconScale { icon: musicNoteIcon },
                    Translate { x: music.iconHandoff.targetX }
                ]
                Layout.fillHeight: true
                text: Theme.glyph.track
            }

            actions: ({
                    [Qt.LeftButton]: () => {
                        bar.openFromClock(music);
                        music.expand();
                    },
                    [Qt.RightButton]: () => Services.Mpd.stopServer()
                })
        }

        Day {
            id: day
        }

        Clock {
            id: clock
        }

        Weather {
            id: weather
        }

        // The bell, timers and alarms are fused to the pill's right end,
        // outside its order, the way the media notes are fused to its left:
        // whichever took its side pill back in last sits on the outer edge,
        // beside where that pill comes out. The bell starts outermost.
        NotificationBell {
            id: bell
            settingsKey: ""
            trailingControl: true
            handingOff: notice.mergedIcon === keyBox.children[0] && (!notice.stowed || notice.reveal > 0)
            handoffProgress: handingOff ? notice.iconHandoff.progress : 1
            handoffX: handingOff ? notice.iconHandoff.targetX : 0
            noticeMerging: notice.stowed && notice.reveal > 0
                && noticePill.foldBox.x + noticePill.foldBox.z > -Theme.pillSpread
            // A notice that ran out lands in the bell even when nothing is left
            // to keep; the empty bell then folds away once the notice is in.
            // One that was dismissed or cleared just goes.
            readonly property bool landing: notice.stowed && !Services.Notifications.withdrawn
            stowed: handingOff ? handoffProgress === 0 || (quiet && !landing) : quiet
            // The notice going back in, while its slot here is still shut.
            readonly property bool takingBack: handingOff && notice.stowed
            onTakingBackChanged: if (takingBack)
                clockPill.putOutside(bell)
        }

        Timers {
            id: timerModule
            settingsKey: ""
            trailingControl: true
            onLandingChanged: if (landing)
                clockPill.putOutside(timerModule)
            expanded: countdown.reveal > 0 && !countdown.iconInCentre && !drawer.out
            collapsed: countdown.dismissed
            // Follow the handoff until the side pill settles, so the slot it
            // left stays shut instead of reopening to fold a second time.
            readonly property bool handingOff: countdown.mergedIcon === icon && !countdown.settled
            handoffProgress: handingOff ? countdown.iconHandoff.progress : 1
            handoffOffset: handingOff ? countdown.iconHandoff.targetX : 0
            landing: handingOff && countdown.stowed && countdown.reveal > 0
            landingGlyph: countdown.shownGlyph
            stowed: expanded || (quiet && !landing)
            onExpandRequested: countdown.expand()
        }

        // The same for alarms, with a pill of their own.
        Timers {
            id: alarmModule
            side: Services.Timers.alarmSide
            settingsKey: ""
            trailingControl: true
            onLandingChanged: if (landing)
                clockPill.putOutside(alarmModule)
            expanded: alarm.reveal > 0 && !alarm.iconInCentre && !drawer.out
            collapsed: alarm.dismissed
            readonly property bool handingOff: alarm.mergedIcon === icon && !alarm.settled
            handoffProgress: handingOff ? alarm.iconHandoff.progress : 1
            handoffOffset: handingOff ? alarm.iconHandoff.targetX : 0
            landing: handingOff && alarm.stowed && alarm.reveal > 0
            landingGlyph: alarm.shownGlyph
            stowed: expanded || (quiet && !landing)
            onExpandRequested: alarm.expand()
        }
    }

    // Everything that comes and goes sits either side of the clock, placed off
    // where the clock pill actually ended up rather than given a Side of its
    // own: the centre pill is not where the centre is — it shifts itself so
    // that its time and date land on the middle of the bar rather than the
    // pill's own middle (see Pill.centreAt) — and the only honest way to sit
    // beside something that has moved is to read where it ended up. A spread
    // between each pair of neighbours, the same air all the way along.

    // The pills that come and go beside the clock are drawn into their
    // neighbour the way a drop is — the clock is the one island that is always
    // there, and a thing that is not being shown is taken back into it rather
    // than blinked off. The glass for all of them is one surface (Liquid, under
    // the clock), and each pill's share of it is a box worked out by Drops.js `drop`
    // from the module's own `reveal`, the same eased 0..1 the drawer folds on.
    //
    // Going away, a pill first lets its contents go, then gathers itself up
    // off its far end into a bead, the way a stretched-out drop pulls round,
    // and wobbles as it rounds. Only then does it fall into the neighbour: the
    // neck fills out to the bead's height a frame or two after they touch, as
    // water does, and the neighbour takes what came in as a swelling of its
    // end that springs back (Drops.js lip, bulge). It never stays joined by a
    // waist: held there, it read as being sucked through a straw.
    //
    // Arriving is not the same run backwards: liquid joins in a hurry and
    // parts reluctantly. The pill comes out of its neighbour round, the neck
    // stretches out before it lets go, and only once it is free does it spring
    // out to its width, past it, and back.

    readonly property real clockLeft: clockPill.x
    readonly property real clockRight: clockPill.x + clockPill.width

    // Privacy, music and whatever else plays sit left of the clock, nearest
    // first. The one opened last from its note in the clock sits against it
    // and pushes the others out; one that comes out by itself (a recording
    // starting, a song playing) keeps its place. Each rests off the far end
    // of the one before it while that one is out, or else off the same edge.
    property var leftOrder: [recording, music, nowPlaying]
    function openFromClock(item: Item): void {
        bar.leftOrder = [item, ...bar.leftOrder.filter(other => other !== item)];
    }
    // A left pill's glass at rest off `edge`: not as it morphs, which would
    // drag the pills beyond it after the gathering drop.
    function restingGlass(item: Item, edge: real): vector4d {
        return item === recording ? bar.drops.drop(edge, -1, recordingPill.width, recording.reveal, recording.stowed)
            : item === music ? bar.drops.drop(edge, -1, musicPill.width, musicPill.dropReveal, music.stowed)
            : bar.drops.drop(edge, -1, nowPlayingPill.width, nowPlaying.reveal, nowPlaying.stowed);
    }
    // How much of its place a left pill keeps while it is its popover (Morph.room).
    function leftRoom(item: Item): real {
        return item === recording ? recordingMorph.room : item === music ? musicMorph.room : 1;
    }
    // Worked out in one pass, nearest first: edges reading each other's
    // properties made a binding loop whenever the order changed. A pill
    // that has turned into its popover gives its place up to the ones
    // beyond it, and takes it back when it comes out again.
    readonly property var leftEdges: {
        const edges = [];
        let edge = bar.clockLeft;
        for (const item of bar.leftOrder) {
            edges.push(edge);
            if (item.reveal > 0)
                edge -= (edge - Math.min(edge, bar.restingGlass(item, edge).x)) * bar.leftRoom(item);
        }
        return edges;
    }
    function leftBulge(item: Item): vector4d {
        return item === recording ? bar.recordingBulge : item === music ? bar.musicBulge : bar.nowPlayingBulge;
    }

    readonly property real recordingEdge: bar.leftEdges[bar.leftOrder.indexOf(recording)]
    readonly property vector4d recordingBase: bar.restingGlass(recording, bar.recordingEdge)
    readonly property vector4d recordingDrop: bar.drops.morph(bar.recordingBase, recordingMorph.value)
    readonly property vector4d recordingBulge: bar.drops.bulge(bar.recordingEdge, -1, recording.reveal, recording.stowed)
    readonly property real musicEdge: bar.leftEdges[bar.leftOrder.indexOf(music)]
    readonly property vector4d musicBase: bar.restingGlass(music, bar.musicEdge)
    readonly property vector4d musicDrop: bar.drops.morph(bar.musicBase, musicMorph.value)
    readonly property vector4d musicBulge: bar.drops.bulge(bar.musicEdge, -1, musicPill.dropReveal, music.stowed)
    readonly property real nowPlayingEdge: bar.leftEdges[bar.leftOrder.indexOf(nowPlaying)]
    readonly property vector4d nowPlayingDrop: bar.restingGlass(nowPlaying, bar.nowPlayingEdge)
    readonly property vector4d nowPlayingBulge: bar.drops.bulge(bar.nowPlayingEdge, -1, nowPlaying.reveal, nowPlaying.stowed)
    readonly property vector4d countdownDrop: bar.drops.drop(bar.clockRight, 1, countdownPill.width, countdownPill.dropReveal, countdown.stowed)

    // The music pill turns into its popover rather than opening it
    // (Popup.morphs): the pill's contents go, its glass gathers into a
    // drop at its middle and starts sinking halfway through gathering. It
    // sinks through the slab's foot, where the bar's glass ends, into the
    // popover coming out under it.
    Morph {
        id: musicMorph
        open: music.popupOpen
    }
    // Each pill right of the clock follows the glass of the one before it as
    // that arrives or leaves, falling back to its edge once it is gone.
    readonly property real alarmEdge: countdown.reveal > 0 ? Math.max(bar.clockRight, countdownDrop.x + countdownDrop.z) : bar.clockRight
    readonly property vector4d alarmDrop: bar.drops.drop(bar.alarmEdge, 1, alarmPill.width, alarmPill.dropReveal, alarm.stowed)
    readonly property real noticeEdge: alarm.reveal > 0 ? Math.max(bar.alarmEdge, alarmDrop.x + alarmDrop.z) : bar.alarmEdge
    readonly property vector4d noticeDrop: bar.drops.drop(bar.noticeEdge, 1, noticePill.width, noticePill.dropReveal, notice.stowed)

    // The player, in its place left of the clock (leftOrder). What it carries is a song title —
    // text from somewhere else, as long as whoever named the track made it —
    // and nothing else should have to move along every time a new one starts:
    // it is anchored by its right edge, so a longer title only grows it
    // outwards.
    //
    // The pills keep their layout positions while their contents and tracker
    // follow the gathering glass and fade into the circle (Drops.js contents).
    SidePill {
        id: musicPill
        control: music
        slidesContent: true
        morphValue: musicMorph.value
        closeWhenEmpty: true
        empty: !Services.Mpd.connected && !Services.Mpd.reconfiguring

        side: Pill.Side.Right
        edgeOffset: bar.width - bar.musicEdge + Theme.pillSpread
        progress: music.progress
        rate: music.rate
        trackWidth: music.handsOut ? Theme.pillTrack * 2 : Theme.pillTrack

        Behavior on trackWidth {
            enabled: music.settled
            NumberAnimation {
                duration: Theme.foldMs
                easing.type: Easing.InOutCubic
            }
        }

        Music {
            id: music
            mergedIcon: musicNote.keyBox.children[0]
            foldDuration: Theme.dropMs
            foldEasing: Easing.Linear
        }
    }

    // Whatever else is playing, in its place left of the clock (leftOrder).
    // Anchored by its right edge, as music is.
    SidePill {
        id: nowPlayingPill
        control: nowPlaying
        slidesContent: true

        side: Pill.Side.Right
        edgeOffset: bar.width - bar.nowPlayingEdge + Theme.pillSpread
        progress: nowPlaying.progress
        rate: nowPlaying.rate
        trackWidth: nowPlaying.containsMouse ? Theme.pillTrack * 2 : Theme.pillTrack

        Behavior on trackWidth {
            enabled: nowPlaying.settled
            NumberAnimation {
                duration: Theme.foldMs
                easing.type: Easing.InOutCubic
            }
        }

        NowPlaying {
            id: nowPlaying
            mergedIcon: nowPlayingNote.keyBox.children[0]
            foldDuration: Theme.dropMs
            foldEasing: Easing.Linear
        }
    }

    // The timer, immediately right of the clock. It is a clock of another kind
    // and reads as one while the two are neighbours. Anchored by its left edge,
    // so it grows away from the clock. Its label only changes width when its
    // format does — the figures are tabular — so it does not twitch once a
    // second.
    SidePill {
        id: countdownPill
        control: countdown
        slidesContent: true
        closeWhenEmpty: true
        empty: Services.Timers.timerSide.empty
        backdrop: wallpaperImage

        side: Pill.Side.Left
        edgeOffset: bar.clockRight + Theme.pillSpread
        progress: countdown.progress
        rate: countdown.rate
        trackWidth: countdown.handsOut ? Theme.pillTrack * 2 : Theme.pillTrack

        Behavior on trackWidth {
            enabled: countdown.settled
            NumberAnimation {
                duration: Theme.foldMs
                easing.type: Easing.InOutCubic
            }
        }

        Countdown {
            id: countdown
            stowed: (dismissed || !timerModule.wantsExpansion) && !exitHeld
            mergedIcon: !drawer.out ? timerModule.icon : null
            foldDuration: Theme.dropMs
            foldEasing: Easing.Linear
        }
    }

    // The next alarm, right of the timer, or of the clock when no timer is
    // out. Anchored by its left edge, as the timer is.
    SidePill {
        id: alarmPill
        control: alarm
        slidesContent: true
        closeWhenEmpty: true
        empty: Services.Timers.alarmSide.empty
        backdrop: wallpaperImage

        side: Pill.Side.Left
        edgeOffset: bar.alarmEdge + Theme.pillSpread
        progress: alarm.progress
        rate: alarm.rate
        trackWidth: alarm.handsOut ? Theme.pillTrack * 2 : Theme.pillTrack

        Behavior on trackWidth {
            enabled: alarm.settled
            NumberAnimation {
                duration: Theme.foldMs
                easing.type: Easing.InOutCubic
            }
        }

        Countdown {
            id: alarm
            side: Services.Timers.alarmSide
            stowed: (dismissed || !alarmModule.wantsExpansion) && !exitHeld
            mergedIcon: !drawer.out ? alarmModule.icon : null
            foldDuration: Theme.dropMs
            foldEasing: Easing.Linear
        }
    }

    // Recording, in its place among the pills left of the clock (leftOrder).
    Morph {
        id: recordingMorph
        open: recording.popupOpen
    }

    SidePill {
        id: recordingPill
        control: recording
        slidesContent: true
        morphValue: recordingMorph.value

        side: Pill.Side.Right
        edgeOffset: bar.width - bar.recordingEdge + Theme.pillSpread

        Recording {
            id: recording
            mergedIcon: recordingNote.keyBox.children[0]
            foldDuration: Theme.dropMs
            foldEasing: Easing.Linear
        }
    }

    // A notice grows rightwards from the alarm's or timer's glass, or the
    // clock's when neither is present. Leave a spread before the right pill.
    SidePill {
        id: noticePill
        control: notice
        slidesContent: true

        side: Pill.Side.Left
        edgeOffset: bar.noticeEdge + Theme.pillSpread

        Notice {
            id: notice
            mergeCandidate: bell.keyBox.children[0]
            foldDuration: Theme.dropMs
            foldEasing: Easing.Linear
            room: rightPill.x - Theme.pillSpread - (bar.noticeEdge + Theme.pillSpread)
        }
    }

    Pill {
        id: rightPill

        side: Pill.Side.Right
        glassMarked: rightMark.active
        backdrop: wallpaperImage
        glassBend: bar.materialBend
        contentZoom: bar.materialZoom
        place: "right"
        reorderPeer: clockPill
        transferableKeys: ModulePlaces.movable
        onModuleReceived: key => DrawerPins.setMode(key, "pinned")
        readonly property bool languageAtLauncher: shown[shown.length - 2] === language

        // Quiet modules in either pill fold away behind this handle,
        // each module in its own place in the row so that opening the drawer
        // puts the pill back exactly as it always was. The modules decide what
        // "nothing to say" is (BarItem.quiet), a middle click can overrule them
        // either way (DrawerPins), and the drawer only decides whether they
        // are showing anyway.
        readonly property var drawable: rightPill.modules

        // The glass winds up, then runs past the drawer's resting width as its spring settles.
        stretch: drawable.reduce((sum, m) => sum + (m.here ? m.overrun : 0), drawer.windup)
        foldsUnder: drawer.moving

        Drawer {
            id: drawer
            leadingControl: true
            // A tray icon kept in counts, though the tray itself is out.
            holding: bar.drawerModules.some(m => m.here && !m.showsClosed) || (tray.here && tray.tucks)
            // Or a popup is open: one of the drawer's own modules would fold
            // away from under it.
            pointerNear: barHover.hovered || PopupPointer.hovered > 0 || OpenPopup.owner !== null || OpenPopup.selected !== null
        }

        // A pixel more air on its right than the row gives: the speaker's
        // waves fan out to the edge of its box, and at the full gap the icon
        // beside it read as crowding them.
        Audio {
            id: audio
            pinKey: "audio"
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
            trimRight: -1
        }
        Email {
            id: email
            pinKey: "email"
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
        }
        Tasks {
            id: tasks
            pinKey: "tasks"
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
        }
        Updater {
            id: updater
            pinKey: "updater"
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
        }
        Feeds {
            id: feeds
            pinKey: "feeds"
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
        }
        IdleInhibit {
            id: idle
            pinKey: "idle"
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
        }
        NightMode {
            id: night
            pinKey: "night"
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
        }
        Sys {
            id: sys
            pinKey: "sys"
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
        }
        Drives {
            id: drives
            pinKey: "drives"
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
        }
        Energy {
            id: energy
            pinKey: "energy"
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
        }
        // Connectivity and the tray have always something to say, so they
        // stay out as the drawer folds away unless kept in (DrawerPins).
        Bluetooth {
            id: bluetooth
            pinKey: "bluetooth"
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
        }
        Network {
            id: network
            pinKey: "network"
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
        }
        Tray {
            id: tray
            pinKey: "tray"
            drawerOut: drawer.out
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
        }
        // Every Glyph on the bar is laid out on its ink, but the language
        // label is text and keeps its advance, which leaves about a pixel
        // of side bearing to the right of the "N". That pixel comes back
        // out, and one more beside the launcher: its ring meets the N's
        // straight stem only at its middle, and at the measured gap the pair
        // read as further apart than their neighbours. Trim the module's own
        // padding so its hitbox still meets its neighbours without overlap.
        Language {
            id: language
            pinKey: "language"
            quiet: Services.Keyboard.index <= 0
            stowed: !showsClosed && !drawer.out
            marksPin: drawer.out
            trimLeft: 2
            trimRight: rightPill.languageAtLauncher ? 3 : 2
        }
        LauncherButton {
            trimLeft: 1
        }
    }

    // The centre and right pills' marks, drawn as the workspace mark's
    // glass: they pop out of the middle of a pressed or open module and
    // bend and zoom what they wrap while they move.
    GlassMark {
        id: clockMark
        x: clockPill.x - swell
        y: clockPill.y - swell
        width: clockPill.width + 2 * swell
        height: clockPill.height + 2 * swell
        mark: clockPill.markItem
        slabItem: centreGlass
        inkItem: clockPill.moduleHost
        wallpaperItem: wallpaperImage
    }

    GlassMark {
        id: rightMark
        x: rightPill.x - swell
        y: rightPill.y - swell
        width: rightPill.width + 2 * swell
        height: rightPill.height + 2 * swell
        mark: rightPill.markItem
        slabItem: rightPill.slabItem
        inkItem: rightPill.moduleHost
        wallpaperItem: wallpaperImage
    }

    Connections {
        target: bar

        function onCentreKeysChanged(): void {
            for (const item of [OpenPopup.owner, OpenPopup.selected]) {
                let module = item;
                while (module && !bar.movableModules.includes(module))
                    module = module.parent;
                if (module && bar.centreKeys.includes(module.settingsKey) !== (module.pill === clockPill))
                    OpenPopup.dismiss();
            }
        }
    }

    // Prefer the calendar while visible, otherwise a central control.
    Connections {
        target: OpenPopup

        function onSelectRequested(screenName: string): void {
            if (bar.modelData.name !== screenName)
                return;
            const item = clock.visible ? clock : clockPill.shown.find(item => item.keyOpens || typeof item.keyPress === "function") ?? bar.stops()[0];
            if (item)
                OpenPopup.select(item);
        }
    }

    // Keep the drawer open for clicks and drags in either ordered pill;
    // a click elsewhere on the bar puts it away.
    // A click in another window is Drawer.qml's, off Hyprland's click event.
    //
    // On the bar, this is laid over everything: it looks at each press and
    // turns it down, which hands it on
    // to the module underneath as if this were not here. Not a TapHandler: a
    // handler takes the press even when its grab is only passive, and every
    // module in the open drawer stopped answering clicks.
    //
    // A popup a click opened goes the same way, on a click anywhere but its
    // own module. That click still reaches whatever it landed on, so a click
    // on another module's icon goes straight from one popup to the next.
    // Any click on the bar ends selection mode, and hands it the pointer.
    MouseArea {
        anchors.fill: parent
        z: 1
        enabled: drawer.open || OpenPopup.owner !== null || OpenPopup.selected !== null
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

        onPressed: function (mouse) {
            mouse.accepted = false;
            OpenPopup.deselect();
            if (drawer.open && !rightPill.contains(mapToItem(rightPill, mouse.x, mouse.y))
                && !clockPill.contains(mapToItem(clockPill, mouse.x, mouse.y)))
                drawer.open = false;
            const owner = OpenPopup.owner;
            if (owner && !owner.contains(mapToItem(owner, mouse.x, mouse.y)))
                OpenPopup.close(owner);
        }
    }
}
