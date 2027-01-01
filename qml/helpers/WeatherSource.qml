import QtQuick 2.12
import QtQuick.XmlListModel 2.12
import "WeatherRules.js" as WeatherRules

// One OpenWeatherMap fetch for the whole launcher.
//
// The two models used to live inside the weather widget, which meant a second
// view of the weather - the « Aujourd'hui » page - had to own a second pair of
// models and a second subscription. The refresh engine keeps every subscriber of
// a key but wakes only the last one (qml/helpers/DataSync.qml, `subscriber()`),
// so the first of them would simply stop being refreshed, with nothing in the
// log. This item is therefore the single owner: views `attach()` to it, it reads
// the network once, and every attached view reads the same two models.
//
// It is instantiated once by Main.qml and reached through
// `launchermodular.weatherSource`, like the refresh engine and the snapshot
// store: a `pragma Singleton` file could not do that, it cannot see the
// `launchermodular` export (see the note at the top of DataSync.qml).
//
// The guard that matters: an OpenWeatherMap model starts its first request as
// soon as it gets a source. Moved out of the widget and into Main.qml, the
// models would therefore query the service on every launch even with no weather
// on screen. So `source` stays empty while no view is attached, and goes back to
// empty at the last `detach()`. Views pay for what they display, nobody else.
Item {
    id: weatherSource

    // Views read the models; they never build a request of their own.
    readonly property alias current: modelWeather
    readonly property alias forecast: modelWeatherNext

    // The widget used to hold these three itself. Same rules, same values: this
    // item moves the readings, it does not invent any.
    property bool weatherReady: false
    readonly property bool weatherConfigured:
        launchermodular.settings.cityName !== ""
        && launchermodular.settings.apiOpenWeatherMap !== ""

    // The guided tour shows the home page before the user has configured
    // anything. While the tour runs and no city/key is set, the two models read
    // sample files bundled next to the widget icons (plain OpenWeatherMap XML),
    // so the step about the widgets shows a live looking weather instead of the
    // configure prompt. A configured service keeps querying itself, tour or not,
    // and nothing about the demo is stored: leaving the tour brings the prompt
    // back.
    readonly property bool weatherDemo:
        launchermodular.tutorialRequested && !weatherSource.weatherConfigured

    // The delegates spell the city from the settings, empty during the demo.
    readonly property string cityLabel:
        weatherSource.weatherDemo
        ? i18n.tr("Paris") : launchermodular.settings.cityName.split(",")[0]

    // Attached views. The rules themselves are in WeatherRules.js, where
    // tools/tests/run.mjs can reach them: a list, not a counter, because a view
    // that attaches twice must not leave a debt that no `detach()` ever pays
    // back — and the source stops asking the service at the last one.
    property var attachedViews: []
    readonly property bool attached: attachedViews.length > 0

    function attach(view) {
        var before = attachedViews
        attachedViews = WeatherRules.attachView(attachedViews, view)
        if (attachedViews === before) {
            if (DEBUG_MODE && view)
                console.log("WeatherSource: vue deja attachee")
            return
        }
        if (attachedViews.length === 1)
            enroll()
    }

    function detach(view) {
        var rest = WeatherRules.detachView(attachedViews, view)
        if (rest.length === attachedViews.length)
            return
        attachedViews = rest
        if (attachedViews.length === 0)
            leave()
    }

    // First view: the engine is told about the key and the defer starts. Last
    // view: the opposite, so a launcher showing no weather asks the service
    // nothing — that is the guard the design asked for, and it is what
    // `WeatherRules.modelSource` decides.
    //
    // `weatherReady` is not the same thing as "a view is attached": a model
    // starts downloading as soon as it gets a source, and building the home page
    // with such a source once made the first frame wait for the network timeout
    // when the service was unreachable. The defer therefore belongs to the source
    // rather than to any view: the page is painted first, the request starts
    // after.
    function enroll() {
        readyTimer.start()
        launchermodular.dataSync.register(weatherSource.syncKey, weatherSource,
                                          weatherSource.fetchWeather, Date.now())
    }

    function leave() {
        readyTimer.stop()
        weatherSource.weatherReady = false
        launchermodular.dataSync.unregister(weatherSource.syncKey, weatherSource)
    }

    Timer {
        id: readyTimer
        interval: 0
        repeat: false
        onTriggered: weatherSource.weatherReady = true
    }

    // What each model reads, decided by WeatherRules.modelSource: empty while no
    // view is attached or before the event loop turns, the service once
    // configured, a bundled sample during the guided tour of an unconfigured
    // launcher, nothing otherwise. The city goes out as the user typed it and the
    // key arrives decrypted by `secretValue`: this file never sees the ciphertext,
    // and it never logs a URL.
    readonly property string weatherUrl: WeatherRules.modelSource(
        WeatherRules.endpoint("weather", launchermodular.settings.cityName,
                              launchermodular.settings.unitsFormat,
                              WeatherRules.language(Qt.locale().name),
                              launchermodular.secretValue(launchermodular.settings.apiOpenWeatherMap)),
        weatherSource.attached, weatherSource.weatherReady,
        weatherSource.weatherConfigured, weatherSource.weatherDemo,
        "../widgets/weather/assets/demo-current.xml")

    readonly property string forecastUrl: WeatherRules.modelSource(
        WeatherRules.endpoint("forecast", launchermodular.settings.cityName,
                              launchermodular.settings.unitsFormat,
                              WeatherRules.language(Qt.locale().name),
                              launchermodular.secretValue(launchermodular.settings.apiOpenWeatherMap)),
        weatherSource.attached, weatherSource.weatherReady,
        weatherSource.weatherConfigured, weatherSource.weatherDemo,
        "../widgets/weather/assets/demo-forecast.xml")

    // Scheduling contract (qml/helpers/DataSync.qml). The stamp is "now" rather
    // than 0 on purpose: the models load themselves a moment after the first view
    // attaches, so the engine would only add a second request behind them. From
    // there, the weather follows the period.
    readonly property string syncKey: launchermodular.dataSync.weatherKey
    property var syncFinir: null
    property int pendingModels: 0
    property int failedModels: 0

    function fetchWeather(finir) {
        if (!weatherSource.weatherConfigured) {
            // No city or no key: nothing to ask, and nothing to retry.
            finir(true, "")
            return
        }
        weatherSource.syncFinir = finir
        weatherSource.pendingModels = 2
        weatherSource.failedModels = 0
        modelWeather.reload()
        modelWeatherNext.reload()
    }

    // One of the two models answered. Only the terminal statuses count:
    // reload() makes a model transit (Loading, then Ready or Error), and
    // counting every change drained the counter on the two « Loading »
    // transitions — finir(true) then ran before any data arrived, the error
    // message was unreachable, and DataSync rested a full period after a real
    // failure (review 1 January 2027). The signal also fires for the load
    // that starts when the URL appears: counting only begins when the engine
    // asks, which is what the "pendingModels" guard is for.
    function modelAnswered(status) {
        if (weatherSource.pendingModels === 0)
            return
        if (status !== XmlListModel.Ready && status !== XmlListModel.Error)
            return
        if (status === XmlListModel.Error)
            weatherSource.failedModels += 1
        weatherSource.pendingModels -= 1
        if (weatherSource.pendingModels > 0)
            return
        var finir = weatherSource.syncFinir
        weatherSource.syncFinir = null
        if (finir)
            finir(weatherSource.failedModels === 0,
                  weatherSource.failedModels > 0
                  ? i18n.tr("The weather service did not answer") : "")
    }

    // No unregister here on purpose: the last `detach()` does it, and a page that
    // disappears while another still shows the weather must not take the
    // subscription with it.
    Connections {
        target: modelWeather

        onStatusChanged:
            weatherSource.modelAnswered(modelWeather.status)
    }

    Connections {
        target: modelWeatherNext

        onStatusChanged:
            weatherSource.modelAnswered(modelWeatherNext.status)
    }

    XmlListModel {
        id: modelWeather
        source: weatherSource.weatherUrl
        query: "/current"

        XmlRole { name: "icon"; query: "weather/string(@icon)" }
        XmlRole { name: "city"; query: "city/string(@name)" }
        XmlRole { name: "desc"; query: "weather/string(@value)" }
        XmlRole { name: "temp"; query: "temperature/string(@value)" }
        XmlRole { name: "windspeed"; query: "wind/speed/string(@value)" }
        XmlRole { name: "winddir"; query: "wind/direction/string(@code)" }
        XmlRole { name: "humidityvalue"; query: "humidity/string(@value)" }
        XmlRole { name: "humidityunit"; query: "humidity/string(@unit)" }
    }

    XmlListModel {
        id: modelWeatherNext
        source: weatherSource.forecastUrl
        query: "/weatherdata/forecast/time"

        XmlRole { name: "iconnext"; query: "symbol/string(@var)" }
        XmlRole { name: "timefrom"; query: "string(@from)" }

        XmlRole { name: "icon"; query: "symbol/string(@var)" }
        XmlRole { name: "desc"; query: "symbol/string(@name)" }
        XmlRole { name: "temp"; query: "temperature/string(@value)" }
        XmlRole { name: "windspeed"; query: "windSpeed/string(@mps)" }
        XmlRole { name: "winddir"; query: "windDirection/string(@code)" }
        XmlRole { name: "humidityvalue"; query: "humidity/string(@value)" }
        XmlRole { name: "humidityunit"; query: "humidity/string(@unit)" }
    }
}
