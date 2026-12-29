.pragma library

// Every decision the shared weather source makes about a request: which view is
// attached, what an XmlListModel is allowed to read, and what that URL looks
// like.
//
// The source itself (qml/helpers/WeatherSource.qml) owns the two models and the
// subscription; it is QML, and no device reaches QML logic before runtime: CI
// only compiles it (AGENTS.md). Keeping the rules here costs nothing at runtime
// and lets tools/tests/run.mjs assert them, in particular the one that decides
// whether the launcher touches the network at all.
//
// The URL rule is not a reformulation: `endpoint` is the string the widget built
// inline since the weather existed, character for character, and
// `tools/tests/weatherrules.test.mjs` asserts it against the old expression
// over a matrix of cities, units and languages. Changing it here changes what
// OpenWeatherMap receives on every installation.

// The two endpoints of the weather service take the same query: city, unit,
// two-letter language, XML output, and the application key. `kind` is "weather"
// for the current conditions, "forecast" for the three-day outlook.
//
// Nothing here encodes or validates anything: the city is sent as the user
// typed it, exactly as before, and the key is handed in already decrypted by the
// caller (`launchermodular.secretValue`). The source never sees the ciphertext.
function endpoint(kind, city, unitsFormat, lang, key) {
    return "https://api.openweathermap.org/data/2.5/" + kind
            + "?q=" + city + unitsFormat
            + "&lang=" + lang + "&mode=xml&appid=" + key
}

// Two-letter language tag out of a locale name: "fr_FR" to "fr", "en_US" to
// "en". The service knows only the short tags, and an unknown one silently
// returns English, so a locale with no underscore has nothing to cut.
function language(localeName) {
    return localeName.split("_")[0]
}

// What an XmlListModel of the source may read.
//
// `attached` is the guard that matters: the models now live outside the widget,
// so without it an installation that shows no weather at all would query the
// service on every launch. `ready` is the defer that keeps the first request off
// the first frame (a model starts downloading as soon as it gets a source).
// `configured` is a city and a key; without them, the guided tour reads a
// bundled sample and anybody else reads nothing — the prompt on the widget, not
// a request.
function modelSource(end, attached, ready, configured, demo, sample) {
    if (!attached || !ready)
        return ""
    if (configured)
        return end
    return demo ? sample : ""
}

// Attaching a view returns a NEW list, like every array the launcher hands to a
// binding: pushing in place does not notify anything (AGENTS.md rule 4). A view
// already present is returned unchanged, which is what makes a double attach
// harmless instead of a debt that never gets paid back.
function attachView(views, view) {
    if (!view)
        return views
    for (var i = 0; i < views.length; i++)
        if (views[i] === view)
            return views
    return views.concat([view])
}

// Same rule: the list goes back without that view, and detaching a view that was
// never attached changes nothing.
function detachView(views, view) {
    var rest = []
    for (var i = 0; i < views.length; i++)
        if (views[i] !== view)
            rest.push(views[i])
    return rest
}
