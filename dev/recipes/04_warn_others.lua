-- Warning the others takes a moment, so a quick player can prevent it.
event("the_lookout_calls", {
  when = notices("lookout", "west"),
  run = function(e)
    wait(4)
    if alive("lookout") then
      warn({ "guards", "reserve" }, e.seen)
      talk("contact")
      alarm = true
    end
  end,
})
