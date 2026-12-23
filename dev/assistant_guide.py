#!/usr/bin/env python3
"""Puts the list of words into scenario_box/assistant-guide.md. With --check it only says whether the guide is up to date.

assistant_guide.py --example <folder>   writes the guide's example mission as a pack, so that it can be checked like any other
"""
import json
import re
import sys
from pathlib import Path

import words_page

HOME = Path(__file__).resolve().parent.parent
GUIDE = HOME / "scenario_box/assistant-guide.md"


def with_words(guide):
    words = json.loads((HOME / "scenario_box/format/words.json").read_text("utf-8"))
    page = words_page.page(words)
    lists = page[page.index("A `?` marks"):].replace("\n## ", "\n### ")
    lists = lists.replace("[map.md](map.md)", "[Places and the map](#places-and-the-map)")
    lists = lists.replace("[format.md](format.md#unit-types-in-packjson-or-in-a-scenario)", "[Your own unit types](#your-own-unit-types)")
    return re.sub(r"(<!-- words:[^\n]*-->\n).*(<!-- /words -->)", lambda m: m[1] + lists + m[2], guide, flags=re.S)


def example(guide, folder):
    part = guide[guide.index("<!-- example -->"):guide.index("<!-- /example -->")]
    for name, text in re.findall(r"^`([a-z_/]+\.json)`\n\n```json\n(.*?)^```", part, re.S | re.M):
        path = Path(folder) / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, "utf-8", newline="\n")


if __name__ == "__main__":
    guide = GUIDE.read_text("utf-8")
    if "--example" in sys.argv:
        example(guide, sys.argv[sys.argv.index("--example") + 1])
    elif "--check" in sys.argv:
        if with_words(guide) != guide:
            sys.exit("scenario_box/assistant-guide.md is out of date. Run dev/assistant_guide.py")
    else:
        GUIDE.write_text(with_words(guide), "utf-8", newline="\n")
