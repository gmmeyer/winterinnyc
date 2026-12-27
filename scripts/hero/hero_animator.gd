class_name HeroAnimator
extends Node3D
## Drives the mannequin in its native +Z-forward skeleton space. Evaluate
## animation first, then blend the rider's joint rotations over that pose.

@export var hero: Hero
var _player: AnimationPlayer
var _rig: Skeleton3D
var _yaw := 0.0
var _mounted := 0.0
var _from := Vector3.ZERO
var _transition := 0.0


func _ready() -> void:
	_player = find_child("AnimationPlayer", true, false) as AnimationPlayer
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_rig = find_child("Skeleton3D", true, false) as Skeleton3D
	var look: Script = NpcLook
	if look.has_method(&"paint_player"):
		look.call(&"paint_player", $Character)
	else:
		NpcLook.paint_pedestrian($Character)
	hero.mode_changed.connect(_changed)


func _changed(_mode: StringName) -> void:
	_from = WorldOrigin.to_world(global_position)
	_transition = 0.37 if hero.grounded() else 0.0


func _process(delta: float) -> void:
	var riding := hero.mode == hero.bike
	_mounted = move_toward(_mounted, 1.0 if riding else 0.0, delta / 0.37)
	_transition = maxf(_transition - delta, 0.0)
	_yaw = hero.facing if riding else lerp_angle(_yaw, hero.facing, 1.0 - exp(-22.0 * delta))
	var at := hero.get_visual_position().lerp(WorldOrigin.to_local(_from), smoothstep(0.0, 0.37, _transition))
	var orientation := hero.bike.model.global_basis if riding else Basis(Vector3.UP, _yaw)
	global_transform = Transform3D(orientation, at)
	var speed := hero.horizontal_speed()
	if riding or (hero.grounded() and speed < 0.09):
		_play(&"Idle", 1.0)
	elif not hero.grounded():
		_play(&"Jump", 1.0)
	elif speed < 2.45:
		# Stance-foot velocities sampled from the mannequin's in-place clips.
		_play(&"Walk", speed / 1.05)
	elif speed < 5.35:
		_play(&"Jog_Fwd", speed / 5.28)
	else:
		_play(&"Sprint", speed / 6.0)
	_player.advance(delta)
	if _mounted > 0.0:
		_pose_rider(smoothstep(0.0, 1.0, _mounted))


func _play(clip: StringName, rate: float) -> void:
	if _player.assigned_animation != clip:
		_player.play(clip, 0.15)
	_player.speed_scale = rate


func _pose_rider(weight: float) -> void:
	var original: Array[Transform3D] = []
	if weight < 1.0:
		for i in _rig.get_bone_count():
			original.append(_rig.get_bone_pose(i))
	_rig.reset_bone_poses()
	var hips := _rig.find_bone("DEF-hips")
	var seat := CitiBikeModel.SEAT
	var seated := _rig.get_bone_global_rest(hips)
	seated.origin = Vector3(0, seat.y + 0.087, -seat.z - 0.052)
	_rig.set_bone_global_pose(hips, seated)
	_rotate("DEF-spine.001", Basis(Vector3.RIGHT, 0.32))
	_rotate("DEF-neck", Basis(Vector3.RIGHT, -0.28))
	for i in 2:
		var suffix := ".L" if i == 0 else ".R"
		var side := -1.0 if i == 0 else 1.0
		var bike := hero.bike.model
		var pedal := bike.crankset.transform * bike.pedals[i].position
		var ankle := Vector3(-pedal.x, pedal.y + 0.115, -pedal.z - 0.078)
		_solve("thigh", "shin", "foot", suffix, ankle, Vector3(-side * 0.12, 0, 1), Basis.IDENTITY)
		var grip := CitiBikeModel.GRIP
		grip.x *= side
		grip = bike.fork.transform * (grip - CitiBikeModel.PIVOT)
		var wrist := Vector3(-grip.x, grip.y + 0.048, -grip.z - 0.08)
		var palm := Basis(Vector3.RIGHT, 0.35) * Basis(Vector3.UP, side * PI / 2.0)
		_solve("upper_arm", "forearm", "hand", suffix, wrist, Vector3(-side * 0.5, -1, -0.5), palm)
		for finger in ["index", "middle", "ring", "pinky"]:
			for joint in ["01", "02", "03"]:
				_rotate("DEF-f_" + finger + "." + joint + suffix, Basis(Vector3.RIGHT, 0.85))
	if weight < 1.0:
		for i in original.size():
			_rig.set_bone_pose(i, original[i].interpolate_with(_rig.get_bone_pose(i), weight))


func _rotate(bone: String, rotation_basis: Basis) -> void:
	var id := _rig.find_bone(bone)
	var pose := _rig.get_bone_global_pose(id)
	pose.basis = rotation_basis * pose.basis
	_rig.set_bone_global_pose(id, pose)


## Analytic two-link IK. The pole selects the forward knee or trailing elbow.
func _solve(upper: String, lower: String, end: String, suffix: String, target: Vector3, pole: Vector3, orientation: Basis) -> void:
	var a := _rig.find_bone("DEF-" + upper + suffix)
	var b := _rig.find_bone("DEF-" + lower + suffix)
	var c := _rig.find_bone("DEF-" + end + suffix)
	var start := _rig.get_bone_global_pose(a).origin
	var l1 := _rig.get_bone_rest(b).origin.length()
	var l2 := _rig.get_bone_rest(c).origin.length()
	var axis := (target - start).normalized()
	var d := clampf(start.distance_to(target), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var joint := start + axis * along + pole.slide(axis).normalized() * sqrt(maxf(0, l1 * l1 - along * along))
	_aim(a, b, joint)
	_aim(b, c, start + axis * d)
	var tip := _rig.get_bone_global_pose(c)
	tip.basis = orientation * _rig.get_bone_global_rest(c).basis
	_rig.set_bone_global_pose(c, tip)


func _aim(bone: int, child: int, point: Vector3) -> void:
	var pose := _rig.get_bone_global_pose(bone)
	var current := _rig.get_bone_global_pose(child).origin - pose.origin
	pose.basis = Basis(Quaternion(current.normalized(), (point - pose.origin).normalized())) * pose.basis
	_rig.set_bone_global_pose(bone, pose)
