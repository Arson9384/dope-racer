extends Node

signal unlocks_changed

const LEVEL_COUNT := 3
const FONT := preload("res://menu/Fonts/Kenney Future Narrow.ttf")

var unlocked_level := 1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func unlock(level_number: int) -> void:
	if level_number > unlocked_level:
		unlocked_level = level_number
		unlocks_changed.emit()

func unlock_all() -> void:
	unlocked_level = LEVEL_COUNT
	unlocks_changed.emit()

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	if not event.pressed or event.echo or not event.ctrl_pressed:
		return
	if event.physical_keycode == KEY_1 or event.physical_keycode == KEY_KP_1:
		unlock_all()
		_show_toast("CHEAT: ALL LEVELS UNLOCKED")
		get_viewport().set_input_as_handled()

func _show_toast(text: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 101
	add_child(layer)

	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 32)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	layer.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE)
	label.position.y = 24.0

	var tween := create_tween()
	tween.tween_interval(1.5)
	tween.tween_property(label, "modulate:a", 0.0, 0.5)
	tween.tween_callback(layer.queue_free)
