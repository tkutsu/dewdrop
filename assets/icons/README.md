These drawings are from the WhiteSur icon theme by vinceliuice
(https://github.com/vinceliuice/WhiteSur-icon-theme), licensed GPL-3.0.
Theme.panel() loads them by path for the launcher's power rows.

power-lock.svg, power-kill.svg and power-log-out.svg are our own drawings:
the rounded keyhole (L1), circle close (K6) and person leaving (O3) selected
from the launcher comparison sheet. Their 1-unit outlines match the weight
of the WhiteSur power icons. The launcher uses power-lock.svg separately
from the font glyph used for secured Wi-Fi networks.

steam-tray.svg is panel/22/steam_tray_mono.svg from Themis Icons
(https://github.com/tkutsu/themis-icons), licensed GPL-3.0, redrawn pixel by
pixel at its own scale with octagonal rings so it stays sharp in the tray's
20px box.

qbittorrent-tray.svg is our own drawing: a horseshoe magnet, for magnet
links, placed pixel by pixel. Both tray drawings are whole-pixel rects in a
20x20 box with ink 12px tall, so the tray draws them 1:1. 13px is too many:
Ink measures a smoothed 4x grab, which adds a sliver above and below, and
the icon gets shrunk to 19px and blurred.
