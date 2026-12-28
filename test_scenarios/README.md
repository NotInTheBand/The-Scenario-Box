# The Test Range

Small battles that put a mod into one known situation, so that its developer can try the same thing again after each change. For mod developers; they aren't part of what players install.

**None has run in the game yet.** All five stand on the same open field, on a map of the game that was picked for them by its pictures. They are in the pack [`test_range`](test_range/).

| Test battle | What happens | What it should tell you |
| --- | --- | --- |
| `empty_field` | Two men far apart, nothing going on, 2 minutes | Does the mod load, and what does it cost when nothing happens? |
| `one_of_everything` | One of each unit that a scenario can name, on both sides: standing still, then moving, then fighting, 5 minutes | Which kinds does the mod break or miss? |
| `hundreds_of_men` | 150 against 150, led by the AI, 5 minutes | Frame rate and battle speed under load |
| `sound_check` | Two voices, one of them over the radio, faces, and music that changes, stops and comes back, 1 minute | Can recordings and music be heard beside the game's own sounds, and do they wait in a pause? |
| `sound_demo` | Rain and thunder, five people who talk in noises, three recordings, a queue of music, sounds at places, and at last all of it at once, 2 minutes | Is everything heard, is it about as loud as it should be, and are voices understood beside the rest? |
| `own_units` | [Unit types](../docs/format.md#unit-types-in-packjson-or-in-a-scenario) beside normal units: five uniforms in a row, a person with a unit type of their own among them, a race between two tanks, five duels, 4 minutes | What does each change to a unit really do? |

- The step `expect` says what should be true, such as "this group is alive within 20 seconds". It passes or fails in the report and changes nothing in the battle.
- Nobody has to play. The one seat belongs to a man who stands aside.
- Two runs of the same battle never go exactly alike. Compare several runs with the mod and several without, and give small differences no weight.
- `one_of_everything` has the twelve units of the [word list](../docs/words.md). The game has more kinds than that.

The sounds and faces of `sound_check` and `sound_demo` were made for this pack by small programs, and are under the same licence as everything here.

To test your own mod, copy a battle and add your own `expect` steps. The [guide](../scenario_box/assistant-guide.md) explains the format. Each battle should test one thing, say in its description what ought to happen, and hold only data like any other scenario.
