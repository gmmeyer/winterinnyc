extends Node
## Headless movement on a measured 15 cm curb and a long straight pavement.
## Run with godot --headless --path . res://tests/walker_test.tscn

var hero: Hero
var failed := 0


func _ready() -> void:
	_ground(Vector3(0, -0.5, 0), Vector3(100, 1, 300))
	_ground(Vector3(0, 0.075, -62), Vector3(12, 0.15, 120))
	hero = preload("res://scenes/hero/hero.tscn").instantiate()
	add_child(hero)
	hero.frozen = false
	await _ticks(10)
	_check(hero.grounded(), "grounded")
	_check(hero.find_children("*", "HeroMode", false, false).size() == 2, "only two movement modes")
	for action in ["attack", "web", "fly_toggle", "coop_menu"]:
		_check(not InputMap.has_action(action), "removed " + action)
	hero.input.move = Vector3.FORWARD
	await _ticks(115)
	_check(absf(hero.horizontal_speed() - 1.45) < 0.02, "walking speed")
	_check(absf(hero.position.y - 0.15) < 0.015 and hero.position.z < -2.4, "curb climbed")
	hero.input.jump_held = true
	var peak := 0.0
	for i in 60:
		await _ticks(1)
		peak = maxf(peak, hero.position.y - 0.15)
	_check(peak > 0.4 and peak < 0.51 and hero.grounded(), "one small hop while held")
	hero.input.sprint_held = true
	await _ticks(40)
	_check(hero.horizontal_speed() > 4.4 and hero.horizontal_speed() < 5.0, "jog before sprint")
	await _ticks(140)
	_check(is_equal_approx(hero.horizontal_speed(), 6.5), "sprint")
	await _ticks(630)
	_check(absf(hero.horizontal_speed() - 4.5) < 0.03, "tired jog")
	hero.input.clear()
	await _ticks(65)
	_check(hero.horizontal_speed() < 0.01, "stopped")
	get_tree().quit(1 if failed else 0)


func _ground(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	body.position = at
	add_child(body)


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _check(ok: bool, what: String) -> void:
	print("ok " if ok else "FAILED ", what)
	if not ok:
		failed += 1
