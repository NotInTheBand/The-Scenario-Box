-- Something happens when a commander dies.
event("riker_is_dead", {
  when = dead("riker"),
  run = function(e)
    talk("riker_down")
    wait(10, 20)
    order("reserve", "attack", "bridge")
  end,
})
