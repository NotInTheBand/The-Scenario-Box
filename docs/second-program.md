# A battle in a program of its own

**Not switched on (December 2026).** Only tests turn it on (`ON` in `online/way_switch.gd`), and matches with others were only tried outside the game. Whole missions for one player ran in the real game on 29 December 2026 (0.1.277, Windows, nobody at the keyboard): playing, Gods Eye View, saving, going on, leaving, and a second program that breaks down. One program stays what everybody gets. This page is for people who change this part.

Defilade can have a battle worked out in a second program, so that the window only has to draw. For a scenario we ask for the same, by the game's own way. The picture gets smoother then. The battle itself gets no faster.

| File | |
| --- | --- |
| `game/second.gd` | The only file that knows the game's own starter for a second program |
| `online/second_window.gd` | In the window: a guest of the battle (`game/joined.gd`) with the way to it (`docs/way.md`) |
| `online/second_battle.gd` | In the second program: `battle.gd` without a window |
| `online/second_match.gd` | On both sides, only in a match with others: who is in it, and what of the story goes on to whom |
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
- Scenarios with mods that play along. `who_needs_one_program` in `companions.gd` names the one that needs it, and our notes say so. It needs `can_be_apart` and, as every mod with code, `"battle_process": "works"` in its `mod.json` (`docs/companions.md`, "In a program of its own"). With others in the match it stays in one program always
- From Gods Eye View: an AI commander, and keeping what was built as a scenario of one's own

## Gods Eye View

It works like the one of a player who joined a match: the window asks (`gods_eye/far.gd`), the battle does it (`gods_eye/at_battle.gd`). `_add_second_eye` in `main.gd` puts it beside the battle, without the parts that only a window needs. The battle has a single window there, so whoever asks has the rights of the host (`one_window` in `rights.gd`).

## With others

The host's battle can run in a second program beside the host's window (`match_begins`, `missing_match` and `begin_match`). The others see no difference: they join the battle's program by the game's own way and use the same way as always.

- Only the host's window is in the lobby. So it says who is in the match, with which role and whose Gods Eye View it is (`battle.people`), whenever something changes and once a second. If that list is older than 5 seconds, only the host's own window counts.
- Whoever is connected says themselves which friend they are. So a friend's window has to show it, by a mark in the lobby that only this player can set (`docs/way.md`).
- What the battle says goes to the host's window alone, and that passes on to each of them what is for them, as with one program.
- The groups are placed once everybody is in, or the game stops waiting for them.
- No second program waits while a lobby is open, so loading takes longest here.
- If the second program breaks down, the match is over for everybody, and the host reads why.

Tried outside the game with three real programs on one PC and a made-up Steam (host, battle, a friend): lobby, start, both with their goals, an order by the friend, going out and in again, a second program that breaks down, the end. Not with the real Steam, and not in the real game (December 2026).

## Who gets in, and when it ends

- The second program listens on this PC only while somebody plays alone. For each battle the window makes a secret by chance, keeps it in its memory and hands over only a fingerprint (`docs/way.md`). Whoever doesn't know the secret isn't the player's window, and nothing begins before that one is there. That keeps out programs that come by, not one that reads the game's memory or changes its files.
- Every wait ends: the window gives up after 60 seconds without a word and after 330 without getting on. A battle that waits on the page ends when the page is left, a lobby opens or the game closes. One without its window ends by itself after four minutes at most, or four and a half if something else is linked to it.

## Good to know

- A pause is the game's own: the window stands still, and the game has the battle stand still, too.
- Such a battle is saved in notes only (`docs/messages.md`, "A save"), written by the second program. It goes on in either way.
- **What the battle says is numbered** (`_say` in `second_battle.gd`), and the last 500 are kept. If the line breaks, the window says which number it had last (`battle.since`), and the rest comes once more. So nothing is lost, neither a goal nor the end. That is why the story keeps this simple way here and doesn't need the board of `docs/networked-story.md`, which is for windows that come in later.
- **"Play again"** stays in the program that is running, and the window stays in the battle: about 2 seconds outside the game, against 70 with a new program there. `_again` in `battle.gd` runs over there as it does with one program. The game would offer the emptied ground as a new match, and the window would be out of it, so `clear` in `field.gd` doesn't tell it (`quietly`). The game finds out by itself who has gone. The window clears up what only it remembers once it hears `left` (`_begin_anew` in `second_window.gd`, `forget_last` in `field.gd`). The way, its secret and the window's number stay. Ruins and craters stay, too, as with one program. Not tried in the real game yet (December 2026).
- After loading a save of the game itself, if the battle says no, or if it doesn't begin anew within 15 seconds, "Play again" starts a new second program (`_again_far`). While one starts that nobody had waiting, the player reads that this takes longer (`wait.second`).
- The game asks the window to join before the map stands there. So `begin` waits until the window is really in.
- **Loading.** Starting the second program takes about 20 seconds by itself (real game, December 2026), building the map there 5 to 13, and then the window builds it, too. Three missions took 23, 30 and 42 seconds against 13 to 16 with one program, and "Play again" 39 against 1, because it still started a program anew then. So `keep_ahead` in `second.gd` has it start as soon as the Scenarios page opens, by the game's own way for its skirmish page. It waits there and gets the scenario when the player presses Play (`_look_what_for` in `main.gd`). If the player leaves the page, the game ends it, and it ends by itself if the window's program is gone.
- Houses that a scenario adds or takes away are changed by each program for itself, as in a match with others.
