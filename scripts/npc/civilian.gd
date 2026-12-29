class_name Civilian
extends Node3D

## أحد الأهالي: مجسم بشري متحرك بألوان ملابس وبشرة مختلفة، بدون جسم فيزيائي.

const TYPES := ["thobe", "elder", "abaya", "worker", "vendor", "police", "casual"]
const NAMES := {
	"thobe": "رجل من أهل البلدة", "elder": "شيخ كبير", "abaya": "امرأة", "worker": "عامل",
	"vendor": "بائع", "police": "شرطي", "casual": "شاب",
}
const LINES := {
	"thobe": ["حيّاك الله يا أخي، شرّفتنا!", "الجو اليوم جميل في المرتفعات.", "طريق إب وتعز يحتاج حذر عند النقيل.", "قهوة يمنية ولا شاي بالنعناع؟", "انتبه من المطبات قبل المسجد والمدرسة."],
	"elder": ["يا ولدي، تمهّل في القيادة الله يحفظك.", "أيام زمان كانت البيوت تُبنى بالحجر والجص.", "الصلاة عماد الدين، المسجد قريب منك.", "الضيف عندنا له مقامه وقدره."],
	"abaya": ["السلام عليكم ورحمة الله.", "لو سمحت، انتبه للمارة والطلاب في الشارع.", "السوق الشعبي عامر بالخيرات اليوم."],
	"worker": ["الحمد لله، نشتغل بترميم البيوت الحجرية.", "خط السفر صار يربط المحافظات كلها.", "تحتاج مساعدة في الورشة أو البناء؟"],
	"vendor": ["تفضل، بن يمني ورمان صعدي وعسل دوعني!", "الرزق على الله، حياك!", "الطماط والخضار طازجة من المزرعة."],
	"police": ["افتح الخريطة لمتابعة الطرق والمحافظات.", "المسجد والمدرسة والمستشفى مناطق آمنة.", "التزم بالسرعة عند مداخل المدن."],
	"casual": ["سيارتك نظيفة ما شاء الله!", "جربت تصعد سطح البيت وتتفرج على المدينة؟", "يلا نتجمع العصر في المقهى."],
}
const DAILY_LIFE := preload("res://scripts/npc/daily_life.gd")
var role: String = "thobe"
var protected_civilian: bool = false

var type: String = "thobe"
var line_a := Vector3.ZERO
var line_b := Vector3.ZERO
var speed: float = 1.3
var flee_time := 0.0
var down_time := 0.0
var lag := 0.0
var idle_time := 0.0
var _goal_b := true
var _knock := Vector3.ZERO
var _probe := 0.0
var _talked := false
var _body: Node3D
var _anim: AnimationPlayer
var _clips: Dictionary = {}
var _clip := ""
var _network_remote: bool = false
var _net_target_pos: Vector3 = Vector3.ZERO
var _net_target_yaw: float = 0.0
var _net_target_down: bool = false
var _net_target_body_x: float = 0.0
var _net_target_body_y: float = 0.0

const MODEL_DIR := "res://assets/models/people/"
const LOOKS := {
	"thobe": ["casual", "business_man"], "elder": ["farmer"], "abaya": ["woman", "woman_b", "woman_c"],
	"worker": ["worker_man"], "vendor": ["farmer", "man_b"], "police": ["business_man"],
	"casual": ["man", "man_b", "punk", "casual", "woman_b"],
}
# أسماء خامات الملابس في كل مجسم: [العلوي، السفلي]
const CLOTHES := {
	"man": [["Shirt"], ["Pants"]], "man_b": [["Shirt", "Shirt2"], ["Pants"]],
	"business_man": [["Suit"], []], "casual": [["White"], ["LightBlue"]],
	"farmer": [["Brown"], ["LightBlue"]], "punk": [["White"], ["LightBlue"]],
	"worker_man": [[], []], "woman": [["Shirt", "LightJacket", "Jacket"], ["Pants"]],
	"woman_b": [["White"], ["Orange"]], "woman_c": [["Black"], []],
}
const SKINS := [Color(0.80, 0.60, 0.45), Color(0.70, 0.50, 0.35), Color(0.60, 0.42, 0.29), Color(0.52, 0.35, 0.23), Color(0.86, 0.68, 0.53)]
const HAIRS := [Color(0.07, 0.05, 0.04), Color(0.14, 0.09, 0.06), Color(0.24, 0.15, 0.08), Color(0.10, 0.08, 0.07)]

static var _scenes: Dictionary = {}
static var _mats: Dictionary = {}
var _appearance_rng: RandomNumberGenerator = RandomNumberGenerator.new()

func get_network_snapshot() -> Dictionary:
	var movement := "idle"
	if down_time > 0.0:
		movement = "idle"
	elif flee_time > 0.0:
		movement = "run"
	elif idle_time <= 0.0:
		movement = "walk"
	return {
		"id": int(get_meta("net_id", -1)),
		"type": type,
		"pos": global_position,
		"yaw": rotation.y,
		"movement": movement,
		"down": down_time > 0.0,
		"body_x": _body.rotation.x if _body != null else 0.0,
		"body_y": _body.position.y if _body != null else 0.0
	}

func apply_network_snapshot(snapshot: Dictionary) -> void:
	var pos_value: Variant = snapshot.get("pos", global_position)
	if typeof(pos_value) != TYPE_VECTOR3:
		return
	_network_remote = true
	_net_target_pos = pos_value
	_net_target_yaw = float(snapshot.get("yaw", rotation.y))
	_net_target_down = bool(snapshot.get("down", false))
	_net_target_body_x = clampf(float(snapshot.get("body_x", 0.0)), -1.7, 1.7)
	_net_target_body_y = clampf(float(snapshot.get("body_y", 0.0)), -0.2, 0.5)
	var movement := str(snapshot.get("movement", "idle"))
	if movement in ["walk", "run", "idle"]:
		_animate(movement, 1.0)

func apply_network_state(pos: Vector3, yaw: float, movement: String = "idle") -> void:
	apply_network_snapshot({"pos": pos, "yaw": yaw, "movement": movement})

func _process(delta: float) -> void:
	if not _network_remote:
		return
	var share := clampf(10.0 * delta, 0.0, 1.0)
	var distance := global_position.distance_to(_net_target_pos)
	global_position = _net_target_pos if distance > 9.0 else global_position.lerp(_net_target_pos, share)
	rotation.y = lerp_angle(rotation.y, _net_target_yaw, share)
	if _body != null:
		_body.rotation.x = lerpf(_body.rotation.x, _net_target_body_x, share)
		_body.position.y = lerpf(_body.position.y, _net_target_body_y, share)

func _ready() -> void:
	add_to_group("civilians")
	if GameState.is_multiplayer and has_meta("net_id"):
		var stable_id := int(get_meta("net_id"))
		_appearance_rng.seed = int(GameState.multiplayer_world_seed) + stable_id * 7919 + 0xC17
	else:
		_appearance_rng.randomize()
	_body = Node3D.new()
	add_child(_body)
	var looks: Array = LOOKS[type]
	_build_model(str(looks[_appearance_rng.randi_range(0, looks.size() - 1)]))
	speed = randf_range(0.9, 1.5) * (0.65 if type == "elder" else 1.0)

func _build_model(model: String) -> void:
	if not _scenes.has(model):
		_scenes[model] = load(MODEL_DIR + model + ".glb")
	var scene := _scenes[model] as PackedScene
	if scene == null:
		return
	var inst := scene.instantiate() as Node3D
	var height := _appearance_rng.randf_range(1.60, 1.70) if type == "abaya" else _appearance_rng.randf_range(1.70, 1.84)
	ModelUtils.fit_to_height(inst, height, true)
	inst.rotation_degrees.y = 180.0
	_body.add_child(inst)
	_recolor(inst, model)
	for n in inst.find_children("*", "AnimationPlayer", true, false):
		_anim = n as AnimationPlayer
		break
	if _anim == null:
		return
	for full in _anim.get_animation_list():
		var low := String(full).to_lower()
		for key in ["idle", "walk", "run"]:
			if low == key or low.ends_with("|" + key) or low.ends_with("_" + key):
				_clips[key] = full
				_anim.get_animation(full).loop_mode = Animation.LOOP_LINEAR
	_animate("idle", 1.0)

## [upper colour, lower colour]
static func _outfit(t: String, rng: RandomNumberGenerator) -> Array:
	match t:
		"thobe":
			var palette := [Color(0.93, 0.92, 0.88), Color(0.80, 0.76, 0.66), Color(0.58, 0.63, 0.70), Color(0.45, 0.35, 0.27)]
			var c: Color = palette[rng.randi_range(0, palette.size() - 1)]
			return [c, c]
		"abaya":
			var palette := [Color(0.06, 0.06, 0.08), Color(0.11, 0.09, 0.16), Color(0.07, 0.11, 0.15), Color(0.15, 0.09, 0.09)]
			var c: Color = palette[rng.randi_range(0, palette.size() - 1)]
			return [c, c]
		"elder": return [Color(0.78, 0.74, 0.62), Color(0.46, 0.42, 0.34)]
		"police": return [Color(0.10, 0.19, 0.38), Color(0.10, 0.19, 0.38)]
		_:
			var upper_palette := [Color(0.72, 0.22, 0.18), Color(0.16, 0.42, 0.62), Color(0.82, 0.64, 0.18), Color(0.22, 0.48, 0.30), Color(0.86, 0.86, 0.82), Color(0.36, 0.20, 0.42), Color(0.16, 0.18, 0.22), Color(0.52, 0.34, 0.22)]
			var lower_palette := [Color(0.14, 0.20, 0.34), Color(0.16, 0.16, 0.18), Color(0.40, 0.34, 0.24), Color(0.28, 0.30, 0.22)]
			var top: Color = upper_palette[rng.randi_range(0, upper_palette.size() - 1)]
			var low: Color = lower_palette[rng.randi_range(0, lower_palette.size() - 1)]
			return [top, low]

func _recolor(root: Node3D, model: String) -> void:
	var parts: Array = CLOTHES[model]
	var cols := _outfit(type, _appearance_rng)
	var skin: Color = SKINS[_appearance_rng.randi_range(0, SKINS.size() - 1)]
	var hair: Color = Color(0.72, 0.72, 0.70) if type == "elder" else HAIRS[_appearance_rng.randi_range(0, HAIRS.size() - 1)]
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 85.0
		for i in range(mi.mesh.get_surface_count()):
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if src == null:
				continue
			var mat_name := src.resource_name
			if mat_name == "Skin":
				mi.set_surface_override_material(i, _tinted(src, skin))
			elif mat_name.begins_with("Hair"):
				mi.set_surface_override_material(i, _tinted(src, hair))
			elif mat_name in parts[0]:
				mi.set_surface_override_material(i, _tinted(src, cols[0]))
			elif mat_name in parts[1]:
				mi.set_surface_override_material(i, _tinted(src, cols[1]))

# خامة مشتركة لكل لون لتقليل استهلاك الذاكرة
static func _tinted(src: BaseMaterial3D, color: Color) -> Material:
	var key := "%d:%s" % [src.get_instance_id(), color.to_html()]
	if not _mats.has(key):
		var m := src.duplicate() as BaseMaterial3D
		m.albedo_color = color
		_mats[key] = m
	return _mats[key]

func _animate(key: String, rate: float) -> void:
	if _anim == null or not _clips.has(key):
		return
	_anim.speed_scale = rate
	if _clip != key:
		_clip = key
		_anim.play(_clips[key], 0.25)

func set_animating(on: bool) -> void:
	if _anim and _anim.active != on:
		_anim.active = on

func place(a: Vector3, b: Vector3, at: float) -> void:
	line_a = a
	line_b = b
	position = a.lerp(b, at)
	_goal_b = randf() < 0.5
	flee_time = 0.0
	down_time = 0.0
	idle_time = 0.0
	_talked = false
	if _body:
		_body.rotation = Vector3.ZERO
		_body.position = Vector3.ZERO

func panic(source: Vector3) -> void:
	if down_time > 0.0:
		return
	flee_time = randf_range(3.0, 6.0)
	idle_time = 0.0
	_goal_b = line_b.distance_squared_to(source) > line_a.distance_squared_to(source)

func knock(dir: Vector3, force: float) -> void:
	# قاعدة حماية: الأطفال والمصلون والطلاب لا يمكن إيذاؤهم بأي وسيلة
	if protected_civilian or DAILY_LIFE.is_protected_role(role) or type == "elder":
		return
	if down_time > 0.0:
		return
	down_time = 3.5
	_knock = dir * clampf(force * 0.7, 3.0, 12.0) + Vector3(0, clampf(force * 0.28, 1.5, 5.0), 0)
	AudioManager.play_3d("footstep", position, 4.0, 0.5)

func talk(player: Node3D) -> String:
	idle_time = 4.0
	flee_time = 0.0
	var d := player.global_position - global_position
	rotation.y = atan2(d.x, d.z)
	var lines: Array = LINES[type]
	var text: String = "%s: %s" % [NAMES[type], lines[randi() % lines.size()]]
	if not _talked and type in ["elder", "vendor", "thobe"] and randf() < 0.35:
		GameState.add_money(25, "هدية من " + str(NAMES[type]))
	_talked = true
	return text

func tick(delta: float) -> void:
	if down_time > 0.0:
		down_time -= delta
		_knock.y -= 18.0 * delta
		position += _knock * delta
		if position.y <= 0.06:
			position.y = 0.06
			_knock = _knock.move_toward(Vector3.ZERO, 30.0 * delta)
			_knock.y = 0.0
		var lying := down_time > 0.6
		_animate("idle", 0.3)
		_body.rotation.x = lerp_angle(_body.rotation.x, PI * 0.5 if lying else 0.0, minf(1.0, delta * 8.0))
		_body.position.y = lerpf(_body.position.y, 0.2 if lying else 0.0, minf(1.0, delta * 8.0))
		if down_time <= 0.0:
			_body.rotation = Vector3.ZERO
			_body.position = Vector3.ZERO
			flee_time = 3.0
		return
	var moving := 0.0
	if idle_time > 0.0 and flee_time <= 0.0:
		idle_time -= delta
	else:
		var goal := line_b if _goal_b else line_a
		var to := goal - position
		to.y = 0.0
		if to.length() < 0.6:
			_goal_b = not _goal_b
			if flee_time <= 0.0 and randf() < 0.6:
				idle_time = randf_range(1.0, 4.0)
		else:
			var dir := to.normalized()
			var v := speed
			if flee_time > 0.0:
				flee_time -= delta
				v = 4.6 if type != "elder" else 2.6
			_probe -= delta
			if _probe <= 0.0:
				_probe = 0.35
				var from := position + Vector3(0, 0.6, 0)
				var q := PhysicsRayQueryParameters3D.create(from, from + dir * 1.1)
				q.collision_mask = 1 | 4 | 16
				if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
					_goal_b = not _goal_b
					idle_time = 0.0 if flee_time > 0.0 else randf_range(0.3, 1.2)
			position += dir * v * delta
			rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 8.0))
			moving = v
			if randf() < delta * 0.03:
				idle_time = randf_range(1.5, 4.0)
	# سرعة الحركة تطابق سرعة المشي حتى لا تنزلق الأقدام
	if moving > 2.6:
		_animate("run", clampf(moving / 4.2, 0.7, 1.3))
	elif moving > 0.05:
		_animate("walk", clampf(moving / 1.35, 0.7, 1.4))
	else:
		_animate("idle", 1.0)
