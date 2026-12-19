extends CanvasLayer

const MIN_SECONDS := 1.5
const FADE_IN := 0.2
const FADE_OUT := 0.3

class Art extends Control:
	var time := 0.0

	func _process(delta: float) -> void:
		time += delta
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
		var centre := Vector2(size.x - 80.0, size.y - 80.0)
		var count := 8
		for i in count:
			var angle := time * 5.0 + i * TAU / count
			var alpha := 0.2 + 0.8 * float(i) / (count - 1)
			draw_circle(centre + Vector2(cos(angle), sin(angle)) * 24.0, 5.0, Color(1, 1, 1, alpha))

var art: Art
var busy := false

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	art = Art.new()
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_STOP
	hide_art()

func show_art() -> void:
	art.modulate.a = 0.0
	art.visible = true
	art.set_process(true)

func hide_art() -> void:
	art.visible = false
	art.set_process(false)

func go(path: String) -> void:
	if busy: return
	busy = true

	show_art()
	var fade_in := create_tween()
	fade_in.tween_property(art, "modulate:a", 1.0, FADE_IN)
	await fade_in.finished

	var started := Time.get_ticks_msec()
	var packed: PackedScene = null

	if ResourceLoader.load_threaded_request(path) == OK:
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			packed = ResourceLoader.load_threaded_get(path) as PackedScene

	var remaining := MIN_SECONDS - float(Time.get_ticks_msec() - started) / 1000.0
	if remaining > 0.0:
		await get_tree().create_timer(remaining).timeout

	get_tree().paused = false
	if packed != null:
		get_tree().change_scene_to_packed(packed)
	else:
		get_tree().change_scene_to_file(path)

	await get_tree().process_frame
	await get_tree().process_frame

	var fade_out := create_tween()
	fade_out.tween_property(art, "modulate:a", 0.0, FADE_OUT)
	await fade_out.finished

	hide_art()
	busy = false
