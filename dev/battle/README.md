# Battles without the game

A small Godot project that stands in for Defilade. It runs the whole mod in it: the menu button, the page, the story engine, `scenario_box/game/` and the screens, and checks what comes out. Needs Godot 4.7.1.

```
dev/battle/run.sh <Godot>                # every test at the same time, about 30 seconds
dev/battle/run.sh <Godot> orders         # only tests with this in their name
```

The scripts in `scripts/` have the names that `field.gd` calls. **What they do is made up:** men walk in straight lines, nobody takes cover, the AI walks to its aim. So this shows that our own part is right: who is where, which order was carried out, what is cleaned up. It says nothing about how the real game reacts. That has to be tried in the game.

When `field.gd` calls something new, add it here with the simplest behaviour that will do. Never copy anything from the game.
