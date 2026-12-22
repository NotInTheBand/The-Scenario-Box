#!/usr/bin/env python3
"""Makes docs/words.md from scenario_box/format/words.json. With --check it only says whether the page is up to date."""
import json
import sys
from pathlib import Path

HOME = Path(__file__).resolve().parent.parent
PAGE = HOME / "docs/words.md"


def code(value):
    return f"`{json.dumps(value, ensure_ascii=False)}`"


def rows(words):
    for word, w in words.items():
        more = [f"`{f}`" for f in w.get("with", {})] + [f"`{f}`?" for f in w.get("may", {})]
        yield f"| `{word}` | {w.get('says', '')} | {', '.join(more)} | {code(w['example']) if 'example' in w else ''} |"


def page(words):
    out = ["# Every word a scenario may use", "",
           "Made from `scenario_box/format/words.json` by `dev/words_page.py`. Change it there. How the files fit together is in "
           "[format.md](format.md).", "", "A `?` marks what can be left out.", ""]
    for title, part, intro in (
            ("Conditions", "conditions", "Used in `when`, `wait_until` and `expect`."),
            ("Steps", "steps", "Used in `do`, one after the other. `\"meanwhile\": true` lets the next step begin without waiting for this one.")):
        out += [f"## {title}", "", intro, "", "| Word | Meaning | Also in it | Example |", "| --- | --- | --- | --- |", *rows(words[part]), ""]
    out += ["## Goals", "", "The `do` of a goal.", "", "| Word | Meaning | Also in it |", "| --- | --- | --- |"]
    out += [r.rsplit("|", 2)[0] + "|" for r in rows(words["goals"])]
    out += ["", "## Orders", "", "The `do` of an order.", "", "| Word | Meaning | Needs |", "| --- | --- | --- |"]
    out += [f"| `{n}` | {o['says']} | {' or '.join(f'`{x}`' for x in o['needs'])} |" for n, o in words["orders"].items()]
    out += ["", "## Units", "", "`\"rifles\"` is a whole one, `\"rifles:6\"` is one with exactly 6 men. How many men a whole one has may differ in the game.", "",
            "| Word | Meaning |", "| --- | --- |", *(f"| `{n}` | {u['says']} |" for n, u in words["units"].items())]
    out += ["", "## Short lists", ""]
    for title, part in (("Owner of a group", "owners"), ("Who leads a side, `led_by`", "led_by"), ("What a scenario `needs`", "needs")):
        out.append(f"- **{title}:** " + " ".join(f"`{n}`: {s}" for n, s in words[part].items()))
    out += [f"- **Sizes:** {', '.join(words['sizes'])}. **Inks:** {', '.join(words['inks'])}.", "", "## Limits", "",
            "A scenario from a stranger mustn't freeze the game, so there are upper limits.", "", "| What | At most |", "| --- | --- |"]
    out += [f"| {n.replace('_', ' ')} | {v} |" for n, v in words["limits"].items()]
    return "\n".join(out) + "\n"


if __name__ == "__main__":
    text = page(json.loads((HOME / "scenario_box/format/words.json").read_text("utf-8")))
    if "--check" in sys.argv:
        if not PAGE.exists() or PAGE.read_text("utf-8") != text:
            sys.exit("docs/words.md is out of date. Run dev/words_page.py")
    else:
        PAGE.write_text(text, "utf-8", newline="\n")
