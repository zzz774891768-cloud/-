class_name PerfOptimizer
extends Node
## تحسين الأداء على الهاتف: إخفاء البعيد، إلغاء الظلال الصغيرة، وخفض الجودة عند البطء.

var world: Node
var _level := 0
var _timer := 0.0
var _warmup := 6.0
var _stack: Array[Node] = []
var _queued_ids: Dictionary = {}
var _lights: Array[OmniLight3D] = []
var _light_timer := 0.0
var _camera_profiled := false
var _low_end_device := false

func _ready() -> void:
	add_to_group("perf_optimizer")
	_low_end_device = is_low_end()
	# أجهزة Android القديمة تستفيد من سقف 30 إطاراً ثابتاً بدلاً من
	# محاولة 60 إطاراً ثم التقطّع المتكرر أثناء بناء المدينة.
	if OS.has_feature("mobile"):
		Engine.max_fps = 30 if _low_end_device else 60
		Engine.max_physics_steps_per_frame = 4 if _low_end_device else 8
		get_viewport().scaling_3d_scale = 0.52 if _low_end_device else 0.85
	else:
		get_viewport().scaling_3d_scale = 1.0
	if world != null:
		_queue_node(world)
		get_tree().node_added.connect(_on_node_added)
	_apply_device_profile.call_deferred()

static var _low_end_cache: int = -1

static func is_low_end() -> bool:
	if _low_end_cache < 0:
		_low_end_cache = 1 if _detect_low_end() else 0
	return _low_end_cache == 1

static func _detect_low_end() -> bool:
	if not OS.has_feature("mobile"):
		return false
	# عدد الأنوية معيار احتياطي للأجهزة التي لا تكشف اسم GPU بشكل موثوق.
	if OS.get_processor_count() <= 4:
		return true
	var gpu: String = RenderingServer.get_video_adapter_name().to_lower().replace("(tm)", "").replace(" ", "")
	for weak in ["adreno3", "adreno4", "adreno5", "mali-4", "mali-t", "mali-g", "malig", "powervr", "vivante"]:
		if gpu.contains(str(weak)):
			return true
	return false

func _queue_node(node: Node) -> void:
	if not is_instance_valid(node):
		return
	var instance_id: int = node.get_instance_id()
	if _queued_ids.has(instance_id):
		return
	_queued_ids[instance_id] = true
	_stack.append(node)

func _has_unoptimized_parent(node: Node) -> bool:
	var p: Node = node
	while p != null:
		if p is CharacterBody3D or p is RigidBody3D or p is Camera3D:
			return true
		if p == world:
			break
		p = p.get_parent()
	return false

func _on_node_added(node: Node) -> void:
	# تستقبل العقد الجديدة مرة واحدة بدلاً من إعادة مسح العالم كله كل عدة ثوانٍ.
	if world == null or (node != world and not world.is_ancestor_of(node)):
		return
	if _has_unoptimized_parent(node):
		return
	_queue_node(node)

# على الهاتف: تعطيل الظلال غير الضرورية وتخفيف إضافي للأجهزة الضعيفة.
func _apply_device_profile() -> void:
	if world == null or not OS.has_feature("mobile"):
		return
	var low_end := _low_end_device
	if GameState.graphics_quality < 2 or low_end:
		for sun in world.find_children("*", "DirectionalLight3D", true, false):
			(sun as DirectionalLight3D).shadow_enabled = false
	if low_end:
		get_viewport().scaling_3d_scale = 0.52
		for environment_node in world.find_children("*", "WorldEnvironment", true, false):
			var environment := (environment_node as WorldEnvironment).environment
			if environment != null:
				environment.fog_enabled = false
				environment.glow_enabled = false
		_apply_camera_range()

func _apply_camera_range() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	cam.far = minf(cam.far, 190.0 if _low_end_device else 240.0)
	_camera_profiled = true

func _process(delta: float) -> void:
	if get_tree().paused:
		return
	var low_end := _low_end_device
	if low_end and not _camera_profiled:
		_apply_camera_range()
	# ميزانية أصغر على الأجهزة الضعيفة لمنع تراكم إنشاء العقد في إطار واحد.
	_scan_step(16 if low_end else 220)
	_light_timer -= delta
	if _light_timer <= 0.0:
		_light_timer = 0.8 if low_end else 0.5
		_cull_lights()
	if _warmup > 0.0:
		_warmup -= delta
		return
	_timer += delta
	if _timer < 3.0:
		return
	_timer = 0.0
	if Engine.get_frames_per_second() < (26.0 if low_end else 30.0) and _level < 3:
		_level += 1
		_apply_level()

func _apply_level() -> void:
	var vp := get_viewport()
	match _level:
		1:
			for sun in world.find_children("*", "DirectionalLight3D", true, false):
				(sun as DirectionalLight3D).shadow_enabled = false
		2:
			vp.scaling_3d_scale = 0.48 if _low_end_device else 0.7
		3:
			vp.scaling_3d_scale = 0.42 if _low_end_device else 0.6
			var cam := vp.get_camera_3d()
			if cam:
				cam.far = minf(cam.far, 170.0 if _low_end_device else 220.0)

# الفحص موزع على إطارات متعددة، والعقد الجديدة تُضاف فور دخولها إلى العالم.
func _scan_step(budget: int) -> void:
	while budget > 0 and not _stack.is_empty():
		var n: Node = _stack.pop_back()
		if is_instance_valid(n):
			_optimize(n)
			if not (n is CharacterBody3D or n is RigidBody3D or n is Camera3D):
				for child in n.get_children():
					_queue_node(child)
		budget -= 1

func _cull_lights() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var from := cam.global_position
	for i in range(_lights.size() - 1, -1, -1):
		var light := _lights[i]
		if not is_instance_valid(light):
			_lights.remove_at(i)
			continue
		light.visible = from.distance_squared_to(light.global_position) < 45.0 * 45.0

func _optimize(node: Node) -> void:
	if node is DirectionalLight3D and (GameState.graphics_quality < 2 or is_low_end()):
		(node as DirectionalLight3D).shadow_enabled = false
	if node is OmniLight3D:
		if GameState.time_of_day != 2:
			(node as OmniLight3D).visible = false
		elif (node as OmniLight3D).visible and not node.has_meta("culled_light"):
			node.set_meta("culled_light", true)
			_lights.append(node as OmniLight3D)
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

# أثاث المباني: كل ما هو ابن غير مباشر لمبنى.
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
	if get_tree() != null and get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	Engine.max_fps = 0
	Engine.max_physics_steps_per_frame = 8
