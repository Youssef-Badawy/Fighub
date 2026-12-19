# T-Shirt Art — إنشاء بيئة مستقلة بالكامل

> **ممنوع استخدام مشروع Firebase أو Worker أو Cloudinary الخاص بـ FigHub.**
> يجب إنشاء حسابات/مشاريع وخدمات منفصلة، وعدم نسخ مفاتيح أو بيانات FigHub.

## 1. Firebase جديد

1. أنشئ مشروع Firebase جديدًا باسم T-Shirt Art وبمعرّف مشروع مستقل (مثل `t-shirt-art-prod` إذا كان متاحًا).
2. فعّل Authentication بالمزوّدات المطلوبة، وأنشئ Firestore Database جديدة.
3. سجّل Android app بالمعرّف `com.tshirtart.app`.
4. من مجلد `t_shirt_art` شغّل:
   ```sh
   dart pub global activate flutterfire_cli
   flutterfire configure --project=YOUR_T_SHIRT_ART_PROJECT_ID --platforms=android
   ```
5. راجع أن `lib/firebase_options.dart` يشير إلى المشروع الجديد فقط، وأن `android/app/google-services.json` (إن أُضيف Google Services plugin) صادر من المشروع الجديد فقط.
6. أنشئ قواعد Firestore وفهارس مستقلة. لا تنسخ قواعد FigHub كما هي قبل مراجعتها؛ عيّن صلاحيات الأدمن في قاعدة T-Shirt Art الجديدة يدويًا.

## 2. تخزين الصور والوسائط

أنشئ Cloudinary cloud وحسابًا/مفاتيح منفصلة لـ T-Shirt Art، مع upload preset ومجلد مستقلين. لا تستخدم cloud `jcfyuify` أو مفاتيح FigHub.

## 3. Worker والإشعارات

أنشئ Cloudflare Worker جديدًا باسم مستقل مثل `t-shirt-art-api`، واربطه بمشروع Firebase الجديد وبمفاتيح Cloudinary الجديدة. أنشئ إعداد OneSignal منفصلًا إن تقرر استخدام Push. لا تستخدم عنوان Worker الخاص بـ FigHub أو مفاتيحه أو تطبيق OneSignal الخاص به.

## 4. إعداد التطبيق

- املأ إعدادات Firebase من FlutterFire CLI بعد إنشاء المشروع الجديد.
- حدّث Cloudinary cloud name وWorker URL في إعدادات T-Shirt Art بعد نشر خدماته المستقلة.
- لا تضع أسرار Cloudinary أو مفاتيح Worker السرية داخل تطبيق Flutter؛ تحفظ الأسرار في Worker الجديد.
- ابدأ قاعدة البيانات الجديدة فارغة، وأنشئ حساب أدمن مستقلًا. لا تستورد مستخدمي أو طلبات أو محادثات FigHub.

## 5. بوابة إطلاق إلزامية

لا تفعّل تسجيل الدخول أو رفع الملفات أو الإشعارات، ولا توزّع نسخة إنتاجية، قبل التأكد من أن Firebase project ID وCloudinary cloud وWorker URL وOneSignal app ID كلها تخص T-Shirt Art. لم يتم نشر أي تغيير على خدمات FigHub الإنتاجية.
