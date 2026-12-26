extends Node

var _cache: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
const POOL_SIZE := 14

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	_cache["bandage"] = _synth_wav(0.28, "noise_soft", 520.0)
	_cache["bleed_tick"] = _synth_wav(0.18, "thump", 78.0)
	_cache["drink"] = _synth_wav(0.32, "chime_up", 460.0)
	_cache["repair"] = _synth_wav(0.30, "ratchet", 640.0)
	_cache["smoke_hiss"] = _synth_wav(0.55, "noise_hiss", 900.0)
	_cache["nitro"] = _synth_wav(0.42, "sweep_up", 180.0)
	apply_master_volume()
	GameState.settings_changed.connect(apply_master_volume)

func apply_master_volume() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_mute(bus, not GameState.sfx_enabled)
		AudioServer.set_bus_volume_db(bus, GameState.master_volume_db)

func _preload_sfx(key: String, path: String) -> void:
	if ResourceLoader.exists(path):
		var stream = load(path)
		if stream is AudioStream:
			_cache[key] = stream

func get_stream(key: String) -> AudioStream:
	return _cache.get(key, null)

func create_looping_stream(key: String) -> AudioStream:
	var base: AudioStream = _cache.get(key, null)
	if base == null:
		return null
	var dup: AudioStream = base.duplicate()
	if dup is AudioStreamWAV:
		var wav := dup as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		var bytes_per_sample := 2 if wav.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var channels := 2 if wav.stereo else 1
		var total_samples := int(wav.data.size() / max(1, bytes_per_sample * channels))
		if total_samples > 0:
			wav.loop_begin = 0
			wav.loop_end = total_samples
	return dup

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
	var fallback: AudioStreamPlayer = _pool[0]
	fallback.stream = stream
	fallback.volume_db = volume_db
	fallback.pitch_scale = pitch
	fallback.play()

func play_3d(key: String, pos: Vector3, volume_db: float = -2.0, pitch: float = 1.0) -> void:
	if not GameState.sfx_enabled:
		return
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var stream: AudioStream = _cache.get(key, null)
	if stream == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.max_distance = 72.0
	p.unit_size = 8.0
	tree.current_scene.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()

func _synth_wav(duration: float, kind: String, base_freq: float) -> AudioStreamWAV:
	var sr := 16000
	var count := int(sr * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	for i in range(count):
		var t := float(i) / float(sr)
		var env := clampf(1.0 - (t / maxf(0.001, duration)), 0.0, 1.0)
		var sample := 0.0
		match kind:
			"noise_soft":
				sample = rng.randf_range(-0.35, 0.35) * env * sin(t * 24.0)
			"noise_hiss":
				sample = rng.randf_range(-0.42, 0.42) * env
			"thump":
				var f := base_freq * lerpf(1.2, 0.45, t / maxf(0.001, duration))
				sample = sin(TAU * f * t) * env * env * 0.65
			"chime_up":
				var f2 := lerpf(base_freq, base_freq * 1.65, t / maxf(0.001, duration))
				sample = sin(TAU * f2 * t) * env * 0.35
			"ratchet":
				var tick := 1.0 if fmod(t, 0.075) < 0.025 else 0.0
				sample = (sin(TAU * base_freq * t) * 0.4 + rng.randf_range(-0.2, 0.2)) * tick * env
			"sweep_up":
				var f3 := lerpf(base_freq, base_freq * 3.2, t / maxf(0.001, duration))
				sample = (sin(TAU * f3 * t) * 0.35 + rng.randf_range(-0.22, 0.22)) * env
		var val := clampi(int(sample * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, val)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = false
	wav.data = bytes
	return wav
