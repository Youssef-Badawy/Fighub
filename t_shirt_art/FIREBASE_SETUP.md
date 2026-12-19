# T-Shirt Art — إعداد الخدمات المشتركة

T-Shirt Art وFigHub يستخدمان مشروع Firebase واحدًا وFirebase Authentication واحدًا وCloudinary واحدًا وCloudflare Worker واحدًا. لتجنب إنشاء قاعدة Firestore مسماة تتطلب ترقية الفوترة، التطبيقان يستخدمان قاعدة Firestore الافتراضية \`(default)\` مع عزل مجموعات T-Shirt Art بأسماء مستقلة تبدأ بـ \`tshirt_art_\`.

## 1. Firebase Authentication

- مشروع الشركة: \`fighub-egypt-2026\`.
- تطبيق Android مستقل مسجل بالمعرّف \`com.tshirtart.app\`.
- Firebase Authentication مشترك؛ يمكن للحساب استخدام نفس UID في التطبيقين.
- مشاركة الهوية لا تعني مشاركة بيانات المتجر أو صلاحيات الإدارة.

## 2. Firestore المجاني والعزل

- قاعدة البيانات المستخدمة: \`(default)\` فقط.
- FigHub يحتفظ بمجموعاته الحالية دون إعادة تسمية أو نقل بيانات.
- مجموعات T-Shirt Art الرئيسية تستخدم بادئة \`tshirt_art_\`، مثل:
  - \`tshirt_art_users\`
  - \`tshirt_art_products\`
  - \`tshirt_art_offers\`
  - \`tshirt_art_chats\`
  - \`tshirt_art_print_products\`
  - \`tshirt_art_print_businesses\`
  - \`tshirt_art_print_design_requests\`
- المجموعات الفرعية مثل \`messages\` و\`items\` و\`favorites\` تبقى داخل مستندات التطبيق المعزولة.
- صلاحيات الإدارة منفصلة: مدير T-Shirt Art يجب أن يحمل دور الإدارة في \`tshirt_art_users/{uid}\`، ولا يرث دور FigHub.
- لا تنشئ قاعدة \`tshirt-art\` ولا تحتاج إلى ترقية Blaze لهذا التصميم.

الكود يستخدم \`CompanyFirebase.collection(...)\` لكل مجموعة رئيسية في T-Shirt Art. لا تستخدم \`FirebaseFirestore.instance\` أو \`CompanyFirebase.firestore.collection(...)\` مباشرة للوصول إلى مجموعة رئيسية.

## 3. نشر قواعد وفهارس Firestore

ملف القواعد الموحد هو \`fighub/firestore.rules\`، ويحتوي قواعد FigHub الأصلية بالإضافة إلى قواعد T-Shirt Art تحت مسارات منفصلة. ملف الفهارس الموحد هو \`fighub/firestore.indexes.json\`، مع فهارس T-Shirt Art مسبوقة.

من مجلد \`fighub\`، وبعد مراجعة واختبار التغيير على Emulator:
\`\`\`sh
firebase deploy --only firestore:rules,firestore:indexes --project fighub-egypt-2026
\`\`\`

ملف \`t_shirt_art/firebase.json\` يشير إلى نفس الملفات الموحدة ويستهدف \`(default)\`؛ لا تنشر ملف قواعد T-Shirt Art المنفصل وحده لأنه ليس ملف الإنتاج الموحد.

## 4. Cloudinary وWorker

- Cloudinary cloud المشترك: \`jcfyuify\`.
- FigHub يحتفظ بمجلداته الحالية، وT-Shirt Art يستخدم \`t_shirt_art/\`.
- Worker يوجّه عمليات T-Shirt Art إلى مجموعات \`tshirt_art_*\` في قاعدة \`(default)\`.
- لا تضع مفاتيح Cloudinary أو OneSignal السرية داخل Flutter أو Git.
- OneSignal يحتاج App ID وREST API Key منفصلين لتطبيق T-Shirt Art:
  \`ONESIGNAL_TSHIRT_ART_APP_ID\` و\`ONESIGNAL_TSHIRT_ART_REST_API_KEY\`.

عنوان Worker الحالي:
\`https://fighub.youssef-khaled-badawy.workers.dev\`

## 5. بوابة التحقق قبل الإنتاج

1. تشغيل اختبارات عزل المجموعات والقواعد.
2. اختبار أن كل تطبيق يكتب ويقرأ من مجموعاته المسبوقة فقط، وأن بيانات المستخدمين الخاصة وأدوار الإدارة لا تختلط.
3. اختبار دور admin مستقل لكل تطبيق، مع تذكّر أن القواعد لا تميّز العميلين ما داما يستخدمان UID نفسه.
4. اختبار المنتجات والعروض والطلبات والمحادثات والإشعارات.
5. اختبار رفع وحذف Cloudinary ضمن مجلد التطبيق الصحيح.
6. اختبار إشعارات OneSignal لكل تطبيق.
7. مراجعة نتائج CI قبل أي نشر إنتاجي.

**الحالة:** تم تعديل الفرع البرمجي لاستخدام قاعدة \`(default)\` ومجموعات معزولة. لم يتم نشر قواعد Firestore أو Worker إلى الإنتاج.
