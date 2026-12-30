.pragma library

// What the agenda views share, pure enough to run under tools/tests/run.mjs:
// the accounts of the Nextcloud calendar pages and the merge of the two agenda
// halves (the system OrganizerModel and the Nextcloud calendar model).
//
// Why a library. The same account collection and calendar expansion lived
// copy-pasted in three QML files (the Event widget, the Nextcloud calendar
// page, its settings page) and drifted in comments only; and the merge the
// widget did on its own is about to get a second view (the « Aujourd'hui »
// page). The state stays in the QML component (qml/components/AgendaFeed.qml);
// the decisions are here, where node can assert them: what an account expands
// to, which calendars a view keeps, and what the merged list looks like.

// One configured account can expose several calendars: the calendar model works
// with one entry per calendar, each with its own href. An account without a
// chosen calendar is kept as-is, empty href included: the model lists its
// calendars (PROPFIND) and uses the first one. Dropping it here left a
// configured account that never synced (comment kept from the calendar page).
function expandAccounts(stored) {
    var result = []
    for (var index = 0; stored && index < stored.length; index++) {
        var account = stored[index]
        if (!account)
            continue
        var calendars = account.calendars || []
        var expanded = false
        for (var calendarIndex = 0; calendarIndex < calendars.length; calendarIndex++) {
            if (!calendars[calendarIndex] || !calendars[calendarIndex].href)
                continue
            result.push({ url: account.url, user: account.user,
                          password: account.password,
                          href: calendars[calendarIndex].href,
                          name: calendars[calendarIndex].name || "" })
            expanded = true
        }
        if (!expanded)
            result.push({ url: account.url, user: account.user,
                          password: account.password,
                          href: account.href || "", name: account.name || "" })
    }
    return result
}

// The stored accounts of one NextcloudCalendar page, as the settings page
// wrote them: the JSON list first, then the legacy array, then the single
// account fields. `data` is the page data with its secrets revealed, `config`
// the configuration saved by stable uid; either may be missing.
function pageAccounts(data, config) {
    var pageData = data || {}
    var pageConfig = config || {}
    var stored = []
    var raw = pageConfig.nextcloudAccountsJson || pageData.nextcloudAccountsJson
    if (raw && raw.length > 0) {
        try { stored = stored.concat(JSON.parse(raw)) } catch (error) { }
    } else if ((pageConfig.nextcloudAccounts && pageConfig.nextcloudAccounts.length > 0)
               || (pageData.nextcloudAccounts && pageData.nextcloudAccounts.length > 0)) {
        var legacy = (pageConfig.nextcloudAccounts && pageConfig.nextcloudAccounts.length > 0)
                ? pageConfig.nextcloudAccounts : pageData.nextcloudAccounts
        for (var accountIndex = 0; accountIndex < legacy.length; accountIndex++)
            stored.push(legacy[accountIndex])
    } else if ((pageConfig.nextcloudUrl || pageData.nextcloudUrl)
               && (pageConfig.nextcloudUser || pageData.nextcloudUser)
               && (pageConfig.nextcloudPassword || pageData.nextcloudPassword)) {
        stored.push({ url: pageConfig.nextcloudUrl || pageData.nextcloudUrl,
                      user: pageConfig.nextcloudUser || pageData.nextcloudUser,
                      password: pageConfig.nextcloudPassword || pageData.nextcloudPassword,
                      href: pageConfig.nextcloudCalendarHref || pageData.nextcloudCalendarHref || "",
                      name: "" })
    }
    return stored
}

// Every account the launcher knows: each NextcloudCalendar page first, then
// the global accounts list, then the legacy single-account settings.
//
//   pages:   [{ data: <page data revealed>, config: <page config by uid> }]
//   options: { globalAccountsJson: <string>, legacy: { url, user, password } }
//
// The pages are handed in already filtered and read by the QML component: it
// owns launchermodular's revealSecrets and getPageConfig, this function only
// decides what is kept and in which order.
function collectAccounts(pages, options) {
    var stored = []
    for (var index = 0; pages && index < pages.length; index++) {
        var page = pages[index]
        if (!page)
            continue
        stored = stored.concat(pageAccounts(page.data, page.config))
    }
    var settings = options || {}
    var globalJson = settings.globalAccountsJson
    if (stored.length === 0 && globalJson && globalJson.length > 0) {
        try { stored = JSON.parse(globalJson) } catch (error) { stored = [] }
    }
    var legacy = settings.legacy
    if (stored.length === 0 && legacy && legacy.url && legacy.user && legacy.password)
        stored.push({ url: legacy.url, user: legacy.user, password: legacy.password,
                      href: "", name: "" })
    return stored
}

// The key a view's calendar filter uses for one entry of the calendar model's
// accounts list: "url|href", the account's server and the calendar's href.
function accountKey(account) {
    if (!account)
        return ""
    return String(account.url || "") + "|" + String(account.href || "")
}

// The start of the window: today at 00:01, the baseline the Event widget has
// always used for its agenda. Kept as it is so the widget's list stays
// identical after the extraction.
// `dayOffset` moves the day the window opens on: 0 is today, -1 yesterday,
// 3 three days ahead (the « Aujourd'hui » page lets the user walk in time).
// The offset is applied with setDate, not by adding milliseconds: a summer
// day change is 23 or 25 hours long, and adding 86400000 x N can land on the
// wrong calendar day. An offset that is not a number is read as 0.
function dayBaseline(now, dayOffset) {
    var from = new Date(now.getTime())
    if (typeof dayOffset === "number" && dayOffset !== 0)
        from.setDate(from.getDate() + dayOffset)
    from.setHours(0, 1, 0, 0)
    return from
}

// The end of the window, `days` days after `from`, in milliseconds like the
// window filter of NextcloudCalendarModel.upcoming().
function windowEnd(from, days) {
    return new Date(from.getTime() + days * 86400000)
}

// The merged list of one agenda view, sorted by start:
//
//   system: [{ label, description, start: <Date>, allDay }]
//   remote: [{ summary, description, start: <ms>, allDay, account }]
//   options: { from: <Date>, days: <number>, limit: <number>,
//              filter: [ "url|href" ], accounts: [{ url, href }],
//              dedupe: <true to show an event once> }
//
// Both halves are kept inside [from, from + days]. A remote event with a
// non-empty `filter` is kept only when its account's "url|href" key is listed;
// an empty filter means every configured calendar. The result carries the
// roles the views have always read: label, description, start (Date), allDay,
// source ("system" or "nextcloud").
//
// With `dedupe`, two entries of the same start time and the same label are
// shown once: the same event can arrive through two calendars (the phone and
// Nextcloud, or two accounts), and showing it twice on the day's list says
// nothing more. The rule is the one the maintainer gave for the « Aujourd'hui »
// page on 29 December ("si l'heure et le nom de l'événement sont identiques");
// the Event widget leaves it off, its list is unchanged. The first one seen is
// kept (the system half is read first), and the duplicates are removed before
// the limit so a duplicate cannot take a slot.
function mergeEvents(system, remote, options) {
    var settings = options || {}
    var from = settings.from.getTime()
    var end = from + settings.days * 86400000
    var filter = settings.filter || []
    var accounts = settings.accounts || []
    var dedupe = settings.dedupe === true
    var seen = []
    var merged = []
    var index
    for (index = 0; system && index < system.length; index++) {
        var item = system[index]
        if (!item)
            continue
        var start = new Date(item.start).getTime()
        if (isNaN(start) || start < from || start > end)
            continue
        var systemLabel = item.label || ""
        if (dedupe) {
            if (seen.indexOf(start + "|" + systemLabel) !== -1)
                continue
            seen.push(start + "|" + systemLabel)
        }
        merged.push({ label: systemLabel, description: item.description || "",
                      start: new Date(start), allDay: !!item.allDay, source: "system" })
    }
    for (index = 0; remote && index < remote.length; index++) {
        var event = remote[index]
        if (!event)
            continue
        var when = Number(event.start)
        if (isNaN(when) || when < from || when > end)
            continue
        if (filter.length > 0
                && filter.indexOf(accountKey(accounts[event.account])) === -1)
            continue
        var remoteLabel = event.summary || ""
        if (dedupe) {
            if (seen.indexOf(when + "|" + remoteLabel) !== -1)
                continue
            seen.push(when + "|" + remoteLabel)
        }
        merged.push({ label: remoteLabel, description: event.description || "",
                      start: new Date(when), allDay: !!event.allDay, source: "nextcloud" })
    }
    merged.sort(function (first, second) { return first.start.getTime() - second.start.getTime() })
    // No limit given means all of them; a given limit is applied as-is (0 keeps
    // nothing, the way the widget's old loop counted up to the setting).
    var limit = settings.limit === undefined ? merged.length : settings.limit
    return merged.slice(0, limit)
}
