#!/usr/bin/env python3
"""Makes docs/words.md from scenario_box/format/words.json. With --check it only says whether the page is up to date."""
import json
import sys
from pathlib import Path

HOME = Path(__file__).resolve().parent.parent
PAGE = HOME / "docs/words.md"


def code(value):
    return f"`{json.dumps(value, ensure_ascii=False)}`"


SCRIPTS = json.loads((HOME / "dev/script_examples.json").read_text("utf-8"))


def limits_of(w, f):
    least, most = w.get("least", {}).get(f), w.get("most", {}).get(f)
    return "" if least is None or abs(most) >= 1e9 else f"{least} to {most}"


def kind(k):
    return " or ".join(f"`{x}`" for x in k.split("|")) if "|" in k else k.replace("_", " ")


def takes(w, f, k):
    """What goes into a field of a word, with "or a list" where one of `lists` can stand, too."""
    return kind(k) + (" or list" if f in w.get("lists", []) else "")


def in_full(words, part):
    """Every word with all its fields, under its headings."""
    out = []
    for heading in dict.fromkeys(w["under"] for w in words[part].values()):
        out += [f"### {heading}", ""]
        for n, w in ((n, w) for n, w in words[part].items() if w["under"] == heading):
            out += [f"#### `{n}`", "", ("**Not built yet.** " if "soon" in w else "") + w["says"], ""]
            out += ["| | What goes in | Meaning |", "| --- | --- | --- |"]
            kinds = {n: w["takes"], **w.get("with", {}), **w.get("may", {})}
            for f, k in kinds.items():
                usual = w.get("usual", {}).get(f)
                more = [x for x in (limits_of(w, f), f"usually {code(usual)}" if usual is not None else "") if x]
                out.append(f"| `{f}`{'?' if f in w.get('may', {}) else ''} | {takes(w, f, k)}{' (' + ', '.join(more) + ')' if more else ''} | {'Not built yet. ' if f in w.get('soon_fields', []) else ''}{w['fields'][f]} |")
            out += ["", "```json", json.dumps(w["example"], ensure_ascii=False), "```", "```lua", SCRIPTS[part][n], "```", ""]
            if "wakes" in w:
                out += [f"Noticed: {w['wakes'][0].lower() + w['wakes'][1:]}", ""]
            if "gives" in w:
                out += [f"Gives a result: {kind(w['gives'])}. `as` names it.", ""]
            out += [f"- **Not:** {m['wrong']}. **But:** {m['right']}." for m in w.get("mistakes", [])] + [""] * ("mistakes" in w)
    return out


def rows(words):
    for word, w in words.items():
        more = [f"`{f}`" for f in w.get("with", {})] + [f"`{f}`?" for f in w.get("may", {})]
        yield f"| `{word}` | {w.get('says', '')} | {', '.join(more)} | {code(w['example']) if 'example' in w else ''} |"


def span(field, own):
    f = {**field, **own}
    if f["type"] == "choice":
        return " or ".join(f"`\"{c}\"`" for c in f["choices"])
    if f["type"] == "size":
        return "[front, depth], {} x {} to {} x {} m".format(*f["least"], *f["most"])
    if f["type"] == "degrees" and f.get("step") == 90:
        return "0, 90, 180 or 270"
    if f.get("step") == 100:
        return "0 or 100"
    if f["type"] == "side":
        return "a side"
    if f["type"] == "text":
        return "a text"
    if f["type"] == "yes_no":
        return "true or false"
    if f["type"] == "ramps":
        return f"list of `{{ \"at\": [x, z], \"width\": {f['usual']} }}`, {f['least']} to {f['most']} m wide"
    if f["least"] == f["most"]:
        return f"always {f['least']}"
    return f"{f['least']} to {f['most']}"


SHAPES = {"line": "`points`", "area": "`outline`", "spot": "`at`", "circle": "`at`", "box": "`at`"}


def map_rows(layer, about, fields):
    for kind, k in (about.get("kinds") or {None: {}}).items():
        both = {**about, **k}
        needs = both.get("needs", [])
        more = [f"`{f}`{'' if f in needs else '?'} ({span(fields[f], own)})" for f, own in both.get("fields", {}).items()]
        yield f"| `{layer}` | {f'`{kind}`' if kind else ''} | {both['one']} | {', '.join([SHAPES[both['shape']], *more])} |"


def types_part(words):
    t = words["unit_types"]
    out = ["## Unit types", "", "What an entry under `unit_types` may change, beside `from`, `name` and `about`. How they work is in "
           "[format.md](format.md#unit-types-in-packjson-or-in-a-scenario). In percent, 100 is the normal unit. What isn't written stays as in `from`.", "",
           "| Field | Meaning | For | It can be | Such as |", "| --- | --- | --- | --- | --- |"]
    can = {"skill": "a skill", "yes_no": "true or false", "mark": "a mark", "model": "a vehicle", "roles": f"a list of roles, 1 to {words['limits']['men_in_type']} men"}
    for n, f in t["fields"].items():
        out.append(f"| `{n}` | {f['says']} | {' and '.join(f['for'])} | "
                   f"{can.get(f['type']) or '{} to {}{}'.format(f['least'], f['most'], ' percent' if f['type'] == 'percent' else '')} | `{json.dumps(f['example'])}` |")
    out += ["", "- **Roles:** " + ". ".join(f"`{n}`: {r['says']}" for n, r in t["roles"].items()) + ".",
            "- **Skills,** from the lowest: " + ". ".join(f"`{n}`: {s}" for n, s in words["skills"].items()) + ".",
            "- **Marks:** " + ", ".join(f"`{m}`" for m in t["marks"]) + ".",
            "- **Vehicles:** " + ", ".join(f"`{n}` (from `{u}`)" for n, u in t["models"].items()) + ".",
            "- **An example:** `" + json.dumps(t["example"], ensure_ascii=False) + "`",
            "- **Common mistakes:** " + " ".join(t["mistakes"])]
    return out + [""]


def map_part(words):
    m = words["map"]
    out = ["## Things on the map", "", "How they work is in [map.md](map.md). Metres, and degrees clockwise from north.", "",
           "| Part of `map` | `kind` | Meaning | In it |", "| --- | --- | --- | --- |"]
    for layer, about in m["layers"].items():
        out += map_rows(layer, about, m["fields"])
    return out + [""]


def limits_part(x):
    def rows(fields):
        return ["", "| Field | It can be | Meaning |", "| --- | --- | --- |",
                *(f"| `{n}` | {f['kind'].replace('|', ' or ')}{', {} to {}'.format(f['least'], f['most']) if 'least' in f else ''}"
                  f"{', usually ' + code(f['usual']) if 'usual' in f else ''} | {f['says']} |" for n, f in fields.items()), ""]
    out = ["### Limits", "", ("**Not built yet.** " if "soon" in x else "") + x["about"], "", x["resources"]["about"], *rows(x["resources"]["fields"])]
    out += [x["can"]["about"], *rows(x["can"]["fields"]), "| `do` | What it is | Fields it has beside `name`, `costs`, `most` and `rest` |", "| --- | --- | --- |"]
    out += [f"| `{n}` | {d['says']} | {', '.join(f'`{f}`' for f in d['may'])} |" for n, d in x["do"].items()]
    return out + ["", "An example: `\"gods_eye\": " + json.dumps(x["example"]) + "`", ""]


def page(words):
    out = ["# Every word a scenario may use", "",
           "Made from `scenario_box/format/words.json` by `dev/words_page.py`. Change it there. How the files fit together is in "
           "[format.md](format.md).", "", "A `?` marks what can be left out.", ""]
    for title, part, intro in (
            ("Conditions", "conditions", "Used in `when`, `wait_until`, `if`, `while` and `expect`."),
            ("Steps", "steps", "Used in `do`, one after the other. `\"meanwhile\": true` lets the next step begin without waiting for this one.")):
        out += [f"## {title}", "", intro, "", *in_full(words, part)]
    out += ["## Kinds", "", "What goes into a field.", "", "| Kind | |", "| --- | --- |", *(f"| {n.replace('_', ' ')} | {s} |" for n, s in words["kinds"].items()), ""]
    out += ["## Sums", "", words["sums"]["about"], "", "| | |", "| --- | --- |", *(f"| `{n}` | {'Not built yet. ' if n in words['sums'].get('soon', []) else ''}{s} |" for n, s in words["sums"]["may"].items()), ""]
    out += [f"- **Not:** {m['wrong']}. **But:** {m['right']}." for m in words["sums"]["mistakes"]] + [""]
    out += ["## Blanks that are filled in for you", "", *(f"- `${n}`: {b['says']}" for n, b in words["blanks"].items()), ""]
    for n, p in words["parts"].items():
        out += [f"## {n.capitalize()}", "", ("**Not built yet.** " if "soon" in p else "") + p["about"], "", "| Field | What goes in | Meaning |", "| --- | --- | --- |"]
        out += [f"| `{f}` | {kind(x['kind'])}{' (' + str(x['least']) + ' to ' + str(x['most']) + ')' if 'least' in x else ''}{', usually ' + code(x['usual']) if 'usual' in x else ''} | {x['says']}{' Not built yet.' if 'soon' in x else ''} |" for f, x in p["fields"].items()]
        out += [""] + (["```json", json.dumps(p["example"], ensure_ascii=False), "```", ""] if "example" in p else [])
    out += ["## Ready-made steps", "", ("**Not built yet.** " if "soon" in words["ready"] else "") + words["ready"]["about"], ""]
    out += [f"- `{n}` with {', '.join(f'`{b}` ({k})' for b, k in o['blanks'].items())}: {o['says']}" for n, o in words["ready"]["own_steps"].items()] + [""]
    out += rest(words)
    return "\n".join(out) + "\n"


# In the guide for assistants one line in its table of fields says it, because there is little room.
def vehicle_part(words):
    return ["## Who sits in a vehicle", "", words["dismount"]["about"], ""]


def rest(words):
    out = ["## Goals", "", "The `do` of a goal.", "", "| Word | Meaning | Also in it |", "| --- | --- | --- |"]
    out += [r.rsplit("|", 2)[0] + "|" for r in rows(words["goals"])]
    out += ["", "## Orders", "", "The `do` of an order.", "", "| Word | Meaning | Needs |", "| --- | --- | --- |"]
    out += [f"| `{n}` | {'Not built yet. ' if 'soon' in o else ''}{o['says']} | {' or '.join(f'`{x}`' for x in o['needs'])} |" for n, o in words["orders"].items()]
    out += ["", "## Units", "", "`\"rifles\"` is a whole one, `\"rifles:6\"` is one with exactly 6 men. How many men a whole one has may differ in the game.", "",
            "| Word | Meaning |", "| --- | --- |", *(f"| `{n}` | {u['says']} |" for n, u in words["units"].items())]
    out += ["", *types_part(words), *map_part(words)]
    r = words["radio"]
    out += ["## The player's radio", "", r["about"], "", "| Field in `radio` | It can be | Meaning |", "| --- | --- | --- |"]
    out += [f"| `{n}`? | {f['kind'].replace('_', ' ')}{', {} to {}'.format(f['least'], f['most']) if 'least' in f else ''} | {f['says']} |" for n, f in r["fields"].items()]
    out += ["", "An example: `\"radio\": " + json.dumps(r["example"]) + "`", ""]
    out += vehicle_part(words)
    e = words["gods_eye"]
    out += ["## Gods Eye View", "", e["about"], "", "| Part | What the host can do with it |", "| --- | --- |", *(f"| `{n}` | {x['says']} |" for n, x in e["parts"].items())]
    out += ["", "An example: `\"gods_eye\": " + json.dumps(e["example"]) + "`", "", *(limits_part(e["limits"]) if "limits" in e else [])]
    d = words["difficulty"]
    out += ["## Difficulty", "", d["about"], "", "| Level | Meaning | What it changes by itself |", "| --- | --- | --- |"]
    out += [f"| `{n}` | {x['says']} | {code(d['usual'][n]) if n in d['usual'] else 'Nothing, ever'} |" for n, x in d["levels"].items()]
    out += ["", "An example: `" + json.dumps(d["example"]) + "`", "", *(f"- {m}" for m in d["mistakes"]), ""]
    s = words["sound_kinds"]
    out += ["## Kinds of sounds", "", s["about"], "", "| `kind` | Meaning | `loudness` | `reach` | `carries` | `vary` | Heard at once |", "| --- | --- | --- | --- | --- | --- | --- |"]
    out += [f"| `{n}` | {x['says']} | {x['loudness']} | {x['reach']} | {x['carries']} | {x['vary']} | {x['at_once']} |" for n, x in s["of"].items()] + [""]
    out += ["## Short lists", ""]
    for title, part in (("Protection of a person", "protections"), ("Skill", "skills"), ("Temper", "tempers"), ("Sign", "signs"), ("How people talk, `talking`", "talkings"), ("Where sounds are heard from, `hear_from`", "hear_from"), ("Noise", "noises"), ("Owner of a group", "owners"), ("Who leads a side, `led_by`", "led_by"), ("What a scenario `needs`", "needs")):
        out.append(f"- **{title}:** " + " ".join(f"`{n}`: {s}" for n, s in words[part].items()))
    out += [f"- **Sizes:** {', '.join(words['sizes'])}. **Inks:** {', '.join(words['inks'])}.", "", "## Limits", "",
            "A scenario from a stranger mustn't freeze the game, so there are upper limits.", "", "| What | At most |", "| --- | --- |"]
    out += [f"| {n.replace('_', ' ')} | {v} |" for n, v in words["limits"].items()]
    return out


if __name__ == "__main__":
    text = page(json.loads((HOME / "scenario_box/format/words.json").read_text("utf-8")))
    if "--check" in sys.argv:
        if not PAGE.exists() or PAGE.read_text("utf-8") != text:
            sys.exit("docs/words.md is out of date. Run dev/words_page.py")
    else:
        PAGE.write_text(text, "utf-8", newline="\n")
