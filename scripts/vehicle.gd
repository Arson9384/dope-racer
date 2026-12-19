class_name Vehicle extends Node3D

const MASH_KEYS: Array[Key] = [KEY_A, KEY_S, KEY_D, KEY_F, KEY_SPACE]
const RIGHT_HAND_KEYS: Array[Key] = [KEY_H, KEY_J, KEY_K, KEY_L, KEY_SEMICOLON]
const BROKEN_THROTTLE := 1.5

@export_range(1.0, 100.0, 1.0) var max_cps: float = 20.0
@export_range(0.1, 2.0, 0.05) var cps_window: float = 0.5

@export_group("Sound")
@export_range(-80.0, 0.0, 0.5) var engine_offset_db: float = -10.0
@export_range(-80.0, 0.0, 0.5) var screech_offset_db: float = -10.0
@export var impact_sound_enabled: bool = false
@export_range(-80.0, 0.0, 0.5) var impact_offset_db: float = -6.0
@export_group("")

@onready var sphere: RigidBody3D = $Sphere
@onready var raycast: RayCast3D = $Ground

@onready var vehicle_model = $Container
@onready var vehicle_body = get_node_or_null("Container/Model/body")

@onready var wheel_fl = get_node_or_null("Container/Model/wheel-front-left")
@onready var wheel_fr = get_node_or_null("Container/Model/wheel-front-right")
@onready var wheel_bl = get_node_or_null("Container/Model/wheel-back-left")
@onready var wheel_br = get_node_or_null("Container/Model/wheel-back-right")

@onready var trail_left = get_node_or_null("Container/TrailLeft")
@onready var trail_right = get_node_or_null("Container/TrailRight")

@onready var screech_sound: AudioStreamPlayer3D = $Container/ScreechSound
@onready var engine_sound: AudioStreamPlayer3D = $Container/EngineSound
@onready var impact_sound: AudioStreamPlayer3D = $Container/ImpactSound

var input: Vector3
var normal: Vector3

var acceleration: float
var angular_speed: float
var linear_speed: float

var colliding: bool

var linear_velocity: Vector3
var prev_position: Vector3

var calculated_lean: float

var mash_timestamps: Array[int] = []
var current_cps: float = 0.0

func get_vehicle_position() -> Vector3: return vehicle_model.global_position

var race_locked: bool = false

var coast_rate: float = 0.6

var turbo_time: float = 0.0

var final_mode: bool = false
var auto_steer: float = 0.0
var limit_broken: bool = false
var right_timestamps: Array[int] = []
var right_cps: float = 0.0

func place_at(pos: Vector3, forward: Vector3) -> void:

	var flat := Vector3(forward.x, 0.0, forward.z)
	if flat.length() < 0.001: flat = Vector3(0, 0, 1)
	var yaw := atan2(flat.x, flat.z)

	sphere.linear_velocity = Vector3.ZERO
	sphere.angular_velocity = Vector3.ZERO
	sphere.global_position = Vector3(pos.x, pos.y + 0.5, pos.z)

	vehicle_model.global_basis = Basis(Vector3.UP, yaw)
	vehicle_model.position = sphere.position - Vector3(0, 0.65, 0)

	input = Vector3.ZERO
	linear_speed = 0.0
	angular_speed = 0.0
	acceleration = 0.0
	prev_position = vehicle_model.position

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in MASH_KEYS:
			mash_timestamps.append(Time.get_ticks_msec())
		elif final_mode and event.physical_keycode in RIGHT_HAND_KEYS:
			mash_timestamps.append(Time.get_ticks_msec())
			right_timestamps.append(Time.get_ticks_msec())

func _physics_process(delta):

	update_cps()
	handle_input(delta)

	var direction = sign(linear_speed)
	if direction == 0: direction = sign(input.z) if abs(input.z) > 0.1 else 1

	var steering_grip = clamp(abs(linear_speed), 0.2, 1.0)

	var target_angular = -input.x * steering_grip * 4 * direction
	angular_speed = lerp(angular_speed, target_angular, delta * 4)

	vehicle_model.rotate_y(angular_speed * delta)

	if raycast.is_colliding():
		if !colliding:
			if vehicle_body != null: vehicle_body.position = Vector3(0, 0.1, 0)
			input.z = 0

		normal = raycast.get_collision_normal()

		if normal.dot(vehicle_model.global_basis.y) > 0.5:
			var xform = align_with_y(vehicle_model.global_transform, normal)
			vehicle_model.global_transform = vehicle_model.global_transform.interpolate_with(xform, 0.2).orthonormalized()

	colliding = raycast.is_colliding()

	var target_speed = input.z

	if (target_speed < 0 and linear_speed > 0.01):
		linear_speed = lerp(linear_speed, 0.0, delta * 8)
	else:
		if (target_speed < 0):
			linear_speed = lerp(linear_speed, target_speed / 2, delta * 2)
		else:
			var rate := coast_rate if target_speed < linear_speed else 6.0
			linear_speed = lerp(linear_speed, target_speed, delta * rate)

	acceleration = lerpf(acceleration, linear_speed + (abs(sphere.angular_velocity.length() * linear_speed) / 100), delta * 1)

	vehicle_model.position = sphere.position - Vector3(0, 0.65, 0)
	raycast.position = sphere.position

	linear_velocity = (vehicle_model.position - prev_position) / delta
	prev_position = vehicle_model.position

	effect_engine(delta)
	effect_body(delta)
	effect_wheels(delta)
	effect_trails()

func update_cps() -> void:
	var now: int = Time.get_ticks_msec()
	var window_ms: int = int(cps_window * 1000.0)

	while not mash_timestamps.is_empty() and (now - mash_timestamps[0]) > window_ms:
		mash_timestamps.pop_front()

	current_cps = float(mash_timestamps.size()) / cps_window

	while not right_timestamps.is_empty() and (now - right_timestamps[0]) > window_ms:
		right_timestamps.pop_front()

	right_cps = float(right_timestamps.size()) / cps_window

func handle_input(delta):

	turbo_time = maxf(turbo_time - delta, 0.0)

	if raycast.is_colliding():
		if race_locked:
			input.x = 0.0
			input.z = 0.0
		else:
			input.x = auto_steer if final_mode else float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT))

			if Input.is_key_pressed(KEY_DOWN) and not final_mode:
				mash_timestamps.clear()
				current_cps = 0.0
				input.z = -1.0
			elif limit_broken:
				input.z = BROKEN_THROTTLE
			elif turbo_time > 0.0:
				input.z = 1.0
			else:
				input.z = clampf(current_cps / max_cps, 0.0, 1.0)

	sphere.angular_velocity += vehicle_model.get_global_transform().basis.x * (linear_speed * 100) * delta

func effect_body(delta):

	calculated_lean = lerp_angle(calculated_lean, -input.x / 5 * linear_speed, delta * 5)

	if vehicle_body != null:

		vehicle_body.rotation.x = lerp_angle(vehicle_body.rotation.x, -(linear_speed - acceleration) / 6, delta * 10)
		vehicle_body.rotation.z = calculated_lean

		vehicle_body.position = vehicle_body.position.lerp(Vector3(0, 0.2, 0), delta * 5)

func effect_wheels(delta):

	for wheel in [wheel_fl, wheel_fr, wheel_bl, wheel_br]:
		if wheel != null:
			wheel.rotation.x += acceleration

	if wheel_fl != null: wheel_fl.rotation.y = lerp_angle(wheel_fl.rotation.y, -input.x / 1.5, delta * 10)
	if wheel_fr != null: wheel_fr.rotation.y = lerp_angle(wheel_fr.rotation.y, -input.x / 1.5, delta * 10)

func effect_engine(delta):

	var speed_factor = clamp(abs(linear_speed), 0.0, BROKEN_THROTTLE)
	var throttle_factor = clamp(abs(input.z), 0.0, 1.0)

	var target_volume = remap(speed_factor + (throttle_factor * 0.5), 0.0, 1.5, -15.0, -5.0) + engine_offset_db
	engine_sound.volume_db = lerp(engine_sound.volume_db, target_volume, delta * 5.0)

	var target_pitch = remap(speed_factor, 0.0, 1.0, 0.5, 3)
	if throttle_factor > 0.1: target_pitch += 0.2

	engine_sound.pitch_scale = lerp(engine_sound.pitch_scale, target_pitch, delta * 2.0)

func effect_trails():

	var drift_intensity = abs(linear_speed - acceleration) + (abs(calculated_lean) * 2.0)
	var should_emit = drift_intensity > 0.25

	if trail_left != null: trail_left.emitting = should_emit
	if trail_right != null: trail_right.emitting = should_emit

	var target_volume = -80.0
	if should_emit: target_volume = remap(clamp(drift_intensity, 0.25, 2.0), 0.25, 2.0, -10.0, 0.0) + screech_offset_db

	screech_sound.pitch_scale = lerp(screech_sound.pitch_scale, clamp(abs(linear_speed), 1.0, 3.0), 0.1)
	screech_sound.volume_db = lerp(screech_sound.volume_db, target_volume, 10.0 * get_physics_process_delta_time())

func align_with_y(xform, new_y):

	xform.basis.y = new_y
	xform.basis.x = -xform.basis.z.cross(new_y)
	xform.basis = xform.basis.orthonormalized()
	return xform

func _on_sphere_body_entered(_body: Node) -> void:

	if not impact_sound_enabled: return
	if vehicle_body == null: return

	if not impact_sound.playing:
		var impact_velocity := absf(linear_velocity.dot(vehicle_body.global_basis.z))
		impact_sound.volume_db = clampf(remap(impact_velocity, 0.0, 6.0, -20.0, 0.0), -20.0, 0.0) + impact_offset_db
		impact_sound.play()
