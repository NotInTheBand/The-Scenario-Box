-- An own step with blanks, used for two groups.
---@param who group
---@param to place
function pull_back(who, to)
  smoke(to)
  order(who, "withdraw", to)
  wait_until(arrived(who) or gone(who), { give_up = 120 })
  order(who, "hold", to, { spread = 25 })
end

event("first_line_breaks", {
  when = half("first_line"),
  run = function(e)
    pull_back("first_line", "second_trench")
  end,
})

event("second_line_breaks", {
  when = half("second_line"),
  run = function(e)
    pull_back("second_line", "command_post")
  end,
})
