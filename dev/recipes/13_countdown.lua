-- Hold until the helicopters come: a countdown on the screen. Losing the first line costs a minute more.
time_left = number(0, { least = 0, most = 900 })

event("call_them", {
  when = after(60),
  run = function(e)
    countdown("time_left", 300)
    show("time_left", "@t", { like = "time" })
  end,
})

event("delay", {
  when = gone("first_line"),
  run = function(e)
    time_left = time_left + 60
  end,
})

event("they_are_here", {
  when = ran_out("time_left"),
  run = function(e)
    hide("time_left")
    card("@t")
  end,
})
