class_name RoadNetwork
extends RefCounted
## الجزء 4: شبكة الطرق المتصلة بالكامل عبر جميع المحافظات البرية الـ 21 (سقطرى عبر المطار والقارب).
## تشمل الطرق السريعة، الرئيسية، المنعطفات الجبلية (نقيل سمارة، نقيل يسلح)، المطبات، والاستراحات.

const REGISTRY := preload("res://data/places/yemen_registry.gd")

enum RoadType { HIGHWAY, PRIMARY, STREET, ALLEY, DIRT, MOUNTAIN_PASS }
enum BumpType { ASPHALT, RUBBER, SPIKE, RANDOM }

## خطوط الطرق الرئيسية بين مراكز المحافظات (كل محافظة برية متصلة بالشبكة)
const LINKS := [
	["amanat_alasimah", "amran", RoadType.HIGHWAY, ""],
	["amran", "saada", RoadType.HIGHWAY, ""],
	["amran", "mahwit", RoadType.MOUNTAIN_PASS, "طريق المحويت الجبلي"],
	["mahwit", "hajjah", RoadType.MOUNTAIN_PASS, "طريق حجة الجبلي"],
	["amran", "hajjah", RoadType.PRIMARY, ""],
	["hajjah", "hodeidah", RoadType.PRIMARY, ""],
	["amanat_alasimah", "sanaa_gov", RoadType.MOUNTAIN_PASS, "طريق مناخة - حراز"],
	["sanaa_gov", "hodeidah", RoadType.PRIMARY, ""],
	["sanaa_gov", "raymah", RoadType.MOUNTAIN_PASS, "طريق ريمة الجبلي"],
	["raymah", "hodeidah", RoadType.PRIMARY, ""],
	["amanat_alasimah", "dhamar", RoadType.HIGHWAY, "نقيل يسلح"],
	["dhamar", "ibb", RoadType.MOUNTAIN_PASS, "نقيل سمارة"],
	["dhamar", "bayda", RoadType.PRIMARY, ""],
	["ibb", "taiz", RoadType.HIGHWAY, ""],
	["ibb", "dhale", RoadType.PRIMARY, ""],
	["dhale", "lahj", RoadType.PRIMARY, ""],
	["taiz", "hodeidah", RoadType.HIGHWAY, ""],
	["taiz", "lahj", RoadType.PRIMARY, ""],
	["lahj", "aden", RoadType.HIGHWAY, ""],
	["aden", "abyan", RoadType.HIGHWAY, ""],
	["abyan", "bayda", RoadType.MOUNTAIN_PASS, "طريق مكيراس الجبلي"],
	["abyan", "shabwah", RoadType.HIGHWAY, ""],
	["amanat_alasimah", "marib", RoadType.HIGHWAY, ""],
	["marib", "jawf", RoadType.PRIMARY, ""],
	["marib", "shabwah", RoadType.HIGHWAY, ""],
	["shabwah", "hadramout", RoadType.HIGHWAY, ""],
	["hadramout", "mahrah", RoadType.HIGHWAY, ""],
]

## أماكن المطبات القياسية حول المنشآت العامة ومداخل المدن
static func bump_profile_for_zone(zone_kind: String) -> Dictionary:
	match zone_kind:
		"school":
			return {"type": BumpType.RUBBER, "height": 0.14, "width": 1.6, "sign": "مطب — مدرسة"}
		"mosque":
			return {"type": BumpType.ASPHALT, "height": 0.12, "width": 2.0, "sign": "مطب — مسجد"}
		"market":
			return {"type": BumpType.ASPHALT, "height": 0.13, "width": 1.8, "sign": "مطب — سوق"}
		"city_entry":
			return {"type": BumpType.SPIKE, "height": 0.10, "width": 0.8, "sign": "نقطة تفتيش"}
	return {"type": BumpType.RANDOM, "height": 0.11, "width": 1.4, "sign": "مطب"}

## استراحات الطريق القياسية
static func highway_rest_stop_facilities() -> Array:
	return ["مطعم", "مسجد", "بقالة", "بنشر"]

## فحص آلي (BFS) يثبت أن جميع المحافظات البرية متصلة في شبكة واحدة دون انقطاع
static func verify_all_mainland_connected() -> Dictionary:
	var govs := REGISTRY.all_governorates()
	var adj: Dictionary = {}
	var mainland: Array = []
	for g in govs:
		var gid := str(g["id"])
		adj[gid] = []
		if not bool(g.get("island", false)):
			mainland.append(gid)
	for link in LINKS:
		var a := str(link[0])
		var b := str(link[1])
		if adj.has(a) and adj.has(b):
			adj[a].append(b)
			adj[b].append(a)
	var visited: Dictionary = {}
	var queue: Array = ["amanat_alasimah"]
	visited["amanat_alasimah"] = true
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for nxt in adj.get(cur, []):
			if not visited.has(nxt):
				visited[nxt] = true
				queue.append(nxt)
	var disconnected: Array = []
	for gid in mainland:
		if not visited.has(gid):
			disconnected.append(gid)
	return {
		"ok": disconnected.is_empty(),
		"mainland_count": mainland.size(),
		"connected_count": visited.size(),
		"disconnected": disconnected,
	}

static func road_width_m(road_type: int) -> float:
	match road_type:
		RoadType.HIGHWAY: return 14.0
		RoadType.PRIMARY: return 10.5
		RoadType.MOUNTAIN_PASS: return 8.5
		RoadType.STREET: return 7.5
		RoadType.DIRT: return 6.0
		RoadType.ALLEY: return 3.6
	return 8.0
