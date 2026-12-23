-- A noise makes them look, a clear sight raises the alarm. `e.seen_at` is where they noticed something.
event("something_out_there", {
  when = notices("guards", "west", { how = "heard" }) and not alarm,
  again = { most = 3, rest = 60 },
  run = function(e)
    order("guards", "search", e.seen_at, { and_wait = true, give_up = 90 })
    if not alarm and not notices("guards", "west") then
      resume("guards")
    end
  end,
})

event("they_are_sure", {
  when = notices("guards", "west") >= 3,
  stays_true = 2,
  run = function(e)
    alarm = true
  end,
})
