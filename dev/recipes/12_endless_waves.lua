-- Endless waves: one group that comes again and again, each time from another side, and more often when many play.
wave = number(0, { least = 0, most = 99 })

event("first_raid", {
  when = after(300),
  run = function(e)
    send("wave_1")
  end,
})

event("next_raid", {
  when = gone("wave_1"),
  again = { rest = 10 },
  run = function(e)
    wave = wave + 1
    if players("west") >= 2 then
      wait(20)
    else
      wait(60)
    end
    local where = pick_place({ "forest_road", "command_post" })
    send("wave_1", { anew = true, at = where })
  end,
})
