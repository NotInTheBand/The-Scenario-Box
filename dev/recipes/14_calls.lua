-- The player calls for help: smoke as long as the first line lives, at most three times, and a few men more once.
event("smoke_on_the_road", {
  when = called("@t") and alive("first_line"),
  again = { rest = 120, most = 3 },
  run = function(e)
    smoke("forest_road", 40)
  end,
})

event("fresh_men", {
  when = called("@t") and after(300),
  run = function(e)
    send("wave_1")
  end,
})
