# The scenario format, first draft

**This will change.** It was written to find out whether a whole campaign can be described as data and checked without the game. No version of Defilade can play these files.

## Try the checker

It needs Python 3 and nothing else.

```
python3 format/check.py format/example/night_bridge
python3 format/test_check.py
```

The first line checks the example. Add `--json` for output that programs can read. The second plants mistakes in copies of the example and makes sure the checker finds each one.

"0 errors" means the files fit together. It doesn't mean that the scenario is fun, can be won, or works in the game.

## A pack

One folder holds a campaign, single scenarios, or both. It is a normal mod folder that depends on The Scenario Box and has no scripts.

```
night_bridge/
  mod.json               name, version, and "depends": ["scenario_box"]
  pack.json              languages, people, and which campaigns and scenarios are inside
  campaigns/<name>.json  the order of the missions, and what is remembered between them
  scenarios/<name>.json  one mission
  text/<language>.json   every word the player reads
  media/                 voices (.ogg) and pictures (.png)
```

## A scenario

| Part | What it says |
| --- | --- |
| `map` | Which map, and the game version it was made with |
| `sides`, `seats` | Who fights, and which places players can take |
| `stages` | Chapters of the battle. An event with a stage only listens during that stage |
| `places` | Named points, areas and routes |
| `groups` | Who is where, and their first order. `waits` keeps a group back until an event sends it |
| `objectives` | What has to be done |
| `briefing`, `talks` | What people say, and the choices they offer |
| `events` | `when` something happens, `do` these steps in order |
| `own_steps` | Several steps under one name, with blanks to fill in |

An event:

```json
"counterattack": {
  "stage": "quiet",
  "when": { "all": [{ "done": "take_bridge" }, { "not": { "gone": "platoon" } }] },
  "do": [
    { "talk": "bridge_taken" },
    { "wait": "0:40" },
    { "send": "column" },
    { "stage": "attack" }
  ]
}
```

The step `expect` is for tests: `{ "expect": { "alive": "column" }, "within": "0:20" }` says what should be true soon. It counts only while testing.

## Ideas behind it

- **Data only.** No scripts and no formulas that run as code. Someone who needs a new kind of step would write a normal mod that adds it.
- **Names, not numbers.** People and AI assistants can read what refers to what, and the checker can ask "Did you mean ...?".
- **Words apart from the rest,** so a scenario can be translated.
- **Nothing gets lost.** Entries that a program doesn't know are kept when it saves.
- **`format` is a number** that rises only when older files would be misread.

## Still open

- The full list of conditions, steps and orders. The draft has little more than the example needs, and most of it isn't explained here.
- How maps are named and kept. The map codes in the example are made up.
- Limits on sizes and amounts, and checks of sounds and pictures. **The draft checker does none of this, so it isn't a safety check for files from strangers.**
