extends Node

signal scores_changed(blue_score: int, red_score: int)
signal team_scores_changed(scores: Dictionary)
signal match_time_changed(seconds_left: int)
signal match_ended(winner_team: String)
signal kill_feed_added(text: String)
signal objective_changed(text: String)
signal noise_emitted(pos: Vector3, radius: float, team: String)
signal settings_changed()
signal money_changed(new_money: int, delta: int, reason: String)
signal toast_requested(message: String, color: Color)
signal weapon_unlocked(weapon_idx: int)

const SAVE_PATH := "user://iron_squad_save.cfg"
const ALL_TEAMS: Array[String] = ["blue", "red", "green", "yellow"]

enum GameMode {
	TDM = 0,
	DOMINATION = 1,
	BOMB = 2,
	ZOMBIE = 3,
	FREE_ROAM = 4
}

var player_name: String = "مقاتل"
var player_team: String = "blue"
var team_count: int = 2 # 2, 3, or 4 independent squads
var game_mode: int = GameMode.FREE_ROAM
var selected_map: int = 0 # ثابت: عالم اليمن المفتوح الموحد في كل أطوار اللعب.
var time_of_day: int = 0 # 0=نهار, 1=غروب, 2=ليل تكتيكي
var weather: int = 0 # 0=صافي, 1=عاصفة رملية, 2=ضباب كثيف, 3=مطر تكتيكي
var graphics_quality: int = 1 # 0=أداء سلس, 1=متوازن, 2=عالي واقعي
var selected_skin: int = 0 # 0=SWAT, 1=Soldier, 2=Fitness
var difficulty: int = 1 # 0=سهل, 1=متوسط, 2=صعب
var look_sensitivity: float = 0.0045
var fov: float = 74.0
var master_volume_db: float = 0.0
var button_opacity: float = 0.88
var sfx_enabled: bool = true
var vibration_enabled: bool = true
var civilians_enabled: bool = true # false: شوارع فاضية، أنت والأعداء فقط
var auto_reload: bool = true
var auto_fire: bool = true
var aim_assist: bool = true
var show_fps: bool = false
var vehicle_steering_mode: int = 0 # 0=أزرار ◀ ▶, 1=السكان الدائري
var vehicle_camera_mode: int = 0 # 0=خارجي (كاميرا خلفية), 1=داخلي (قمرة القيادة)
var is_multiplayer: bool = false
var multiplayer_city_levels: Dictionary = {} # مستويات المدن المعتمدة من المضيف لهذه الجلسة فقط
var multiplayer_world_seed: int = 0 # بذرة توليد العالم المشتركة لهذه المباراة فقط
var selected_weapon_idx: int = 0

# Live match state
var blue_score: int = 0
var red_score: int = 0
var team_scores: Dictionary = {"blue": 0, "red": 0, "green": 0, "yellow": 0}
var target_score: int = 30
var match_duration: int = 300
var time_left: int = 300
var match_active: bool = false
var last_winner: String = ""
var zombies_killed: int = 0
var zombie_wave: int = 1
var zombie_alive: int = 0
var match_kills: int = 0
var match_deaths: int = 0
var match_headshots: int = 0
var match_stealth_kills: int = 0
var bomb_state: String = "idle"
var bomb_team: String = ""
var bomb_time_left: float = 0.0
var money: int = 600
var owned_weapons: Array[int] = [4]

# Persistent career stats
var total_kills: int = 0
var total_deaths: int = 0
var total_wins: int = 0
var total_headshots: int = 0

func _ready() -> void:
	load_settings()

func get_active_teams() -> Array[String]:
	var count := clampi(team_count, 2, 4)
	var out: Array[String] = []
	for i in range(count):
		out.append(ALL_TEAMS[i])
	return out

func ensure_valid_player_team() -> void:
	var active := get_active_teams()
	if not active.has(player_team):
		player_team = active[0]

func get_team_name(t: String) -> String:
	match t:
		"blue": return "النخبة"
		"red": return "الاقتحام"
		"green": return "الصقور"
		"yellow": return "الذئاب"
		"zombie": return "الزومبي"
		_: return "محايد"

func get_team_full_name(t: String) -> String:
	match t:
		"blue": return "قوات النخبة (أزرق)"
		"red": return "فرقة الاقتحام (أحمر)"
		"green": return "فرقة الصقور (أخضر)"
		"yellow": return "فرقة الذئاب (أصفر)"
		_: return t

func get_team_color(t: String) -> Color:
	match t:
		"blue": return Color(0.30, 0.72, 1.0)
		"red": return Color(1.0, 0.36, 0.32)
		"green": return Color(0.28, 0.90, 0.48)
		"yellow": return Color(0.98, 0.80, 0.24)
		"zombie": return Color(0.45, 0.95, 0.32)
		_: return Color(0.75, 0.78, 0.84)

func get_team_score(t: String) -> int:
	return int(team_scores.get(t, 0))

func get_sorted_standings() -> Array:
	var list: Array = []
	for t in get_active_teams():
		list.append({"team": t, "name": get_team_name(t), "score": get_team_score(t), "color": get_team_color(t)})
	list.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
	return list

func get_leading_team() -> String:
	var standings := get_sorted_standings()
	if standings.size() > 0:
		return str(standings[0]["team"])
	return "blue"

func emit_noise(pos: Vector3, radius: float, team: String) -> void:
	noise_emitted.emit(pos, radius, team)

func reset_match() -> void:
	if get_tree():
		get_tree().paused = false
	ensure_valid_player_team()
	blue_score = 0
	red_score = 0
	team_scores = {"blue": 0, "red": 0, "green": 0, "yellow": 0}
	zombies_killed = 0
	zombie_wave = 1
	zombie_alive = 0
	match_kills = 0
	match_deaths = 0
	match_headshots = 0
	match_stealth_kills = 0
	bomb_state = "idle"
	bomb_team = ""
	bomb_time_left = 0.0
	money = 600
	owned_weapons.clear()
	owned_weapons.append(4) # pistol is always owned at start
	time_left = match_duration
	match_active = true
	last_winner = ""
	scores_changed.emit(blue_score, red_score)
	team_scores_changed.emit(team_scores.duplicate())
	match_time_changed.emit(time_left)
	objective_changed.emit("")
	money_changed.emit(money, 0, "")

func add_kill(killer_team: String, killer_name: String, victim_name: String) -> void:
	if not match_active:
		return
	if team_scores.has(killer_team):
		team_scores[killer_team] = int(team_scores[killer_team]) + 1
	blue_score = int(team_scores.get("blue", 0))
	red_score = int(team_scores.get("red", 0))
	scores_changed.emit(blue_score, red_score)
	team_scores_changed.emit(team_scores.duplicate())
	kill_feed_added.emit("%s ← %s" % [victim_name, killer_name])
	if game_mode == GameMode.TDM and team_scores.has(killer_team):
		if int(team_scores[killer_team]) >= target_score:
			end_match(killer_team)

func add_zone_point(team: String) -> void:
	if not match_active or game_mode != GameMode.DOMINATION:
		return
	if team_scores.has(team):
		team_scores[team] = int(team_scores[team]) + 1
	blue_score = int(team_scores.get("blue", 0))
	red_score = int(team_scores.get("red", 0))
	scores_changed.emit(blue_score, red_score)
	team_scores_changed.emit(team_scores.duplicate())
	if team_scores.has(team) and int(team_scores[team]) >= 100:
		end_match(team)

func end_match(winner: String) -> void:
	# العالم المفتوح لا ينتهي بسبب قتل أو نتيجة أو مؤقت؛ يبقى متاحاً حتى يخرج اللاعب.
	if game_mode == GameMode.FREE_ROAM:
		match_active = true
		last_winner = ""
		return
	if not match_active:
		return
	match_active = false
	last_winner = winner
	if winner == player_team or (game_mode == GameMode.ZOMBIE and winner == "survival"):
		total_wins += 1
	save_settings()
	match_ended.emit(winner)

func apply_authoritative_network_state(state: Dictionary) -> void:
	# لا تُقبل الحالة إلا داخل جلسة LAN؛ العميل لا يحسب النقاط أو الوقت محلياً.
	if not is_multiplayer or state.is_empty():
		return
	if state.has("scores") and state["scores"] is Dictionary:
		var incoming: Dictionary = state["scores"]
		var clean_scores := {"blue": 0, "red": 0, "green": 0, "yellow": 0}
		for team_name in clean_scores.keys():
			clean_scores[team_name] = clampi(int(incoming.get(team_name, 0)), 0, 1000000)
		team_scores = clean_scores
		blue_score = int(team_scores.get("blue", 0))
		red_score = int(team_scores.get("red", 0))
		scores_changed.emit(blue_score, red_score)
		team_scores_changed.emit(team_scores.duplicate(true))
	if state.has("time_left"):
		var new_time := clampi(int(state["time_left"]), 0, 86400)
		if new_time != time_left:
			time_left = new_time
			match_time_changed.emit(time_left)
	if state.has("bomb_state"):
		var incoming_bomb_state := str(state["bomb_state"])
		if incoming_bomb_state in ["idle", "armed", "planted", "defused", "exploded"]:
			bomb_state = incoming_bomb_state
	if state.has("bomb_team"):
		var incoming_bomb_team := str(state["bomb_team"])
		bomb_team = incoming_bomb_team if incoming_bomb_team == "" or get_active_teams().has(incoming_bomb_team) else ""
	if state.has("bomb_time_left"):
		bomb_time_left = clampf(float(state["bomb_time_left"]), 0.0, 600.0)
	if state.has("zombies_killed"):
		zombies_killed = clampi(int(state["zombies_killed"]), 0, 1000000)
	if state.has("zombie_wave"):
		zombie_wave = clampi(int(state["zombie_wave"]), 1, 10000)
	if state.has("zombie_alive"):
		zombie_alive = clampi(int(state["zombie_alive"]), 0, 1000)
	if state.has("active"):
		var host_active := bool(state["active"])
		if host_active:
			last_winner = ""
			match_active = true
		elif match_active:
			var winner := str(state.get("winner", ""))
			if winner.is_empty():
				winner = "survival" if game_mode == GameMode.ZOMBIE else get_leading_team()
			end_match(winner)

func reset_stats() -> void:
	total_kills = 0
	total_deaths = 0
	total_wins = 0
	total_headshots = 0
	save_settings()

func get_rank_name() -> String:
	if total_kills >= 250: return "قائد النخبة"
	if total_kills >= 150: return "نقيب"
	if total_kills >= 90: return "ملازم"
	if total_kills >= 50: return "رقيب"
	if total_kills >= 25: return "عريف"
	if total_kills >= 10: return "جندي أول"
	return "مجند"

func get_kd_ratio() -> String:
	var kd: float = float(total_kills) / float(maxi(1, total_deaths))
	return "%.2f" % kd

func get_mode_name(mode_id: int) -> String:
	match mode_id:
		GameMode.TDM: return "معركة الفرق"
		GameMode.DOMINATION: return "السيطرة على المناطق"
		GameMode.BOMB: return "مهمة القنبلة"
		GameMode.ZOMBIE: return "صمود الزومبي"
		GameMode.FREE_ROAM: return "تجوّل حر وسيارات"
		_: return "معركة الفرق"

func get_map_name(_map_id: int) -> String:
	return "اليمن الكامل — عالم اللعب الموحد"

func get_time_name(t: int) -> String:
	match t:
		1: return "غروب ذهبي"
		2: return "ليل تكتيكي"
		_: return "نهار صحراوي"

func get_weather_name(w: int) -> String:
	match w:
		1: return "عاصفة رملية"
		2: return "ضباب كثيف"
		3: return "مطر تكتيكي"
		_: return "صافي"

func get_quality_name(q: int) -> String:
	match q:
		0: return "سلس (أداء)"
		2: return "عالي (واقعي)"
		_: return "متوازن"

func get_skin_name(s: int) -> String:
	match s:
		1: return "مقاتل الاقتحام"
		2: return "مقاتل البقاء"
		_: return "قوات النخبة SWAT"

func get_difficulty_name(diff: int) -> String:
	match diff:
		0: return "سهل"
		2: return "صعب"
		_: return "متوسط"

var _last_vibrate_ms: int = 0

func vibrate(ms: int = 35) -> void:
	# الاهتزاز المتتالي مع كل طلقة يرهق بعض الأجهزة القديمة
	var now: int = Time.get_ticks_msec()
	if vibration_enabled and now - _last_vibrate_ms >= 120:
		_last_vibrate_ms = now
		Input.vibrate_handheld(ms)

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "name", player_name)
	cfg.set_value("profile", "team", player_team)
	cfg.set_value("profile", "team_count", clampi(team_count, 2, 4))
	cfg.set_value("profile", "mode", game_mode)
	cfg.set_value("profile", "map", selected_map)
	cfg.set_value("profile", "time_of_day", time_of_day)
	cfg.set_value("profile", "weather", weather)
	cfg.set_value("profile", "graphics", graphics_quality)
	cfg.set_value("profile", "difficulty", difficulty)
	cfg.set_value("profile", "weapon", selected_weapon_idx)
	cfg.set_value("profile", "duration", match_duration)
	cfg.set_value("profile", "target_score", target_score)
	cfg.set_value("profile", "sensitivity", clampf(look_sensitivity, 0.0015, 0.012))
	cfg.set_value("profile", "fov", clampf(fov, 62.0, 92.0))
	cfg.set_value("profile", "volume_db", clampf(master_volume_db, -24.0, 0.0))
	cfg.set_value("profile", "btn_opacity", clampf(button_opacity, 0.45, 1.0))
	cfg.set_value("profile", "sfx", sfx_enabled)
	cfg.set_value("profile", "vibration", vibration_enabled)
	cfg.set_value("profile", "civilians", civilians_enabled)
	cfg.set_value("profile", "auto_reload", auto_reload)
	cfg.set_value("profile", "auto_fire", auto_fire)
	cfg.set_value("profile", "aim_assist", aim_assist)
	cfg.set_value("profile", "show_fps", show_fps)
	cfg.set_value("profile", "vehicle_steering_mode", vehicle_steering_mode)
	cfg.set_value("profile", "vehicle_camera_mode", vehicle_camera_mode)
	cfg.set_value("stats", "kills", total_kills)
	cfg.set_value("stats", "deaths", total_deaths)
	cfg.set_value("stats", "wins", total_wins)
	cfg.set_value("stats", "headshots", total_headshots)
	cfg.save(SAVE_PATH)
	settings_changed.emit()

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	player_name = str(cfg.get_value("profile", "name", "مقاتل"))
	if player_name.strip_edges() == "":
		player_name = "مقاتل"
	team_count = clampi(int(cfg.get_value("profile", "team_count", 2)), 2, 4)
	player_team = str(cfg.get_value("profile", "team", "blue"))
	ensure_valid_player_team()
	# عالم اليمن المفتوح الدائم هو طور اللعب الوحيد في هذا الإصدار؛ تجاهل أي طور محفوظ قديم.
	game_mode = GameMode.FREE_ROAM
	cfg.set_value("profile", "mode", GameMode.FREE_ROAM)
	cfg.set_value("profile", "open_world_default_v1", true)
	cfg.save(SAVE_PATH)
	selected_map = 0 # تجاهل اختيار الخريطة القديم من ملفات الحفظ؛ اليمن هو العالم الوحيد.
	time_of_day = clampi(int(cfg.get_value("profile", "time_of_day", 0)), 0, 2)
	weather = clampi(int(cfg.get_value("profile", "weather", 0)), 0, 3)
	graphics_quality = clampi(int(cfg.get_value("profile", "graphics", 1)), 0, 2)
	# تم استبدال selected_skin بنظام CharacterData الموحد؛ يُتجاهل المفتاح القديم بأمان.
	difficulty = clampi(int(cfg.get_value("profile", "difficulty", 1)), 0, 2)
	selected_weapon_idx = clampi(int(cfg.get_value("profile", "weapon", 0)), 0, WeaponData.WEAPONS.size() - 1)
	match_duration = clampi(int(cfg.get_value("profile", "duration", 300)), 180, 600)
	target_score = clampi(int(cfg.get_value("profile", "target_score", 30)), 15, 60)
	look_sensitivity = clampf(float(cfg.get_value("profile", "sensitivity", 0.0045)), 0.0015, 0.012)
	fov = clampf(float(cfg.get_value("profile", "fov", 74.0)), 62.0, 92.0)
	master_volume_db = clampf(float(cfg.get_value("profile", "volume_db", 0.0)), -24.0, 0.0)
	button_opacity = clampf(float(cfg.get_value("profile", "btn_opacity", 0.88)), 0.45, 1.0)
	sfx_enabled = bool(cfg.get_value("profile", "sfx", true))
	vibration_enabled = bool(cfg.get_value("profile", "vibration", true))
	civilians_enabled = bool(cfg.get_value("profile", "civilians", true))
	auto_reload = bool(cfg.get_value("profile", "auto_reload", true))
	auto_fire = bool(cfg.get_value("profile", "auto_fire", true))
	aim_assist = bool(cfg.get_value("profile", "aim_assist", true))
	show_fps = bool(cfg.get_value("profile", "show_fps", false))
	vehicle_steering_mode = clampi(int(cfg.get_value("profile", "vehicle_steering_mode", 0)), 0, 1)
	vehicle_camera_mode = clampi(int(cfg.get_value("profile", "vehicle_camera_mode", 0)), 0, 1)
	total_kills = int(cfg.get_value("stats", "kills", 0))
	total_deaths = int(cfg.get_value("stats", "deaths", 0))
	total_wins = int(cfg.get_value("stats", "wins", 0))
	total_headshots = int(cfg.get_value("stats", "headshots", 0))

func show_toast(message: String, color: Color = Color(1.0, 0.88, 0.35)) -> void:
	toast_requested.emit(message, color)

func add_money(amount: int, reason: String = "") -> void:
	if amount <= 0:
		return
	money += amount
	money_changed.emit(money, amount, reason)
	if reason != "":
		show_toast("+$%d  %s" % [amount, reason], Color(0.40, 1.0, 0.55))

func spend_money(amount: int, reason: String = "") -> bool:
	if amount < 0 or money < amount:
		show_toast("المبلغ غير كافٍ! تحتاج $%d" % amount, Color(1.0, 0.42, 0.35))
		return false
	money -= amount
	money_changed.emit(money, -amount, reason)
	return true

func has_weapon(idx: int) -> bool:
	var w_idx: int = clampi(idx, 0, WeaponData.WEAPONS.size() - 1)
	if int(WeaponData.WEAPONS[w_idx].get("price", 0)) == 0:
		return true
	return owned_weapons.has(w_idx)

func unlock_weapon(idx: int) -> bool:
	var w_idx: int = clampi(idx, 0, WeaponData.WEAPONS.size() - 1)
	if owned_weapons.has(w_idx):
		return false
	owned_weapons.append(w_idx)
	weapon_unlocked.emit(w_idx)
	return true

func buy_weapon(idx: int) -> bool:
	var w_idx: int = clampi(idx, 0, WeaponData.WEAPONS.size() - 1)
	if has_weapon(w_idx):
		return true
	var w: Dictionary = WeaponData.WEAPONS[w_idx]
	var price: int = int(w.get("price", 0))
	if not spend_money(price, "شراء " + str(w["name_ar"])):
		return false
	unlock_weapon(w_idx)
	show_toast("تم شراء: " + str(w["name_ar"]), Color(0.40, 0.85, 1.0))
	return true

func get_owned_weapon_indices() -> Array[int]:
	var out: Array[int] = []
	for i in range(WeaponData.WEAPONS.size()):
		if has_weapon(i):
			out.append(i)
	if out.is_empty():
		out.append(4)
	return out
