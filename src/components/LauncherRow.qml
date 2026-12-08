import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.src.core
import qs.src.services

// Draw one launcher result, keeping row rendering apart from list navigation.
Rectangle {
    required property var menu

    id: row

    required property var modelData
    required property int index

    readonly property bool current: Launcher.index === row.index
    readonly property real enterProgress: Math.max(0, Math.min(1, (row.menu.rowsReveal * row.menu.rowRevealMs - Math.min(row.index, row.menu.visibleRows - 1) * row.menu.rowStaggerMs) / 100))

    width: ListView.view.width
    height: row.menu.rowHeight
    // The fill is the view's `highlight` above; all that marks
    // the selected row here is the colour of its text.
    color: "transparent"
    opacity: row.enterProgress * row.unfold * (row.modelData.crossed ? 0.45 : 1)
    transform: Translate { y: 6 * (1 - row.enterProgress) + 6 * (1 - row.unfold) }

    // A record just opened: its rows rise in under it one after another, the
    // way the box's rows do when it opens, and its chevron turns. The list
    // builds every row afresh when the tree changes, so there is nothing for
    // a Behavior to start from; each new row asks LauncherMusic.lastFold
    // whether it is the one that moved. Shutting is a cut, chevron aside:
    // rows that are going should not hold the selection up.
    property real unfold: 1
    property real turn: 0
    Component.onCompleted: {
        const f = LauncherMusic.lastFold;
        if (!f.key || !Launcher.musicMode || !row.modelData.key)
            return;
        if (row.modelData.key === f.key) {
            row.turn = f.open ? 90 : -90;
            turning.start();
        } else if (f.open && row.modelData.key.startsWith(f.key + "/")) {
            row.unfold = 0;
            unfoldDelay.duration = Math.max(0, Math.min(row.index - f.at - 1, row.menu.visibleRows - 1)) * row.menu.rowStaggerMs;
            unfolding.start();
        }
    }
    SequentialAnimation {
        id: unfolding
        PauseAnimation { id: unfoldDelay }
        NumberAnimation { target: row; property: "unfold"; to: 1; duration: 100; easing.type: Easing.OutCubic }
    }
    NumberAnimation {
        id: turning
        target: row
        property: "turn"
        to: 0
        // The Tasks popup's fold turn, so the two read as one mark.
        duration: Math.round(Theme.foldMs * 2 / 3)
        easing.type: Easing.InOutCubic
    }

    // The row's button (below) speaks for its title, subtitle and badge.
    Text {
        id: title
        Accessible.ignored: true

        // Rows are other people's words: a copied line, a window title, a
        // mail's subject. None of it is markup, whatever it looks like.
        textFormat: Text.PlainText
        anchors {
            // After the icon, level with the query's text above.
            left: slot.right
            leftMargin: row.menu.slotGap
            verticalCenter: parent.verticalCenter
        }
        // Never more than half the row, so a long name cannot
        // squeeze the subtitle out entirely — the subtitle is
        // the only thing separating two files both called
        // config.json. A row with no subtitle has nothing to
        // protect and gets the line, which is what a clipboard
        // entry needs.
        // Half the row is the right reserve when the subtitle
        // is a path and both halves are competing for it. A row
        // whose subtitle is a short, fixed thing — a date, a
        // word — can say so and take the rest, which is what a
        // task written as a sentence to yourself needs.
        width: Math.min(implicitWidth, row.width * (row.modelData.titleShare ?? (row.modelData.subtitle ? 0.55 : 0.88)))
        // Every title as it was written: an app's name, a file's, a
        // copied line. A timer's title counts down, so it is read live
        // here rather than carried in the row: a row that
        // changed every second would rebuild the list every
        // second. See Launcher.timerResults.
        text: row.modelData.kind === "timer" ? Timers.describe(row.modelData.entry) : row.modelData.title
        color: row.current ? Theme.menuSelectionText : Theme.menuText
        font.family: Theme.bodyFont
        font.pixelSize: Theme.labelSize
        font.weight: Theme.bodyWeight
        font.strikeout: !!row.modelData.crossed
        elide: Text.ElideRight

        Behavior on color {
            ColorAnimation {
                duration: Theme.fadeMs
            }
        }
    }

    // Where the row came from, on the same line rather than
    // under the title: app rows have nothing to put here, and a
    // second line would make every row taller for the sake of
    // the two modes that do.
    //
    // Elided from the left and pushed right, because the end of
    // a path is the part that identifies it — ".../hypr/configs"
    // says more than "/home/you/.config/...".
    Text {
        Accessible.ignored: true
        textFormat: Text.PlainText
        anchors {
            left: title.right
            leftMargin: 8
            right: parent.right
            rightMargin: row.menu.boxPad + Theme.popupInset + (row.menu.treeShown ? row.menu.chevronSpace : 0)
            verticalCenter: parent.verticalCenter
        }
        visible: text !== ""
        text: row.modelData.subtitle ?? ""
        // An armed power row's question is the one subtitle meant
        // to be read before Enter, and a device that would not
        // connect says why, so both are the warning colour at
        // full strength.
        readonly property bool loud: !!row.modelData.armed || !!row.modelData.warn
        color: loud ? Theme.warn : Theme.menuText
        // Under the title even on the row you are on: it is
        // context, not the thing you picked. Further under it
        // on a row the history has never seen — see `dim` in
        // services/Launcher.qml.
        opacity: loud ? 1 : row.modelData.dim ? 0.4 : 0.6
        font.family: Theme.bodyFont
        font.pixelSize: Theme.captionSize
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideLeft
    }

    // An artist or a record opens in place: the Tasks popup's fold mark,
    // pointing the way Right goes and turned down while open. At the far end
    // because the near one is the icon's, level with the query's glyph, and
    // the selection's fill leaves no room before it. A click opens or shuts
    // the row; anywhere else on it is Enter, as on every row.
    Glyph {
        id: chevron

        anchors {
            right: parent.right
            rightMargin: row.menu.boxPad + Theme.popupInset + (row.menu.chevronSpace - width) / 2
            verticalCenter: parent.verticalCenter
        }
        z: 1
        visible: !!row.modelData.foldable
        text: Theme.glyph.sectionShut
        rotation: (row.modelData.opened ? 90 : 0) - row.turn
        fontSize: Theme.footnoteSize
        // The subtitle's colour, a step under the title.
        color: row.current ? Theme.menuSelectionText : Theme.menuText
        opacity: 0.6

        ClickArea {
            anchors.fill: parent
            anchors.margins: -6
            name: (row.modelData.opened ? "Hide " : "Show ") + row.modelData.opens + " of " + row.modelData.title
            actions: ({ [Qt.LeftButton]: () => LauncherMusic.toggle(row.index) })
        }
    }

    Item {
        id: slot

        // Leading, so the icon and the name it belongs
        // to are read together; in the column the query's search glyph
        // heads, and set in by however deep in the music mode's tree the
        // row sits, which is nothing at all in every other mode.
        anchors {
            left: parent.left
            leftMargin: row.menu.boxPad + Theme.popupInset + (row.modelData.indent ?? 0) * row.menu.indentStep
            verticalCenter: parent.verticalCenter
        }
        width: row.menu.slotWidth
        height: row.menu.slotWidth
        // Let the queue control take its click before the result row.
        z: 1

        // Same treatment as a taskbar icon (AppIcon.qml): ask
        // for the name, and fall back to a glyph if nothing
        // answers. A .desktop file can name an icon no theme on
        // the machine carries, and a fallback passed to
        // iconPath is only another name that can miss in turn —
        // when it does, the row is left with a hole in it.
        //
        // themis answers every name the current menu asks for.
        // This is the net for the one that eventually does not.
        IconImage {
            id: icon

            anchors.centerIn: parent
            implicitSize: Theme.iconSize
            source: row.modelData.icon ? Quickshell.iconPath(row.modelData.icon, true) : ""
            // Only Ready counts: a name that resolves to nothing
            // leaves the image blank rather than erroring, which
            // would hide the fallback.
            // Keyed on having an icon name rather than on the
            // row's kind, so app rows and path rows both land
            // here without the slot having to know which.
            visible: !!row.modelData.icon && status === Image.Ready
        }

        // Two jobs, because they draw the same thing. A row
        // can name a glyph outright — the power commands, a
        // detected domain, a clipboard entry, none of which
        // has an icon in any theme — and a row that named an
        // icon nothing answered to falls back to one.
        Glyph {
            anchors.centerIn: parent
            // Centre the Log Out profile, with its arrow extending to the right.
            anchors.horizontalCenterOffset: row.modelData.glyph === Theme.glyph.powerLogout ? 3 : 0
            visible: !!row.modelData.glyph || (!!row.modelData.icon && !icon.visible)
            text: row.modelData.glyph ?? Theme.glyph.window
            color: row.modelData.armed ? Theme.warn : Theme.fg
            fontSize: Theme.iconSize
            implicitHeight: Theme.iconSize
        }

        // Engine rows have no icon; the key you would be using
        // goes here instead, so "." then "y" shows you
        // landing on YouTube as you type it.
        Text {
            Accessible.ignored: true
            textFormat: Text.PlainText
            anchors.centerIn: parent
            visible: !!row.modelData.badge
            text: row.modelData.badge ?? ""
            color: Theme.fg
            font.family: Theme.bodyFont
            font.pixelSize: Theme.captionSize
            font.weight: Font.Bold
        }

        // An emoji is its own picture, drawn at the icon's size; the
        // row's title names it.
        Text {
            Accessible.ignored: true
            textFormat: Text.PlainText
            anchors.centerIn: parent
            visible: !!row.modelData.emoji
            text: row.modelData.emoji ?? ""
            font.family: "Noto Color Emoji"
            font.pixelSize: Theme.iconSize
        }

        ClickArea {
            id: queueControl
            anchors.fill: parent
            visible: row.modelData.kind === "music-queue" && !!row.modelData.glyph
            enabled: Mpd.connected
            name: (row.modelData.glyph === Theme.glyph.paused ? "Pause " : "Play ") + row.modelData.title
            actions: ({ [Qt.LeftButton]: () => Launcher.activate(row.index) })
        }
    }

    // Hover selects: the pointer moves the selection
    // rather than acting on its own. Emphatically only when it
    // moves.
    //
    // positionChanged also fires when the list moves under a
    // pointer that is sitting still — a different delegate
    // arrives beneath the cursor and Qt hands it a move event.
    // The keyboard then loses every reorder to wherever the
    // mouse happens to be parked: typing ".au" reset the
    // selection to 0 and this put it straight back on row 5,
    // so Enter opened ChatGPT instead of the AUR. The box
    // opening under the pointer did the same thing.
    //
    // So: compare against the last position the pointer was
    // really at. Scene coordinates, not the row's own, because
    // the row is the thing that moved. And nothing counts
    // until the pointer has moved once since the box opened,
    // or opening under a stationary cursor would still steal
    // row 0.
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        // A note with nothing to install is words, not a button.
        Accessible.role: row.modelData.kind === "note" && !row.modelData.install ? Accessible.StaticText : Accessible.Button
        Accessible.name: title.text || row.modelData.subtitle || "Launcher result"
        Accessible.description: [title.text ? row.modelData.subtitle ?? "" : "", row.modelData.badge ?? ""].filter(line => line !== "").join("\n")
        Accessible.expandable: !!row.modelData.foldable
        Accessible.expanded: !!row.modelData.opened
        Accessible.onPressAction: if (enabled && visible)
            Launcher.activate(row.index)

        onPositionChanged: function (mouse) {
            const p = mapToItem(null, mouse.x, mouse.y);
            if (!row.ListView.view.pointerLive) {
                row.ListView.view.pointer = p;
                row.ListView.view.pointerLive = true;
                return;
            }
            if (Math.abs(p.x - row.ListView.view.pointer.x) < 1 && Math.abs(p.y - row.ListView.view.pointer.y) < 1)
                return;
            row.ListView.view.pointer = p;
            Launcher.selectAt(row.index);
        }

        onClicked: Launcher.activate(row.index)

        onWheel: function (wheel) {
            if (wheel.angleDelta.y < 0 || wheel.pixelDelta.y < 0)
                row.menu.loadUnreadMore(Math.ceil((row.ListView.view.contentY + row.ListView.view.height) / row.menu.rowHeight));
            wheel.accepted = false;
        }
    }
}
