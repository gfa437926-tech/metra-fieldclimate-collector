# FieldClimate / METOS

تطبيق مستقل لمراقبة وجمع بيانات محطات **METOS / FieldClimate**.

## البنية

- **Flutter**: عميل Android وWindows والويب وiOS.
- **.NET 10**: API محلية لقراءة المحطات والقياسات وسجل المزامنة.
- **PostgreSQL**: قاعدة مستقلة باسم `fieldclimate_local` ومخطط `fieldclimate`.
- **Python worker**: مزامنة بيانات المحطات والقراءات من FieldClimate API باستخدام OAuth 2.0 من جهة الخادم فقط.

لا يعتمد مسار التشغيل المحلي على Supabase أو SQLite أو Docker أو Render. لا تُضمّن مفاتيح OAuth أو كلمات مرور قاعدة البيانات داخل Flutter أو ملفات الويب أو APK.

## الحالة الحالية

المكونات الأساسية موجودة على فرع `feat/local-postgresql-dotnet-flutter`:

- مخطط PostgreSQL للمحطات والقراءات وسجل المزامنة مع قيد منع تكرار القياس وسجل لإصدارات المخطط.
- عامل Python يكتب إلى PostgreSQL باستخدام upsert، ويدعم استجابات الحساسات بصيغتي القائمة والقاموس، مع تجديد OAuth وإعادة محاولة محدودة.
- API بـ .NET تعرض الصحة والمحطات والقراءات وسجل المزامنة.
- تطبيق Flutter عربي RTL مع قائمة المحطات والبحث والقراءات الساعية واليومية وسجل المزامنة وإعداد عنوان API.
- ملفات إعداد Windows لتجميع API والعامل والواجهة في مثبت Inno Setup.

## نتائج التحقق الآلي

- نجحت اختبارات Python، بما فيها تطبيع المحطات والقراءات.
- نجح تطبيق مخطط PostgreSQL والتحقق من الجداول وقيد عدم التكرار وتسجيل نسخة المخطط في CI.
- نجح بناء .NET، كما نجحت اختبارات التكامل التي شغّلت API على PostgreSQL تجريبي واختبرت الصحة والبحث والقراءات وسجل المزامنة.
- نجح تحليل Flutter واختباراته، ونجح بناء Android APK والويب في أحد تشغيلات CI.
- يتم التحقق بصورة منفصلة من بناء Windows وiOS غير الموقّع وتجميع مثبت Windows.

هذه النتائج لا تعني أن المزامنة الحية من حساب FieldClimate قد اختُبرت أو أن التطبيق اختُبر على هاتف فعلي.

## إعداد التطوير

1. ثبّت Python 3.12 أو أحدث وPostgreSQL مدعوماً.
2. أنشئ قاعدة مستقلة باسم `fieldclimate_local`.
3. طبّق `database/postgresql/001_initial_schema.sql` على هذه القاعدة فقط.
4. انسخ `.env.example` إلى `.env` واملأ بيانات OAuth وDSN محلياً.
5. ثبّت المتطلبات: `python -m pip install -r requirements.txt`.
6. شغّل الاختبارات: `python -m unittest discover -s tests -v`.
7. شغّل مزامنة واحدة: `python -m app.postgres_sync --once`.

## API المحلية

- `GET /api/v1/health`
- `GET /api/v1/stations?search=...&limit=500&offset=0`
- `GET /api/v1/stations/{stationId}/readings?group=hourly|daily&limit=100`
- `GET /api/v1/sync/runs?limit=20`

عنوان الاستماع الافتراضي: `http://127.0.0.1:5187`. لا تفتح API على الشبكة المحلية دون إضافة مصادقة وإعداد شبكة صريح.

## مثبت Windows

راجع `installer/windows/README.md`. المثبت يكتشف خدمة PostgreSQL الموجودة ويحافظ عليها دون ترقية، أو ينزّل نسخة EDB PostgreSQL 18.7-4 محددة ويتحقق من SHA-256 وتوقيع الناشر قبل تثبيتها في مسار وخدمة وحساب مستقلين عند عدم وجود أي خدمة. ثم ينشئ قاعدة `fieldclimate_local` وحساب التطبيق ويخزن بيانات الاتصال وOAuth مشفرة بـ DPAPI ويجهز مهام التشغيل التلقائي. لا يزال هذا المسار بحاجة إلى اختبار تثبيت فعلي على جهاز Windows نظيف قبل اعتباره إصداراً نهائياً. لذلك لا يُعد حزمة إنتاج نهائية حتى يكتمل هذا الجزء وتُختبر المزامنة الحية والاستعادة والاتصال بجهاز Android فعلي.

## التحقق الآلي

- `.github/workflows/postgresql-sync-tests.yml`: اختبارات Python ومخطط PostgreSQL.
- `.github/workflows/dotnet-api.yml`: بناء .NET واختبارات API على PostgreSQL.
- `.github/workflows/flutter-client.yml`: تحليل واختبارات وبناء Android والويب وWindows وiOS.
- `.github/workflows/windows-installer.yml`: تجميع مثبت Windows.

لا تعتبر نجاح CI بديلاً عن اختبار اتصال PostgreSQL فعلي على جهاز المستخدم أو مزامنة حقيقية من حساب FieldClimate.
