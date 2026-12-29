# What is missing for 0.1.0

One list for everybody who works on The Scenario Box. A point is ticked only when it was seen to work, not when it is built. 0.1.0 goes out when all of "Has to be done" is ticked and the user has said yes.

State: December 29, 2026. **Not ready, and it waits for Defilade - Radio and Dismount.**

**What 0.1.0 is** (the user's decision, December 27): a tool with which players make missions. The missions that come with it are **Demo Missions**, there to learn from and to show what the Box can do. So how hard they are, and how well balanced, holds nothing up. What makers need does.

**Playing together is in it as experimental** (the user's decision, December 27). It has never been tried with a second person, and the button, its window, the README files and the page on Nexus Mods say so. Matches may break. What they may never do stands below, under "When a match breaks".

**It needs our mod Defilade - Radio, and both are released together** (the user's decisions, December 28). From then on all sound of the Box goes through Radio: music, voices, talking noises and sounds around. Radio also works alone. It isn't built yet, so a file of the Box made before the move is a test build and never the release.

**It needs our mod Dismount, too** (the user's decision, December 29). It shows who sits in a vehicle and lets men out one by one. Each scenario has a switch for it, off by default. Dismount isn't out yet, so it has to be released before the Box or together with it, in a version that has `door.gd`.

**It is made from `main`** (the user's decision, December 29). Until it is out, the networked work stays outside `main` wherever it changes files that today's missions use.

The order: a version of our mod manager with the page for Radio comes before the two or together with them, and Radio and 0.1.0 together. The Box and its sound work without the manager. Only adding one's own songs to the radio needs it.

## Has to be done

"In the game" means in the real Defilade, in its present version.

### The way of a maker, in the game

- [x] Begin a mission on a map, place a squad, add waves of attackers, press "Play it", and be back in the editor with everything still there and a word on how it went (December 27).
- [ ] Save it, close the game, and go on with it the next day.
- [ ] Make a file of it for others, and install that file as a player would: with our mod manager, inside the Box, and by hand. Then play it.
- [ ] A person has gone this whole way with nothing but the guide. Until now a program did the clicking.

### Orders that makers will give, in a battle in the game

- [x] Pull back when nobody is shooting (December 27).
- [ ] Pull back under fire: at once, all of them, to the place they were told.
- [ ] Lie in wait: everybody hides, and nobody is seen before the trap closes. If some are found, only those get up. The second half was seen on December 27, the first not yet for every man.
- [x] An attack always comes to an end, so that a mission waiting for it goes on (December 28: the two attacks that had gone on for minutes ended).
- [ ] A gun that was placed is manned.
- [ ] Land the maker drew, with a road, a bridge, a trench and houses, is used by men and vehicles as it looks. Seen in parts only (December 25 and 26).

### The Demo Missions, in the game

- [ ] Each one starts, shows what it is there for, and comes to an end without a fault. Three were played to an end on December 27, as they were that day: *The Quiet Road*, *The Sallow Bridge* and *One More Trip*. The seven of `seven_more` started on December 28 and ran for a minute each, but nobody has played them to an end.
- [x] The way from a won mission to the next one of the campaign (December 27).
- [ ] An achievement is shown when it is earned, stands on the closing screen, and is still there on the Scenarios page after the game was closed. Built on December 29, never seen in the game. No Demo Mission has one yet.
- [ ] Save in the middle and go on, with goals and talks as they were. Save a second time beside the first, and go on with each of them from the mission's page and from "Your saves". A program saved and went on several times on December 28, and the story went on. The two pages were not part of that.
- [ ] Two faults of December 24 were mended and have to be seen gone: countdowns ran out too early from the second battle on, and W, A, S, D, Q and E moved the camera behind the briefing.
- [x] "Start over" gives the same mission once more, and so does its fresh map (December 28).

### What can be heard

The user has listened to a film of all of it (December 28) and likes the noises in which people talk. The music and the sounds around that we had made with small programs don't come with the mod. In the game nobody has heard anything yet. That goes for the kinds of sounds, too: how loud each is, how far it carries and how many are heard at once are guesses until somebody has listened. Hearing from one's own character, and the marks around them, were tried outside the game only.

- [ ] `PLAYS_BY_RADIO` in `screens/heard.gd` is on. The guide and the editor speak of the radio already, so no copy for players is made from `main` before that.
- [ ] The sound code has moved to Defilade - Radio, and all of the Box's sound goes through it. This comes first. Whatever was tried with the Box's own sound before the move has to be tried again after it, so the points below count only then.
- [ ] Without Radio, with it switched off or too old, the Box says so in plain words, and says what to do with a mod manager and by hand. The player always gets back to the main menu.
- [ ] Turning the music off, or keeping one's own, never silences the voices and sounds of a mission.
- [ ] `dev/tests/all_sounds` has real music and sounds: files with the same names as those in its `media/` go in their place. Until then it is only a test.
- [ ] A person has listened to it in the game: everything is heard, voices are understood beside the rest and beside the game's own sounds, and nothing is unpleasant.
- [ ] Sounds stop in the pause menu, after "Start over" and on the way to the main menu, as they should.
- [ ] The user's music is in `scenario_box/music/`: every .ogg, .mp3, .wav or .qoa there is offered in the tab Music as "ready-made", called by its file name, so call the files as makers should read them. Nothing else has to be changed. Before that: its licence allows it here and is named in `README.md`, and each file has at most 12 MB (five minutes at 320 kbit/s), or it isn't sent to joining players. The folder is part of every download, so look at the size, too. Without files nothing of it shows.
- [ ] Decided whether 0.1.0 brings ready-made sounds. The ones made in code are out again. Files of the user go into `scenario_box/sounds`, named as its `README.md` says: `rain`, `wind`, `thunder`, `guns`, `birds`, `crickets`, `water`, `fire`, `siren`, `bell`, `static`, as `.ogg`, `.mp3`, `.wav` or `.qoa`, and `thunder_1`, `thunder_2` if there are several. The editor then offers them by itself. Without any, makers bring their own, and nothing is missing.
- [ ] A maker drops recordings of their own onto the window in the game, and they arrive.

### What belongs to the player

- [x] The player's own saves and their saved war are as before (December 24), and a normal battle afterwards is, too (December 27).
- [ ] Both once more with the file that goes out.

### When a match breaks

It may break, but nobody's saves or normal games may be harmed, and the way back to the main menu always works.

One PC can show these, with one person alone in a private lobby. **Opening a lobby on Steam needs the user's yes each time.**

- [x] A private lobby opens and can be left again (December 24).
- [ ] A match starts, and the pause menu leads out of it, back to the lobby and to the main menu. On December 28 a match with one person started, and both ways out worked, but a program chose them instead of pressing the buttons in the pause menu.
- [ ] The host saves a match of a scenario in notes, and the lobby goes on from there, with the same people and with one fewer.
- [ ] A mod that plays along talks between two computers (docs/companions.md, "Talking"), and the match runs as smoothly as without it.
- [x] The game is ended by force in the middle of a match. After the next start the menu is there, and a mission can be played (December 28, twice).
- [ ] After each of these, the player's saves and their saved war are the same, byte for byte. So it was on December 28 after a match, after both ways out and after the end by force, with a made-up file in the place of a saved war. Open: a real one, and a match saved in notes.
- [ ] After each of these, a battle alone runs, and the game doesn't think it is still online. On December 24 it did. That was mended, and on December 28 it was right after a match of a scenario, after both ways out and after the end by force. Open: a match saved in notes.
- [ ] A lobby of the game's own, private, opens and starts a match as it does without the Box. With "Playing together (experimental)" switched off in Options, too. With it switched on, that worked on December 28.

These need a second person with a PC and a Steam account of their own, so they stay untried unless there is such an evening. They don't hold 0.1.0 up, but the texts have to say that nobody has seen them:

- Somebody joins, gets the scenario and plays to the end.
- Four people on one side, and five or more in a match: everybody stands on the side of their role, and the AI keeps its own.
- Several people on three to six sides, each against all others (*Each Alone* in the Test Range): each leads their own men, and whoever has nobody left is out and watches. With one person it worked on December 28 (0.1.277): six sides fought each other, those with nobody left were out, the last one won, and the game's own page for skirmishes was as before. There the player was never the one who is out.
- Somebody on the way in changes their mind: "Back to the lobby" is there until the map loads, and it works.
- Somebody who joined leaves, or loses the connection, and goes back in.
- The host leaves, or their game crashes, while somebody else is in the match: that person gets back to the menu.
- The host ends the battle: whoever joined is back in the lobby and reads why.
- The host waits for somebody who still loads and presses "Back to the lobby": both are in the lobby, and a second start works.
- The host pauses for more than 30 seconds, and nobody is told that the host has fallen silent.
- The saves and the saved war of somebody who joined are as before.

### The release

- [ ] Dismount is out, in a version with `door.gd`, and its address stands in `PAGE` in `scenario_box/game/dismount.gd`, in `README.md`, `README-players.txt` and on the page on Nexus Mods. Our mod manager reads `requires` in `mod.json` as needed, so it has to be able to say where Dismount is.
- [ ] `scenario_box/mod.json` says where the mods it needs are, for our mod manager from 0.6.3 on: under `needed_mods`, the page number of Dismount and of Defilade - Radio on Nexus Mods (`"page": 123`), and as `version` the oldest one the Box works with. The format is in `docs/needed-mods.md` of the manager. Until the page is in there, players get a search for the name. Radio's entry comes with its line in `requires`.
- [ ] A mission that "Publish" packs says the same about The Scenario Box, with `BOX_PAGE`, in `pages` of its `pack.json` or in `needed_mods` of its `mod.json`. Otherwise the manager only offers a search for the Box.
- [ ] With Dismount in the game: in a mission with the switch on (*Cold Engine*) its window opens and lets a man out, in one with the switch off neither window nor key does anything, and after the mission it works in a normal battle as before. Once without Dismount: the line above the list, its steps, and the line on the briefing. Tried outside the game only (December 29).
- [ ] The notice "The Scenario Box needs Defilade - Radio and Dismount" stands in a box near the top of `README.md`, `README-players.txt` and the page on Nexus Mods (the user's wish, December 28), without "isn't out yet" and without the line about test copies.
- [ ] Defilade - Radio is finished, tried in the game, and goes out together with the Box. `README.md`, `README-players.txt`, the page on Nexus Mods and the pages that "Publish" writes for makers name it as needed, with its address.
- [ ] Everything the Box says about our mod manager is true for the version that is out by then. For makers' files that is so: 0.6.1 installs them, and only the add-on label comes with 0.6.2. Each tip in `screens/tips.gd` still has to be compared with it.
- [ ] The Box knows the number of its own page on Nexus Mods (`BOX_PAGE` in `scenario_box/share/packer.gd`), because the texts for makers' pages lead there. So the page is begun, unseen, before the file is made.
- [ ] The format holds: every mission that works in 0.1.0 has to go on working after it.
- [ ] `README.md`, `README-players.txt` and the page on Nexus Mods say what works and what was never tried, with pictures from the game.
- [ ] The mark of this version of Defilade is in `TRIED` in `care/health.gd` ([after an update](after-an-update.md)).
- [ ] Every sound, picture and font that isn't ours is named in `README.md` with its licence.
- [ ] `python3 dev/check.py` and the checks on GitHub pass for the commit that goes out.
- [ ] The file that is uploaded is, byte for byte, the one that was tried in the game. Our mod manager's safety check has looked at it, and what it says is true.
- [ ] **The user has said yes to this release.**

## Doesn't hold it up

It may go out like this if the page on Nexus Mods says that nobody has tried it in the game. Whatever turns out broken is left out or switched off instead.

- How hard the Demo Missions are, and how their times and strengths fit.
- Hills, lakes, fords and marshes, houses that come down, the steps `put` and `lay_mines`: seen in parts, or outside the game only.
- An AI program that commands a side in Gods Eye View. In the game only a stand-in for one has done it.
- The Claude helper, a download of its own. Until it was installed in the Claude app on Windows once, it isn't offered for download.
- German, which no native speaker has read.

## After 0.1.0

- Playing together without the word "experimental", once evenings with other people have gone well.
- The World Editor as a program of its own.
- More maps, languages, and kinds of steps from other mods.

Whoever finishes a point ticks it in the same pull request and says in a few words how it was seen.
