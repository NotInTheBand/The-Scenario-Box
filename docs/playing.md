# What a player goes through

Every way through the player's half of the Box, step by step, for people who change it. The editor isn't here. The messages behind the steps are in [messages.md](messages.md), playing together in [together.md](together.md).

**Not tried in the real game yet (December 2026).** The screens and the whole way were tried with made-up scenarios, lobbies and battles.

## What holds everywhere

- **Never a dead end.** Each screen has a button that leads on or back, for guests too, and Esc goes one step back.
- **Never silence.** Whatever takes longer than a moment says what it waits for.
- **Name the reason where the player looks.** What went wrong stands beside the scenario that it's about, in words that say what to do next.
- **Keep the player's place.** Whoever comes back finds the same scenario chosen.
- **One look.** Every page has the same head, rows, filters and foot, all from `look.gd`. Light blue is for what can be pressed or is chosen, gold for goals and victory, orange for what is wrong. At most one filled button at a time: the one that people most likely want.
- **Nothing to show is a state, too.** An empty list says so with the open box in its place, and what to do about it.
- **Ask only before something is lost** or others are affected, and only once.

## 1. Choose

1. The main menu has the button **Scenarios**. If it can't be placed after an update of the game, F7 opens the page.
2. The page shows the list on the left and the chosen scenario on the right: map, length, players, what it's about, own progress, needed mods. Whoever hasn't played it yet reads the first goals in the place of their progress, or the roles if there are several. If the scenario has achievements, a button says how many the player has, such as "Achievements 2 / 6", and opens a list of them all; secret ones keep their name until they are earned. A campaign is a line of numbered missions: what is won has a tick, and the next one is filled. Where people play against each other, "With others" is the main button. With large text in a small window the sketch gives way to the words, and so do the tips. Tips come only once something was played.
   - What the player built or added comes first. Below it stand the **Demo Missions** that come with the mod, under a heading that says what they are for: to learn from. The real missions are meant to come from players.
   - A demo has the button **Open a copy in the editor**, and a scenario of the player's own **Open in the editor**. Leaving the editor leads back to this page.
   - Of the demos, the campaign stands first, and those for several players last. A mission of a campaign has its number. As long as nothing was played, the first one says that it's a good place to begin, and is chosen.
   - Whoever plays such a scenario alone has all roles of a side. What those can bring stands above the main button, and a press on an answer goes on to the next.
   - With several roles, **With others** leads to the lobbies.
   - Arrows choose, Enter or a double click plays, Esc leads back.
   - **Folders:** the list has one for what the player made, one for each maker (`author` in the pack's `mod.json`, large or small letters are the same), one for packs that don't name anybody, one for what came from other players in a lobby, and "The Scenario Box" with our Demo Missions at the end. Each says how many scenarios are in it and how many were won. At first only the one with the chosen scenario is open, and none if that is the one played last. A single folder is open. Enter or a click opens and closes one, → and ← do the same, and ← on a scenario leads to its folder. The page keeps what is open until the game closes. While somebody searches or filters, all that have something are open.
   - What was played last stands at the top as well, also if it was left before its end. If it isn't won yet, the page opens there. Whoever comes back from the end of a campaign's mission finds the next one chosen (`come_back_to` in `screens.gd`), and so does whoever goes on to it and leaves its briefing.
   - How many missions of a campaign are won counts the steps of the way: where it forks, one of the two is enough.
   - The search looks for every word in name, description, mod and maker. Ctrl+F leads there, Enter or Down to the list, Esc clears it.
   - With large text, Page Up and Page Down move what is said about a scenario, if it needs more room than there is.
   - Nothing found, or no scenario at all: the open box says so, with a button that leads on.
   - If another copy of the Box in another version lies in a mods folder, a line above the list says which one runs, which doesn't, and what to delete (`_other_copy` in `main.gd`). DefiladeSE takes the first it finds, so an update beside the old folder would never run.
   - If files of the Box are missing, there is no button and no page. A line at the bottom of the main menu says so and how to mend it (`_say_broken` in `main.gd`).
   - If the Box can't start battles after an update of the game, a line above the list says so, and Play is off everywhere.
   - Once our sound goes through the mod Defilade - Radio: if that is missing, off, too old or didn't start, a line above the list says that nothing is heard, and **What to do** opens the steps, with the mod manager and by hand. Playing goes on without it. The lobby's window says the same at its foot, a mission says it when Radio goes or comes back, and the editor when somebody wants to listen to something.
   - If our mod Dismount is missing, off or didn't start, the same kind of line says so, once nothing has to be said about Radio. Playing goes on without it. The briefing says it, too, but only of a mission that has Dismount switched on.
   - The filters are All, New, For several and Mine. One that would show nothing isn't offered.
3. Under a name in the list stands how long it takes and for how many it is, and once there is more to say, its state: finished in, or why it can't be played ("Can't be played yet", "Needs another mod", "Didn't start").
4. Every pack is checked before anything of it is shown or played. That happens beside the game, small packs first, and usually it is over before the page opens. A big one stands in the list with the name of its mod and "Being checked", the others can be played meanwhile, and its scenarios take its place when it is done. **Stop checking** leaves it out until the player presses **Check it** or its files change. Whoever leaves the page stops the check, and it begins anew next time.
5. **Add a scenario** takes a downloaded .zip as it is, also dropped onto the window, and updates, removes and puts back ([sharing.md](sharing.md)). Whoever copies one into `mods` by hand while the game runs only has to come back to the game's window: the page looks again by itself.
6. If a battle was saved in the middle, its place in the list says so. **Continue from 4:32** is then the main button, also for Enter, with **From the start** beside it. With several saves it is the newest, and **See all saves** leads to the others. The save can be deleted there. Once the scenario was won after the last save, **Play again** is the main button, and Continue stays beside the save. If the scenario was changed since, the page says that the save doesn't fit any more, and Play begins anew.
7. **Your saves** at the top shows the saves of all scenarios, the newest first, under Today, Yesterday and Earlier: which mission, how far, how hard, when. A save can be gone on with or deleted there, after a question. One whose scenario was changed or taken away stays in the list and says why it can't go on. Whoever comes from a scenario sees only its saves, and **All scenarios** shows the rest. Esc leads back to the page. One that a lobby can go on from has **With others** beside **Continue alone**.
8. If the player is in a lobby of ours, Scenarios leads back into it, not to the page.

## 2. Start

1. Beside Play stand **Easy, Normal and Hard**, with one line about what that means: the maker's own words about this mission (`says` in [`difficulty`](format.md#difficulty)), or else the Box's. What was picked last holds for every scenario until it is changed, also for the next mission and in a lobby. If a scenario names the level it begins with (`begins`), that one is chosen until the player picks another one for it, and the pick counts only there. A scenario with only one level doesn't show them. The hardest level that was won stands under the player's progress.
   In a scenario for several, whoever plays alone leads the men of every role that would fall to them, so they pick inside of those roles, too: **Alone, you pick** above Play (`_brings_of` in `library.gd`). If the scenario has a role with Gods Eye View, a button there says as whom they play (`alone_as`). The briefing names everybody they lead (`led_with`).
2. **Play** starts what was checked. If its files have changed since, it is checked again first and then starts by itself. Mistakes in its files are listed on the page and Play is off, because trying again wouldn't help.
3. The game loads the map with its own picture. After that a line at the top says what is still being done: building, placing troops, or waiting for the others, which takes two minutes at most.
4. If the scenario has a briefing, it comes now: what is known, the goals, what the player leads, and a map with the places it speaks of. The battle stands still behind it. **Begin** or Enter starts it, Esc leads back to the page. "Play again" skips it, because it has just been read.
   - If it has recordings, they start with it, one after the other, and the line being read is marked. A button stops them and reads them again. **Begin** never waits for them.
5. The line goes with the first message of the story, or once the battle has run for a second.
6. If it doesn't start, the page comes back with this scenario chosen and the reason under "It didn't start". Play stays on.

Without a briefing of its own a scenario starts straight away. With others nobody waits for it before the battle: everybody who has the scenario can read it in the lobby, with **Briefing** at the top, for the role they are looking at.

## 3. In battle

1. Title, then goals at the right, talks at the bottom, notices at the top, names above people. A new goal, and one that is done or failed, is also told at the top for a few seconds, after the title. Goals that somebody alone has just read in the briefing are not told once more. In the list the open ones come first, those that win before the extras, a new one says so, and what was done a while ago is only counted. An open goal with a place has a sign there, and so have words that the maker wrote on the map.
2. When the story points to a place, a blue sign stands there for 20 seconds. If the place isn't in the window, the sign waits at its edge with an arrow. **F5** turns the view there, and pressed again to the place before.
   What the player can call for (F6) stands below the goals from the moment it could be used for the first time. Before that, "Not now" would only puzzle them.
3. A choice shows its answers, how long there is, and what counts if nobody answers.
4. While the game's own pause menu is open, a bar lies above it with the scenario's name and the time. **Goals and talks** shows all goals and everything that was said, with answers, below the words of the briefing. **Start over** and **Back to Scenarios** ask once more, then do it. Starting over is quick, but craters stay, and so does what was destroyed. The bar says so and offers a fresh map beside it, which is loaded anew. If a building that the mission brings down or asks about is in ruins, or a bridge at one of its places, the mission couldn't be played as it was made. Then it is always a fresh map, and the bar and the loading screen say why that takes longer. In a try from the editor the last one leads back there.
5. Alone, the bar also has **Save**. If there is one already, it asks whether the new one goes beside it or in its place. A scenario has room for five. Once they are full, one can only be replaced. Whoever leaves without having saved in this pause is asked whether they want that. A battle that was saved on the game's own page brings its story back, too, when it is loaded there.
6. After **Continue** the battle stands still under the pause menu, with goals and talks as they were, at the difficulty it was begun with. **Start over** begins the whole mission anew, always on a fresh map. The save stays until it is replaced or deleted, also after a victory.
7. With others the bar has only **Goals and talks**, because one player alone can't start over or end the battle for everyone. A player who joined later reads there what was said since.
8. The game's own menu still leads to the main menu.
9. A line with a recording is heard, and its text can be read as well. The recording waits when the battle stands still. Music gets softer while somebody speaks, and stays so between two lines. If it has several tracks, all players hear the same ones, and whoever joins late or loads a save comes in at about the same place. Without the file, for a player who took the scenario without its voices, the text is there as always. Voices, music and subtitles have a row each in the options.

   If the scenario wants it, people talk in short noises instead, as in an old game, and the letters appear in time with them. **F6** skips such a line, too. Noises have a row of their own in the options, and stay with the text whatever is chosen there. With less motion the whole text stands there at once. They are worked out in `noises.gd`. Nobody has heard them in a real battle yet (December 2026).

   Sounds of the surroundings go on beside all of that. They come from a place on the map or from everywhere, stand still with the battle, get a little softer while somebody speaks, and have a row of their own in the options, too. Whoever joins later or loads a save hears those that still go on. Nobody has heard them in a real battle yet (December 2026).

   A short soft tone goes with what is told about a goal at the top, upwards for good news and downwards for a goal that failed, and with a question that waits for this player. The tones are worked out in `chime.gd`, so they are nobody's recording. They have a channel and a row in the options of their own, too. Nobody has heard them in a real battle yet (December 2026).

## 4. The end

For the first two seconds only the ending's name stands over the battlefield, and nothing can be pressed, so that a click meant for the battle never chooses something (`last_look` in `ending.gd`; not in a try from the editor). Then:

1. Won or lost above the ending's own name, its text, goals, time and losses. Goals that decide the battle stand above the extras. What the story asked and what was answered stands below the goals. The ending can be read aloud and have music, both until this screen is left.
2. The main button stands at the right, where Play and Begin are, too. Alone: Scenarios, Play again, Main menu, and after a defeat first **From your save**, if there is one. **On a fresh map (slower)** stands beside Play again, unless the map has to be a new one anyway. After a defeat on Normal or Hard, **Try it on Easy** (or Normal) starts it anew one step easier. That level then stays chosen, as if picked on the page. With others it says who played which role, and against each other which side won. Whoever had a role on no side reads that the battle is over and who won. There is one button for everybody then, **Back to the lobby**, and guests read that the host can start the next battle from there.
3. If the saved war isn't what it was before, a warning says so and offers to put the copy back.

4. Beside the goals stand the time, the scores as they stood in the end ("West · You 180 of 180") and the losses. Below them the endings found so far, the new one first, and the best time. Before any was found, nothing of that is shown. How many are left to find stands above them. Achievements that were earned in this battle stand there, too, and new ones say so. After a defeat a line above the buttons says what is different on the easier level.
5. **Next mission** (or **Play it next** outside of a campaign) leads on. Above it stands what that mission is about, and whether the answers led there. In a campaign it goes where the maker says for this ending, also after a defeat, and takes along what the campaign remembers. Otherwise it is the next scenario of the same mod that isn't won, after a victory. Ours count as one mod. After the last mission of a campaign the screen says that it is over, how many of its endings were found and which missions were never seen, and then leads to something else.

6. If the host changed the battle in Gods Eye View, the closing screen lists what they did, for everybody. The host can keep it there as a scenario of their own, with **Keep as a scenario**.
   Whoever plays for no side, or only watches, reads "The battle is over", who has won, and who changed the battle from above. Their progress stays as it was.
7. How far a campaign has come and what it remembers is kept (`format/campaign.gd`). The page puts the mission where it goes on at the top, under "Your campaign", and Play goes on with what happened so far. Playing an older mission again changes nothing. Only **Next mission** after an older mission takes the campaign back there, and the closing screen says so before.

Still rough: who died and is in the campaign's `carry` doesn't come back in the next mission, but nothing on the page says so.

## 5. Find a lobby and join

1. **Play together** on the page, marked as experimental, opens the list. Above the list stands that nobody has tried this with a second person yet, and what to do when a match breaks. Enter or a double click joins. While Steam is still being asked, the list says so, also when it already shows some.
2. Lobbies with Gods Eye View say so, and a filter leaves them out.
3. A lobby with a password leads to the game's own page. The window says before how to come back: Scenarios in the main menu.
4. Whoever doesn't have the scenario is asked: get it and play, get it without voices, or not now. If they need other mods for it, too, the first answer is only to get it, and the window says to turn those on and come back.
5. In the lobby everybody gets a free role by themselves and can wish for another one. **Ready** tells the host. If the host would like to use Gods Eye View, that stands above everything else, and there are two ways to be ready: with it or without it. Whoever has a role can read the scenario's briefing from the lobby (**Briefing**, at the top). In the battle, the key for it takes a yes back.

## 6. Host

1. The list shows first the lobbies that wait and have room, then matches that already run, then full ones. Without a lobby, three steps say how it works, and up to three scenarios made for several lead straight to opening one.
2. **Open a lobby** lists what was made for several first, and has the scenario chosen that was chosen on the page, if it was made for several. A scenario with only one role says so. How many can't be played is said below the list.
3. The lobby shows roles taken, and for whom it waits. The host can start at any time, but as long as somebody isn't ready the button says **Start without waiting** and isn't the main one. If they switched on Gods Eye View, they read who hasn't agreed, and that the battle begins without it then.
4. The host picks the difficulty in the right column, and the others read it there. From the start of the match on it stays.
5. **Leave** closes the lobby for all. So it asks first if somebody else is there.

## 7. Leave a battle and come back

1. A guest who leaves is back in the lobby and finds **Join the battle** there, with the same role. Meanwhile the others on that side read who leads those men now, and read it again when the guest is back.
2. On the way into the host's battle there is always a button back to the lobby. Whoever is thrown out, or never gets in, is back there and reads why.
3. If the host leaves, the lobby closes for everybody, because only the host's computer has the story.
4. A scenario that came from another player is on the page afterwards, with **Keep** and **Delete**. If it isn't kept, it goes by itself after some days.

## 8. Options

**Options** on the page and in the bar above the pause menu opens one sheet. Every change holds at once and stays for the next time (`settings.gd`, in `user://scenario_box/settings.json`).

- **Text size** up to 150%, **strong contrast**, and **less motion**: nothing fades, and lines are there at once.
- **Enemies by shape, too**: on maps and in Gods Eye View the signs of enemies get a point at each side, and their dots are diamonds. For players who can't tell blue from red.
- **Time to read**: lines, title cards and questions stay up to three times as long. In a lobby the host's setting counts for everybody, because the host's computer runs the story.
- The game's own text and the editor stay as they are.

**Without a mouse:** the page, briefing, closing screen and options work with the arrows, Enter and Escape. In battle **F6** skips a line. If a question is open, F6 goes to its answers, the arrows choose, Enter answers, and Escape gives the keys back to the battle. If nobody speaks and nothing is asked, F6 goes to what the player can call for in the same way. While the pause menu is open, F6 leads to the bar above it. Whether the game leaves F6 free for everybody hasn't been tried.

**Language** stands on top as soon as there is more than one. It counts for the windows of the Box, and for every scenario that has it too. A running battle changes with the next line. How a translation is made is in [translating.md](translating.md).

## Trying it

`dev/screens` with `--text=150 --contrast --calm` shows every screen as somebody with these settings sees it.

`dev/screens` goes through these screens without the game (`main.tscn` alone, `together.tscn` with others) and saves pictures. After a change to a step here, change its try there as well.
