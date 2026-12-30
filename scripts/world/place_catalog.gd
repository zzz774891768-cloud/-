class_name PlaceCatalog
extends RefCounted
## فهرس بيانات المحافظات منفصل عن كود إنشاء المجسمات.

const PROVINCE_FILES := [
	"res://data/places/amanat_al_asimah.gd",
	"res://data/places/sanaa.gd",
	"res://data/places/aden.gd",
	"res://data/places/taiz.gd",
	"res://data/places/ibb.gd",
	"res://data/places/dhamar.gd",
	"res://data/places/hudaydah.gd",
	"res://data/places/saada.gd",
	"res://data/places/hajjah.gd",
	"res://data/places/amran.gd",
	"res://data/places/al_jawf.gd",
	"res://data/places/marib.gd",
	"res://data/places/shabwah.gd",
	"res://data/places/hadramawt.gd",
	"res://data/places/al_mahrah.gd",
	"res://data/places/socotra.gd",
	"res://data/places/lahij.gd",
	"res://data/places/aby_an.gd",
	"res://data/places/dhale.gd",
	"res://data/places/al_bayda.gd",
	"res://data/places/al_mah_wit.gd",
	"res://data/places/raymah.gd"
]

static func get_all_provinces() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for path in PROVINCE_FILES:
		var script := load(str(path)) as Script
		if script == null:
			push_warning("تعذر تحميل بيانات المحافظة: " + str(path))
			continue
		var provider = script.new()
		if provider == null or not provider.has_method("get_data"):
			continue
		var data = provider.call("get_data")
		if data is Dictionary:
			result.append(data)
	return result

static func get_province(province_id: String) -> Dictionary:
	for province in get_all_provinces():
		if str(province.get("id", "")) == province_id:
			return province
	return {}
