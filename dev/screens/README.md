# Our screens without the game

A small Godot project that shows every screen in turn, presses keys and clicks as a player would, and checks what comes out. It loads the scripts from `scenario_box/` as text, as DefiladeSE does. Needs Godot 4.7.1.

```
godot --path dev/screens                           # watch it, about 30 seconds
godot --path dev/screens -- --shots=/some/folder   # also save a picture of each screen
```

It ends with "All tries passed." or names what failed, and the exit code says the same. On a computer without a screen, put `xvfb-run -a` in front.

- `--resolution 1280x720` (before the `--`) tries another size of window.
- `--unscaled` draws a small window with every pixel as it is, which is harder than what we fit everything to: `--resolution 1280x720` shows as much as 1600x900 otherwise. Not all tries pass with it.
- `--text=150`, `--contrast` and `--calm` show everything with these settings of a player.
- `--no-art` leaves out our drawn pictures (`scenario_box/art/`), so everything looks as it does with "Drawn pictures" off. `dev/editor` knows it, too.
- `--only=sounds` tries only the part with that name in `main.gd`.
- `--long` makes every text of ours 40% longer, as in other languages.
- `--language=de` shows our texts in that language, for the first scene, `together.tscn` and `gods_eye.tscn`.
- `--menu=`, `--page=` and `--battle=` put a picture behind the screens. Use your own screenshots, and don't commit them.

`godot --path dev/screens together.tscn` does the same for the window for playing together, with made-up lobbies.

`godot --path dev/screens shipped.tscn` shows the missions that come with the mod: page, briefing, the longest line and question, the fullest list of goals, and the end. `story/play_through.gd` plays each one, so what is shown is what the mission really says. It names every text that is cut off. `-- --mission=bridge` takes only those with that in their file name, and `--packs=/a/folder,/another` adds packs of your own, and `--seat=god` shows them as that role (they have no cover, which it counts as a fault).

`godot --path dev/screens skirmish.tscn` tries the switch for Gods Eye View in the lobby of a normal skirmish. `--lobby=` puts a picture of that lobby behind it.

`godot --path dev/screens gods_eye.tscn` shows the screen of Gods Eye View over a made-up battle seen from above. As it is, you can play with it by mouse and keyboard. With `-- --try` it goes through everything by itself and checks what comes out; `--shots`, `--text`, `--contrast` and `--calm` work as above. Every action it sends is looked at with the same check that the mode uses.

The menu here is a stand-in with only what our button looks for. **Whether the button finds its place in the real menu, and whether our panels stay clear of the game's, has to be tried in the game.**
