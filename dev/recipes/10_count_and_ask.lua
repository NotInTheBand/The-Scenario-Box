-- Count over the whole mission, then ask the player. Each answer of the talk sets a switch.
event("a_place_falls", {
  when = holds("bridge", "west") or holds("mill", "west") or holds("village", "west"),
  again = { most = 3, rest = 20 },
  run = function(e)
    lost_places = lost_places + 1
  end,
})

event("time_to_decide", {
  when = lost_places >= 2,
  run = function(e)
    talk("press_on_or_not")
  end,
})

event("we_go_home", {
  when = go_home,
  run = function(e)
    end_battle("won")
  end,
})
