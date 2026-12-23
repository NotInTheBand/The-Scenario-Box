# Every word a scenario may use

Made from `scenario_box/format/words.json` by `dev/words_page.py`. Change it there. How the files fit together is in [format.md](format.md).

A `?` marks what can be left out.

## Conditions

Used in `when`, `wait_until` and `expect`.

| Word | Meaning | Also in it | Example |
| --- | --- | --- | --- |
| `after` | This much battle time has passed since the start, or since an event last ran. | `since`? | `{"after": "0:30", "since": "ambush"}` |
| `enters` | Men of a group or side are in the place. One man is enough unless `share` or `at_least` asks for more. `share` is of those still left. | `who`, `share`?, `at_least`? | `{"enters": "bridge", "who": "column", "share": "half"}` |
| `holds` | This side has men in the place and no other side does. | `side` | `{"holds": "bridge", "side": "west"}` |
| `gone` | The group was on the field and has nobody left who can fight. |  | `{"gone": "guards"}` |
| `half` | Half of the group or less is left. |  | `{"half": "column"}` |
| `alive` | The group is on the field and has somebody left. |  | `{"alive": "column"}` |
| `men` | The group is on the field and has this many men who can fight. | `at_least`?, `at_most`? | `{"men": "platoon", "at_most": 6}` |
| `vehicles` | The group is on the field and has this many vehicles that work. | `at_least`?, `at_most`? | `{"vehicles": "trucks", "at_least": 3}` |
| `dead` | This person has died. |  | `{"dead": "orlov"}` |
| `arrived` | The group has carried out the last order it got. |  | `{"arrived": "column"}` |
| `gave_up` | The group couldn't carry out the last order it got. |  | `{"gave_up": "column"}` |
| `started` | The goal was opened. |  | `{"started": "hold_bridge"}` |
| `done` | The goal is done. |  | `{"done": "take_bridge"}` |
| `failed` | The goal has failed. |  | `{"failed": "save_orlov"}` |
| `said` | The talk is over, with the answer to its question. |  | `{"said": "bridge_taken"}` |
| `value` | A switch is on, or a number or word is what you ask for. | `equals`?, `at_least`?, `at_most`? | `{"value": "waves", "at_least": 2}` |
| `chance` | True this many times out of a hundred. The dice are thrown once for each run of the event. |  | `{"chance": 30}` |
| `all` | Every one of these is true. |  | `{"all": [{"gone": "guards"}, {"after": "2:00"}]}` |
| `any` | At least one of these is true. |  | `{"any": [{"gone": "guards"}, {"after": "2:00"}]}` |
| `not` | This isn't true. |  | `{"not": {"gone": "platoon"}}` |

## Steps

Used in `do`, one after the other. `"meanwhile": true` lets the next step begin without waiting for this one.

| Word | Meaning | Also in it | Example |
| --- | --- | --- | --- |
| `wait` | Wait before the next step. With `up_to`, a random time between the two. | `up_to`? | `{"wait": "0:05", "up_to": "0:10"}` |
| `wait_until` | Wait until this is true, or until `give_up` has passed. | `give_up`? | `{"wait_until": {"gone": "guards"}, "give_up": "2:00"}` |
| `talk` | People speak. The next step waits until they are finished. |  | `{"talk": "bridge_taken"}` |
| `card` | A title across the screen, for 5 seconds unless you say otherwise. | `sub`?, `for`? | `{"card": "@bridge.title", "sub": "@bridge.time"}` |
| `mark` | Words on the map, at a place. | `place`, `ink`? | `{"mark": "@mark.column", "place": "ridge", "ink": "red"}` |
| `look` | A marker, and a key to look there. The camera stays with the player. | `text`? | `{"look": "ridge"}` |
| `send` | A group that waits comes onto the field, and its first order begins. | `by`? | `{"send": "column"}` |
| `order` | Give an order. The next step begins at once, unless `and_wait` is true: then it waits until the order is done or has failed, at most `give_up` (3 minutes unless you say otherwise). | `do`, `place`?, `along`?, `vehicle`?, `forced`?, `spread`?, `and_wait`?, `give_up`? | `{"order": "column", "do": "attack", "place": "bridge"}` |
| `owner` | Hand the group to the story, the AI, its player, or freeze it. For the AI, `place` is what it should take. | `to`, `place`? | `{"owner": "column", "to": "ai", "place": "bridge"}` |
| `remove` | Take the group off the field. Nobody counts as dead. |  | `{"remove": "column"}` |
| `explode` | One explosion. | `size`? | `{"explode": "bridge", "size": "large"}` |
| `fire` | Artillery on the place, for 20 seconds unless you say otherwise. | `size`?, `for`? | `{"fire": "bridge", "for": "0:30"}` |
| `smoke` | Smoke on the place. | `for`? | `{"smoke": "ridge"}` |
| `start` | Open a goal that waits. |  | `{"start": "hold_bridge"}` |
| `finish` | The goal is done. |  | `{"finish": "warn_hale"}` |
| `fail` | The goal has failed. |  | `{"fail": "warn_hale"}` |
| `set` | Set a switch, number or word. | `to` | `{"set": "alarm", "to": true}` |
| `add` | Add to a number. It stays within its limits. | `by` | `{"add": "waves", "by": 1}` |
| `event` | Turn another event on or off. | `on` | `{"event": "pressure", "on": false}` |
| `stage` | Go to another stage. Events of the old one stop listening; steps that are under way go on. |  | `{"stage": "attack"}` |
| `use` | Run one of your own steps, with its blanks filled in. |  | `{"use": "fall_back", "who": "column", "to": "ridge"}` |
| `expect` | Only counts in a test: passes if this becomes true in time. It changes nothing in the battle. | `within`? | `{"expect": {"alive": "column"}, "within": "0:20"}` |
| `end` | The battle is over. | `why`? | `{"end": "won_at_a_price", "why": "@end.price"}` |

## Goals

The `do` of a goal.

| Word | Meaning | Also in it |
| --- | --- | --- |
| `take` | The players' side holds the place. | `place` |
| `hold` | The players' side holds the place for this long. The time stops while an enemy is in it, and it fails if, after they held it once, only enemies are there for 30 seconds. | `place`, `for` |
| `reach` | The group, or anyone of the players' side, is in the place. | `place`, `group`?, `share`? |
| `destroy` | The group is gone. | `group` |
| `survive` | This much time passes with someone of the players' side alive. | `for` |
| `keep_alive` | Done when the battle ends and they are alive. Fails when they die. | `person`?, `group`? |
| `story` | Only `finish` and `fail` decide. |  |

## Orders

The `do` of an order.

| Word | Meaning | Needs |
| --- | --- | --- |
| `move` | Go to the place, or along a path to its end. With `forced` they don't stop to fight. | `place` or `along` |
| `attack` | Take the place. Done when they are there and no enemy is. | `place` |
| `hold` | Stay in the place and fight from it. `spread` is how far they may go, in metres. | `place` |
| `withdraw` | Get back to the place and avoid fighting. | `place` or `along` |
| `ride` | Climb aboard. `vehicle` is a group with room for them. Then order that group to move. | `vehicle` |
| `unload` | Climb out where they are. |  |

## Units

`"rifles"` is a whole one, `"rifles:6"` is one with exactly 6 men. How many men a whole one has may differ in the game.

| Word | Meaning |
| --- | --- |
| `rifles` | Rifle squad |
| `mg` | Machine gun team |
| `at` | Anti-tank team |
| `recon` | Scouts |
| `engineers` | Engineers |
| `mortar` | Mortar team |
| `snipers` | Sniper team |
| `medic` | Medic |
| `truck` | Truck |
| `apc` | Armoured carrier |
| `ifv` | Infantry fighting vehicle |
| `tank` | Tank |

## Unit types

What an entry under `unit_types` may change, beside `from`, `name` and `about`. How they work is in [format.md](format.md#unit-types-in-packjson-or-in-a-scenario). In percent, 100 is the normal unit. What isn't written stays as in `from`.

| Field | Meaning | For | It can be | Such as |
| --- | --- | --- | --- | --- |
| `health` | How much it takes. More doesn't stop a shot that destroys a vehicle at once | men and vehicles | 25 to 250 percent | `150` |
| `speed` | How fast it moves | men and vehicles | 50 to 150 percent | `120` |
| `skill` | How experienced the men or the crew are. For men it already changes how they shoot, see and react, and the percentages below count from there | men and vehicles | a skill | `"veteran"` |
| `special` | Special forces: as skilled as anybody can be, and with more equipment. `skill` then does nothing | men | true or false | `true` |
| `men` | Who is in it, from the first to the last. If a group asks for more, the rest are riflemen | men | a list of roles, 1 to 12 men | `["gunner", "medic", "rifleman", "rifleman"]` |
| `uniform` | Which of the side's uniforms everybody wears. Without it, a mix as usual | men | 1 to 5 | `3` |
| `mark` | The sign on the map. Without it, the game chooses one | men | a mark | `"recon"` |
| `sight` | How far they see | men | 25 to 200 percent | `130` |
| `accuracy` | How closely they shoot | men | 50 to 400 percent | `150` |
| `fire_rate` | How fast they shoot | men | 40 to 250 percent | `120` |
| `damage` | How much their bullets do | men | 25 to 300 percent | `120` |
| `reaction` | How quickly they react | men | 25 to 400 percent | `150` |
| `nerve` | How well they bear being shot at | men | 50 to 300 percent | `150` |
| `aggression` | How eager they are to attack | men | 0 to 200 percent | `130` |
| `discipline` | How well they hold their fire and their place | men | 0 to 200 percent | `130` |
| `magazines` | Spare magazines for each man | men | 0 to 40 | `10` |
| `grenades` | Hand grenades for each man | men | 0 to 12 | `4` |
| `smokes` | Smoke grenades for each man | men | 0 to 6 | `2` |
| `rockets` | Rockets for each man with a launcher. Others can't get any | men | 1 to 12 | `4` |
| `model` | Which vehicle it is, for either side. It has to be of the same kind as `from` | vehicles | a vehicle | `"leopard"` |

- **Roles:** `rifleman`: Rifleman. `gunner`: Machine gunner. `marksman`: Marksman. `medic`: Medic. `support`: Support. `rocket`: Man with an anti-tank rocket launcher. `anti_air`: Man with an anti-aircraft launcher. `engineer`: Engineer. `drone`: Drone operator. `mortar`: Mortar, two men. `missile`: Anti-tank missile, two men. `sniper`: Sniper and spotter, two men.
- **Skills,** from the lowest: `green`: As new men are. `trained`: Knows the basics. `seasoned`: Has been in several fights. `veteran`: Has seen nearly everything. `elite`: The highest.
- **Marks:** `rifles`, `mg`, `at`, `recon`, `engineers`, `mortar`, `snipers`, `anti_air`, `missile`, `support`.
- **Vehicles:** `maxxpro` (from `truck`), `kozak` (from `truck`), `stryker` (from `apc`), `bradley` (from `ifv`), `bmp` (from `ifv`), `leopard` (from `tank`), `t90` (from `tank`).
- **An example:** `{"from": "rifles", "name": "Commander", "men": ["marksman"], "skill": "veteran", "health": 150}`
- **Common mistakes:** `"health": 1.5` is refused. Half as much again is `150`. `"men": 4` doesn't set how many come. `men` is a list of roles; how many come stands in the group, as in `"units": ["guard:4"]`. A type made from one with `"health": 150` doesn't add to it: `"health": 200` is twice the normal unit, not twice the other type.

## Things on the map

How they work is in [map.md](map.md). Metres, and degrees clockwise from north.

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
| `buildings` | `house` | House | `at`, `size` ([front, depth], 6 x 6.5 to 24 x 20 m), `facing`? (0, 90, 180 or 270), `floors`? (1 to 2), `seed`? (1 to 2147483647), `damage`? (0 or 100) |
| `buildings` | `farm` | Farmhouse | `at`, `size` ([front, depth], 9 x 8 to 12 x 11 m), `facing`? (0, 90, 180 or 270), `floors`? (always 1), `seed`? (1 to 2147483647), `damage`? (0 or 100) |
| `buildings` | `barn` | Barn | `at`, `size` ([front, depth], 11 x 7 to 13 x 8 m), `facing`? (0, 90, 180 or 270), `floors`? (always 1), `seed`? (1 to 2147483647), `damage`? (0 or 100) |
| `buildings` | `church` | Church | `at`, `size` ([front, depth], 10 x 9 to 24 x 20 m), `facing`? (0, 90, 180 or 270), `floors`? (always 1), `seed`? (1 to 2147483647), `damage`? (0 or 100) |
| `buildings` | `block` | Block of flats | `at`, `sections` (1 to 8), `facing`? (0, 90, 180 or 270), `floors`? (2 to 12), `seed`? (1 to 2147483647), `damage`? (0 to 100) |
| `changes` |  | Change to a building | `at`, `damage` (0 to 100) |
| `craters` |  | Crater | `at`, `radius` (1 to 12) |
| `country.starts` |  | Starting place | `at`, `side`? (a side) |
| `country.towns` | `town` | Town | `at`, `radius` (40 to 90), `name`? (a text), `seed`? (1 to 2147483647) |
| `country.towns` | `city` | City | `at`, `radius` (always 176), `name`? (a text), `seed`? (1 to 2147483647) |
| `country.towns` | `industry` | Industrial town | `at`, `radius` (always 176), `name`? (a text), `seed`? (1 to 2147483647) |
| `country.roads` |  | Road | `points` |
| `country.rivers` |  | River | `points`, `width` (12 to 26) |
| `country.woods` |  | Wood | `outline`, `density`? (20 to 100) |
| `country.plateaus` |  | Plateau | `outline`, `level` (1 to 2), `ramps`? (list of `{ "at": [x, z], "width": 14 }`, 8 to 40 m wide) |

## Short lists

- **Owner of a group:** `story`: Does what the events order, and defends itself. `ai`: The game's AI leads it. `player`: The player whose seat it has. `frozen`: Doesn't move or react.
- **Who leads a side, `led_by`:** `players`: People, by seat. `story`: The events. `ai`: The game's AI leads every group without another owner.
- **What a scenario `needs`:** `bases`: Bases and buying. `fog`: Fog of war.
- **Sizes:** small, medium, large. **Inks:** blue, red, black.

## Limits

A scenario from a stranger mustn't freeze the game, so there are upper limits.

| What | At most |
| --- | --- |
| file kb | 2048 |
| unit types | 60 |
| men in type | 12 |
| text letters | 600 |
| name letters | 48 |
| groups | 200 |
| units in group | 40 |
| men | 600 |
| places | 300 |
| path points | 100 |
| events | 1000 |
| steps in list | 200 |
| talks | 500 |
| lines in talk | 100 |
| choices | 4 |
| own step depth | 8 |
| condition depth | 12 |
| values | 300 |
| goals | 60 |
| steps in moment | 500 |
| events in moment | 256 |
| waiting | 256 |
| works | 500 |
| buildings | 200 |
| changes | 200 |
| craters | 500 |
| line points | 64 |
| line metres | 1000 |
| map points | 16000 |
| towns | 25 |
| roads | 80 |
| rivers | 4 |
| woods | 500 |
| plateaus | 24 |
| pieces | 100 |
