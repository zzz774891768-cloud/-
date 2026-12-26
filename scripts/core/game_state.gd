extends Node

signal scores_changed(blue_score: int, red_score: int)
signal match_time_changed(seconds_left: int)
signal match_ended(winner_team: String)
signal kill_feed_added(text: String)

const SAVE_PATH := "user://iron_squad_save.cfg"

enum GameMode {
	TDM = 0,
	DOMINATION = 1,
	BOMB = 2,
	ZOMBIE = 3,
	FREE_ROAM = 4
}

var player_name: String = "مقاتل"
var player_team: String = "blue" # "blue" = قوات النخبة (SWAT), "red" = فرقة الاقتحام (Soldier)
var game_mode: int = GameMode.TDM
var difficulty: int = 1 # 0=سهل, 1=متوسط, 2=صعب
var look_sensitivity: float = 0.0045
var sfx_enabled: bool = true
var is_multiplayer: bool = false
var selected_weapon_idx: int = 0

# Live match state
var blue_score: int = 0
var red_score: int = 0
var target_score: int = 30
var match_duration: int = 300
var time_left: int = 300
var match_active: bool = false
var zombies_killed: int = 0
var zombie_wave: int = 1

# Persistent career stats
var total_kills: int = 0
var total_deaths: int = 0
var total_wins: int = 0

func _ready() -> void:
	load_settings()

func reset_match() -> void:
	blue_score = 0
	red_score = 0
	zombies_killed = 0
	zombie_wave = 1
	time_left = match_duration
	match_active = true
	scores_changed.emit(blue_score, red_score)
	match_time_changed.emit(time_left)

func add_kill(killer_team: String, killer_name: String, victim_name: String) -> void:
	if not match_active:
		return
	if killer_team == "blue":
		blue_score += 1
	elif killer_team == "red":
		red_score += 1
	scores_changed.emit(blue_score, red_score)
	kill_feed_added.emit("%s ← %s" % [victim_name, killer_name])
	if game_mode == GameMode.TDM:
		if blue_score >= target_score:
			end_match("blue")
		elif red_score >= target_score:
			end_match("red")

func add_zone_point(team: String) -> void:
	if not match_active or game_mode != GameMode.DOMINATION:
		return
	if team == "blue":
		blue_score += 1
	elif team == "red":
		red_score += 1
	scores_changed.emit(blue_score, red_score)
	if blue_score >= 100:
		end_match("blue")
	elif red_score >= 100:
		end_match("red")

func end_match(winner: String) -> void:
	if not match_active:
		return
	match_active = false
	if winner == player_team:
		total_wins += 1
	save_settings()
	match_ended.emit(winner)

func get_mode_name(mode_id: int) -> String:
	match mode_id:
		GameMode.TDM: return "معركة الفرق"
		GameMode.DOMINATION: return "السيطرة على المناطق"
		GameMode.BOMB: return "مهمة القنبلة"
		GameMode.ZOMBIE: return "صمود الزومبي"
		GameMode.FREE_ROAM: return "تجوّل حر وسيارات"
		_: return "معركة الفرق"

func get_difficulty_name(diff: int) -> String:
	match diff:
		0: return "سهل"
		1: return "متوسط"
		2: return "صعب"
		_: return "متوسط"

func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "name", player_name)
	cfg.set_value("profile", "team", player_team)
	cfg.set_value("profile", "sensitivity", look_sensitivity)
	cfg.set_value("profile", "sfx", sfx_enabled)
	cfg.set_value("stats", "kills", total_kills)
	cfg.set_value("stats", "deaths", total_deaths)
	cfg.set_value("stats", "wins", total_wins)
	cfg.save(SAVE_PATH)

func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	player_name = str(cfg.get_value("profile", "name", "مقاتل"))
	player_team = str(cfg.get_value("profile", "team", "blue"))
	look_sensitivity = float(cfg.get_value("profile", "sensitivity", 0.0045))
	sfx_enabled = bool(cfg.get_value("profile", "sfx", true))
	total_kills = int(cfg.get_value("stats", "kills", 0))
	total_deaths = int(cfg.get_value("stats", "deaths", 0))
	total_wins = int(cfg.get_value("stats", "wins", 0))
