#!/usr/bin/env python3
# Generates qml/widgets/weather/assets/demo-forecast.xml, the guided-tour
# sample of the weather source.
#
# The first local day of Paris is answered HOURLY (24 entries): the dataset the
# maintainer asked to be able to display on 29 December — a whole day, which the
# « Aujourd'hui » page can cut into 24 columns and show from 06:00 to 21:00. The
# four following days stay three hours at a time, the usual shape of the free
# answer, so the widget's next-days strip keeps one entry per day.
#
# Committed output: the XML file itself. This script is kept so the fixture can
# be re-cut (other day, other step) without writing 56 entries by hand.

import math
import os

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                   "..", "..", "qml", "widgets", "weather", "assets",
                   "demo-forecast.xml")

DIRECTIONS = [(0, "N", "North"), (45, "NE", "Northeast"), (90, "E", "East"),
              (135, "SE", "Southeast"), (180, "S", "South"),
              (225, "SW", "Southwest"), (270, "W", "West"), (315, "NW", "Northwest")]

# The sky of the hourly day, at 1:00 local steps: a clear night, a bright
# morning, an overcast afternoon lifting at dusk, then clouds all night. The
# codes are the file names of qml/widgets/weather/assets/.
HOUR_SKY = [
    (800, "clear sky", "13n"), (800, "clear sky", "13n"), (800, "clear sky", "13n"),
    (800, "clear sky", "01n"), (800, "clear sky", "01d"), (800, "clear sky", "01d"),
    (801, "few clouds", "02d"), (802, "scattered clouds", "03d"),
    (802, "scattered clouds", "03d"), (802, "scattered clouds", "03d"),
    (803, "broken clouds", "04d"), (803, "broken clouds", "04d"),
    (803, "broken clouds", "04d"), (802, "scattered clouds", "03d"),
    (802, "scattered clouds", "03d"), (801, "few clouds", "02d"),
    (801, "few clouds", "02d"), (800, "clear sky", "01d"),
    (800, "clear sky", "01n"), (803, "broken clouds", "04n"),
    (804, "overcast clouds", "04n"), (804, "overcast clouds", "04n"),
    (804, "overcast clouds", "04n"), (804, "overcast clouds", "04n"),
]

DAY_SKY = [(801, "few clouds", "02d"), (803, "broken clouds", "04d"),
           (804, "overcast clouds", "04n"), (802, "scattered clouds", "03d")]


def entry(frm, to, symbol, wind_deg, wind_code, wind_name, mps, temp, humidity):
    force = "Light breeze" if mps < 4 else "Gentle breeze"
    return (
        f'    <time from="{frm}" to="{to}">\n'
        f'      <symbol number="{symbol[0]}" name="{symbol[1]}" var="{symbol[2]}"/>\n'
        f"      <precipitation/>\n"
        f'      <windDirection deg="{wind_deg}" code="{wind_code}" name="{wind_name}"/>\n'
        f'      <windSpeed mps="{mps}" name="{force}"/>\n'
        f'      <temperature value="{temp}" min="{temp}" max="{temp}" unit="celsius"/>\n'
        f'      <humidity value="{humidity}" unit="%"/>\n'
        f'      <pressure value="1018" unit="hPa"/>\n'
        f"    </time>"
    )


def hourly_day():
    """24 hourly entries covering the local day 2030-01-01 in Paris.

    Paris in January is UTC+1, so the local day runs from 2029-12-31T23:00Z to
    2030-01-01T22:00Z — and the local hours printed by the page are 00, 01, …
    23, which is what makes this fixture the proof of a whole day."""
    entries = []
    for i in range(24):
        hour_utc = (23 + i) % 24
        day_utc = "2029-12-31" if i == 0 else "2030-01-01"
        next_day = "2030-01-01" if i == 0 else "2030-01-02"
        temp = round(2 + 5 * math.sin((i - 3) / 24 * 2 * math.pi), 1)
        # 60 % to 96 %: a humidity is a percentage, and the service never sends
        # more. An earlier wave here went up to 116 %, which the page printed as
        # it is (it shows what was answered) — but a fixture that lies trains the
        # eye to accept "111 %" during a demo. Seen 30 December on the
        # « Aujourd'hui » day table.
        humidity = int(78 - 18 * math.sin((i - 3) / 24 * 2 * math.pi))
        mps = round(2 + 4 * abs(math.sin(i / 5.0)), 1)
        deg, code, name = DIRECTIONS[i % 8]
        entries.append(entry(f"{day_utc}T{hour_utc:02d}:00:00",
                             f"{next_day}T{(hour_utc + 1) % 24:02d}:00:00",
                             HOUR_SKY[i], deg, code, name, mps, temp, humidity))
    return entries


def three_hourly_days():
    """Four more days, three hours at a time: the shape the free service answers
    with, and the one the widget's strip counts (one entry at 12:00 per day)."""
    entries = []
    for day_index in range(1, 5):
        day_number = 1 + day_index
        day = f"2030-01-{day_number:02d}"
        next_day = f"2030-01-{day_number + 1:02d}"
        for slot in range(8):
            hour = 3 * slot
            symbol = DAY_SKY[(slot + day_index) % 4]
            var = symbol[2][:2] + ("n" if hour < 6 or hour >= 21 else "d")
            temp = round(1 + 4 * math.sin((slot - 1) / 8 * math.pi) + day_index * 0.5, 1)
            humidity = 88 - slot * 3
            mps = round(1.5 + 2.5 * ((slot + day_index) % 4), 1)
            deg, code, name = DIRECTIONS[(slot + day_index) % 8]
            entries.append(entry(f"{day}T{hour:02d}:00:00",
                                 f"{next_day}T{(hour + 3) % 24:02d}:00:00",
                                 (symbol[0], symbol[1], var), deg, code, name,
                                 mps, temp, humidity))
    return entries


HEADER = """<?xml version="1.0" encoding="UTF-8"?>
<!--
  Sample forecast of the guided tour (see qml/widgets/Weather.qml and
  qml/helpers/WeatherSource.qml): the real shape of an OpenWeatherMap
  /data/2.5/forecast?mode=xml reply, written with the service's "T" separator
  and no "Z" or offset - the times are UTC (design page-aujourdhui §7) and must
  be converted explicitly before any local hour is shown.

  The first local day of Paris (2030-01-01) is answered HOURLY, 24 entries from
  2029-12-31T23:00Z to 2030-01-01T22:00Z. That is the dataset the maintainer
  asked to be able to display on 29 December: a whole day, which the
  « Aujourd'hui » page can cut into 24 columns and show from 06:00 to 21:00.
  An hourly answer is not imaginary - the service does answer hourly for some
  plans - and the rules measure the step from the stamps themselves
  (WeatherRules.stepMinutes) rather than assuming three hours, so the same page
  reads this fixture as 24 readable columns and a three-hourly answer as 8.

  The four following days stay three hours at a time: the widget's next-days
  strip (qml/widgets/Weather.qml, nextWeather) keeps exactly one entry per day,
  the one at 12:00, so it still has the five days it expects.

  The two views read it differently:
  - the strip shows one icon per entry whose time is "12:00" and whose date is
    not today (five in all);
  - the « Aujourd'hui » page reads the slots of one local day
    (WeatherRules.daySlots) and, during the guided tour, the first local day of
    this fixture (WeatherRules.firstDaySlots), whose dates stay fixed far in the
    future so they remain eligible however late the tour is opened.

  Regenerate with tools/debug/make-demo-forecast.py.
-->
<weatherdata>
  <location>
    <name>Paris</name>
    <country>FR</country>
  </location>
  <forecast>
"""

TAIL = """  </forecast>
  <lastupdate>2030-01-01T00:00:00</lastupdate>
</weatherdata>
"""


def main():
    entries = hourly_day() + three_hourly_days()
    with open(os.path.normpath(OUT), "w", encoding="utf-8") as out:
        out.write(HEADER + "\n".join(entries) + "\n" + TAIL)
    print(f"{len(entries)} entrees ecrites dans {os.path.normpath(OUT)}")


if __name__ == "__main__":
    main()
