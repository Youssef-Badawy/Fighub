# T-Shirt Art

تطبيق Flutter عربي أولًا للطباعة والتصميم، ضمن منظومة الشركة المشتركة.

## اتجاه المنتج
- سوق للطباعة والتصميم فقط؛ لا يعرض منتجات FigHub العادية أو عروضه الجماعية.
- واجهة مرحة وغنية بالألوان مع انتقالات خفيفة، مع إعطاء الأولوية لسرعة فتح التطبيق وسلاسة التصفح.
- محادثات وطلبات الطباعة ضمن قاعدة بيانات T-Shirt Art المستقلة.
- Android application ID مستقل: `com.tshirtart.app`.

## بنية الشركة المشتركة
- Firebase project واحد: `fighub-egypt-2026`.
- Firebase Authentication واحد: نفس البريد وكلمة المرور ونفس UID عبر التطبيقات.
- قاعدة Firestore افتراضية لـ FigHub، وقاعدة مسماة `tshirt-art` لتطبيق T-Shirt Art؛ لكل قاعدة قواعد أمان وفهارس منفصلة.
- Cloudinary cloud واحد: `jcfyuify`، مع مجلدات منفصلة `fighub/` و`t_shirt_art/`.
- Cloudflare Worker واحد، مع توجيه الطلبات حسب `appId` والتحقق من ملكية البيانات داخل قاعدة التطبيق المطلوبة.
- يمكن مشاركة حساب/Organization في OneSignal، لكن لكل تطبيق OneSignal App ID وREST API Key مستقلان.
- صلاحية الإدارة في قاعدة T-Shirt Art منفصلة عن صلاحية الإدارة في FigHub.

## الإعداد والبناء
راجع `FIREBASE_SETUP.md` لإنشاء قاعدة `tshirt-art`، وتسجيل Android app داخل مشروع الشركة، وإعداد OneSignal app ومفتاح REST الخاص بالتطبيق.

أوامر البناء:
```sh
flutter pub get
python3 scripts/extract_logo.py
dart run flutter_launcher_icons
dart format lib
flutter analyze
flutter test
flutter build apk --debug
```

نجاح بناء APK لا يعني اكتمال الربط بالخدمات. يجب إنشاء قاعدة `tshirt-art` وتسجيل التطبيق وضبط OneSignal ثم اختبار تسجيل الدخول والرفع والمحادثات والإشعارات قبل الإطلاق.
