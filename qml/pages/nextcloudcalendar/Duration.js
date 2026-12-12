.pragma library

// Duration quick-pick of the event dialog (Nextcloud calendar page).
//
// Pure functions only (same convention as CalDav.js): the page owns the
// state, this file computes from it. Keeping them separate makes them
// testable outside QML (see tools/tests/duration.test.mjs).

// The quick durations offered as small buttons, in minutes.
var PRESET_MINUTES = [30, 60, 90, 120]

// The slot pre-selected when a new event is created: one hour, the
// duration the page used before the buttons existed (09:00 to 10:00).
var DEFAULT_MINUTES = 60

// The mode shown when an existing event is edited: its real dates and
// times must be visible, whatever their duration ("custom").
var EDIT_MODE = "custom"

// The times the page displays for a whole day: midnight to the last minute
// of the last day. An all-day event edited in "custom" keeps its character
// while it still holds them, so that editing the title of a birthday does
// not turn it into a 24-hour appointment.
var ALL_DAY_START_TIME = "00:00"
var ALL_DAY_END_TIME = "23:59"

// Whether choice is one the page can apply: "allDay", "custom" or one
// of PRESET_MINUTES. choice may hold any value coming from the UI.
function isChoice(choice) {
    if (choice === "allDay" || choice === "custom")
        return true
    for (var index = 0; index < PRESET_MINUTES.length; index++) {
        if (PRESET_MINUTES[index] === choice)
            return true
    }
    return false
}

// The choice a freshly opened dialog starts with:
//   isEditing true  -> EDIT_MODE, an edited event always shows its dates,
//   isEditing false -> DEFAULT_MINUTES, so that a duration is always set
//                      (the field is required).
function initialChoice(isEditing) {
    return isEditing ? EDIT_MODE : DEFAULT_MINUTES
}

// Applies a choice to the current start of the dialog and returns the
// new { start, end, allDay }, or null when the fields must stay
// untouched:
//   "allDay" -> the start day at midnight to the next midnight: the end
//               is exclusive, the RFC 5545 form of a VALUE=DATE event,
//   a preset -> the same start, the end exactly choice minutes later,
//   "custom" -> null: the date and time fields are the source of truth.
// start is a Date object and must be valid; an unusable choice or an
// invalid start also returns null.
function applyChoice(choice, start) {
    if (choice === "custom")
        return null
    if (!start || isNaN(start.getTime()))
        return null
    if (choice === "allDay") {
        var firstDay = new Date(start.getFullYear(), start.getMonth(), start.getDate())
        return { start: firstDay, end: exclusiveEnd(firstDay), allDay: true }
    }
    if (!isChoice(choice))
        return null
    return { start: start,
             end: new Date(start.getTime() + choice * 60000),
             allDay: false }
}

// The dates and times the dialog shows for a stored event. A whole day is
// stored with an exclusive end (the next midnight) and shown with its real
// last day, at its last minute: the user sees the day the event is on, not
// the one after it. start and end are Date objects, end may be null.
function displayTimes(start, end, allDay) {
    var shownStart = new Date(start.getTime())
    if (!allDay) {
        return { start: shownStart,
                 end: end ? new Date(end.getTime()) : new Date(start.getTime() + 3600000) }
    }
    shownStart.setHours(0, 0, 0, 0)
    // The stored end is exclusive: the last day of the event is the day
    // before it. Without an end, the event covers its own day.
    var lastDay = end
            ? new Date(end.getFullYear(), end.getMonth(), end.getDate() - 1)
            : new Date(start.getFullYear(), start.getMonth(), start.getDate())
    lastDay.setHours(23, 59, 0, 0)
    return { start: shownStart, end: lastDay }
}

// Whether an edited whole-day event keeps that character: it was read as
// one and the fields still hold the times shown above. Any other time means
// the user typed one, and the event becomes a timed one.
function keepsAllDay(wasAllDay, startTime, endTime) {
    return wasAllDay === true && startTime === ALL_DAY_START_TIME
            && endTime === ALL_DAY_END_TIME
}

// The exclusive end of a whole day: the date it ends, plus one day. The
// inverse of the display above, and what RFC 5545 expects for VALUE=DATE.
function exclusiveEnd(date) {
    return new Date(date.getFullYear(), date.getMonth(), date.getDate() + 1)
}
