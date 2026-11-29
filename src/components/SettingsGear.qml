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

    framed: true
    glyph: Theme.glyph.gear
    name: (root.section || root.page) + " Settings"
    onTapped: {
        OpenPopup.dismiss();
        Preferences.open(root.page, root.section);
    }
}
