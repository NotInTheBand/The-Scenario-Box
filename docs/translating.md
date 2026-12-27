# Translating

A translation is one text file. It needs no code, and what isn't translated yet is shown in the original, so it can be used from the first line on. None of this was tried in the real game yet (December 2026), above all not whether the game's font has every letter.

## A scenario, by its maker

1. Make the file. It needs only the free Godot 4.7 program:

   ```
   godot --headless --no-header --script scenario_box/box.gd -- translate my_pack de
   ```

   This writes `my_pack/text/de.json` with every text of the pack under its name and nothing in it. The original stands under the same names in `text/en.json`.
2. Write the translation between the empty quotation marks.
3. Name the language in `pack.json`: `"languages": ["en", "de"]`. **The first one is the original.** It has to be complete, the others don't.
4. Run the command again whenever the mission has changed. It keeps what is there, adds what is new as empty, and says what is still empty and what isn't used any more.

Texts that stand in the scenario itself, without `@`, are in the file, too, as `"text:Take the bridge"`. If one of them is changed, its translation has to be done anew.

A line stays on the screen as long as its longest translation needs, so that all players of a match read the same at the same time.

## A scenario of somebody else

Put the file into the player's folder, and the pack stays untouched:

```
<user data>/scenario_box/translations/<folder name of the pack>/de.json
```

The user data folder is `%APPDATA%\Godot\app_userdata\Defilade` on Windows. The command can write there directly: `translate <pack folder> de <file>`.

## The Scenario Box itself

The same command works for the folder of the mod: `translate scenario_box de <file>`.

- To try it, save it as `<user data>/scenario_box/translations/box/de.json`. The language then turns up under Options.
- `language.name` is the name of the language in itself, such as `Deutsch`.
- Whatever stands in `{ }` has to stay as it is, such as `{count}`. It can move to another place in the sentence. A text in which one is missing is shown in English, and the command names it.
- Everything that begins with `map.` belongs to the editor. The rest is what players see, so begin there.
- Leave room: buttons and lists have space for words about 40% longer than the English ones.
- What the checker says about mistakes in a scenario, the sentences and units in the editor, and the words of the script exist only in English.

There is German in `scenario_box/text/de.json`. Nobody whose first language is German has read it yet, so it calls itself "Deutsch (ungeprüft)" under Options, and says so in the line below. Whoever reads it through and corrects it can take both away. About two fifths of the editor's texts have no German yet (27 December 2026), and the same line says that the editor is only partly translated.

**After changing an English text, look at its line in the other languages.** Correct it, or take it out so that the English shows. A translation that says something else than the original is worse than none.

To see the German without the game: `godot --path dev/screens -- --language=de`.

A finished translation goes into `scenario_box/text/` of the repository in a pull request.

## Which language is shown

The one under Options, or else the game's own. `pt_br` goes before `pt`. A scenario that doesn't have it is shown in the language of its maker, also if the Box speaks another one.
