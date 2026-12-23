-- Units go somewhere when another unit notices an enemy.
event("lookout_sees_them", {
  when = notices("lookout", "west"),
  run = function(e)
    order("patrol", "move", "mill")
  end,
})
