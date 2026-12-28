class_name MissionTracker
extends CanvasLayer
## يتابع المهمة الحالية ويمنح المكافأة ويعرضها أثناء اللعب.

var player: PlayerController
var _label: Label
var _timer := 0.0
var _last_kills := 0
var _last_heads := 0
var _last_pos := Vector3.ZERO
var _drive := 0.0
var _collapsed: bool = false

func _ready() -> void:
	layer = 9
	add_to_group("mission_tracker")
	_last_kills = GameState.match_kills
	_last_heads = GameState.total_headshots
	_last_pos = player.global_position
	_label = UITheme.make_label("", 15, Color.WHITE)
	_label.position = Vector2(10, 172)
	_label.mouse_filter = Control.MOUSE_FILTER_STOP
	_label.gui_input.connect(_on_label_input)
	_label.add_theme_constant_override("outline_size", 5)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_stylebox_override("normal", UITheme.make_panel_style(Color(0.05, 0.07, 0.11, 0.65)))
	add_child(_label)
	GameState.match_ended.connect(_on_match_ended)
	# مكافأة دائمة: 50$ عند بداية الجولة عن كل مهمة منجزة
	GameState.add_money(50 * mini(Progress.mission_index(), 20), "مكافأة المهام")

func _exit_tree() -> void:
	Progress.flush()

func _on_match_ended(_winner: String) -> void:
	_evaluate_now.call_deferred()

func _evaluate_now() -> void:
	_timer = 0.0
	_process(0.0)
	Progress.flush()

# لمسة تطوي نص المهمة أو تفتحه
func _on_label_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		_collapsed = not _collapsed
		_timer = 0.0
		_label.reset_size.call_deferred()

func add_airdrop() -> void:
	if Missions.current()["type"] == "airdrop":
		Progress.set_mission_count(Progress.mission_count() + 1)

func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.3
	var kills := GameState.match_kills - _last_kills
	var heads := GameState.total_headshots - _last_heads
	_last_kills = GameState.match_kills
	_last_heads = GameState.total_headshots
	var moved := player.global_position.distance_to(_last_pos)
	_last_pos = player.global_position

	var m := Missions.current()
	var count := Progress.mission_count()
	match str(m["type"]):
		"kills":
			count += maxi(0, kills)
		"headshots":
			count += maxi(0, heads)
		"drive":
			# نتجاهل القفزات الكبيرة (سفر سريع أو إعادة إحياء)
			if player.current_vehicle != null and moved < 30.0:
				_drive += moved
				if _drive >= 5.0:
					count += int(_drive)
					_drive -= int(_drive)
		"visit":
			for h in get_tree().get_nodes_in_group("city_hall"):
				if player.global_position.distance_to((h as Node3D).global_position) < 30.0:
					count = Progress.mark_seen((h.get_meta("city") as City).city_id)
		"roof":
			for n in get_tree().get_nodes_in_group("enterable"):
				var b := n as EnterableBuilding
				var local := b.to_local(player.global_position)
				if absf(local.x) < 7.0 and absf(local.z) < 7.0 and local.y > b.floors * EnterableBuilding.FLOOR_H - 0.4:
					count = Progress.mark_seen(str(Vector3i(b.global_position)))
		"develop":
			count = Progress.city_level("north") + Progress.city_level("east") + Progress.city_level("west")

	var goal := int(m["goal"])
	if count >= goal:
		Progress.complete_mission()
		GameState.add_money(int(m["reward"]), "اكتملت المهمة")
		AudioManager.play("ui_click")
		return
	if count != Progress.mission_count():
		Progress.set_mission_count(count)
	if _collapsed:
		_label.text = "المهمة %d/%d  ▸" % [count, goal]
	else:
		_label.text = "المهمة %d: %s\n%d / %d  —  المكافأة $%d" % [Progress.mission_index() + 1, m["text"], count, goal, m["reward"]]
