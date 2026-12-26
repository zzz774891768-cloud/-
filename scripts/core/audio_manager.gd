extends Node

var _cache: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
const POOL_SIZE := 12

func _ready() -> void:
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_preload_sfx("shot_pistol", "res://assets/audio/weapons/shot_pistol.wav")
	_preload_sfx("shot_smg", "res://assets/audio/weapons/shot_smg.wav")
	_preload_sfx("shot_rifle", "res://assets/audio/weapons/shot_rifle.wav")
	_preload_sfx("shot_shotgun", "res://assets/audio/weapons/shot_shotgun.wav")
	_preload_sfx("shot_sniper", "res://assets/audio/weapons/shot_sniper.wav")
	_preload_sfx("reload_rifle", "res://assets/audio/weapons/reload_rifle.wav")
	_preload_sfx("reload_pistol", "res://assets/audio/weapons/reload_pistol.wav")
	_preload_sfx("hit_marker", "res://assets/audio/sfx/hit_marker.wav")
	_preload_sfx("ui_click", "res://assets/audio/sfx/ui_click.wav")
	_preload_sfx("footstep", "res://assets/audio/sfx/footstep.wav")
	_preload_sfx("pickup", "res://assets/audio/sfx/pickup.wav")
	_preload_sfx("door", "res://assets/audio/sfx/door.wav")
	_preload_sfx("horn", "res://assets/audio/vehicles/horn.wav")
	_preload_sfx("engine_loop", "res://assets/audio/vehicles/engine_loop.wav")
	_preload_sfx("explosion", "res://assets/audio/sfx/explosion.wav")
	_preload_sfx("zombie_groan", "res://assets/audio/sfx/zombie_groan.wav")

func _preload_sfx(key: String, path: String) -> void:
	if ResourceLoader.exists(path):
		var stream = load(path)
		if stream is AudioStream:
			_cache[key] = stream

func get_stream(key: String) -> AudioStream:
	return _cache.get(key, null)

func play(key: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not GameState.sfx_enabled:
		return
	var stream: AudioStream = _cache.get(key, null)
	if stream == null:
		return
	for p in _pool:
		if not p.playing:
			p.stream = stream
			p.volume_db = volume_db
			p.pitch_scale = pitch
			p.play()
			return
	# Reuse oldest player if pool full
	var fallback: AudioStreamPlayer = _pool[0]
	fallback.stream = stream
	fallback.volume_db = volume_db
	fallback.pitch_scale = pitch
	fallback.play()

func play_3d(key: String, pos: Vector3, volume_db: float = -2.0, pitch: float = 1.0) -> void:
	if not GameState.sfx_enabled:
		return
	var stream: AudioStream = _cache.get(key, null)
	if stream == null or get_tree().current_scene == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.max_distance = 65.0
	p.unit_size = 8.0
	get_tree().current_scene.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
