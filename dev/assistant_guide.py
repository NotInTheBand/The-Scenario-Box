#!/usr/bin/env python3
"""Makes scenario_box/assistant-guide.md from dev/guide.md, the list of words and dev/recipes, and assistant-guide-maps.md from dev/guide-maps.md. With --check it only says whether it is up to date.

assistant_guide.py --example <folder>   writes the guide's example mission as a pack, so that it can be checked like any other
assistant_guide.py --all <file>         writes the guide as it will be once every word is built

Words with "soon" aren't built yet, so the guide says nothing about them, and leaves out the recipes that use them.
"""
import json
import re
import sys
from pathlib import Path

import words_page

HOME = Path(__file__).resolve().parent.parent
GUIDE = HOME / "scenario_box/assistant-guide.md"
MAPS = HOME / "scenario_box/assistant-guide-maps.md"
MOST = 88 * 1024       # so that it fits into one message to an assistant
TOLD = {"name", "side", "soldier", "class", "if_dead", "voice", "picture"}        # the guide explains these in its own words
ON_THE_MAP = {"works", "buildings", "changes", "props", "props_metres", "clearings", "crossings", "yards", "craters", "line_points", "line_metres", "map_points", "towns", "roads", "rivers", "woods", "plateaus", "hills", "lakes", "fords", "fields", "pieces", "desk_positions", "watched_groups"}
OF_THE_PACK = {"with_mods", "mod_data_kb", "mod_data_values", "pack_kb", "languages", "campaigns", "scenarios"}      # nobody who writes one scenario comes near these


def word_list(everything):
    words = json.loads((HOME / "scenario_box/format/words.json").read_text("utf-8"))

    def left(v):
        if not isinstance(v, dict):
            return v
        if not everything and "may" in v and isinstance(v.get("soon", v.get("soon_fields")), list):
            later = v.get("soon", v.get("soon_fields"))
            v = {**{k: {f: x for f, x in part.items() if f not in later} if isinstance(part, dict) else part for k, part in v.items()}, "soon": True}
        return {k: left(x) for k, x in v.items() if k not in ("soon", "soon_fields") and (everything or not (isinstance(x, dict) and "soon" in x))}
    return {k: v if k == "map" else left(v) for k, v in words.items() if everything or not (isinstance(v, dict) and v.get("soon") is True)}


def built(words):
    """The names that "with:" can ask for."""
    return {*words["conditions"], *words["steps"], *words["parts"], *words["parts"]["people"]["fields"], *({"ready", "unit_types"} & words.keys())}


def choose(text, names):
    text = re.sub(r"<!-- with: (\w+) -->\n(.*?)<!-- /with -->\n?", lambda m: m[2] if m[1] in names else "", text, flags=re.S)
    return re.sub(r"<!-- without: (\w+) -->\n(.*?)<!-- /without -->\n?", lambda m: "" if m[1] in names else m[2], text, flags=re.S)


def recipes(words, everything):
    everywhere = json.loads((HOME / "scenario_box/format/words.json").read_text("utf-8"))
    soon = {n for part in ("conditions", "steps", "orders") for n, w in everywhere[part].items() if "soon" in w}
    # How the script writes what has no brackets of its own.
    marks = {"if": r"\bif\b", "each": r"\bipairs\(", "repeat": r"\bfor \w+ = ", "while": r"\bwhile\b", "let": r"\blocal \w+ = (?!nearest|order)", "is": r"(?!)", "break": r"\bbreak\b", "return": r"\breturn\b", "aside": r"(?!)"}
    out = []
    for path in sorted((HOME / "dev/recipes").glob("*.lua")):
        title, text = path.read_text("utf-8").removeprefix("-- ").split("\n", 1)
        needs = {n for n in soon if re.search(marks.get(n, rf"\b{n}\(|\"{n}\""), text)}
        if everything or not needs:
            out += [f"**{title}**" if title.endswith(".") else title, "", "```lua", text.rstrip(), "```", ""]
    return "\n".join(out).rstrip()


def short_list(words):
    """All words in short: what it means, what goes in, and both ways to write it."""
    out = ["A `?` marks what can be left out. In brackets stands what goes in: first the thing itself, then its other fields.", "",
           "The examples are in the script's way of writing. In the file, `enters(\"bridge\", \"column\", \"half\")` is `{ \"enters\": \"bridge\", \"who\": \"column\", \"share\": \"half\" }`: "
           "the word with the thing itself, then each field by its name, with times as `\"0:30\"`.", ""]
    for title, part, intro in (("Conditions", "conditions", "For `when`, `wait_until`, `if`, `while` and `expect`."), ("Steps", "steps", "For `do`. `\"meanwhile\": true` lets the next step begin without waiting for this one.")):
        out += [f"### {title}", "", intro, ""]
        for n, w in words[part].items():
            if n == "aside":        # only for the editor
                continue
            fields = [(f, k, "") for f, k in w.get("with", {}).items()] + [(f, k, "?") for f, k in w.get("may", {}).items()]
            told = ", ".join(f"`{f}`{q} ({' or '.join(k.split('|')).replace('_', ' ')}{' or list' if f in w.get('lists', []) else ''}{': ' + words_page.limits_of(w, f) if words_page.limits_of(w, f) else ''})" for f, k, q in fields)
            script = words_page.SCRIPTS[part][n]
            show = script if "\n" not in script else json.dumps(w["example"], ensure_ascii=False)
            limit = words_page.limits_of(w, n)
            out.append(f"- **`{n}`** ({w['takes'].replace('_', ' ')}{' or list' if n in w.get('lists', []) else ''}{': ' + limit if limit else ''}{', ' + told if told else ''}) {w['says']} `{show}`")
        out.append("")
    out += ["### What goes in", "", *(f"- {n.replace('_', ' ')}: {s}" for n, s in words["kinds"].items() if n in used_kinds(words)), ""]
    if "is" in words["conditions"]:
        out += ["### Sums", "", words["sums"]["about"], "", *(f"- `{n}`: {s}" for n, s in words["sums"]["may"].items()), ""]
    rest = "\n".join(words_page.rest(words))
    rest = rest[:rest.index("## Limits")]
    rest = rest.replace("\n".join(words_page.map_part(words)), "")       # they are on the page about maps
    rest = rest.replace("\n".join(words_page.vehicle_part(words)), "")   # one line in the table of fields says it
    rest = "\n".join(l for l in rest.split("\n") if not l.startswith(("- **Protection", "- **Skill", "- **Temper", "- **Sign:", "- **How people talk", "- **Noise:")))       # they stand with the people
    rest = rest.replace("\n## ", "\n### ").replace("## Goals", "### Goals", 1)
    if "unit_types" in words:
        rest = re.sub(r"### Unit types\n.*?(?=\n### )", lambda m: unit_types(words), rest, flags=re.S)
    out.append(rest.rstrip())
    limits = words["limits"]
    out += ["", "### Limits", "", "At most: " + ", ".join(f"{n.replace('_', ' ')} {v}" for n, v in limits.items() if n not in ON_THE_MAP | OF_THE_PACK) + ".", "", "### Often written wrongly", ""]
    for part in ("conditions", "steps"):
        for w in words[part].values():
            out += [f"- Not: {m['wrong']}. But: {m['right']}." for m in w.get("mistakes", [])[:1]]       # the first is the commonest; all are in docs/words.md
    return "\n".join(out)


def unit_types(words):
    """The table of the word page as a short list."""
    t = words["unit_types"]
    out = ["### Unit types", "", "What an entry under `unit_types` may change, beside `from`, `name` and `about`, see [Your own unit types](#your-own-unit-types). In percent, 100 is the normal unit. What isn't written stays as in `from`.", ""]
    for n, f in t["fields"].items():
        span = f"{f['least']} to {f['most']}{' percent' if f['type'] == 'percent' else ''}" if "least" in f else f["type"].replace("_", " ")
        out.append(f"- `{n}` ({span}{', also for vehicles' if len(f['for']) > 1 else ', only for vehicles' if f['for'] == ['vehicles'] else ''}): {f['says']}")
    return "\n".join(out + ["", "- **Roles:** " + ", ".join(f"`{n}`" + (" (two men)" if r["men"] == 2 else "") for n, r in t["roles"].items()) + ".",
                            "- **Skills,** from the lowest: " + ", ".join(f"`{n}`" for n in words["skills"]) + ".",
                            "- **Marks:** " + ", ".join(f"`{m}`" for m in t["marks"]) + ".",
                            "- **Vehicles:** " + ", ".join(f"`{n}` (from `{u}`)" for n, u in t["models"].items()) + ".",
                            "- **Common mistakes:** " + " ".join(t["mistakes"])]) + "\n"


def used_kinds(words):
    used = set()
    for part in ("conditions", "steps"):
        for w in words[part].values():
            used |= {w["takes"], *w.get("with", {}).values(), *w.get("may", {}).values()}
    return (used | {"list"}) - {"event", "goal", "talk", "stage", "own_step", "side", "post", "order", "owner", "size", "ink", "protection", "skill", "temper", "sign", "noise", "talking", "conditions", "condition", "steps"}


def fields(words, part):
    return "\n".join(f"- `{f}`: {x['says']}" + (" " + " ".join(f"`{n}`: {s}" for n, s in words[x["kind"] + "s"].items()) if x["kind"] + "s" in words else "")
                     for f, x in words["parts"].get(part, {"fields": {}})["fields"].items() if f not in TOLD)


def made(everything=False):
    words = word_list(everything)
    text = (HOME / "dev/guide.md").read_text("utf-8")
    text = choose(text[text.index("-->\n") + 4:], built(words))
    text = re.sub(r"<!-- fields: (\w+) -->", lambda m: fields(words, m[1]), text)
    if "ready" in words:
        text = text.replace("<!-- ready -->", "\n".join(f"- `{n}` ({', '.join(f'`{b}`: {k}' for b, k in o['blanks'].items())}): {o['says']}" for n, o in words["ready"]["own_steps"].items()))
    text = text.replace("<!-- recipes -->", recipes(words, everything)).replace("<!-- words -->", short_list(words))
    return "<!-- Made by dev/assistant_guide.py from dev/guide.md and format/words.json. Don't change it here. -->\n" + re.sub(r"\n{3,}", "\n\n", text)


def made_maps():
    text = (HOME / "dev/guide-maps.md").read_text("utf-8")
    things = "\n".join(words_page.map_part(word_list(False))).replace("How they work is in [map.md](map.md). ", "")
    return "<!-- Made by dev/assistant_guide.py from dev/guide-maps.md and format/words.json. Don't change it here. -->\n" + text[text.index("-->\n") + 4:].replace("<!-- things -->", things.strip())


def example(guide, folder):
    part = guide[guide.index("<!-- example -->"):guide.index("<!-- /example -->")]
    for name, text in re.findall(r"^`([a-z_/]+\.json)`\n\n```json\n(.*?)^```", part, re.S | re.M):
        path = Path(folder) / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, "utf-8", newline="\n")


if __name__ == "__main__":
    if "--example" in sys.argv:
        example(GUIDE.read_text("utf-8"), sys.argv[sys.argv.index("--example") + 1])
    elif "--all" in sys.argv:
        Path(sys.argv[sys.argv.index("--all") + 1]).write_text(made(True), "utf-8", newline="\n")
    else:
        pages = {GUIDE: made(), MAPS: made_maps()}
        for size in (*(len(text.encode()) for text in pages.values()), len(made(True).encode())):
            if size > MOST:
                sys.exit(f"The guide would have {size} bytes, and at most {MOST} are allowed.")
        if "--check" in sys.argv:
            for path, text in pages.items():
                if not path.exists() or path.read_text("utf-8") != text:
                    sys.exit(f"scenario_box/{path.name} is out of date. Run dev/assistant_guide.py")
        else:
            for path, text in pages.items():
                path.write_text(text, "utf-8", newline="\n")
