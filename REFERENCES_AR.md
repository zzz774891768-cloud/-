# مراجع جغرافية وبصرية — لعبة الراشدي 8.0.53

هذه المراجع استُخدمت للتحقق الأولي من أسماء الأماكن ومراكزها وسمات العمارة والطبيعة. الصور ومقاطع الفيديو ليست ملفات مضمّنة في اللعبة؛ لا يجوز استخراجها وإعادة توزيعها دون إذن أصحاب الحقوق.

## العمارة والتراث

- [UNESCO — مدينة صنعاء القديمة](https://whc.unesco.org/en/list/385/): مرجع للبيوت البرجية متعددة الطوابق، موقع المدينة في وادٍ جبلي، وتنوع البناء التاريخي.
- [UNESCO — مدينة شبام القديمة وسورها](https://whc.unesco.org/en/list/192): مرجع لنمط الأبراج الطينية المتلاصقة والتخطيط الحضري العمودي داخل السور.
- [UNESCO — Yemen Heritage Series: Old Town of Al Mahwit](https://www.unesco.org/archives/multimedia/document-5429): فيلم وثائقي قصير عن المحويت، منشور سنة 2020. صفحة UNESCO تنص على أن الحقوق لدى UNESCO، لذلك لا تُضمّن نسخة الفيديو في الحزمة.

## الصور والفيديوهات المرجعية

تمت مراجعة نتائج الصور حول: مدرجات ريمة وقرى الجعفرية/كسمة، قرى المحويت وحجة المعلقة على الجبال، قرى حراز الحجرية، أبراج شبام حضرموت، عمارة زبيد التهامية، وسواحل سقطرى. هذه مراجع شكلية عامة، وليست مسحاً هندسياً لكل قرية.

- [Raymah: Yemen's Hidden Paradise Between Mountains and Valleys](https://www.youtube.com/watch?v=VGZX81Eg-CI): مشاهد من ريمة ومدرجاتها وأوديتها.
- [Yemen from Above — The Hanging Villages, Part 1](https://www.youtube.com/watch?v=P_ALETFPpzI): لقطات جوية لقرى جبلية في المحويت وحجة.

## الإحداثيات والأسماء

- [GeoNames — أكبر مدن اليمن](https://www.geonames.org/YE/largest-cities-in-yemen.html): مرجع إحداثيات صنعاء، عدن، تعز، إب، الحديدة، المكلا، ذمار، عمران، زبيد، صعدة، وباجل.
- [GeoNames — الجبين، ريمة](https://www.geonames.org/401043/al-jabin.html): مرجع إحداثية الجبين.
- [GeoNames — المحويت](https://www.geonames.org/78977/al-mahwit.html)، [البيضاء](https://www.geonames.org/79836)، [زنجبار](https://www.geonames.org/69426)، [عتق](https://www.geonames.org/77726/ataq.html)، [مأرب](https://www.geonames.org/72968/ma-rib.html)، [الغيضة](https://www.geonames.org/79700/al-ghay-ah.html)، [لحج](https://www.geonames.org/73560/la-ij.html).
- [HDX / OpenStreetMap — طرق اليمن](https://geodiscovery.uwm.edu/catalog/hdx-f3f3cc68-1a28-4b96-a113-60eebe0ca9ef): مرجع ممكن لشبكة الطرق في مرحلة لاحقة. وصف المصدر ينبه إلى تفاوت تغطية الخرائط التطوعية وأن المناطق النائية قد تكون ناقصة.

## حدود الدقة والترخيص

- إحداثيات GeoNames نقاط مرجعية وليست حدوداً إدارية أو مسارات طرق أو ارتفاعات.
- أسماء المراكز والبلدات الواردة في `data/places/` مأخوذ بعضها من طلب المستخدم، وبعض الإحداثيات من GeoNames. الأسماء التي لا تملك إحداثية موثقة تبقى بلا lat/lon.
- بيانات الطرق من OpenStreetMap تخضع لشروط ODbL عند استخدامها/اشتقاق قواعد بيانات منها؛ يجب تضمين النسبة والترخيص عند دمجها فعلياً. لم يتم تنزيل قاعدة الطرق أو تضمينها في إصدار 8.0.30.
- مقاطع YouTube وصفحات UNESCO مواد مرجعية فقط. لا تنسخ صورها أو فيديوهاتها إلى ملفات اللعبة دون ترخيص واضح.

## قاعدة المديريات الإدارية المضافة في 8.0.31
- [Open Admin Data — Yemen Administrative Divisions](https://github.com/open-admin-data/yemen-administrative-divisions): بيانات 335 مركز مديرية ضمن 22 محافظة/إقليماً، مع نقاط إحداثية ومعرفات إدارية. الترخيص `CC-BY-4.0`. تُنسب البيانات إلى Open Admin Data كما هو موضح في ملف `data/geo/yemen_districts.json`.
- ملاحظة: هذه إحداثيات مراكز المديريات وليست polygon حدودًا، ولا شبكة شوارع ولا مواقع جميع القرى. إسقاطها داخل اللعبة تقريبي للعرض فقط.

## خرائط الطرق والتضاريس المرجعية التي لم تُدمج بعد
- [Geofabrik — Yemen OSM extract](https://download.geofabrik.de/asia/yemen.html): ملف PBF وصيغ GeoPackage/Shape. صفحة التنزيل تعرض ملف PBF بحجم يقارب 41.5 MB وتاريخ بيانات محدد؛ لم يُضمّن المستخرج في هذه الحزمة لأن تنزيله ومعالجته لم ينجحا في بيئة التعديل.
- [HOT / HDX — Roads of Yemen](https://geodiscovery.uwm.edu/catalog/hdx-f3f3cc68-1a28-4b96-a113-60eebe0ca9ef): بيانات طرق OSM لعام 2026 بأكثر من صيغة، لكن التغطية تعتمد على نشاط المساهمين وقد تكون ضعيفة في المناطق النائية. يلزم حفظ نسبة OpenStreetMap والترخيص `ODbL`.
- [Copernicus DEM](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM): مصدر محتمل لارتفاعات سطحية 30m/90m، وأدوات التحويل إلى Terrain أُضيفت في 8.0.32؛ لم تُضمّن بيانات DEM الخام.
- صور صنعاء القديمة، قرى ريمة، شبام حضرموت، وسقطرى استُخدمت لفهم اختلاف الواجهات والكتل العمرانية. لا توجد منها صور منسوخة داخل أصول اللعبة.

## مراجع التوسعة الجغرافية 8.0.32

### بيانات قابلة للاستيراد
- Geofabrik — Yemen OpenStreetMap extract (تُحدّث يوميًا): https://download.geofabrik.de/asia/yemen.html
- OpenStreetMap attribution and ODbL: https://www.openstreetmap.org/copyright
- OCHA / HDX Yemen administrative boundaries COD-AB (ADM1/ADM2): https://data.humdata.org/dataset/cod-ab-yem
- Copernicus DEM GLO-30: https://spacedata.copernicus.eu/collections/copernicus-digital-elevation-model
- Open Admin Data Yemen administrative data (22 محافظات و335 مديرية، مراكز إدارية وإسناد CC BY 4.0): https://github.com/open-admin-data/yemen-administrative-divisions

### مراجع مشاهدة بصرية، وليست ملفات مضمّنة
- قرى ريمة من الجو: https://www.youtube.com/watch?v=VGZX81Eg-CI
- القرى الجبلية المعلقة في المحويت وحجة: https://www.youtube.com/watch?v=P_ALETFPpzI
- [Yemen Heritage Series — Old Walled City of Shibam](https://www.youtube.com/watch?v=Dn9q7htcQKM): مادة UNESCO عن المدينة التاريخية (2020).
- [The Desert Gazelle — Shibam and the Mud Skyscrapers](https://www.youtube.com/watch?v=CQjUBfYgeN4): مادة مصورة عن شبام منشورة في 31 مايو 2026.
- صنعاء القديمة: https://www.youtube.com/watch?v=3dYq39myLss

ملاحظة: الفيديوهات والصور تستخدم لدراسة الطرز المرئية فقط. لا تُنسخ المواد المحمية إلى ملفات اللعبة دون إذن. التغطية الجغرافية لـOSM متفاوتة، خصوصًا في الأرياف؛ يجب مقارنة أي منطقة حساسة بمصدر محلي أو رفع ميداني.



## مراجع هندسة العالم 3D — 8.0.32
- [Geofabrik Yemen OSM extract](https://download.geofabrik.de/asia/yemen.html): شبكة الطرق وبصمات المباني والأماكن التي رُسمت في OSM. تحديث يومي، وتغطية المساهمين متفاوتة.
- [OCHA/HDX Yemen COD-AB](https://data.humdata.org/dataset/cod-ab-yem): حدود إدارية ADM1/ADM2، لا تمثل مخططات القطع أو الشوارع.
- [Copernicus DEM GLO-30](https://spacedata.copernicus.eu/collections/copernicus-digital-elevation-model): نموذج سطح رقمي بخلية اسمية 30م، وليس نموذج أرض عارية ولا مسحًا لكل منزل.
- أداة DEM في هذا الإصدار تنتج قطاعات 10×10 كم بدقة 334 عينة/ضلع، وترميز uint16 بدقة 0.1م مع إزاحة -500م؛ لا تُعتبر بلاطات البيانات مثبتة حتى تُنزّل وتُعالج بنجاح.
- مراجع YouTube المصححة: شبام حضرموت https://www.youtube.com/watch?v=CQjUBfYgeN4 ، صنعاء القديمة https://www.youtube.com/watch?v=3dYq39myLss ، ريمة https://www.youtube.com/watch?v=VGZX81Eg-CI ، قرى المحويت وحجة https://www.youtube.com/watch?v=P_ALETFPpzI .


## مصادر البيانات المفعّلة في مسار بناء 8.0.34

- [Geofabrik — Yemen OSM PBF](https://download.geofabrik.de/asia/yemen.html): يجلبه GitHub Actions عند كل بناء. بيانات الطرق والمباني ونقاط الأماكن تخضع لـOpenStreetMap ODbL 1.0، والتغطية تختلف بين المدن والريف.
- [geoBoundaries — Yemen ADM2 API](https://www.geoboundaries.org/api/current/gbOpen/YEM/ADM2/): يستورد ملف حدود ADM2 بصيغة GeoJSON ويقصّه إلى نطاق الحديدة وريمة ومحافظة صنعاء وأمانة العاصمة والمحويت. سجل الطبقة يذكر مصدر CSO/OCHA وسنة الحدود 2021 وترخيص CC BY 3.0 IGO.
- [Open Admin Data — Yemen Administrative Divisions](https://github.com/open-admin-data/yemen-administrative-divisions): 335 نقطة مركز مديرية و22 محافظة بترخيص CC-BY-4.0؛ النقطة لا تعني أنها مركز المدينة الفعلي أو أنها تحدد حدود المديرية.
- [Mapcarta — Ad Dahi locality](https://mapcarta.com/): مرجع اسم/موقع البلدة المستند إلى OSM وGeoNames، ويجب عدم خلطه بنقطة مركز مديرية الضحى الإدارية.

النطاق `42.20,13.40,45.10,16.25` يغطي 69 نقطة مركز مديرية في المحافظات الخمس المستهدفة وفق سجل Open Admin Data. كما يعرض مزود التوجيه مسار قيادة من باجل إلى صنعاء بطول تقريبي 190.8 كم عبر N3؛ مسافة وزمن التوجيه يتغيران حسب شبكة الطرق وخيارات المسار، ولا تُستخدم هذه القيمة بديلًا عن هندسة الطريق من OSM. مستطيل القص ليس حدًا إداريًا رسميًا، بل نطاق استخراج أوسع بهامش لتضمين الطرق والقرى المحيطة. بيانات Copernicus DEM GLO-30 العامة تجلب أثناء بناء APK، مع GLO-90 كبديل للبلاطات غير المتاحة؛ وهي DSM وليست صورة أقمار صناعية ضوئية. صور الأقمار الصناعية التي شوهدت خلال المراجعة لم تُنسخ إلى أصول اللعبة لعدم وجود ترخيص إعادة توزيع مثبت.


## مصادر طبقات الأطلس الوطني في 8.0.53

- [OpenStreetMap / Geofabrik — Yemen extract](https://download.geofabrik.de/asia/yemen.html): المصدر المضمّن للطرق `highway` والمجاري والمناطق المائية وعناصر السدود عند توفرها. بيانات OSM تخضع لـODbL، والتغطية تتبع ما رُسم فعلياً.
- [OpenStreetMap — Copyright and licence](https://www.openstreetmap.org/copyright): النسبة والترخيص لبيانات الطرق والهيدرولوجيا المستخرجة.
- [geoBoundaries — Yemen ADM2](https://www.geoboundaries.org/api/current/gbOpen/YEM/ADM2/): حدود المديريات التي يدمجها المستورد لتوليد شكل اليابسة الوطني؛ دقة السواحل والجزر تعتمد على ملف الحدود المصدر.
- [UNESCO — Landmarks of the Ancient Kingdom of Saba, Marib: maps](https://whc.unesco.org/en/list/1700/maps/): مرجع الإحداثيات المنشورة للضفتين الشمالية والجنوبية وسد الجفينة القديم.
- [GeoNames — Sadd Ma'rib](https://www.geonames.org/7475260/sadd-ma-rib.html): مرجع اسم/موقع سد مأرب الحديث.

طبقات البحر في الخريطة هي لون سطحي وساحل ومعالم بحرية؛ لم تُدمج بيانات أعماق قاع البحر. علامات المنعطفات مستخرجة هندسياً من نقاط الطريق ولا تمثل تقييماً ميدانياً للسلامة.
