extends Control

const MAIN_MENU = "res://menu/Scenes/Main_menu.tscn"

@onready var menu_buttons: VBoxContainer = $VBoxContainer
@onready var settings_panel: Panel = $Panel

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	hide()
	settings_panel.hide()

	$VBoxContainer/Resume.pressed.connect(resume)
	$VBoxContainer/Restart.pressed.connect(_on_restart_pressed)
	$VBoxContainer/Settings.pressed.connect(_on_settings_pressed)
	$VBoxContainer/QuitToMenu.pressed.connect(_on_quit_to_menu_pressed)
	$Panel/Back.pressed.connect(_on_back_pressed)

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return

	if not visible:
		pause()
	elif settings_panel.visible:
		_on_back_pressed()
	else:
		resume()
	get_viewport().set_input_as_handled()

func pause() -> void:
	menu_buttons.show()
	settings_panel.hide()
	show()
	get_tree().paused = true

func resume() -> void:
	hide()
	get_tree().paused = false

func _on_restart_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func _on_settings_pressed() -> void:
	menu_buttons.hide()
	settings_panel.show()

func _on_back_pressed() -> void:
	settings_panel.hide()
	menu_buttons.show()

func _on_quit_to_menu_pressed() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU)
