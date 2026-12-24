extends RefCounted
## In the place of game/war.gd, which keeps the player's saved war safe. There is no war here.

var copies := ""


func remember() -> bool:
	return true


func can_put_back() -> bool:
	return false
