import QtQuick
import qs.src.core
import qs.src.services

// A popup's way to its own settings: a framed gear just left of the open-app
// button, or at the far right without one. It dismisses the popup and opens
// Settings on `page`, flashing `section` there, or every section of the page
// when it names none. A popup with nothing in Settings has no gear.
PopupButton {
    id: root

    required property string page
    property string section: ""
    // One row of `section` to light alone, by its id.
    property string row: ""

    framed: true
    // The bar's own Settings module's tools, so both read as the one window.
    glyph: Theme.glyph.settings
    // Not "Network Settings": that is the open-app button beside it.
    name: "Open in Settings"
    onTapped: {
        OpenPopup.dismiss();
        Preferences.open(root.page, root.section, root.row);
    }
}
