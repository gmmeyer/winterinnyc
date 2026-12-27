extends "res://scripts/world/winter_places/rink.gd"
## Bryant Park Corporation's Rink Operations RFP: 170 by 100 feet.
## Winter Village's glass jewel boxes sit back on the park's bordering allées.

func build() -> void:
	var height := grade(Vector3(26.0, 0.0, 15.0)) + 0.10
	var gate := Vector2(15.0, -15.24)
	ice_surface(rounded_rect(51.82, 30.48, 3.1), height, gate)
	rink_ramp(gate, Vector2.UP, height)
	skating(Vector2.ZERO, Vector2(23.8, 13.6), height)

	var tree := grounded(34.8, 0.0)
	box(tree + Vector3.UP * 0.14, Vector3(4.2, 0.27, 4.2), TIMBER, Finish.SNOW)
	spruce(tree + Vector3.UP * 0.25, 13.7, 3.65, 1600)
	for i in 38:
		var t := rng.randf_range(0.15, 0.91)
		var angle := i * 2.39996
		var reach := 3.4 * pow(1.0 - t, 0.83)
		ball(tree + Vector3(cos(angle) * reach, t * 13.7, sin(angle) * reach),
				Vector3.ONE * 0.29, RED if i % 3 == 0 else BRASS, Finish.SHINY)
	star(tree + Vector3.UP * 13.95, 0.93, 5)

	for side: float in [-1.0, 1.0]:
		for i in 13:
			if i in [4, 8]:
				continue
			var x := -41.0 + 6.7 * i
			var z := side * 25.4
			var at := grounded(x, z)
			booth(at, PI if side > 0.0 else 0.0, i, true)
			if i % 5 == 0:
				light(at + Vector3(0.0, 2.0, -side * 1.3), BULB, 9.2, 0.64)
		for i in 4:
			var z := side * (5.5 + i * 4.4)
			var at := grounded(-38.9, z)
			booth(at, PI * 0.5, i + 5, true)
		light(Vector3(side * 20.0, height + 2.1, side * 11.6), Color("#d9e9ff"), 22.0, 0.5)
