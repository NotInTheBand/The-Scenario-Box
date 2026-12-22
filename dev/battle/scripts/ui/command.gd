class_name CommandLayer extends CanvasLayer
var selected_men := []
var selected_vehicles := []
func selected_squad() -> Squad: return null
func select_units(men: Array, hulls: Array, _additive := false) -> void:
	selected_men = men
	selected_vehicles = hulls
