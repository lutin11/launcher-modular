// The whole-day (all-day) behaviour of the CalDAV helpers, and the defaults
// applied when a server sends an event without an end.
//
// The forms below are the ones found in real calendars: Nextcloud writes the
// VALUE=DATE parameter, others send a bare eight-digit date (valid too in
// RFC 5545), and the end of such an event is exclusive — a one-day event on
// the 11th runs from the 11th to the 12th.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const CalDav = loadLibrary("qml/pages/nextcloudcalendar/CalDav.js",
                           ["parseCalendarData", "buildEventIcs", "parseDurationMillis"])

// Wraps the lines of one VEVENT into a calendar, as a server would send it.
function calendar(lines) {
    return ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//test//EN",
            "BEGIN:VEVENT", "UID:test-1"].concat(lines,
            ["END:VEVENT", "END:VCALENDAR"]).join("\r\n")
}

function firstEvent(lines) {
    const events = CalDav.parseCalendarData(calendar(lines))
    assert.equal(events.length, 1)
    return events[0]
}

export default {
    "a VALUE=DATE event is a whole day": () => {
        const event = firstEvent(["DTSTART;VALUE=DATE:20261211",
                                  "DTEND;VALUE=DATE:20261212",
                                  "SUMMARY:Anniversaire"])
        assert.equal(event.allDay, true)
        assert.equal(event.summary, "Anniversaire")
        assert.deepStrictEqual(event.start, new Date(2026, 11, 11))
        // The exclusive end is kept as it is: the event stays on the 11th.
        assert.deepStrictEqual(event.end, new Date(2026, 11, 12))
    },

    "a date without the VALUE parameter is a whole day": () => {
        // The form that used to be read as a timed event: the test looked for
        // a "T" in the whole DTSTART line, which holds one in its own name.
        const event = firstEvent(["DTSTART:20261211", "DTEND:20261212",
                                  "SUMMARY:Jour entier flottant"])
        assert.equal(event.allDay, true)
        assert.deepStrictEqual(event.start, new Date(2026, 11, 11))
    },

    "a whole day without an end lasts until the next day": () => {
        const event = firstEvent(["DTSTART;VALUE=DATE:20261211", "SUMMARY:Sans fin"])
        assert.equal(event.allDay, true)
        assert.deepStrictEqual(event.end, new Date(2026, 11, 12))
    },

    "a whole day with DURATION uses it": () => {
        const event = firstEvent(["DTSTART;VALUE=DATE:20261211", "DURATION:P3D",
                                  "SUMMARY:Trois jours"])
        assert.equal(event.allDay, true)
        assert.deepStrictEqual(event.end, new Date(2026, 11, 14))
    },

    "a whole day on the last day of a month still lasts one day": () => {
        // The end is computed with the Date fields, which carry the month and
        // the year over: the 31st plus one day is the 1st of the next month.
        const event = firstEvent(["DTSTART;VALUE=DATE:20261231", "SUMMARY:Reveillon"])
        assert.deepStrictEqual(event.end, new Date(2027, 0, 1))
    },

    "a timed event is not a whole day": () => {
        const event = firstEvent(["DTSTART:20261127T140000Z", "DTEND:20261127T150000Z",
                                  "SUMMARY:Réunion"])
        assert.equal(event.allDay, false)
        assert.deepStrictEqual(event.start, new Date(Date.UTC(2026, 10, 27, 14, 0, 0)))
        assert.deepStrictEqual(event.end, new Date(Date.UTC(2026, 10, 27, 15, 0, 0)))
    },

    "a timed event without an end lasts one hour": () => {
        const event = firstEvent(["DTSTART:20261127T140000Z", "SUMMARY:Sans fin"])
        assert.equal(event.allDay, false)
        assert.deepStrictEqual(event.end, new Date(Date.UTC(2026, 10, 27, 15, 0, 0)))
    },

    "a written whole day is read back as a whole day": () => {
        const built = CalDav.buildEventIcs({
            uid: "written-1", summary: "Pose",
            start: new Date(2026, 11, 11), end: new Date(2026, 11, 12), allDay: true
        })
        const event = CalDav.parseCalendarData(built.ics)[0]
        assert.equal(event.uid, "written-1")
        assert.equal(event.allDay, true)
        assert.deepStrictEqual(event.start, new Date(2026, 11, 11))
        assert.deepStrictEqual(event.end, new Date(2026, 11, 12))
    },

    "a written whole day never ends the day it starts": () => {
        // The end the page would send by mistake for a single day.
        const built = CalDav.buildEventIcs({
            uid: "written-2", summary: "Un jour",
            start: new Date(2026, 11, 11), end: new Date(2026, 11, 11), allDay: true
        })
        assert.match(built.ics, /DTSTART;VALUE=DATE:20261211/)
        assert.match(built.ics, /DTEND;VALUE=DATE:20261212/)
    },

    "a written whole day keeps a longer end": () => {
        // Events spanning several days are read from other clients, and an
        // end past the next day must not be brought back to it.
        const built = CalDav.buildEventIcs({
            uid: "written-3", summary: "Congés",
            start: new Date(2026, 11, 11), end: new Date(2026, 11, 15), allDay: true
        })
        assert.match(built.ics, /DTEND;VALUE=DATE:20261215/)
    },

    "a written timed event is read back at the same instant": () => {
        const built = CalDav.buildEventIcs({
            uid: "written-4", summary: "Réu, test; \\esc",
            start: new Date(2026, 11, 11, 9, 0, 0),
            end: new Date(2026, 11, 11, 10, 0, 0), allDay: false
        })
        const event = CalDav.parseCalendarData(built.ics)[0]
        assert.equal(event.allDay, false)
        assert.equal(event.summary, "Réu, test; \\esc")
        assert.equal(event.end - event.start, 3600000)
    },

    "durations are read in milliseconds": () => {
        assert.equal(CalDav.parseDurationMillis("PT1H30M"), 5400000)
        assert.equal(CalDav.parseDurationMillis("P1W"), 604800000)
        assert.equal(CalDav.parseDurationMillis("P2DT3H"), 183600000)
        assert.equal(CalDav.parseDurationMillis("-PT10M"), -600000)
    },

    "an unusable duration is refused, not guessed": () => {
        // Years and months have no fixed length; an empty or broken value
        // falls back to the default length of the event.
        assert.equal(CalDav.parseDurationMillis("P1M"), -1)
        assert.equal(CalDav.parseDurationMillis("P1Y"), -1)
        assert.equal(CalDav.parseDurationMillis("P"), -1)
        assert.equal(CalDav.parseDurationMillis(""), -1)
        assert.equal(CalDav.parseDurationMillis(undefined), -1)
    }
}
