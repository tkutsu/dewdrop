import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.src.core

// The per-module shell: pointer handling, scroll accumulation and the hover
// popup. Each module carries half the gap to its neighbours as clickable
// padding. What a click does is the module's `actions`, a table from button
// to what it runs (see ClickArea).
ClickArea {
    id: root

    default property alias content: layout.data
    // Spacing within a module whose contents are a group.
    property alias spacing: layout.spacing

    // Text for a plain hover tooltip, or a Component for something richer — a
    // calendar, a volume slider. A tooltip says what the icon cannot: the
    // state behind it ("Volume 40%", "Home Wi-Fi"), or for a tool, its name.
    // A short phrase in sentence case with no full stop, and nothing on a
    // module whose own text already says it. It appears on hover; the popup on a
    // click of `popupButton`, and stays until a click anywhere else, because
    // a popup is somewhere to go rather than something to glance at.
    // `popupItem` is the live instance, for modules that need to drive it
    // (scrolling the calendar through months).
    property string tooltip: ""
    property bool tooltipEnabled: true
    property Component popup: null
    readonly property var popupItem: clicked.item

    // The button that opens the popup. It takes that button from the module's
    // own `actions`. Qt.NoButton for a module that opens it from somewhere of
    // its own with togglePopup() (Music's title).
    property int popupButton: Qt.LeftButton
    readonly property bool popupOpen: OpenPopup.owner === root

    // An accessibility press is a left click, and the popup takes that before
    // the module's own actions do, as its hit area does.
    name: root.tooltip
    hint: root.tooltip === root.name ? "" : root.tooltip
    // The pin's middle click and a popup on another button, taken by the
    // layers on top (below), are this module's to name.
    moreButtons: [pin.enabled ? Qt.MiddleButton : Qt.NoButton, opener.enabled ? root.popupButton : Qt.NoButton]
    // A module with a tooltip is somewhere to hover even when a click does
    // nothing. One that turns the wheel sets `scrolls` and answers the
    // scroll actions itself (Audio, Workspaces...): Qt lists an action for
    // every handler connected, so a handler here would put one on them all.
    hovers: root.tooltip !== ""
    pressAction: {
        if (root.stowed || !root.present)
            return null;
        if (root.popup !== null && root.popupButton === Qt.LeftButton)
            return root.togglePopup;
        return root.actions[Qt.LeftButton];
    }

    // The pill whose row this module sits in, if it does: while the pill
    // drags a module to a new place, tooltips and popups keep still.
    readonly property Item pill: parent?.parent instanceof Pill ? parent.parent : null
    readonly property bool pillDragging: (pill?.dragging ?? false) || (pill?.reorderPeer?.dragging ?? false)
    readonly property bool reordering: pillDragging && pill.dragSource === root
    readonly property bool inkLit: true

    function togglePopup(): void {
        OpenPopup.toggle(root);
    }

    // A right click's fuller app: `command` runs with the popup put away, or
    // the popup opens when there is none, where it says what is missing.
    function openHelper(command: var): void {
        if (command.length === 0)
            return root.togglePopup();
        OpenPopup.dismiss();
        Quickshell.execDetached(command);
    }

    // A stop in the bar's selection mode (OpenPopup.selected): the popup
    // opens on it, or Return presses it.
    readonly property bool keyOpens: popup !== null
    readonly property var keyPress: keyOpens ? null : pressAction
    // What the selection's mark goes round: the contents, not the gap padding.
    readonly property Item keyBox: layout

    // With another module's popup up, resting here opens this one in its
    // place (OpenPopup.browse). Only where the whole module is the popup's
    // button: Music's popup belongs to its title, which browses for itself,
    // and the rest of it is controls that a pointer on its way to them
    // should not open anything.
    onContainsMouseChanged: if (popup !== null && popupButton !== Qt.NoButton)
        OpenPopup.browse(root, containsMouse && !root.pillDragging)

    // Fitts's law: the modules at the ends of the bar back onto a screen edge,
    // which makes them the cheapest targets on screen — but only if their hit
    // area reaches that edge instead of stopping at the row's margin. Padding
    // widens the MouseArea; the content still sits where the margin put it.
    property int padLeft: 0
    property int padRight: 0
    // Optical corrections shorten our own padding, keeping adjacent hitboxes separate.
    property int trimLeft: 0
    property int trimRight: 0

    // The click's press: while a button with something to do is held, the
    // glass under the contents lights and the contents brighten to white
    // (PressGlass, Theme.barInk).
    // A module that answers to several targets inside itself (Music) turns
    // this off and presses each target on its own instead.
    property bool dips: true

    PressGlass {
        id: press
        icon: layout
        area: root
        down: root.dips && (root.acting || pin.acting || opener.acting)
    }

    // Wheel events arrive in 1/8-degree units and a single notch is 120 of
    // them. Free-spinning wheels and touchpads send fractions, so accumulate
    // rather than firing per event.
    signal scrollUp
    signal scrollDown
    property int scrollThreshold: 120
    property real _scrollAcc: 0

    // Whether the module is there at all — false for something that was never
    // set up, which is not the same as having nothing to say. Use this rather
    // than `visible`, which the drawer below drives.
    property bool present: true
    // Kept in the drawer while absent rather than gone, so the open drawer
    // still lists it to be reordered or pinned. Absent, it opens nothing,
    // runs nothing and says nothing; only the drag and the pin answer.
    property bool listedAbsent: false

    // The module's key in its pill's saved order.
    property string settingsKey: pinKey
    property bool leadingControl: false
    property bool trailingControl: false
    readonly property bool here: present || listedAbsent

    // Nothing to say right now: no unread mail, no updates, a tool rather than
    // a status. The drawer hides modules like that in either pill, so the
    // bar shows what is true at the moment and the rest is a click away.
    property bool quiet: false

    // The module's name in DrawerPins, for the ones the right pill's drawer
    // holds: middle click then pins it out of the drawer, and again lets it
    // go back to its own `quiet`. Empty for everything else, which keeps
    // middle click for itself.
    property string pinKey: ""
    // Visibility can follow a mode while middle click keeps the module's action.
    property string visibilityKey: pinKey
    // Off for a module whose middle click is its own (the tray's icons):
    // it is still in the drawer, but pinned only from the settings window.
    property bool middlePins: true
    // Brief feedback can bring a module out without changing its saved mode.
    property bool forceShown: false
    // Whether the module stands out of the drawer while it is closed: when
    // it is present and has something to say and is not kept in, is pinned,
    // or owns the open popup. A quiet popup owner waits until its popup
    // closes before folding away.
    readonly property bool showsClosed: present && (forceShown || visibilityKey === "" || popupOpen || DrawerPins.pinned(visibilityKey) || (!quiet && !DrawerPins.kept(visibilityKey)))

    // Whether to mark a pinned module as pinned. Set by the drawer's owner
    // while the drawer is open, which is when pinned and unpinned stand side
    // by side and the difference is worth saying.
    property bool marksPin: false

    // Put away in the drawer. Set by whoever owns the drawer (Bar.qml), off
    // `showsClosed` and whether the drawer is open.
    property bool stowed: false
    // Come and go in place rather than under the folding edge: every module
    // but those of a pill folding its drawer (Pill.foldsUnder).
    readonly property bool inPlace: !(pill?.foldsUnder ?? false)
    // While another pill's icon is sliding into or out of this slot (the
    // media notes' MediaIconHandoff), the slot comes and goes at once: the
    // handoff draws that motion. A landed icon leaves by the common exit.
    property bool handedOver: false

    // A side pill can wait for its empty popover to return before leaving.
    property bool exitHeld: false

    // The slot springs and slides its contents under the edge; ink fades separately.
    property bool contentAnimating: false
    readonly property bool animating: contentAnimating || _awaitingIcon || foldEase.running || springFold.running || inkMotion.running || arrival.running || rise.running
    // Once a slot lands, send the remaining spring travel to the glass alone.
    property bool _landed: false
    property bool _initialized: false
    Component.onCompleted: {
        _initialized = true;
        _sprung = stowed ? 0 : 1;
        _ink = _sprung;
        _landed = true;
    }
    // An exit held for the icon has not begun: the slot stays open.
    readonly property real reveal: folds
        ? (_landed ? (stowed && !_awaitingIcon ? 0 : 1) : Math.min(1, Math.max(0, _sprung))) : _eased
    readonly property real overrun: folds && !_centred && !Theme.reduceMotion ? (_sprung - reveal) * _fullWidth : 0
    property bool _started: false
    Timer {
        interval: Theme.startMs
        running: root.folds
        onTriggered: root._started = true
    }

    // Side pills keep their own glass choreography and duration.
    property int foldDuration: Theme.foldMs
    property int foldEasing: Easing.InOutCubic
    property bool folds: true
    // Set from onStowedChanged, after the move is chosen: a binding here
    // could fire the spring before the choice was made.
    property real _sprung: 1
    on_SprungChanged: {
        if (!_initialized || _landed)
            return;
        // The smooth spring crawls its last pixel, and the width is whole
        // pixels, so a move in place lands within half of one.
        const rest = stowed ? 0 : 1;
        if (_centred && springFold.running && Math.abs(_sprung - rest) * _fullWidth < 0.5)
            springFold.complete();
        else if (stowed ? _sprung > 0 : _sprung < 1)
            return;
        _landed = true;
    }
    property bool _springs: false
    // Whether this move keeps the contents centred in the slot, unclipped.
    property bool _centred: false
    Behavior on _sprung {
        enabled: root._springs
        SpringAnimation {
            id: springFold
            spring: root._centred ? Theme.smooth.spring : Theme.bouncy.spring
            damping: root._centred ? Theme.smooth.damping : Theme.bouncy.damping
            epsilon: 0.001
        }
    }
    property real _eased: stowed ? 0 : 1
    Behavior on _eased {
        id: slotMotion
        enabled: !root.folds
        // Capture timing before starting; dependent bindings can update after a Behavior fires.
        onTargetValueChanged: {
            const closing = targetValue === 0;
            slotPause.duration = root.folds && closing && !Theme.reduceMotion ? Theme.moduleExitMs : 0;
            slotTween.duration = Theme.reduceMotion ? 0 : root.folds
                ? (closing ? Theme.moduleCloseMs : Theme.moduleOpenMs) : root.foldDuration;
            slotTween.easing.type = root.folds ? Easing.InOutCubic : root.foldEasing;
        }
        SequentialAnimation {
            id: foldEase
            PauseAnimation { id: slotPause }
            NumberAnimation { id: slotTween }
        }
    }

    // In place, a module comes and goes the way SF Symbols' Appear Up and
    // Disappear Down do: leaving, the contents sink, shrink and fade where
    // they stand, and only then does the gap close; arriving, the gap opens
    // first and the contents rise into it on the snappy spring, a touch past
    // and back. Folding with the drawer, they go under its edge as one group.
    property real _ink: 1
    property bool _rises: false
    Behavior on _ink {
        enabled: root._rises
        SpringAnimation {
            id: rise
            spring: Theme.snappy.spring
            damping: Theme.snappy.damping
            epsilon: 0.001
        }
    }
    Timer {
        id: arrival
        onTriggered: {
            root._rises = true;
            root._ink = 1;
        }
    }
    readonly property real _sink: folds && _centred && !Theme.reduceMotion ? Theme.moduleSink * (1 - _ink) : 0

    // Leaving in place, a module first lets its icon finish changing face
    // (RollingGlyph.changing): going quiet often turns the icon too (the
    // bulb at full brightness, the drained cup), and that roll is what
    // says why it goes. The icon's change can land a tick after `stowed`,
    // so the exit always waits one, and checks again a tick after the
    // icon settles, in case another roll follows straight on.
    readonly property bool _iconChanging: _icon.changing === true
    property bool _awaitingIcon: false
    on_IconChangingChanged: if (_awaitingIcon && !_iconChanging)
        exitWait.restart()
    Timer {
        id: exitWait
        interval: 0
        onTriggered: if (root._awaitingIcon && !root._iconChanging) {
            root._awaitingIcon = false;
            root._move();
        }
    }

    onStowedChanged: {
        // Back before a held exit began: nothing has moved.
        if (_awaitingIcon) {
            _awaitingIcon = false;
            exitWait.stop();
            return;
        }
        if (stowed && _landed && inPlace && folds && _started && !handedOver && !Theme.reduceMotion && visible) {
            _awaitingIcon = true;
            exitWait.restart();
            return;
        }
        _move();
    }

    function _move(): void {
        // Turning back partway retraces the move the way it came, rather
        // than jumping the contents to the edge or off it.
        const settled = _landed;
        _centred = _landed ? inPlace : _centred;
        _landed = false;
        inkMotion.stop();
        arrival.stop();
        // A write with the spring off stops it where it is.
        _rises = false;
        _ink = _ink;
        const instant = !folds || !_started || handedOver;
        _springs = !instant && !Theme.reduceMotion;
        const rest = stowed ? 0 : 1;
        // Leaving in place from rest, the gap waits for the contents to go.
        // Under Reduce Motion the gap changes at once and the contents fade.
        if (_sprung === rest)
            _landed = true;
        else if (!_springs || !_centred || !stowed || !settled)
            _sprung = rest;
        if (instant) {
            _ink = rest;
        } else if (_centred && !stowed) {
            // Straight up when the gap is already open (turned back on the
            // way out); otherwise once it is mostly open.
            arrival.interval = reveal >= 1 ? 0 : Theme.moduleRiseMs;
            if (arrival.interval === 0)
                arrival.triggered();
            else
                arrival.start();
        } else {
            inkPause.duration = stowed || Theme.reduceMotion ? 0 : Theme.moduleOpenMs - Theme.moduleEnterMs;
            inkTween.to = stowed ? 0 : 1;
            inkTween.duration = !stowed ? Theme.moduleEnterMs : Theme.moduleExitMs;
            inkTween.easing.type = !stowed ? Easing.OutCubic : _centred ? Easing.InQuad : Easing.InOutCubic;
            inkMotion.start();
        }
    }
    SequentialAnimation {
        id: inkMotion
        onFinished: if (root.stowed && root._centred && !root._landed)
            root._sprung = 0
        PauseAnimation { id: inkPause }
        NumberAnimation {
            id: inkTween
            target: root
            property: "_ink"
            easing.type: Easing.OutCubic
        }
    }
    readonly property real appearanceScale: !folds ? 1 : _centred ? Theme.moduleRetireScale(_ink) : Theme.moduleScale(_ink)
    readonly property real _fold: folds ? reveal : 1

    visible: here && (reveal > 0 || (folds && _ink > 0))
    clip: _fold < 1 && !Theme.reduceMotion && !_centred
    // Half the gap on each side with a neighbour. Pill turns these off at
    // the row's ends, where padLeft/padRight carry the pill's padding instead.
    property bool lead: true
    property bool trail: true
    readonly property int _moduleGap: parent?.parent?.moduleGap ?? Theme.gap
    // Split odd gaps asymmetrically to keep settled content on whole pixels.
    readonly property real _leftGap: lead ? Math.floor(_moduleGap / 2) : 0
    readonly property real _rightGap: trail ? Math.ceil(_moduleGap / 2) : 0
    readonly property real leftPadding: Math.max(0, padLeft + _leftGap - trimLeft)
    readonly property real rightPadding: Math.max(0, padRight + _rightGap - trimRight)
    readonly property real _fullWidth: layout.implicitWidth + leftPadding + rightPadding

    // How far the pill has pushed this module along, drawn only, while its
    // glass runs past or is squeezed in (Pill.stretch).
    property real shift: 0
    // The push per pixel from the pill's far end, signed like `shift`.
    property real shiftRate: 0
    // How much further than the module a child of its row is pushed, for a
    // module of several icons (the tray) whose own gaps should open and
    // close with the pill's rather than ride it as one block.
    function shiftWithin(child: Item): real {
        if (root.shiftRate === 0 || !child.parent)
            return 0;
        const x = child.parent.mapToItem(root, child.x, 0).x;
        return root.shiftRate * (root.pill?.side === Pill.Side.Left ? x : root.width - x - child.width);
    }
    transform: Translate {
        x: root.shift
    }

    // Round content and padding together. Stagger the rounding across modules
    // so a fold does not move every module's edge by a pixel on the same frame.
    readonly property real _dither: _fold > 0 && _fold < 1 ? ((parent?.children.indexOf(root) ?? -1) + 1) * 0.618034 % 1 - 0.5 : 0
    implicitWidth: Math.round(_fullWidth * _fold + _dither)
    implicitHeight: Theme.barHeight
    Layout.fillHeight: true

    hoverEnabled: true
    acceptedButtons: present ? Qt.LeftButton | Qt.RightButton | Qt.MiddleButton : Qt.NoButton
    // Keep the normal pointer over bar modules.
    cursorShape: Qt.ArrowCursor
    containmentMask: reach

    // The box includes the gap padding. Also answer for badges that extend
    // past it: a count badge can hang over the next module (BadgedGlyph).
    // A click on it is a click on the icon, for hover, the wheel and every
    // button, here and on the layers above.
    QtObject {
        id: reach

        function contains(point: point): bool {
            if (point.x >= 0 && point.y >= 0 && point.x < root.width && point.y < root.height)
                return true;
            for (const item of layout.children)
                for (const part of item.children)
                    if (part instanceof Badge && part.visible && part.contains(part.mapFromItem(root, point)))
                        return true;
            return false;
        }
    }

    // Include badge overhang in the popup and pin buttons' boxes too. A mask
    // alone cannot route a click to a child whose box ends before the badge.
    Item {
        id: span
        width: {
            let right = root.width;
            for (const item of layout.children)
                for (const part of item.children)
                    if (part instanceof Badge && part.visible)
                        right = Math.max(right, layout.x + item.x + part.x + part.width);
            return right;
        }
        height: root.height
    }

    // Keep natural-size contents against the right edge as the left edge
    // folds over them, or in the middle of the slot as it closes round them.
    RowLayout {
        id: layout
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.rightMargin: root.rightPadding - (root._centred && root._fold < 1 ? (root._fullWidth - root.width) / 2 : 0)
        width: implicitWidth
        opacity: (!root.folds ? 1 : root._centred ? Math.min(1, root._ink) : Theme.moduleOpacity(root._ink)) * (root.reordering ? 0.35 : 1)
        spacing: Theme.gap
        transform: Translate {
            y: root._sink
        }
    }

    // While the focus dot (below) shows, the row is drawn through the gap it
    // cuts, from a copy wider than the row so a badge over the module's edge
    // stays whole: an item's own layer cannot reach past its box. The copy
    // leaves out the row's opacity and sink, so the cut-out puts them back.
    readonly property int cutMargin: Theme.badgeSize

    ShaderEffectSource {
        id: rowCopy
        sourceItem: focusDot.visible ? layout : null
        hideSource: focusDot.visible
        sourceRect: Qt.rect(-root.cutMargin, 0, layout.width + 2 * root.cutMargin, layout.height)
        visible: false
    }

    CutOut {
        visible: focusDot.visible
        source: rowCopy
        maskSource: cut
        x: layout.x - root.cutMargin
        y: layout.y
        width: layout.width + 2 * root.cutMargin
        height: layout.height
        opacity: layout.opacity
        transform: Translate {
            y: root._sink
        }
    }

    // Layered from the start: the cut-out above takes this as its mask once,
    // when it is made, and never notices a layer turned on later, so a mask
    // switched on with the dot cut nothing.
    Item {
        id: cut
        width: layout.width + 2 * root.cutMargin
        height: layout.height
        visible: false
        layer.enabled: true

        DotCut {
            around: Qt.rect(focusDot.x - layout.x + root.cutMargin, focusDot.y - layout.y, focusDot.width, focusDot.height)
            grow: focusDot.grow
        }
    }

    // The module whose popup is open wears the workspaces' focus dot under
    // its contents, cutting the same gap in them. A dot under a word lands
    // between two letters and reads as a stray full stop, so a module that
    // shows text (`textual`) keeps its ink lit white instead, the press's
    // brightening held for as long as the popup is open (Theme.barInk).
    property bool textual: false
    readonly property bool _litOpen: root.textual && root.popupOpen && root.present
    // Up as fast as a press lights, and down as slowly (GlassPress.lit).
    property real openLift: root._litOpen ? 1 : 0
    Behavior on openLift {
        NumberAnimation {
            duration: root._litOpen ? 80 : 450
            easing.type: root._litOpen ? Easing.OutQuad : Easing.OutCubic
        }
    }

    // What the dot stands under: the module's icon while its popup is open,
    // or, in a module whose parts each open a popup of their own (the
    // tray's icons), the part whose popup is open. Null while none is.
    property Item dotUnder: root.popupOpen ? root._icon : null
    readonly property Item _icon: {
        for (const child of layout.children)
            if (child.visible && child.footX !== undefined)
                return child;
        return layout;
    }
    // Kept once the popup closes, so the dot fades where it was.
    property Item _dotAt: null
    onDotUnderChanged: if (dotUnder)
        _dotAt = dotUnder

    // Under the foot of the ink (Ink), not the middle of its box: a cup
    // stands on its base, not between the base and the handle.
    function _footIn(item: Item): real {
        let x = item.footX ?? item.width / 2;
        for (let p = item; p && p !== root; p = p.parent)
            x += p.x;
        return x;
    }

    FocusDot {
        id: focusDot
        shown: !root.textual && root.dotUnder !== null && root.present
        centreX: root._dotAt ? root._footIn(root._dotAt) : 0
    }

    // The pin mark: the badge's disc on the lower right corner, where the
    // badge takes the upper. It stays inside the pill, because the bar's
    // surface ends at the pill's bottom edge and anything past it is cut off.
    Rectangle {
        readonly property int size: Theme.pinMarkSize

        x: Math.round(layout.x + layout.width - size / 2)
        y: Theme.pillTop(root.height) + Theme.barHeight - size - 1
        width: size
        height: size
        radius: size / 2
        color: Theme.badgeBg(root)
        opacity: root.pinKey !== "" && root.marksPin && DrawerPins.pinned(root.pinKey) ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.fadeMs
            }
        }

        Rim {
            anchors.fill: parent
            radius: parent.radius
            topColor: Theme.markRimTop
        }

        Glyph {
            anchors.centerIn: parent
            text: Theme.glyph.pin
            fontSize: Theme.pinGlyphSize
            color: Theme.badgeFg
        }
    }

    // Middle click on a pinnable module is the pin and nothing else. A layer
    // on top that answers to the middle button alone takes it before the
    // module's own actions can; left, right, hover and the wheel all go on
    // through to the module.
    ClickArea {
        id: pin
        Accessible.ignored: true
        anchors.fill: span
        containmentMask: reach
        enabled: root.pinKey !== "" && root.middlePins
        acceptedButtons: Qt.MiddleButton
        cursorShape: Qt.ArrowCursor
        actions: ({
                [Qt.MiddleButton]: () => DrawerPins.toggle(root.pinKey)
            })
    }

    // The popup's button, taken the same way as the pin's above.
    ClickArea {
        id: opener
        Accessible.ignored: true
        anchors.fill: span
        containmentMask: reach
        enabled: root.present && root.popup !== null && root.popupButton !== Qt.NoButton
        acceptedButtons: root.popupButton
        eagerButtons: root.popupButton
        cursorShape: Qt.ArrowCursor
        actions: ({
                [root.popupButton]: root.togglePopup
            })
    }

    onWheel: function (wheel) {
        if (!root.present)
            return;
        root._scrollAcc += wheel.angleDelta.y;
        while (root._scrollAcc >= root.scrollThreshold) {
            root._scrollAcc -= root.scrollThreshold;
            root.scrollUp();
        }
        while (root._scrollAcc <= -root.scrollThreshold) {
            root._scrollAcc += root.scrollThreshold;
            root.scrollDown();
        }
    }

    // --- tooltip and popup ---------------------------------------------------
    // The tooltip stands aside while any popup is up, this one's included
    // (HoverPopup).
    HoverPopup {
        id: hover
        anchorItem: root
        hovered: root.containsMouse && !root.pillDragging && root.tooltipEnabled && root.present
        pressed: root.pressed || pin.pressed || opener.pressed
        text: root.tooltip
    }

    HoverPopup {
        id: clicked
        anchorItem: root
        open: root.popupOpen
        popup: root.popup
    }
}
