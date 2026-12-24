# Scenarios that come with the mod

**None of these has been played in the game yet.** Strengths and times are guesses until then. In `small_battles` and `cold_engine` the maps aren't chosen, so the map code is `NOT-CHOSEN-YET`, and the places are distances from the middle of a map that a person still has to pick. `last_truck` draws its own towns, roads, rivers and woods, so its places already fit the land.

| Pack | What it is | Worth copying for |
| --- | --- | --- |
| `last_truck` | *Hold Your Fire*, a campaign for one player. Seven missions of about 12 to 18 minutes, six on each way through | See below |
| `small_battles` | *The Quiet Road*, an ambush | A group that changes hands during the battle |
| | *The Chapel*, a last stand | Waves, an optional goal, help that arrives |
| | *Bread Run*, a convoy | Vehicles on a route, men who ride and climb out, two ways to win |
| `cold_engine` | *Cold Engine*, a rescue of about 8 minutes. An AI assistant wrote it from the guide and nothing else, as a test of the guide | People who are handed over to the player when they are found, a choice, a pursuit that depends on it |

## Hold Your Fire

One platoon, one doctor, and a voice on the radio that says it is on your side. Everything in the table can also be played alone, as if the missions before had gone as they usually do.

| Mission | What it is | Worth copying for | What it leaves behind |
| --- | --- | --- | --- |
| `sallow_bridge` | *The Sallow Bridge*: hold the last bridge, and blow it or fetch six engineers first | A choice that changes the whole second half, a side goal that can fail without ending the mission | The bridge, the engineers |
| `last_truck` | *The Last Truck*: a farm full of wounded and three trucks | A surprise that was hinted at, a choice, someone who takes over the lines of the dead | The doctor, the trucks |
| `radio_silence` | *Radio Silence*: sneak up to a radio station | Soldiers who notice and need a moment to call, an alarm, somebody who gets away or is taken alive | The voice, Column Four |
| `house_call` | *House Call*: fetch the doctor. Only if they stayed at the farm | A truck that follows when the way is open, an enemy who keeps their word | A truce, Captain Maren awake or not |
| `three_minutes_late` | *Three Minutes Late*: a convoy with two roads. Only if the doctor came along | As many trucks as came home before, two ways through the same mission | The trucks, Captain Maren awake or not |
| `their_frequency` | *Their Frequency*: three targets in any order, and home before it gets light | An own step used twice, a commander with a post, targets that make the last mission easier | Guns, fuel, Colonel Strake |
| `hold_your_fire` | *Hold Your Fire*: the last line | A battle put together from everything before, a question whose answer the player may already know, a roll call | |

Sgt. Reyk, Cpl. Lind and Cpl. Sima stay dead if they die, and somebody else says their lines. What is remembered is in `campaigns/hold_your_fire.json`. `dev/tests/campaign.gd` plays the campaign from beginning to end without battles, on three ways.

## The files

Each pack is a mod folder of its own that depends on `scenario_box`. The files in `dry/` play each story without a battle and say how it must end.

To write your own, start with the [guide](../assistant-guide.md). It is made for AI assistants and works for people too.
