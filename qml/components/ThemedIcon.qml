import QtQuick 2.12
import Lomiri.Components 1.3

// An icon of the session's icon theme, with an icon shipped by the launcher
// behind it.
//
// Ubuntu Touch installs the whole Lomiri icon theme, but the launcher also runs
// as a .deb, an AppImage or an RPM on a desktop whose theme may not know a name
// (report of the maintainer on the RPM: the magnifier of the search fields is
// simply missing). An Icon with an unknown name paints nothing and reports
// nothing: the field looks empty. This component asks the theme first, exactly
// as an Icon would, and shows a file of `assets/` when the theme has no answer.
//
// Only a proven miss is replaced. While the answer of the theme is unknown the
// Icon keeps its name, so the normal path is untouched and an icon which exists
// is never swapped for the bundled one.
Icon {
    id: themedIcon

    // Name looked up in the theme, exactly like Icon::name.
    property string themeName: ""

    // File of assets/, without extension, shown when the theme has no such
    // icon. Defaults to the theme name.
    property string fallbackAsset: themeName

    // null as long as the theme has not answered, then true or false.
    property var themeAvailable: null

    // Written from this file, so it stays right whatever the depth of the page
    // which uses the component.
    readonly property url fallbackUrl: fallbackAsset === ""
                                       ? ""
                                       : Qt.resolvedUrl("../../assets/" + fallbackAsset + ".svg")

    name: themeAvailable === false ? "" : themeName

    // The fallback is written by a Binding which only exists while it is
    // needed, instead of a `source:` binding on this Icon. Writing `source`
    // always — even an empty string — replaces the source of the Icon: on the
    // 20.04 toolkit (Lomiri Components 1.3.5012) `source` is an alias of the
    // internal image, whose own binding to "image://theme/<name>" is then gone,
    // so an Icon with a name and an empty source painted nothing. The 24.04
    // toolkit (1.3.5110) reads the name when the source is empty, which is why
    // the same code only lost its icons on 20.04.
    Binding {
        target: themedIcon
        property: "source"
        value: themedIcon.fallbackUrl
        when: themedIcon.themeAvailable === false
    }

    // Another name means another answer: ask again.
    onThemeNameChanged: themeAvailable = null

    // The probe cannot be this Icon: its own source goes through the binding
    // above, so a miss would hide the name before the answer came. A hidden
    // Image asks the theme once, on the loading thread.
    Image {
        id: themeProbe
        visible: false
        asynchronous: true
        source: themedIcon.themeName === "" ? "" : "image://theme/" + themedIcon.themeName
        onStatusChanged: {
            if (status === Image.Ready)
                themedIcon.themeAvailable = true
            else if (status === Image.Error)
                themedIcon.themeAvailable = false
        }
    }
}
