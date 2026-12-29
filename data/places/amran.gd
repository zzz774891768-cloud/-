class_name Gov_amran
extends RefCounted
## بيانات محافظة عمران — مفصولة عن كود البناء (مبنية على الجغرافيا اليمنية الحقيقية).

const DATA := {
	"id": "amran",
	"name": "عمران",
	"capital": "عمران",
	"world_km": Vector2(-21.8, -27.2),
	"biome": "highlands",
	"house_style": "mountain_stone",
	"tint": Color(0.76, 0.66, 0.5),
	"description": "هضبة مرتفعة وبيوت حجرية متماسكة وأسوار تاريخية ومقايل جبلية.",
	"island": false,
	"has_airport": false,
	"airport_name": "",
	"towns": [
	{"name": "ثلا", "world_km": Vector2(-17.4, -11.8), "size": "large"},
	{"name": "شهارة", "world_km": Vector2(-5.2, -24.5), "size": "medium"},
	{"name": "حوث", "world_km": Vector2(-21.2, -14.5), "size": "medium"},
	{"name": "خمر", "world_km": Vector2(-22.5, -11.5), "size": "small"},
	{"name": "ريدة", "world_km": Vector2(-34.4, -40.7), "size": "small"},
	],
}
