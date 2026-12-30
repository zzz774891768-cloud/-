class_name YemenWorld
extends RefCounted
## فهرس أطلس اسمي مع قطاع لعب محلي 4.4×4.4 كم. الإحداثيات الاسمية لا تعني أن كامل المساحة محمّلة وقابلة للقيادة.
## إحداثيات القطاعات العامة الجديدة موجودة في WorldSectorCoordinates؛ لم تُرحّل Snapshot LAN إليها بعد.

const WORLD_SIZE_KM := 500.0
const WORLD_HALF_KM := 250.0
const SECTOR_HALF_M := 2200.0

## المدن المبنية حاليًا داخل القطاع المحلي. بقية مراكز المحافظات في data/places ولا تُنشأ كقطاعات لعب بعد.
const CITIES := [
	{
		"id": "north",
		"architecture": "central_stone",
		"name": "عمران",
		"region": "المرتفعات الشمالية",
		"world_km": Vector2(0.0, -48.0),
		"pos": Vector3(0, 0, -680),
		"tint": Color(0.76, 0.66, 0.50),
		"greeting": "أهلاً بك في عمران — حيّاك الله",
		"custom": "تشتهر بالبيوت الحجرية العالية والمقايل الجبلية والترحيب الحار بالمسافرين.",
		"specialty": "القمح البلدي والعمارة الحجرية",
		"landmark": "بوابة عمران الحجرية",
	},
	{
		"id": "hajjah",
		"architecture": "mountain_stone",
		"name": "حجة",
		"region": "الشمال الغربي الجبلي",
		"world_km": Vector2(-72.0, -88.0),
		"pos": Vector3(-760, 0, -820),
		"tint": Color(0.70, 0.64, 0.52),
		"greeting": "مرحباً بك في حجة — قلعة الجبال",
		"custom": "بلاد الجبال الشاهقة والمدرجات الزراعية والضيافة الجبلية الأصيلة.",
		"specialty": "البن الجبلي والحصون التاريخية",
		"landmark": "قلعة القاهرة بحجة",
	},
	{
		"id": "saada",
		"architecture": "saada_mud",
		"name": "صعدة",
		"region": "أقصى الشمال",
		"world_km": Vector2(0.0, -195.0),
		"pos": Vector3(0, 0, -1620),
		"tint": Color(0.82, 0.62, 0.44),
		"greeting": "مرحباً بك في صعدة — دار الكرم والأصالة",
		"custom": "تشتهر بعمارة الطين التقليدية وأسواق الرمان والقهوة العربية.",
		"specialty": "الرمان الصعدي والعمارة الطينية",
		"landmark": "سور صعدة التاريخي",
	},
	{
		"id": "dhamar",
		"architecture": "central_stone",
		"name": "ذمار",
		"region": "الهضبة الوسطى",
		"world_km": Vector2(0.0, 95.0),
		"pos": Vector3(0, 0, 680),
		"tint": Color(0.72, 0.62, 0.48),
		"greeting": "حيّاك الله في ذمار — بلاد العلم والزراعة",
		"custom": "أهلها يرحّبون بالضيف بالقهوة والشاي بالنعناع، وتشتهر بتربية الخيول العربية.",
		"specialty": "العقيق والزراعة والخيول العربية",
		"landmark": "ميدان ذمار",
	},
	{
		"id": "ibb",
		"architecture": "mountain_stone",
		"name": "إب",
		"region": "اللواء الأخضر",
		"world_km": Vector2(0.0, 168.0),
		"pos": Vector3(0, 0, 1280),
		"tint": Color(0.34, 0.62, 0.36),
		"greeting": "يا هلا في إب الخضراء — جنة اليمن",
		"custom": "تتميز بأجوائها الماطرة ومدرجاتها الخضراء وأناشيد الترحيب والضيافة الريفية.",
		"specialty": "المدرجات الخضراء والعسل الجبلي",
		"landmark": "مدخل إب الأخضر",
	},
	{
		"id": "taiz",
		"architecture": "mountain_stone",
		"name": "تعز",
		"region": "المدينة الحالمة",
		"world_km": Vector2(-82.0, 185.0),
		"pos": Vector3(-780, 0, 1320),
		"tint": Color(0.66, 0.56, 0.44),
		"greeting": "أهلاً وسهلاً في تعز — المدينة الحالمة",
		"custom": "تشتهر بقلعة القاهرة والمقاهي الشعبية والحلويات التقليدية والثقافة والفنون.",
		"specialty": "البن والمقاهي الشعبية والفنون",
		"landmark": "مدخل قلعة القاهرة",
	},
	{
		"id": "aden",
		"architecture": "coastal",
		"name": "عدن",
		"region": "الساحل الجنوبي",
		"world_km": Vector2(0.0, 235.0),
		"pos": Vector3(0, 0, 1860),
		"tint": Color(0.30, 0.58, 0.78),
		"greeting": "هلا ومرحبا في عدن — ثغر اليمن الباسم",
		"custom": "عاداتها البحرية والساحلية الأصيلة، وتشتهر بشاي عدن الحليب والمأكولات البحرية.",
		"specialty": "الميناء البحري وشاي عدن",
		"landmark": "ميناء عدن",
	},
	{
		"id": "east",
		"architecture": "desert_mud",
		"name": "مأرب",
		"region": "الإقليم الشرقي",
		"world_km": Vector2(148.0, -24.0),
		"pos": Vector3(840, 0, -220),
		"tint": Color(0.84, 0.68, 0.40),
		"greeting": "أرحبوا في مأرب — أرض سبأ والتاريخ",
		"custom": "تشتهر بالضيافة البدوية الأصيلة، والقهوة بالهيل، وقوافل الصحراء نحو السد التاريخي.",
		"specialty": "سد مأرب والتراث السبئي",
		"landmark": "بوابة سبأ",
	},
	{
		"id": "shabwah",
		"architecture": "desert_mud",
		"name": "شبوة (عتق)",
		"region": "الجنوب الشرقي",
		"world_km": Vector2(168.0, 148.0),
		"pos": Vector3(1140, 0, 980),
		"tint": Color(0.80, 0.64, 0.42),
		"greeting": "حيّاك الله في شبوة — أرض العز والبادية",
		"custom": "تشتهر بكرم البادية، والعسل الجرداني، والطرق الصحراوية الواسعة.",
		"specialty": "العسل الجرداني والتراث القبلي",
		"landmark": "مدخل عتق",
	},
	{
		"id": "hadramout",
		"architecture": "hadhrami_tower",
		"name": "حضرموت (المكلا)",
		"region": "أقصى الشرق والساحل",
		"world_km": Vector2(235.0, 62.0),
		"pos": Vector3(1720, 0, 320),
		"tint": Color(0.88, 0.84, 0.74),
		"greeting": "يا مرحبا في حضرموت — ديار الجود والتجارة",
		"custom": "تشتهر بأدب الترحيب الحضرمي، والمندي، والعسل الدوعني، والمباني البيضاء العالية.",
		"specialty": "العسل الدوعني والتجارة البحرية",
		"landmark": "كورنيش المكلا",
	},
	{
		"id": "west",
		"architecture": "tihama",
		"name": "الحديدة",
		"region": "ساحل تهامة الغربي",
		"world_km": Vector2(-192.0, 22.0),
		"pos": Vector3(-1540, 0, 200),
		"tint": Color(0.42, 0.68, 0.66),
		"greeting": "حياك في الحديدة — عروس البحر الأحمر",
		"custom": "تشتهر بالموسيقى التهامية والأزياء الخفيفة البيضاء وأسواق السمك الطازج على الساحل.",
		"specialty": "الصيد البحري وأسواق تهامة",
		"landmark": "ميناء الحديدة",
	},
]

## قرى نموذجية مبنية داخل القطاع الحالي؛ بقية البلدات محفوظة في فهرس data/places.
const VILLAGES := [
	{"name": "قرية شبام كوكبان", "architecture": "mountain_stone", "house_count": 7, "region": "طريق عمران", "world_km": Vector2(-18.0, -32.0), "pos": Vector3(-120, 0, -480), "custom": "قرية حجرية جبلية تشتهر بالكرم والخبز البلدي."},
	{"name": "قرية حوث", "architecture": "central_stone", "house_count": 7, "region": "طريق صعدة", "world_km": Vector2(14.0, -118.0), "pos": Vector3(120, 0, -1080), "custom": "استراحة مسافرين عريقة على الطريق الشمالي."},
	{"name": "قرية المحويت", "architecture": "mountain_stone", "house_count": 7, "region": "طريق حجة", "world_km": Vector2(-42.0, -56.0), "pos": Vector3(-420, 0, -540), "custom": "قرية خضراء معلّقة على قمم الجبال الغربية."},
	{"name": "قرية حدة", "architecture": "sanaani_tower", "house_count": 7, "region": "جنوب صنعاء", "world_km": Vector2(8.0, 22.0), "pos": Vector3(110, 0, 310), "custom": "تشتهر بالبساتين الخضراء والمطاعم التقليدية."},
	{"name": "قرية يريم", "architecture": "mountain_stone", "house_count": 7, "region": "بين ذمار وإب", "world_km": Vector2(-12.0, 128.0), "pos": Vector3(-115, 0, 960), "custom": "أرض زراعية مرتفعة بأجواء باردة وترحيب جميل."},
	{"name": "قرية السدة", "architecture": "mountain_stone", "house_count": 7, "region": "ريف إب", "world_km": Vector2(24.0, 152.0), "pos": Vector3(240, 0, 1140), "custom": "شلالات موسمية ومدرجات زراعية كثيفة."},
	{"name": "قرية المخا", "architecture": "tihama", "house_count": 7, "region": "طريق الساحل", "world_km": Vector2(-132.0, 168.0), "pos": Vector3(-1080, 0, 620), "custom": "قرية ساحلية تاريخية مرتبطة بتجارة البن اليمني."},
	{"name": "قرية زبيد", "architecture": "tihama", "house_count": 7, "region": "سهل تهامة", "world_km": Vector2(-126.0, 48.0), "pos": Vector3(-980, 0, 110), "custom": "بلدة تاريخية عريقة بمبانيها الطينية البيضاء."},
	{"name": "قرية باجل", "architecture": "tihama", "house_count": 7, "region": "طريق الحديدة", "world_km": Vector2(-94.0, 14.0), "pos": Vector3(-720, 0, -110), "custom": "نقطة توقف نشطة على خط الحديدة السريع."},
	{"name": "قرية صرواح", "architecture": "desert_mud", "house_count": 7, "region": "طريق مأرب", "world_km": Vector2(88.0, -14.0), "pos": Vector3(520, 0, -120), "custom": "موقع أثري عريق على درب القوافل نحو مأرب."},
	{"name": "قرية بيحان", "architecture": "desert_mud", "house_count": 7, "region": "طريق شبوة", "world_km": Vector2(126.0, 86.0), "pos": Vector3(840, 0, 560), "custom": "واحة تاريخية بين مأرب وشبوة."},
	{"name": "قرية تريم", "architecture": "hadhrami_tower", "house_count": 7, "region": "وادي حضرموت", "world_km": Vector2(198.0, 38.0), "pos": Vector3(1320, 0, 140), "custom": "قرية وادٍ هادئة تشتهر بالعمارة الطينية البيضاء."},
	{"name": "قرية شبام حضرموت", "architecture": "hadhrami_tower", "house_count": 7, "region": "وادي حضرموت", "world_km": Vector2(184.0, 48.0), "pos": Vector3(1220, 0, 290), "custom": "تشتهر بأبراجها الطينية العالية المتلاصقة."},
	{"name": "قرية لحج", "architecture": "coastal", "house_count": 7, "region": "شمال عدن", "world_km": Vector2(-16.0, 208.0), "pos": Vector3(-140, 0, 1580), "custom": "واحة خضراء مشهورة بالفنون الشعبية والزراعة."},
]

## 14 محطة وقود على امتداد خطوط السفر الـ 500 كم
const GAS_STATIONS := [
	{"name": "محطة صنعاء الشرقية", "world_km": Vector2(18.0, 0.0), "pos": Vector3(420, 0, 26)},
	{"name": "محطة صنعاء الغربية", "world_km": Vector2(-24.0, 0.0), "pos": Vector3(-420, 0, -26)},
	{"name": "محطة خط عمران", "world_km": Vector2(0.0, -26.0), "pos": Vector3(26, 0, -420)},
	{"name": "محطة خط حجة", "world_km": Vector2(-56.0, -68.0), "pos": Vector3(-560, 0, -640)},
	{"name": "محطة خط صعدة", "world_km": Vector2(0.0, -140.0), "pos": Vector3(-26, 0, -1180)},
	{"name": "محطة خط ذمار", "world_km": Vector2(0.0, 48.0), "pos": Vector3(26, 0, 360)},
	{"name": "محطة خط إب", "world_km": Vector2(0.0, 138.0), "pos": Vector3(26, 0, 1020)},
	{"name": "محطة خط إب - تعز", "world_km": Vector2(-46.0, 176.0), "pos": Vector3(-380, 0, 1254)},
	{"name": "محطة خط عدن", "world_km": Vector2(0.0, 204.0), "pos": Vector3(26, 0, 1540)},
	{"name": "محطة خط مأرب", "world_km": Vector2(96.0, -16.0), "pos": Vector3(620, 0, -26)},
	{"name": "محطة خط شبوة", "world_km": Vector2(148.0, 112.0), "pos": Vector3(980, 0, 654)},
	{"name": "محطة خط مأرب - حضرموت", "world_km": Vector2(188.0, 26.0), "pos": Vector3(1240, 0, 38)},
	{"name": "محطة خط باجل", "world_km": Vector2(-118.0, 18.0), "pos": Vector3(-860, 0, -26)},
	{"name": "محطة خط الحديدة الساحلي", "world_km": Vector2(-162.0, 20.0), "pos": Vector3(-1240, 0, 26)},
]

## لوحات الإرشاد على الخط السريع تُظهر المسافات الحقيقية بالكيلومتر
const HIGHWAY_SIGNS := [
	[Vector3(12, 0, -260), 180.0, "عمران ↑ 48 كم  |  صعدة ↑ 195 كم"],
	[Vector3(12, 0, -980), 180.0, "صعدة ↑ 85 كم  |  قرية حوث ↑ 12 كم"],
	[Vector3(12, 0, 260), 0.0, "ذمار ↑ 95 كم  |  إب ↑ 168 كم  |  عدن ↑ 235 كم"],
	[Vector3(12, 0, 960), 0.0, "إب ↑ 40 كم  |  عدن ↑ 107 كم  |  تعز ← 82 كم"],
	[Vector3(220, 0, 12), 90.0, "مأرب ↑ 148 كم  |  حضرموت ↑ 243 كم"],
	[Vector3(980, 0, 12), 90.0, "تريم ↑ 50 كم  |  حضرموت (المكلا) ↑ 95 كم"],
	[Vector3(-220, 0, -12), -90.0, "باجل ↑ 70 كم  |  الحديدة ↑ 192 كم"],
	[Vector3(-220, 0, 1200), -90.0, "تعز (المدينة الحالمة) ↑ 46 كم"],
	[Vector3(480, 0, 320), 45.0, "شبوة (عتق) ↑ 115 كم"],
	[Vector3(-420, 0, -420), -45.0, "حجة ↑ 44 كم"],
]

static func get_city_by_id(city_id: String) -> Dictionary:
	for c in CITIES:
		if str(c["id"]) == city_id:
			return c
	return {}

static func km_distance(a: Vector2, b: Vector2) -> float:
	return a.distance_to(b)

static func local_to_world_km(local_pos: Vector3) -> Vector2:
	# تحويل فهرسي تقريبي للقطاع النشط فقط؛ لا يمثل إحداثيات GPS أو مسافة جغرافية حقيقية.
	return Vector2(local_pos.x, local_pos.z) * (WORLD_HALF_KM / SECTOR_HALF_M)

static func world_km_to_local(km_pos: Vector2) -> Vector3:
	var s := SECTOR_HALF_M / WORLD_HALF_KM
	return Vector3(km_pos.x * s, 0.0, km_pos.y * s)
