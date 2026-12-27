extends "res://scripts/world/winter_places/kit.gd"
## Locate the marble heads in the streamed NYPL landmark. A tile without the
## lion sculpture has no crown at this elevation and gets no decoration.

func build() -> void:
	for side: float in [-1.0, 1.0]:
		var points := PackedVector3Array()
		var highest := 2.05
		for i in range(-13, 14):
			for j in range(-11, 12):
				var x := i * 0.31
				var z := side * 16.0 + j * 0.31
				var target := Vector3(x, 0.0, z)
				target.y = grade(target, 3.7)
				if target.y > highest + 0.055:
					highest = target.y
					points.clear()
				if absf(target.y - highest) <= 0.055:
					points.append(target)
		if points.size() < 3:
			continue
		var middle := Vector3.ZERO
		for point in points:
			middle += point
		middle /= points.size()
		wreath(middle + Vector3(0.30, -0.61, 0.0), 0.66)
