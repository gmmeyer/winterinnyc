extends "res://scripts/world/winter_places/kit.gd"
## Holiday stalls along the south plaza on East 14th Street, with aisles
## entering from both Broadway and Union Square East.

func build() -> void:
	for j in 5:
		for i in range(2 if j == 0 else 0, 15 - (2 if j == 4 else 0)):
			if i in [5, 11] or (j == 2 and i in [0, 1, 2]):
				continue
			var at := grounded((i - 7) * 3.15 + j * 1.2, (j - 2) * 5.05)
			booth(at, PI if j % 2 == 0 else 0.0, j * 13 + i, false)
			if i == 4 or i == 12:
				if j in [0, 2, 4]:
					light(at + Vector3(0.0, 2.5, -1.4 if j % 2 == 0 else 1.4), BULB, 9.0, 0.72)
	for i in 5:
		var a := grounded(-11.4, (i - 2) * 4.95) + Vector3.UP * 3.35
		var b := grounded(8.4, (i - 2) * 4.95) + Vector3.UP * 3.35
		rod(a, a - Vector3.UP * 3.35, 0.07, TIMBER)
		rod(b, b - Vector3.UP * 3.35, 0.07, TIMBER)
		garland(a, b, 0.45, true, 0.10)
