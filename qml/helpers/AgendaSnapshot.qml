import QtQuick 2.12

// The snapshot of the Nextcloud calendar events, outside the profile
// (launchermodular.snapshotStore, docs/ARCHITECTURE.md §8.2), read and written
// by whoever boots the shared NextcloudCalendarModel: the calendar page and
// every AgendaFeed view. They all did it with the same code copied; one object
// per caller keeps one rule: adopt the copy an older release left in the
// profile once, never rewrite the copy just read, clear the legacy setting
// after taking it back.
//
// The singleton cannot do it itself: a "pragma Singleton" cannot see Main.qml's
// launchermodular, so neither snapshotStore nor the settings.
QtObject {
    id: snapshot

    readonly property string name: "nextcloud-calendar"
    // What the store held last, so that a copy read back out of it is not
    // written again as if it were new.
    property string storedSnapshot: ""

    // The copy to hand to NextcloudCalendarModel.cacheJson before
    // configureAccounts (configureAccounts restores the events from it).
    function body() {
        var settings = launchermodular.settings
        var legacy = settings.nextcloudCalendarCacheJson
        var stored = launchermodular.snapshotStore.read(snapshot.name, legacy)
        if (legacy.length > 0)
            settings.nextcloudCalendarCacheJson = ""
        snapshot.storedSnapshot = stored.body
        return stored.body
    }

    // The model wrote a new copy: keep it outside the profile. A copy equal to
    // what the store already gave back is not a new one, and writing it again
    // would reset the date the store reads its age from.
    function persist(cacheJson, stamp) {
        if (cacheJson === snapshot.storedSnapshot)
            return
        launchermodular.snapshotStore.write(snapshot.name, cacheJson, stamp)
        snapshot.storedSnapshot = cacheJson
        if (launchermodular.settings.nextcloudCalendarCacheJson !== "")
            launchermodular.settings.nextcloudCalendarCacheJson = ""
    }
}
