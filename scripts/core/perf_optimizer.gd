class_name PerfOptimizer
extends Node
## تحسين الأداء على الهاتف: إخفاء البعيد، إلغاء ظلال الصغير، وخفض الجودة تلقائياً عند البطء.

var world: Node
var _level := 0
var _timer := 0.0
var _warmup := 6.0
var _rescan := 1.0

func _ready() -> void:
	add_to_group("perf_optimizer")
	get_viewport().scaling_3d_scale = 0.85 if OS.has_feature("mobile") else 1.0

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	# فحص دوري يشمل ما يُضاف لاحقاً (مثل مباني المدن بعد تطويرها)
	_rescan -= delta
	if _rescan <= 0.0:
		_rescan = 8.0
		_optimize(world)
	if _warmup > 0.0:
		_warmup -= delta
		return
	_timer += delta
	if _timer < 3.0:
		return
	_timer = 0.0
	if Engine.get_frames_per_second() < 30.0 and _level < 3:
		_level += 1
		_apply_level()

func _apply_level() -> void:
	var vp := get_viewport()
	match _level:
		1:
			for sun in world.find_children("*", "DirectionalLight3D", true, false):
				(sun as DirectionalLight3D).shadow_enabled = false
		2:
			vp.scaling_3d_scale = 0.7
			Engine.physics_ticks_per_second = 45
		3:
			vp.scaling_3d_scale = 0.6
			var cam := vp.get_camera_3d()
			if cam:
				cam.far = 260.0

func _optimize(node: Node) -> void:
	# الشخصيات والمركبات والأجسام المتحركة تبقى كما هي
	if node is CharacterBody3D or node is RigidBody3D or node is Camera3D:
		return
	if node is OmniLight3D and GameState.time_of_day != 2:
		(node as OmniLight3D).visible = false
	if node is MeshInstance3D and not node.has_meta("optimized"):
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			mi.set_meta("optimized", true)
			var size := (mi.global_transform.basis * mi.mesh.get_aabb().size).length()
			var far := 0.0
			if size < 2.0:
				far = 55.0
			elif size < 6.0:
				far = 100.0
			elif size < 40.0:
				far = 280.0
			if _inside_building(mi):
				far = 35.0
			if far > 0.0 and (mi.visibility_range_end <= 0.0 or mi.visibility_range_end > far):
				mi.visibility_range_end = far
			if size < 4.0:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_optimize(c)

# أثاث المباني: كل ما هو ابن غير مباشر لمبنى
func _inside_building(n: Node) -> bool:
	var p := n.get_parent()
	if p is EnterableBuilding:
		return false
	while p != null:
		if p is EnterableBuilding:
			return true
		p = p.get_parent()
	return false

func _exit_tree() -> void:
	Engine.physics_ticks_per_second = 60
