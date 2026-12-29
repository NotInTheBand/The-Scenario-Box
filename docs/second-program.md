# A battle in a program of its own

**Not switched on (December 2026).** Only tests turn it on (`ON` in `online/way_switch.gd`), and it was only tried outside the game. One program stays what everybody gets. This page is for people who change this part.

Defilade can have a battle worked out in a second program, so that the window only has to draw. For a scenario we ask for the same, by the game's own way. The picture gets smoother then. The battle itself gets no faster.

| File | |
| --- | --- |
| `game/second.gd` | The only file that knows the game's own starter for a second program |
| `online/second_window.gd` | In the window: a guest of the battle (`game/joined.gd`) with the way to it (`docs/way.md`) |
| `online/second_battle.gd` | In the second program: `battle.gd` without a window |
| `game/battle.gd` | On both sides. In the window it is `APART` while the battle runs over there, and hands on what it is told |

## How it goes

1. The player starts a scenario. `battle.gd` in the window checks it and copies the saved war, as always.
2. In place of building the map, `field.start` asks the starter (`elsewhere`). It gets what a start needs as plain data: pack, scenario, role, difficulty.
3. The game starts the second program with the same mods. `main.gd` finds out there that a battle of ours is meant and loads only what a battle needs. It reads the pack anew and has the drawn land put in while the game builds the map.
4. The game brings the window in, and the window builds the same map. Then the groups are placed over there, and the briefing comes.
5. What `battle.gd` says over there arrives in the window as news `battle.told`, the time as a hint. What the player presses goes over as a request `battle.hear`.

`main.gd` and the screens talk with `battle.gd` as ever and needn't ask where a battle runs. **Nothing may ask how many programs there are to decide whether it works.**

## If there is no second program

The player's own choice in DefiladeSE or another mod that hasn't said that it copes (`keeps_here` in `solo.gd`), too little memory, an update of the game: `begin` in `second.gd` says no or isn't asked, and the battle comes in the window. Nobody has to press anything, and a line in the notes says why.

If the second program breaks down in the middle, the window goes back to the main menu and the player reads what happened.

## What stays in one program for now

- Tries from the editor, because what is open there may not be in a file yet
- Matches with others
- Scenarios with mods that play along
- Gods Eye View: it can't be opened during a battle over there yet

## Good to know

- A pause is the game's own: the window stands still, and the game has the battle stand still, too.
- Such a battle is saved in notes only (`docs/messages.md`, "A save"), written by the second program. It goes on in either way.
- "Again" always starts a new second program. Clearing the same ground over there ends the match for the window (seen outside the game).
- The game asks the window to join before the map stands there. So `begin` waits until the window is really in.
- **Loading.** Starting the second program takes about 20 seconds by itself (real game, December 2026), building the map there 5, and then the window builds it, too. So `keep_ahead` in `second.gd` has it start as soon as the Scenarios page opens, by the game's own way for its skirmish page. It waits there and gets the scenario when the player presses Play (`_look_what_for` in `main.gd`). If the player leaves the page, the game ends it.
- Houses that a scenario adds or takes away are changed by each program for itself, as in a match with others.
