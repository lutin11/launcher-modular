import QtQuick 2.12
import Lomiri.Components 1.3

// "Nothing to show" message of the pages: one sentence centred in the page,
// in the launcher text colour (white on the dark theme), wrapping over
// several lines. Pages set `text` (already translated) and `visible`.
//
// Every page reserves the shared header below Main.qml's header
// (anchors.topMargin: pageHeaderHeight), so centring in the parent centres
// in the area under the header, exactly like the existing messages of Notes
// or TvGuide.
//
// Keep this component free of logic: the visibility stays a binding of the
// page (derived state), so clearing a view can never leave a stale message.
Label {
    anchors.centerIn: parent
    width: parent.width - units.gu(4)
    horizontalAlignment: Text.AlignHCenter
    wrapMode: Text.WordWrap
    color: launchermodular.settings.textColor
}
