extends Node
## Stands in for the game layer: answers the editor's messages as docs/map.md says, with a made-up land.

signal told(message: Dictionary)

var land := preload("res://made_up_land.gd").new()
var heard := []
var slow := 0.05
var fails := false

var _latest := 0


func hear(message: Dictionary) -> void:
	heard.append(message.m)
	# What can't go through JSON couldn't go to another player's PC either.
	var plain = JSON.parse_string(JSON.stringify(message))
	await get_tree().create_timer(slow).timeout
	match message.m:
		"settings":
			told.emit({"m": "settings", "rows": [
				{"name": "size", "text": "Size", "usual": "2", "choices": [{"value": "1", "text": "Small"}, {"value": "2", "text": "Medium"}, {"value": "3", "text": "Large"}, {"value": 3000, "text": "3 km"}], "least": 800, "most": 4000},
				{"name": "season", "text": "Season", "usual": "W", "choices": [{"value": "W", "text": "Winter"}, {"value": "A", "text": "Autumn"}, {"value": "D", "text": "Desert"}]},
				{"name": "towns", "text": "Towns", "usual": "some", "choices": [{"value": "few", "text": "Few"}, {"value": "some", "text": "Some"}, {"value": "many", "text": "Many"}]},
				{"name": "cities", "text": "Cities", "usual": 0, "choices": range(3 if str(plain.get("settings", {}).get("size")) == "1" else 12).map(func(i: int) -> Dictionary: return {"value": i, "text": str(i)})},
				{"name": "hills", "text": "High ground", "usual": "some", "choices": [{"value": "none", "text": "None"}, {"value": "some", "text": "Some"}, {"value": "much", "text": "Much"}]},
			]})
		"roll":
			_latest += 1
			var own: bool = plain.has("settings") and plain.settings.get("size") is float      # a size that no code has
			var code: String = plain.get("code", "%s%s-MADE-UP-%d" % [plain.settings.season, "3" if own else plain.settings.size, _latest])
			told.emit({"m": "problem", "ask": plain.ask, "text": "The game has changed, so new maps can't be made until The Scenario Box is updated."} if fails
				else {"m": "rolled", "ask": plain.ask, "code": code, "survey": land.survey({"code": code, "across": plain.settings.size} if own else {"code": code})})
		"survey":
			told.emit({"m": "surveyed", "ask": plain.ask, "survey": land.survey(plain.map)})
		"walk":
			for i in 4:
				told.emit({"m": "loading", "part": "map", "share": i / 4.0})
				await get_tree().create_timer(slow).timeout
			told.emit({"m": "walking", "half": 726.0})
		"back":
			told.emit({"m": "left", "at": [50, 50], "facing": 90})
