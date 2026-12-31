extends Node

var _cache: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _last_play_ms: Dictionary = {}
const POOL_SIZE := 10
const POOL_3D_SIZE := 8
const MIN_KEY_GAP_MS := {
	"footstep": 170,
	"shot_pistol": 65,
	"shot_smg": 55,
	"shot_rifle": 70,
	"shot_shotgun": 150,
	"shot_sniper": 220,
	"hit_marker": 55,
	"ui_click": 50,
	"zombie_groan": 900,
	"horn": 450,
	"pickup": 90,
	"repair": 250,
	"bleed_tick": 400,
	"explosion": 120,
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for i in range(POOL_3D_SIZE):
		var p3 := AudioStreamPlayer3D.new()
		p3.max_distance = 44.0
		p3.unit_size = 6.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_pool_3d.append(p3)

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
	_cache["bandage"] = _synth_wav(0.24, "noise_soft", 480.0)
	_cache["bleed_tick"] = _synth_wav(0.16, "thump", 72.0)
	_cache["drink"] = _synth_wav(0.26, "chime_up", 420.0)
	_cache["repair"] = _synth_wav(0.24, "ratchet", 520.0)
	_cache["smoke_hiss"] = _synth_wav(0.42, "noise_hiss", 780.0)
	_cache["nitro"] = _synth_wav(0.32, "sweep_up", 160.0)
	apply_master_volume()
	GameState.settings_changed.connect(apply_master_volume)

func apply_master_volume() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_mute(bus, not GameState.sfx_enabled)
		AudioServer.set_bus_volume_db(bus, clampf(GameState.master_volume_db, -24.0, 0.0))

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

func _can_play_key(key: String) -> bool:
	var now: int = Time.get_ticks_msec()
	var gap: int = int(MIN_KEY_GAP_MS.get(key, 45))
	var prev: int = int(_last_play_ms.get(key, 0))
	if now - prev < gap:
		return false
	_last_play_ms[key] = now
	return true

func play(key: String, volume_db: float = -3.0, pitch: float = 1.0) -> void:
	if not GameState.sfx_enabled:
		return
	var stream: AudioStream = _cache.get(key, null)
	if stream == null or not _can_play_key(key):
		return
	var safe_vol: float = clampf(volume_db, -28.0, 2.0)
	var safe_pitch: float = clampf(pitch, 0.72, 1.45)
	for p in _pool:
		if not p.playing:
			p.stream = stream
			p.volume_db = safe_vol
			p.pitch_scale = safe_pitch
			p.play()
			return

func play_3d(key: String, pos: Vector3, volume_db: float = -6.0, pitch: float = 1.0) -> void:
	if not GameState.sfx_enabled:
		return
	var stream: AudioStream = _cache.get(key, null)
	if stream == null or not _can_play_key(key):
		return
	var safe_vol: float = clampf(volume_db - 2.0, -30.0, 1.0)
	var safe_pitch: float = clampf(pitch, 0.72, 1.40)
	for p3 in _pool_3d:
		if not p3.playing:
			p3.stream = stream
			p3.global_position = pos
			p3.volume_db = safe_vol
			p3.pitch_scale = safe_pitch
			p3.play()
			return

func _synth_wav(duration: float, kind: String, base_freq: float) -> AudioStreamWAV:
	var sr := 16000
	var count := int(sr * duration)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var fade_in := maxf(0.008, duration * 0.08)
	var fade_out := maxf(0.015, duration * 0.20)
	for i in range(count):
		var t := float(i) / float(sr)
		var env_in := clampf(t / fade_in, 0.0, 1.0)
		var env_out := clampf((duration - t) / fade_out, 0.0, 1.0)
		var env := minf(env_in, env_out)
		var sample := 0.0
		match kind:
			"noise_soft":
				sample = rng.randf_range(-0.20, 0.20) * env * sin(t * 20.0)
			"noise_hiss":
				sample = rng.randf_range(-0.24, 0.24) * env
			"thump":
				var f := base_freq * lerpf(1.15, 0.50, t / maxf(0.001, duration))
				sample = sin(TAU * f * t) * env * 0.36
			"chime_up":
				var f2 := lerpf(base_freq, base_freq * 1.45, t / maxf(0.001, duration))
				sample = sin(TAU * f2 * t) * env * 0.22
			"ratchet":
				var tick := 1.0 if fmod(t, 0.085) < 0.022 else 0.0
				sample = (sin(TAU * base_freq * t) * 0.22 + rng.randf_range(-0.10, 0.10)) * tick * env
			"sweep_up":
				var f3 := lerpf(base_freq, base_freq * 2.4, t / maxf(0.001, duration))
				sample = (sin(TAU * f3 * t) * 0.20 + rng.randf_range(-0.12, 0.12)) * env
		var val := clampi(int(sample * 32767.0), -32768, 32767)
		bytes.encode_s16(i * 2, val)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = false
	wav.data = bytes
	return wav
