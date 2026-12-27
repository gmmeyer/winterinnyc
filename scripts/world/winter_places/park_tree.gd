extends "res://scripts/world/winter_places/kit.gd"
## Washington Square Association's tree and the Madison Square Park
## Conservancy's Tree of Light at the Northern Reflecting Pool.

var washington := false


func build() -> void:
	var height := 13.7 if washington else 12.8
	var base := Vector3.UP * 0.12
	if not washington:
		add_shape(Form.CYLINDER, Vector3.UP * 0.17, Vector3(5.6, 0.35, 5.6), STONE, Finish.SNOW)
		base.y = 0.34
	spruce(base, height, height * 0.25, 1430 if washington else 1090, washington)
	star(base + Vector3.UP * height, 0.96, 5, washington)
	for side: float in [-1.0, 1.0]:
		light(Vector3(side * 4.0, 1.7, 2.0), BULB, 11.0, 0.43)
