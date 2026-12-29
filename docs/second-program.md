# A battle in a program of its own

**Not switched on (December 2026).** Only tests turn it on (`ON` in `online/way_switch.gd`), and whole missions were only tried outside the game. In the real game a small probe showed on Windows that Defilade 0.1.277 does run a scenario's battle in a second program. One program stays what everybody gets. This page is for people who change this part.

Defilade can have a battle worked out in a second program, so that the window only has to draw. For a scenario we ask for the same, by the game's own way. The picture gets smoother then. The battle itself gets no faster.

| File | |
| --- | --- |
| `game/second.gd` | The only file that knows the game's own starter for a second program |
| `online/second_window.gd` | In the window: a guest of the battle (`game/joined.gd`) with the way to it (`docs/way.md`) |
| `online/second_battle.gd` | In the second program: `battle.gd` without a window |
| `online/joining.gd` | On both sides: begins the way between them, and everything that uses it (`docs/way.md`) |
| `game/battle.gd` | On both sides. In the window it is `APART` while the battle runs over there, and hands on what it is told |

## How it goes

1. The player starts a scenario. `battle.gd` in the window checks it and copies the saved war, as always.
2. In place of building the map, `field.start` asks the starter (`elsewhere`). It gets what a start needs as plain data: pack, scenario, role, difficulty.
3. The game starts the second program with the same mods. `main.gd` finds out there that a battle of ours is meant and loads only what a battle needs. It reads the pack anew and has the drawn land put in while the game builds the map.
4. The game brings the window in, and the window builds the same map. Then the groups are placed over there, and the briefing comes.
5. What `battle.gd` says over there arrives in the window as news `battle.told`, the time as a hint. What the player presses goes over as a request `battle.hear`.

`main.gd` and the screens talk with `battle.gd` as ever and needn't ask where a battle runs. **Nothing may ask how many programs there are to decide whether it works.**

## The choice

One program is what everybody gets. "Battle in a second program" under Options (`two_programs`) asks for two, and says that loading takes longer. Without the switch the row isn't there. "Always two" and "Always one" in DefiladeSE go over it.

## If there is no second program

The player's own choice, another mod that hasn't said that it copes (`keeps_here` in `solo.gd`), too little memory, an update of the game: `begin` in `second.gd` says no or isn't asked, and the battle comes in the window. Nobody has to press anything, and a line in the notes says why.

If the second program breaks down in the middle, the window goes back to the main menu and the player reads what happened.

## What stays in one program for now

- Tries from the editor, because what is open there may not be in a file yet
- Matches with others
- Scenarios with mods that play along. `who_needs_one_program` in `companions.gd` names the one that needs it, and our notes say so. One that can do without a window stays in one program, too, until the way over there is handed to it
- From Gods Eye View: an AI commander, and keeping what was built as a scenario of one's own

## Gods Eye View

It works like the one of a player who joined a match: the window asks (`gods_eye/far.gd`), the battle does it (`gods_eye/at_battle.gd`). `_add_second_eye` in `main.gd` puts it beside the battle, without the parts that only a window needs. The battle has a single window there, so whoever asks has the rights of the host (`one_window` in `rights.gd`).

## Good to know

- A pause is the game's own: the window stands still, and the game has the battle stand still, too.
- Such a battle is saved in notes only (`docs/messages.md`, "A save"), written by the second program. It goes on in either way.
- "Again" always starts a new second program. While one starts that nobody had waiting, the player reads that this takes longer (`wait.second`). Clearing the same ground over there ends the match for the window (seen outside the game).
- The game asks the window to join before the map stands there. So `begin` waits until the window is really in.
- **Loading.** Starting the second program takes about 20 seconds by itself (real game, December 2026), building the map there 5, and then the window builds it, too. So `keep_ahead` in `second.gd` has it start as soon as the Scenarios page opens, by the game's own way for its skirmish page. It waits there and gets the scenario when the player presses Play (`_look_what_for` in `main.gd`). If the player leaves the page, the game ends it, and it ends by itself if the window's program is gone.
- Houses that a scenario adds or takes away are changed by each program for itself, as in a match with others.
