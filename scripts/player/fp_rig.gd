class_name FPRig
extends Node
## يدان بأصابع وساعدان وجسم ورجلان من منظور الشخص الأول، مع حركة المشي والتلقيم.

const GLOVE := Color(0.13, 0.14, 0.16)
const PAD := Color(0.26, 0.27, 0.30)
const SKIN := Color(0.76, 0.56, 0.42)
const PANTS := Color(0.22, 0.24, 0.20)
const BOOT := Color(0.11, 0.09, 0.07)

var player: PlayerController
var hands: Node3D
var body: Node3D
var _left: Node3D
var _legs: Array[Node3D] = []
var _phase: float = 0.0
var _materials: Dictionary = {}

func build() -> void:
	var sleeve: Color = GameState.get_team_color(player.team).darkened(0.45)

	hands = Node3D.new()
	player.weapon_pivot.add_child(hands)

	# اليد اليمنى: كف وأربع أصابع تلتف على المقبض وإبهام
	var right: Array = []
	_box(right, Vector3(0.030, -0.062, 0.095), Vector3(0.034, 0.092, 0.062), GLOVE)
	_box(right, Vector3(0.050, -0.052, 0.092), Vector3(0.010, 0.052, 0.048), PAD)
	for i in range(3):
		var y: float = -0.050 - i * 0.022
		_limb(right, Vector3(0.036, y, 0.064), Vector3(-0.022, y, 0.052), 0.0105, 0.0095, GLOVE)
	_limb(right, Vector3(0.034, -0.026, 0.075), Vector3(0.012, -0.030, 0.012), 0.0105, 0.0085, GLOVE)
	_limb(right, Vector3(0.018, -0.022, 0.108), Vector3(-0.030, -0.028, 0.060), 0.0130, 0.0100, GLOVE)
	_limb(right, Vector3(0.036, -0.078, 0.118), Vector3(0.062, -0.108, 0.180), 0.028, 0.032, SKIN)
	_limb(right, Vector3(0.060, -0.106, 0.176), Vector3(0.150, -0.215, 0.420), 0.036, 0.055, sleeve)
	_bake(hands, right)

	# اليد اليسرى تسند السلاح، وتتحرك وحدها عند التلقيم
	_left = Node3D.new()
	hands.add_child(_left)
	var left: Array = []
	_box(left, Vector3(-0.036, -0.082, 0.060), Vector3(0.032, 0.070, 0.070), GLOVE)
	for i in range(4):
		var z: float = 0.034 + i * 0.019
		_limb(left, Vector3(-0.030, -0.104, z), Vector3(0.030, -0.092, z), 0.0100, 0.0090, GLOVE)
	_limb(left, Vector3(-0.038, -0.055, 0.075), Vector3(-0.026, -0.038, 0.012), 0.0125, 0.0095, GLOVE)
	_limb(left, Vector3(-0.046, -0.095, 0.085), Vector3(-0.085, -0.130, 0.145), 0.027, 0.031, SKIN)
	_limb(left, Vector3(-0.082, -0.128, 0.140), Vector3(-0.260, -0.250, 0.360), 0.035, 0.054, sleeve)
	_box(left, Vector3(-0.078, -0.110, 0.140), Vector3(0.040, 0.020, 0.040), BOOT)
	_bake(_left, left)

	# الجسم: صدرية وحزام وجيوب، ورجلان تتحركان من الورك
	body = Node3D.new()
	body.position = Vector3(0.0, 0.0, 0.10)
	player.add_child(body)
	var torso: Array = []
	_box(torso, Vector3(0.0, 1.00, 0.03), Vector3(0.38, 0.28, 0.20), sleeve)
	_box(torso, Vector3(0.0, 0.85, 0.02), Vector3(0.39, 0.06, 0.22), GLOVE)
	for x in [-0.11, 0.0, 0.11]:
		_box(torso, Vector3(float(x), 0.93, -0.085), Vector3(0.085, 0.12, 0.05), PAD)
	_bake(body, torso)

	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(float(side) * 0.115, 0.84, 0.0)
		body.add_child(leg)
		_legs.append(leg)
		var parts: Array = []
		_limb(parts, Vector3(0.0, 0.0, 0.0), Vector3(0.0, -0.42, -0.03), 0.095, 0.072, PANTS)
		_box(parts, Vector3(0.0, -0.43, -0.095), Vector3(0.11, 0.12, 0.04), PAD)
		_limb(parts, Vector3(0.0, -0.41, -0.03), Vector3(0.0, -0.76, -0.01), 0.070, 0.055, PANTS)
		_box(parts, Vector3(0.0, -0.79, -0.06), Vector3(0.12, 0.10, 0.25), BOOT)
		_bake(leg, parts)

func _process(delta: float) -> void:
	if body == null or player == null or player.is_dead:
		return
	var speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	var swing: float = clampf(speed / 6.0, 0.0, 1.0) if player.is_on_floor() else 0.0
	_phase += delta * (4.0 + speed * 1.1)
	for i in range(_legs.size()):
		var direction: float = 1.0 if i == 0 else -1.0
		_legs[i].rotation.x = sin(_phase) * 0.55 * swing * direction
	body.scale.y = lerpf(body.scale.y, 0.68 if player.is_crouching else 1.0, minf(1.0, delta * 10.0))

	# مع الأسلحة الطويلة تمتد اليد اليسرى إلى الأمام
	var weapon: Dictionary = WeaponData.WEAPONS[player.weapon_idx]
	var forward: float = 0.0 if str(weapon["id"]) == "pistol" else -0.17
	var target := Vector3(0.0, 0.0, forward)
	var tilt: float = 0.0
	if player._reloading:
		var ratio: float = clampf(1.0 - player._reload_timer / maxf(0.01, player._reload_duration), 0.0, 1.0)
		var wave: float = sin(ratio * PI)
		target += Vector3(0.02, -0.20, 0.10) * wave
		tilt = wave * 0.35
	_left.position = _left.position.lerp(target, minf(1.0, delta * 14.0))
	player.weapon_pivot.rotation.z = lerpf(player.weapon_pivot.rotation.z, tilt, minf(1.0, delta * 10.0))

func _box(parts: Array, center: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	parts.append([mesh, Transform3D(Basis.IDENTITY, center), color])

# أسطوانة مستدقة بين نقطتين مع مفصل كروي في النهاية
func _limb(parts: Array, from: Vector3, to: Vector3, start_radius: float, end_radius: float, color: Color) -> void:
	var axis: Vector3 = to - from
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = start_radius
	mesh.top_radius = end_radius
	mesh.height = axis.length()
	mesh.radial_segments = 10
	mesh.rings = 1
	var turn := Basis(Quaternion(Vector3.UP, axis.normalized()))
	parts.append([mesh, Transform3D(turn, (from + to) * 0.5), color])
	var joint := SphereMesh.new()
	joint.radius = end_radius
	joint.height = end_radius * 2.0
	joint.radial_segments = 10
	joint.rings = 5
	parts.append([joint, Transform3D(Basis.IDENTITY, to), color])

# يدمج الأجزاء ذات اللون الواحد في مجسم واحد
func _bake(parent: Node3D, parts: Array) -> void:
	var tools: Dictionary = {}
	for part in parts:
		var color: Color = part[2]
		if not tools.has(color):
			tools[color] = SurfaceTool.new()
		var st: SurfaceTool = tools[color]
		var mesh: Mesh = part[0]
		var placement: Transform3D = part[1]
		st.append_from(mesh, 0, placement)
	for color in tools:
		var st: SurfaceTool = tools[color]
		var instance := MeshInstance3D.new()
		instance.mesh = st.commit()
		if not _materials.has(color):
			var material := StandardMaterial3D.new()
			material.albedo_color = color
			material.roughness = 0.85
			_materials[color] = material
		instance.material_override = _materials[color]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)
