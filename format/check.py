#!/usr/bin/env python3
"""Draft checker for Scenario Box packs. It shows that the format can be checked without the game.

It looks for mistakes in your own pack. It isn't a safety check for packs from strangers.

check.py <pack folder> [--json]     Exit code 0 means no errors were found, not that the scenario is fun or can be won.
"""
import difflib
import json
import re
import sys
from pathlib import Path

ORDERS = {"defend", "attack", "hold", "move", "patrol", "garrison", "ambush", "withdraw", "general"}
TASKS = {"take", "hold", "defend", "destroy", "reach", "keep_alive", "escort", "survive"}
WHEN = {"after": "time", "done": "objectives", "failed": "objectives", "started": "objectives", "gone": "groups",
        "half": "groups", "enters": "places", "holds": "places", "remembered": "remember", "said": "talks",
        "alive": "groups", "arrived": "groups", "chance": None, "switch": None, "count": None}
OWNERS = {"story", "ai", "player", "frozen"}
NEEDS = {"bases", "fog"}
# Every entry the draft knows. Anything else is kept, and mentioned.
KNOWN = {
    "": "format version title about minutes map sides seats stages places groups objectives briefing talks events own_steps "
        "needs endings tried_with",
    "groups": "side units at people seat waits order owner", "seats": "side name if_empty",
    "objectives": "do place group person for after text optional", "events": "stage when do stays_true repeat",
    "talks": "kind heard_by lines then_ask"}
STEPS = {"talk": "talks", "send": "groups", "order": "groups", "start": "objectives", "finish": "objectives",
         "fail": "objectives", "wait": "time", "card": "text", "note": "text", "remember": None, "switch": None,
         "count": None, "end": None, "fire": "places", "smoke": "places", "look": "places", "draw": None, "stage": "stages", "use": "own_steps",
         "owner": "groups", "remove": "groups", "explode": "places", "expect": None}
TIME = re.compile(r"^\d{1,3}:[0-5]\d$")
DATA = {".json", ".ogg", ".png"}
NAME = re.compile(r"^[a-z0-9_]+$")


class Check:
    def __init__(self, root):
        self.root, self.found, self.texts, self.used = root, [], {}, set()

    def say(self, level, file, where, text, near=None):
        self.found.append({"level": level, "file": file, "where": where, "text": text, **({"near": near} if near else {})})

    def load(self, name):
        try:
            data = json.loads((self.root / name).read_text("utf-8"))
        except FileNotFoundError:
            return self.say("error", name, "", "This file is missing.")
        except json.JSONDecodeError as e:
            return self.say("error", name, f"line {e.lineno}", f"This isn't valid JSON: {e.msg}.")
        if not isinstance(data, dict):
            return self.say("error", name, "", "This has to be a JSON object.")
        return data

    def known(self, file, where, word, among, what):
        if word in among:
            return True
        near = difflib.get_close_matches(str(word), [str(a) for a in among], 1)
        self.say("error", file, where, f"There is no {what} called \"{word}\".", near[0] if near else None)
        return False

    def text(self, file, where, value):
        if not isinstance(value, str):
            return self.say("error", file, where, "Text is missing here.")
        if value.startswith("@"):
            self.used.add(value[1:])
            for lang, table in self.texts.items():
                if value[1:] not in table:
                    self.say("error" if lang == self.first else "note", file, where, f"The text {value} is not in text/{lang}.json.")

    def time(self, file, where, value):
        if not (isinstance(value, str) and TIME.match(value)):
            self.say("error", file, where, f"A time is written as minutes and seconds, like \"2:30\", not {value!r}.")

    def ref(self, s, file, where, kind, value):
        if kind == "time":
            self.time(file, where, value)
        elif kind == "text":
            self.text(file, where, value)
        elif kind == "remember":
            self.known(file, where, value, self.remember, "remembered value")
        elif kind:
            if not (isinstance(value, str) and value.startswith("$")):
                self.known(file, where, value, s.get(kind, {}), kind[:-1].replace("_", " "))

    def when(self, s, file, where, w):
        if not isinstance(w, dict) or len(w) == 0:
            return self.say("error", file, where, "This event has no condition.")
        for key in ("all", "any"):
            if key in w:
                for i, e in enumerate(w[key]):
                    self.when(s, file, f"{where}.{key}[{i}]", e)
                return
        if "not" in w:
            return self.when(s, file, where + ".not", w["not"])
        word = next((k for k in w if k in WHEN), None)
        if word is None:
            return self.known(file, where, next(iter(w)), WHEN, "condition")
        self.ref(s, file, where, WHEN[word], w[word])

    def talk(self, s, file, where, t):
        for i, line in enumerate(t.get("lines", [])):
            self.known(file, f"{where}.lines[{i}]", line.get("who"), self.people, "person")
            self.text(file, f"{where}.lines[{i}]", line.get("say"))
            if "look" in line:
                self.known(file, f"{where}.lines[{i}]", line["look"], s.get("places", {}), "place")
        ask = t.get("then_ask")
        if ask:
            self.text(file, where + ".then_ask", ask.get("text"))
            self.time(file, where + ".then_ask", ask.get("within"))
            if sum(bool(c.get("otherwise")) for c in ask.get("choices", [])) != 1:
                self.say("error", file, where + ".then_ask", "Exactly one choice needs \"otherwise\": true, for when nobody answers.")
            for c in ask.get("choices", []):
                self.text(file, where + ".then_ask", c.get("say"))
                for name in c.get("set", {}):
                    self.known(file, where + ".then_ask", name, self.remember, "remembered value")

    def steps(self, s, file, where, steps):
        for i, step in enumerate(steps):
            at = f"{where}[{i}]"
            word = next((k for k in step if k in STEPS), None)
            if word is None:
                self.known(file, at, next(iter(step), ""), STEPS, "step")
                continue
            self.ref(s, file, at, STEPS[word], step[word])
            if word == "owner":
                self.known(file, at, step.get("to"), OWNERS, "owner")
            if word == "end":
                self.known(file, at, step[word], self.endings, "ending")
            if word == "expect":
                self.when(s, file, f"{at}.expect", step[word])
                self.time(file, at, step.get("within"))
            if word == "use":
                for blank, kind in s.get("own_steps", {}).get(step[word], {}).get("blanks", {}).items():
                    if blank not in step:
                        self.say("error", file, at, f"The blank \"{blank}\" isn't filled in.")
                    else:
                        self.ref(s, file, at, kind + "s", step[blank])

    def scenario(self, name):
        file = f"scenarios/{name}.json"
        s = self.load(file)
        if s is None:
            return
        self.text(file, "title", s.get("title"))
        for part, words in KNOWN.items():
            for n, entry in (s.get(part, {}).items() if part else [("", s)]):
                for key in set(entry) - set(words.split()) - {"note"}:
                    near = difflib.get_close_matches(key, words.split(), 1)
                    self.say("note", file, f"{part}.{n}".strip("."), f"The draft doesn't know \"{key}\". It is kept but does nothing.",
                             near[0] if near else None)
        for need in s.get("needs", []):
            self.known(file, "needs", need, NEEDS, "need")
        self.endings = {"won", "lost", *s.get("endings", [])}
        places, groups = s.get("places", {}), s.get("groups", {})
        sent = {step["send"] for e in s.get("events", {}).values() for step in e.get("do", []) if "send" in step}
        for n, g in groups.items():
            at = f"groups.{n}"
            self.known(file, at, g.get("side"), s.get("sides", {}), "side")
            self.known(file, at, g.get("at"), places, "place")
            if "order" in g:
                if self.known(file, at + ".order", g["order"].get("do"), ORDERS, "order") and "place" in g["order"]:
                    self.known(file, at + ".order", g["order"]["place"], places, "place")
            if "owner" in g:
                self.known(file, at + ".owner", g["owner"], OWNERS, "owner")
            if "seat" in g:
                self.known(file, at, g["seat"], s.get("seats", {}), "seat")
            for p in g.get("people", []):
                self.known(file, at, p, self.people, "person")
            if g.get("waits") and n not in sent:
                self.say("warning", file, at, "This group waits, but no event ever sends it.")
        for n, o in s.get("objectives", {}).items():
            at = f"objectives.{n}"
            self.known(file, at, o.get("do"), TASKS, "task")
            self.text(file, at, o.get("text"))
            for key, kind in (("place", "places"), ("group", "groups"), ("after", "objectives"), ("for", "time")):
                if key in o:
                    self.ref(s, file, at, kind, o[key])
            seen, step = {n}, o.get("after")
            while step in s["objectives"]:
                if step in seen:
                    self.say("error", file, at, "This objective waits for itself, so it can never begin.")
                    break
                seen.add(step)
                step = s["objectives"][step].get("after")
        ends = any("end" in step for e in s.get("events", {}).values() for step in e.get("do", []))
        if not ends and all(o.get("optional") for o in s.get("objectives", {}).values()):
            self.say("error", file, "objectives", "Nothing can end this scenario: it has no objective that counts, and no event that ends it.")
        for n, t in s.get("talks", {}).items():
            self.talk(s, file, f"talks.{n}", t)
        for i, b in enumerate(s.get("briefing", [])):
            if "say" in b:
                self.talk(s, file, f"briefing[{i}]", {"lines": [b]})
        for n, seat in s.get("seats", {}).items():
            self.known(file, f"seats.{n}", seat.get("side"), s.get("sides", {}), "side")
            self.text(file, f"seats.{n}", seat.get("name"))
        for n, own in s.get("own_steps", {}).items():
            self.steps(s, file, f"own_steps.{n}.do", own.get("do", []))
        for n, e in s.get("events", {}).items():
            if "stage" in e:
                self.known(file, f"events.{n}", e["stage"], s.get("stages", []), "stage")
            self.when(s, file, f"events.{n}.when", e.get("when"))
            if "stays_true" in e:
                self.time(file, f"events.{n}.stays_true", e["stays_true"])
            if "repeat" in e:
                if not isinstance(e["repeat"], dict) or "rest" not in e["repeat"]:
                    self.say("error", file, f"events.{n}.repeat", "A repeating event needs \"rest\", the time between two runs.")
                else:
                    self.time(file, f"events.{n}.repeat", e["repeat"]["rest"])
            self.steps(s, file, f"events.{n}.do", e.get("do", []))

    def campaign(self, name):
        file = f"campaigns/{name}.json"
        c = self.load(file)
        if c is None:
            return
        self.text(file, "title", c.get("title"))
        self.remember.update(c.get("remember", {}))
        missions = c.get("missions", {})
        self.known(file, "start", c.get("start"), missions, "mission")
        reached, todo = set(), [c.get("start")]
        while todo:
            m = todo.pop()
            if m in reached or m not in missions:
                continue
            reached.add(m)
            ways = missions[m].get("next", [])
            for way in ways:
                if way.get("to") not in ("end", "retry") and self.known(file, f"missions.{m}.next", way.get("to"), missions, "mission"):
                    todo.append(way["to"])
            for how in ("won", "lost"):
                if not any(way.get("ended") == how and "if" not in way for way in ways):
                    self.say("error", file, f"missions.{m}.next", f"It doesn't say where to go when the mission is {how}.")
            self.known(file, f"missions.{m}", missions[m].get("scenario"), self.scenarios, "scenario")
        for m in set(missions) - reached:
            self.say("warning", file, f"missions.{m}", "No path through the campaign leads here.")

    def run(self):
        for p in sorted(self.root.rglob("*")):
            if p.is_symlink() or (p.is_file() and p.suffix.lower() not in DATA):
                self.say("error", str(p.relative_to(self.root)), "", "A scenario pack holds only data: .json, .ogg and .png. This kind of file isn't allowed.")
        pack = self.load("pack.json")
        if pack is None:
            return self.found
        langs = pack.get("languages", ["en"])
        for part in ("languages", "campaigns", "scenarios"):
            for name in pack.get(part, []):
                if not (isinstance(name, str) and NAME.match(name)):
                    self.say("error", "pack.json", part, f"{name!r} can't be a name. Use small letters, numbers and underscores.")
                    return self.found
        self.first = langs[0]
        self.texts = {lang: self.load(f"text/{lang}.json") or {} for lang in langs}
        self.people, self.scenarios, self.remember = pack.get("people", {}), pack.get("scenarios", []), {}
        for c in pack.get("campaigns", []):
            self.campaign(c)
        for s in self.scenarios:
            self.scenario(s)
        for key in sorted(set(self.texts[self.first]) - self.used - {"campaign.about"}):
            if not key.endswith((".about", ".time")):
                self.say("note", f"text/{self.first}.json", key, "Nothing uses this text.")
        return self.found


if __name__ == "__main__":
    found = Check(Path(sys.argv[1])).run()
    if "--json" in sys.argv:
        print(json.dumps(found, indent=2))
    else:
        for f in found:
            print(f"{f['level']:8}{f['file']} {f['where']}: {f['text']}" + (f" Did you mean \"{f['near']}\"?" if "near" in f else ""))
        print(f"{sum(f['level'] == 'error' for f in found)} errors, {len(found)} remarks in all")
    sys.exit(any(f["level"] == "error" for f in found))
