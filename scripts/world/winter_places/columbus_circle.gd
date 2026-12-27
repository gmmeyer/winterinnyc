extends "res://scripts/world/winter_places/kit.gd"
## Merchants' Gate, following the curve of Columbus Circle into Central Park.

func build() -> void:
	for row in 4:
		for i in range(0 if row < 2 else 1, 8 - row):
			var x := (i - 3.5) * 3.19 + row * 3.5
			var z := row * 5.6 + x * x * 0.013 - 10.0
			var at := grounded(x, z)
			var yaw := atan2(-0.026 * x, 1.0)
			if row % 2 == 0:
				yaw += PI
			booth(at, yaw, row * 8 + i, false)
			if i == 2 and row < 3:
				light(at + Vector3.UP * 2.8, BULB, 9.5, 0.85)
	for side: float in [-1.0, 1.0]:
		var at := grounded(side * 7.7, -15.3)
		spruce(at, 3.6, 0.93, 92)
