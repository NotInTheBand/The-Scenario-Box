-- A counter-attack by whoever is nearest and still able.
event("bridge_is_lost", {
  when = holds("bridge", "west"),
  stays_true = 15,
  run = function(e)
    local helper = nearest({ "guards", "reserve" }, "bridge", { at_least = 6, calm = true })
    if helper then
      order(helper, "attack", "bridge")
    else
      talk("nobody_left")
    end
  end,
})
