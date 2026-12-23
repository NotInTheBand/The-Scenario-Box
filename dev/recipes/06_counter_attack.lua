-- A counter-attack by whoever is nearest and still able. `riker_spot` is a place around him, `{ "around": "riker", "radius": 30 }`, and stays where he fell. His own guards aren't in the list, because they are there already.
event("they_strike_back", {
  when = dead("riker"),
  run = function(e)
    local helper = nearest({ "patrol", "reserve" }, "riker_spot", { at_least = 6, calm = true })
    if helper then
      order(helper, "attack", "riker_spot")
    else
      talk("nobody_left")
    end
  end,
})
