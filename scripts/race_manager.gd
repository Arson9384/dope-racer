class_name RaceManager extends Node

enum Mode { TUTORIAL, RACE, BOSS }
enum State { INTRO, COUNTDOWN, RACING, FINISHED }

const MAIN_MENU := "res://menu/Scenes/Main_menu.tscn"
const FONT := preload("res://menu/Fonts/Kenney Future Narrow.ttf")
const TUTORIAL_KEY_COLOR := "#ffe01a"
const BOSS_KEY_COLOR := "#ff2020"

@export_group("Level")
@export var mode: Mode = Mode.RACE
@export var level_number: int = 1
@export var total_laps: int = 3
@export_file("*.tscn") var next_level: String = ""

@export_group("Turbo")
@export var turbo_min_delay: float = 20.0
@export var turbo_max_delay: float = 30.0
@export var turbo_duration: float = 3.0
@export var turbo_ahead: float = 22.0

@export_group("Boss final straight")
@export var break_cps: float = 24.0
@export var break_right_cps: float = 8.0
@export var break_hold: float = 2.0
@export var keep_cps: float = 18.0
@export var rival_boost: float = 1.35
@export_range(0.0, 1.0) var sprint_point: float = 0.65

@export var slow_motion_scale: float = 0.35
@export var slow_motion_seconds: float = 4.0

@export_group("Rival catch-up")
@export var catch_up_boost: float = 0.08
@export var ease_off_distance: float = 15.0

class Racer extends RefCounted:
	var vehicle: Vehicle
	var is_player: bool = false
	var laps_done: int = 0
	var next_checkpoint: int = 0
	var previous_along: float = 0.0
	var distance: float = 0.0
	var finished: bool = false

var state: State = State.INTRO
var race_time: float = 0.0

var path: TrackPath
var checkpoints: Array[Vector3] = []
var checkpoint_distances: Array[float] = []
var racers: Array[Racer] = []
var player: Vehicle
var player_racer: Racer
var rival: Racer

var turbo_item: Node3D
var turbo_spawned: bool = false
var turbo_time_to_spawn: float = 0.0

var final_straight: bool = false
var break_timer: float = 0.0
var flash_time: float = 0.0
var slow_left: float = 0.0
var rival_joined: bool = false

var hud: CanvasLayer
var root: Control
var info_label: Label
var time_label: Label
var rpm_label: Label
var big_label: Label
var message_label: RichTextLabel
var last_message: String = ""
var turbo_label: Label

const TIME_SLOW_SOUND := "res://audio/time_slow.mp3"
const MUSIC_DUCK_DB := 15.0

var vignette: TextureRect
var slow_effects_active := false
var music_player: AudioStreamPlayer
var music_base_db := 0.0

func _ready() -> void:
	build_hud()
	setup.call_deferred()

func setup() -> void:

	var gridmap: GridMap
	var ais: Array[AIVehicle] = []

	for child in get_parent().get_children():
		if child is GridMap: gridmap = child
		elif child is AIVehicle: ais.append(child)
		elif child is Vehicle: player = child

	path = TrackPath.build(gridmap)
	if not path.valid or player == null:
		push_error("RaceManager: track or player missing")
		return

	if path.looped:
		for i in 3:
			var d := path.start_distance + path.length * float(i + 1) / 4.0
			checkpoint_distances.append(d)
			checkpoints.append(path.point_at_distance(d))
	else:
		total_laps = 1
		add_wall(path.points[0], path.points[1] - path.points[0])
		add_wall(path.points[-1], path.points[-1] - path.points[-2])

	player_racer = add_racer(player, 1.4, 3.0)
	player_racer.is_player = true
	for i in ais.size():
		var slot := i + 1
		var side := -1.4 if slot % 2 == 1 else 1.4
		var racer := add_racer(ais[i], side, 3.0 + 3.6 * floorf(slot / 2.0))
		ais[i].set_path(path.points, path.looped)
		if rival == null: rival = racer

	turbo_time_to_spawn = randf_range(turbo_min_delay, turbo_max_delay)
	start_race_sequence()

func add_racer(vehicle: Vehicle, side: float, back: float) -> Racer:
	var spot := path.finish_position - path.finish_forward * back + path.finish_right * side
	vehicle.place_at(Vector3(spot.x, 0.0, spot.z), path.finish_forward)
	vehicle.race_locked = true
	var racer := Racer.new()
	racer.vehicle = vehicle
	racer.previous_along = -back
	racer.distance = path.distance_of(spot)
	racers.append(racer)
	return racer

func add_wall(at: Vector3, direction: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 4.0, 0.5)
	shape.shape = box
	body.add_child(shape)
	get_parent().add_child(body)
	body.global_transform = Transform3D(Basis(Vector3.UP, atan2(direction.x, direction.z)), Vector3(at.x, 1.0, at.z))

func start_race_sequence() -> void:

	state = State.INTRO
	update_hud()

	if mode == Mode.TUTORIAL:
		say("MASH  %s  to drive forward!\nSteer with the LEFT and RIGHT arrow keys" % keys("A  S  D  F  SPACE", TUTORIAL_KEY_COLOR))
	elif mode == Mode.RACE:
		say("%d laps. Cross the line before all your rivals!" % total_laps)
	else:
		say("Your rival is YOU.\nReach the finish line first!")

	await get_tree().create_timer(1.0, false).timeout

	state = State.COUNTDOWN
	for n in [3, 2, 1]:
		big_label.text = str(n)
		await get_tree().create_timer(1.0, false).timeout

	state = State.RACING
	for racer in racers:
		racer.vehicle.race_locked = false
	big_label.text = "GO!"

	await get_tree().create_timer(0.8, false).timeout
	if state == State.RACING: big_label.text = ""

	await get_tree().create_timer(3.0, false).timeout
	if state == State.RACING and mode != Mode.TUTORIAL and not final_straight:
		say("")

func _physics_process(delta: float) -> void:

	if state != State.RACING:
		if player_racer != null: update_hud()
		return

	race_time += delta

	for racer in racers:
		update_racer(racer)
		if state != State.RACING: break

	if state == State.RACING:
		update_turbo(delta)
		if mode == Mode.RACE: update_rivals()
		if mode == Mode.BOSS: update_boss(delta)

	update_hud()

func update_racer(racer: Racer) -> void:

	var pos := racer.vehicle.sphere.global_position

	if pos.y < -5.0:
		respawn(racer)
		return

	racer.distance = path.distance_of(pos, racer.distance)

	if not path.looped:
		if racer.distance >= path.end_distance: finish(racer)
		return

	if racer.next_checkpoint < checkpoints.size():
		if flat_distance(pos, checkpoints[racer.next_checkpoint]) < 9.0:
			racer.next_checkpoint += 1

	var relative := pos - path.finish_position
	var along := relative.dot(path.finish_forward)
	var across := relative.dot(path.finish_right)
	var crossed := racer.previous_along < 0.0 and along >= 0.0 and along - racer.previous_along < 3.0
	racer.previous_along = along

	if crossed and absf(across) < 6.0 and racer.next_checkpoint >= checkpoints.size():
		lap_completed(racer)

func lap_completed(racer: Racer) -> void:

	racer.laps_done += 1
	racer.next_checkpoint = 0

	if racer.laps_done >= total_laps:
		finish(racer)
	elif racer.is_player and mode == Mode.TUTORIAL:
		say("Grab the TURBO!\nIt drives for you for 3 seconds: rest your hand.")
		spawn_turbo()

func respawn(racer: Racer) -> void:
	var here := path.point_at_distance(racer.distance)
	var ahead := path.point_at_distance(racer.distance + 1.5)
	racer.vehicle.place_at(Vector3(here.x, 0.1, here.z), ahead - here)
	racer.previous_along = (here - path.finish_position).dot(path.finish_forward)
	if racer.vehicle is AIVehicle: (racer.vehicle as AIVehicle).waypoint = -1

func update_rivals() -> void:
	for racer in racers:
		if racer == player_racer: continue
		var gap := progress_of(player_racer) - progress_of(racer)
		var ai := racer.vehicle as AIVehicle
		if gap > 2.0:
			ai.boost = 1.0 + minf((gap - 2.0) * 0.02, catch_up_boost)
		elif gap < -ease_off_distance:
			ai.boost = 0.94
		else:
			ai.boost = 1.0

func update_turbo(delta: float) -> void:

	var due := race_time >= turbo_time_to_spawn
	if mode == Mode.BOSS and player_racer.distance >= path.straight_distance - 40.0: due = true

	if mode != Mode.TUTORIAL and not turbo_spawned and due:
		spawn_turbo()

	if turbo_item == null: return

	turbo_item.rotate_y(delta * 3.0)

	if flat_distance(player.sphere.global_position, turbo_item.global_position) < 2.2:
		player.turbo_time = turbo_duration
		remove_turbo()

func spawn_turbo() -> void:

	if turbo_spawned or final_straight: return
	turbo_spawned = true

	var distance := player_racer.distance + turbo_ahead

	if mode == Mode.BOSS:
		distance = minf(distance, path.straight_distance - 6.0)
		if distance < player_racer.distance + 4.0: return

	var at := path.point_at_distance(distance)

	turbo_item = Node3D.new()

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.8, 0.8, 0.8)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.55, 0.0)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.45, 0.0)
	box.material = material
	mesh.mesh = box
	mesh.rotation = Vector3(PI / 4.0, 0, PI / 4.0)
	turbo_item.add_child(mesh)

	var text := Label3D.new()
	text.text = "TURBO"
	text.font = FONT
	text.font_size = 96
	text.outline_size = 24
	text.modulate = Color(1.0, 0.7, 0.1)
	text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	text.position.y = 1.1
	turbo_item.add_child(text)

	get_parent().add_child(turbo_item)
	turbo_item.global_position = Vector3(at.x, 0.4, at.z)

func remove_turbo() -> void:
	if turbo_item != null:
		turbo_item.queue_free()
		turbo_item = null

func update_boss(delta: float) -> void:

	var ai := rival.vehicle as AIVehicle
	var lead := rival.distance - player_racer.distance

	if not final_straight:
		ai.boost = 1.0
		if lead < -2.0: ai.boost = 1.0 + minf((-lead - 2.0) * 0.02, catch_up_boost)
		elif lead > ease_off_distance * 1.5: ai.boost = 0.75
		elif lead > ease_off_distance: ai.boost = 0.92

		if player_racer.distance > path.straight_distance + 1.0: start_final_straight()
		return

	var target := path.point_at_distance(player_racer.distance + 7.0) + path_right(player_racer.distance) * 1.0
	var local: Vector3 = player.vehicle_model.global_basis.inverse() * (target - player.sphere.global_position)
	player.auto_steer = clampf(-atan2(local.x, local.z) * 2.0, -1.0, 1.0)

	if lead >= 0.0: rival_joined = true
	var sprint := player_racer.distance > lerpf(path.straight_distance, path.end_distance, sprint_point)
	if player.limit_broken:
		ai.forced_throttle = rival_boost
	elif not rival_joined:
		ai.forced_throttle = 1.5
	elif sprint:
		ai.forced_throttle = 1.25
	else:
		ai.forced_throttle = clampf(player.linear_speed - (lead - 3.0) * 0.25, 0.8, 1.35)

	update_limit(delta)

func update_limit(delta: float) -> void:

	if slow_left > 0.0:
		slow_left -= delta / Engine.time_scale
		if slow_left > 0.0: return
		Engine.time_scale = 1.0
		end_slow_effects()
		big_label.text = ""

	if flash_time > 0.0:
		flash_time -= delta
		if flash_time <= 0.0: big_label.text = ""

	if player.limit_broken:
		if player.current_cps < keep_cps:
			player.limit_broken = false
			break_timer = 0.0
			big_label.text = ""
		return

	if rival_joined and player.current_cps >= break_cps and player.right_cps >= break_right_cps:
		break_timer += delta
	else:
		break_timer = maxf(break_timer - delta, 0.0)

	say("NO STEERING - MASH WITH BOTH HANDS!\n%s\nLIMIT  %d%%" % [keys("A S D F SPACE  +  H J K L ;", BOSS_KEY_COLOR), int(100.0 * clampf(break_timer / break_hold, 0.0, 1.0))])

	if break_timer >= break_hold:
		player.limit_broken = true
		big_label.text = "11 !!!"
		flash_time = 1.5
		say("YOU BROKE THE LIMIT!\nKEEP MASHING!")

func begin_slow_effects() -> void:

	if slow_effects_active: return
	slow_effects_active = true

	var sfx := AudioStreamPlayer.new()
	sfx.stream = load(TIME_SLOW_SOUND)
	sfx.bus = &"SFX"
	sfx.finished.connect(sfx.queue_free)
	add_child(sfx)
	sfx.play()

	if vignette == null: vignette = make_vignette()
	var tween := create_tween().set_ignore_time_scale(true).set_parallel(true)
	tween.tween_property(vignette, "modulate:a", 1.0, 0.4)

	music_player = get_parent().get_node_or_null("LevelMusic") as AudioStreamPlayer
	if music_player != null:
		music_base_db = music_player.volume_db
		tween.tween_property(music_player, "volume_db", music_base_db - MUSIC_DUCK_DB, 0.3)

func end_slow_effects() -> void:

	if not slow_effects_active: return
	slow_effects_active = false

	var tween := create_tween().set_ignore_time_scale(true).set_parallel(true)
	if vignette != null:
		tween.tween_property(vignette, "modulate:a", 0.0, 0.8)
	if music_player != null:
		tween.tween_property(music_player, "volume_db", music_base_db, 1.0)

func make_vignette() -> TextureRect:

	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 1)])

	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 256
	texture.height = 256

	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.modulate.a = 0.0
	root.add_child(rect)
	root.move_child(rect, 0)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect

func start_final_straight() -> void:

	final_straight = true
	player.final_mode = true
	player.turbo_time = 0.0
	remove_turbo()

	var ai := rival.vehicle as AIVehicle
	ai.boost = 1.0
	ai.lane_offset = -1.2

	Engine.time_scale = slow_motion_scale
	slow_left = slow_motion_seconds
	begin_slow_effects()
	big_label.text = "MASH!"
	say("FINAL STRAIGHT - NO STEERING!\nUse BOTH hands:  %s\nFill the LIMIT to 100%% to break past 10 RPM" % keys("A S D F SPACE  +  H J K L ;", BOSS_KEY_COLOR))

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func path_right(distance: float) -> Vector3:
	var forward := path.point_at_distance(distance + 2.0) - path.point_at_distance(distance)
	return forward.normalized().cross(Vector3.UP)

func finish(winner: Racer) -> void:

	if state != State.RACING: return
	state = State.FINISHED
	winner.finished = true
	Engine.time_scale = 1.0
	end_slow_effects()

	for racer in racers:
		racer.vehicle.race_locked = true
		racer.vehicle.turbo_time = 0.0

	remove_turbo()
	say("")
	big_label.text = ""

	var won := winner.is_player
	if won and level_number < 3:
		Progress.unlock(level_number + 1)

	update_hud()
	show_results(won)

func show_results(won: bool) -> void:

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(centre)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	centre.add_child(box)

	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", FONT)
	title.add_theme_font_size_override("font_size", 90)
	title.add_theme_color_override("font_color", Color(0.796078, 0.0745098, 0.0745098, 1))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	title.add_theme_constant_override("shadow_offset_x", 10)
	title.add_theme_constant_override("shadow_offset_y", 5)
	if not won: title.text = "GAME OVER"
	elif mode == Mode.TUTORIAL: title.text = "TUTORIAL COMPLETE!"
	elif mode == Mode.BOSS: title.text = "YOU BEAT YOURSELF!"
	else: title.text = "YOU WIN!"
	box.add_child(title)

	var time := Label.new()
	time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time.add_theme_font_override("font", FONT)
	time.add_theme_font_size_override("font_size", 40)
	time.add_theme_color_override("font_color", Color.BLACK)
	time.text = "TIME  " + format_time(race_time)
	box.add_child(time)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 16)
	box.add_child(spacer)

	if won and next_level != "":
		box.add_child(make_button("Next Level", func(): LoadingScreen.go(next_level)))
	box.add_child(make_button("Restart", func(): get_tree().reload_current_scene()))
	box.add_child(make_button("Main Menu", func(): get_tree().change_scene_to_file(MAIN_MENU)))

func menu_style(pressed: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.815686, 0.0431373, 0.0431373, 1)
	style.set_corner_radius_all(20)
	style.content_margin_left = 24
	style.content_margin_right = 24
	if pressed:
		style.content_margin_top = 25
		style.content_margin_bottom = 10
		style.border_width_top = 15
		style.border_color = Color(0, 0, 0, 0)
	else:
		style.content_margin_top = 10
		style.content_margin_bottom = 25
		style.border_width_bottom = 15
		style.border_color = Color(0.678431, 0.0352941, 0.0352941, 1)
	return style

func make_button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(420, 0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", 50)
	button.add_theme_stylebox_override("normal", menu_style(false))
	button.add_theme_stylebox_override("hover", menu_style(false))
	button.add_theme_stylebox_override("pressed", menu_style(true))
	button.pressed.connect(action)
	return button

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		get_tree().reload_current_scene()

func build_hud() -> void:

	hud = CanvasLayer.new()
	hud.layer = 5
	add_child(hud)

	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(root)

	info_label = place_label(36, Control.PRESET_TOP_LEFT, Rect2(28, 20, 420, 100), HORIZONTAL_ALIGNMENT_LEFT)
	time_label = place_label(36, Control.PRESET_TOP_RIGHT, Rect2(-448, 20, 420, 50), HORIZONTAL_ALIGNMENT_RIGHT)
	rpm_label = place_label(56, Control.PRESET_BOTTOM_RIGHT, Rect2(-528, -96, 500, 76), HORIZONTAL_ALIGNMENT_RIGHT)
	turbo_label = place_label(40, Control.PRESET_BOTTOM_LEFT, Rect2(28, -80, 420, 60), HORIZONTAL_ALIGNMENT_LEFT)
	message_label = place_message(32, Control.PRESET_CENTER_TOP, Rect2(-600, 130, 1200, 120))
	big_label = place_label(120, Control.PRESET_CENTER_TOP, Rect2(-600, 230, 1200, 160), HORIZONTAL_ALIGNMENT_CENTER)

func make_label(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", int(font_size / 8.0) + 4)
	return label

func place_label(font_size: int, preset: Control.LayoutPreset, rect: Rect2, alignment: HorizontalAlignment) -> Label:
	var label := make_label(font_size)
	label.horizontal_alignment = alignment
	root.add_child(label)
	label.set_anchors_preset(preset)
	label.offset_left = rect.position.x
	label.offset_top = rect.position.y
	label.offset_right = rect.position.x + rect.size.x
	label.offset_bottom = rect.position.y + rect.size.y
	return label

func place_message(font_size: int, preset: Control.LayoutPreset, rect: Rect2) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.scroll_active = false
	label.clip_contents = false
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("normal_font", FONT)
	label.add_theme_font_size_override("normal_font_size", font_size)
	label.add_theme_color_override("default_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", int(font_size / 8.0) + 4)
	root.add_child(label)
	label.set_anchors_preset(preset)
	label.offset_left = rect.position.x
	label.offset_top = rect.position.y
	label.offset_right = rect.position.x + rect.size.x
	label.offset_bottom = rect.position.y + rect.size.y
	return label

func say(text: String) -> void:
	var markup := "" if text == "" else "[center]" + text + "[/center]"
	if markup == last_message: return
	last_message = markup
	message_label.text = markup

func keys(text: String, color: String) -> String:
	return "[color=%s]%s[/color]" % [color, text]

func update_hud() -> void:

	if player_racer == null: return

	var place := 1
	for racer in racers:
		if racer != player_racer and progress_of(racer) > progress_of(player_racer): place += 1

	var lap := mini(player_racer.laps_done + 1, total_laps)
	info_label.text = "LAP  %d / %d\nPOSITION  %d / %d" % [lap, total_laps, place, racers.size()]
	time_label.text = "TIME  " + format_time(race_time)

	if player.limit_broken:
		rpm_label.text = "RPM  11 / 11"
		rpm_label.add_theme_color_override("font_color", Color(1.0, 0.15, 0.1))
		var shake := 4.0 if state == State.RACING else 0.0
		rpm_label.offset_transform_enabled = true
		rpm_label.offset_transform_position = Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	else:
		rpm_label.text = "RPM  %.1f / 10" % clampf(absf(player.linear_speed) * 10.0, 0.0, 10.0)

	turbo_label.text = "TURBO  %.1f" % player.turbo_time if player.turbo_time > 0.0 else ""

func progress_of(racer: Racer) -> float:
	if not path.looped: return racer.distance
	var lap_distance := fposmod(racer.distance - path.start_distance, path.length)
	if racer.next_checkpoint == 0 and lap_distance > path.length * 0.5: lap_distance -= path.length
	return racer.laps_done * path.length + lap_distance

func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func format_time(t: float) -> String:
	return "%d:%06.3f" % [int(t / 60.0), fmod(t, 60.0)]
