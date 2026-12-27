extends "res://scripts/world/winter_places/rink.gd"
## OpenStreetMap way 136507647 projected into the NYC Heroes meter grid.
## The asymmetric curve is visible in the operator's rink map.

const OUTLINE: Array[Vector2] = [
	Vector2(-27.0, -20.8), Vector2(-26.9, -23.6), Vector2(-25.9, -26.1), Vector2(-24.3, -28.5),
	Vector2(-22.0, -30.3), Vector2(-17.9, -31.8), Vector2(-12.9, -32.8), Vector2(-8.0, -33.2),
	Vector2(-0.6, -32.8), Vector2(4.8, -32.0), Vector2(9.7, -30.8), Vector2(16.2, -28.5),
	Vector2(23.4, -25.1), Vector2(26.7, -23.0), Vector2(29.6, -20.7), Vector2(31.2, -18.6),
	Vector2(32.1, -15.8), Vector2(31.7, -12.9), Vector2(30.4, -9.0), Vector2(23.1, 13.2),
	Vector2(17.7, 27.7), Vector2(15.2, 31.3), Vector2(13.2, 33.0), Vector2(11.0, 34.1),
	Vector2(8.3, 35.2), Vector2(5.5, 35.5), Vector2(0.4, 34.5), Vector2(-2.9, 32.0),
	Vector2(-6.2, 28.7), Vector2(-10.3, 23.4), Vector2(-14.5, 17.0), Vector2(-18.7, 8.3),
	Vector2(-22.4, -0.3), Vector2(-25.0, -9.2), Vector2(-26.2, -15.7),
]


func build() -> void:
	var height := 0.0
	for pt in OUTLINE:
		height = maxf(height, grade(Vector3(pt.x, 0.0, pt.y), 4.0))
	var gate := OUTLINE[5].lerp(OUTLINE[6], 0.5)
	ice_surface(PackedVector2Array(OUTLINE), height + 0.045, gate)
	rink_ramp(gate, Vector2(-0.1, -1.0).normalized(), height + 0.045)
	skating(Vector2(2.3, -2.3), Vector2(21.1, 29.0), height + 0.045)
	for i in 4:
		var fence_index := 3 + i * 7
		var p := OUTLINE[fence_index]
		var pos := grounded(p.x * 1.19, p.y * 1.19)
		rod(pos, pos + Vector3.UP * 6.2, 0.13, Color("#334140"))
		box(pos + Vector3.UP * 6.12, Vector3(0.88, 0.18, 0.42), Color("#cedcef"), Finish.WINDOW)
		light(pos + Vector3.UP * 5.8, Color("#d5e4ff"), 24.0, 0.74)
	for i in 9:
		var at := grounded(-29.0 + i * 5.8, -36.0 + cos(i * 0.34) * -2.4)
		box(at + Vector3.UP * 0.42, Vector3(4.1, 0.13, 0.45), TIMBER, Finish.SNOW)
		for dx: float in [-1.5, 1.5]:
			box(at + Vector3(dx, 0.2, 0.0), Vector3(0.23, 0.4, 0.38), STONE)
		solid(at + Vector3.UP * 0.24, Vector3(4.1, 0.50, 0.47))
