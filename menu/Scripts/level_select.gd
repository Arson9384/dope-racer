extends Control

const MAIN_MENU = "res://menu/Scenes/Main_menu.tscn"
const MUSIC_VOLUME_DB = -21.0

const LEVEL_PATHS = [
	"res://scenes/levels/level_1.tscn",
	"res://scenes/levels/level_2.tscn",
	"res://scenes/levels/level_3.tscn",
]

@onready var grid: GridContainer = $CenterContainer/GridContainer
@onready var back_button: Button = $BackButton
@onready var title: Label = $Label

func _ready() -> void:
	MusicPlayer.volume_db = MUSIC_VOLUME_DB
	if not MusicPlayer.playing:
		MusicPlayer.play()

	back_button.pressed.connect(_on_back_pressed)

	var buttons := grid.get_children()
	for i in buttons.size():
		var button := buttons[i] as Button
		button.set_meta("base_text", button.text.strip_edges())
		button.pressed.connect(_load_level.bind(LEVEL_PATHS[i]))

	_refresh_buttons()
	Progress.unlocks_changed.connect(_refresh_buttons)

	var tween := create_tween().set_loops()
	tween.tween_property(title, "position:y", 8.0, 1.2).as_relative().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(title, "position:y", -8.0, 1.2).as_relative().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _refresh_buttons() -> void:
	var buttons := grid.get_children()
	for i in buttons.size():
		var button := buttons[i] as Button
		var locked := i + 1 > Progress.unlocked_level
		var base_text: String = button.get_meta("base_text")
		button.disabled = locked
		button.text = (base_text + "\n(Locked)") if locked else base_text

func _load_level(path: String) -> void:
	grid.process_mode = Node.PROCESS_MODE_DISABLED
	back_button.disabled = true

	var fade := create_tween()
	fade.tween_property(MusicPlayer, "volume_db", -80.0, 0.7)
	LoadingScreen.go(path)
	await fade.finished

	MusicPlayer.stop()
	MusicPlayer.volume_db = MUSIC_VOLUME_DB

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file(MAIN_MENU)
