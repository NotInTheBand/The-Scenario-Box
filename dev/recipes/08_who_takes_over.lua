-- The deputy takes over after a while. If nobody is left, everybody leaves.
event("voss_takes_over", {
  when = held("east_command", "voss"),
  run = function(e)
    talk("voss_leads")
    owner("reserve", "ai", "bridge")
  end,
})

event("nobody_leads_them", {
  when = vacant("east_command"),
  stays_true = 60,
  run = function(e)
    for _, group in ipairs(groups_of("east")) do
      order(group, "withdraw", "forest_road")
    end
  end,
})
