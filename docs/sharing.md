# From a finished mission to other players

Missions are shared like mods: a maker publishes one as an addon for The Scenario Box, usually on Nexus Mods, and players install it with a mod manager. The same .zip also goes in through the game or by hand. This page says how a maker makes it, and how players add, update and remove it. For people who change these parts. `share/` does the work, `screens/add.gd` and `screens/editor/share.gd` are the windows. Sending a scenario inside a lobby is something else: [sending.md](sending.md).

**Tried outside the game only (December 2026).**

## Three ways in

| | What the player does | Where it lies |
| --- | --- | --- |
| **With a mod manager**, the usual way | In ours, Defilade Mod Management: drop the .zip onto the window, turn it on, press Play. The list calls it a "Scenario Box addon" (from 0.6.2 on; 0.6.1 installs it as well, only without that) | the game's folder `mods` |
| **In the game** | Add a scenario, see below | `user://scenario_box/added` |
| **By hand** | Unpack it into `mods`, next to `scenario_box` | the same |

All three lead to the same entry on the Scenarios page, and the same progress, because that goes by the pack's id. The pack needs no script: DefiladeSE takes a folder with a `mod.json`, and the Box finds packs in the mods folders by itself. `depends` in `mod.json` names the Box, so whoever lacks it is told.

## What a player does in the game

1. **Add a scenario** at the top of the Scenarios page, then choose the downloaded .zip, or drop one or more onto the game's window. A folder can be dropped as well. Nothing has to be unpacked and the game doesn't have to start again.
2. The Box looks through all of it before it asks anything: name, maker, version, what is in it, and what has changed since the version that is here. A big one takes seconds. The game goes on meanwhile, and **Stop** gives it up.
3. **Add** or **Update**. The page opens with that scenario chosen.

Copying the unpacked folder into `mods` works as before. If a scenario lies there still packed, or one folder too deep, the page says so and offers to add it from there. It says nothing if the same version is on the page already, because many leave the .zip beside its unpacked folder, and nothing about the Box's own download.

| What it finds | What it says and offers |
| --- | --- |
| A newer version | What is new in it. Update, and afterwards **Back to** the old one |
| An older version | Keep the newer one, or take the older one |
| Exactly the same | You have it already |
| Same number, other files | Replace, with a way back |
| Same id, another maker | They are probably two different ones: replace, or **Keep both**. The second gets `_2` behind its id |
| Made with a newer Box | Only if something in it can't be played here. Then one line says so, instead of a list of mistakes |
| Needs mods that aren't there | Which ones, with their pages if the maker wrote them down. It can be added all the same |
| The Box's own download, dropped here to update it | How to update it. None of the missions inside are offered |
| A normal mod, program code, a wrong archive, a damaged file | What it is, and what to do with it |

**Remove** is on the page beside the scenario, after one question. It can be put back for 30 days. Progress stays, also through updates, because it is kept by the pack's id.

Only what was added in the game can be removed there. Folders in `mods` belong to the player and to mod managers, and the Box changes nothing in them.

## Where it lies

In `user://scenario_box`:

| Folder | |
| --- | --- |
| `added/<id>/` | in use |
| `replaced/<id>/` | the one version before, or what was removed. `since.json` says since when. After 30 days it goes |
| `adding/` | while one is being looked at. Emptied each time |
| `shared/` | the files a maker made, and `<id>-picture.png`, the picture chosen for the page. `shared.json` remembers the last version of each pack and `maker.json` the maker's name |

If the same id is in `mods` too, the one added here counts, unless the one in `mods` has a higher version. That goes by the folder's name. If that can't be an id, such as `camp-0.3`, it goes by id and maker in its `mod.json`.

## What a maker does

**Publish** in the editor: under the mission's name on the right, as soon as the mission can be played, or with Ctrl+K. It asks for the name, the maker, what it is about, a picture for the page, and the version. The first is 0.1. From the second time on the next version is suggested, and the window also asks what is new and for the number of the page on Nexus Mods. If something changed since the last time and the number didn't, it asks for a higher one. Whether the mission can be played yet is said at the top, and never stops anybody.

Of a single mission, what it is about is the text on the Scenarios page. Of a pack with several it is the `description` in `mod.json`, because each mission has a text of its own. While nothing stands there, the window proposes the campaign's own text, or else the one of the mission it begins with (`about_all` in `packer.gd`).

Out come, side by side in `shared/`:

- `<id>-<version>.zip`: the mod. One folder with the pack, and `HOW TO INSTALL.txt`. Dry runs stay out. The `.json` files are byte for byte those of the maker, because a lobby compares them. After writing, the Box reads the file back and compares.
- `<id>-<version>-page.txt`: a text with one part for each field of a page on Nexus Mods, made from the scenario's own words. It names the mod manager first, then the game, then the way by hand. The maker looks it over.
- `<id>-<version>.png`: the picture, if one was chosen, at most 1920 pixels wide or high. It is only for the page and not in the .zip.

The window then goes through the upload step by step: a new page the first time, and the page that is there once its number is known. Below that are words for a friend. **The Box uploads nothing**, and opens neither the folder nor a page. It copies the path, those words, or the text for the page.

`BOX_PAGE` in `share/packer.gd` is the number of The Scenario Box's own page on Nexus Mods. While it is 0, texts name the Box without a link.

Without the game: `box.gd -- pack <pack folder> <folder for the .zip>`.

## In the files

`mod.json` has `id`, `name`, `author`, `version` and `depends`. The Scenarios page has a folder for each `author`, so whoever writes the same name in all their packs has them together. In `pack.json`, all of it optional:

```json
"needs_box": "0.1.0",
"pages": { "last_truck": 512, "winter_uniforms": 57 },
"changes": { "0.2": "The bridge holds longer.", "0.3": "@changes.three" }
```

- `needs_box` is the version of the Box it was made with. The editor writes it. An older Box still plays the scenario if it understands everything in it.
- `pages` has numbers of pages on Nexus Mods, by the id of the mod. The pack's own id stands for its own page.
- `changes` says what is new in each version.

`description` in `mod.json` is what mod managers show. The window writes it from what the maker said the mission is about.

Mistakes in these three are only warnings, and never a reason not to play.

A version is numbers with dots: 0.9 comes before 0.10, 1.0 is the same as 1.0.0, and 1.0-beta comes before 1.0. If one of two can't be read, nobody can tell which is newer, and the player is asked.

## What a stranger's file can do

- Only `.json`, `.ogg`, `.mp3`, `.wav`, `.qoa` and `.png` get in, besides `.txt`, `.md` and a licence. The same reader and checker look at it as at every other pack. Nothing goes through Godot's `load`.
- Names and sizes are read before anything is unpacked. At most 2,000 files and 300 MB in a pack, and 20 packs and 300 MB in one go. A file that unpacks to more than it said is damaged, and so is a .zip whose files share their bytes.
- No links, no paths out of the folder, and no names that Windows treats in a special way.
- Everything is unpacked into `adding/`, looked at there on a processor core of its own (`format/check_job.gd`), and then moved in one step. If that fails, the old version comes back.
- A new kind of file or a new limit needs a try in `dev/tests/share.gd`.

`share/unzip.gd` reads .zip files itself, because Godot's own reader gives no sizes before it unpacks. Mod checks ask about a mod that unpacks data and also builds scripts from text, since that can hide a script. The Box does both, so **our mod manager asks a player about it once**. That is right, and the Box shouldn't be written so that the question goes away. The answer: what gets unpacked is only ever read as data.

## Trying it

`dev/tests/share.gd` for files, versions and folders, `dev/screens` for the window on the page, and `dev/editor -- --only=first_steps` for **Publish**.
