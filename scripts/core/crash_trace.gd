extends Node
## يسجّل آخر حدث مهم. إن خرج التطبيق فجأة يظهر الحدث في القائمة عند التشغيل التالي.

const PATH := "user://trace.cfg"

var last_crash: String = ""
var _event: String = ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK and not bool(cfg.get_value("run", "clean", true)):
		last_crash = str(cfg.get_value("run", "event", ""))
	mark("تشغيل اللعبة")

# يُكتب عند تغيّر الحدث فقط حتى لا يبطئ اللعب
func mark(event: String) -> void:
	if event == _event:
		return
	_event = event
	_write(false)

func _write(clean: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("run", "event", _event)
	cfg.set_value("run", "clean", clean)
	cfg.save(PATH)

func _notification(what: int) -> void:
	# إيقاف Android للتطبيق في الخلفية ليس إغلاقاً سليماً؛ اترك علامة التشغيل
	# غير مكتملة حتى نعرف عند الفتح التالي إن كان النظام قد قتل العملية.
	if what == NOTIFICATION_APPLICATION_PAUSED:
		mark("انتقال التطبيق إلى الخلفية")
		_write(false)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		mark("عودة التطبيق من الخلفية")
		_write(false)
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_write(true)

func _exit_tree() -> void:
	_write(true)
