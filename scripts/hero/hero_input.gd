class_name HeroInput
extends RefCounted
## One tick of movement. Riding steers relative to the frame, walking to the camera.

var stick := Vector2.ZERO
var move := Vector3.ZERO
var jump_held := false
var sprint_held := false
var use_bike := false
var summon := false


func clear() -> void:
	stick = Vector2.ZERO
	move = Vector3.ZERO
	jump_held = false
	sprint_held = false
	use_bike = false
	summon = false
