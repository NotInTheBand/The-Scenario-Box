<!-- Made by dev/assistant_guide.py from dev/guide-maps.md and format/words.json. Don't change it here. -->
# Draw on the map of a scenario: guide for AI assistants

This belongs to [the guide](assistant-guide.md), which says how to write a mission. Read it only when your person wants trenches, buildings, trees, walls, wrecks, craters or land of their own.

## Drawing on the map

You can add things to the map of a scenario when your person asks for them. They go into `map`, beside its `code`. The kinds and their sizes are under [Things on the map](#things-on-the-map):

```json
"map": {
  "code": "NOT-CHOSEN-YET",
  "works": {
    "north_trench": { "kind": "trench", "side": "west", "points": [[-40, 0], [0, 5], [42, 3]], "facing": 0 },
    "mg_left": { "kind": "gun_nest", "side": "west", "at": [-20, 8], "facing": 0 }
  },
  "buildings": { "shed": { "kind": "barn", "at": [60, 40], "size": [12, 7.5], "facing": 180 } }
}
```

- `facing` is where the enemy is, in degrees clockwise from north: 90 is east, 180 is south. Buildings stand only at 0, 90, 180 or 270, and theirs is the side with the door.
- `damage` from 0 to 100 is for blocks of flats. Other buildings have 0, or 100 for collapsed.
- `changes` is for the buildings that the map has by itself: `damage` ruins the one at `at`, and `"gone": true` takes it away with its yard. You need its exact spot, so use this only when your person or the editor gives it to you.
- `props` are trees, hedges, walls, fences, cars and other things: `"wreck": { "kind": "car", "at": [5, 20], "facing": 90, "burnt": true }`, `"wall": { "kind": "stone_wall", "points": [[0, 0], [20, 0]] }`. Walls, cars, hay and crates give cover. Bushes and hedges are only to look at. `"clearing"` with an `outline` takes the map's own trees away there.
- `"span": { "kind": "bridge", "points": [[-40, 0], [40, 0]] }` in `props` leads over a river, a lake or a marsh, and so does a `causeway`, a dam that nothing can blow up. It is straight, 30 to 340 m long, and each end needs 14 m of dry ground. Men and vehicles use it. A road that crosses a river gets a bridge by itself, so don't add one there. Over a lake or marsh, draw the road over it yourself.
- `"yard"` on a building (`garden`, `hedged`, `farmyard`, `walled`) puts what belongs to a home around it, with the way in at the front. It takes 4 to 5 m at the sides and up to 14 m in front.
- `"across": 3000` in `map` gives it a width of its own, from 800 to 4000 metres. The code's land stays in the middle, and what is around it is empty until `country` draws it. Above 2240 it loads longer and takes more memory (tried once with 3980: 38 seconds instead of 21, about 3 GB more), so go there only if the story needs the distance.
- `country` replaces the map's own towns, roads, rivers, woods, plateaus or starting places, a whole kind at a time. Leave it out unless your person wants to draw the land.
- `"fords": { "ford": { "at": [120, 40], "width": 25 } }` in `country` also replaces nothing: it makes a river shallow there, so that men and vehicles go through it. `at` is on the water or beside it
- `"fields": { "wheat": { "kind": "stubble", "outline": [[0, 0], [120, 0], [120, 80]] } }` replaces nothing either. Kinds: `ploughed`, `stubble`, `green`, `sunflowers` and `fallow`. Each takes the trees and bushes off its area, also in a wood
- `"lakes": { "bog": { "kind": "marsh", "points": [[-250, 200], [-50, 260]], "width": 140 } }` replaces nothing either. Men wade through a `marsh`, vehicles can't. Nobody crosses a `lake`. `"banks"` of a lake or river is `bare`, `reeds` or `stones`, and large stones give cover. One point makes a round one. Keep them off roads, towns and starting places
- Hills are the other exception: the map has none of its own, so `"hills": { "ridge": { "kind": "hill", "points": [[-200, 100], [-60, 140]], "width": 140, "height": 12 } }` in `country` adds one and replaces nothing. One point makes a round hill. Men and vehicles go over it anywhere, and it hides what is behind it. A `hollow` cuts into hills, for a valley or a pass; it can't go below the plain. Hills come down by themselves beside houses, water, bridges and trenches, so leave them 60 m or more of room. Roads lead over them by themselves. Eight metres of height need a width of about 60 m.
- The checker finds what stands in each other's way. It can't know the houses and roads that the map has by itself, so say that your person has to look at the spots in the editor or the game.
- `box.gd -- map <pack folder>` tells in words what is on the map.
- This part is new. Hills, lakes, marshes, fords, roads and woods were seen in the game (December 2026), much of the rest wasn't, so your person has to look at it there.

## Things on the map

Metres, and degrees clockwise from north.

| Part of `map` | `kind` | Meaning | In it |
| --- | --- | --- | --- |
| `works` | `trench` | Fire trench | `points`, `side`? (a side), `facing`? (0 to 359), `shape`? (`"as_drawn"` or `"zigzag"` or `"bays"`) |
| `works` | `comm_trench` | Communication trench | `points`, `side`? (a side), `facing`? (0 to 359), `shape`? (`"as_drawn"` or `"zigzag"` or `"bays"`) |
| `works` | `sap` | Sap | `points`, `side`? (a side) |
| `works` | `ditch` | Anti-tank ditch | `points`, `side`? (a side) |
| `works` | `wire` | Barbed wire | `points`, `side`? (a side) |
| `works` | `mines` | Minefield | `points`, `side` (a side), `rows`? (1 to 5), `facing`? (0 to 359) |
| `works` | `tank_traps` | Tank traps | `points`, `side`? (a side) |
| `works` | `wall` | Concrete wall | `points`, `side`? (a side) |
| `works` | `net` | Camouflage net | `points`, `side`? (a side) |
| `works` | `foxhole` | Foxhole | `at`, `side`? (a side), `facing`? (0 to 359) |
| `works` | `dugout` | Dugout | `at`, `side`? (a side), `facing`? (0 to 359) |
| `works` | `gun_nest` | Gun nest | `at`, `side` (a side), `facing`? (0 to 359) |
| `works` | `sandbags` | Sandbags | `at`, `side`? (a side) |
| `buildings` | `house` | House | `at`, `size` ([front, depth], 6 x 6.5 to 24 x 20 m), `facing`? (0, 90, 180 or 270), `floors`? (1 to 2), `seed`? (1 to 2147483647), `damage`? (0 or 100), `yard`? (`"none"` or `"garden"` or `"hedged"` or `"farmyard"` or `"walled"`) |
| `buildings` | `farm` | Farmhouse | `at`, `size` ([front, depth], 9 x 8 to 12 x 11 m), `facing`? (0, 90, 180 or 270), `floors`? (always 1), `seed`? (1 to 2147483647), `damage`? (0 or 100), `yard`? (`"none"` or `"garden"` or `"hedged"` or `"farmyard"` or `"walled"`) |
| `buildings` | `barn` | Barn | `at`, `size` ([front, depth], 11 x 7 to 13 x 8 m), `facing`? (0, 90, 180 or 270), `floors`? (always 1), `seed`? (1 to 2147483647), `damage`? (0 or 100), `yard`? (`"none"` or `"garden"` or `"hedged"` or `"farmyard"` or `"walled"`) |
| `buildings` | `church` | Church | `at`, `size` ([front, depth], 10 x 9 to 24 x 20 m), `facing`? (0, 90, 180 or 270), `floors`? (always 1), `seed`? (1 to 2147483647), `damage`? (0 or 100), `yard`? (`"none"` or `"garden"` or `"hedged"` or `"farmyard"` or `"walled"`) |
| `buildings` | `block` | Block of flats | `at`, `sections` (1 to 8), `facing`? (0, 90, 180 or 270), `floors`? (2 to 12), `seed`? (1 to 2147483647), `damage`? (0 to 100) |
| `changes` |  | Change to a building | `at`, `damage`? (0 to 100), `gone`? (true or false), `keep_yard`? (true or false) |
| `craters` |  | Crater | `at`, `radius` (1 to 12) |
| `props` | `tree` | Tree | `at`, `tall`? (3 to 14), `seed`? (1 to 2147483647) |
| `props` | `bush` | Bush | `at`, `seed`? (1 to 2147483647) |
| `props` | `hedge` | Hedge | `points`, `seed`? (1 to 2147483647) |
| `props` | `stone_wall` | Stone wall | `points`, `tall`? (0.8 to 2.5) |
| `props` | `fence` | Board fence | `points`, `tall`? (1 to 2.2) |
| `props` | `car` | Car | `at`, `facing`? (0, 90, 180 or 270), `burnt`? (true or false), `seed`? (1 to 2147483647) |
| `props` | `truck` | Truck | `at`, `facing`? (0, 90, 180 or 270), `burnt`? (true or false), `seed`? (1 to 2147483647) |
| `props` | `bale` | Bale of hay | `at`, `seed`? (1 to 2147483647) |
| `props` | `crates` | Stack of crates | `at`, `seed`? (1 to 2147483647) |
| `props` | `clearing` | Clear the trees | `outline` |
| `props` | `bridge` | Bridge | `points`, `look`? (`"stone"` or `"concrete"`) |
| `props` | `causeway` | Causeway | `points` |
| `country.starts` |  | Starting place | `at`, `side`? (a side) |
| `country.towns` | `town` | Town | `at`, `radius` (40 to 90), `name`? (a text), `seed`? (1 to 2147483647) |
| `country.towns` | `city` | City | `at`, `radius` (always 176), `name`? (a text), `seed`? (1 to 2147483647) |
| `country.towns` | `industry` | Industrial town | `at`, `radius` (always 176), `name`? (a text), `seed`? (1 to 2147483647) |
| `country.roads` |  | Road | `points` |
| `country.rivers` |  | River | `points`, `width` (12 to 26), `mouth`? (12 to 26), `banks`? (`"usual"` or `"bare"` or `"reeds"` or `"stones"`) |
| `country.woods` |  | Wood | `outline`, `density`? (20 to 100) |
| `country.plateaus` |  | Plateau | `outline`, `level` (1 to 2), `ramps`? (list of `{ "at": [x, z], "width": 14 }`, 8 to 40 m wide) |
| `country.hills` | `hill` | Hill | `points`, `width` (30 to 600), `height` (1 to 30), `top`? (0 to 80) |
| `country.hills` | `hollow` | Hollow | `points`, `width` (20 to 400), `height` (1 to 30), `top`? (0 to 80) |
| `country.lakes` | `lake` | Lake | `points`, `width` (30 to 300), `banks`? (`"usual"` or `"bare"` or `"reeds"` or `"stones"`) |
| `country.lakes` | `marsh` | Marsh | `points`, `width` (30 to 300) |
| `country.fields` | `ploughed` | Ploughed field | `outline` |
| `country.fields` | `stubble` | Stubble field | `outline` |
| `country.fields` | `green` | Green field | `outline` |
| `country.fields` | `sunflowers` | Sunflowers | `outline` |
| `country.fields` | `fallow` | Fallow field | `outline` |
| `country.fords` |  | Ford | `at`, `width` (10 to 120) |
