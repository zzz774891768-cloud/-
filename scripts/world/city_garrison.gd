class_name CityGarrison
extends Node
## يُنشئ روبوتات المدينة عند اقتراب اللاعب ويزيلها عند ابتعاده (للأداء).
## في التجوّل الحر تكون دوريات صديقة، وفي الأطوار الأخرى أعداء.

var city: City
var player: PlayerController
var _bots: Array[BotAI] = []
var _timer := 0.0

func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 1.0
	var d := player.global_position.distance_to(city.global_position)
	if d < 140.0 and _bots.is_empty():
		_spawn()
	elif d > 210.0 and not _bots.is_empty():
		for b in _bots:
			if is_instance_valid(b):
				b.queue_free()
		_bots.clear()

func _spawn() -> void:
	var enemy := player.team
	for other in GameState.get_active_teams():
		if other != player.team:
			enemy = other
			break
	var count := 3 + Progress.city_level(city.city_id)
	if GameState.game_mode == GameState.GameMode.FREE_ROAM:
		# حراس من فريقك يدافعون ضد مغيرين
		for i in range(count):
			_add_bot(player.team, "حارس %d" % (i + 1), Vector3(-6.0 + i * 2.0, 0.3, -6.0))
		for i in range(count - 1):
			_add_bot(enemy, "مغير %d" % (i + 1), Vector3(-6.0 + i * 2.5, 0.3, -74.0))
	else:
		for i in range(count):
			_add_bot(enemy, "حارس %d" % (i + 1), Vector3(-6.0 + i * 2.0, 0.3, -6.0))

func _add_bot(team_id: String, title: String, offset: Vector3) -> void:
	var b := BotAI.new()
	b.team = team_id
	b.display_name = title
	b.home = city.global_position
	b.city = city
	b.position = city.global_position + offset
	get_parent().add_child(b)
	_bots.append(b)
