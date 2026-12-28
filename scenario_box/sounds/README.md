# Ready-made sounds

What makers without sounds of their own can take under **Sounds and faces → Sounds around → New sound**, and in a trigger. There are none yet. The editor offers each of these as soon as a file with its name lies here, with nothing to change in the code:

| Name | What it is |
| --- | --- |
| `rain` | Rain, over and over |
| `wind` | Wind, over and over |
| `thunder` | Single thunderclaps, 8 to 30 seconds apart |
| `guns` | Guns far away, 5 to 25 seconds apart |
| `birds` | Birds by day, over and over |
| `crickets` | Crickets at night, over and over |
| `water` | A stream, over and over, heard for 60 m |
| `fire` | A fire, over and over, heard for 60 m |
| `siren` | One turn of a siren, played three times, heard for 600 m |
| `bell` | One stroke of a church bell, played six times, heard for 400 m |
| `static` | A radio without a voice, short |

- `.ogg`, `.mp3`, `.wav` and `.qoa` work. One file is called `rain.ogg`. Several that take turns have numbers: `thunder_1.ogg`, `thunder_2.ogg` and so on.
- What plays over and over should end as it begins, or the seam is heard.
- How loud each is beside the others is in `READY` in `screens/editor/media_around.gd`. Look at it again for each new file.
- They are copied into makers' missions, and those are shared. So put only files here whose licence allows that, and name them in the `README.md` of the repository.

The ones in `dev/sounds/made` came from a script and are only for tests. They don't go to players.
