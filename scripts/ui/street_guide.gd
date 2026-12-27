class_name StreetGuide
## Street signs have atlas IDs, not house numbers. Supplement them with
## local destinations and coordinate input so travel never needs a server.

const PLACES := {
	"rockefeller center": Vector3(598, 0, -71.5),
	"30 rockefeller plaza": Vector3(598, 0, -71.5),
	"bryant park": Vector3(165, 0, 471.5),
	"wollman rink": Vector3(929, 0, -1083),
	"washington square park": Vector3(-984.6, 0, 2985),
	"union square": Vector3(-432, 0, 2539),
	"madison square park": Vector3(-191, 0, 1710.5),
	"columbus circle": Vector3(375, 0, -1160),
	"times square": Vector3.ZERO,
	"central park": Vector3(600, 0, -1200),
	"flatiron building": Vector3(-282, 0, 1672),
	"empire state building": Vector3(-13.175, 0, 1061.519),
	"350 5th ave": Vector3(-13.175, 0, 1061.519),
	"350 fifth avenue": Vector3(-13.175, 0, 1061.519),
}
static var _names := PackedStringArray()


static func street(uv: Vector2) -> String:
	if _names.is_empty():
		_names = FileAccess.get_file_as_string("res://assets/signs/street_names.txt").split("\n")
	var index := (roundi(uv.x) >> 2) * 1024 + roundi(uv.y)
	return _names[index].get_slice("\t", 0) if index >= 0 and index < _names.size() else ""


static func lookup(text: String, city: CityStreamer) -> Vector3:
	var pair := text.to_lower().split(",")
	var name := pair[0].strip_edges()
	if pair.size() == 2 and name.is_valid_float() and pair[1].strip_edges().is_valid_float():
		return Geo.to_world(name.to_float(), pair[1].strip_edges().to_float())
	if PLACES.has(name):
		return PLACES[name]
	if not city or not is_instance_valid(WorldOrigin.focus) or name.is_empty():
		return Vector3.INF
	var center := WorldOrigin.to_world(WorldOrigin.focus.global_position)
	var streets := name.replace(" and ", "&").split("&")
	var first := _normalize(streets[0])
	var second := _normalize(streets[1]) if streets.size() == 2 else ""
	var matches := PackedVector3Array()
	var crosses := PackedVector3Array()
	for sign in city.props_near(CityTileDecoder.PROP_STREET_SIGN, center, 1000.0):
		var label := street(sign.uv).to_lower()
		if label == first:
			matches.append(sign.at)
		elif label == second:
			crosses.append(sign.at)
	var nearest := Vector3.INF
	for point in matches:
		if center.distance_squared_to(point) >= center.distance_squared_to(nearest):
			continue
		if second.is_empty():
			nearest = point
		else:
			for cross in crosses:
				if point.distance_squared_to(cross) < 28.0 * 28.0:
					nearest = point
					break
	return nearest


static func _normalize(text: String) -> String:
	var name := text.strip_edges().replace(".", "").replace(" avenue", " ave")
	if name.ends_with(" ave"):
		name = name.trim_suffix("e")
	name = name.replace("street", "st").replace("west ", "w ").replace("east ", "e ")
	for suffix in ["th", "nd", "rd", "st"]:
		for word in name.split(" "):
			if word.ends_with(suffix) and word.trim_suffix(suffix).is_valid_int():
				name = name.replace(word, word.trim_suffix(suffix))
	return name
