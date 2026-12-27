class_name OnFootMode
extends HeroMode
## Walk at a city pace. Sustained effort eases back to a jog.

const WALK := 1.45
const JOG := 4.5
const SPRINT := 6.5
var stamina := 1.0


func physics_update(delta: float) -> void:
	var wish := hero.input.move.limit_length(1.0)
	var running := hero.input.sprint_held and not wish.is_zero_approx()
	stamina = clampf(stamina + delta * (-0.085 if running else 0.12), 0.0, 1.0)
	var pace := lerpf(JOG, SPRINT, smoothstep(0.0, 0.45, stamina)) if running else WALK
	var horizontal := Vector3(hero.velocity.x, 0.0, hero.velocity.z)
	var rate := 7.5
	if not hero.grounded():
		rate = 1.6
	elif wish.is_zero_approx():
		rate = 5.1 if horizontal.length() > 2.0 else 7.0
	elif running and horizontal.length() >= JOG:
		rate = 1.15 if horizontal.normalized().dot(wish) > 0.98 else 8.0
	horizontal = horizontal.move_toward(wish * pace, rate * delta)
	if horizontal.length() > 0.05:
		hero.facing = rotate_toward(hero.facing, atan2(-horizontal.x, -horizontal.z), 9.0 * delta)
	hero.velocity.x = horizontal.x
	hero.velocity.z = horizontal.z
	if hero.jump_pressed and hero.grounded():
		hero.velocity.y = sqrt(2.0 * Hero.GRAVITY * 0.45)
