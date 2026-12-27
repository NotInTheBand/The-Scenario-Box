# Scenarios that come with the mod

**None of these has been won in the game yet.** *The Quiet Road* was started there several times in December 2026. The hidden men were found and the trucks were gone at once, so it was rebuilt, and the new version hasn't been tried there. Nor has anything that was added to these battles since: the choices, calls, countdowns and second halves. Strengths and times are guesses until then. `cold_engine`, *The Quiet Road* and *Bread Run* are on maps of the game that were picked for them, and their places were set by pictures of those maps. *The Chapel* has land drawn for it, because none of those had a chapel. `last_truck` draws its own towns, roads, rivers and woods, so its places already fit the land. `side_by_side` and `face_to_face` have maps drawn for them.

| Pack | What it is | Worth copying for |
| --- | --- | --- |
| `last_truck` | *Hold Your Fire*, a campaign for one player. Seven missions of about 12 to 18 minutes, six on each way through | See below |
| `small_battles` | *The Quiet Road*, an ambush of about 6 minutes, and the way home from it | Men who lie in wait, then change hands during the battle, sooner if the player says "Now!". A column that stops and drives on. An optional goal that costs time |
| | *The Chapel*, a last stand of about 8 minutes | Waves from a side that changes from start to start, a minute to prepare with a question, artillery that the player calls for, help that arrives |
| | *Bread Run*, a convoy of about 8 minutes | Vehicles on a route that wait and go on when the player says so, men who ride and climb out, a countdown, houses added to a map of the game |
| `cold_engine` | *Cold Engine*, a rescue of about 8 minutes. An AI assistant wrote it from the guide and nothing else, as a test of the guide | People who are handed over to the player when they are found, a choice, a pursuit that depends on it and comes from one of two sides |

## Hold Your Fire

One platoon, one doctor, and a voice on the radio that says it is on your side. Everything in the table can also be played alone, as if the missions before had gone as they usually do.

| Mission | What it is | Worth copying for | What it leaves behind |
| --- | --- | --- | --- |
| `sallow_bridge` | *The Sallow Bridge*: hold the last bridge, and blow it or fetch six engineers first | Goals that teach by doing, a count and clocks on the screen, a choice that changes the whole second half, reminders for whoever hesitates | The bridge, the engineers |
| `last_truck` | *The Last Truck*: a farm full of wounded and three trucks | A surprise that was hinted at, a choice with a clock, mortars to call for that two targets share, someone who takes over the lines of the dead | The doctor, the trucks |
| `radio_silence` | *Radio Silence*: sneak up to a radio station | Soldiers who notice and need a moment to call, an alarm, a noise that draws a patrol away, somebody who gets away or is taken alive | The voice, Column Four |
| `house_call` | *House Call*: fetch the doctor. Only if they stayed at the farm | A truck that follows when the way is open, a few calls for smoke, an enemy who keeps their word | A truce, Captain Maren awake or not |
| `three_minutes_late` | *Three Minutes Late*: a convoy with two roads. Only if the doctor came along | As many trucks as came home before, two ways through the same mission, a train on a clock | The trucks, Captain Maren awake or not |
| `their_frequency` | *Their Frequency*: three targets in any order, and home before it gets light | An own step used twice, guards who can be sent away at a risk, a commander with a post, targets that make the last mission easier | Guns, fuel, Colonel Strake |
| `hold_your_fire` | *Hold Your Fire*: the last line | A battle put together from everything before, a question whose answer the player may already know, a charge that works once, a last attack from either side, a roll call | |

What the last mission makes of it:

| From before | What it changes in *Hold Your Fire* |
| --- | --- |
| The bridge still stands | A tank comes along with the last attack |
| The engineers came home | Sima's squad, and a charge under the road that works once |
| Two or three trucks came through | One or two more squads behind the line |
| The doctor was left behind and fetched | Their line in the roll call |
| Tarn was caught | Only one voice calls, and it is the right one |
| Column Four was warned | It joins the last fight |
| Captain Maren is awake | She asks the question that tells the two voices apart |
| The truce at the school was kept | One enemy company stays where it is, and its captain ends the battle |
| The guns are gone | No shells on the trenches |
| The fuel burned | No carrier |
| Strake is gone | A minute more before the last attack |
| Who has fallen | Somebody else says their lines, and the roll call names them |

Sgt. Reyk, Cpl. Lind and Cpl. Sima stay dead if they die, and somebody else says their lines. What is remembered is in `campaigns/hold_your_fire.json`. `dev/tests/campaign.gd` plays the campaign from beginning to end without battles, on three ways.

## For several players

**Playing online with real people hasn't been tried yet.** Up to three people play on each side. Everybody picks a role in the lobby, and most roles have a choice of their own, such as a tank or two carriers. A role that nobody picks goes to another player of the same side, so each of these also starts with fewer people.

| Pack | What it is | Worth copying for |
| --- | --- | --- |
| `side_by_side` | *Until Morning*, together, about 20 minutes. A village, a winter night, attacks from three sides, and one lorry that could take the villagers away | Waves that somebody can stop early, a vote that costs something, several endings |
| | *On Three*, together, about 15 minutes. Three teams, three targets, and an alarm that starts with the first bang | Jobs that have to be done at the same moment, an optional goal |
| | *Nine Loads*, together, about 14 minutes. Three villages, three trucks, and a bridge that won't stay | Driving back and forth, a score that decides the ending |
| `face_to_face` | *Three Bells*, against each other, about 15 minutes. Three villages give points to whoever holds them | A score for each side, new men for everybody, a draw |
| | *The Fox*, one against up to three, about 14 minutes. The fox picks one of three ways out, and the hunters hear rumours | Sides that know different things, hints that may be wrong |
| | *Three Lines*, attack against defence, up to 18 minutes. The clock starts anew with each line that falls | Times counted from another trigger, a step of your own used three times |

## The files

Each pack is a mod folder of its own that depends on `scenario_box`. The files in `dry/` play each story without a battle and say how it must end.

To write your own, start with the [guide](../assistant-guide.md). It is made for AI assistants and works for people too.
