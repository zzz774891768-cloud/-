# دليل الفحص والبناء — لعبة الراشدي v8.0.13

## المتطلبات

- Godot 4.3 (الإصدار نفسه المطلوب لفتح المشروع).
- Android SDK وJDK وقوالب تصدير Android المطابقة لمحرك Godot.
- مفتاح توقيع صالح إذا كان التصدير موقّعاً كتحديث.

## التحقق قبل التصدير

1. افتح مجلد المشروع الذي يحتوي مباشرة على `project.godot` في Godot 4.3.
2. انتظر استيراد الموارد بالكامل.
3. افتح `tools/check.tscn` واضغط F6. يفحص السكربت ملفات `scripts/` و`tools/`، والعدد المتوقع حالياً 62 ملف GDScript. يجب أن يظهر `CHECK OK: 62 scripts`.
4. إذا ظهر أي `CHECK FAILED` أو خطأ Parser/Resource في Output، لا تصدّر قبل إصلاحه.
5. شغّل `scenes/main_menu.tscn` وتحقق من القوائم ثم افتح مباراة فردية قبل اختبار LAN.

## إعداد Android

- Android Minimum API: `26` (Android 8.0).
- Architectures: `armeabi-v7a` و`arm64-v8a`.
- versionName: `8.0.13`.
- versionCode: `88`.
- Package: `com.alrashidi.ironsquad`.
- LAN game port: UDP `45455`، discovery port: UDP `45454`.
- LAN protocol: `7`، discovery magic: `IRONSQUAD_LAN_V7`.

من Project > Export اختر preset Android ثم Export Project. لا يحتوي التسليم على APK أو AAB؛ البناء على صاحب المشروع.

## اختبار LAN بعد البناء

- ثبّت نفس APK على الهاتفين؛ لا تخلط V6/V5 مع V7.
- تأكد أن الجهازين على شبكة Wi-Fi نفسها وأن نقطة الوصول لا تعزل عملاء Wi-Fi عن بعضهم.
- اختبر إنشاء الغرفة ثم الانضمام وانتظر قبول المضيف، لا تكتفِ برؤية إعلان UDP.
- راقب سجل LAN من شاشة الشبكة أو `user://lan_network.log`.
- تأكد من تتابع ACK ثم تحميل العالم ثم READY ثم COMMIT على جميع الأجهزة.
- نفذ سيناريوهات الجزء الخامس كما هي في `LAN_PART5_FIX_AR.md`.

## حدود التسليم

فحوص الجزء الخامس النصية لا تحل محل محلل Godot. لم يتوفر محرك Godot 4.3 أو هاتفان في بيئة التعديل؛ لذلك لم يُنفذ استيراد محرك أو Parser رسمي أو بناء APK/AAB أو اختبار Wi-Fi فعلي. لا تعلن نجاح multiplayer قبل الاختبار على جهازين.
