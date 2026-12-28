# Voices: from the lines of a mission to clips and back

How a maker gets the lines spoken, by a voice program such as ElevenLabs or by people with a microphone, and how the clips find their lines. For people who change these parts. What makers read is "Sounds and faces" in [makers-guide.md](../scenario_box/makers-guide.md), and the fields are in [format.md](format.md#sound-and-pictures).

**Tried outside the game only (December 2026), with made-up sounds and a computer voice. Nobody has listened to the result yet, and no clip from ElevenLabs was at hand: how its files are called was read on its pages and in names that people posted.**

## What a maker does

1. **Sounds and faces** lists every line: talks, briefing, endings. Each says who speaks it and whether its clip is there, missing, or no longer says what the line says. A line that is heard as noises or is only read needs none (`talking` in [format.md](format.md)).
2. **For ElevenLabs and others**: the first person who still waits for clips is chosen, then **Copy the text**. All their lines without a fitting clip go into the clipboard as one text, with a long pause between two lines. A long text comes in parts.
3. In the program, on the maker's own account: paste, choose the voice, make it, download one file.
4. Drop the file, or a folder or .zip with several, onto the editor. It is cut at the pauses, and a page shows each line with its part. The maker listens, moves a cut to the pause beside it if needed, and presses the button. Only then something is written, and one undo takes all of it back. Then the next person is chosen.

So each person takes three things in the editor: copy, drop, press. All of it works without a mouse and in letters of 150% (`voices_by_keys` in `dev/editor`: 40 lines of three people, then ten changed lines).

ElevenLabs' Studio can (December 2026) give each paragraph its own voice and saves a chapter as one file, so there **Everybody** can go out at once. Its breaks last 3 seconds at most.

A line that has a clip can wait for **another take** (the arrow in its row, `again` in `voices.gd`). It goes out with the next text like a missing one and keeps its clip meanwhile. That is only remembered until the editor closes. If as many clips come back as the last text had lines, they are for these (`_same_number` in `edit/which_clip.gd`).

Single clips work the same way, many at once. For people who record themselves, **Copy as a table** has each line with who says it and the name its file needs.

The same list as a command: `box.gd -- lines <pack folder> [scenario] [--json]`.

## How a clip finds its line

| What is known | What happens |
| --- | --- |
| The file is called like the line (`road_2_two_trucks_and_a.mp3`) | It goes there at once. The words count before the number, so other lines may come in between meanwhile. A second file of one name, `… (1)`, finds it, too |
| One of ElevenLabs' names, with the hour and the voice | Put in the order of the hours, by how long each line takes to say. The voice is noted with the person, so next time it is clear whose clips they are |
| Many files with names that say nothing | The same, by name, with 2 before 10 |
| One file much longer than any line | Cut at its pauses |
| One file with a name of its own | An ordinary sound, for music or for later |

Order and length together say more than one of them. A line without a clip and a clip without a line both cost something, and the cheapest way through all of them wins (`pair` in `edit/lines.gd`, `pieces` in `format/cut.gd`). The speed of the voice is worked out from the clips at hand. In made-up recordings with one line missing, 416 of 420 clips found their line. A person with many lines gets several texts, each up to 60 lines, and a recording usually holds one of them. So `_which_text` in `edit/which_clip.gd` tries each text that went out, or could have gone out, and takes the one whose lines fit the pauses best. The maker can say that it holds all lines. What doesn't fit well gets a yellow edge and a word that says why.

## Cutting

`format/cut.gd` takes whole frames of an .mp3 and whole samples of a .wav, so the pieces are as good as the whole. A piece of a .wav then becomes a .qoa, a fifth of its size, like every other .wav that comes in. An .ogg can't be cut this way and stays whole, and the page says so. What comes as .m4a or .flac is a .wav by then (`edit/take_in.gd`). Files are looked through beside the window, so it goes on meanwhile. A pause is what is much quieter than the rest for a while, compared with this recording's own noise. Each piece keeps a little air at both ends. Once the clips are on their lines, `even_out` in `media_files.gd` makes them about as loud as each other.

In German, French, Russian, Chinese and Japanese, too: 260 of 260 lines in 20 recordings (computer voices, December 2026). The same with a noise mixed in, up to 18 dB below the voice, as in a room with a fan. With a computer voice (365 lines of our own missions in 23 recordings, five voices at different speeds, pauses of 0.7 to 1.8 seconds, half of them .mp3), every piece was the right one and began and ended within 0.06 seconds. The same with breaths and pauses of up to 0.75 seconds inside of lines, and at least 0.9 between them: 355 of 355. Seven whole missions with everybody in one file, each person with another voice and speed: 420 of 420. Real voices weren't tried. With made-up loudness, every line was found while the pauses between lines were 0.9 seconds or longer. At 0.45 seconds it was 472 of 480. That is why the text asks for long pauses.

A whole campaign (*Hold Your Fire*, seven missions, one recording for each person or text) went through the editor's window like this: 546 of 546 lines got their own piece. Missions of a pack often have lines of the same names, so a text that went out counts only for the mission whose lines say the same (`went_out` in `edit/which_clip.gd`).

A model that doesn't know `[long pause]` reads it out loud. `said_between` in `format/cut.gd` notices the same words between all lines, from five lines on, and cuts them away, and the page says which model to choose the next time. With a computer voice: 80 of 80 lines in four recordings. With made-up loudness it was noticed in 59 of 60, and never suspected where nothing was read out.

A recording may last 10 minutes and have 100 MB. It never lies in the pack, only its pieces do.

## What is remembered

In the scenario, under `desk`, which no battle reads:

```json
"desk": { "voices": { "said": { "media/road_1_the_road_is_watched.mp3": "The road is watched." }, "who": { "media/road_1_the_road_is_watched.mp3": "hale" }, "names": { "hale": "George" } } }
```

`said` is what the line said when it got its clip. If the line changes, the page says so, unless only signs or large letters changed. `who` is the person who said it: if somebody else says the line now, the clip has the wrong voice, and the page says that, too. **It still fits** takes over the new text and person. A clip that came in before December 2026 has no entry, and counts as fitting.

## Nothing goes out by itself

The Box connects to nobody here: the clipboard goes out and files come in, both by the maker's hand. It asks for no key and knows no account. Keep it so, unless the user decides otherwise.

What ElevenLabs understands is in `FOR` in `edit/lines.gd`. In December 2026 Eleven v3 and v4 read directions in brackets, such as `[long pause]`, and older models `<break time="2.0s" />`. On the website one text could have 5,000 letters with most models. The free plan had no commercial licence and wanted "elevenlabs.io" in the title of what is published. These things change, so look again before changing what the page says.

## After a change

`dev/tests/lines.gd` for matching and cutting, and the parts `voices` and `voices_by_keys` of `dev/editor` for the way through the window.
