class_name Missions
extends RefCounted
## قائمة المهام وتعريف المهمة الحالية. بعدها «عقود» لا تنتهي.

const LIST := [
	{"type": "kills", "goal": 5, "reward": 150, "text": "أقصِ 5 أعداء"},
	{"type": "visit", "goal": 3, "reward": 200, "text": "زر المدن الثلاث"},
	{"type": "roof", "goal": 3, "reward": 250, "text": "اصعد إلى 3 أسطح مختلفة"},
	{"type": "airdrop", "goal": 1, "reward": 200, "text": "التقط إمداداً جوياً"},
	{"type": "drive", "goal": 600, "reward": 250, "text": "قد مركبة 600 متر"},
	{"type": "headshots", "goal": 5, "reward": 350, "text": "حقّق 5 إصابات رأس"},
	{"type": "develop", "goal": 3, "reward": 400, "text": "ارفع مجموع مستويات المدن إلى 3"},
	{"type": "kills", "goal": 30, "reward": 600, "text": "أقصِ 30 عدواً"},
	{"type": "airdrop", "goal": 3, "reward": 500, "text": "التقط 3 إمدادات جوية"},
	{"type": "develop", "goal": 9, "reward": 1500, "text": "طوّر المدن الثلاث بالكامل"},
]

static func current() -> Dictionary:
	var i := Progress.mission_index()
	if i < LIST.size():
		return LIST[i]
	var n := i - LIST.size()
	var goal := 15 + 5 * n
	return {"type": "kills", "goal": goal, "reward": 300 + 50 * n, "text": "عقد: أقصِ %d عدواً" % goal}
