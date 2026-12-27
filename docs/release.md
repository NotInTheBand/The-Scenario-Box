# What is missing for 0.1.0

One list for everybody who works on The Scenario Box. A point is ticked only when it was seen to work, not when it is built. 0.1.0 goes out when all of "Has to be done" is ticked and the user has said yes.

State: December 27, 2026. **Not ready.**

**What 0.1.0 is** (the user's decision, December 27): a tool with which players make missions. The missions that come with it are **Demo Missions**, there to learn from and to show what the Box can do. So how hard they are, and how well balanced, holds nothing up. What makers need does.

**Proposed to the user, not answered yet:** 0.1.0 is for one player, and playing together follows after an evening with a second person has gone well. If they agree, "Play together" is left out of 0.1.0. If they don't, that evening moves up into "Has to be done".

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
- [ ] An attack always comes to an end, so that a mission waiting for it goes on.
- [ ] A gun that was placed is manned.
- [ ] Land the maker drew, with a road, a bridge, a trench and houses, is used by men and vehicles as it looks. Seen in parts only (December 25 and 26).

### The Demo Missions, in the game

- [ ] Each one starts, shows what it is there for, and comes to an end without a fault. Three were played to an end on December 27, as they were that day: *The Quiet Road*, *The Sallow Bridge* and *One More Trip*.
- [x] The way from a won mission to the next one of the campaign (December 27).
- [ ] Save in the middle and go on, with goals and talks as they were.

### What belongs to the player

- [x] The player's own saves and their saved war are as before (December 24), and a normal battle afterwards is, too (December 27).
- [ ] Both once more with the file that goes out.

### The release

- [ ] The version of our mod manager that the Box and its guide speak of is out **before** the Box. 0.6.1 is out and installs makers' files. That it shows them as add-ons, and says when the Box is missing or too old, comes with the version after it.
- [ ] The Box knows the number of its own page on Nexus Mods, because the texts for makers' pages lead there. So the page is begun, unseen, before the file is made.
- [ ] The format holds: every mission that works in 0.1.0 has to go on working after it.
- [ ] `README.md`, `README-players.txt` and the page on Nexus Mods say what works and what was never tried, with pictures from the game.
- [ ] The mark of this version of Defilade is in `TRIED` in `care/health.gd` ([after an update](after-an-update.md)).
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

- Playing together, if the user agrees.
- The World Editor as a program of its own.
- More maps, languages, and kinds of steps from other mods.

Whoever finishes a point ticks it in the same pull request and says in a few words how it was seen.
