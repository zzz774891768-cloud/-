extends Node
## يحمّل كل ملفات GDScript ويفشل إن وُجد خطأ ترجمة.
## من المحرر: افتح tools/check.tscn واضغط F6.

var _failed: Array[String] = []
var _count: int = 0

func _ready() -> void:
	_scan("res://scripts")
	_scan("res://tools")
	if _failed.is_empty():
		print("CHECK OK: %d scripts" % _count)
		get_tree().quit(0)
	else:
		for path in _failed:
			printerr("CHECK FAILED: " + path)
		get_tree().quit(1)

func _scan(folder: String) -> void:
	for sub in DirAccess.get_directories_at(folder):
		_scan(folder + "/" + sub)
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".gd"):
			continue
		_count += 1
		var path: String = folder + "/" + file
		var script := load(path) as GDScript
		if script == null or not script.can_instantiate():
			_failed.append(path)
