# T-Shirt Art

تطبيق Flutter عربي أولًا للطباعة والتصميم، ضمن منظومة الشركة المشتركة.

## اتجاه المنتج
- سوق للطباعة والتصميم فقط؛ لا يعرض منتجات FigHub العادية أو عروضه الجماعية.
- واجهة مرحة وغنية بالألوان مع انتقالات خفيفة، مع إعطاء الأولوية لسرعة فتح التطبيق وسلاسة التصفح.
- محادثات وطلبات الطباعة ضمن مجموعات Firestore مستقلة منطقيًا.
- Android application ID مستقل: \`com.tshirtart.app\`.

## بنية الشركة المشتركة
- Firebase project واحد: \`fighub-egypt-2026\`.
- Firebase Authentication واحد: نفس البريد وكلمة المرور ونفس UID عبر التطبيقات.
- قاعدة Firestore الافتراضية \`(default)\` مشتركة، لكن كل مجموعات T-Shirt Art الرئيسية تبدأ بـ \`tshirt_art_\` وقواعدها تمنع الوصول المتبادل.
- Cloudinary cloud واحد: \`jcfyuify\`، مع مجلدات منفصلة \`fighub/\` و\`t_shirt_art/\`.
- Cloudflare Worker واحد، مع توجيه الطلبات حسب \`appId\` والتحقق من ملكية البيانات في مجموعة التطبيق الصحيحة.
- لكل تطبيق OneSignal App ID وREST API Key مستقلان.
- صلاحية الإدارة في T-Shirt Art منفصلة عن صلاحية الإدارة في FigHub.

## الإعداد والبناء
راجع \`FIREBASE_SETUP.md\` لإعداد Firebase وOneSignal وCloudinary. لا تحتاج إلى إنشاء قاعدة Firestore مسماة أو ترقية خطة الفوترة لهذا التصميم.

أوامر البناء:
\`\`\`sh
flutter pub get
python3 scripts/extract_logo.py
dart run flutter_launcher_icons
dart format lib
flutter analyze
flutter test
flutter build apk --debug
\`\`\`

نجاح بناء APK لا يعني اكتمال الربط بالخدمات. يجب اختبار تسجيل الدخول والرفع والمحادثات والإشعارات وعزل بيانات التطبيقين قبل الإطلاق.
