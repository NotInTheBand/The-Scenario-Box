# What is missing for the first release

One list for everybody who works on The Scenario Box. It says what stands between today and version 0.1.0 for players. A point is ticked only when it was seen to work, not when it is built. The first release goes out when all of "Has to be done" is ticked and the user has said yes.

State: December 24, 2026. **Not ready.** The first long run in the real game was on December 24: of 34 steps 19 passed, 14 had something to look at, and one failed.

## Has to be done

### In the real game

- [ ] **The run in the real game has passed.** The first one found faults, below. A second one repeats the steps with faults. Both come before anything else on this page.
- [ ] Every fault from that run is mended and its step repeated:
  - [ ] Countdowns of questions and calls ran out too early from the second battle on, and going on from a save would have pushed the story ahead. Mended, not repeated yet.
  - [ ] W, A, S, D, Q and E moved the camera behind the briefing. Mended, not repeated yet.
  - [ ] After a match from our menu, no battle alone started. Mended (pull request 114), not repeated yet.
  - [ ] "Play it" in the editor didn't get as far as a battle.
  - [ ] Riflemen didn't storm, and nobody manned a machine gun.
  - [ ] "Start over" keeps the ground as the battle left it: craters stay, and what was destroyed stays destroyed. The bar in the pause now says so and offers a fresh map. Not seen in the real game yet.
- [ ] In the editor and in a battle: houses of the map moved, taken away and in ruins, new trees, walls, cars and hay, and trees cleared. Men find ways around them and take cover there, and a joined player sees the same. A first run in the real game's 3D view (December 25) went well for trees, walls, pieces and streets. Not seen yet: a house taken away together with its windows and doors (they stayed in the air, mended), a house coming back on undo, buildings coming down, battles, joined players.
- [ ] In a battle on drawn land: hills, rivers, fords, lakes and marshes, used by men and vehicles. Seen on December 25 on one winter map: a squad and a tank went over a hill, and squads waded through a ford and a marsh. The tank crossed the ford above the water (mended, not repeated yet), and hills were too dark (mended after comparing pictures from the game). Not seen yet: autumn and desert maps, and a joined player with the same land.
- [ ] The same with Defilade 0.1.275 (December 25). That update switched fords, lakes and marshes off (mended). Outside the game, the same codes give the same maps and drawn land comes out the same as before. Also a "Realistic autumn" map: a battle with a drawn road worked on one map (December 26), but the flat map didn't show its lakes. That is mended and has to be seen there. Tank and squads went through a ford and a marsh the same day.
- [ ] In a battle: a bridge and a causeway over a river, a lake and a marsh, used by men, vehicles and supply lorries; a bridge shot to pieces; yards around houses; the banks chosen for a river. Tried outside the game only (December 25).
- [ ] In a battle: the steps `put` (a squad, a vehicle with men in it, a group that the AI leads) and `lay_mines`. The mines can be seen, only the other side sets them off, and they are gone after "Start over". Tried outside the game only.
- [ ] A normal battle, the player's saves and their saved war are the same after a scenario as before it.
- [x] The speed is measured in a battle of 400 men: on December 24 the whole mod took 0.07 to 0.12 ms a tick on average on one player's PC, in two battles of 90 seconds. 99 of 100 ticks took less than 0.72 ms, the slowest one 53 ms, and nobody knows yet why. The aim is 0.1 ms.
- [ ] The mark of that version of Defilade is in `TRIED` in `care/health.gd` ([after an update](after-an-update.md)).

### Something to play

- [ ] **At least one mission has a map that fits.** The campaign Hold Your Fire, the six scenarios for several players and *The Chapel* have maps of their own now, but nobody has seen them in the game. Cold Engine, *The Quiet Road*, *Bread Run* and the Test Range are on maps of the game that were picked by pictures (December 2026). Only the starters still say `NOT-CHOSEN-YET`, because their makers choose the map.
- [ ] A person has played that mission from its start to each of its endings, and it is fun.
- [ ] Its texts, times and strengths are set after playing, not guessed.
- [ ] What isn't ready isn't in the download.

### For players

- [ ] Somebody who has never seen the mod has installed it by hand from the download and played a mission, without help.
- [ ] Saving in the middle: either a mission goes on after loading, with its goals and talks, or the player is told before they save.
- [ ] The README says what works, not what is planned. Today it says "just starting" and that nothing works in the game, and that has to stay until the run has passed.
- [ ] `README-players.txt` no longer calls it a test version.
- [ ] The page on Nexus Mods and its pictures show the mod as it is.
- [ ] The mod manager's version that the Box's tips speak of is out **before** the Box.
- [ ] The Claude helper has been installed in the Claude app on Windows and used once, or the editor doesn't offer it yet.
- [ ] A real AI program has commanded a battle in the real game for ten minutes, or Gods Eye View doesn't offer it yet ([commander.md](commander.md)).
- [ ] Every sound, picture and font that isn't ours is named in the README with its licence.

### For makers

- [ ] The format holds. After the release, every scenario that worked has to go on working, so what may still change has to change before.
- [ ] A maker has built a small mission in the real game, saved it, tried it with "Play it" and given it to somebody else, who played it.

### The release itself

- [ ] `python3 dev/check.py` passes, and so do the checks on GitHub.
- [ ] `python3 pack.py` makes the downloads, and the file that is uploaded is the one that was tried.
- [ ] Our mod manager's safety check has looked at the download, and what it says is true.
- [ ] The version is 0.1.0 in `mod.json` and `README-players.txt`.
- [ ] **The user has said yes to this release.**

## To be decided by the user

- **Playing together in the first release?** It has never run with a second person or with real Steam. Suggestion: only after an evening with a second person has gone well. Otherwise the button stays away in 0.1.0.
- **Which missions come with it?** Suggestion: Hold Your Fire, once it has been played from start to end, and nothing that has no map.
- **Does the World Editor come out together with the mod?** Suggestion: later. Fewer things to go wrong at once.

## Can come later

- More campaigns, maps and languages.
- The World Editor as a program of its own. It is built and has its own `pack.py`. It is a download apart, so it can come out at another time.
- New kinds of steps from other mods.

## Done

- [x] One command for all checks, and GitHub runs them for every pull request, on Linux and Windows.
- [x] One command for the downloads. The same files always give the same zip.
- [x] Limits for the speed of the engine, the start, the page and the check. They notice when something gets slower.
- [x] The editor is loaded when it is first opened. Loading the mod at the start of the game takes about 0.65 instead of 1.1 seconds on a cloud server. Nobody has measured it in the game.
- [x] After an update of Defilade the page names what is off. Tried outside the game only.
- [x] A crash is noticed at the next start, and players can copy a report. Tried outside the game only.

Whoever finishes a point ticks it in the same pull request and says in a few words how it was seen.
