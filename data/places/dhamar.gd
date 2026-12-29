class_name Gov_dhamar
extends RefCounted
## بيانات محافظة ذمار — مفصولة عن كود البناء (مبنية على الجغرافيا اليمنية الحقيقية).

const DATA := {
	"id": "dhamar",
	"name": "ذمار",
	"capital": "ذمار",
	"world_km": Vector2(5.6, 70.4),
	"biome": "highlands",
	"house_style": "mountain_stone",
	"tint": Color(0.72, 0.62, 0.48),
	"description": "هضبة زراعية مرتفعة تشتهر بالعقيق والخيول العربية والضيافة.",
	"island": false,
	"has_airport": false,
	"airport_name": "",
	"towns": [
	{"name": "معبر", "world_km": Vector2(-0.6, 62.7), "size": "large"},
	{"name": "ضوران آنس", "world_km": Vector2(-7.5, 74.2), "size": "medium"},
	{"name": "عتمة", "world_km": Vector2(-6.4, 58.4), "size": "medium"},
	{"name": "وصاب", "world_km": Vector2(-4.4, 62.0), "size": "small"},
	],
}
