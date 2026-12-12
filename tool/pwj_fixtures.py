# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes the PsychonautWiki Journal export fixtures of test/fixtures/backup/pwj/.

Usage:
  uv run --python 3.12 tool/pwj_fixtures.py          write every fixture
  python3 -I tool/pwj_fixtures.py --check            fail when a file differs

Each file is written byte for byte as PsychonautWiki Journal v11.11 (Android)
would export it: `Json.encodeToString(journalExport)` with the default `Json`
of kotlinx.serialization 1.7.3 (no pretty printing, `encodeDefaults = false`,
`explicitNulls = true`), keys in declaration order, instants as epoch
milliseconds, doubles as Kotlin's `Double.toString`, and no trailing newline.
docs/pwj-export-format.md describes the format and cites the source files.

The builders below (`experience`, `ingestion`, ...) apply the defaults rule: a
property whose value equals its default is left out, and a nullable property
without a default is written as `null`. The small fixtures are hand-specified
cases; `large-journal.json` comes from a seeded generator. Standard library
only, and deterministic: the same script always writes the same bytes.
"""
import random
import sys
from datetime import datetime, timedelta, timezone
from decimal import Decimal
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "test" / "fixtures" / "backup" / "pwj"

# ---------------------------------------------------------------- encoding


def kotlin_double(value):
    """Kotlin's Double.toString: plain from 1e-3 to 1e7, else E notation."""
    value = float(value)
    if value == 0:
        return "-0.0" if str(value).startswith("-") else "0.0"
    magnitude = abs(value)
    if 1e-3 <= magnitude < 1e7:
        text = repr(value)
        if "e" in text or "E" in text:
            text = format(Decimal(text), "f")
        return text if "." in text else text + ".0"
    sign, digits, exponent = Decimal(repr(value)).as_tuple()
    digits = "".join(map(str, digits)).rstrip("0") or "0"
    power = len(Decimal(repr(value)).as_tuple().digits) - 1 + exponent
    mantissa = digits[0] + "." + (digits[1:] or "0")
    return ("-" if sign else "") + mantissa + "E" + str(power)


def quote(text):
    """kotlinx.serialization's string escaping (printQuoted)."""
    out = ['"']
    for char in text:
        code = ord(char)
        if char == '"':
            out.append('\\"')
        elif char == "\\":
            out.append("\\\\")
        elif char == "\n":
            out.append("\\n")
        elif char == "\r":
            out.append("\\r")
        elif char == "\t":
            out.append("\\t")
        elif char == "\b":
            out.append("\\b")
        elif char == "\f":
            out.append("\\f")
        elif code < 0x20:
            out.append("\\u%04x" % code)
        else:
            out.append(char)
    out.append('"')
    return "".join(out)


def encode(value, indent=None, level=0):
    """Compact JSON like kotlinx, or prettyPrint (four spaces) with indent."""
    if value is None:
        return "null"
    if value is True:
        return "true"
    if value is False:
        return "false"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        return kotlin_double(value)
    if isinstance(value, str):
        return quote(value)
    if isinstance(value, list):
        if not value:
            return "[]"
        items = [encode(item, indent, level + 1) for item in value]
        return _join("[", "]", items, indent, level)
    if isinstance(value, dict):
        if not value and indent is None:
            return "{}"
        sep = ": " if indent else ":"
        items = [quote(k) + sep + encode(v, indent, level + 1) for k, v in value.items()]
        return _join("{", "}", items, indent, level)
    raise TypeError(type(value))


def _join(start, end, items, indent, level):
    if indent is None:
        return start + ",".join(items) + end
    pad = indent * (level + 1)
    return start + "\n" + ",\n".join(pad + item for item in items) + "\n" + indent * level + end


# ---------------------------------------------------------------- builders
# One builder per @Serializable class of JournalExport.kt (v11.11), fields in
# declaration order. `_put_unless` leaves out a value equal to its default.

UNSET = object()


def ms(iso):
    """Epoch milliseconds of an ISO time in UTC. Room stores whole seconds."""
    moment = datetime.fromisoformat(iso.replace("Z", "+00:00"))
    assert moment.microsecond == 0, iso
    return int(moment.timestamp()) * 1000


def _put_unless(target, key, value, default):
    if value is not UNSET and value != default:
        target[key] = value


def journal(experiences=(), substance_companions=(), custom_substances=(), custom_units=()):
    out = {}
    _put_unless(out, "experiences", list(experiences), [])
    _put_unless(out, "substanceCompanions", list(substance_companions), [])
    _put_unless(out, "customSubstances", list(custom_substances), [])
    _put_unless(out, "customUnits", list(custom_units), [])
    return out


def experience(title, text, creation_date, sort_date, is_favorite=False, ingestions=(),
               location=None, ratings=(), timed_notes=()):
    # creationDate's default is Instant.now(), never equal to a stored value.
    out = {"title": title, "text": text, "creationDate": creation_date, "sortDate": sort_date}
    _put_unless(out, "isFavorite", is_favorite, False)
    _put_unless(out, "ingestions", list(ingestions), [])
    _put_unless(out, "location", location, None)
    _put_unless(out, "ratings", list(ratings), [])
    _put_unless(out, "timedNotes", list(timed_notes), [])
    return out


def ingestion(substance_name, time, route, is_estimate=False, *, end_time=None,
              creation_date=UNSET, dose=None, sd=None, units=None, notes=None,
              stomach_fullness=None, consumer_name=None, custom_unit_id=None):
    out = {"substanceName": substance_name, "time": time, "endTime": end_time}
    # creationDate defaults to Instant.now(): a stored value, or a stored null
    # (the column is nullable), is always written.
    out["creationDate"] = time + 30_000 if creation_date is UNSET else creation_date
    out["administrationRoute"] = route
    _put_unless(out, "dose", dose, None)
    out["isDoseAnEstimate"] = is_estimate
    _put_unless(out, "estimatedDoseStandardDeviation", sd, None)
    _put_unless(out, "units", units, None)
    _put_unless(out, "notes", notes, None)
    _put_unless(out, "stomachFullness", stomach_fullness, None)
    _put_unless(out, "consumerName", consumer_name, None)
    _put_unless(out, "customUnitId", custom_unit_id, None)
    return out


def rating(option, time=None, creation_date=UNSET):
    out = {"option": option}
    _put_unless(out, "time", time, None)
    # creationDate defaults to Instant.now(), so a stored null is written.
    out["creationDate"] = (time or 0) + 60_000 if creation_date is UNSET else creation_date
    return out


def location(name, latitude=None, longitude=None):
    out = {"name": name}
    _put_unless(out, "latitude", latitude, None)
    _put_unless(out, "longitude", longitude, None)
    return out


def timed_note(creation_date, time, note, color, is_part_of_timeline):
    return {"creationDate": creation_date, "time": time, "note": note, "color": color,
            "isPartOfTimeline": is_part_of_timeline}


def companion(substance_name, color):
    return {"substanceName": substance_name, "color": color}


def custom_substance(name, units, description):
    # `id` is @Transient: never written.
    return {"name": name, "units": units, "description": description}


def custom_unit(unit_id, substance_name, name, creation_date, route, is_estimate, is_archived,
                unit, unit_plural, original_unit, note, dose=None, sd=None):
    out = {}
    _put_unless(out, "id", unit_id, 0)
    out.update({"substanceName": substance_name, "name": name, "creationDate": creation_date,
                "administrationRoute": route})
    _put_unless(out, "dose", dose, None)
    _put_unless(out, "estimatedDoseStandardDeviation", sd, None)
    out.update({"isEstimate": is_estimate, "isArchived": is_archived, "unit": unit,
                "unitPlural": unit_plural, "originalUnit": original_unit, "note": note})
    return out


# ---------------------------------------------------------------- small fixtures


def empty_journal():
    return journal()


def concert_night():
    t = ms("2024-03-14T20:30:00Z")
    return journal(
        experiences=[
            experience(
                "14 March 2024", "Concert with friends, water every hour.",
                creation_date=t + 41_000, sort_date=t,
                ingestions=[
                    ingestion("MDMA", t, "ORAL", dose=100.0, units="mg", notes="",
                              creation_date=t + 41_000),
                    ingestion("MDMA", ms("2024-03-14T22:35:00Z"), "ORAL", dose=40.0, units="mg",
                              notes="Half capsule", creation_date=ms("2024-03-14T22:36:12Z")),
                    ingestion("Cannabis", ms("2024-03-14T23:50:00Z"), "SMOKED", units="mg THC",
                              notes="", creation_date=ms("2024-03-14T23:51:03Z")),
                ],
                ratings=[
                    rating("twoPlus", ms("2024-03-14T21:30:00Z"), ms("2024-03-14T21:31:20Z")),
                    rating("threePlus", None, ms("2024-03-15T11:02:00Z")),
                ],
                timed_notes=[
                    timed_note(ms("2024-03-14T21:06:00Z"), ms("2024-03-14T21:05:00Z"),
                               "Coming up, a bit of jaw tension.", "PINK", True),
                    timed_note(ms("2024-03-15T02:10:30Z"), ms("2024-03-15T02:10:00Z"),
                               "Home, drank electrolytes.", "BLUE", False),
                ],
            ),
            experience(
                "06 April 2024", "", creation_date=ms("2024-04-06T15:00:12Z"),
                sort_date=ms("2024-04-06T15:00:00Z"),
                ingestions=[
                    ingestion("LSD", ms("2024-04-06T15:00:00Z"), "SUBLINGUAL", dose=100.0,
                              units="µg", notes="", creation_date=ms("2024-04-06T15:00:12Z")),
                ],
                ratings=[rating("plusMinus", ms("2024-04-06T16:00:00Z"))],
            ),
        ],
        substance_companions=[companion("MDMA", "PINK"), companion("Cannabis", "GREEN"),
                              companion("LSD", "BLUE"),
                              # Its only ingestion was deleted; the color stays.
                              companion("Ketamine", "PURPLE")],
    )


def locations():
    return journal(
        experiences=[
            experience(
                "02 June 2023", "Quiet evening at home.", creation_date=ms("2023-06-02T19:00:05Z"),
                sort_date=ms("2023-06-02T19:00:00Z"), is_favorite=True,
                ingestions=[ingestion("Psilocybin mushrooms", ms("2023-06-02T19:00:00Z"), "ORAL",
                                      dose=15.0, units="mg Psilocybin", notes="")],
                location=location("Home", latitude=41.387397, longitude=2.168568),
            ),
            experience(
                "15 July 2023", "", creation_date=ms("2023-07-15T22:10:00Z"),
                sort_date=ms("2023-07-15T22:00:00Z"),
                ingestions=[ingestion("Alcohol", ms("2023-07-15T22:00:00Z"), "ORAL", dose=28.0,
                                      units="g", notes="")],
                location=location("Festival grounds"),
            ),
            experience(
                "19 July 2023", "", creation_date=ms("2023-07-19T08:00:00Z"),
                sort_date=ms("2023-07-19T08:00:00Z"),
                ingestions=[ingestion("Caffeine", ms("2023-07-19T08:00:00Z"), "ORAL", dose=95.0,
                                      units="mg", notes="")],
            ),
            experience(
                "03 September 2023", "Camping.", creation_date=ms("2023-09-03T20:31:00Z"),
                sort_date=ms("2023-09-03T20:30:00Z"),
                ingestions=[ingestion("Cannabis", ms("2023-09-03T20:30:00Z"), "SMOKED", dose=5.0,
                                      units="mg THC", notes="")],
                location=location("Pyrenees", latitude=42.5, longitude=1.0),
            ),
        ],
        substance_companions=[companion("Psilocybin mushrooms", "BROWN"),
                              companion("Alcohol", "ORANGE"), companion("Caffeine", "YELLOW"),
                              companion("Cannabis", "DARK_OLIVE_GREEN")],
    )


def custom_units():
    return journal(
        experiences=[
            experience(
                "20 January 2024", "", creation_date=ms("2024-01-20T21:00:30Z"),
                sort_date=ms("2024-01-20T21:00:00Z"),
                ingestions=[
                    ingestion("MDMA", ms("2024-01-20T21:00:00Z"), "ORAL", dose=1.0,
                              units="capsule", notes="", custom_unit_id=1),
                    ingestion("MDMA", ms("2024-01-20T23:00:00Z"), "ORAL", dose=0.5,
                              units="capsule", notes="", custom_unit_id=1),
                    ingestion("2C-B", ms("2024-01-20T21:30:00Z"), "ORAL", True, dose=1.0,
                              sd=0.25, units="pill", notes="", custom_unit_id=2),
                ],
            ),
            experience(
                "11 February 2024", "", creation_date=ms("2024-02-11T18:00:30Z"),
                sort_date=ms("2024-02-11T18:00:00Z"),
                ingestions=[
                    ingestion("Cannabis", ms("2024-02-11T18:00:00Z"), "ORAL", dose=2.0,
                              units="square", notes="Archived unit", custom_unit_id=3),
                    ingestion("Alcohol", ms("2024-02-11T19:00:00Z"), "ORAL", dose=2.0,
                              units="can", notes="", custom_unit_id=5),
                    ingestion("Alcohol", ms("2024-02-11T21:00:00Z"), "ORAL", dose=1.0,
                              units="glass", notes="Unit deleted later", custom_unit_id=4),
                ],
            ),
            experience(
                "02 March 2024", "", creation_date=ms("2024-03-02T17:00:30Z"),
                sort_date=ms("2024-03-02T17:00:00Z"),
                ingestions=[
                    ingestion("Homemade kava", ms("2024-03-02T17:00:00Z"), "ORAL", dose=15.0,
                              units="g", notes=""),
                    ingestion("Unknown pill", ms("2024-03-02T18:00:00Z"), "ORAL", units="pill",
                              notes="Found, not tested"),
                ],
            ),
        ],
        substance_companions=[companion("MDMA", "PINK"), companion("2C-B", "MINT"),
                              companion("Cannabis", "GREEN"), companion("Alcohol", "ORANGE"),
                              companion("Homemade kava", "KHAKI"),
                              companion("Unknown pill", "FIRE_ENGINE_RED")],
        custom_substances=[custom_substance("Homemade kava", "g", "Noble kava root, strained."),
                           custom_substance("Unknown pill", "pill", "")],
        custom_units=[
            custom_unit(1, "MDMA", "Pink capsule", ms("2024-01-10T12:00:00Z"), "ORAL", False,
                        False, "capsule", "capsules", "mg", "Tested with a reagent kit",
                        dose=110.0),
            custom_unit(2, "2C-B", "Pink rocket", ms("2024-01-12T12:00:00Z"), "ORAL", True,
                        False, "pill", None, "mg", "", dose=14.0, sd=4.0),
            custom_unit(3, "Cannabis", "Edible square", ms("2024-01-15T12:00:00Z"), "ORAL",
                        False, True, "square", "squares", "mg THC", "Old batch"),
            custom_unit(5, "Alcohol", "Beer can", ms("2024-02-01T12:00:00Z"), "ORAL", False,
                        False, "can", "cans", "g", "330 mL at 5 %", dose=13.0),
        ],
    )


def doses_and_times():
    t = ms("2024-05-18T16:00:00Z")
    # Exported in sortDate order: the 2021 experience comes first.
    return journal(
        experiences=[
            experience(
                "03 October 2021", "Logged with an early version.",
                creation_date=ms("2021-10-03T20:00:00Z"), sort_date=ms("2021-10-03T20:00:00Z"),
                ingestions=[
                    ingestion("Ketamine", ms("2021-10-03T20:00:00Z"), "INSUFFLATED", dose=30.0,
                              units="mg", creation_date=None, stomach_fullness="EMPTY"),
                    ingestion("Nitrous", ms("2021-10-03T20:20:00Z"), "INHALED", dose=8.0,
                              units="g", creation_date=None, stomach_fullness="VERYFULL"),
                ],
                ratings=[rating("minus", None, None)],
            ),
            experience(
                "18 May 2024", "", creation_date=t + 30_000, sort_date=t,
                ingestions=[
                    ingestion("Kratom", t, "ORAL", True, dose=3.0, sd=0.5, units="g", notes=""),
                    ingestion("Caffeine", ms("2024-05-18T17:00:00Z"), "ORAL", dose=0.0,
                              units="mg", notes="Decaf by mistake"),
                    ingestion("Kratom", ms("2024-05-18T18:00:00Z"), "ORAL", True, units="g",
                              notes="Unknown dose, estimate switch on"),
                    ingestion("Alcohol", ms("2024-05-18T19:00:00Z"), "ORAL",
                              end_time=ms("2024-05-18T22:30:00Z"), dose=42.0, units="g",
                              notes="Spread over the evening"),
                    ingestion("Cannabis", ms("2024-05-18T20:00:00Z"), "SUBLINGUAL", notes=""),
                    ingestion("LSD", ms("2024-05-18T15:30:00Z"), "SUBLINGUAL", dose=0.0001,
                              units="g", notes="Backdated, logged last"),
                    ingestion("Melatonin", ms("2024-05-18T23:30:00Z"), "ORAL", dose=0.3,
                              units="mg", stomach_fullness="HALFFULL"),
                ],
                ratings=[rating("plus", ms("2024-05-18T18:30:00Z"))],
            ),
        ],
        substance_companions=[
            companion("Ketamine", "PURPLE"), companion("Nitrous", "DODGER_BLUE"),
            companion("Kratom", "DARK_OLIVE_GREEN"), companion("Caffeine", "YELLOW"),
            companion("Alcohol", "ORANGE"), companion("Cannabis", "GREEN"),
            companion("LSD", "BLUE"), companion("Melatonin", "INDIGO"),
        ],
    )


def consumer_names():
    names = [None, "Alex", "alex", " Alex", "Alex ", "ALEX", "Sam  Lee", "Álex", "", "   ", "\t"]
    base = ms("2024-08-10T20:00:00Z")
    rows = []
    for index, name in enumerate(names):
        time = base + index * 600_000
        rows.append(ingestion("Alcohol", time, "ORAL", dose=14.0, units="g", notes="",
                              consumer_name=name))
    return journal(
        experiences=[experience("10 August 2024", "Dinner party.", creation_date=base + 30_000,
                                sort_date=base, ingestions=rows)],
        substance_companions=[companion("Alcohol", "ORANGE")],
    )


def fork_unknown_keys():
    """A GPL fork's export: extra keys everywhere, pretty printed."""
    t = ms("2024-11-02T21:00:00Z")
    ing = ingestion("MDMA", t, "ORAL", dose=90.0, units="mg", notes="", custom_unit_id=1)
    ing.update({"id": 12, "purity": 85.0, "tags": ["festival", "tested"]})
    rate = rating("twoPlus", t + 3_600_000)
    rate["note"] = "Strong but clear"
    note = timed_note(t + 1_200_000, t + 1_200_000, "Music is great", "PURPLE", True)
    note["id"] = 3
    exp = experience("02 November 2024", "", creation_date=t + 30_000, sort_date=t,
                     ingestions=[ing], ratings=[rate], timed_notes=[note],
                     location=location("Club", latitude=40.4168, longitude=-3.7038))
    exp["location"]["altitude"] = 650.0
    exp = {"id": 7, **exp, "tags": ["festival"], "mood": {"before": 3, "after": 4}}
    unit = custom_unit(1, "MDMA", "Blue tablet", t - 86_400_000, "ORAL", False, False, "tablet",
                       "tablets", "mg", "", dose=90.0)
    unit["color"] = "BLUE"
    sub = custom_substance("Homemade kava", "g", "")
    sub["id"] = 4
    comp = companion("MDMA", "PINK")
    comp["isFavorite"] = True
    out = {"exportVersion": 2, "appName": "Journal fork"}
    out.update(journal(experiences=[exp], substance_companions=[comp], custom_substances=[sub],
                       custom_units=[unit]))
    out["settings"] = {"theme": "dark"}
    return out


def edited_values():
    """Values v11.11 reads but never writes, as an edited file or a fork carries them.

    Each one exercises a rule of docs/adr/0042-pwj-import-mapping.md.
    """
    t = ms("2025-03-01T20:00:00Z")
    hour = 3_600_000
    rows = [
        ingestion("MDMA", t, "ORAL", dose=0.0, units="mg", notes=""),
        ingestion("MDMA", t + hour, "ORAL", dose=-5.0, units="mg", notes=""),
        ingestion("MDMA", t + 2 * hour, "ORAL", dose=80.0, sd=10.0, units="mg", notes=""),
        ingestion("MDMA", t + 3 * hour, "ORAL", True, sd=10.0, units="mg", notes=""),
        ingestion("Ketamine", t + 5 * hour, "INSUFFLATED", end_time=t + 4 * hour, dose=30.0,
                  units="mg", notes=""),
        ingestion("Caffeine", ms("2030-01-01T08:00:00Z"), "ORAL", dose=100.0, units="mg",
                  notes=""),
        ingestion("2C-B", t + 6 * hour, "ORAL", dose=1.0, units="capsule", notes="",
                  custom_unit_id=1),
        ingestion("MDMA", t + 7 * hour, "ORAL", dose=2.0, units="crystal", notes="",
                  custom_unit_id=2),
        ingestion("Homemade kava", t + 8 * hour, "ORAL", dose=5.0, units="g", notes="",
                  consumer_name="  Sam   Lee "),
        ingestion("Ketamine", t + 9 * hour, "INSUFFLATED", dose=20.0, units="mg", notes="",
                  stomach_fullness="HALFFULL"),
    ]
    busy = experience("01 March 2025", "Edited by hand.", creation_date=t + 30_000,
                      sort_date=t, ingestions=rows,
                      ratings=[rating("threePlus", t + hour), rating("plus")])
    # creationDate left out: its default is Instant.now(), which v11.11 never
    # writes but reads as the time of reading.
    empty = experience("02 March 2025", "No ingestions left.", creation_date=0,
                       sort_date=t + 86_400_000)
    del empty["creationDate"]
    units = [
        custom_unit(1, "MDMA", "Grey capsule", t - 86_400_000, "ORAL", False, False, "capsule",
                    None, "mg", "", dose=100.0),
        custom_unit(2, "MDMA", "Crystal", t - 86_400_000, "ORAL", False, False, "crystal",
                    None, "g", "", dose=0.1),
        custom_unit(1, "MDMA", "Second unit 1", t - 86_400_000, "ORAL", False, False, "tab",
                    None, "mg", "", dose=90.0),
        custom_unit(3, "Alcohol", "Empty glass", t - 86_400_000, "ORAL", False, False, "glass",
                    None, "g", "", dose=0.0),
        custom_unit(4, "Homemade kava", "Cup", 0, "ORAL", False, True, "cup", "cups", "g",
                    "Strong brew", dose=4.0, sd=1.0),
    ]
    del units[4]["creationDate"]
    return journal(
        experiences=[busy, empty],
        substance_companions=[companion("MDMA", "PINK"), companion("MDMA", "BLUE"),
                              companion("", "RED"), companion("Homemade kava", "GREEN")],
        custom_substances=[custom_substance("Homemade kava", "g", "Kava root."),
                           custom_substance("Homemade kava", "cup", "A second one."),
                           custom_substance("Ketamine", "mg", "Shadowed by the catalog.")],
        custom_units=units,
    )


# ---------------------------------------------------------------- large journal

# (name, route, units, doses, color) from Zadrya/Data sources/base/Substances.json
PROFILES = {
    "MDMA": ("ORAL", "mg", [80.0, 100.0, 120.0], "PINK"),
    "LSD": ("SUBLINGUAL", "µg", [75.0, 100.0, 150.0], "BLUE"),
    "Psilocybin mushrooms": ("ORAL", "mg Psilocybin", [10.0, 15.0, 20.0], "BROWN"),
    "Cannabis": ("SMOKED", "mg THC", [2.0, 5.0, 10.0], "GREEN"),
    "Alcohol": ("ORAL", "g", [14.0, 28.0, 42.0], "ORANGE"),
    "Caffeine": ("ORAL", "mg", [80.0, 100.0, 200.0], "YELLOW"),
    "Ketamine": ("INSUFFLATED", "mg", [30.0, 50.0, 75.0], "PURPLE"),
    "2C-B": ("ORAL", "mg", [15.0, 20.0], "MINT"),
    "Amphetamine": ("ORAL", "mg", [10.0, 20.0], "CYAN"),
    "Nicotine": ("BUCCAL", "mg", [2.0, 4.0], "TEAL"),
    "Kratom": ("ORAL", "g", [2.0, 3.0, 4.5], "DARK_OLIVE_GREEN"),
    "Melatonin": ("ORAL", "mg", [1.0, 3.0], "INDIGO"),
}
THEMES = [
    ["MDMA", "Alcohol", "Cannabis"],
    ["LSD", "Cannabis"],
    ["Psilocybin mushrooms"],
    ["Alcohol", "Nicotine"],
    ["Caffeine", "Amphetamine"],
    ["Ketamine", "Alcohol"],
    ["2C-B", "Cannabis"],
    ["Kratom", "Caffeine"],
    ["Melatonin"],
]
OPTIONS = ["minus", "plusMinus", "plus", "twoPlus", "threePlus", "fourPlus"]
NOTES = ["", "", "", "With food", "Redose", "Felt it quickly", "Weaker than expected"]
TEXTS = ["", "", "Good night.", "Stayed in, music and tea.", "Tired the next day."]
PLACES = [("Home", 41.387397, 2.168568), ("Park", None, None), ("Friend's flat", 41.4036, 2.1744)]
MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August",
          "September", "October", "November", "December"]


def large_journal():
    rng = random.Random(20261212)
    start = datetime(2023, 1, 6, 20, 0, tzinfo=timezone.utc)
    units = [
        custom_unit(1, "MDMA", "Grey capsule", ms("2022-12-20T12:00:00Z"), "ORAL", False, False,
                    "capsule", "capsules", "mg", "", dose=100.0),
        custom_unit(2, "Alcohol", "Wine glass", ms("2022-12-21T12:00:00Z"), "ORAL", True, True,
                    "glass", "glasses", "g", "175 mL at 12 %", dose=16.5, sd=2.0),
        custom_unit(3, "Alcohol", "Beer can", ms("2023-05-01T12:00:00Z"), "ORAL", False, False,
                    "can", "cans", "g", "330 mL at 5 %", dose=13.0),
    ]
    experiences = []
    used = set()
    day = start
    for index in range(50):
        day += timedelta(days=rng.randint(7, 21), minutes=rng.choice([-90, -30, 0, 45, 120]))
        theme = THEMES[index % len(THEMES)]
        first = int(day.timestamp()) * 1000
        rows = []
        time = first
        for substance in theme:
            route, unit, doses, _ = PROFILES[substance]
            used.add(substance)
            for _ in range(rng.choice([1, 1, 1, 2])):
                kwargs = {"units": unit, "notes": rng.choice(NOTES)}
                roll = rng.random()
                if roll < 0.12:
                    pass  # unknown dose: dose left out
                elif substance == "MDMA" and roll < 0.3:
                    kwargs.update(dose=rng.choice([0.5, 1.0]), units="capsule", custom_unit_id=1)
                elif substance == "Alcohol" and roll < 0.45:
                    kwargs.update(dose=float(rng.randint(1, 3)), units="can", custom_unit_id=3)
                else:
                    kwargs["dose"] = rng.choice(doses)
                estimate = rng.random() < 0.2
                if estimate and "dose" in kwargs and rng.random() < 0.5:
                    kwargs["sd"] = round(kwargs["dose"] * 0.2, 1)
                if rng.random() < 0.12:
                    kwargs["consumer_name"] = rng.choice(["Alex", "alex", "Sam", "Sam "])
                if substance == "Alcohol" and rng.random() < 0.3:
                    kwargs["end_time"] = time + rng.choice([2, 3]) * 3_600_000
                logged = time + rng.randint(5, 600) * 1000
                rows.append(ingestion(substance, time, route, estimate, creation_date=logged,
                                      **kwargs))
                time += rng.randint(30, 150) * 60_000
        ratings = []
        if rng.random() < 0.3:
            ratings.append(rating(rng.choice(OPTIONS[1:5]), first + 5_400_000))
        if rng.random() < 0.6:
            ratings.append(rating(rng.choice(OPTIONS[:5]), None, first + 86_400_000))
        notes = []
        for count in range(rng.choice([0, 0, 1, 2])):
            moment = first + (count + 1) * 2_700_000
            notes.append(timed_note(moment + 20_000, moment, rng.choice(
                ["Peak", "Drank water", "Calm", "Nauseous for a bit"]),
                PROFILES[theme[0]][3], rng.random() < 0.8))
        place = None
        if rng.random() < 0.3:
            name, lat, lon = rng.choice(PLACES)
            place = location(name, lat, lon)
        title = f"{day.day:02d} {MONTHS[day.month - 1]} {day.year}"
        experiences.append(experience(
            title, rng.choice(TEXTS), creation_date=rows[0]["creationDate"], sort_date=first,
            is_favorite=rng.random() < 0.1, ingestions=rows, location=place, ratings=ratings,
            timed_notes=notes))
    companions = [companion(name, PROFILES[name][3]) for name in PROFILES if name in used]
    return journal(experiences=experiences, substance_companions=companions,
                   custom_substances=[custom_substance("Homemade kava", "g", "")],
                   custom_units=units)


FIXTURES = {
    "empty-journal.json": (empty_journal, None),
    "concert-night.json": (concert_night, None),
    "locations.json": (locations, None),
    "custom-units.json": (custom_units, None),
    "doses-and-times.json": (doses_and_times, None),
    "consumer-names.json": (consumer_names, None),
    "fork-unknown-keys.json": (fork_unknown_keys, "    "),
    "large-journal.json": (large_journal, None),
    "edited-values.json": (edited_values, None),
}


def main(argv):
    check = argv[1:] == ["--check"]
    if argv[1:] and not check:
        print(__doc__, file=sys.stderr)
        return 2
    stale = []
    for name, (build, indent) in FIXTURES.items():
        text = encode(build(), indent)
        path = OUT / name
        if check:
            if not path.is_file() or path.read_text(encoding="utf-8") != text:
                stale.append(name)
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding="utf-8", newline="")
    if stale:
        print("pwj fixtures differ from tool/pwj_fixtures.py: " + ", ".join(stale)
              + " (run uv run --python 3.12 tool/pwj_fixtures.py)", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
