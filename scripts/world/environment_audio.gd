class_name EnvironmentAudio
extends RefCounted
## الجزء 11: البيئة اليمنية (ليل ونهار، طقس، غطاء نباتي، حيوانات، وأصوات محيطية).

enum Weather { CLEAR, DUST, SANDSTORM, MOUNTAIN_FOG, RAIN }

const FLORA_BY_BIOME := {
	"mountains": ["بن", "مدرجات زراعية", "سدر", "قات"],
	"highlands": ["سدر", "طلح", "زيتون بري"],
	"tihama": ["نخيل", "سدر", "أراك"],
	"desert": ["طلح", "أشواك صحراوية", "نخيل الواحات"],
	"wadi": ["نخيل وادي حضرموت", "سدر"],
	"coastal": ["نخيل ساحلي", "مانغروف"],
	"socotra": ["دم الأخوين", "زهرة الصحراء"],
}

const WILDLIFE := ["غنم", "إبل", "حمير", "طيور"]

const AMBIENT_CUES := {
	"mosque": "أذان وصوت تلاوة هادئ",
	"market": "ضجيج السوق الشعبي والباعة",
	"school": "جرس المدرسة وأصوات الطلاب",
	"coastal": "صوت أمواج البحر",
	"desert": "صفير الريح الصحراوية",
}

static func sun_elevation_deg(hour: float) -> float:
	if hour < 5.5 or hour > 18.5:
		return -25.0
	return sin(((hour - 5.5) / 13.0) * PI) * 72.0

static func weather_for_biome(biome: String, hour: float) -> int:
	if biome == "mountains" and (hour < 8.0 or hour > 16.5):
		return Weather.MOUNTAIN_FOG
	if biome == "desert" and hour >= 13.0 and hour <= 16.0:
		return Weather.DUST
	return Weather.CLEAR
