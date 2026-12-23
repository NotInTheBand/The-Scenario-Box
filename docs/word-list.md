# How the word list is written

`scenario_box/format/words.json` is the one list of words. The checker, the script, the sentences in the editor, [words.md](words.md) and the assistant guide are all made from it or read it. `dev/tests/words.gd` refuses a word that isn't fully explained.

After a change, run `dev/script_examples.gd` in Godot, then `dev/words_page.py` and `dev/assistant_guide.py`.

## An entry under `conditions` or `steps`

| Field | Meaning |
| --- | --- |
| `takes` | The kind of the thing itself: in `{"enters": "bridge"}`, that `"bridge"` is a place. Each kind is explained under `kinds` |
| `with`, `may` | Other fields and their kinds. Those in `with` are needed. The order counts: in the script, the thing itself, everything in `with` and the first one in `may` can be written without their names. So add new ones at the end |
| `one_of` | At least one of these fields has to be there |
| `waits` | The next step waits until this one is finished |
| `gives` | The kind of its result. Such a step may have `as`, a name for the result |
| `says` | What it does, in one to three sentences, and what happens when it can't |
| `fields` | One sentence for the thing itself and for each field |
| `usual`, `least`, `most` | By field: what counts when it is left out, and the limits of a number |
| `wakes` | Conditions only: when a change is noticed |
| `example` | As JSON. The script form is made from it |
| `mistakes` | Up to three, `wrong` and `right`. Things people and assistants really write |
| `sentence`, `sentence_not` | See below |
| `under`, `menu` | The heading in the editor's list, and the name in it |
| `soon` | It isn't built yet. The checker refuses it, and the guide leaves it out. Take this away when it works |

Orders and goals have `says`, `sentence` and `menu`, too. The step `order` is told with the sentence of its order.

## Sentences

`"{side} holds {holds}"`: a field in `{ }` is filled in.

- `{what|an enemy}`: the text after the line stands there when the field is left out. It may be empty.
- `[, at least {at_least} of them]`: what is in `[ ]` is left out when none of its fields is there.
- **Several patterns:** `sentence` and `sentence_not` can be a list. The first pattern counts whose fields are all there, apart from those in `[ ]` and those with a text after the line. So the one that needs the least stands last.
- `lists` on a word names its fields that also take one of the scenario's `lists`. The pages then say "or list".
- `shown` says how the choices of a field read: `{"how": {"seen": "sees", "heard": "hears or sees"}}`. `true` and `false` are written as text.
- Two spaces next to each other become one.
