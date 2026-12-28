# Building a scenario, step by step

How somebody makes a scenario in the editor, from the main menu to a friend's PC: what they do, what they see, and where they can get stuck. Read it before changing the editor, and keep it true. Written in December 2026 by going through the editor outside the game, and nothing here has been tried in the real one.

**Still open** marks what makes a step hard and isn't solved yet.

The same steps work without the game, up to playing, in the [World Editor](world-editor.md).

## 1. Begin

Main menu, **Scenarios**, **Build your own**.

| They want | They do | They see |
| --- | --- | --- |
| Their first mission | Show me how | The guided first mission, see below |
| Something new | New scenario, a name, and how to begin: empty, with every step shown, or from one of eight half-finished missions | The map picker |
| To make another like it, or clear up | The two small buttons beside one of "Yours" | A copy with a name of its own, written when it is saved. Or it leaves the list: its folder moves to `removed`, beside `mine`, and nothing is deleted. One press brings it back as long as the editor is open |
| A whole campaign once more, their own or the demo | "Copy all" beside its name, in either list | A copy with all missions, the ways between them, people, words, sounds and dry runs, written at once under "Yours". If one of its files can't be read, nothing is copied and they are told |
| To go on | One of "Yours", the latest first, or "Open in the editor" beside it on the Scenarios page | The editor. If there is newer work that was never saved, they are asked which one they want |
| To learn from a Demo Mission | On the Scenarios page "Open a copy in the editor" beside it, or in the editor one of "Open a copy of a Demo Mission" | A copy, open at its mission with the groups on the map. While nothing is chosen, "What this demo shows" on the right has three or four things to look at and one or two to change first. A press chooses one, with a sentence about what to notice above its settings, and "Next" leads on. The cross takes the hints away for good, undo brings them back. The triggers lie in named folders. The demo stays as it is |

Under each demo stands what it is there to show. **Read the guide** opens the maker's guide.

A **half-finished mission** (`scenario_box/starters/`) can be played as soon as it has a map: choosing one puts its groups, areas and routes on fitting ground, all turned and moved together, towns to a town and convoys along a road ([`edit/fit.gd`](../scenario_box/edit/fit.gd)). One Ctrl+Z takes back the map and all of that. If a mission that already stands on a map gets another one, the editor asks whether things should find new places or stay.

The **guided first mission** shows one step at a time on a card, with a white ring around what to press: map, own soldiers, enemy, goal, a trigger that lets somebody speak, play it. It goes the short ways: the enemy is put into a village and holds it, the goal is the first line of the list, and what is said is written straight into the trigger. What is still missing counts as steps there, too, and not as problems. After playing it leads to the briefing, which a mission can do without but its players can't. It looks at the mission itself to see what is done, so the maker may do things in another order, undo them, or leave the guide with the X at any time.

**Still open:** the folder of a scenario of one's own can't be found from here.

In a new mission without the guide on, a list on the right says **what comes next**: choose a map, place soldiers for the player, place an enemy, give the player a goal, say what happens, play it. The next one has a button that does it: it goes to the right side of the editor and takes the right tool, for the right side. The goal it makes is to destroy the enemy group, so the mission can be played at once. A goal counts as given only if it can be reached: with everything filled in, and with a trigger that finishes it if triggers decide. If one is there that can't, the button mends that one instead of adding another. While something is chosen, the list is a single line above it. It goes after the first try, and **Hide this list** keeps it away in every mission. Then **Show what comes next** at the end of the mission's own settings brings it back. Finished missions never show it.

**Help while building:** the **?** at the top, or F1, opens the maker's guide ([`makers-guide.md`](../scenario_box/makers-guide.md)) at the chapter about what they are working on.

## 2. The map

1. Size, season, towns, cities and high ground, then **Roll a map** until one fits. A changed setting rolls by itself. Above the map stands what it is good for, such as holding a bridge or an ambush on a road, and a press shows where. The maps seen before stay below it, also after leaving the page. Or type the code of a map they know.
   - **A size of their own:** below the three sizes of Defilade stand 3 km and 4 km, and a field for any width from 800 to 4,000 m. The land is then ours, not the game's, as in the World Editor: new or empty. Above 2.2 km a line says how much more land it is and that it loads longer. Nothing keeps them from it.
   - **Change its size**, on the right while nothing is chosen, does the same with the map that is open. Everything stays where it is, and new land gets woods, towns and roads if they like. Undo brings the old size back. On a smaller map, roads, rivers, woods and fields that would go on far outside are cut off a little past the new edge, and a line says how many, and how much else lies outside now.
2. **Use this map** opens the editor on the side **Map**.
3. If they like: trenches, buildings, trees, walls, wrecks and craters, ready-made pieces such as a roadblock or a walled farm, whole streets or villages of houses with their roads, moving or taking away the houses the map has, bridges and causeways, yards around houses, or towns, roads, rivers, lakes, marshes, fords, woods, fields, high ground, hills and starting places of their own. The first change to a layer of the land makes that layer theirs.
4. **Look in 3D** builds the map in the game in about half a minute. Everything can be built there as well: works, groups, areas, routes, triggers and the land. A house or a trench goes along while it is pulled. Hills rise, and roads, woods and fields change on the ground, while they are drawn. Other drawn land is see-through at first, and "Build the map again" shows the new ground from the same spot. Esc leads back. **Tab** ("From above") shows the same battlefield as a map from straight above, with the whole flat map's hand on it, and Tab again leads back into 3D. On a wide screen **U** ("Side by side") shows flat map and 3D next to each other: work in either, and both show it at once.

Nobody has to change the map. While the mission can't be played yet, the counter at the top says "Map is fine" instead of "No problems", and the list of problems has a button to the mission, which says how many steps are missing. On the mission side the counter shows the same steps for as long as "What comes next" is there. They are no problems yet.

## 3. Who is there

The switch **Mission** (Ctrl+2) opens with **Groups**.

1. Choose the side, choose a unit above the map, click. The player leads what is placed for their side, and the game's AI leads the other side.
   A click beside the map places nothing and says so. A group that ends up out there, for example after another map was chosen, is among the problems.
2. On the right: more units, what they do (**Stay and defend**, **Go for the enemy**, **Wait for a trigger**, **Follow an order**), whether it comes later, its first order. Below that a sentence says what they will do with that: the game's AI goes for the nearest enemies, and with an order to go, attack or hold it only takes the place as its aim. If it is told to hold, the check says that they may leave again, with a button that lets triggers lead them.
   Told to **hold**, a group gets the area or town it stands in as its place. Other orders ask at once for what they need.
   Under **Comes later** stands "Comes when": a list of goals, areas and groups, and one click makes the trigger that sends them. Once there is one, its words stand there and lead to it. An order in a trigger to a group that comes later and that nothing sends gets the sending in front of it.
   An enemy group is called "Enemy rifle squad" until the maker names it, and a goal to destroy it says where it stands: "Destroy the enemy at Weir".
3. **Areas** and **Routes** are drawn the same way. Goals and orders need them.
4. **New person** in a group gives a soldier a name, a skill and more. Somebody who only speaks needs no group. Under **People**, **Put them on the map…** gives one of those a place with a click: alone, on their feet, and led by triggers.
5. With a group chosen, a right click on the map, an area or a route says where it goes first. If the game's AI led it, triggers lead it from then on, because the AI would do it in its own way. Players give their groups orders of their own, so for one of theirs the same click offers the goal to bring it there, or to let it go there by itself, such as trucks that players have to guard. In a town the whole town is meant.
6. **Shift** and a right click add the next place, as often as one likes (trucks and carriers take the road there), and the map numbers the way. In the file that is a trigger of its own, "Patrol: the way", which can be changed like any other. Shift and a right click on the first place closes the way, and they go round and round (also a check under "First order").

Under **The story**, **Player roles** adds a second player and says which groups each one leads, what they read in the lobby, and what they pick before the battle. **Play as this role** starts the battle in it, so one person can try every side. A choice asks three short questions. A group behind an answer is only there if that answer was picked. A new group can be placed right from there. **Posts** are commands that somebody else takes over when the holder is out. Whoever takes one can be a man of a squad who gets his name there.

**Several groups at once:** choose them on the map, and the panel changes side, leader, start, men and first order for all of them in one step.

**Anything:** Ctrl+K lists what the window can do, place, open and find, and also knows other words for it, such as "template" or "rotate".

**One name for several groups:** choose them on the map, then **Give them one name**. Triggers can then ask about "the trucks" as one. All such names are listed on the right under **Groups** while nothing is chosen.

An **area** lies still, goes with a group or a person, or is where a group last saw an enemy. A **group** can start in the vehicle of another one: choose it, right click on the vehicle, **Start in**. What few groups need, such as who else may command it, is behind **More about it** on the right.

**Unit types**, under The story, asks only from which unit. Then a table shows every setting beside the unit it was made from. What was changed is light blue, and an arrow takes it back. The type is in every list of units from then on.

**Still open:** a unit type can't be kept for other missions of one's own.

## 4. What it is about

1. On the map: choose an area, a group or a person and press **G**. The goal has everything it needs, also a text, and the map stays. A group of the players can be kept alive, or has to be brought to an area.
2. Or **Goals**, New goal: a list of everything that could be a goal here, such as "Take Mill" or "Destroy Lookout". A few letters are enough to find it.
3. **One after the other:** G on a goal, or "The next goal", makes one that opens once it is reached. The page of goals shows them further in, each with its triggers, and "When it is reached" adds one. Arrows change the order.
4. **Won too early:** enemies who are sent when the last goal is reached come for nothing, because the mission is won at that moment. A warning says so, with buttons for a goal that comes after it: hold the place, destroy those who come, or another one. With several goals open at once only the dry run can tell: "Play it through" says it then.
5. Without a goal that has to be reached, or a trigger that ends the mission, it can't be played. "What comes next" says so from the start, and the list of problems once that is hidden. An enemy who is put into a village or an area holds it from the start. When the defenders of a goal would run off, that is among the problems, with a button that lets them stay. The last step before playing is a line or two for the briefing.

## 5. What happens

The quick way: choose a group, a person or an area on the map, or a goal, a talk or a switch in its list. Press **T**, pick what happens to it, then what follows. The trigger opens with its next empty blank.

**Changing a finished mission:** deleting something that triggers name offers to take out the steps, goals and triggers that make no sense without it, too, in one step back. **Nodes** without a trigger open shows how all of them lead to each other, from left to right. A trigger shows below each talk what is said in it.

**A right click on empty ground** places things right there, also while an area, a person or anything else but a group is chosen: soldiers of either side from a list, an area, or a goal with its area. An area on a town has the town's name. On the side Map the same click offers everything that can be built; what takes several clicks begins there. It offers soldiers, too, and goes over to the side Mission for them.

**Talks and answers beside the trigger:** in a list of talks, goals, switches or endings, whatever is typed and isn't there yet can be made with Enter. For a talk it is what is said, by somebody the trigger is about. With the step chosen, its lines, a question and the answers are written on the right, and **Then…** beside an answer begins the trigger for it. **Add a step** offers first what has to do with this trigger's groups. A whole sentence written there is offered as what somebody says.

**Two people against each other:** choosing "A player" for the other side gives it a role and the groups that nobody else leads, and keeps the goals for the first side. "The same goal for East" in a goal makes the second one. A new goal asks whose it is first, and a side without one is named under Problems, with a button that adds it. "Play it through" in the dry run plays for one side and then offers the other. It leaves the other player's men where they are. A line or a title that doesn't say for whom it is gets three buttons: for both, only for West, only for East.

**A campaign:** "Campaign" under "Before and after" makes the next mission in the same folder, with the same sides, players and unit types, on this map or another. The question for its name also asks who is in it again: whoever the player leads is ticked. On the same map their group comes along and stands where it stood. One more tick there says that whoever dies doesn't come back. The page shows all missions, where each ending leads, what is remembered and who stays dead. A goal that isn't needed to win can be remembered with one click, there or in the goal's details, also from a later mission: a switch and the trigger that sets it are made. "What it changes here…" beside something remembered begins the trigger that asks for it in the open mission. The campaign is a file of its own, so changes there are written at once and have their own undo. Its first mission has to be saved, which the button does. People who stay dead belong to all missions: changing one anywhere changes them everywhere. To try a whole campaign, play its first mission: after an ending that leads on, the editor offers the next mission and plays it with what was remembered and who has died. The dry run offers the same. Under a later mission, “Try it as if” sets both by hand. It is kept only while the editor is open.

**Waves:** T on a group finds the ready-made triggers by name, too. "Waves" says what happens once all are beaten. Opened again with another group, it adds a wave after the last one. With no enemy there yet it places the squads itself (`_new_squads` in `ready.gd`): from the enemy's starting place, about 400 m away, out of sight if the map allows it, and only where a way leads. A goal to hold the place that ends before the last wave gets more time, unless the maker leaves it. Without a goal it makes one (hold the place), and a trigger that loses the mission once the attackers have the place to themselves for `FALLEN`. The places in its list begin with the one nearest to the players' soldiers (`nearest_to`).

**Bridges:** the map's bridges are in every list of places and goals, called after their town ("Weir bridge"). Their area is made when one is taken, like that of a town. Soldiers beside a bridge get "Hold" it at the top of the goals.

**Towns are places:** wherever a place is asked for, also for a goal, the map's named towns are in the list. Choosing one makes its area.

**When somebody comes near** a group or a person, for example to free prisoners: T, then "West comes near" or "a certain group comes near". The editor makes the area that goes along with them. For somebody of the player's own side it says "others of West come near", because they themselves don't count in an area that goes along with them. How near is a number beside the condition, 30 m to begin with, and a dashed ring on the map shows it. Beside the usual steps the list then has "give Prisoners to the players".

**What belongs together:** an open trigger names on the right what leads to it and what it leads to, also through a question in a talk. Each step says how long after the beginning it comes, as far as that can be known: talks and waiting count, orders and answers don't. A talk says how long it takes and which trigger plays it, and a switch who sets it and who asks about it.

**Many triggers:** without one open, all of them stand there as "When" and "Then". As nodes they show only their names while the view is far away. Their folders stand side by side there, and lines from one folder to another are faint until one of their ends is chosen. Words above them leave only those that fit. Ctrl and Shift choose several, and the panel then sets their folder, stage and whether they listen, for all at once. Behind the name of each stands the stage in which it listens. A stage that no trigger goes to is named under Problems, with "When something happens…" to make that trigger. A drag puts them in order or into another folder. **Or something else…** beside a chosen condition adds one that is enough instead of it, so "A, and B or C" needs no knowledge of lists inside lists. Whoever adds a truck to a group changes "at most 1 vehicle" and "at least 2" with it, if they meant one lost and all of them, and hears which triggers that was. **The same for others** writes the chosen triggers once more with another group, person or area in them: what truck 1 does, trucks 2 to 4 do as well, each with its own “Truck 1 full”. If the other group is on another side, both sides change places in the copy, and so do their roles and what is there for each ("Start of West", "Start of East").

**A rescue:** a right click on the map, "Soldiers of West here…" and in that list "One person with a name", puts one man there who is somebody. G or T on him offers first to free him: he stands still and nothing hurts him until the players are with him, then he is theirs to bring to a place. Goals come with it. The players' soldiers can be placed before or after that. An enemy placed beside him stays and guards him.

**A building:** a right click on one, on the mission side, offers a goal with it and what happens there, also while a group of the players is still chosen from placing it. Both make a small area just around it, or take the one that is there. **Pieces** are in Ctrl+K and in "Build something here", too.

**A convoy:** G on an enemy group that has a way offers "Players have to destroy it before it gets to" its last place: the goal, and the trigger that fails it. The first arrow of a briefing leads from the players' start to their first goal, here to the first place on the convoy's way.

**A raid:** G on an area offers "Players have to blow it up" and opens the ready-made "Blow something up": a button while somebody is there, a countdown, an explosion, and the buildings there come down. A second trigger reaches the goal once they are down, so it also counts when a tank does it. "Players have to destroy the buildings there" is the same without the button. Both ask whether a building stands in the area; where none does, the goal is reached with the explosion. G on an enemy group makes the extra goal of not being noticed by them, G on a group of the players that of losing nobody. Each comes with the trigger that fails it, and counts as done at the end otherwise (`unless_failed` in the format). The goal has the area as its place, for its sign on the field and in the briefing. A right click on a building offers all this for the building, also inside a larger area.

**A new name** for an area, group or person goes into every goal, trigger and button that the editor worded by itself (`WROTE` in `mission.gd`). What the maker has worded stays. A new sentence of that kind needs its key in that list.

**Getting everybody out** is "Get everybody to a place that I click on the map" in the list of goals: `reach` with `"share": "all"` and no group. It asks about all whom the players lead at that moment, so nobody has to be named.

**Ready-made** writes what many missions need from one sentence with blanks: waves of attackers, an ambush, an alarm, help that arrives, one of several groups by chance, a clock, a siren that warns of somebody, somebody to free, something to blow up, a way out, an end when they are gone, and opening words. An ambush needs no area: without one it is the land around those who lie in wait. Each of them gets a hide of his own there, so the place needs trees, walls or a trench. It is under Triggers, and T opens it with several groups chosen, which are filled in already. What comes out are plain triggers in a folder of their own, to read and to change.

The other way is **Triggers**, New trigger. Each can be written as sentences, as nodes or as script, and all three show the same trigger. A new one asks at once when it runs and then what it does, and is called after what it waits for until somebody names it. The lists find what people would say, in any order: small words and endings don't count, the words of other editors do ("spawn" finds "Send a group in"), and if nothing has all of the words, the closest is shown. Where a place is asked for, "Wherever Truck is" makes an area that goes along with that group.

Esc leads from an open trigger to the list of all, and from there back to the map.

**Talks** are lines between people. "New talk" begins with its first line, which also names it, and Enter goes on. Without anybody in the mission, headquarters speaks. **Play** shows a talk as players see it, with its question, and says which triggers follow each answer. **Switches and counters** let one trigger wait for another. Talks, switches and counters are renamed like everything else (F2), and what uses them follows.

A talk can end with a **question** to the players, with up to four answers. **Then…** beside an answer makes a trigger for what follows it. The word that remembers the answers comes along by itself, and the button leads to that trigger from then on. **Stages** divide a longer mission: they are on the right while no trigger is chosen, and each trigger can belong to one.

**Before and after** has the **Briefing**, with what is said and what is drawn on the map ("See it as players do" shows the real screen, for the role you choose if there are several), the **Endings**: words of one's own for won and lost, and others that a trigger leads to, and the **Difficulty**: what easy and hard change in percent, or that there is only normal. Each level can be played from there. **One more group on Hard…** asks which group it is like. The new one is sent and ordered together with that one, and conditions and goals that wait until that one is gone wait for both (as a list of the two), and so does whatever happens when the first notices somebody, is noticed or is shot at. A group can also be there on some levels only by its own details.

**Sounds and faces** has every line that can be spoken, the music, the recordings and the pictures of a mission. Files come in with **Add files**, or by dropping them onto the window: `.ogg`, `.mp3`, `.wav`, `.m4a`, `.flac` and `.aiff` for sounds, `.png` and `.jpg` for pictures. They are looked through beside the window, up to 500 at once, and a folder brings what lies in it. A `.wav`, `.m4a`, `.flac` or `.aiff` becomes a `.qoa`, which the game can play and which has about a fifth of the size of a `.wav`. The mission is saved first, because the files go into its folder. Each line says whether it has a clip, has none, or was changed after it was recorded. **For ElevenLabs and others** copies the lines of one person as one text. The file that comes back is cut at its pauses, and a page shows which part went to which line, to listen to before anything changes ([voices.md](voices.md)). **Copy as a table** is for people who record themselves: a file with the name from the table finds its line by itself. The loudspeaker beside a line, here, in **Talks**, in the **Briefing** or in the panel of an ending, chooses a recording by hand, and a person or a role gets a face in its panel. Music starts at a moment of the mission or from a trigger. A piece can have several tracks: drop more sounds onto the chosen piece, or press **Add a track**. **Listen** plays all of it as the battle does. Below it, **The player's radio** says whether the music may play on the radio of whoever has that mod, whether the radio is hidden, and which piece is a station of its own (`media_radio.gd`). A file that something uses can't be deleted, and a copy of a mission takes its files along. Faces that come with the Box are in the same list as "A face from the Scenario Box": the chosen file is copied into the pack.

A recording that finds its line is evened out by itself: the silence in front and behind isn't played, and all voices are about as loud as each other. The file stays whole. **Edit** beside a sound shows how loud it is from beginning to end. There the two lines are pulled to where it should begin and end, a click listens from there, a slider makes it louder or softer, and **As recorded** takes all of that back. **Even out … voices** does it for the recordings that were there before. Music and noises are never evened out by themselves. None of this is a step for undo, because all missions of a pack share its files.

The tab **Sounds around** has what the world sounds like: rain, a siren in a town, guns far away. Each entry has one file or several that take turns, and says when it plays, how often, with how much silence between, and where. Files that are numbered (`thunder_1.ogg`, `thunder_2.ogg`) become one sound when they are dropped there. **Play it when something happens** makes the trigger. On the map, a right click has **A sound from here…**, which makes the area along with it, and a dashed ring shows how far it is heard. The Box brings no sounds of its own yet. Files that are put into `scenario_box/sounds/` are offered in the same list as ready-made ones, are copied into the pack and come with fitting times and distances. A **Kind** (steps, shot, door and so on) brings a sound into one form with all others of it: its files are cut and evened out by themselves, take turns, and loudness and distance are filled in. **Even out again** does it anew. **Listen** plays it as it sounds from close by, with long silences cut to 2 seconds.

## 6. With Claude

**Claude** at the top, Turn on. Connecting once: the Claude helper, a download of its own, for the Claude app, or a folder for Claude Code ([assistant.md](assistant.md)). Then they say what they want, press P on the map for "there", and see each change in violet on the map and in a list, where it can be taken back alone or together with the rest of the wish. **Wait** holds Claude back for a moment.

**Still open:** it needs a program outside the game, and for the Claude app a second download.

## 7. Check

The list of problems at the lower right follows every change. A click leads to the place, or to the list where it can be mended. For the usual ones (nobody sends a group that comes later, a speaker who may be dead, a role without soldiers and so on) buttons below mend it, one step each (`mend.gd`). It uses the words of the window and says first what happens to the players (`advice.gd`). Where something names what was deleted, "Choose another…" puts another one in its place everywhere at once, and "Take out" removes the steps and triggers that make no sense without it. A saved dry run that names it has "Take it out of the test". It also notices a question whose answers change nothing, and a time after which players lose without being told. While a trigger is being written, its empty blanks aren't called problems: the top of the window says how many steps are left. Afterwards each unfinished step is one line, with a button to its first empty blank. In the dry run, groups that the game's AI leads go for the nearest enemies. A warning doesn't keep the mission from being played, a mistake does.

**Dry run** (F6) plays the triggers on the map without a battle. Nobody fights: the maker says who falls, who is noticed and what a player answers, with the buttons under the map or a click on a group. What a player could call for at that moment has a button on the right. **Try another answer** below a question that was answered, also by "Play it through", goes back to it. The groups walk where they are ordered. On the right stands what happened, and for each trigger that hasn't run, what it still waits for. A click on the line of time goes back or ahead. **Save as a test** keeps what they let happen and what came of it. A saved test runs again after every change and turns up among the problems when something comes out differently.

**Play it through** plays the players' part, too: from goal to goal the straight way, past everything that lies between. Then **What this run shows** says whether and how the mission ends, when nothing is said or shown for a long time, how many of the players meet how many enemies (the fight itself is what it can't know), what comes of it if the players do nothing at all, and which triggers never ran, with how far everybody passed from an area that one waited in. A click on a line leads there. A goal that is still open when players have won is named below the ending, in every dry run, with a button that has the trigger say first that it's done. The steps of "Play it through" stand in the same plan, so any of them can be taken out, or the whole kept as a test. It brings every mission that comes with the mod to a good end by itself, except *Nine Loads*, which needs four trucks that go to and fro. A group can also be **pulled** somewhere with the mouse, and walks there.

**With sound:** at the speed "1× with sound" the dry run is heard: recordings and noises of those who talk, the music, and the sounds around, as one side of players would hear them. A sound at a place is louder the closer the middle of the map is to it and the closer one looks. A pause, a question and the faster speeds are quiet, and afterwards everything goes on where it would be by then. `dry_sound.gd` does it, with the same `around.gd`, `music.gd` and `sound.gd` as in the battle.

**Play from here**, beside it, begins the real battle at that moment, without the briefing. Groups stand where the dry run had them, with as many as it had left. Whoever fell is gone, counted values and goals stay, and orders under way go on. Afterwards the editor shows that moment of the dry run again. "Start again" in the battle goes back to the same moment. So the end of a long mission can be tried without playing its beginning. Tried outside the game only (December 2026).

**Ways:** in a new dry run an order takes as long as its way, with the speeds of the ruler, and everybody goes around water and cliffs. If nothing leads across, the group stays, its trigger hears that it gave up, and "What this run shows" says so. Older saved tests keep their fixed time.

**Still open:** a dry run knows no fire, no woods and no houses, and its speeds are guessed. It shows whether the story holds together, not whether the fight is fair.

## 8. Play and save

1. **Play it** (F5) starts what is open, saved or not, after about half a minute of loading. If it can't be played yet, the editor says what is missing instead, and a button leads on: to the next step of a new mission, or to the first mistake. It works from the dry run and from the walk view, too.
2. In the battle, a bar at the top has **Start again** and **Back to the editor**. The closing screen offers the same two. Leaving through the game's own menu leads back, too.
3. The editor is as they left it, with the open trigger, the view and undo. **Your last try** on the right says how the battle ended, which goals were reached, and which triggers never ran, with what each one waited for. After a victory those that only say how it is lost aren't named, and after a defeat, or when the maker left, the others are no warning. If it was won in another time than players read in the list, a button puts that right. **What happened** above all triggers tells when each one ran, when goals opened and closed, and what couldn't be done, such as an order to a group that wasn't on the field. Each line leads to its trigger, and the list of triggers says it beside each one.
4. **Save** (Ctrl+S). If the mission can't be played yet, the message says what is missing.

A try doesn't count as progress on the Scenarios page.

**Still open:** every try loads the map again, also if only a trigger was changed. A try always begins at the start, so a late part of a long mission takes long to reach.

## 9. Publish

With nothing chosen on the mission side, **Publish** stands under the mission's name once it can be played. It asks for name, maker, what it is about, a picture and the version, and from the second time on for what is new and the number of its page. It makes a mod out of the mission, one .zip, and then goes through the upload to Nexus Mods step by step, with the text for the page ready to be copied. Players install it with a mod manager, add it in the game, or unpack it by hand ([sharing.md](sharing.md)). In a lobby nobody has to do that, because the host sends the scenario ([sending.md](sending.md)). The mod's name follows the title, unless the maker wrote another one.

The Box opens nothing itself, because mod checks rightly ask about calls that can start programs. So paths are copied, to paste into the file manager.

**Still open:** the maker uploads it and takes the pictures themselves, and nobody has published a mission this way yet (December 2026).
