class_name GameHud
extends Control
## A small street and clock caption. Hide it for free-camera and photo runs.

@export var hero: Hero
@export var city: CityStreamer
@onready var clock: TimeOfDay = $"../../TimeOfDay"
var _location := Label.new()
var _hint := Label.new()
var _prompt := Label.new()
var _elapsed := 0.0
var _refresh := 0.0


func _ready() -> void:
	for label: Label in [_location, _hint, _prompt]:
		add_child(label)
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.set_anchors_preset(PRESET_BOTTOM_LEFT)
		label.add_theme_constant_override("outline_size", 5)
		label.add_theme_color_override("font_outline_color", Color(0.03, 0.06, 0.09, 0.7))
		label.add_theme_font_size_override("font_size", 16 if label == _location else 14)
	_location.position = Vector2(25, size.y - 47)
	_prompt.position = Vector2(25, size.y - 79)
	_prompt.modulate = Color("bce5ff")
	_hint.position = Vector2(25, size.y - 108)


func _process(delta: float) -> void:
	visible = not hero.frozen and not LaunchOptions.has("screenshot") and not $"../../FreeCamera".current
	if not visible:
		return
	_elapsed += delta
	_hint.modulate.a = 1.0 - smoothstep(11.0, 12.0, _elapsed)
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 0.25
	var here := hero.world_position()
	var signs := city.props_near(CityTileDecoder.PROP_STREET_SIGN, here, 120.0)
	signs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return here.distance_squared_to(a.at) < here.distance_squared_to(b.at))
	var names := PackedStringArray()
	for sign in signs:
		if signs[0].at.distance_squared_to(sign.at) > 28.0 * 28.0:
			break
		var street := StreetGuide.street(sign.uv)
		if not street.is_empty() and street not in names:
			names.append(street)
		if names.size() == 2:
			break
	_location.text = ("  /  ".join(names) + "     ·     " if not names.is_empty() else "") + clock.clock_text()
	_hint.text = "WASD  Walk    Shift  Run    B  Bike    O  Options"
	if hero.mode == hero.bike:
		_hint.text = "W  Pedal    S  Brake    R  Bell    V  View"
		_prompt.text = "E   Dismount"
	elif hero.bike.near_bike():
		_prompt.text = "E   Ride your bike"
	elif hero.bike.near_dock():
		_prompt.text = "E   Take a Citi Bike"
	else:
		_prompt.text = ""
