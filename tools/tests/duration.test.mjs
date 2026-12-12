// The duration quick-pick of the event dialog: the slot a new event starts
// with, what each button computes, and how a whole day survives an edition.
//
// The page owns the state; these are the pure functions it calls, so the
// arithmetic of the dialog is checked without QML.

import assert from "node:assert/strict"
import { loadLibrary } from "./harnais.mjs"

const Duration = loadLibrary("qml/pages/nextcloudcalendar/Duration.js",
                             ["PRESET_MINUTES", "DEFAULT_MINUTES", "EDIT_MODE",
                              "ALL_DAY_START_TIME", "ALL_DAY_END_TIME",
                              "isChoice", "initialChoice", "applyChoice",
                              "displayTimes", "keepsAllDay", "exclusiveEnd"])

// 09:00 on a given day, the start the dialog offers for a new event.
function morning(day) {
    return new Date(2026, 10, day, 9, 0, 0)
}

// The "HH:mm" text a time field holds, as Qt.formatTime writes it.
function hhmm(date) {
    const pad = value => (value < 10 ? "0" : "") + value
    return pad(date.getHours()) + ":" + pad(date.getMinutes())
}

export default {
    "the default slot is one hour": () => {
        assert.equal(Duration.DEFAULT_MINUTES, 60)
        const computed = Duration.applyChoice(Duration.initialChoice(false), morning(11))
        assert.equal(computed.end - computed.start, 3600000)
    },

    "a new event starts on the default slot": () => {
        // The required duration always holds a value when the dialog opens.
        assert.equal(Duration.initialChoice(false), Duration.DEFAULT_MINUTES)
        assert.equal(Duration.isChoice(Duration.initialChoice(false)), true)
    },

    "an edited event starts on custom": () => {
        // Whatever its duration, an existing event shows its own dates.
        assert.equal(Duration.initialChoice(true), Duration.EDIT_MODE)
        assert.equal(Duration.EDIT_MODE, "custom")
    },

    "every preset holds its minutes": () => {
        assert.deepEqual(Duration.PRESET_MINUTES, [30, 60, 90, 120])
        for (const minutes of Duration.PRESET_MINUTES) {
            const computed = Duration.applyChoice(minutes, morning(11))
            assert.equal(computed.allDay, false)
            assert.deepStrictEqual(computed.start, morning(11))
            assert.equal(computed.end - computed.start, minutes * 60000)
            assert.deepStrictEqual(computed.end, new Date(2026, 10, 11, 9 + Math.floor(minutes / 60), minutes % 60, 0))
        }
    },

    "a whole day runs from midnight to the next midnight": () => {
        // The start loses its time: a day has none, and the end stays
        // exclusive, the form RFC 5545 expects.
        const computed = Duration.applyChoice("allDay", morning(11))
        assert.equal(computed.allDay, true)
        assert.deepStrictEqual(computed.start, new Date(2026, 10, 11, 0, 0, 0))
        assert.deepStrictEqual(computed.end, new Date(2026, 10, 12, 0, 0, 0))
    },

    "a whole day on the last day of a month carries over": () => {
        const computed = Duration.applyChoice("allDay", new Date(2026, 11, 31, 15, 0, 0))
        assert.deepStrictEqual(computed.start, new Date(2026, 11, 31, 0, 0, 0))
        assert.deepStrictEqual(computed.end, new Date(2027, 0, 1, 0, 0, 0))
    },

    "custom leaves the fields alone": () => {
        // null tells the page to keep what the fields hold.
        assert.equal(Duration.applyChoice("custom", morning(11)), null)
    },

    "an unusable choice or start is refused": () => {
        for (const choice of [45, 0, "", null, undefined, "ALL DAY", "Custom"]) {
            assert.equal(Duration.isChoice(choice), false, String(choice) + " is not a choice")
            assert.equal(Duration.applyChoice(choice, morning(11)), null)
        }
        // A preset with a start the fields cannot hold: nothing to compute.
        assert.equal(Duration.applyChoice(60, null), null)
        assert.equal(Duration.applyChoice(60, new Date("not a date")), null)
    },

    "a whole day is displayed on its own day": () => {
        // Stored with an exclusive end, shown from midnight to the last
        // minute of the day: the user sees the day the event is on.
        const shown = Duration.displayTimes(new Date(2026, 10, 11, 0, 0, 0),
                                           new Date(2026, 10, 12, 0, 0, 0), true)
        assert.deepStrictEqual(shown.start, new Date(2026, 10, 11, 0, 0, 0))
        assert.deepStrictEqual(shown.end, new Date(2026, 10, 11, 23, 59, 0))
    },

    "a timed event is displayed as it is stored": () => {
        const shown = Duration.displayTimes(morning(11), new Date(2026, 10, 11, 10, 30, 0), false)
        assert.deepStrictEqual(shown.start, morning(11))
        assert.deepStrictEqual(shown.end, new Date(2026, 10, 11, 10, 30, 0))
    },

    "a whole day without an end is displayed on its own day": () => {
        const shown = Duration.displayTimes(new Date(2026, 10, 11, 0, 0, 0), null, true)
        assert.deepStrictEqual(shown.end, new Date(2026, 10, 11, 23, 59, 0))
    },

    "the displayed times are the ones keepsAllDay accepts": () => {
        // What displayTimes writes, keepsAllDay recognises: the two halves
        // cannot drift apart without this test failing. hhmm is what
        // Qt.formatTime(date, "HH:mm") produces in the page.
        const shown = Duration.displayTimes(new Date(2026, 10, 11), new Date(2026, 10, 12), true)
        assert.equal(hhmm(shown.start), Duration.ALL_DAY_START_TIME)
        assert.equal(hhmm(shown.end), Duration.ALL_DAY_END_TIME)
        assert.equal(Duration.keepsAllDay(true, hhmm(shown.start), hhmm(shown.end)), true)
    },

    "an edited whole day stays one while its times are untouched": () => {
        assert.equal(Duration.keepsAllDay(true, "00:00", "23:59"), true)
        // A time typed by the user makes it a timed event.
        assert.equal(Duration.keepsAllDay(true, "00:00", "10:00"), false)
        assert.equal(Duration.keepsAllDay(true, "08:00", "23:59"), false)
        // A timed event never becomes a whole day on its own.
        assert.equal(Duration.keepsAllDay(false, "00:00", "23:59"), false)
        assert.equal(Duration.keepsAllDay(undefined, "00:00", "23:59"), false)
    },

    "an edited whole day comes back to its exclusive end": () => {
        // The round trip of an edition the user did not touch: displayed from
        // the stored event, then turned back into what is stored.
        const stored = { start: new Date(2026, 10, 11, 0, 0, 0),
                         end: new Date(2026, 10, 12, 0, 0, 0) }
        const shown = Duration.displayTimes(stored.start, stored.end, true)
        assert.deepStrictEqual(Duration.exclusiveEnd(shown.end), stored.end)
    },

    "the exclusive end of a day is the next day": () => {
        assert.deepStrictEqual(Duration.exclusiveEnd(new Date(2026, 11, 31)),
                               new Date(2027, 0, 1))
    }
}
