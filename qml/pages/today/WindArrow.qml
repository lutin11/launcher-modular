import QtQuick 2.12
import Lomiri.Components 1.3
import "../../helpers/WeatherRules.js" as WeatherRules

// One arrow for one wind, pointing where the air goes.
//
// Asked on the device on 30 December: « remplacer le texte de la direction du
// vent par des fleches ». The service's code ("SW", "WSW") is three letters in a
// narrow column, and reading it means translating it; an arrow is read at a
// glance.
//
// It is drawn with Rectangles — not a character, not an SVG file, not a Canvas:
//
//   - a glyph ("\u2191") would depend on a font holding that codepoint on both
//     targets, and nothing here has verified it (AGENTS.md rule 7: no resource
//     added without checking its availability on the target);
//   - a Canvas would be one painting surface per column — 24 of them at the
//     widest slice count — for a figure that is four quads;
//   - an asset file could not follow the theme, and every ink of this page
//     comes from `launchermodular.settings.textColor` (the service's own SVGs
//     carry black ink, which is why the section overlays its icons).
//
// The turn itself is not decided here: `WeatherRules.windArrowRotation` answers
// how far an up-pointing arrow must turn for the compass code the service names
// — and that code is where the wind comes FROM, so the arrow is the bearing
// reversed. Under test in tools/tests/weatherrules.test.mjs. A wind nobody
// reported draws nothing: an absent reading must not point anywhere.
Item {
    id: arrow

    // The compass code of the slice ("N", "SW", ...).
    property string dir: ""
    // The ink of the page, handed in rather than read: this file is used by the
    // three views of the section and holds no setting of its own. The default
    // follows the theme so a caller forgetting the property cannot draw an
    // arrow in a fixed white that disappears on a light background.
    property color ink: launchermodular.settings.textColor

    // Two readings of the same rule, one to turn the arrow and one to decide
    // whether it is drawn at all. null means "the code says nothing".
    readonly property real turn: {
        var deg = WeatherRules.windArrowRotation(dir)
        return deg === null ? 0 : deg
    }
    readonly property bool known: WeatherRules.windArrowRotation(dir) !== null

    width: units.gu(1.3)
    height: units.gu(1.3)
    visible: known
    rotation: turn

    // The tip of the arrow is the middle of the top edge; the shaft runs down
    // from it and the two barbs leave it downwards, so the figure reads as an
    // up-pointing arrow before any rotation.
    Rectangle {
        x: (arrow.width - width) / 2
        y: 0
        width: units.gu(0.16)
        height: arrow.height - units.gu(0.1)
        color: arrow.ink
    }

    Rectangle {
        width: units.gu(0.5)
        height: units.gu(0.16)
        // The pivot is the left edge's middle, placed on the tip: one rotation
        // then swings the barb out of the tip instead of moving the bar.
        transformOrigin: Item.Left
        x: arrow.width / 2
        y: -height / 2
        rotation: 135
        color: arrow.ink
    }

    Rectangle {
        width: units.gu(0.5)
        height: units.gu(0.16)
        transformOrigin: Item.Left
        x: arrow.width / 2
        y: -height / 2
        rotation: 45
        color: arrow.ink
    }
}
