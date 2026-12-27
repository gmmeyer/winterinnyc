extends Node

## The default scene starts the normal game. The optional ground probe prints a
## neighborhood grid around each seasonal site for adjusting eye-level views.
func _ready() -> void:
	if LaunchOptions.has("winter_ground_probe"):
		_probe.call_deferred()


func _probe() -> void:
	var city := get_node("../City") as CityStreamer
	var camera := get_node("../FreeCamera") as Camera3D
	camera.make_current()
	for site: Vector2 in [Vector2(600, -74), Vector2(165, 472), Vector2(929, -1083),
			Vector2(-979, 2980), Vector2(-436, 2533), Vector2(-191, 1710),
			Vector2(378, -1152), Vector2(1454, -1728), Vector2(1617, -2098),
			Vector2(784, -479), Vector2(325, 555)]:
		camera.global_position = WorldOrigin.to_local(Vector3(site.x, 25.0, site.y))
		await get_tree().create_timer(2.5).timeout
		await get_tree().physics_frame
		print("site ", site)
		for j in range(-3, 4):
			var row := PackedStringArray()
			for i in range(-3, 4):
				var point := site + Vector2(i, j) * 10
				row.append("%.2f" % city.ground_height_at(Vector3(point.x, 40.0, point.y), 0.0))
			print(" ".join(row))
	get_tree().quit()
