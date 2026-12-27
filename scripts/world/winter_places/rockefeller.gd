extends "res://scripts/world/winter_places/rink.gd"
## Rockefeller Lower Plaza, Rink, Prometheus and the Channel Gardens.
## The base map has continuous street grade here. The ice clears that grade
## while low terraces and the Channel Gardens steps frame the lower plaza.

const LIMESTONE := Color("#b2a598")
const GOLD := Color("#c69641")


func build() -> void:
	var ice_y := maxf(grade(Vector3(-9.0, 0.0, 18.0)),
			grade(Vector3(9.0, 0.0, -18.0))) + 0.07
	var gate := Vector2(9.0, 0.0)
	ice_surface(rounded_rect(18.0, 37.2, 2.15), ice_y, gate)
	rink_ramp(gate, Vector2.RIGHT, ice_y)
	skating(Vector2.ZERO, Vector2(7.0, 16.7), ice_y)

	var tree := grounded(-21.5, 0.0)
	tree.y = maxf(tree.y, ice_y + 1.75)
	box(tree + Vector3.DOWN * 1.08, Vector3(8.4, 2.16, 16.0), LIMESTONE, Finish.SNOW)
	solid(tree + Vector3.DOWN * 1.08, Vector3(8.4, 2.16, 16.0))
	spruce(tree + Vector3.UP * 0.12, 23.0, 6.85, 4400, true)
	star(tree + Vector3.UP * 23.1, 2.82, 70, true)
	prometheus(Vector3(-14.7, ice_y, 0.0))
	light(tree + Vector3(4.9, 3.5, 4.5), Color("#ffdbb2"), 13.0, 0.48)
	light(Vector3(-10.4, ice_y + 2.1, -1.5), Color("#ffc676"), 9.5, 0.83)

	for side: float in [-1.0, 1.0]:
		var edge := side * 20.3
		box(Vector3(-0.5, ice_y - 0.06, edge), Vector3(24.0, 0.68, 3.1), LIMESTONE, Finish.SNOW)
		solid(Vector3(-0.5, ice_y - 0.06, edge), Vector3(24.0, 0.68, 3.1))
		for i in 10:
			var x := -18.0 + i * 3.85
			pole(Vector3(x, maxf(ice_y + 0.25, grade(Vector3(x, 0.0, side * 21.35))), side * 21.35), i, side)
		for i in 7:
			var z := side * (4.3 + i * 2.7)
			box(Vector3(12.9, ice_y + 0.68, z), Vector3(1.4, 1.0, 2.64), LIMESTONE, Finish.SNOW)
			solid(Vector3(12.9, ice_y + 0.68, z), Vector3(1.4, 1.0, 2.64))
		for i in 5:
			var x := 11.7 + i * 0.75
			box(Vector3(x, ice_y - 0.18 + i * 0.085, side * 2.9),
					Vector3(0.78, 0.40, 3.0), LIMESTONE, Finish.SNOW)
			solid(Vector3(x, ice_y - 0.18 + i * 0.085, side * 2.9), Vector3(0.78, 0.40, 3.0))
		for i in 6:
			var x := 25.0 + i * 7.45
			var planter := grounded(x, 0.0)
			var y := planter.y
			if side > 0.0:
				box(Vector3(x, y + 0.14, 0.0), Vector3(6.45, 0.50, 3.45), LIMESTONE, Finish.SNOW)
				box(Vector3(x, y + 0.40, 0.0), Vector3(5.95, 0.055, 2.89), Color("#617b8b"), Finish.ICE)
				solid(Vector3(x, y + 0.14, 0.0), Vector3(6.45, 0.50, 3.45))
			angel(Vector3(x - 0.3, y + 0.46, side * 1.15), side)
			var hedge := grounded(x, side * 6.4)
			box(hedge + Vector3.UP * 0.30, Vector3(6.7, 0.58, 1.1), PINE, Finish.SNOW)
			garland(hedge + Vector3(-3.1, 0.44, -side * 0.55),
					hedge + Vector3(3.1, 0.44, -side * 0.55), 0.13, true, 0.13)
		light(Vector3(36.0, grade(Vector3(36.0, 0.0, 0.0)) + 1.4, side * 2.5),
				Color("#ffdfb3"), 11.0, 0.50)


func pole(at: Vector3, index: int, side: float) -> void:
	const FLAGS := [Color("#a94342"), Color("#294b84"), Color("#43896f"), Color("#b34d47"),
			Color("#4a83af"), Color("#d4a443"), Color("#345878"), Color("#46845b")]
	rod(at, at + Vector3.UP * 7.7, 0.105, Color("#919b9e"), Finish.SHINY)
	ball(at + Vector3.UP * 7.72, Vector3.ONE * 0.18, GOLD, Finish.SHINY)
	for j in 3:
		var color: Color = FLAGS[(index + j * 3 + (0 if side < 0.0 else 2)) % FLAGS.size()]
		box(at + Vector3(0.90, 7.31 - 0.37 * j, -side * 0.055 * j),
				Vector3(1.71, 0.38, 0.035), color if j != 1 else WHITE)


func prometheus(at: Vector3) -> void:
	var dark := Color("#484e52")
	box(at + Vector3(-0.90, 0.38, 0.0), Vector3(2.9, 0.78, 9.0), dark, Finish.SNOW)
	box(at + Vector3(0.05, 0.82, 0.0), Vector3(1.75, 0.14, 7.2), Color("#7696a9"), Finish.ICE)
	solid(at + Vector3(-0.90, 0.38, 0.0), Vector3(2.9, 0.78, 9.0))
	var center := at + Vector3(-0.4, 2.25, 0.0)
	for i in 32:
		var a := i * TAU / 32.0
		var b := (i + 1) * TAU / 32.0
		var p := center + Vector3(0.25 * sin(a), cos(a) * 1.55, sin(a) * 3.9)
		var q := center + Vector3(0.25 * sin(b), cos(b) * 1.55, sin(b) * 3.9)
		rod(p, q, 0.105, GOLD, Finish.SHINY)
		if i % 3 == 0:
			ball(p, Vector3.ONE * 0.20, GOLD, Finish.SHINY)
	var hips := center + Vector3(0.18, -0.38, -0.94)
	var chest := center + Vector3(0.42, 0.28, 0.60)
	var neck := chest + Vector3(0.1, 0.2, 0.34)
	rod(hips, chest, 0.76, GOLD, Finish.SHINY)
	ball(chest, Vector3(0.78, 0.83, 1.02), GOLD, Finish.SHINY)
	ball(neck + Vector3(0.05, 0.15, 0.24), Vector3(0.48, 0.64, 0.50), GOLD, Finish.SHINY)
	var elbow := chest + Vector3(-0.12, 0.81, 0.22)
	var hand := elbow + Vector3(-0.08, 0.12, 0.85)
	rod(chest, elbow, 0.29, GOLD, Finish.SHINY)
	rod(elbow, hand, 0.22, GOLD, Finish.SHINY)
	rod(hand, hand + Vector3(0.0, 0.38, 0.17), 0.24, Color("#ffd275"), Finish.GLOW, Form.CONE)
	var back_elbow := chest + Vector3(0.3, -0.65, 0.48)
	rod(chest, back_elbow, 0.28, GOLD, Finish.SHINY)
	rod(back_elbow, back_elbow + Vector3(0.05, -0.0, 0.76), 0.20, GOLD, Finish.SHINY)
	for s: float in [-1.0, 1.0]:
		var knee := hips + Vector3(s * 0.41, -0.05 + s * 0.25, -0.92)
		var foot := knee + Vector3(0.02, -0.12 + s * 0.33, -0.7)
		rod(hips + Vector3(s * 0.23, 0.0, 0.0), knee, 0.39, GOLD, Finish.SHINY)
		rod(knee, foot, 0.25, GOLD, Finish.SHINY)
		ball(foot + Vector3(0.0, 0.04, -0.10), Vector3(0.23, 0.25, 0.48), GOLD, Finish.SHINY)


func angel(at: Vector3, side: float) -> void:
	const WIRE := Color("#c8c7ad")
	const WARM := Color("#fff1c8")
	var shoulders := at + Vector3.UP * 1.50
	var head := at + Vector3.UP * 1.86
	for i in 13:
		var angle := i * TAU / 13.0
		var foot := at + Vector3(cos(angle), 0.02, sin(angle)) * 0.37
		rod(foot, shoulders, 0.022, WIRE)
		for j in 5:
			ball(foot.lerp(shoulders, (j + 0.5) / 5.0), Vector3.ONE * 0.036, WARM, Finish.GLOW)
	ball(head, Vector3(0.24, 0.29, 0.24), WIRE, Finish.SHINY)
	for i in 12:
		var angle := i * TAU / 12.0
		var p := head + Vector3(cos(angle) * 0.17, 0.23, sin(angle) * 0.17)
		ball(p, Vector3.ONE * 0.06, WARM, Finish.GLOW)
	for wing: float in [-1.0, 1.0]:
		var peak := shoulders + Vector3(-0.22, 0.70, wing * 0.61)
		var outer := shoulders + Vector3(-0.22, 0.06, wing * 0.82)
		rod(shoulders, peak, 0.039, WIRE)
		rod(peak, outer, 0.039, WIRE)
		rod(outer, shoulders + Vector3.DOWN * 0.45, 0.039, WIRE)
		for i in 7:
			var t := i / 6.0
			ball(peak.lerp(outer, t), Vector3.ONE * 0.053, WARM, Finish.GLOW)
			ball(outer.lerp(shoulders + Vector3.DOWN * 0.45, t), Vector3.ONE * 0.048, WARM, Finish.GLOW)
	var mouth := head + Vector3(0.10, -0.07, side * 0.08)
	var tip := mouth + Vector3(0.95, 0.20, side * 0.52)
	rod(shoulders + Vector3(0.0, -0.08, side * 0.16), mouth.lerp(tip, 0.34), 0.06, WIRE)
	rod(tip, mouth, 0.22, BRASS, Finish.SHINY, Form.CONE)
