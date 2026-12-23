-- Waves with a pause that grows. Names are written out in a list, never put together.
wave = number(0, { least = 0, most = 3 })

event("waves", {
  when = after(180),
  run = function(e)
    for _, group in ipairs({ "wave_1", "wave_2", "wave_3" }) do
      wave = wave + 1
      send(group)
      wait_until(half(group), { give_up = 240 })
      wait(30 + 10 * wave)
    end
  end,
})
