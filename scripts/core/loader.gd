extends CanvasLayer
## شاشة تحميل بين المشاهد مع نصيحة عشوائية.

signal transition_failed(path: String, error_code: int)

const TIPS := [
	"انحنِ خلف السواتر لتقلّ فرصة اكتشافك.",
	"طوّر المدن ليزيد دخلك كل 30 ثانية.",
	"العلامة الحمراء تعني قنبلة: ابتعد فوراً.",
	"المدرّع يتحمّل أكثر، والكشاف أسرع.",
	"ادخل المباني واصعد: الغنائم في الأعلى.",
]
var _root: ColorRect
var _tip: Label
var _busy := false
var last_load_ms: int = 0

func _ready() -> void:
	layer = 100
	get_window().theme = UITheme.build_theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = ColorRect.new()
	_root.color = Color(0.03, 0.04, 0.07)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_root.add_child(v)
	v.add_child(UITheme.make_label("جارٍ التحميل…", 34, UITheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	_tip = UITheme.make_label("", 18, UITheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_tip)

func is_busy() -> bool:
	return _busy

func go(path: String) -> void:
	if _busy:
		return
	if path.strip_edges().is_empty() or not ResourceLoader.exists(path):
		push_error("مسار المشهد غير موجود: %s" % path)
		transition_failed.emit(path, ERR_FILE_NOT_FOUND)
		return
	_busy = true
	CrashTrace.mark("تحميل: " + path.get_file())
	_tip.text = TIPS.pick_random()
	_root.visible = true
	_root.modulate.a = 1.0
	var tree := get_tree()
	for i in range(2):
		await tree.process_frame
	tree.paused = false
	var started: int = Time.get_ticks_msec()
	var change_error: Error = tree.change_scene_to_file(path)
	if change_error != OK:
		push_error("فشل الانتقال إلى %s: %s" % [path, error_string(change_error)])
		_tip.text = "تعذر فتح الصفحة المطلوبة. يمكنك المحاولة مرة أخرى."
		transition_failed.emit(path, change_error)
		await _show_transition_error()
		_busy = false
		return
	# لا نعتمد على عدد ثابت من الإطارات؛ ننتظر إشارة Godot عند جاهزية المشهد الجديد.
	await tree.scene_changed
	if path.contains("game_world"):
		var current_scene := tree.current_scene
		if current_scene != null and current_scene.has_method("wait_until_initialized"):
			await current_scene.call("wait_until_initialized")
		last_load_ms = Time.get_ticks_msec() - started
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.30)
	await tw.finished
	_root.visible = false
	_root.modulate.a = 1.0
	_busy = false

func _show_transition_error() -> void:
	# إظهار رسالة الخطأ لفترة قصيرة مع إبقاء المشهد الحالي قابلاً للاستخدام.
	for i in range(36):
		await get_tree().process_frame
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.25)
	await tw.finished
	_root.visible = false
	_root.modulate.a = 1.0
