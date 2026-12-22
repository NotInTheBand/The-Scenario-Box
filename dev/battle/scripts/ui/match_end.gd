class_name MatchEnd extends CanvasLayer
static var enabled := true
var game
func _process(_d: float) -> void: visible = enabled and game.match_over
