<!-- This is what scenario_box/assistant-guide-maps.md is made from, by dev/assistant_guide.py. Change it here. -->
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

<!-- things -->
