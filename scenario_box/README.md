# The mod's folder

Empty for now. When building starts, this becomes the folder that players copy into Defilade's `mods` folder. Everything the mod needs has to be in here, and nothing else.

The planned layout:

| Path | What goes there |
| --- | --- |
| `mod.json`, `main.gd` | What DefiladeSE reads first. `main.gd` only starts the other parts |
| `menu/` | The Scenarios button and its pages |
| `editor/` | The map, events, lines and testing windows |
| `run/` | Starting a scenario, running its events, ending it |
| `story/` | Talks, title cards, briefings, campaigns and their progress |
| `online/` | Our own lobbies, and the check that everyone has the same files |
| `format/` | Reading, checking and writing scenario files |
| `steps/` | The one list of conditions and steps. The editor, the checker and the guide for AI assistants are all made from it |
| `examples/` | Scenarios that come with the mod |
| `text/` | The mod's own words, one file per language |
