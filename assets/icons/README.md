These drawings are from the WhiteSur icon theme by vinceliuice
(https://github.com/vinceliuice/WhiteSur-icon-theme), licensed GPL-3.0.
Theme.panel() loads them by path for the launcher's power rows.

power-lock.svg, power-kill.svg and power-log-out.svg are our own drawings:
the rounded keyhole (L1), circle close (K6) and person leaving (O3) selected
from the launcher comparison sheet. Their 1-unit outlines match the weight
of the WhiteSur power icons. The launcher uses power-lock.svg separately
from the font glyph used for secured Wi-Fi networks.

steam-tray.svg is panel/22/steam_tray_mono.svg from Themis Icons
(https://github.com/tkutsu/themis-icons), licensed GPL-3.0, redrawn in its
own coordinates with rounded-square rings, whose straight runs land on whole
pixels in the tray's 20px box where the circles smeared.

qbittorrent-tray.svg is our own drawing: a horseshoe magnet, for magnet
links, as a 1px outline on half-pixel lines. Both tray drawings sit in a
20x20 box with ink 12px tall, so the tray draws them 1:1. 13px is too many:
Ink measures a smoothed 4x grab, which adds a sliver above and below, and
the icon gets shrunk to 19px and blurred.

sunshine-tray.svg is our own drawing: a rounded-square sun with eight
rays. Its ink is 11px, centred on a pixel rather than between two, so
the 1px rays land on whole pixels; at 12px every ray split across two.
Themis has the same drawing on its 16-unit grid as apps/sunshine.svg.

antimicrox-tray.svg is our own drawing: a corded mouse, its body a 1px
outline rounded at both ends with only the scroll wheel drawn in, its
cord arching from the top and trailing off right. The body is 7px wide,
so the 1px wheel stands on a pixel column; the ink is 12px tall like the
magnet's.
