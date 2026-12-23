-- Take somebody alive: his guard is nearly gone and our men stand around him. `riker_spot` is a place with `"around": "riker"`, and stays where he fell, so ask whether he is dead. In `people` he has `"protected": "full"`, or somebody shoots him first; the wounded can't give up. If he may die in your story, leave that out and give him a `class` with more `health`.
event("riker_is_cornered", {
  when = men("guards") <= 2 and enters("riker_spot", "west", { at_least = 4 }) and not dead("riker") and not wounded("riker"),
  stays_true = 5,
  run = function(e)
    surrender("riker")
    finish("take_riker_alive")
  end,
})
