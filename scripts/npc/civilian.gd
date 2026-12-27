class_name Civilian
extends Node3D

## A townsperson. Cheap kinematic walker: no physics body, 5 draw calls.

const TYPES := ["thobe", "elder", "abaya", "worker", "vendor", "police", "casual"]
const NAMES := {
	"thobe": "رجل من أهل البلدة", "elder": "شيخ كبير", "abaya": "امرأة", "worker": "عامل",
	"vendor": "بائع", "police": "شرطي", "casual": "شاب",
}
const LINES := {
	"thobe": ["حيّاك الله يا بطل!", "الجو اليوم ممتاز للتجوال.", "زُر مدينة الواحة غرباً، فيها نخيل.", "انتبه من السيارات في الشارع."],
	"elder": ["يا ولدي، لا تسرع في القيادة.", "أيام زمان كانت هذه كلها صحراء.", "الله يحفظك."],
	"abaya": ["السلام عليكم.", "مدينة الشمال كبرت كثيراً.", "لو سمحت، انتبه للمارة."],
	"worker": ["الشغل كثير في المدينة الصناعية.", "تحتاج بيت؟ كلّم عمال البناء.", "المدن تكبر كلما طوّرتها."],
	"vendor": ["تفضل، فواكه طازجة!", "الرزق على الله.", "مدينة الشمال سوقها عامر."],
	"police": ["اضغط على الرادار لتفتح الخريطة.", "حافظ على النظام.", "المدن فيها حراس، لا تخف."],
	"casual": ["تعال نلعب كورة!", "سيارتك سريعة!", "صعدت سطح المبنى؟ المنظر رهيب!"],
}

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
var _phase := 0.0
var _probe := 0.0
var _talked := false
var _body: Node3D
var _limbs: Array[Node3D] = []
var _robe := false

func _ready() -> void:
	add_to_group("civilians")
	_robe = type in ["thobe", "elder", "abaya"]
	_body = Node3D.new()
	add_child(_body)
	var variant := randi() % 4
	var key := "civ_%s_%d" % [type, variant]
	var torso := MeshInstance3D.new()
	torso.mesh = MeshKit.build(key, _fill_body.bind(type, variant))
	torso.visibility_range_end = 120.0
	_body.add_child(torso)
	var limb_col := _outfit(type, variant)
	for spec in [[-0.12, 0.82, true], [0.12, 0.82, true], [-0.31, 1.42, false], [0.31, 1.42, false]]:
		var pivot := Node3D.new()
		pivot.position = Vector3(spec[0], spec[1], 0)
		var mi := MeshInstance3D.new()
		var is_leg: bool = spec[2]
		if is_leg:
			mi.mesh = MeshKit.build("leg_%s" % limb_col[1].to_html(), _fill_leg.bind(limb_col[1]))
		else:
			mi.mesh = MeshKit.build("arm_%s" % limb_col[0].to_html(), _fill_arm.bind(limb_col[0]))
		mi.visibility_range_end = 70.0
		pivot.add_child(mi)
		_body.add_child(pivot)
		_limbs.append(pivot)
	var s := randf_range(0.94, 1.05)
	_body.scale = Vector3(s, s, s)
	speed = randf_range(0.9, 1.6) * (0.65 if type == "elder" else 1.0)

## [upper colour, leg colour]
static func _outfit(t: String, v: int) -> Array:
	match t:
		"thobe":
			var c: Color = [Color(0.95, 0.95, 0.93), Color(0.82, 0.80, 0.74), Color(0.62, 0.68, 0.74), Color(0.48, 0.38, 0.30)][v]
			return [c, c.darkened(0.25)]
		"elder": return [Color(0.90, 0.87, 0.78), Color(0.55, 0.50, 0.42)]
		"abaya":
			var c: Color = [Color(0.07, 0.07, 0.09), Color(0.12, 0.10, 0.18), Color(0.08, 0.12, 0.16), Color(0.16, 0.10, 0.10)][v]
			return [c, c]
		"worker": return [Color(0.24, 0.30, 0.42), Color(0.20, 0.22, 0.28)]
		"vendor": return [[Color(0.56, 0.20, 0.18), Color(0.18, 0.40, 0.30), Color(0.20, 0.28, 0.50), Color(0.50, 0.36, 0.16)][v], Color(0.26, 0.22, 0.18)]
		"police": return [Color(0.12, 0.20, 0.36), Color(0.08, 0.10, 0.18)]
		_: return [[Color(0.86, 0.30, 0.24), Color(0.22, 0.56, 0.78), Color(0.90, 0.72, 0.18), Color(0.30, 0.62, 0.38)][v], Color(0.20, 0.28, 0.44)]

static func _fill_leg(b: StaticBatch, col: Color) -> void:
	var I := Transform3D.IDENTITY
	b.box(I, Vector3(0, -0.39, 0), Vector3(0.17, 0.78, 0.19), col, false)
	b.box(I, Vector3(0, -0.78, -0.05), Vector3(0.18, 0.09, 0.30), Color(0.16, 0.10, 0.07), false)

static func _fill_arm(b: StaticBatch, col: Color) -> void:
	var I := Transform3D.IDENTITY
	b.box(I, Vector3(0, -0.28, 0), Vector3(0.13, 0.58, 0.15), col, false)
	b.box(I, Vector3(0, -0.63, 0), Vector3(0.10, 0.12, 0.10), Color(0.72, 0.52, 0.38), false)

static func _fill_body(b: StaticBatch, t: String, v: int) -> void:
	var I := Transform3D.IDENTITY
	var cols := _outfit(t, v)
	var top: Color = cols[0]
	var skin: Color = [Color(0.78, 0.58, 0.42), Color(0.66, 0.46, 0.32), Color(0.84, 0.66, 0.50), Color(0.56, 0.38, 0.26)][v]
	b.box(I, Vector3(0, 1.17, 0), Vector3(0.48, 0.70, 0.27), top, false)
	b.box(I, Vector3(0, 1.66, 0), Vector3(0.27, 0.30, 0.27), skin, false)
	for x in [-0.065, 0.065]:
		b.box(I, Vector3(x, 1.69, -0.138), Vector3(0.045, 0.035, 0.012), Color(0.08, 0.05, 0.04), false)
	match t:
		"thobe", "elder":
			b.cylinder(I, Vector3(0, 0.56, 0), 0.25, 0.31, 0.66, top, false, null, 8)
			var shawl: Color = Color(0.96, 0.96, 0.96) if t == "elder" else [Color(0.78, 0.16, 0.14), Color(0.92, 0.92, 0.88), Color(0.22, 0.34, 0.26), Color(0.80, 0.62, 0.24)][v]
			b.box(I, Vector3(0, 1.85, 0.01), Vector3(0.33, 0.13, 0.33), shawl, false)
			b.box(I, Vector3(0, 1.66, 0.15), Vector3(0.32, 0.36, 0.06), shawl, false)
			b.box(I, Vector3(0, 0.92, 0), Vector3(0.52, 0.11, 0.31), Color(0.38, 0.24, 0.10), false)
			b.box(I, Vector3(0.02, 0.90, -0.17), Vector3(0.07, 0.24, 0.05), Color(0.86, 0.70, 0.26), false, null, 0.0, Vector3(0, 0, 0.5))
			if t == "elder":
				b.box(I, Vector3(0, 1.52, -0.13), Vector3(0.22, 0.17, 0.07), Color(0.90, 0.90, 0.90), false)
		"abaya":
			b.cylinder(I, Vector3(0, 0.50, 0), 0.24, 0.36, 0.82, top, false, null, 8)
			b.box(I, Vector3(0, 1.84, 0.02), Vector3(0.34, 0.12, 0.34), top, false)
			b.box(I, Vector3(0, 1.62, 0.13), Vector3(0.36, 0.46, 0.12), top, false)
			for x in [-0.15, 0.15]:
				b.box(I, Vector3(x, 1.64, -0.02), Vector3(0.06, 0.38, 0.28), top, false)
			b.box(I, Vector3(0, 1.55, -0.14), Vector3(0.26, 0.13, 0.03), top, false)
		"worker":
			b.box(I, Vector3(0, 1.22, 0), Vector3(0.50, 0.46, 0.29), Color(0.98, 0.50, 0.06), false)
			b.box(I, Vector3(0, 1.14, 0), Vector3(0.51, 0.06, 0.30), Color(0.94, 0.94, 0.80), false)
			b.sphere(I, Vector3(0, 1.84, 0), 0.18, 0.2, Color(0.98, 0.82, 0.10))
		"vendor":
			b.box(I, Vector3(0, 0.98, -0.145), Vector3(0.38, 0.66, 0.03), Color(0.92, 0.90, 0.84), false)
			b.box(I, Vector3(0, 1.84, 0), Vector3(0.29, 0.08, 0.29), Color(0.92, 0.92, 0.90), false)
		"police":
			b.box(I, Vector3(0, 1.84, 0), Vector3(0.31, 0.10, 0.31), top, false)
			b.box(I, Vector3(0, 1.80, -0.19), Vector3(0.27, 0.03, 0.10), Color(0.05, 0.05, 0.07), false)
			b.box(I, Vector3(-0.12, 1.34, -0.14), Vector3(0.09, 0.11, 0.02), Color(0.90, 0.76, 0.22), false)
			b.box(I, Vector3(0, 0.86, 0), Vector3(0.50, 0.08, 0.29), Color(0.05, 0.05, 0.06), false)
		_:
			b.box(I, Vector3(0, 1.83, 0.02), Vector3(0.30, 0.09, 0.31), Color(0.10, 0.07, 0.05), false)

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
	if down_time > 0.0:
		return
	down_time = 3.5
	_knock = dir * clampf(force * 0.7, 3.0, 12.0) + Vector3(0, clampf(force * 0.28, 1.5, 5.0), 0)
	AudioManager.play_3d("footstep", position, 4.0, 0.5)

func talk(player: Node3D) -> String:
	idle_time = 4.0
	flee_time = 0.0
	var d := player.global_position - global_position
	rotation.y = atan2(-d.x, -d.z)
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
	_phase += delta * (2.0 + moving * 2.8)
	var swing := sin(_phase) * clampf(moving * 0.42, 0.0, 0.95)
	var leg := swing * (0.45 if _robe else 1.0)
	_limbs[0].rotation.x = leg
	_limbs[1].rotation.x = -leg
	_limbs[2].rotation.x = -swing * 0.8
	_limbs[3].rotation.x = swing * 0.8
