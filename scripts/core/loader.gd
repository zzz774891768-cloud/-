extends CanvasLayer
## شاشة تحميل بين المشاهد مع نصيحة عشوائية.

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

func go(path: String) -> void:
	if _busy:
		return
	_busy = true
	CrashTrace.mark("تحميل: " + path.get_file())
	_tip.text = TIPS.pick_random()
	_root.visible = true
	_root.modulate.a = 1.0
	for i in range(3):
		await get_tree().process_frame
	get_tree().paused = false
	var started: int = Time.get_ticks_msec()
	get_tree().change_scene_to_file(path)
	for i in range(4):
		await get_tree().process_frame
	if path.contains("game_world"):
		last_load_ms = Time.get_ticks_msec() - started
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.35)
	await tw.finished
	_root.visible = false
	_busy = false
