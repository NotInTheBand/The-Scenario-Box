# The sounds of a mission, for other mods

A mod with code of its own can play the sounds of the running mission, put marks around the player's character, and say from where the player hears. It needs nothing but DefiladeSE's events, and works the same whether the Box is there or not: without it, `sounds` is simply missing.

```gdscript
var ask := {"api": api}
api.emit("scenario_box_sounds", ask)
var sounds = ask.get("sounds")        # null without The Scenario Box
```

Ask when a battle begins and let go of it afterwards. Everything here is for this player's screen alone: it changes nothing in the battle and tells nobody else.

| Call | What it does |
| --- | --- |
| `play(name, at, options = {}) -> bool` | Plays an entry of the mission's `sounds` once, at this `Vector3`. `options`: `loudness` from 0 to 100, `"mark": false` for no mark, `"seen": true` if the player sees it anyway, so that it needs no mark. `false`: there is no such sound, no battle runs, or it was one too many |
| `mark(kind, at, strength = 1.0) -> bool` | Only the mark, without a sound. `kind` is one of the [kinds of sounds](words.md#kinds-of-sounds), `strength` goes from 0 to 1. `false` if this player has no marks |
| `about(name) -> Dictionary` | The entry of a sound with everything filled in that its kind says, or `{}` |
| `kinds() -> Dictionary` | The kinds with all their numbers, `{}` without a battle |
| `hear_from(where)` | A function that gives a `Vector3`, or null for nowhere. It goes before the person of the role, until the battle ends or you call `hear_from()` |
| `is_from_person() -> bool` | Whether this player hears from the character and sees marks. They can switch it off at any time, so ask each time |

- `play` takes an entry with a `kind` or without one. With a kind, the [limits](format.md#kinds-of-sounds) hold and the files take turns. `repeat` doesn't count here.
- At most 60 calls of `play` and `mark` count in a second, those of all mods together.
- Give a mark only for what the player may know. A mark shows where something is, also behind a wall.
- While our mod Defilade - Radio plays the Box's sounds, everything is silent without it. The marks don't need it.

Tried outside the game only (December 2026).
