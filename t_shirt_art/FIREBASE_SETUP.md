# T-Shirt Art — إعداد الخدمات المشتركة للشركة

T-Shirt Art وFigHub يستخدمان مشروع Firebase واحدًا وFirebase Authentication واحدًا وCloudinary واحدًا وCloudflare Worker واحدًا. الفصل بين بيانات التطبيقات يتم بقاعدة Firestore مستقلة لكل تطبيق، وبمجلد مستقل داخل Cloudinary، وبنطاق إلزامي في طلبات Worker.

## 1. Firebase Authentication مشترك

- مشروع الشركة: `fighub-egypt-2026`.
- سجّل Android app جديدًا داخل المشروع نفسه بالمعرّف `com.tshirtart.app`. لا تعِد استخدام Android app registration الخاص بـ FigHub.
- من مجلد `t_shirt_art` شغّل:
  ```sh
  dart pub global activate flutterfire_cli
  flutterfire configure --project=fighub-egypt-2026 --platforms=android
  ```
- تأكد أن `projectId` هو `fighub-egypt-2026` وأن package هو `com.tshirtart.app`.
- Firebase Authentication مشترك؛ نفس البريد وكلمة المرور ينتجان نفس Firebase UID في التطبيقين.
- ملفات المستخدم والمنتجات والمحادثات والطلبات داخل T-Shirt Art تُخزّن في قاعدة التطبيق المسماة، وليس في قاعدة FigHub الافتراضية. لذلك بيانات الحساب التشغيلية والصلاحيات داخل كل قاعدة لا تمنح صلاحيات للتطبيق الآخر.
- يجب منح دور مدير T-Shirt Art بشكل منفصل داخل `tshirt-art/users/{uid}` بعد التحقق من UID؛ لا تنسخ دور مدير FigHub تلقائيًا.

## 2. إنشاء قاعدة Firestore الخاصة بـ T-Shirt Art

من Firebase Console داخل المشروع `fighub-egypt-2026`:

1. افتح Firestore Database ثم أضف قاعدة بيانات جديدة.
2. Database ID يجب أن يكون بالضبط `tshirt-art`.
3. اختر المنطقة `me-central2` لمطابقة منطقة قاعدة الشركة الحالية.
4. لا تحذف أو تعدّل قاعدة `(default)` الخاصة بـ FigHub.

الكود يستخدم `FirebaseFirestore.instanceFor(..., databaseId: 'tshirt-art')` من خلال `CompanyFirebase`. كل خدمات T-Shirt Art يجب أن تستخدم هذا accessor؛ لا تستخدم `FirebaseFirestore.instance` مباشرة.

تم تجهيز:
- القواعد: `t_shirt_art/firestore.rules`
- الفهارس: `t_shirt_art/firestore.indexes.json`
- إعداد النشر الخاص بالتطبيق: `t_shirt_art/firebase.json`

**النشر منفصل عمدًا حتى لا تتأثر قاعدة FigHub:**

من مجلد `fighub` لنشر قواعد وفهارس FigHub على قاعدة `(default)` فقط:
```sh
firebase deploy --only firestore:rules,firestore:indexes --project fighub-egypt-2026
```

ومن مجلد `t_shirt_art` لنشر قواعد وفهارس T-Shirt Art على قاعدة `tshirt-art` فقط:
```sh
firebase deploy --only firestore:rules,firestore:indexes --project fighub-egypt-2026
```

كل مجلد يحتوي ملف `firebase.json` خاصًا به ويحدد قاعدة مختلفة. لا تنفّذ أمر النشر الثاني قبل إنشاء قاعدة `tshirt-art` ومراجعة القواعد، ولا تغيّر إعداد FigHub الافتراضي.

## 3. Cloudinary المشترك

- Cloudinary cloud المشترك: `jcfyuify`.
- Worker يوقّع الرفع بمجلد `t_shirt_art/` عند وصول `appId: "t_shirt_art"`، ويظل FigHub في مجلد `fighub/`.
- عمليات الحذف تتحقق من ملكية المنتج/العرض داخل قاعدة التطبيق المطلوبة، ثم ترفض أي public ID خارج مجلد التطبيق.
- لا تضع Cloudinary API secret داخل Flutter. مفاتيح Cloudinary تظل في أسرار Worker الحالية.

## 4. Cloudflare Worker المشترك

- عنوان Worker الحالي: `https://fighub.youssef-khaled-badawy.workers.dev`.
- T-Shirt Art يرسل `appId: "t_shirt_art"` في طلبات الرفع والحذف والإشعارات.
- Worker يوجه قراءة Firestore إلى قاعدة `tshirt-art` عند هذا النطاق، وإلى `(default)` لطلبات FigHub القديمة.
- التغييرات البرمجية موجودة في `fighub/backend/worker.js` لكنها لا تصبح فعالة على الإنتاج إلا بعد اختبارها ونشرها.
- احتفظ بإعدادات FigHub الحالية دون تغيير. بعد إنشاء OneSignal app منفصل لتطبيق Android ذي package `com.tshirtart.app` داخل حساب الشركة نفسه، أضف App ID الخاص به إلى `ONESIGNAL_TSHIRT_ART_APP_ID`، وأنشئ REST API Key خاصًا بهذا التطبيق وضعه في `ONESIGNAL_TSHIRT_ART_REST_API_KEY`.
- يمكن مشاركة حساب/Organization في OneSignal، لكن يجب أن يكون لكل تطبيق App ID وREST API Key مناسبين له؛ لا تستخدم مفتاح FigHub الخاص بتطبيق T-Shirt Art.

## 5. بوابة التحقق قبل الإطلاق

- تأكد من وجود Android app registration لتطبيق T-Shirt Art داخل مشروع Firebase نفسه.
- أنشئ قاعدة Firestore المسماة `tshirt-art` قبل تشغيل التطبيق.
- اختبر أن مستخدم FigHub يستطيع تسجيل الدخول في T-Shirt Art بنفس UID.
- اختبر أن المنتجات والمحادثات والإشعارات والطلبات في قاعدة T-Shirt Art لا تظهر في FigHub والعكس.
- اختبر أن حذف صورة من T-Shirt Art لا يمكنه حذف ملف من مجلد FigHub.
- اختبر أن Worker لا يرسل إشعارًا إلا لمشارك في محادثة داخل قاعدة التطبيق المطلوبة.
- لا تنشر Worker أو قواعد الإنتاج قبل اكتمال الاختبارات.

**الحالة:** الكود مُجهّز لاستخدام الخدمات المشتركة مع قاعدة بيانات T-Shirt Art مستقلة. إنشاء قاعدة `tshirt-art` وتسجيل Android app وإعداد OneSignal App ID وREST API Key ما زالت خطوات إعداد حساب/Console مطلوبة قبل التشغيل الكامل.
