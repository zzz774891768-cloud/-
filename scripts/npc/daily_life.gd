class_name DailyLife
extends RefCounted
## الجزء 7: نظام الحياة اليومية والجدول الزمني للشخصيات اليمنية (NPC) حسب وقت اللعبة ويوم الجمعة.
## قاعدة حماية: الأطفال والمصلون محميون تماماً ولا يمكن إيذاؤهم بأي سلاح أو سيارة أو انفجار.

enum Period { FAJR, MORNING, DUHA, DHUHR, ASR, MAGHRIB_ISHA, NIGHT, FRIDAY_PRAYER }

const ROLES := [
	"worshipper", "imam", "student", "teacher", "shopkeeper",
	"builder", "farmer", "shepherd", "fisherman", "guard", "child", "market_woman",
]

const PROTECTED_ROLES := ["child", "worshipper", "imam", "student"]

## تحديد الفترة الزمنية من ساعة اليوم (0.0 .. 24.0) ويوم الجمعة
static func current_period(hour: float, is_friday: bool = false) -> int:
	if is_friday and hour >= 11.0 and hour < 13.5:
		return Period.FRIDAY_PRAYER
	if hour >= 4.5 and hour < 6.0: return Period.FAJR
	if hour >= 6.0 and hour < 8.5: return Period.MORNING
	if hour >= 8.5 and hour < 11.5: return Period.DUHA
	if hour >= 11.5 and hour < 14.5: return Period.DHUHR
	if hour >= 14.5 and hour < 17.8: return Period.ASR
	if hour >= 17.8 and hour < 21.0: return Period.MAGHRIB_ISHA
	return Period.NIGHT

static func activity_for(role: String, period: int) -> String:
	if period == Period.FRIDAY_PRAYER:
		return "mosque" if role != "guard" else "patrol"
	match period:
		Period.FAJR:
			if role in ["worshipper", "imam"]: return "mosque"
			if role == "shopkeeper": return "open_bakery"
			return "home"
		Period.MORNING:
			if role in ["student", "teacher"]: return "school"
			if role in ["shopkeeper", "builder", "farmer", "fisherman"]: return "work"
			return "street"
		Period.DUHA:
			if role in ["student", "teacher"]: return "classroom"
			if role in ["shopkeeper", "market_woman"]: return "market"
			return "work"
		Period.DHUHR:
			if role in ["worshipper", "imam"]: return "mosque"
			if role in ["student", "child"]: return "go_home"
			return "lunch"
		Period.ASR:
			if role == "child": return "play"
			if role in ["market_woman", "shopkeeper"]: return "market_busy"
			return "maqyal"
		Period.MAGHRIB_ISHA:
			if role in ["worshipper", "imam"]: return "mosque"
			if role == "shopkeeper": return "close_shop"
			return "cafe"
		Period.NIGHT:
			return "patrol" if role == "guard" else "home"
	return "home"

## فحص الحماية المطلقة للأطفال والمصلين والطلاب
static func is_protected_role(role: String) -> bool:
	return PROTECTED_ROLES.has(role)

## كثافة الناس حسب قوة الجهاز للحفاظ على 30+ إطاراً في الثانية
static func max_npcs_for_device(low_end: bool) -> int:
	return 14 if low_end else 36

## اللباس التقليدي والتحية حسب المنطقة
static func regional_profile(gov_id: String) -> Dictionary:
	match gov_id:
		"amanat_alasimah", "sanaa_gov", "amran", "dhamar":
			return {"attire": "ثوب وجنبية (ستارة صنعانية)", "greeting": "حيّاك الله يا أخي، شرّفتنا"}
		"hodeidah", "raymah":
			return {"attire": "معوز ولبس تهامي خفيف", "greeting": "يا هلا وسهلا في تهامة"}
		"aden", "lahj", "abyan":
			return {"attire": "معوز وقميص ساحلي", "greeting": "هلا ومرحبا يا حبيب"}
		"hadramout", "shabwah", "mahrah":
			return {"attire": "ثوب ومعوز حضرمي", "greeting": "حياكم الله وبياكم في ديار الجود"}
		"socotra":
			return {"attire": "لبس سقطري بسيط", "greeting": "أهلاً بك في جزيرة سقطرى"}
	return {"attire": "ثوب ومعوز يمني", "greeting": "أهلاً وسهلاً بك"}
