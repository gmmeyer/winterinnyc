class_name PlayerInput
extends Node
## Samples controls before the player's physics tick.

@export var hero: Hero
@export var camera_rig: ThirdPersonCamera
var enabled := true
var autopilot := LaunchOptions.has("autopilot")


func _ready() -> void:
	process_physics_priority = -10


func _physics_process(_delta: float) -> void:
	var input := hero.input
	input.clear()
	if autopilot:
		input.stick = Vector2.UP
		input.move = hero.forward()
		return
	if not enabled:
		return
	input.stick = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	input.move = Basis(Vector3.UP, camera_rig.yaw) * Vector3(input.stick.x, 0.0, input.stick.y)
	input.jump_held = Input.is_action_pressed("jump")
	input.sprint_held = Input.is_action_pressed("sprint")
	input.use_bike = Input.is_action_just_pressed("bike_use")
	input.summon = Input.is_action_just_pressed("bike_summon")
