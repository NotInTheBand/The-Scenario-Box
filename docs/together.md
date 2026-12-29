# Playing together

Lobbies of our own for scenarios, apart from the game's normal ones. This page is for people who change this part. How a scenario gets to those who join is in [sending.md](sending.md).

**Experimental, and in 0.1.0 as such** (the user's decision, December 27, 2026). It has never been tried with a second person. On one PC, alone in a private lobby, a lobby was opened and left in the real game (December 24). Everything else below was tried with a made-up Steam and a made-up game. The button and the window say "experimental" until matches between people have gone well. Two things have to hold even when a match breaks: nobody's saves or normal games are harmed, and the way back to the main menu works. What was seen of that is in [release.md](release.md).

## Rules

- The game decides who gets in. Its passwords, removed and blocked players, versions and seats stay its own work. Our window leads to the game's page for passwords and never asks for one itself. "Remove" beside a player calls the game's own function, after a second press. It works only before the match: the game has no way to take one player out of a running battle. Who was removed can't come back to this lobby.
- A normal lobby afterwards is exactly as without this mod. Whatever `game/lobby.gd` switches for one of ours, `_give_back` switches back on every way out.
- We advise and never refuse. The host can start at any time, with anybody.
- Everything runs on the host. The others get what to show and send back answers.
- Somebody without the Box is never contacted, apart from one line in the lobby's own chat.
- **Our own connection is never open during a match.** Steam tells the whole game about every connection, and whether one of ours could throw somebody out of a match isn't known. So the host closes it before the match starts, and everybody else as soon as the lobby says that it starts. It opens again 3 seconds after a match, and the host calls only those whose `sbx_line` says `1`.
- In a match, units come only from the story and from whoever may use Gods Eye View: `only_we_place` in `field.gd`, from the moment the ground stands. After a change run `dev/tests/placing.gd`.

## Parts

| File | |
| --- | --- |
| `game/lobby.gd` | The only one that touches the game's lobby: finding, opening, joining, seats, the way into the match |
| `game/joined.gd` | A match on somebody else's computer: in, out, fog of war if the scenario needs it, the copy of the saved war |
| `online/room.gd` | What happens in a lobby: marks, sending, seats, ready, what the window shows. Knows neither the game nor Steam |
| `online/cast.gd` | Who has which role, and what they picked inside of it. Knows no window and no Steam |
| `online/story.gd` | The story for everybody in the battle, and their answers |
| `online/notes.gd` | Carries both during a match, as notes in the lobby |
| `online/gods_eye.gd` | What the others hear of Gods Eye View ([gods-eye.md](gods-eye.md), "With others") |
| `gods_eye/agreement.gd` | Who has agreed to Gods Eye View |
| `online/same.gd` | Which mods run, as fingerprints |
| `online/online.gd` | Puts them together. `main.gd` talks only to this one |
| `screens/together.gd` | The window |
| `screens/roles.gd` | Its parts about roles: rows, a role in full, the sheet on which the host changes something |
| `screens/eye_room.gd` | Its part about Gods Eye View |
| `screens/eye_sign.gd` | Over the battle: the sign that the host uses it, and the question in the middle of one |

## Marks

Short texts that Steam keeps with the lobby and with everybody in it. Strangers write them, so they are cut and cleaned before they are shown.

| On the lobby | |
| --- | --- |
| `sbx` | Version of these rules, now `1` |
| `sbx_id`, `sbx_scenario`, `sbx_title`, `sbx_print` | Pack, scenario, title, and the first 16 letters of the parcel's fingerprint. All scenarios of a pack have the same fingerprint |
| `sbx_seats`, `sbx_kind` | How many can play (at most 10, whatever the number of roles), and `versus` or `together` |
| `sbx_about`, `sbx_minutes` | First 300 letters about the scenario, and how long it takes, for the list |
| `sbx_needs` | The mods the scenario needs or plays with (`with_mods`), such as `winter:57,roads`, with the number of the page on Nexus Mods if it is known. At most 10 mods and 700 letters |
| `sbx_roles` | For the list: `[["West", ["+Commander Riker", "-Tank platoon"]]]`, `+` for taken. Names cut at 24 letters, 1,500 in all |
| `sbx_cast` | Who has which role, see below. Only this counts |
| `sbx_pick` | `all`, or `host` when only the host gives out roles |
| `sbx_level` | `easy`, `normal` or `hard`, as the host has picked. Shown only if the scenario has levels |
| `sbx_saved` | Goes on from a save: how many seconds into the battle that is. Empty: from the start |
| `sbx_eye` | What the host would like to do in Gods Eye View: `3.<fingerprint>.<scenario>;units,messages;west`. The last word is the side the host plays for, if others can play on another one. The number rises with every question. Empty: switched off. A fourth part, only while others can have it: `-` if the host hasn't got it, then `<Steam number>:<side they play for against others>:<parts, with + between, or nothing for all of them>` for each person, with commas between. A person with limits always has their parts there and then `:<12 letters>`, a fingerprint of the limits |
| `sbx_eye_off` | From whom the host took it since that question: their numbers, with commas. It counts at once |
| `sbx_eye_was` | While the host asks for more in the battle (`+`): the question that everybody had agreed to, which holds meanwhile |
| `sbx_eye_on` | For this match: `1` on, `0` off, `?` while the host asks in the middle of it, `+` while they have it and ask for more. Empty before and after |
| `sbx_trip` | `1` while a match is on its way to the next map by itself. The others read that |
| `sbx_run` | A new word for each match, so that notes of an older one don't count |
| `sbx_open` | `invited`: our list leaves it out. That hides it, but it is no lock. A password is one |

| On a player | |
| --- | --- |
| `sbx` | `1:` and the version of their Box |
| `sbx_state` | `asked`, `getting`, `checking`, `ready`, `no`, `refused`, `missing` |
| `sbx_wish` | The role they would like, see below. Only a wish |
| `sbx_have` | Which scenario `ready` is about: fingerprint, `.` and name, as on the lobby. `ready` for another one doesn't count |
| `sbx_ready` | `1` when they want to begin. The game's own mark is always given, because the game starts only when everybody has it |
| `sbx_eye_ok` | `yes.` or `no.` and the whole of `sbx_eye` that it answers. An answer to anything else doesn't count |
| `sbx_eye_had` | The last four questions they said yes to, with `\|` between, without those they took back. After a no to more, the host's computer puts the question from before back, and these yeses still count |
| `sbx_line` | `1` while their own connection waits for the host |
| `sbx_clock` | On the host: word of the match, battle time, and how fast it runs |
| `sbx_note`, `sbx_note` and a number | Notes during a match: a guest's for the host, and the host's for the guest with this number |
| `sbx_mods`, `sbx_share` | One short code for all mods, and `1` once they agree to compare |

## Roles

What a role is stands in [format.md](format.md#roles). Players only wish, and the host's computer decides. So two people who want the same role, a swap and a change by the host are all the same thing.

- `sbx_wish`: `<fingerprint>.<scenario>;riker;brings=medic`. The host looks at no more than one change a second from each player, and at 400 letters of it. A wish for another scenario doesn't count.
- `sbx_cast`: `<the same>|riker=<Steam number>;brings=medic|...`. Behind the number, `!` means that the host gave the role, `*` that the host picked inside of it. `-=<Steam number>` is somebody whom the host left without a role. Everybody checks it against the scenario, because the host is a stranger, too.
- Whoever comes in and has the Box gets the first free role, on the side with the fewest people, so that nobody has to pick anything and two people start against each other if several sides can be played. A free role goes to whoever wishes for it. A taken one stays with whoever has it, and the host sees the wish.
- **The host has the last word.** They can give anybody any role (whoever has it gets the other one in exchange), pick inside of it, or leave somebody without one. That stays, whatever the player wishes, until the host lets them pick again or they leave. The player reads what they were given and what they had picked.
- **Another round:** the host can turn the roles (`turn` in `cast.gd`). With as many people on every side that has any, everybody goes over to the next side. Otherwise everybody gets the next role that somebody has, so that four who play one against three have each been the one after four rounds. After a match the button stands on top of the host's panel, and whoever has got another role without picking it is told so.
- **Up to 10 people play in a match** (`MOST_PLAYERS` in `cast.gd`, the only place for this number), all on one side or in any split. More roles are fine, and `if_empty` counts for those without a player. The lobby holds one more than the scenario has roles, because a host may lead from above without one, but at least 6 and at most 10 (`_places` in `room.gd`).
- From the start of the match on, the cast stays as it is. So whoever comes back finds their role again, and another round begins with the same roles. Whoever comes in for the first time during a match has none.
- **The role decides the side, not the seat in the game's lobby.** Of those there are only three on each side. So at the start the host's Box says who plays where (`team_for` in `room.gd`), and puts everybody who comes in, also later, on the side of their role (`_put_on_their_sides` in `lobby.gd`). Whoever has no role watches on a side where somebody plays. Each Box still takes a free seat on the side of its role while there is one (`_sit`), so that the game's own pages look right as long as they can. With more than three on a side, the game's own lobby page shows some of them on the other side or without a seat. Only tried in a made-up game (December 2026).
- `room.gd` hands what was picked to the battle as `chosen`.

## Gods Eye View

With it the host changes the running battle from above ([gods-eye.md](gods-eye.md)). **Nobody plays a match with it who hasn't said yes to it.** Without that yes it stays off, and the match begins all the same: nobody is kept out, and nobody has to agree in order to play.

- It is off until the host switches it on, for a new lobby or in it, whole or only some of its parts. What the scenario doesn't allow (`gods_eye` in [format.md](format.md#gods-eye-view)) can't be switched on. The list of lobbies says which have it, and can leave those out.
- Everybody reads who asks, what they could do, and whether the host plays against somebody meanwhile, also when they are asked in the battle. Then they are **Ready, and I agree**, or **Ready, but without it**.
- **An AI program that commands** (`commander`) is something of its own. It is never part of "all of it": the host switches it on by itself, it needs units and orders, and the question names it. `commander` in `rights.now()` says whether it may, and `rights.ask_commander()` asks in the battle.
- The host can play a role meanwhile, or have none and lead only from above. Then all roles are for the others, who read that, too. So a mission for one can be played by two.
- An answer belongs to one question. If the host switches on something else, takes another scenario, or plays for another side or none, that is a new one, and whoever was ready isn't any more and reads why they are asked again. Switching it off takes nothing from anybody. An answer carries the question that was on the screen (`to`), so a yes pressed in the very moment in which the host changes something counts for nothing, and they are asked again.
- When a match goes on to another map of the same pack by itself, a yes goes on counting if the same people would have the same, word for word (`sets_out` and `arrives` in `agreement.gd`). The question keeps the name of the scenario it was asked for. Anything else is a new question, and the match goes on without the mode until all have agreed.
- The host's computer settles it as the match starts: on, if everybody who goes along has said yes, otherwise off for this match. Somebody without the Box can't be asked, so it is off while they are there. The host reads all this before, with names, and the button says "Start without Gods Eye View".
- **Somebody joins later.** If the match has it, they are asked in the lobby before they go in. If somebody turns up in the battle who hasn't agreed, it is off from that moment until they have or are gone.
- **The host thinks of it in the middle of a battle.** The key for it offers to ask the others. They answer with that key, or with Shift and that key, and the battle goes on meanwhile. One no, or no answer within a minute, and it stays off. If the host has it already and asks for more, what was agreed to goes on meanwhile, and after a no, too.
- **A yes can be taken back** in the battle: the key opens it, and with Shift it is taken back. The same card calls the host. Whoever took it back can give it again with the key, and the host needn't ask. Then it is off at once, for everybody. Three seconds later everybody leads again what the host had taken from them, the AI lets go of the sides, and orders still waiting are off (`give_back_from` in `gods_eye/control.gd`). What already stands on the field stays, and so do triggers. So that nobody is pestered, the host can ask three times in a battle at most, with two minutes between. A question that everybody said yes to doesn't count for that, so the host can name a friend 5 seconds after it. The question takes no answer in its first second, so that no press meant for something else counts.
- While the host is in it, everybody else sees a sign at the top, on both sides.
- `rights.gd` answers from what is so at that moment, before each action, and never remembers a yes.

### In anybody's hands: not switched on yet

Built in December 2026 behind `ON` in `online/way_switch.gd`, which is off. While it is off, only the host can have the mode, as above. Tried with a made-up Steam only.

- **Who has it** is one list, and there are four ways into it: the host; a role made for it (`gods_eye` on the role); a role that the host marks; a player to whom the host gives it. The host may give theirs away. In a scenario with a role made for it the lobby begins with the mode switched on, for that role and not for the host.
- **What each may do** is the smaller of what the lobby has switched on and what the maker allows: the role's own list if it has one, otherwise the scenario's. The AI commander stays the host's.
- **The question names everybody who would have it,** what each may do if that differs, and who plays against others. It says that they can see everybody, also the units of whoever reads it. Fewer people, or somebody who drops out, is never a new question. More people, more parts, or another side is one.
- **Limits** (`gods_eye` as an object, `limits.gd`): the question says for each person what the maker lets them do, how often, and what they have to spend, instead of all that Gods Eye View can do. `told` in `rights.gd` has it for the screens, with a fingerprint of the limits and of the numbers they spend. That is in the question, so any other limits are a new question, also for the next map and for somebody who changes to a role with the same parts and more of everything. Whoever hasn't got the scenario yet reads that there are limits. In the battle nobody has the mode with other limits than the agreed ones. A host who stands in has the limits of whoever isn't there: `seat` in the answer of `rights.now` says whose count. The mode stays shut where there are limits as long as nothing counts them (`counting` in `battle_desk.gd`).
- **In the battle** the host has the list in the pause menu ("Gods Eye View") and on the key. Taking it from somebody counts at once and asks nobody, and giving it back to them doesn't either. For somebody new everybody is asked. Until all have said yes, and after a no, everything goes on as before. A yes that is taken back ends it for all.
- **The host stands in** (`stands_in` in `agreement.gd`) once none of those people has been in the battle for 15 seconds of its own time, counted from its beginning or from when the last of them was there, or at once if they have left the lobby. Otherwise a host who plays against others would see everybody while somebody loads or their line breaks for a moment. They do it with what was agreed to and without the commander. The question says so.
- **A role without a side** looks on from above. The game still needs a side for them: `team_to_watch` in `cast.gd` picks one on which somebody plays. Such a role is never handed out by itself, not even to the host if it is meant for them (`host`): then only they can take it, or they give it to somebody else. Otherwise a player takes it, or the host gives it, and it doesn't turn when sides swap.
- `rights.now(who)` answers for one person at that moment. `who` is the number that the way between the computers gives a person, 0 for whoever sits at the battle's own window. `person_of` in `online.gd` turns it into the person as the lobby knows them. A number that nobody has gets nothing.
- The sign at the top names those who are up there, if it isn't the host alone (`names` in the message `eye`).
- **A call** goes to everybody who has it. Whoever goes there first takes it (`take_call`, with their name), it leaves the list for all, and the player reads who is having a look (`name` in `eye_heard`).
- When the host takes it from somebody, `online.gd` tells the battle's desk (`lost`), so their view closes at once and what they led goes back. `helped_by()` has the names for the closing screen.

The marks can be written by whoever they belong to, so a changed Box of a host can use it without asking, just as a changed game could. The question is for honest people.

## Messages between computers

As JSON, only between the host and one other player. `mods` goes over the connection of `send/steam_line.gd`, beside the messages in sending.md. `story` and `answer` go through the notes.

| `m` | From | |
| --- | --- | --- |
| `mods` | both | `list`: id, name, version and code of each mod. Only once both agreed |
| `story` | host | `show`: a message for the screens from [messages.md](messages.md) |
| `answer` | player | `do`: `"here"`, `"choice"` with `ask` and `choice`, or `"call"` with `call`, the event. The host fills in the seat. Also `"host"` with `at`, `[x, z]`: the player asks the host to look, in a match with Gods Eye View ([gods-eye.md](gods-eye.md)) |

`story.gd` lets only known messages with values of the right kind through. What `to` in a message doesn't allow somebody to see isn't sent to them. What the host's own files say, such as campaign progress, never goes along. A guest's screen only takes goals and names above people that the scenario has, because each of them stays there: with made-up ones a host could fill it until the game crashes. The only exception are 40 of each at a time whose names begin with `eye_`, which the host adds in Gods Eye View. The host takes at most 4 answers a second from one player.

### Notes

A note holds every message that the other side hasn't confirmed yet, so nothing is lost when Steam skips a version. First line: the guest's name for this visit (`<sbx_run>.<random>`), the number of the last part that came from the other side, and the number of the first part below. Then one part a line: `.` and the last or only part of a message, or `+` and one that goes on. At most 7,000 letters, which the host's notes for several guests share, because Steam takes 8,192 bytes and it isn't clear whether that is for one mark or for all of a player's. One version every half second. What doesn't fit waits. Whoever reads a note takes 4 messages from it in a frame, so that a full one doesn't make the game stand still.

The host writes its battle time only when the others' clocks would be more than half a second wrong, or after 10 seconds.

Everybody in the lobby could read these notes with a tool of their own. The Box shows nobody what isn't for them, but between opponents it is no secret. Never put anything private in a note.

How often Steam takes a new version of a note, and what the game does when one comes, hasn't been tried.

Names above people work for everyone: a `sign` carries the number the game gave the man, which is the same on every computer, and `joined.gd` finds him by it. Names can't be used for that, because each player may have another language.

## From the start to the end of a match

1. The host presses Start. The Box makes the list of files again. If something has changed, the others get it first.
2. The host's map loads. Then the game opens the match and waits, two minutes at most, for those who have the scenario. Nothing is placed on the map before that, because the game compares the maps. If the game can't open the match, it sets the lobby back to open. Then the host reads why and is back in the lobby (`broke_off` in `online.gd`).
3. Each of the others gets their own copy of the drawn land ready, copies their saved war and goes in by the game's own way. Who has the scenario from another day can come in later. Who doesn't have it gets it after the match.
4. Trenches, buildings and groups are placed. Then the battle begins.
5. Whoever is in first changes the houses as the host did: `changes`, `buildings` and `props` of the map, in the same order, because the game knows houses by their number (`for_guest` in `land.gd`). The game compared the maps before that, on the host's side as they were when they were loaded. Trenches and whatever falls from now on come from the game itself. Then this computer says `here` and gets the whole picture, then all that follows. A seat whose player isn't there after 30 seconds, or leaves, counts as empty, and `if_empty` in the scenario says who leads its groups.
6. A guest who leaves the battle, or loses it, is back in the lobby and can go in again with "Join the battle". They get the whole picture anew, but not what was said meanwhile. The same happens when more than 200 messages wait for one player. `story.gd` remembers what stays on whose screen, so that things which are over by then are taken away first. Until then their seat counts as empty.
7. At the end everybody has one button, "Back to the lobby". The host can start once more from there.
8. The connection of the match is closed on every computer as soon as its battle is over, on every way out (`end_match` in `lobby.gd`). Otherwise the player would still count as online after leaving the lobby, and no battle alone could start. The next match opens a new one. Only connections of our own matches are closed.
9. A match leaves nothing behind for the next battle, also one that never opened: `start_match` notes the sides and seats it found, and `end_match` puts them back. Whoever tried to go in has their saved war compared afterwards, whether they got in or not (`_with_war` in `joined.gd`).

While somebody is in a lobby of ours, Scenarios in the main menu leads back into it.

## Saving a match and going on with it

Only for a scenario with `"saved_as": "notes"` ([companions.md](companions.md#in-the-scenario)), because the game saves no match and loads none. Tried with a made-up game and a made-up Steam (December 2026), not in the real game and not with a second person.

- **The host saves,** with Save in the bar above the pause menu. The battle goes on meanwhile: notes are written within one frame. The save says which roles had a player, never who they were.
- **A lobby goes on from a save** in three ways: "With others" in "Your saves", the list "Where to begin" while a lobby is opened, and by itself after a match in which the host saved. After a victory it doesn't. The host can still choose "From the start instead". Everybody reads in the lobby that it goes on from a save, and how far into the battle.
- Difficulty and what was picked inside the roles stay as saved. **Who has which role is decided in the lobby,** as always. `load_state` in the engine keeps those who play now: the men of each role listen to whoever has it, those of a missing player to whoever stands in (`if_empty`), and a question that was put to somebody who isn't there is over. A role with `leave_out` that had no player then has no men in the save, which the host reads.
- A save of a match can be gone on with alone, and one of a player alone with others, as long as the scenario has two roles. A mission of a campaign can't.
- With others the battle isn't stopped after loading. Whoever is late has the usual 30 seconds until their seat counts as empty.
- **What was changed in Gods Eye View is in the save:** groups that were placed, triggers, places, goals and messages, orders that wait, and what the AI was told to lead. Checked like a scenario when the save is opened. As with everything in notes, a group comes back with as many men as it had, but not with their wounds, their ammunition, or a skill and a protection that single units were given from above. The save doesn't say who changed what. The question about Gods Eye View is asked anew in the lobby, and a yes never comes out of a file. Tried with a made-up game (December 2026).
- The others need no save of their own, and they get none.

## When something breaks

Whoever is out of a match is back in the lobby, or in the list if the lobby is gone, and reads why. Nobody waits in front of an empty screen.

| What happens | What the player gets |
| --- | --- |
| A guest is on the way in | A picture with the title and the host's name, and "Back to the lobby", until the map loads (`join`) |
| The host waits for the others | "Back to the lobby" beside the line about waiting (`stop_waiting`) |
| No connection within 12 seconds, or it ends on the way | Back at once, with the reason if there is one (`is_linked`, `why_ended` in `lobby.gd`) |
| The host's battle ends, or the connection does | "The host has ended the battle.", or what the game says. Nothing after the story's own end, or when the player left |
| The lobby closes during the battle | A line in the battle, and once more in the window afterwards. The battle itself goes on |
| No word from the host's story for 30 seconds | A line that goals and messages may be missing, and another one when it goes on. The host writes at least every 10 seconds |
| A guest gets into the match without our button | That connection is closed (`_only_our_way`), because the story wouldn't come along, and a line says which way works |
| Steam doesn't answer when joining a lobby | A line after 20 seconds, and the list can be used again |

**Off altogether:** "Playing together" in Options (`together` in `settings.gd`). Then `rest` in `lobby.gd` takes our connections to the game's lobby away and looks for no lobby, also from the start of the game on, and the window says why there is none. In a lobby it counts once the player has left it.

The report that players can copy says when a lobby and a match began and in which way they ended, without names and without what the game or the host said.

A reason can come from the host's computer, so `parcels.shown` cleans and cuts it first, and it always stands behind "The game says:".

If the host leaves, the lobby closes for all, so the window asks first when others are there: nobody else's computer has the story. If only the lobby is gone and the host's battle goes on, everybody else's seat counts as empty.

## Between window and `online.gd`

The window says `find`, `open` (`pack`, `scenario`, `kind`, `eye`: with Gods Eye View, `slot`: a save to go on from), `from_start` (from the host: no longer from a save), `join` (`lobby`), `leave_lobby`, `invite`, `choose`, `sit` (`seat`, `picks`: what was picked inside of it), `cast` (from the host: `number` and `do`: `give` with `seat`, `pick` with `choice` and `answer`, `keep` with `on`, or only `do`: `turn`), `level` (`level`, from the host: the difficulty), `who_picks` (`by_host`), `ready_mark` (`on`, `eye`: whether they agree to Gods Eye View), `eye_parts` (`parts`, from the host: what it may do, `[]` switches it off), `eye_who` (from the host: `number` or `seat`, `on`: who has it; not switched on yet), `eye_answer` (`yes`, from a guest who is asked outside of "ready"), `say`, `start_together`, `go_in`, `remove` (`number`, from the view), `get` (`media`), `get_not`, `get_media`, `compare_mods`, and to `main.gd` `read_briefing`, `together_closed`, `game_page`, `copy_mods` (`name`, `list`) and `tips` (`on`). It is told `lobbies` (`list`), `room` (`view`, all it shows), `out` and `note` (`text`).

## What isn't there yet

- More than six sides. The game can't carry more, so ten people can't play everyone for themselves. Six were tried in the real game with one person and the AI (December 28), and with several people only in a made-up game.
- Coming into a role that is empty or led by the AI while the match runs. `join_late` in a scenario is kept for that.
- A block of flats that the scenario takes away moves the numbers of the blocks behind it. Whoever comes in late can see an old hit on the wrong block until then.
- A joined player can choose only the groups they may lead, once the host's list has come (`eye` messages, [gods-eye.md](gods-eye.md)). Without the Box on their computer, or if an update of the game gets in the way, the host takes back orders to locked groups. Between two players of one side nothing takes an order back.
- Campaigns together.
- Saving a match whose scenario isn't saved in notes. The game saves no match.
