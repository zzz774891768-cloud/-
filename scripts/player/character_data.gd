class_name CharacterData
extends RefCounted
## الشخصيات الثلاث وخصائصها. يُحفظ الاختيار في user://character.cfg

const SAVE_PATH := "user://character.cfg"
const CHARACTERS := [
	{"name": "المقتحم", "hp": 100, "armor": 50, "speed": 7.2, "sprint": 10.6, "jump": 7.2},
	{"name": "الكشاف", "hp": 80, "armor": 25, "speed": 8.2, "sprint": 12.2, "jump": 8.0},
	{"name": "المدرّع", "hp": 140, "armor": 100, "speed": 6.0, "sprint": 8.6, "jump": 6.4},
]

static func selected() -> int:
	var c := ConfigFile.new()
	if c.load(SAVE_PATH) != OK:
		return 0
	return clampi(int(c.get_value("character", "index", 0)), 0, CHARACTERS.size() - 1)

static func cycle() -> String:
	var c := ConfigFile.new()
	var next := (selected() + 1) % CHARACTERS.size()
	c.set_value("character", "index", next)
	c.save(SAVE_PATH)
	return str(CHARACTERS[next]["name"])

static func select(index: int) -> void:
	var c := ConfigFile.new()
	c.set_value("character", "index", clampi(index, 0, CHARACTERS.size() - 1))
	c.save(SAVE_PATH)

static func current_name() -> String:
	return str(CHARACTERS[selected()]["name"])
