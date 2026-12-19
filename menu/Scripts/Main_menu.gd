extends Control

const GAME_SCENE = "res://menu/Scenes/level_select.tscn"

func _ready():
	$Panel.hide()
	if not MusicPlayer.playing:
		MusicPlayer.volume_db = -21.0
		MusicPlayer.play()

	$VBoxContainer/Play.connect("pressed", Callable(self, "_on_start_pressed"))
	$VBoxContainer/Settings.connect("pressed", Callable(self, "_on_settings_pressed"))
	$VBoxContainer/Quit.connect("pressed", Callable(self, "_on_quit_pressed"))
	$Panel/Back.connect("pressed", Callable(self, "_on_back_pressed"))

	var tween = create_tween().set_loops()
	tween.tween_property($Label, "position:y", $Label.position.y + 8, 1.2).set_trans(Tween.TRANS_SINE)
	tween.tween_property($Label, "position:y", $Label.position.y, 1.2).set_trans(Tween.TRANS_SINE)

func _on_start_pressed():
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_settings_pressed():
	$Panel.show()
	$VBoxContainer.hide()

func _on_back_pressed():
	$Panel.hide()
	$VBoxContainer.show()

func _on_quit_pressed():
	get_tree().quit()
