extends OptionButton

func _ready() -> void:
	var current: float = get_tree().root.scaling_3d_scale
	selected = maxi([1.0, 0.75, 0.5, 0.25].find(current), 0)

func _on_item_selected(index: int) -> void:
	var options = [1, 0.75, 0.50, 0.25]
	var value = options[index]
	get_tree().root.scaling_3d_scale = value
