class_name PerfOptimizer
extends Node
## تحسين الأداء على الهاتف: إخفاء البعيد، إلغاء ظلال الصغير، وخفض الجودة تلقائياً عند البطء.

var world: Node
var _level := 0
var _timer := 0.0
var _warmup := 6.0
var _rescan := 1.0
var _stack: Array = []
var _lights: Array = []
var _light_timer := 0.0

func _ready() -> void:
	add_to_group("perf_optimizer")
	# تحديد 60 إطاراً يقلل حرارة الهاتف والتقطيع الناتج عنها
	if OS.has_feature("mobile"):
		Engine.max_fps = 60
	get_viewport().scaling_3d_scale = 0.85 if OS.has_feature("mobile") else 1.0
	# يمنع تراكم خطوات الفيزياء عند البطء (سبب التجمّد)
	Engine.max_physics_steps_per_frame = 3
	_apply_device_profile.call_deferred()

static func is_low_end() -> bool:
	if not OS.has_feature("mobile"):
		return false
	var gpu: String = RenderingServer.get_video_adapter_name()
	for weak in ["Adreno (TM) 3", "Adreno (TM) 4", "Adreno (TM) 5", "Mali-4", "Mali-T", "PowerVR"]:
		if gpu.contains(str(weak)):
			return true
	return false

# على الهاتف: الظلال فقط مع جودة «عالية»، وتخفيف إضافي للأجهزة الضعيفة
func _apply_device_profile() -> void:
	if world == null or not OS.has_feature("mobile"):
		return
	if GameState.graphics_quality < 2 or is_low_end():
		for sun in world.find_children("*", "DirectionalLight3D", true, false):
			(sun as DirectionalLight3D).shadow_enabled = false
	if is_low_end():
		get_viewport().scaling_3d_scale = 0.7
		var cam := get_viewport().get_camera_3d()
		if cam:
			cam.far = 240.0

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	# فحص دوري يشمل ما يُضاف لاحقاً (مثل مباني المدن بعد تطويرها)
	_rescan -= delta
	if _rescan <= 0.0:
		_rescan = 8.0
		if _stack.is_empty() and world != null:
			_stack.append(world)
	_scan_step(220)
	_light_timer -= delta
	if _light_timer <= 0.0:
		_light_timer = 0.5
		_cull_lights()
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
		3:
			vp.scaling_3d_scale = 0.6
			var cam := vp.get_camera_3d()
			if cam:
				cam.far = 260.0

# الفحص موزع على عدة إطارات حتى لا يسبب توقفاً لحظياً
func _scan_step(budget: int) -> void:
	while budget > 0 and not _stack.is_empty():
		var n = _stack.pop_back()
		if is_instance_valid(n):
			_optimize(n)
		budget -= 1

func _cull_lights() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var from := cam.global_position
	for i in range(_lights.size() - 1, -1, -1):
		var l = _lights[i]
		if not is_instance_valid(l):
			_lights.remove_at(i)
			continue
		l.visible = from.distance_squared_to(l.global_position) < 45.0 * 45.0

func _optimize(node: Node) -> void:
	# الشخصيات والمركبات والأجسام المتحركة تبقى كما هي
	if node is CharacterBody3D or node is RigidBody3D or node is Camera3D:
		return
	if node is OmniLight3D:
		if GameState.time_of_day != 2:
			(node as OmniLight3D).visible = false
		elif (node as OmniLight3D).visible and not node.has_meta("culled_light"):
			node.set_meta("culled_light", true)
			_lights.append(node)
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
	_stack.append_array(node.get_children())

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
	Engine.max_fps = 0
	Engine.max_physics_steps_per_frame = 8
