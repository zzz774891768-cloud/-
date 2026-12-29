class_name VehicleSpecs
extends RefCounted
## الجزء 10: مواصفات المركبات اليمنية الـ 7 (شاص، صالون، باص، دراجة، قلاب، وايت ماء، إسعاف).
## تشمل: التعليق مع المطبات، الانزلاق على الرمل والمطر، الوقود، البنشر، والإصلاح.

const SPECS := {
	"pickup": {
		"name": "بيك أب شاص", "max_speed": 26.0, "accel": 12.0, "fuel_l": 180.0,
		"burn_per_km": 0.14, "suspension": 1.15, "sand_grip": 0.90, "rain_grip": 0.78, "hp": 280,
	},
	"suv": {
		"name": "صالون دفع رباعي", "max_speed": 25.0, "accel": 11.5, "fuel_l": 140.0,
		"burn_per_km": 0.13, "suspension": 1.25, "sand_grip": 0.88, "rain_grip": 0.80, "hp": 300,
	},
	"bus": {
		"name": "باص أجرة", "max_speed": 21.0, "accel": 7.5, "fuel_l": 120.0,
		"burn_per_km": 0.16, "suspension": 1.0, "sand_grip": 0.72, "rain_grip": 0.70, "hp": 320,
	},
	"motorcycle": {
		"name": "دراجة أجرة", "max_speed": 30.0, "accel": 16.0, "fuel_l": 16.0,
		"burn_per_km": 0.04, "suspension": 1.35, "sand_grip": 0.78, "rain_grip": 0.62, "hp": 130,
	},
	"dump_truck": {
		"name": "قلاب", "max_speed": 17.0, "accel": 5.5, "fuel_l": 240.0,
		"burn_per_km": 0.28, "suspension": 0.85, "sand_grip": 0.70, "rain_grip": 0.68, "hp": 450,
	},
	"water_tanker": {
		"name": "وايت ماء", "max_speed": 18.0, "accel": 5.8, "fuel_l": 220.0,
		"burn_per_km": 0.25, "suspension": 0.90, "sand_grip": 0.74, "rain_grip": 0.68, "hp": 420,
	},
	"ambulance": {
		"name": "إسعاف", "max_speed": 27.0, "accel": 12.5, "fuel_l": 110.0,
		"burn_per_km": 0.14, "suspension": 1.20, "sand_grip": 0.82, "rain_grip": 0.78, "hp": 260,
	},
}

static func get_spec(vehicle_id: String) -> Dictionary:
	return SPECS.get(vehicle_id, SPECS["pickup"])

static func surface_grip(vehicle_id: String, surface: String) -> float:
	var sp := get_spec(vehicle_id)
	match surface:
		"sand", "dirt": return float(sp["sand_grip"])
		"wet": return float(sp["rain_grip"])
	return 1.0
