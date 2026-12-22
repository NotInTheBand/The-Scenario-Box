#!/usr/bin/env python3
"""Plants one mistake at a time in a copy of the example, and makes sure check.py finds it."""
import shutil
import tempfile
import unittest
from pathlib import Path

from check import Check

EXAMPLE = Path(__file__).parent / "example" / "night_bridge"
S, L, C, P = "scenarios/bridge.json", "scenarios/long_way.json", "campaigns/night_bridge.json", "pack.json"

# File, right text, wrong text, and what the checker's answer has to contain.
MISTAKES = [
    (S, '"send": "column"', '"send": "colunm"', "colunm"),
    (S, '"wait": "0:40"', '"wait": 40', "minutes and seconds"),
    (S, '"who": "hale", "say": "@talk.taken.2"', '"who": "hail", "say": "@talk.taken.2"', "hail"),
    (S, '"after": "take_bridge"', '"after": "hold_bridge"', "waits for itself"),
    (S, '"do": "attack"', '"do": "atack"', "atack"),
    (S, ', "otherwise": true', "", "otherwise"),
    (S, '{ "send": "column" },', "", "no event ever sends"),
    (S, '"at": "ridge", "waits"', '"at": "hill", "waits"', "hill"),
    (S, "@talk.taken.1", "@talk.taken.9", "not in text"),
    (S, '"talk": "bridge_taken"', '"tlak": "bridge_taken"', "tlak"),
    (S, '"done": "take_bridge"', '"doen": "take_bridge"', "doen"),
    (L, '"remembered": "bridge_blown"', '"remembered": "bridge_blow"', "bridge_blow"),
    (L, '"text": "@long.take" }', '"text": "@long.take", "optional": true }', "Nothing can end"),
    (C, '"to": "long_way"', '"to": "long_road"', "long_road"),
    (C, '{ "ended": "lost", "to": "retry" }\n      ]\n    },', '{ "ended": "won", "to": "retry" }\n      ]\n    },', "is lost"),
    (S, ', "to": "ridge" }]', "}]", "filled in"),
    (S, '"stage": "attack",', '"stage": "atack",', "atack"),
    (S, '"seat": "support"', '"seat": "suport"', "suport"),
    (L, '"side": "east", "units": ["ifv"]', '"side": "north", "units": ["ifv"]', "north"),
    (S, '"rest": "1:30"', '"most": 4', 'needs "rest"'),
    (S, '"stays_true": "0:10"', '"stays_true": 10', "minutes and seconds"),
    (S, '"to": "ai"', '"to": "aii"', "aii"),
    (S, '"needs": []', '"needs": ["fogg"]', "fogg"),
    (S, '"heard_by"', '"herd_by"', "herd_by"),
    (S, '"expect": { "alive"', '"expect": { "alife"', "alife"),
    (S, '"within": "0:20"', '"within": 20', "minutes and seconds"),
    (P, '"bridge", "long_way"', '"bridge", "../long_way"', "can't be a name"),
]


class Example(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.pack = Path(folder.name) / "night_bridge"
        shutil.copytree(EXAMPLE, self.pack)

    def test_example_has_no_remarks(self):
        self.assertEqual(Check(self.pack).run(), [])

    def test_planted_mistakes(self):
        for name, right, wrong, answer in MISTAKES:
            with self.subTest(file=name, wrong=wrong):
                file = self.pack / name
                text = file.read_text("utf-8")
                self.assertIn(right, text)
                file.write_text(text.replace(right, wrong, 1), "utf-8")
                found = Check(self.pack).run()
                file.write_text(text, "utf-8")
                self.assertTrue(any(answer in f["text"] for f in found), found)

    def test_only_data(self):
        for name in ("main.gd", "thing.tres", "unknown.xyz"):
            with self.subTest(name=name):
                (self.pack / name).write_text("")
                found = Check(self.pack).run()
                (self.pack / name).unlink()
                self.assertTrue(any(f["file"] == name and f["level"] == "error" for f in found), found)


if __name__ == "__main__":
    unittest.main()
