class_name YemenRegistry
extends RefCounted
## فهرس جميع محافظات اليمن الـ 22 وبلداتها وقراها (خريطة 600×600 كم).

const WORLD_SIZE_KM := 600.0
const WORLD_HALF_KM := 300.0

static func all_governorates() -> Array:
	return [
	preload("res://data/places/amanat_alasimah.gd").DATA,
	preload("res://data/places/sanaa_gov.gd").DATA,
	preload("res://data/places/raymah.gd").DATA,
	preload("res://data/places/mahwit.gd").DATA,
	preload("res://data/places/amran.gd").DATA,
	preload("res://data/places/hajjah.gd").DATA,
	preload("res://data/places/saada.gd").DATA,
	preload("res://data/places/jawf.gd").DATA,
	preload("res://data/places/dhamar.gd").DATA,
	preload("res://data/places/ibb.gd").DATA,
	preload("res://data/places/taiz.gd").DATA,
	preload("res://data/places/hodeidah.gd").DATA,
	preload("res://data/places/bayda.gd").DATA,
	preload("res://data/places/dhale.gd").DATA,
	preload("res://data/places/lahj.gd").DATA,
	preload("res://data/places/abyan.gd").DATA,
	preload("res://data/places/aden.gd").DATA,
	preload("res://data/places/marib.gd").DATA,
	preload("res://data/places/shabwah.gd").DATA,
	preload("res://data/places/hadramout.gd").DATA,
	preload("res://data/places/mahrah.gd").DATA,
	preload("res://data/places/socotra.gd").DATA,
	]

static func find_by_id(gov_id: String) -> Dictionary:
	for g in all_governorates():
		if str(g.get("id", "")) == gov_id:
			return g
	return {}

static func search_places(query: String) -> Array:
	var q := query.strip_edges()
	var out := []
	for g in all_governorates():
		if q.is_empty() or str(g["name"]).contains(q) or str(g["capital"]).contains(q):
			out.append({"kind": "city", "gov_id": g["id"], "name": g["capital"], "region": g["name"], "world_km": g["world_km"]})
		for t in g["towns"]:
			if q.is_empty() or str(t["name"]).contains(q):
				out.append({"kind": "town", "gov_id": g["id"], "name": t["name"], "region": g["name"], "world_km": t["world_km"], "size": t["size"]})
	return out

static func total_town_count() -> int:
	var n := 0
	for g in all_governorates():
		n += (g["towns"] as Array).size()
	return n
