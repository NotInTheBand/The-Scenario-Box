# The mission script

The triggers of a scenario can be read and written as text, in a small part of Lua's way of writing. The text is a view, like a window: what is stored is always the scenario file ([format.md](format.md)). The script is read once, when the maker saves it, and becomes ordinary events. **It never runs**, neither in the editor nor in a battle, so somebody else's mission can only do what the words of the Box allow.

```lua
waves = number(0, { least = 0, most = 5 })

---@param who group
---@param to place
function fall_back(who, to)
  smoke(to)
  order(who, "withdraw", to)
end

-- The road is lost when half of them are gone
event("line_breaks", {
  when = half("first_line") or waves >= 3,
  stays_true = 5,
  run = function(e)
    fall_back("first_line", "second_trench")
    wait(10)
    talk("we_are_falling_back")
  end,
})
```

```
godot --headless --no-header --script scenario_box/box.gd -- script <pack folder> [scenario [event]]
godot --headless --no-header --script scenario_box/box.gd -- read <pack folder> <scenario> <text file> [--json]
```

The first prints what is there as a script, the second shows what a script would become, or what is wrong with it. Neither changes a file.

## Rules

| | |
| --- | --- |
| Words | The same as in [words.md](words.md): `send("column")`, `talk("opening")`, `dead("orlov")` |
| In brackets | First the thing itself, then the fields that are needed, in the order of the list, then the first of those that can be left out. All others in a last `{ name = ... }`: `order("column", "attack", "bridge", { and_wait = true })` |
| Names | Groups, places, people and so on stand in quotes. Without quotes stand values, blanks and results |
| Other spellings, because Lua keeps the words for itself | `end` is `end_battle`, the step `event` is `switch_event`, the field `for` is `seconds`, `do` is `action`, and the `repeat` of an event is `again` |
| Times | A number is seconds. `"1:30"` works, too |
| Values | `waves = 0` outside of events declares one, inside an event it changes one. `waves = waves + 1` adds |
| What set the event off | `e.who`, the same as `$it` |
| Conditions | `and`, `or`, `not`, and comparisons such as `men("platoon") <= 6`. `when = dead("orlov")` isn't worked out while reading: it is what the event waits for |
| Results | `local left = 3 - waves`. It can't be changed afterwards |
| If and repeats | `if ... then ... elseif ... else ... end`, `for i = 1, 3 do ... end`, `for _, g in ipairs({ "one", "two" }) do ... end`, `while ... do ... end`. A step that is set aside stands in `if false then ... end` |
| Comments | `--` above an entry or step, or behind it, is its `note` and comes back above it |
| Blanks of an own step | `---@param who group` says what goes in. Left out, it is worked out from the steps. Into a blank for a time goes a number of seconds, as everywhere: `hold_out("squad", 600)` is saved as `"10:00"` |
| Name and folder of an own step | `---@name Falls back` and `---@folder What they do`, each on a line of its own above it |
| Not in it | Everything else: tables that change, texts put together with `..`, functions inside of steps, `require`, `repeat ... until`. The reader says what to write instead |
| What has no form | `json("...")` for one step or condition and `event_json("name", "...")`, `own_step_json("name", "...")` or `value_json("name", "...")` for a whole entry. The writer uses them for everything that the script would change, such as an own step called like a word, or one whose name has a line break. So nothing is ever lost |
| What isn't filled in yet | A step or condition with an empty blank is written as `json("...")`, the rest of its trigger as usual. An event that has no condition yet says `when = nil`. The checker names both |

A result, counter or name from a loop is gone at the end of the block it was made in, as in Lua.

## For programs

`scenario_box/format/script.gd`, after `setup(words)` and `know(scenario, remembered)`, which tells it the values and own steps of the rest of the mission:

| Call | Gives |
| --- | --- |
| `write({"events": {"x": ...}})` | The text, for one event or a whole scenario |
| `read(text)` | `{"events", "own_steps", "values", "lines", "found"}`. Use it only if `found` is empty |
| `lines` | From spot to line: `{"events.x.do.0.then.1": 12}` |
| `found` | `{"level", "line", "text", "fix", "at", "to"}`. `at` and `to` are letters counted from the start of the text |
| `sum("=waves * 2")` | The sum as a tree, or `{}` if it can't be worked out |
