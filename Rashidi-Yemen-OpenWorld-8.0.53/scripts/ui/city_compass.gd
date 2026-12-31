class_name CityCompass
extends CanvasLayer
## سهم ومسافة إلى أقرب مدينة.

const ARROWS := ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]
var player: PlayerController
var _label: Label
var _timer := 0.0

func _ready() -> void:
	layer = 9
	_label = UITheme.make_label("", 16, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_label.anchor_left = 0.3
	_label.anchor_right = 0.7
	_label.offset_top = 88
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_constant_override("outline_size", 5)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_label)

func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.15
	var best: City = null
	var dist := INF
	for h in get_tree().get_nodes_in_group("city_hall"):
		var d := player.global_position.distance_to((h as Node3D).global_position)
		if d < dist:
			dist = d
			best = h.get_meta("city") as City
	var target_name := ""
	var target := Vector3.ZERO
	var map := get_tree().get_first_node_in_group("map_screen") as MapScreen
	if map and map.has_waypoint:
		target = map.waypoint
		target_name = "وجهتك"
		dist = Vector2(target.x - player.global_position.x, target.z - player.global_position.z).length()
	elif best != null:
		target = best.global_position
		target_name = best.city_name
	else:
		return
	var local := player.to_local(target)
	var angle := atan2(local.x, -local.z)
	var idx := posmod(roundi(angle / (TAU / 8.0)), 8)
	_label.text = "%s  %s  %d م" % [ARROWS[idx], target_name, int(dist)]
