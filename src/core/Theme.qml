pragma Singleton

import QtQuick
import Quickshell

// Single source of truth for everything the old style.css and the Pango markup
// in config.jsonc used to carry. Values here are the waybar ones converted to
// pixels once, rather than re-derived per module.
Singleton {
    // --- metrics -------------------------------------------------------------
    // Every one of these is an integer on purpose. waybar's rem-derived values
    // land on fractions (0.5rem is 7.33px), and a fractional module width puts
    // everything downstream of it on a half pixel, which is what turns a 14px
    // icon into a smudge. Nothing here is allowed to be fractional, and neither
    // is anything derived from it.
    //
    // More room around the icons. Even, so an icon centres on whole pixels and
    // the pill's round end is exactly half of it. This is the height of a pill
    // rather than of the bar: the layer surface is barInset taller on each
    // side, and the extra is transparent.
    readonly property int barHeight: 30

    // The bar draws nothing itself; its three groups are three separate pills
    // floating on the wallpaper. This is the air off the screen's side edges,
    // and the least that can ever sit between two pills.
    //
    // Keep it equal to Hyprland's general:gaps_out (hypr/configs/*.lua), which
    // is what lines a tiled window's side up with the pill above it.
    readonly property int barMargin: 8

    // The air above the pills and below them: four pixels tighter than the
    // sides. The air below is partly Hyprland's window gap, which is
    // barMargin, so the bar reserves that much less (Bar.reserved).
    readonly property int barInset: 4

    // A pill claims the margin around it as hit area, so a module's box is
    // taller than the slab it is drawn on. Everything centres in its box and
    // lands on the slab regardless — this is for the few things that hang off
    // the top edge instead, and need to know where that edge got to.
    function pillTop(boxHeight) {
        return (boxHeight - barHeight) / 2;
    }

    // Fully round ends: half a pill's height. A radius short of that reads as a
    // rounded rectangle, which is the thing the pills are meant not to be.
    readonly property int pillRadius: barHeight / 2

    // How far inside a pill its contents start. It has to clear the rounded end
    // — anything less and the first numeral sits in the curve — and it is what
    // separates two pills' contents on top of the gap between the pills. The
    // radius exactly, so contents start where the curve ends and the straight
    // run begins.
    readonly property int pillPad: pillRadius

    // A popup is a slab hung off a pill rather than a pill itself, so it gets a
    // corner rather than a round end. Three sizes: a popover (the calendar,
    // the sliders, the launcher), a menu (menuRadius below) and a tooltip
    // (tagRadius). The selection inside a popover or a menu is a rounded fill
    // inset from the edge.
    // Surface-to-frame padding, then text-to-row padding. Keep both on the
    // same grid; nested corners share a centre with their enclosing frame.
    readonly property int popupPadding: 6
    readonly property int popupInset: 6
    // Match the shared horizontal text inset below every popover's content.
    readonly property int popupBottomPadding: popupPadding + popupInset
    readonly property int popupRadius: popupPadding + selectionRadius
    // The air between a popup's parts, and the two widths its body comes
    // in. The menu extras share one width so going from one to the next is
    // a change of contents rather than of box; the lists that are read rather
    // than chosen from (notifications, mail, tasks) take the wider one. What draws its own
    // shape — a graph, a grid, artwork, a month — is as wide as that.
    readonly property int popupSpacing: 6
    // The air over a section's hairline, on top of popupSpacing, and half of
    // it under the line before the heading: a section reads as a new part
    // rather than the next row of the one before, and its heading as its own.
    readonly property int popupSectionGap: 12
    readonly property int popupWidth: 300
    readonly property int popupWideWidth: 400
    readonly property int panelPadding: 12
    readonly property int panelRadius: panelPadding + selectionRadius
    // How far below the slab a popup hangs. The system drops a menu bar's
    // menus flush under the item they came from; this leaves a hairline of
    // wallpaper between the two surfaces so they read as two, and no more.
    // It used to be the whole of barMargin, because the popup hung off the
    // module's box and the box reaches into the margin the pill claims for
    // clicks — which put every menu a click's width away from the click.
    readonly property int popupGap: 2
    // How far in from a scrolling list's edge what runs on past it fades out
    // (components/ScrollEdges.qml): about one row, so the row going under
    // reads as going under and the one after it is whole.
    readonly property int scrollEdge: 20
    readonly property int selectionRadius: 4
    readonly property int selectionInset: popupPadding
    // A menu's corner runs parallel to the highlight inside it: the
    // highlight's radius plus the inset between them, so the two curves share
    // a centre.
    readonly property int menuRadius: selectionRadius + selectionInset
    // A tooltip's corner. Nothing sits inside a tag for it to run parallel
    // to, and a menu's corner on a box one line high all but makes it a
    // capsule; this is a small corner of its own.
    readonly property int tagRadius: 5
    // The rounded fill inside a pill that says "this one": the workspace you
    // are on. How far it keeps off the pill's top and bottom edges, and —
    // through pillPad — its ends. Two, the way a segmented control's thumb
    // sits in its track: at three the mark was a chip floating in the pill,
    // and exactly as tall as the app icons it holds.
    readonly property int markInset: 2
    // The bar selection's mark (Pill.qml) on an icon, whatever the icon's
    // own width: every glyph on the bar fits inside it with air either side,
    // so the mark is the same size from one icon to the next, and only text
    // wider than an icon stretches it.
    // It moves on the smooth spring: a step that bounces jitters under a
    // held key.
    readonly property int keyMarkWidth: 32

    // One gap between things that stand on their own: modules and tray icons.
    // Measured icon to icon — a badge floats in the gap rather than claiming
    // layout width, so a counted module sits exactly as far from its neighbour
    // as an uncounted one does. On the 4pt grid with everything else.
    readonly property int gap: 16

    // Keep workspace groups 2px closer than the gap where their marks meet.
    readonly property int workspaceGap: (pillPad - markInset) * 2 - 2

    // Inside a workspace, its number and window icons sit tighter than that, so
    // the workspace reads as one thing rather than as a run of loose icons.
    // Ink to ink: the icons' boxes follow their artwork and the number is laid
    // out on its ink, so every digit sits as far from its icons as any other.
    readonly property int appIconGap: 4

    // The music pill's three controls are one instrument rather than three
    // modules that happen to be neighbours, so they sit closer than `gap` —
    // far enough apart not to run into the title's side bearings, close enough
    // that the two hands read as belonging to the title between them.
    readonly property int mediaGap: 8

    // How wide that title is allowed to run before it elides. Everything else
    // on the bar is as wide as what it has to say; a song title is text from
    // somewhere else and can be any length, and without a ceiling the pill
    // walks across the bar every time a remix credit turns up.
    readonly property int mediaTitleWidth: 170

    // How that title's room springs to a new title's width: the drawer's soft
    // spring, settled without its tiny tail.
    readonly property var mediaTitleCurve: [
        0.08, 0,    0.18, 0.72, 0.32, 1,
        0.38, 1.12, 0.43, 1.12, 0.49, 1.12,
        0.64, 1.12, 0.72, 1,    1,    1
    ]

    // The air between neighbouring islands: two thirds of a
    // pill's height: far enough that two pills read
    // as separate islands rather than as one pill with a seam in it, near
    // enough that they still read as neighbours. Content to content, with
    // `pillPad` on either side, it is still over twice `gap`.
    readonly property int pillSpread: 16

    // The pill's outline. Also how far in anything that sits flush against the
    // inside of a pill has to start — the active workspace's rule does.
    readonly property int pillBorder: 1

    // The outline when it is carrying something — the music pill's track
    // position. Half again the hairline, because this one is read rather than
    // only seen, and it is drawn inside the pill's own edge so that reading it
    // costs the bar no height: a pill with a position on it stands exactly as
    // tall as the ones either side of it. Fractional on purpose: with Pill's
    // half-pixel bleed, 1.5 is one whole pixel inside the edge plus the bleed,
    // so the inner edge lands on the grid (2 left it straddling a pixel).
    readonly property real pillTrack: 1.5
    // Lit from above, like the rims: what is left of its light along the
    // pill's foot (shaders/track.frag).
    readonly property real pillTrackFoot: 0.3
    // The part still to play, as a trace of the same line, so the rest
    // of the bar stays in view.
    readonly property real pillTrackRest: 0.2

    // --- type and icon sizes -------------------------------------------------
    // Named rather than scaled off a base size: Symbols Nerd Font only hints
    // cleanly at some pixel sizes — 11 and 13 come out thin and fuzzy, 12 and 14
    // land on the grid — so the 90%/110%/120% spans in config.jsonc are
    // resolved here once instead of rounding into a blurry 13 at each call site.
    //
    // The bar's text is Inter, not the symbol font, so none of that applies
    // to it, and it stays at 13.
    readonly property int textSize: 13
    // The popups' secondary lines — a notification's app and age, the
    // launcher's right-hand hint, a list's rows — one step under their body
    // text (popupTextSize), and moving with it.
    readonly property int captionSize: popupTextSize - 1
    // A step under that again: what is read after the row it belongs to — a
    // row's date, "… and 3 more", the labels on a popup's foot buttons.
    readonly property int footnoteSize: captionSize - 1
    // The / mode's preview of a file's contents, in the mono face: small
    // enough to show a file's shape rather than to be read line by line.
    readonly property int previewTextSize: 10
    // Text that has to hold its own in a row of icons rather than stand alone
    // (the launcher's rows, the cover's caption). The popups' size, so a row
    // reads the same in the launcher as under the bar; kept as its own name
    // because it is a different question from the bar's text.
    readonly property int labelSize: popupTextSize
    // Use the icon artwork's target size for the language label's font size.
    readonly property int languageTextSize: 13
    // The workspace numbers: a step under the clock, so they read as marks
    // on the taskbar rather than as words beside its icons.
    // A 16px font gives roughly 13px of visible icon artwork; individual
    // shapes keep the proportions drawn into the font.
    readonly property int glyphSize: 16
    // Glyphs inside a popup, beside its text rather than the bar's.
    readonly property int popupGlyphSize: 14
    readonly property int glyphSizeLarge: 16
    // Network, Bluetooth and tray stand-ins use the same icon font size.
    readonly property int trayGlyphSize: 16
    // One size for everything the bar draws from artwork rather than from a
    // font — the tray and the workspace taskbar. The 20px ceiling leaves room
    // for artwork with built-in margins to reach the 13px visible target.
    //
    // It used to be two, 16 here and 13 for the taskbar, because the two sets
    // are drawn to different conventions: a panel icon keeps margin inside its
    // box, an application icon fills it edge to edge, and the same box gave
    // them visibly different ink. The box is not what decides that any more
    // (see iconInk), so the convention the artwork was drawn to stopped
    // mattering and the second size went with it.
    readonly property int iconSize: 20
    // How tall an icon's ink should stand in its box, measured rather than
    // assumed (services/Ink.qml). Thirteen pixels of ink in a 20px box
    // keeps tray and workspace artwork on the same line despite different
    // margins in the source images.
    readonly property real iconInk: 13 / 20
    // Drawings in glyph slots share the artwork's visible target (see Glyph).
    readonly property real glyphInk: 13 / 20

    // Corner indicators on module glyphs: a count badge or a small dot. The
    // disc holds an eight-row figure with a row over and under it; kept even
    // so the figure lands on whole pixels.
    readonly property int badgeSize: 10
    readonly property int badgeDotSize: 5
    // How far in from the disc's left a dot stands: the middle, with the odd
    // pixel left over going right, so the dot rests on whole pixels. Centred
    // exactly, it fell on a half and blurred a column into each side.
    readonly property int badgeDotInset: Math.floor((badgeSize - badgeDotSize) / 2)
    // 10 rather than 9: at 9 a figure's ink came out half a pixel right of
    // the disc's middle (a 3 by 0.4px), at 10 it lands within a fifth of one.
    readonly property int badgeTextSize: 10
    // How far past a count's disc its gap is cut out of the icon. A whole
    // pixel, so the gap's edges stay sharp.
    readonly property int badgeClearance: 1
    // Where every badge's centre line sits, measured from the top of the pill
    // (see pillTop), so badges line up across the bar whatever size the icon
    // beneath them is.
    readonly property int badgeLine: 8

    // The dot under the taskbar icon holding the focused window, the way a
    // dock marks a running app: small enough to read as a mark rather than a
    // shape, and hung on a line of its own from the top of the pill, below
    // the icons' ink and inside the workspace mark. Even, as the icons' ink
    // is (FocusDot), so its middle lands on a pixel edge as theirs does; the
    // line is that edge, so the dot sits on whole pixels.
    readonly property int focusDotSize: 4
    readonly property real focusDotLine: 23
    // The gap cut out of the icon's artwork round the dot, so the two never
    // touch.
    readonly property real focusDotClearance: 1.5
    // Glyphs whose dot stands under the middle of the whole ink rather than
    // its lower half (Ink's foot): what a list ends on is a tick, off to one
    // side, not what it stands on. A struck-out glyph does the same by
    // itself (Glyph.footX), since its strike is off to one side too.
    readonly property var dotUnderWhole: [glyph.tasks]

    // The pin mark on a pinned module's lower right corner, shown while the
    // drawer is open: a disc like the count badge's, with a pin in place of
    // the number, and roomier, since the pin is wider than a figure.
    readonly property int pinMarkSize: 12
    readonly property int pinGlyphSize: 9

    // How far every count is lifted off badgeLine: its top two pixels inside
    // the pill's top edge, wholly inside the pill and well clear of the icon
    // beneath. Its own number rather than barInset, so widening the air
    // around the bar leaves the badges where they sit.
    readonly property int badgeRise: 1
    // How far a dot stands above the foot of the count's disc, in the
    // middle of where the count would be.
    readonly property int badgeDotLift: 1

    // One size for everything hung under the bar: tooltips, the popups and the
    // tray menus. style.css asked for 1rem, which came out at 14, and at that
    // size a popup read as a paragraph of the bar rather than as a note beside
    // it — and an app's tray menu as a list of sentences. 13, the bar's own
    // size: at 12 the second lines, two steps under, came out at 10 and
    // were squinted at rather than read.
    readonly property int popupTextSize: 13
    // The launcher's query line: the largest line of text the shell draws. The
    // thing being typed is the biggest thing on screen; at the rows' own 13 an open launcher read as a prompt over a
    // list rather than as a question with answers under it.
    readonly property int queryTextSize: 18
    // A lone figure read at a glance, like the weather popup's temperature,
    // which the weather apps all lead with.
    readonly property int figureTextSize: 34

    // The escape hatch for the taskbar: a window class does not always resolve
    // to the best icon the theme has. Keyed by window class, and it should stay
    // short. It had a sibling — a per-class pixel trim, carrying one entry for
    // dolphin, whose icon fills its box where its neighbours' do not — which is
    // gone: iconInk measures that now rather than being told it one app at a
    // time.
    readonly property var appIconOverride: ({})
    // A game with no drawing of its own draws as a controller: AppIcons.isGame
    // says which windows are games.
    readonly property string gameIcon: "category-game-niagara-outline"

    // --- fonts ---------------------------------------------------------------
    // Inter by default (settings.json), and the only font on the bar.
    // Glyphs name the symbol font outright instead of leaning on Qt's
    // fallback, which is unreliable for the private-use codepoints the
    // Material Design icons live in.
    readonly property string bodyFont: Settings.font
    readonly property string glyphFont: "Symbols Nerd Font"
    // A monospace face for the one thing on the shell that is genuinely code:
    // package names and file contents. It used to set every readout too — the
    // calendar, the timers, the song times — because proportional digits make
    // a changing number jitter. Inter carries tabular figures of its own, so
    // those are Inter now (see `figures`), and the shell is one typeface.
    readonly property string monoFont: Settings.monoFont
    // OpenType features every label on the shell is set with. Tabular figures:
    // each digit the same width, so a clock or a countdown holds still as it
    // counts and a column of numbers lines up without a second face.
    readonly property var figures: ({
            "tnum": 1
        })
    readonly property int bodyWeight: Font.Medium // style.css font-weight: 500

    // --- colours -------------------------------------------------------------
    // Text and glyphs, in three steps of label: primary for what
    // is read, secondary for what is read after it, tertiary for what is only
    // there. All
    // white at an alpha rather than greys, so they sit on any wallpaper the
    // material lets through. Primary is short of full white on purpose — on
    // a bright wallpaper pure white glares, and 0.85 is where the system
    // draws its own labels.
    readonly property color label: Qt.rgba(1, 1, 1, 0.85)
    readonly property color label2: Qt.rgba(1, 1, 1, 0.55)
    readonly property color label3: Qt.rgba(1, 1, 1, 0.25)
    readonly property color fg: label

    // The ink of anything on the bar you can click (inkLit), lifted most of
    // the way to white. It used to rest a step dimmer and come up under the
    // pointer; now it is always up, and the glass answers the pointer instead.
    // Glyphs use full opacity; text keeps its label hierarchy. A held press
    // takes the pressed item's ink the rest of the way, to plain white, for
    // as long as its glass is lit (GlassPress writes the two below), and a
    // text module's for as long as its popup is open.
    property Item pressedInk: null
    property real pressedLift: 0
    function barInk(item, color, opaque = false) {
        let lift = 0;
        for (let p = item; p; p = p.parent) {
            // Read only on the pressed item's own path, so a press re-runs
            // the colours it lifts and no others.
            if (p === pressedInk)
                lift = pressedLift;
            if (!p.inkLit)
                continue;
            if (color.a === 0)
                return color;
            // A text module keeps it while its popup is open (BarItem.openLift).
            lift = Math.max(lift, p.openLift ?? 0);
            const k = 0.65 + 0.35 * lift;
            return Qt.rgba(color.r + (1 - color.r) * k,
                color.g + (1 - color.g) * k,
                color.b + (1 - color.b) * k,
                opaque ? 1 : color.a + (1 - color.a) * (0.8 + 0.2 * lift));
        }
        return color;
    }
    // A pill's fill: half black, and what the clear glass lays over the
    // wallpaper it draws (glassTint), rather than the near-opaque grey GTK
    // gave the bar. popupBg below is the popups' own. The fill has to stay
    // above the 0.3 alpha that hypr/dewdrop.lua's layer rule ignores, or the
    // compositor stops blurring what is behind it — that threshold is also
    // what keeps the gaps between the pills unblurred, so this is the one
    // number both ends depend on.
    readonly property color barBg: reduceTransparency ? Qt.rgba(frost.r, frost.g, frost.b, darkened(frost.a)) : Qt.rgba(tint.r, tint.g, tint.b, darkened(0.35))
    // Pill Darkness (Settings): takes each of the pills' alphas the given
    // share of the way to opaque, so 0 is the glass above and 1 is the
    // tint made solid. The fill, the clear glass's tint and the frost all
    // follow it; the popups do not.
    readonly property real pillDarkness: Settings.pillDarkness ?? 0
    function darkened(alpha: real): real {
        return alpha + (1 - alpha) * pillDarkness;
    }
    // What hangs off the bar — tooltips, popups, menus and the launcher — is
    // frosted glass rather than the bar's clear glass: a thin
    // fill at little more than the 0.3 the blur rule ignores, so most of what
    // it shows is Hyprland's heavy blur, and a bright patch behind it comes
    // through as a glow. The blur is what keeps a window's text from showing
    // through, not the fill.
    //
    // Dark enough that it holds about level over a dark window and pulls
    // anything bright down, so the white labels on it keep their contrast
    // whatever it opens over. Half the tint's saturation, so it reads as frost
    // with a cast of the wallpaper rather than as a coloured sheet.
    readonly property color popupBg: reduceTransparency ? frost : Qt.hsla(Math.max(0, tint.hslHue), tint.hslSaturation / 2, 0.12, 0.36)

    // Reduce transparency (Settings): thick frost for the pills and the popups
    // alike. The frost's own colour at 0.58 over Hyprland's blur, so what is
    // behind a surface comes through as soft colour and never as shapes.
    // Liquid.qml stops drawing the wallpaper into the glass and drops the
    // sheen, leaving only the rim lit along the top edge. `solid` is the same
    // colour made opaque, for what must not let anything through at all.
    readonly property bool reduceTransparency: Settings.reduceTransparency
    readonly property color frost: Qt.hsla(Math.max(0, tint.hslHue), tint.hslSaturation / 2, 0.12, 0.58)
    readonly property color solid: Qt.hsla(Math.max(0, tint.hslHue), tint.hslSaturation / 2, 0.12, 1)

    // popupBg over something bright, for a box that knows what it is opening
    // over (components/BackdropProbe.qml), and popupBg itself for one that
    // does not know yet (-1). Over white, 0.36 of a dark fill
    // comes out a light grey, and `label` on that is white on grey. The fill
    // is thickened until what shows through lands at frostCeiling on
    // average, where `label` holds about 6.5:1 and `label2` about 4:1; a
    // brighter patch behind comes through lighter, and the glass stays glass
    // rather than going to a dark slab over a bright wallpaper. Behind
    // anything at or under that it is popupBg exactly, so a dark window gets
    // the same glass as ever. Never past 0.85, so it stays frost and never
    // goes solid.
    readonly property real frostCeiling: 0.3
    function frostOver(luma) {
        const c = popupBg;
        const own = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
        if (luma <= frostCeiling)
            return c;
        const a = (luma - frostCeiling) / (luma - own);
        return Qt.rgba(c.r, c.g, c.b, Math.min(0.85, Math.max(c.a, a)));
    }

    // What "black" means for the two above. It is black until the wallpaper
    // service says otherwise, and then it is the wallpaper's own colour taken
    // down to a near-black of the same hue — the material tinted towards what
    // is behind it, the way vibrancy and Mica are. Set from outside (see
    // services/Wallpaper.qml), which is why it is the one property here that
    // is not readonly.
    property color tint: "black"
    // What the pills are laid over, as one colour: the wallpaper's average,
    // from the same place and for the same reason as tint.
    property color backdrop: "black"
    // Every hairline the shell draws: around a pill, around a popup, across a
    // popup between its sections. One colour because they are one thing. White
    // at a whisper rather than a grey — a grey at a tenth on a half-black
    // surface was there in the file and nowhere on the screen.
    readonly property color stroke: Qt.rgba(1, 1, 1, 0.09)

    // The edge of a surface, as opposed to a line across one. A flat hairline
    // at `stroke` vanished over the wallpaper, and over a dark window a popup
    // was a black box on black with nothing to say where it ended. This is
    // glass's answer: a rim lit from above, bright along the top edge and
    // fading to almost nothing by the bottom one. See components/Rim.qml.
    readonly property color rimTop: Qt.rgba(1, 1, 1, 0.2)
    readonly property color rimBottom: Qt.rgba(1, 1, 1, 0.03)
    // A touch under the popups' rim: a pill sits on the wallpaper rather than
    // over a window, and needs less edge to read as one.
    readonly property color pillRimTop: Qt.rgba(1, 1, 1, 0.15)

    // Wide satin border light shared by pills and workspace glass.
    readonly property vector4d pillSheen: Qt.vector4d(-0.707, -0.707, 0.10, 0.075)

    // The clock's glass over an image wallpaper: clear rather than frosted,
    // drawing the wallpaper itself (Liquid.backdrop, shaders/liquid.frag).
    // At the edge it looks glassBend pixels further in, the way the rim of a
    // lens pulls what is under it towards the middle. The edge is a rounded
    // bevel, so the bend is near nothing for most of the way in and piles up
    // over the last few pixels before the rim; glassBendDepth is where it
    // starts, the pill's whole half-height, since the bevel is flat by the
    // middle and the bends from the top and bottom never meet there. Round
    // the ends, which curve both ways, it bends glassCapBend times as much
    // again, and the rim is brightened by up to glassGlow where it bends.
    // Red bends glassDispersion less and blue as much more, so the edge
    // fringes with colour, faintly: at 0.3 the round ends wore a rainbow,
    // where glass should show next to none. A touch of blur and a lift in colour, then
    // barBg's near-black laid over it at glassTint so labels still read.
    readonly property real glassBend: 14
    readonly property real glassBendDepth: pillRadius
    readonly property real glassCapBend: 1.2
    readonly property real glassGlow: 0.2
    readonly property real glassDispersion: 0.08
    readonly property real glassSoften: 1.5
    readonly property real glassSaturation: 1.5
    readonly property real glassTint: darkened(0.3)
    // The pointer's light on the glass (GlassLight): a glow glassHoverSpread
    // across under the pointer, at glassHover's strength. Kept to a breath:
    // the glass warms where the pointer is, it does not shine.
    readonly property real glassHover: 0.25
    readonly property real glassHoverSpread: 44

    // The soft shadow under everything that floats over a window: popups and
    // the launcher. Not the pills, which sit on the wallpaper
    // rather than over anything. Kept under the 0.2 alpha the compositor's
    // popup blur ignores, so the blur stops at the box and not at the edge of
    // its shadow.
    readonly property color shadow: Qt.rgba(0, 0, 0, 0.18)
    readonly property int shadowBlur: 16
    readonly property int shadowY: 4
    // How much room a popup's window keeps round its box for the shadow to
    // fall into: the blur's reach plus the drop.
    readonly property int shadowPad: shadowBlur + shadowY
    // The row the pointer is on, or the one the keys have reached: a rounded
    // fill inset from the edges of whatever it sits in (selectionInset,
    // selectionRadius), never edge to edge and never with a rule beside it.
    // Lighter than the surface rather than darker, which is the way round
    // that reads on a dark material.
    readonly property color selection: Qt.rgba(1, 1, 1, 0.12)
    // One step past it: a toggle that is on, or the pointer on a button that
    // already sits on a selection fill (the notification centre's).
    readonly property color selectionStrong: Qt.rgba(1, 1, 1, 0.2)
    // And one past that: the pointer on something already lit.
    readonly property color selectionLifted: Qt.rgba(1, 1, 1, 0.28)
    // The workspace mark while a press is held on the strip: the glass lifts
    // towards the pointer, and a lifted piece of glass catches more light.
    readonly property color markLifted: Qt.rgba(1, 1, 1, 0.28)
    // The mark's own edge. It is glass laid on the pill's glass, and without
    // a rim of its own it read as a stain in the pill rather than a piece on
    // it. A step brighter along the top than the pill's rim, so the two lines
    // read as two surfaces rather than one line drawn twice.
    readonly property color markRimTop: Qt.rgba(1, 1, 1, 0.25)

    // The way from one colour to another, `t` of it along.
    function mix(from, to, t) {
        return Qt.rgba(from.r + (to.r - from.r) * t, from.g + (to.g - from.g) * t, from.b + (to.b - from.b) * t, from.a + (to.a - from.a) * t);
    }

    // A colour's distance from its own grey scaled by `s`: under 1 towards
    // the grey, over 1 away from it.
    function saturate(c, s) {
        const luma = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
        const lift = v => Math.min(1, Math.max(0, luma + (v - luma) * s));
        return Qt.rgba(lift(c.r), lift(c.g), lift(c.b), c.a);
    }

    // Outlines round a thing you can pick — the wallpaper thumbnails and the
    // colour swatch: none, or `outline`, at rest, `outlineHover` under the
    // pointer, and `fg` once it is the one on screen.
    readonly property color outline: Qt.rgba(1, 1, 1, 0.3)
    readonly property color outlineHover: Qt.rgba(1, 1, 1, 0.5)

    // The empty frame a picture is drawn into, there whether or not the
    // picture is: album art, a folder's cover.
    readonly property color well: Qt.rgba(1, 1, 1, 0.06)
    // The dark fade laid over the foot of a picture so controls read on it.
    readonly property color scrim: Qt.rgba(0, 0, 0, 0.72)

    // The empty part of a readout bar (the system popup's meters and cores),
    // quiet enough that an empty one is not a bright line, and of a slider,
    // which is a control and a step brighter.
    readonly property color meterTrack: Qt.rgba(1, 1, 1, 0.12)
    readonly property color sliderTrack: Qt.rgba(1, 1, 1, 0.2)
    // A switch's knob off, on the bare track. On the lit track it turns to
    // `solid`, the glass's own near-black.
    readonly property color switchKnob: "white"
    // A slider's knob is `fg` with a dark edge. On a gradient track it crosses
    // white, yellow and black, so there the edge is darker still.
    readonly property color knobEdge: Qt.rgba(0, 0, 0, 0.35)
    readonly property color markerEdge: Qt.rgba(0, 0, 0, 0.7)

    // A handle on other things rather than a thing (the drawer's chevron):
    // fainter than the glyphs it opens onto, so it does not read as a status.
    readonly property color handle: Qt.rgba(1, 1, 1, 0.4)

    // A row that is not the selected one carries its text one step down the
    // label scale; the selected one comes up to primary. That is the whole
    // of how a menu says which row it means, beyond the fill under it.
    readonly property color menuText: label2
    readonly property color menuSelectionText: label

    // A solid disc of the pill's own glass with a little white over it, for
    // the marks that keep a disc of their own: the pin on a pinned module
    // (with the workspace mark's rim) and the count on a notification card.
    // A count on the bar has none; it stands on the pill through a gap cut
    // in its icon (Badge.clear). Outside a pill, the wallpaper's average.
    function badgeBg(item) {
        let ground = mix(backdrop, tint, barBg.a);
        for (let p = item; p; p = p.parent) {
            if (p.surface !== undefined) {
                ground = p.surface;
                break;
            }
        }
        return mix(saturate(ground, badgeSaturation), Qt.rgba(1, 1, 1, 1), badgeLift);
    }
    // A badge over a red wallpaper went red, and red on a count reads as an
    // alert. Taking some of the colour out keeps it the wallpaper's without
    // letting it say more than the number does.
    readonly property real badgeSaturation: 0.85
    // The white that sets the disc off its pill. At the workspace mark's 0.2
    // it washed the badge out to a grey and the white number sank into it;
    // the rim already draws the edge, so a tenth is enough.
    readonly property real badgeLift: 0.1

    // What the clear glass makes of a colour behind it, the way liquid.frag
    // does it: saturation raised by glassSaturation, then the tint laid over
    // at glassTint. Under Reduce transparency it is the frost instead: the
    // colour laid under frost's own at the pills' alpha.
    function glassOver(c) {
        if (reduceTransparency)
            return mix(Qt.rgba(c.r, c.g, c.b, 1), Qt.rgba(frost.r, frost.g, frost.b, 1), barBg.a);
        return mix(saturate(Qt.rgba(c.r, c.g, c.b, 1), glassSaturation), tint, glassTint);
    }
    readonly property color badgeFg: "white"

    readonly property color warn: "#ff88aa"
    // A check's answer, as a password field takes it: failure is warn itself,
    // success a green at its pastel weight so the two read as a pair.
    readonly property color success: "#85e0ab"
    readonly property color failure: warn
    readonly property color releaseWarning: "#ffd60a"
    // Something is listening or watching (modules/Recording.qml): the
    // system red of a recording dot, rather than warn's pink,
    // which says "look at this" and not "this is on".
    readonly property color recording: "#ff453a"

    // The dot at the head of a task row, which is how the list says when
    // something is due without spending a column on saying it. Three steps and
    // no more: a scale finer than "late / now / not yet" is one nobody reads
    // off a four-pixel dot, and the date is written beside it for anything
    // further out than tomorrow.
    //
    // Late reuses the bar's one warm colour rather than introducing a red of
    // its own — there is already exactly one thing on this desktop that means
    // "look at this", and a second one only makes both quieter. Today is the
    // same hue pulled towards amber so the two read as a scale rather than as
    // two unrelated marks, and everything else is the text colour at the
    // opacity a dot needs to be a dot rather than a bullet point.
    readonly property color taskLate: warn
    readonly property color taskToday: "#f0c489"
    readonly property color taskSoon: Qt.rgba(1, 1, 1, 0.45)
    readonly property color taskUndated: Qt.rgba(1, 1, 1, 0.22)

    readonly property color textSelection: selection

    // Today is a filled disc with its numeral and dot in black.
    readonly property color calToday: label
    readonly property color calTodayText: "black"

    // The disc with a sender's initials at the head of a mail row, one of
    // these picked by the address so the same sender always wears the same
    // one. Muted and all at the same lightness, so no sender shouts and the
    // white initials read on every one.
    readonly property var monogramTones: ["#5e7896", "#7a6a96", "#94677c", "#94785e", "#5e8a74", "#5e8a91", "#8a8257", "#6f7680"]

    // --- opacity -------------------------------------------------------------
    readonly property real dimOpacity: 1   // Status changes keep bar icons fully opaque.
    readonly property int moduleEnterMs: 200
    readonly property int moduleExitMs: 220
    readonly property int moduleOpenMs: 240
    readonly property int moduleCloseMs: 200
    // Keep the icon legible through the shrink; fade only in the last part.
    function moduleOpacity(progress: real): real {
        return Math.min(1, progress / 0.55);
    }
    function moduleScale(progress: real): real {
        return 0.8 + 0.2 * progress;
    }
    // A module coming and going in place (BarItem.inPlace) moves as SF
    // Symbols' Appear Up and Disappear Down: it sinks this far as it shrinks
    // and fades, before its gap closes on the smooth spring, and rises the
    // same way once the gap is most of the way open, this long after it
    // starts opening.
    readonly property real moduleSink: 4
    readonly property int moduleRiseMs: 100
    // An app in a workspace comes and goes: it grows in where it will
    // stand, and leaves by fading and shrinking where it stands, quicker than
    // it came, while the gap opens or closes round it on the smooth spring,
    // which never runs past. In-place modules shrink as far.
    readonly property int moduleRetireMs: 150
    function moduleRetireScale(progress: real): real {
        return 0.7 + 0.3 * progress;
    }
    readonly property int fadeMs: 200         // transition: 0.2s ease-in-out
    // How long the pointer rests on a module before its dot opens into the
    // count (Badge): long enough that a pass along the bar opens nothing,
    // short enough that a look at one reads as an answer.
    readonly property int badgePeekMs: 150
    // A slash drawing across a glyph, or back off it (Glyph.strike), on
    // UIKit's ease-in-out: it leaves the corner gently and settles the
    // same way, where a spring shot across in a tenth of a second and read
    // as a snap rather than a stroke. SF Symbols' draws run about this long.
    readonly property int slashMs: 400
    // UIKit's .easeInOut, cubic-bezier(0.42, 0, 0.58, 1), as
    // Easing.BezierSpline takes it.
    readonly property var easeInOut: [0.42, 0, 0.58, 1, 1, 1]

    // The bar materializing as the shell starts (Bar.materialized). Longer
    // than a fade: the glass's refraction comes up behind the fade, and at
    // a fifth of a second the two read as one blink.
    readonly property int materializeMs: 340
    // How long it waits for the wallpaper behind it before coming up anyway.
    readonly property int materializeWaitMs: 1500

    // The left pill coming and going as a bubble (Workspaces.pop) on the
    // bouncy spring, whose overshoot the drawing scales down; then the burst,
    // quicker than it came.
    readonly property int popOutMs: 140

    // Workspace icon fades and group folding keep pace with the selection spring.
    readonly property int markMs: 220

    // Workspace artwork outside the mark rests at 66% opacity: its
    // letters and icons, not their counts, so a number stays as legible as
    // it was.
    readonly property real restOpacity: 0.66

    // Something folding into or out of place in a popup or a pill: a message
    // in the mail popup, the music pill's parts. Longer than a fade, because
    // it moves what is beside it, and a fifth of a second of that read as a
    // jump rather than as a thing growing.
    //
    // Eased in and out, unlike the reveals, which ease out. A reveal is a box
    // arriving and should be there at once; this is an edge travelling, and
    // an ease-out puts most of that travel in the first few frames — which,
    // with the contents fading over the same frames, read as them going and
    // then the box snapping shut after them.
    readonly property int foldMs: 360

    // The drawer folds on the bouncy spring: its modules land first, then
    // the glass settles (Pill.stretch). When the spring first reaches its
    // target, which the chevron's turn waits for, and which a quick press on
    // the glass is held down for (GlassPress.minHold).
    readonly property int foldLandMs: 192
    // Before the drawer folds, the glass winds up the other way by this
    // much, in pixels, and lets go into the spring (Drawer.windup): drawn in
    // past shut before opening, out before shutting. Small beside the
    // pixels the spring runs past by, and quick, so it reads as the glass
    // loading up rather than as a false start.
    readonly property real windup: 5
    readonly property int windupMs: 110
    // How long after the bar starts the drawer folds without the spring
    // (BarItem): long enough for its modules' services to answer, which
    // took under a second for the update checks (measured, 2026-09-30).
    readonly property int startMs: 2000

    // The drawer's chevron turning over once the fold has come to rest: a
    // half turn of a few pixels of ink, which wants to be quick to read as the
    // handle answering rather than as a second thing moving.
    readonly property int turnMs: 240

    // The refresh arrows' one turn when a fetch is asked for (PopupButton.spin):
    // slow enough to read as the arrows going round once, done well before
    // a healthy fetch's check mark lands.
    readonly property int spinMs: 600

    // A pill beside the clock being drawn into its neighbour, or coming back
    // out (Bar.drop). Longer than a fold: it is three moves in a row, the
    // contents going, the pill rounding up and the drop travelling in, and
    // each of them needs time enough to read as a move of its own.
    readonly property int dropMs: 650

    // Every spring in the shell is one of three, named as SwiftUI names its
    // presets, in the terms Qt's SpringAnimation takes. Figures are for Qt's
    // 16 ms step from rest:
    //
    //   smooth  never runs past; 90% of the way at 176 ms. Selections that
    //           slide or step (the workspace and key marks, switch knobs,
    //           segments), gaps opening in place, a popup's width.
    //   snappy  2.9% past, 90% at 112 ms: something pressed or held letting
    //           go, a popup's height running a touch past its width, a
    //           slider's bead.
    //   bouncy  the liquid's: 10.5% past, 90% at 160 ms, on its target
    //           first at 192 ms (foldLandMs). The drawer, the left pill's
    //           bubble, a workspace going away, a press on the glass, a
    //           swiped row springing back.
    //
    // Calmed 2026-12-02 from 144 ms, 5.6% at 96 ms and 17% at 128 ms: a
    // quarter slower and about half the overshoot, nearer SwiftUI's own
    // presets without going all the way to their half second.
    readonly property var smooth: ({ spring: 5, damping: 0.46 })
    readonly property var snappy: ({ spring: 7, damping: 0.44 })
    readonly property var bouncy: ({ spring: 3, damping: 0.24 })

    // Figures rolling to their next value (RollingText): half a
    // second, which the roll runs 1.45 times over while its spring settles
    // — 725 ms, inside the second before the timer's next figure.
    readonly property int rollMs: 500
    // An icon turning into its near twin (the box opening, the bulb
    // lighting) dissolves in place instead (RollingGlyph.twins): the
    // new face comes up over the first half, the old one goes over the
    // second, so the strokes they share hold still and only the part
    // that differs changes.
    readonly property int twinMs: 300

    // How long the launcher takes to open out from its centre line, and to
    // fold back into it. Shorter than fadeMs on purpose: this animation is in
    // the way of the thing that was asked for, and a fifth of a second of shutter before the first keystroke can land reads as the
    // launcher being slow to come up rather than as it arriving.
    readonly property int revealMs: 160
    // A pill turning into its popover (Popup.morphs, Morph.qml): how long the
    // pill takes to gather itself into a drop, which the popover waits out
    // before the drop comes out under it; and how long the popover takes
    // going back into the drop, which the pill waits out before taking it
    // back.
    readonly property int morphGatherMs: 150
    readonly property int morphCloseMs: 330
    // The launcher's selection sliding from one row to the next. Shorter than
    // the reveal: that one is a box opening and this one is a 28px step, and
    // a step drawn over a tenth of a second is already a long step.
    readonly property int selectMs: 110
    // Each beat of a menu row's blink when it is chosen: out for this long,
    // back for this long, then the menu acts (components/MenuPopup.qml).
    readonly property int blinkMs: 100

    // The attention bounce (components/Bounce.qml). The numbers below are the
    // only ones chosen by hand; every later hop is derived from them, so the
    // bounce obeys one rule rather than a list of tuned offsets.
    //
    // Height the first hop reaches, and the time it spends off the ground.
    readonly property int jumpRise: 7
    readonly property int jumpMs: 280
    // Coefficient of restitution: how much of its height a hop gives back to
    // the next one. Around a third is a tennis ball on concrete — bouncy enough
    // to read as springy, damped enough to settle in three hops rather than
    // drumming. Height falls by this each time; flight time falls by its square
    // root, because time of flight goes with the square root of height.
    readonly property real jumpBounce: 0.33
    // The crouch before the launch. A body that jumps gathers first, and this
    // single pixel of dip is what separates jumping from being flicked upward.
    // It is the one part of this that is animation rather than physics.
    readonly property int jumpCrouch: 1
    readonly property int jumpCrouchMs: 110
    // A click on a workspace's app icon pushes it down by this much for as
    // long as the button is held: the same pixel as the crouch above,
    // gathering under a finger rather than before a jump. Everything else in
    // the bar answers a click through its glass instead (GlassPress), and
    // keeps this as its tap handlers' margin.
    readonly property int pressDip: jumpCrouch
    // One bounce end to end, landing to landing, rest included. Three seconds
    // because that is the interval the alarm beats at (Timers.beatMs), and the
    // timer's icon is meant to hop on the beat rather than beside it.
    readonly property int jumpPeriodMs: 3000

    // --- glyphs --------------------------------------------------------------
    // By codepoint, so nothing is lost to a copy/paste through a non-symbol
    // font.

    // A drawing, by file rather than by name, from the copies in assets/icons/
    // (its README says where each came from), so the config does not
    // depend on an icon theme having them. Glyph draws any entry below that is
    // one of these in place of the font.
    function panel(name) {
        return "file://" + Quickshell.shellPath("assets/icons/" + name + ".svg");
    }

    // A drawing cut out of the icon font itself, in the font's em box: Glyph
    // draws it at the font size rather than at a drawing's, so it stands
    // exactly as big as the glyph it came from.
    function fontCut(name) {
        return panel(name) + "#em";
    }

    // A glyph struck through: the face it strikes, with Glyph drawing the
    // slash over it and cutting a gap clear of the slash's upper side, as
    // the font's *_off drawings have. Drawn rather than taken from the
    // font, so switching it on draws the slash across the face in place
    // (Glyph.strike) instead of trading one icon for another.
    function slashed(face: string): string {
        return "slash:" + face;
    }
    function unslashed(glyph: string): string {
        return glyph.startsWith("slash:") ? glyph.slice(6) : glyph;
    }
    // What the slash draws across, for whether it can draw on in place: the
    // face, or for the Wi-Fi fan every strength of it, so the radio going
    // off dims the arcs where they stand while the slash draws over them.
    function strikeFace(glyph: string): string {
        const face = unslashed(glyph);
        return face.startsWith("wifi:") ? "wifi:" : face;
    }

    // Faces that melt into each other as one solid shape (Glyph.melt): the
    // triangle parts into the two bars, the cross or the arrows bend into
    // the tick. Kept to pairs of one bold shape each; finer drawings (lists,
    // the microphone) break into bits half way.
    readonly property var meltPairs: [[glyph.playing, glyph.paused], [glyph.close, glyph.check], [glyph.refresh, glyph.check]]
    function melts(from: string, to: string): bool {
        return from !== to && meltPairs.some(pair => pair.includes(from) && pair.includes(to));
    }

    readonly property var glyph: ({
        warning: "\u{f002a}",         // nf-md-alert_outline
        info: "\u{f02fd}",            // nf-md-information_outline
        // Drawn in code (SearchMark) rather than nf-md-magnify:
        // that glyph centred on its ink sat the lens a pixel and a half up and
        // left of centre, with the long handle pulling the box the other way.
        // This one's handle is a stub, its ring lands on whole pixels, and
        // its 1.75px stroke stands the weight of the outlined glyphs beside
        // it.
        launcher: "search:",
        // Query-mode icons, separate from the glyphs on result rows and the bar.
        launcherCalc: "\u{f15a6}",    // nf-md-calculator_variant_outline
        launcherWindow: "\u{f10ac}",  // nf-md-dock_window
        launcherMusic: "\u{f075a}",   // nf-md-music
        launcherWeb: "\u{f01e7}",     // nf-md-earth
        launcherPower: "\uf1e6",      // nf-fa-plug
        launcherHelp: "\u{f0625}",    // nf-md-help_circle_outline
        launcherText: "\u{f13b8}",    // nf-md-text_search
        launcherEmoji: "\u{f01f2}",   // nf-md-emoticon_outline
        launcherCommand: "\u{f07b7}", // nf-md-console_line

        // Every glyph here is Material Design, outlined wherever the set has
        // an outline — the bar and the launcher used to mix in Font Awesome
        // and filled shapes, and read as drawn by several hands.
        //
        // The launcher's power rows use drawings with matching thin outlines.
        powerShutdown: panel("system-shutdown"),
        powerReboot: panel("system-reboot"),
        powerSuspend: panel("system-suspend"),
        powerLogout: panel("power-log-out"),
        powerLock: panel("power-lock"),
        powerKill: panel("power-kill"),
        powerConfirm: "\u{f012c}",
        // The lock screen's foot, bolder than the launcher's drawings and
        // drawn from the font, which needs no measuring on a lock surface.
        lockSleep: "\u{f0904}",       // nf-md-power_sleep (a moon)
        lockRestart: "\u{f0709}",     // nf-md-restart
        lockShutDown: "\u{f0425}",    // nf-md-power
        // Launcher rows that are not apps: a detected domain, a clipboard
        // entry, and secured networks.
        web: "\u{f059f}",
        clipboard: "\u{f014c}",
        lock: "\u{f0341}",
        // The lock screen's password field: Return as a button, and Caps
        // Lock on.
        unlock: "\u{f0054}",         // nf-md-arrow_right
        capsLock: "\u{f0636}",       // nf-md-apple_keyboard_shift
        // The / mode's preview panel, for the rows it has no picture to show:
        // a file that is only ever text, and the directories that never will
        // be. See components/FilePreview.qml.
        file: "\u{f0224}",
        folder: "\u{f0256}",

        window: "\u{f4c3}",           // workspace taskbar fallback

        // AntiMicroX in the tray (nf-md-mouse_variant).
        mouseCorded: "\u{f037f}",

        // Caffeine: the outlined cup, struck through while the screen may
        // sleep (nf-md-coffee_outline). The solid cup is the same drawing
        // filled, cut at the coffee's level over the outline (nf-md-coffee).
        idleOn: "\u{f06ca}",
        idleOff: slashed("\u{f06ca}"),
        idleFull: "\u{f0176}",

        nightOn: "\u{f0336}",         // nf-md-lightbulb_outline (dim)
        nightOff: "\u{f06e8}",        // nf-md-lightbulb_on_outline (lit)

        cpu: "\u{f0ee0}",
        gpu: "\u{f0fb3}",
        ram: "\u{f035b}",
        disk: "\u{f02ca}",

        update: "\u{f03d7}",           // nf-md-package_variant_closed
        upToDate: "\u{f03d6}",         // nf-md-package_variant (open)
        feeds: "\u{f1004}",          // nf-md-newspaper_variant_outline
        // A story's discussion, and the feeds popup's "Mark All Seen".
        comments: "\u{f0182}",       // nf-md-comment_outline
        checkAll: "\u{f012d}",       // nf-md-check_all
        refresh: "\u{f0450}",        // nf-md-refresh
        // The popups' header controls, each with its mark beside its word.
        download: "\u{f01da}",       // nf-md-download, the upgrade
        feelsLike: "\u{f050f}",      // nf-md-thermometer
        location: "\u{f07d9}",       // nf-md-map_marker_outline
        clearAll: "\u{f039f}",       // nf-md-notification_clear_all
        reconnect: "\u{f0342}",      // nf-md-login
        cleanup: "\u{f00e2}",        // nf-md-broom

        // The network module (it began as the tray's stand-in for nm-applet,
        // whose theme art is a filled cone with a padlock welded onto it, a
        // blob beside the outlined glyphs every other module carries). The
        // cable is in the same hand. See services/Network.qml.
        //
        // Drawn in code (WifiMark): a dot and three thin arcs about it,
        // lit from the dot up with the rest left faint, the way the volume
        // speaker's waves light (VolumeMark), so every step stands the same size. The
        // font's cone it replaces filled solid as the signal rose. Five
        // because nm-applet quantised the signal to five buckets, and
        // Network.bars still does — the bar has the steps it has, not the ones
        // a percentage would suggest. wifiStrength[0] keeps the dot lit even
        // without signal; the arcs light as the signal rises.
        wifiStrength: [0, 1, 2, 3, 4].map(n => "wifi:" + n),
        // The dot and arcs are all faint when the Wi-Fi radio is disabled,
        // and struck through.
        wifiOff: slashed("wifi:off"),
        wired: "\u{f0200}",
        // A VPN app's tray icon, whose own art is anything from Mullvad's
        // solid padlock filling its box to a logo. The same outlined hand as
        // the cone: shut while the tunnel is up, the shackle swung open
        // otherwise (nf-md-lock_outline, nf-md-lock_open_variant_outline).
        vpn: "\u{f0341}",
        vpnOff: "\u{f0fc7}",
        // The Bluetooth module, in place of blueman's theme drawing: a thin
        // rune in the theme's own blue, narrow enough to read a size down once
        // scaled to the row. Struck through when disabled, and with a dot
        // either side while a device is connected, as the menu bar's rune
        // once had (nf-md-bluetooth, nf-md-bluetooth_connect).
        bluetooth: "\u{f00af}",
        bluetoothOff: slashed("\u{f00af}"),
        bluetoothConnected: "\u{f00b1}",
        // The drives module: a simple USB symbol and an outlined eject
        // for safe removal (nf-md-usb, nf-md-eject_outline).
        drive: "\u{f0553}",
        eject: "\u{f0b91}",

        // The energy module: the laptop's battery in tenths, index 0 empty
        // to 10 full (nf-md-battery_outline, _10.._90, nf-md-battery), the
        // same with a bolt beside it on the adapter (nf-md-battery_charging_*),
        // and a plug on a machine without one (nf-md-power_plug_outline).
        battery: ["\u{f008e}", "\u{f007a}", "\u{f007b}", "\u{f007c}", "\u{f007d}", "\u{f007e}",
            "\u{f007f}", "\u{f0080}", "\u{f0081}", "\u{f0082}", "\u{f0079}"],
        batteryCharging: ["\u{f089f}", "\u{f089c}", "\u{f0086}", "\u{f0087}", "\u{f0088}", "\u{f089d}",
            "\u{f0089}", "\u{f089e}", "\u{f008a}", "\u{f008b}", "\u{f0085}"],
        plug: "\u{f1425}",

        // The timer module. A countdown and an alarm are the same machine
        // pointed at different things — a span versus an instant — so they are
        // one family of outlined clocks rather than a stopwatch beside a bell.
        // The ringing one is the same face with a mark on it: at bar size a
        // separate "it went off" icon reads as a different module appearing.
        timer: "\u{f051b}",           // nf-md-timer_outline
        calendar: "\u{f00ed}",        // nf-md-calendar
        weather: "\u{f0599}",         // nf-md-weather_sunny
        timerPaused: "\u{f1adf}",     // nf-md-timer_pause_outline
        timerRing: "\u{f1acd}",       // nf-md-timer_alert_outline
        alarm: "\u{f0020}",           // nf-md-alarm
        // A pinned city's row on the world map: the sun up there, or not.
        daytime: "\u{f0599}",         // nf-md-weather_sunny
        nighttime: "\u{f0594}",       // nf-md-weather_night
        // The time module, on the settings page.
        clock: "\u{f0150}",           // nf-md-clock_outline
        // The world map moved off the present and back to it.
        now: "\u{f02da}",             // nf-md-history
        // A calendar event made from the launcher's `,` line.
        event: "\u{f0b67}",           // nf-md-calendar_outline
        // The month view's arrows either side of its month.
        monthBack: "\u{f0141}",       // nf-md-chevron_left
        monthOn: "\u{f0142}",         // nf-md-chevron_right
        // Into an event's call (Meet, Zoom, Teams), from its row. Filled:
        // no outlined camera was found in the installed set.
        join: "\u{f0567}",            // nf-md-video


        // The popups' add button. A bare plus rather than the circled one: it
        // sits at the end of a row the width of a word, and a circle at that
        // size is a ring around two pixels of sign.
        plus: "\u{f0415}",            // nf-md-plus
        minus: "\u{f0374}",           // nf-md-minus

        // Google Tasks: a checklist for the module and an empty circle for
        // each task in its popup.
        tasks: "\u{f0756}",           // nf-md-format_list_checks
        taskOpen: "\u{f0766}",        // nf-md-circle_outline
        undo: "\u{f054c}",            // nf-md-undo
        edit: "\u{f03eb}",            // nf-md-pencil
        copy: "\u{f018f}",            // nf-md-content_copy
        save: "\u{f0193}",            // nf-md-content_save

        // Out to the fuller app: a popup header's way to Network Settings,
        // btop or Gmail, and the open mail's thread in Gmail.
        openApp: "\u{f005c}",          // nf-md-arrow_top_right

        // A mail row's three verbs: archive, mark read (the envelope
        // opened) and star, outlined until it is starred.
        mailArchive: "\u{f125a}",      // nf-md-archive_arrow_down_outline
        mailRead: "\u{f05ef}",         // nf-md-email_open_outline
        mailUnread: "\u{f01f0}",       // nf-md-email_outline
        // A starred mail in the launcher's search, which is why it is on top.
        mailStarred: "\u{f04d2}",      // nf-md-star_outline
        mailStar: "\u{f04ce}",         // nf-md-star
        // The open mail's foot: leave a mailing list, and a file it carries.
        mailUnsubscribe: "\u{f0ee6}",  // nf-md-email_minus_outline
        attachment: "\u{f03e2}",       // nf-md-paperclip

        // One bell whatever the count: the badge carries the number. The
        // same bell ringing, a moment as one comes in, and asleep under Do
        // Not Disturb; near twins, so each dissolves into the next
        // (nf-md-bell_outline, _ring_outline, _sleep_outline).
        notif: "\u{f009c}",
        notifRing: "\u{f009f}",
        notifSleep: "\u{f0a93}",
        close: "\u{f0156}",          // nf-md-close
        clearField: "\u{f0159}",     // nf-md-close_circle, a search field's clear button
        check: "\u{f012c}",          // nf-md-check, the one in use in a list
        popUp: "\u{f054f}",          // nf-md-unfold_more_horizontal, a pop-up button's chevrons

        // One speaker for every output (see services/Audio.qml), drawn in
        // code (VolumeMark) after nf-md-volume_high so each wave can take its
        // own opacity: empty is both waves at .25, then the inner one comes up
        // through .5 and .75 to full, then the outer one. Muted strikes the
        // level through (Audio.level), so muting draws only the slash.
        vol: [0, 1, 2, 3, 4, 5, 6].map(n => "volume:" + n),
        // No output to play through reads as a struck-out speaker too, not
        // the struck-out note it used to be.
        audioOff: slashed("volume:6"),
        // The input's row in the sound popup, and its mute.
        mic: "\u{f036e}",            // nf-md-microphone_outline
        micMuted: slashed("\u{f036e}"),
        screenShare: "\u{f1483}",    // nf-md-monitor_share

        playing: "\u{f040a}",
        equalizer: fontCut("equalizer"),
        equalizerReset: "\u{f0459}", // nf-md-replay
        paused: "\u{f03e4}",
        stopped: "\u{f04db}",
        // The ones with the bar against them: these move to the track either
        // side rather than running the current one backwards or forwards, and
        // the bar is the difference between the two.
        mediaPrev: "\u{f04ae}",
        mediaNext: "\u{f04ad}",
        // One control cycling off → all → one, so the three states are one
        // family (nf-md-repeat, _repeat_once), off being all struck through.
        // Their white outlines keep the thin strokes bright at popup size.
        repeatOff: slashed(fontCut("repeat-all")),
        repeatAll: fontCut("repeat-all"),
        repeatOne: fontCut("repeat-one"),
        // Separate shuffle shapes keep its state readable at the same brightness.
        randomOn: "\u{f049f}",       // nf-md-shuffle_variant
        randomOff: fontCut("shuffle-off"),

        // Remove a song from the queue (nf-md-close).
        queueRemove: "\u{f0156}",

        // The four kinds of thing in the library the launcher's # mode ranks,
        // so a row says what it is without spending a word on it: a person
        // with a note against them, a record, a note, a list with a note
        // (nf-md-account_music, _album, _music_note, _playlist_music).
        artist: "\u{f0803}",
        album: "\u{f0025}",
        track: "\u{f0387}",
        playlist: "\u{f0cb8}",

        // What can be done to a stored playlist: put it after what is already
        // there, put it on instead, or throw it away. All three are the
        // playlist glyph above with a mark on them, so they read as one family
        // (nf-md-playlist_plus, _playlist_play, _playlist_remove).
        playlistAppend: "\u{f0412}",
        playlistLoad: "\u{f0411}",
        playlistRemove: "\u{f0413}",

        // Which way the popup's playlist section is folded (nf-md-chevron_*).
        sectionOpen: "\u{f0140}",
        sectionShut: "\u{f0142}",

        // The mark on a module pinned out of the drawer (nf-md-pin). The
        // drawer's own chevron is drawn rather than a glyph (Drawer.qml).
        pin: "\u{f0403}",

        // The settings window: its own module, each popup's way in to its
        // section (SettingsGear), and the right pill's rows for the modules
        // that draw something other than one fixed glyph.
        settings: "\u{f425}",         // nf-oct-tools
        keyboard: "\u{f097b}",       // nf-md-keyboard_outline
        tray: "\u{f1294}",           // nf-md-tray
        gauge: "\u{f029a}"           // nf-md-gauge
    })
}
