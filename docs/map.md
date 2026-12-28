# The map of a scenario

Format 1, before the first release: it may still change. Nothing of this has run in the real game yet. All kinds, ranges and limits are in [words.md](words.md), made from `scenario_box/format/words.json`. What the parts of the map editor say to each other is at the end.

## Units and names

- A point is `[x, z]` in metres from the middle of the map. `x` grows to the east, `z` to the south. Points are kept to the decimetre.
- `facing` is in whole degrees, clockwise seen from above: 0 north, 90 east, 180 south, 270 west. In Godot: `Vector2(sin(a), -cos(a))`.
- `side` is a name from the scenario's `sides`.
- Every thing has a name, so that people, AI assistants, undo and the list of mistakes can point at it. Its id is its part and its name: `works.north_trench`, `country.roads.road_1`, and for places of the story `places.bridge`.
- Every thing may have `"note"`, `"locked": true` (the editor doesn't select or move it) and `"part_of": "strongpoint_1"` (chosen and moved together).
- Entries that nobody knows are kept when a file is saved.

## In the scenario file

```json
"map": {
  "code": "W2-1C4T-R1H1W1-F-4ZK2",
  "game": "0.1.261",
  "works": {
    "north_trench": { "kind": "trench", "side": "west", "points": [[-40, 0], [0, 5], [42, 3]], "facing": 0 },
    "mg_left": { "kind": "gun_nest", "side": "west", "at": [-20, -4], "facing": 350 }
  },
  "buildings": {
    "farmhouse": { "kind": "farm", "at": [200, 80], "size": [10, 9], "facing": 180, "floors": 1, "seed": 7 },
    "shelled_block": { "kind": "block", "at": [260, 80], "sections": 3, "facing": 90, "floors": 5, "seed": 3, "damage": 60 }
  },
  "changes": { "mill": { "at": [310, -20], "damage": 100, "was": { "kind": "house", "size": [12, 9] } } },
  "props": {
    "old_oak": { "kind": "tree", "at": [180, 66], "tall": 11, "seed": 4 },
    "orchard_wall": { "kind": "stone_wall", "points": [[170, 60], [170, 100], [190, 100]], "tall": 1.1 },
    "wreck": { "kind": "truck", "at": [150, 70], "facing": 90, "burnt": true, "seed": 2 }
  },
  "craters": { "crater_1": { "at": [10, 60], "radius": 4 } },
  "country": null
}
```

Only `code` is needed. It is the code that was really played, not the one that was typed. `game` is the version it was made with. `land` may hold a fingerprint of the map as the maker saw it. If the same code later gives another map, the editor says so.

### `works`

A line has `points`, a spot has `at`.

- `facing` is where the enemy is. Left out on a line, it is 90 degrees to the left of the way from the first point to the last. Left out on a spot, it is 0.
- `shape` is for trenches: `"as_drawn"`, `"zigzag"` or `"bays"`.
- `rows` of mines lie 3.6 m apart, away from `facing`.
- `net` and `sandbags` hold only on a fire trench.

### `buildings` and `changes`

- `size` is `[along the front, depth]` and doesn't change when the building is turned. A `block` has `sections` of 15 m instead, and is 12 m deep.
- `facing` is the side with the front door. Buildings stand square to the map.
- `damage`: only a `block` can be partly damaged. For all others it is 0, or 100 for collapsed.
- `changes` gives `damage` to the building that the map already has at `at`. `was` says what stood there when the maker chose it, so that a changed map is noticed. 
- `gone: true` takes that building away without a trace, with its yard: fences, sheds, haystacks and woodpiles. `keep_yard: true` leaves the yard. Its ground is free for something else then. Stone walls, garden beds, carts and trees of a yard stay.
- The editor writes both layers when somebody moves a building of the map: `gone` where it stood, and one of the maker's own where it goes.
- A house in a `survey` with `yard: true` is a whole yard: the map's code knows a village only by its yards. The game looks for the house inside.

### `props`: trees and things

| Kind | How it is placed | What it does |
| --- | --- | --- |
| `tree` (`tall`, 3 to 14 m) | a spot | the trunk stops men and bullets; it never falls |
| `bush`, `hedge` | a spot, a line | only to look at: nobody is hidden or stopped by it |
| `stone_wall` (`tall`, 0.8 to 2.5 m), `fence` (`tall`, 1 to 2.2 m) | a line | cover, in pieces of up to 3 m, so that a shell takes only some of it |
| `car`, `truck` (`facing`, `burnt`) | a spot | cover, and in the way of vehicles |
| `bale`, `crates` | a spot | cover |
| `clearing` | an area (`outline`) | takes away the trees, bushes and hay that the map has by itself, not the maker's own |
| `bridge` (`look`: `stone` or `concrete`) | a straight line from bank to bank | carries men and vehicles over a river, lake or marsh; it can be shot to pieces |
| `causeway` | the same | a dam of earth; nothing brings it down |

- `seed` picks the look of trees, bushes and cars. Which trees there are depends on the season of the map.
- Cars stand square to the map. A wall may run askew, but what stops bullets is then made of small square pieces along it.
- A line leaves out what doesn't fit, such as where it crosses a building or a trench, and says so.
- One wall, fence or hedge is at most 1,000 m long, all of a map together 4,000 m, and there are at most 24 clearings. In the game every few metres are something of their own, so a stranger's file could keep it busy for ever. The checker and `props.gd` both keep these limits.

- **Bridges and causeways** (`crosses` in `words.json`): 30 to 340 m, at most 16 on a map. Each end needs 14 m of flat, dry ground. The shore isn't exactly where the water was drawn, so in the game an end may move out by up to 14 m. Without water below, or with something in the way, it is left out, and the editor and the game say so. `across` in `map_check.gd` moves the ends of a line to dry ground, and finds the shortest way from one spot on the water: for the tool, for "Make it long enough", for "Lead the roads over it on bridges" and for Claude. A bridge carries no road by itself: draw one over it. The land stays flat along it.
- **Yards:** `yard` on a house, farm, barn or church puts a fence, hedge or wall around it, with a way in at the front, trees, bushes, hay or crates. `yard_of` in `map_data.gd` gives them as entries of `props`, always the same ones for the same building, for pictures, checks, the game and the World Editor alike. They aren't saved, move and turn with the building and go with it. What would stand in a house, a road or water is left out. At most 40 buildings can have one.

### `craters`

They are drawn on the ground. They aren't hollows, and give no cover.

### `across`: a size of its own

`"map": { "code": "...", "across": 3200 }` is a map 3,200 m from edge to edge: a whole number from 800 to 4,000. Without it the map is as large as its code says, 1,120, 1,452 or 2,236 m, so older scenarios stay as they were. Maps are always square, and (0, 0) stays in the middle.

- The limits are in `words.json` under `across`. 4,000 m is where Defilade itself ends. Above `known` nobody is stopped, only told: more land takes longer to load and to work out, for everybody in a match.
- A map can come out up to 7 m narrower than its number. `half_of` in `map_data.gd` knows the exact edge. Ask only there.
- The land of the code lies in the middle and doesn't grow. What is around it is empty until it is drawn: `edit/own_land.gd` makes land for a new map (`roll`) and around one that is there (`around`).
- When a map gets smaller, `cut` in `screens/editor/resize.gd` ends roads, rivers, woods and fields that would go on more than 400 m outside, which the check refuses. Everything else stays and is only counted.
- A survey of such a map has `across`, too. Whether a survey belongs to a map is asked with `is_map_of`, because two sizes of one code are two maps.
- One big city can't have a size of its own, because nothing can be drawn there.
- `game/maps.gd` hands the size to the game before anything is built (`_give_size`). If an update took that away (`SIZE_NEEDS`), only these maps are off, with the reason.
- Tried once in the real game (0.1.277, 28 December 2026, one PC, solo in one program, 26 men and one carrier), all three maps in one start of the game:

  | | 2,240 m | 3,000 m | 3,980 m |
  | --- | --- | --- | --- |
  | Seconds from Play to the briefing | 21 | 30 | 38 |
  | Memory of the game after loading, GB | 6.5 | 8.0 | 9.6 |
  | Pictures a second (60 was the limit set there) | 60 | 60 | 60 |

  On the largest one a squad walked 300 m in 72 s, and a carrier drove 2.7 km to a bridge without a stop, and on to its goal. The land of that one was drawn in the scenario, the others were rolled. **Not tried:** many men, a match with others, a second program, a smaller PC, "Change its size" by hand in the game, and a normal skirmish afterwards.

### `country`: land of your own

`null` or missing: all of it comes from the code. Otherwise **each part that is missing comes from the code, and each part that is there means exactly this and nothing from the code**, also when it is empty. Season and weather always come from the code, and so does the size, unless `across` says another one. Drawing some parts can change others that still come from the code, such as bridges, woods and plateaus. To keep one, take it over as well.

```json
"country": {
  "towns": { "mill": { "kind": "town", "at": [120, -340], "radius": 64, "name": "@place.mill", "seed": 5 } },
  "roads": { "road_1": { "points": [[120, -600], [120, -340], [60, -100], [0, 390]] } },
  "rivers": { "river": { "points": [[-760, 210], [0, 200], [760, 230]], "width": 20 } },
  "woods": { "wood_1": { "outline": [[300, -200], [380, -190], [360, -110]], "density": 70 } },
  "plateaus": { "hill": { "outline": [[-400, -300], [-280, -300], [-280, -210], [-400, -210]], "level": 1, "ramps": [{ "at": [-340, -210], "width": 14 }] } },
  "hills": { "ridge": { "kind": "hill", "points": [[-200, 100], [-60, 140]], "width": 140, "height": 12 } },
  "fields": { "wheat": { "kind": "stubble", "outline": [[0, 0], [120, 0], [120, 80], [0, 80]] } },
  "lakes": { "mere": { "kind": "lake", "points": [[-150, -120]], "width": 160 }, "bog": { "kind": "marsh", "points": [[-250, 200], [-50, 260]], "width": 140 } },
  "fords": { "ford": { "at": [120, 205], "width": 25 } },
  "starts": { "west_start": { "at": [0, 390], "side": "west" }, "east_start": { "at": [120, -600], "side": "east" } }
}
```

- Towns, starting places and roads should hang together. A road joins another if it ends within 30 m of it, and reaches a town if it comes within 50 m of its edge.
- Bridges aren't drawn. One appears where a road crosses a river.
- `fields` are areas: `ploughed`, `stubble`, `green`, `sunflowers` or `fallow` land, with rows along the longest side. All of them take the trees and bushes off, also in a wood, and roads stay. They change only how the ground looks and what stands on it, not how men walk. No map code makes any here, so there is nothing to take over.
- `lakes` are standing water: a line, or one point, and `width` metres across, with round ends. Nobody crosses a `lake`. A `marsh` is shallow: men wade through it, vehicles stay out. Only "Realistic autumn" maps have any by themselves. They come into the land after the roads, so no drawn road goes around one by itself and no bridge leads over it: the checks say where a road runs into one, and "Lead the roads around it" in the editor draws those roads along the shore (`edit/detour.gd`).
- A river is `width` metres wide (12 to 26). With `mouth` it changes evenly to that width at its last point. For wider water, draw a lake over it.
- `banks` of a river or lake is `bare`, `reeds` or `stones`; without it they are as on Defilade's own maps. Large stones give cover, reeds only look good.
- `fords` make a river shallow for `width` metres along it, 10 to 120, so that men and vehicles go through, and lay its banks flatter there. `at` is on the river or at most 25 m beside the water. No map code makes any, so there is nothing to take over, and they work on the map's own rivers too. `format/fords.gd` works out where they are for everybody.
- Rivers begin and end past the edge of the map, or end in another river.
- A river is at most 3 times as long as the way from the middle of the map to 400 m past its edge, a road 6 times.
- Outlines have 3 to 64 corners and don't cross themselves. A plateau of `level` 2 lies on one of level 1. A ramp's `at` lies on the outline. On level 2 it is at most 30 m wide.
- `hills` have smooth sides that men and vehicles go up and down anywhere, without ramps. No map code makes any, so there is nothing to take over: `{ "kind": "hill", "points": [[-200, 100], [-60, 140]], "width": 140, "height": 12, "top": 20 }`. One point is a round hill, 2 to 64 a ridge. `height` is 1 to 30 m, `top` how much of the width is flat on top, in percent. A `hollow` has the same fields and takes away from the hills it touches. The plain is the lowest ground there is, so a hollow alone does nothing.
- Hills add up where they meet, no side gets steeper than 1 m up for 2 m along, and they come down to the plain by themselves beside streets, houses, water, bridges, towns, starting places, works, craters, buildings and the edge of the map. `format/relief.gd` works this out, the same for the flat map, the checks, the game and the World Editor. Roads lead over hills: level from side to side, never steeper than 1 m up for 5 m along, so a steep hill gets a cutting. `edit/rolling.gd` lays them all over a map with dice ("Roll hills"): it asks the same file how high a hill can be at each spot, so the checks have nothing against what it makes.
- Woods grow over hills, drawn ones and those of the map. The game's own fields, hedges and villages keep off them.
- **"Realistic autumn"** is a kind of map of Defilade 0.1.275, with an `L` in its code (`A2-1C4T-R0L2H1W0-F-5CH3`). The game lays up to two lakes and six mountains there where everything else leaves room. The survey has a lake as three `lakes` beside each other (`lake_1`, `lake_1_b`, `lake_1_c`), so its shore is off by some metres, and a mountain as a plateau without ramps (`mountain_1`). Drawing towns, roads, rivers or starting places has the game lay both anew around them. Drawing `lakes` or `plateaus` takes away the map's own. Drawn hills aren't kept clear of by the map's own lakes and mountains; the hills get lower beside them instead. In the editor those lakes and mountains stay the map's own until the maker changes that layer. In the real game (26 December 2026, one map) a road was drawn through a lake, and the lakes lay where the survey said.
- The Italian villages and valleys (`A1U-`, `A2U-`, `A3U-`) can be played by their code, but nothing can be drawn on them, as on every map that is one city.
- `starts`: 2 to 6. Their order is the order of the sides.

## Reusable pieces

A file `pieces/<name>.json` in a pack, listed in `pack.json` as `"pieces": ["strongpoint"]`, or in the player's own collection, `user://scenario_box/pieces/`.

```json
{ "format": 1, "name": "Strongpoint", "about": "A trench and a gun", "works": {}, "buildings": {}, "props": {}, "craters": {}, "country": {} }
```

The same entries, measured from the middle of the piece. `side` is `"own"` or `"enemy"`. Placing a piece copies its things into the map, with new names and a `part_of`. A battle never sees a piece, so a broken one doesn't stop anybody from playing. The reader opens them only with `with_pieces = true`, as the editor and `box.gd` need them, and at most 100.

## Checking without the game

```
godot --headless --no-header --script scenario_box/box.gd -- check <pack folder> [--json]
godot --headless --no-header --script scenario_box/box.gd -- map <pack folder> [scenario] [--json]
```

`check` covers the map and the pieces, too. `map` tells in words what is on it and what is wrong with it. Both know only what the file says, and nothing about the roads and houses that come from the code. The editor knows those as well.

## For those who build the editor

Plain scripts without a window and without the game. `(x, z)` is a `Vector2` in calls and `[x, z]` in data.

| Script | What it does |
| --- | --- |
| `format/map_data.gd` | What a thing is: its kind, points, width, facing, what can be set on it (`fields_of`), whether the pointer is on it (`is_hit`), where a new point clicks into place (`snap`), a new one with everything usual filled in (`fresh`) |
| `edit/edits.gd` | Every change, with undo and redo, for all parts of a scenario: `events.alarm` is an id like `works.trench_1` |
| `edit/mentions.gd` | Which entries name which others. `edits` uses it for `used_by` and `rename` |
| `edit/ground.gd` | Questions about the land: what lies around a spot, how far one sees |
| `format/map_check.gd` | `check(scenario, survey)`: what is wrong, worst first: `{"level", "id", "at", "where", "text", "near"}`. `error`: can't be played. `warning`: probably not meant |
| `format/pieces.gd` | `from_text(text)` and `read(path)` give `{"piece", "found"}`; `list(folder)`, `save(folder, piece)`, `why` |
| `format/writer.gd` | `to_text(data)`: JSON that people can read. `save(path, data)` writes beside the file and then swaps |

**The windows share one `edits` for the open scenario, and nobody changes the scenario in another way.** `changed(ids)` names what is new, different or gone. A drag is `begin(text)`, many calls, `finish()`, and becomes one step. A call that can't be done changes nothing, returns `""`, `false` or `[]`, and says in `why` what stood in the way.

More of `edits`, for triggers and for two who work on one mission:

| Call | |
| --- | --- |
| `put_in(id, spot, value, insert)`, `take_out(id, spot)`, `move_in(id, from, to)` | Inside one entry. A spot is `"do.1.then.0.place"`, lists count from 0. `to` is counted before the line is taken out |
| `used_by(id)`, `rename(id, name)` | `[{"id", "spot", "to"}]`. Renaming changes them all, in the same step. The signal `renamed(part, from, to)` tells it to whoever keeps names outside the scenario, also on undo |
| `begin(text, by, request)` | `by` is `"maker"` or `"claude"`. Steps with the same `request` belong to one wish |
| `steps()`, `last_step()`, `has_step(step)`, `since(step)` | What was done, and what was changed after a step and by whom |
| `take_back(step)` | Undoes one older step and leaves the entries that were changed since: `{"ids", "kept"}`. It is a new step |

### The survey

What a map looks like without building it, as plain data in the same words: `code`, `game`, `half` (metres from the middle to the edge), `country` with every part as it will really be, `streets`, `houses`, `grounds` (`kind` is `square`, `park`, `quarter` for a whole part of a city, or `garden`), `bridges`, `relief` (the heights behind the lines on the map, 96 by 96 bytes in base64, row by row from the north-west), and `problems` as `[{"text", "id", "at"}]`. The game layer makes it on the player's own computer. **It comes from the game, so it never goes into a pack, a pull request or a test.** Tests use made-up ones.

### How the flat map looks

The small maps on the editor's first page (`little_map.gd`) are drawn by the same `map_view.gd`, once each and only when they come into sight. The same picture lies below the sketch on the Scenarios page and in the briefing (`plan.gd`), darker, and without starting places and works, which players mustn't know yet. It shows what the maker drew, and what the game made if this PC has a copy of the map. Without either, the sketch keeps its made-up height lines.

Three looks, chosen below the map (`land_look.gd`). **Defilade's map**, the first one, draws the land as the small maps in the game do: the ground of the season with height lines, dark roads, solid woods and rivers, hatched high ground, pale plots with dark houses, a triangle for each starting place. Everything is drawn anew from the entries and the survey, so it is sharp at every zoom and shows a change at once. The season comes from the first letter of the map's code. The height lines come from `relief`; without it, as on land made in the World Editor, the ground is plain. They are only the shading of the game's own map: nothing in a battle stands higher there. **Drawing** is a drawing on paper, with a disc for every town (`game_look` in `symbols.gd` tells the two apart).

**Battlefield** shows the real one from above. Over the loaded battlefield it is live (docs/walk-view.md). Otherwise it is a picture, taken by `game/photo.gd` the first time a map is open in 3D, before our own works are built. `format/photos.gd` keeps it on the player's PC, in `user://scenario_box/maps/pictures`, with the same rules as the copies of maps. Without one the map stays as Defilade's, and the editor offers to open the battlefield from above. What the maker has drawn since then lies over the picture, and what is gone is covered with the colour of the ground (`_draw_picture` in `map_view.gd`). Works, buildings and craters are always signs there.

**Sight** (`eyes.gd`, below the map, or L) shows what lies open to whoever is chosen, to a whole side, or to somebody where the mouse is, up to 400 m. `edit/sight.gd` works it out for 360 directions at once, by the same rules as `line` in `edit/ground.gd`, which answers the assistants: houses, more than 20 m of one wood, and higher ground end the view. A new kind of land that hides something needs its place in both, and `dev/tests/sight.gd` compares them. It is worked out from the plan. What men in a battle notice depends on more than that.

**Before your changes** (hold O): `show_before` in `window.gd` lays a map without anything drawn over the flat one, from the copy that `format/atlas.gd` keeps. **The small map** in the corner is `overview.gd` as in 3D. On the flat map it is there while less than a third of the map is in sight. Groups are dots in it (`small` in `map_view.gd`).

**Undo and redo** move the map to what they changed (`_bring_into_sight` in `window.gd`), only if nothing of it is in sight.

Only a town whose houses aren't known yet gets a disc in Defilade's look. Signs of works, buildings, groups and areas are the same in all.

### Messages

As in [messages.md](messages.md): Dictionaries that survive JSON, and `"m"` says which. The windows never call the game, and the game layer never calls a window.

From the map window to the game layer:

| `m` | Also in it | Meaning |
| --- | --- | --- |
| `survey` | `ask` (a number), `map` | Look at this map without building it. A newer `ask` replaces an older one |
| `play` | `reader`, `scenario`, `difficulty`, perhaps `seat`, or `from` and `chosen` | Start this battle, in the role `seat` or else the first one, with `from` (`moment` in `dry_run.gd`) at a later moment of a dry run. The window has checked it, and waits behind it (`step_aside`, `come_back` in `editor.gd`) |
| `map_look` | `to` (`drawing`, `game` or `field`) | How the player wants the land drawn. `main.gd` keeps it in the settings |
| `settings` | | Which settings a new map can have |
| `roll` | `ask`, `settings`, perhaps `code` | Make a map from settings, or look for the one that a typed code really gives |

From the game layer to the map window:

| `m` | Also in it | Meaning |
| --- | --- | --- |
| `surveyed` | `ask`, `survey` | |
| `settings` | `rows`: `[{"name", "text", "choices": [{"value", "text"}], "usual"}]` | |
| `rolled` | `ask`, `code`, `survey` | `code` is the one to keep. A survey with `"own": true` is land that no game made: all of its `country` goes into the scenario as drawn land ([`world-editor.md`](world-editor.md)) |
| `loading` | `part`, `share` | As for a battle |
| `problem` | `ask`, `text` | It didn't work, in words for the player |
| `played` | `text`, or `ended`, `won`, `seconds`, `never_ran`, `waited`, `goals`, `ending`, `remember`, `people`, `log` | Back from `play`. `waited` has the story engine's `why_not` for triggers that never ran, `goals` the state of each goal at the end, `log` is its `what_happened`, `ending`, `remember` and `people` lead a campaign on. With a `text`, it says why the battle didn't start or stopped |

What the walk view and the map window say to each other is on a page of its own, [walk-view.md](walk-view.md).

### While a battle is built

1. Before the land is worked out: `code` and `country`.
2. After it is built: `changes`, `buildings`, `props`, trenches and other lines, spots, `craters`, in this order.
3. Then groups are placed.
4. A thing that can't be built is left out and reported, and the rest goes on. A maker sees every one of these, a player one line.
5. When it is over, everything that was switched is switched back.
