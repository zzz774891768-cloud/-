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
	_label.offset_top = 62
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_constant_override("outline_size", 5)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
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
	if best == null:
		return
	var local := player.to_local(best.global_position)
	var angle := atan2(local.x, -local.z)
	var idx := posmod(roundi(angle / (TAU / 8.0)), 8)
	_label.text = "%s  %s  %d م" % [ARROWS[idx], best.city_name, int(dist)]
