-- Stop under fire, then go on. `trucks` is one of the scenario's `lists`, each truck in a group of its own.
stopped = false

event("trucks_are_shot_at", {
  when = shot_at("trucks") and not stopped,
  again = { rest = 5 },
  run = function(e)
    stopped = true
    for _, truck in ipairs(groups_in("trucks")) do
      order(truck, "stop")
    end
    talk("contact")
  end,
})

event("quiet_again", {
  when = stopped and not shot_at("trucks"),
  stays_true = 20,
  again = { rest = 5 },
  run = function(e)
    stopped = false
    for _, truck in ipairs(groups_in("trucks")) do
      resume(truck)
    end
  end,
})
