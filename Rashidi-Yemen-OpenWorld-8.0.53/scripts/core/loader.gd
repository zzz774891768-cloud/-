extends CanvasLayer
## شاشة تحميل ذات مراحل واضحة ومهلة قصوى؛ لا تترك اللاعب عالقاً بلا تفسير.

signal transition_failed(path: String, error_code: int)
signal transition_finished(path: String)

const SCENE_SWITCH_TIMEOUT_MS := 20000
const WORLD_INIT_TIMEOUT_MS := 240000

var _root: ColorRect
var _tip: Label
var _return_button: Button
var _busy := false
var _task_generation: int = 0
var last_load_ms: int = 0
var _transition_tween: Tween = null

func _ready() -> void:
	layer = 100
	get_window().theme = UITheme.build_theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = ColorRect.new()
	_root.color = Color(0.03, 0.04, 0.07)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 18)
	_root.add_child(v)
	v.add_child(UITheme.make_label("جارٍ تجهيز المباراة…", 32, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	_tip = UITheme.make_label("بدء تهيئة العالم", 18, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_tip)
	_return_button = Button.new()
	_return_button.text = "العودة إلى القائمة الرئيسية"
	_return_button.custom_minimum_size = Vector2(270, 58)
	_return_button.add_theme_font_size_override("font_size", 18)
	UITheme.style_button(_return_button, UITheme.CRIMSON, Color(1.0, 0.45, 0.42, 0.8), 14, 2)
	_return_button.visible = false
	_return_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_return_button.pressed.connect(_return_to_menu)
	v.add_child(_return_button)

func is_busy() -> bool:
	return _busy

# طبقة انتظار قصيرة لأعمال ما بعد تحميل العالم مثل اختيار الفريق وإنشاء البوتات.
func begin_task(status: String) -> void:
	if _root == null:
		return
	_task_generation += 1
	var task_id := _task_generation
	_busy = true
	_tip.text = status
	_return_button.visible = false
	_root.visible = true
	_root.modulate.a = 1.0
	_show_task_timeout(task_id)

func _show_task_timeout(task_id: int) -> void:
	await get_tree().create_timer(45.0).timeout
	if _busy and task_id == _task_generation and _root != null and _root.visible:
		_tip.text = "تأخر تجهيز المباراة أكثر من 45 ثانية. يمكنك العودة للقائمة بدلاً من الانتظار بلا نهاية."
		_return_button.visible = true

func finish_task() -> void:
	_task_generation += 1
	if _root == null or not _root.visible:
		_busy = false
		return
	_return_button.visible = false
	var fade := create_tween()
	fade.tween_property(_root, "modulate:a", 0.0, 0.22)
	await fade.finished
	_root.visible = false
	_root.modulate.a = 1.0
	_busy = false

func set_loading_status(status: String) -> void:
	if _tip != null and _root != null and _root.visible and _busy:
		_tip.text = status
		_return_button.visible = false

func show_failure(message: String) -> void:
	# ألغِ أي عملية تحميل أقدم حتى لا تخفي شاشة الخطأ بعد اكتمال await سابق.
	_task_generation += 1
	_busy = false
	if _transition_tween != null and _transition_tween.is_running():
		_transition_tween.kill()
	_transition_tween = null
	if _root == null or _tip == null:
		push_error(message)
		return
	_tip.text = message
	_return_button.visible = true
	_root.visible = true
	_root.modulate.a = 1.0

func wait_until_hidden() -> bool:
	while _busy and _root != null and _root.visible:
		await get_tree().process_frame
	return _root == null or not _root.visible

func go(path: String) -> void:
	if _busy:
		return
	if path.strip_edges().is_empty() or not ResourceLoader.exists(path):
		push_error("مسار المشهد غير موجود: %s" % path)
		transition_failed.emit(path, ERR_FILE_NOT_FOUND)
		return
	_task_generation += 1
	var task_id := _task_generation
	_busy = true
	CrashTrace.mark("تحميل: " + path.get_file())
	_tip.text = "فتح المشهد وتجهيز الموارد…"
	_return_button.visible = false
	_root.visible = true
	_root.modulate.a = 1.0
	var tree := get_tree()
	for i in range(2):
		await tree.process_frame
		if task_id != _task_generation:
			return
	tree.paused = false
	var started: int = Time.get_ticks_msec()
	var change_error: Error = tree.change_scene_to_file(path)
	if change_error != OK:
		push_error("فشل الانتقال إلى %s: %s" % [path, error_string(change_error)])
		transition_failed.emit(path, change_error)
		show_failure("تعذر فتح الصفحة المطلوبة: %s" % error_string(change_error))
		return
	var scene_switch_started: int = Time.get_ticks_msec()
	while tree.current_scene == null or tree.current_scene.scene_file_path != path:
		if task_id != _task_generation:
			return
		if Time.get_ticks_msec() - scene_switch_started >= SCENE_SWITCH_TIMEOUT_MS:
			var timeout_reason := "لم يكتمل الانتقال إلى المشهد خلال 20 ثانية. تحقق من ملفات المشهد ثم أعد المحاولة."
			transition_failed.emit(path, ERR_TIMEOUT)
			show_failure(timeout_reason)
			return
		await tree.process_frame
		if task_id != _task_generation:
			return
	if path.contains("game_world"):
		var current_scene := tree.current_scene
		if current_scene != null and current_scene.has_method("is_world_initialized"):
			var wait_started: int = Time.get_ticks_msec()
			while is_instance_valid(current_scene) and tree.current_scene == current_scene and not bool(current_scene.call("is_world_initialized")):
				if task_id != _task_generation:
					return
				if current_scene.has_method("get_loading_status"):
					_tip.text = str(current_scene.call("get_loading_status"))
				if Time.get_ticks_msec() - wait_started >= WORLD_INIT_TIMEOUT_MS:
					var world_timeout := "تجاوز تجهيز العالم أربع دقائق. قد يكون أحد الموارد أو مراحل البناء متوقفاً. لم تبدأ المباراة الجماعية."
					transition_failed.emit(path, ERR_TIMEOUT)
					show_failure(world_timeout)
					return
				await tree.process_frame
				if task_id != _task_generation:
					return
		last_load_ms = Time.get_ticks_msec() - started
	_transition_tween = create_tween()
	_transition_tween.tween_property(_root, "modulate:a", 0.0, 0.30)
	await _transition_tween.finished
	if task_id != _task_generation:
		return
	_transition_tween = null
	_root.visible = false
	_root.modulate.a = 1.0
	_busy = false
	transition_finished.emit(path)

func _return_to_menu() -> void:
	_task_generation += 1
	if _transition_tween != null and _transition_tween.is_running():
		_transition_tween.kill()
	_transition_tween = null
	if is_instance_valid(NetworkManager):
		NetworkManager.leave_room()
	var tree := get_tree()
	if tree.current_scene != null and tree.current_scene.scene_file_path == "res://scenes/main_menu.tscn":
		_busy = false
		_root.visible = false
		_root.modulate.a = 1.0
		return
	# استخدم مسار Loader نفسه للعودة؛ بذلك لا تُترك طبقة التحميل عالقة فوق القائمة.
	_busy = false
	_tip.text = "جارٍ العودة إلى القائمة الرئيسية…"
	_return_button.visible = false
	call_deferred("go", "res://scenes/main_menu.tscn")
