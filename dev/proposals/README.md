# Proposals

Missions that nobody has decided on yet. Players don't get this folder, and the Scenarios page doesn't list it. A proposal that is taken moves to `scenario_box/examples/`, with everything `CLAUDE.md` asks of a Demo Mission: its sentence on the page, its lesson, faces and a cover.

## up_there: Somebody Up There

A role called God leads from above ([docs/format.md](../../docs/format.md#roles-that-lead-from-above)). One or two squads walk about 550 m to a chapel to ring its bell. God has five buttons, three that bring trouble and two that help, and can place whatever they like in Gods Eye View. Whatever comes by a button is announced eight seconds before, so the squads can do something about it. The ending says how close it was, and the best one for God is half of them getting there. If nobody is God, the story sends the trouble itself.

To try it, copy `up_there` into `mods`, beside a Scenario Box that knows such roles. Tried in dry runs only (December 2026), so strengths and times are guesses.

```
godot --headless --no-header --path . --script scenario_box/box.gd -- dry dev/proposals/up_there
xvfb-run -a godot --path dev/screens shipped.tscn -- --packs=$PWD/dev/proposals/up_there --mission=somebody --seat=god
```
