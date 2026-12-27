class_name ThirdPersonCamera
extends Node3D
## Spring-arm orbit, or an unobstructed eye-level view.

@export var target: Hero
@export var mouse_sensitivity := 0.0025
@export var stick_sensitivity := 2.5
var yaw := 0.0
var pitch := -0.14
var first_person := false
var _distance := 2.9
var _still := 0.0
var _look_scale := 1.0
var _look_y := 1.0
var _last_heading := 0.0
@onready var spring_arm: SpringArm3D = $SpringArm
@onready var camera: Camera3D = $SpringArm/Camera


func _ready() -> void:
	spring_arm.add_excluded_object(target.get_rid())
	_read_look_settings()
	Settings.changed.connect(func(key: String) -> void:
		if key in ["look_mouse", "invert_y"]:
			_read_look_settings())


static func look_speed() -> float:
	return clampf(float(Settings.get_value("look_mouse", 1.0)), 0.1, 5.0)


static func look_y_sign() -> float:
	return -1.0 if bool(Settings.get_value("invert_y", false)) else 1.0


func _read_look_settings() -> void:
	_look_scale = look_speed()
	_look_y = look_y_sign()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("view_toggle"):
		first_person = not first_person
		if first_person and target.mode == target.bike:
			yaw = target.facing
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look(event.relative * mouse_sensitivity)


func _look(turn: Vector2) -> void:
	_still = 0.0
	yaw -= turn.x * _look_scale
	pitch = clampf(pitch - turn.y * _look_scale * _look_y, -1.4, 1.2)


func _process(delta: float) -> void:
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if not stick.is_zero_approx():
		_look(stick * stick_sensitivity * delta)
	_still += delta
	var riding := target.mode == target.bike
	if riding:
		if first_person:
			yaw += angle_difference(_last_heading, target.facing)
		elif _still > 1.5:
			yaw = lerp_angle(yaw, target.facing, 1.0 - exp(-2.2 * delta))
	_last_heading = target.facing
	var blend := 1.0 - exp(-5.0 * delta)
	_distance = lerpf(_distance, 3.8 if riding else 2.9, blend)
	global_position = target.get_visual_position() + Vector3.UP * (1.65 if first_person else 1.35)
	rotation = Vector3(pitch, yaw, 0.0)
	spring_arm.spring_length = 0.0 if first_person else _distance
	spring_arm.position.x = 0.0 if first_person else 0.23
	var boost := 6.0 * smoothstep(3.0, 9.0, target.horizontal_speed()) if riding else 0.0
	camera.fov = lerpf(camera.fov, 65.0 + boost, blend)
	target.get_node("Model").visible = not camera.current or (not first_person and spring_arm.get_hit_length() > 0.44)
