class_name AIVehicle extends Vehicle

@export_group("Look")
@export var model_scene: PackedScene
@export var racer_name: String = "AI"

@export_group("Driving")
@export_range(0.4, 1.2) var top_speed: float = 0.95
@export_range(0.2, 1.0) var corner_speed: float = 0.75
@export var lane_offset: float = 0.0
@export var steer_gain: float = 4.0
@export var reach_distance: float = 6.5
@export var look_ahead: int = 3

var path: PackedVector3Array = PackedVector3Array()
var waypoint: int = -1
var stuck_time: float = 0.0
var looped: bool = true

var speed_cap: float = 1.3
var boost: float = 1.0
var forced_throttle: float = -1.0

func _enter_tree() -> void:

	add_to_group("ai_racers")
	coast_rate = 6.0

	if model_scene == null: return

	var container := get_node_or_null("Container")
	var old_model := get_node_or_null("Container/Model")
	if container == null or old_model == null: return

	container.remove_child(old_model)
	old_model.free()

	var new_model := model_scene.instantiate()
	new_model.name = "Model"
	container.add_child(new_model)
	container.move_child(new_model, 0)

func set_path(points: PackedVector3Array, is_loop: bool = true) -> void:
	path = points
	looped = is_loop
	waypoint = -1
	stuck_time = 0.0

func handle_input(delta):

	if not path.is_empty() and sphere.global_position.y < -3.0:
		recover()

	if raycast.is_colliding():

		if race_locked or path.is_empty():
			input.x = 0.0
			input.z = 0.0
			stuck_time = 0.0
		else:
			drive(delta)

	sphere.angular_velocity += vehicle_model.get_global_transform().basis.x * (linear_speed * 100) * delta

func drive(delta: float) -> void:

	var pos := sphere.global_position

	if waypoint < 0: waypoint = find_start_waypoint(pos)

	var target := waypoint_position(waypoint)
	for i in 3:
		if flat_distance(pos, target) > reach_distance: break
		waypoint = (waypoint + 1) % path.size() if looped else mini(waypoint + 1, path.size() - 1)
		target = waypoint_position(waypoint)

	var local: Vector3 = vehicle_model.global_basis.inverse() * (target - pos)
	var angle := atan2(local.x, local.z)

	input.x = clampf(-angle * steer_gain, -1.0, 1.0)

	var ahead := waypoint_position(waypoint + look_ahead)
	var to_target := Vector3(target.x - pos.x, 0, target.z - pos.z).normalized()
	var after_target := Vector3(ahead.x - target.x, 0, ahead.z - target.z).normalized()
	var bend := 0.0 if after_target == Vector3.ZERO else acos(clampf(to_target.dot(after_target), -1.0, 1.0))

	var bend_factor := remap(clampf(bend, 0.0, 1.4), 0.0, 1.4, 1.0, corner_speed)
	var turn_factor := remap(clampf(absf(angle), 0.0, 1.2), 0.0, 1.2, 1.0, corner_speed)

	input.z = minf(top_speed * boost * minf(bend_factor, turn_factor), speed_cap)
	if forced_throttle >= 0.0: input.z = forced_throttle

	if linear_velocity.length() < 0.6 and input.z > 0.2:
		stuck_time += delta
	else:
		stuck_time = 0.0

	if stuck_time > 3.0:
		recover()

func recover() -> void:

	stuck_time = 0.0

	var back := maxi(waypoint - 1, 0)
	var here := waypoint_position(back)
	var there := waypoint_position(back + 1)

	place_at(Vector3(here.x, 0.1, here.z), there - here)

func waypoint_position(index: int) -> Vector3:

	var count := path.size()
	var i := posmod(index, count) if looped else clampi(index, 0, count - 1)

	if not looped and i == count - 1:
		var direction := (path[i] - path[i - 1]).normalized()
		var extra := maxi(index - i, 0) * 3.0
		return path[i] + direction * extra + direction.cross(Vector3.UP) * lane_offset

	var a := path[i]
	var b := path[(i + 1) % count]

	var tangent := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var right := tangent.cross(Vector3.UP)

	return a + right * lane_offset

func find_start_waypoint(pos: Vector3) -> int:

	var forward: Vector3 = vehicle_model.global_basis.z
	var best := 0
	var best_dist := INF

	for i in path.size():
		var p := waypoint_position(i)
		var offset := p - pos
		if offset.dot(forward) <= 0.0: continue
		var d := offset.length()
		if d < best_dist:
			best_dist = d
			best = i

	return best

func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
