# FieldClimate / METOS

تطبيق مستقل لمراقبة وجمع بيانات محطات **METOS / FieldClimate**.

## البنية

- **Flutter**: عميل Android 5.0+ وWindows والويب وiOS.
- **.NET 10**: API محلية لقراءة المحطات والقياسات وسجل المزامنة.
- **PostgreSQL**: قاعدة مستقلة باسم `fieldclimate_local` ومخطط `fieldclimate`.
- **Python worker**: مزامنة بيانات المحطات والقراءات من FieldClimate API باستخدام OAuth 2.0 من جهة الخادم فقط.

لا يعتمد مسار التشغيل المحلي على Supabase أو SQLite أو Docker أو Render. لا تُضمّن مفاتيح OAuth أو كلمات مرور قاعدة البيانات داخل Flutter أو ملفات الويب أو APK.

## المكونات

- مخطط PostgreSQL للمحطات والقراءات وسجل المزامنة مع قيد منع تكرار القياس وسجل إصدار المخطط.
- عامل Python يدعم أشكال بيانات الحساسات المختلفة، وتجديد OAuth، وإعادة المحاولة المحدودة، وعمليات upsert تزايدية مع مؤشر مزامنة لكل محطة ونوع قراءة.
- يعالج فرق التوقيت لكل محطة من endpoint بيانات المحطة، ويحوّل قراءات التوقيت المحلي إلى UTC قبل تخزينها. يحفظ offset ووقت التحقق في بيانات المحطة لمعاودة استخدامهما دون استدعاء تفصيلي متكرر.
- التكرار الافتراضي للمزامنة ساعتان؛ أي 24 طلب بيانات يومياً لكل محطة لمجموعتي الساعي واليومي، مع هامش لطلبات البيانات الوصفية وإعادة المحاولة. يجب التحقق من حصة API الخاصة بالحساب قبل زيادة التكرار.
- API بـ .NET للصحة والبحث عن المحطات والقراءات وسجل المزامنة.
- تطبيق Flutter عربي RTL مع اختيار المحطة والبحث والقراءات الساعية واليومية.
- ثلاث صلاحيات منفصلة في PostgreSQL: مالك المخطط، قراءة API محدودة الأعمدة، وعامل مزامنة بصلاحيات كتابة محددة.
- مثبت Windows يكتشف PostgreSQL الموجود ويحافظ عليه، أو يثبت نسخة EDB محددة بعد التحقق من بصمتها وتوقيعها وموافقة المستخدم على التنبيه الأمني. ويضمّن APK لـ Android 5.0+ وأدوات ADB الرسمية، ويحاول تثبيت التطبيق على الهاتف المتصل والمصرّح به عبر USB ثم يضبط تحويل المنفذ.
- إعدادات DPAPI منفصلة للـ API والعامل وبيانات اعتماد المثبت.
- أدوات نسخ احتياطي PostgreSQL بصيغة custom، واستعادة نسخة إلى قاعدة تحقق جديدة دون استبدال قاعدة التشغيل.

## نتائج التحقق الآلي

- نجحت اختبارات تحليل Python وتطبيق مخطط PostgreSQL.
- نجحت اختبارات أدوار PostgreSQL التي تمنع API من قراءة البيانات الخام أو الكتابة، وتمنع عامل المزامنة من الوصول إلى سجل الترحيلات.
- نجح بناء .NET واختبار API على PostgreSQL باستخدام حساب القراءة فقط.
- نجح سابقاً تحليل Flutter واختباراته وبناء Android APK والويب وWindows، كما نجح بناء iOS غير الموقّع.

لا تثبت نتائج CI أن المزامنة الحية مع حساب FieldClimate نجحت أو أن المثبت قد شُغّل على جهاز Windows فعلي.

## التطوير المحلي

1. ثبّت Python 3.12 أو أحدث وPostgreSQL مدعوماً.
2. أنشئ قاعدة مستقلة باسم `fieldclimate_local` وثلاثة أدوار: `fieldclimate_app` و`fieldclimate_api` و`fieldclimate_worker`.
3. طبّق `database/postgresql/001_initial_schema.sql` بواسطة `fieldclimate_app`.
4. طبّق `database/postgresql/002_runtime_permissions.sql` من حساب مسؤول قاعدة البيانات.
5. فعّل اشتراك FieldClimate API، واستخرج Client ID وClient Secret من صفحة API Services، ثم انسخ `.env.example` إلى `.env` واضبط DSN العامل وبيانات OAuth.
6. ثبّت المتطلبات: `python -m pip install -r requirements.txt`.
7. شغّل الاختبارات: `python -m unittest discover -s tests -v`.
8. شغّل مزامنة واحدة: `python -m app.postgres_sync --once`.

توثيق المزود: https://api.fieldclimate.com/v2/docs/ وhttps://support.metos.global/support/solutions/articles/15000062122-understanding-timezone-handling-in-fieldclimate-api

## API المحلية

- `GET /api/v1/health`
- `GET /api/v1/stations?search=...&limit=500&offset=0`
- `GET /api/v1/stations/{stationId}/readings?group=hourly|daily&limit=100`
- `GET /api/v1/sync/runs?limit=20`

عنوان الاستماع الافتراضي: `http://127.0.0.1:5187`. عند تثبيت نسخة Windows تُقدَّم ملفات Flutter Web من نفس الخادم عبر `http://127.0.0.1:5187/`؛ كما تعمل API على العنوان نفسه لتجنب CORS. لا تفتح API على الشبكة المحلية دون مصادقة وإعداد شبكة صريح.

## مثبت Windows والصيانة

راجع `installer/windows/README.md`. المثبت يدعم إعادة استخدام خدمة PostgreSQL الموجودة دون ترقية، أو تثبيت نسخة EDB 18.7-4 مع التحقق من SHA-256 وتوقيع الناشر إذا لم توجد خدمة، بعد إظهار التنبيه الأمني وطلب موافقة المستخدم.

يُنشئ المثبت قاعدة مستقلة وثلاثة أدوار، ويحفظ إعداد API وبيانات OAuth للعامل وبيانات اعتماد قاعدة البيانات في ملفات DPAPI منفصلة. عند إزالة التطبيق تُحذف أسرار OAuth وإعدادات التشغيل، بينما تبقى بيانات اعتماد PostgreSQL المشفرة وقاعدة البيانات حتى يمكن إعادة التثبيت دون تغيير كلمات مرورها أو فقد البيانات. يضيف Start Menu اختصارات للنسخ الاحتياطي والاستعادة التجريبية. الاستعادة تنشئ قاعدة تحقق منفصلة ولا تمس قاعدة التشغيل.

**ما يزال يلزم تشغيل المثبت على جهاز Windows نظيف، والتحقق من مزامنة فعلية بحساب FieldClimate، وتجربة Android عبر USB فعلياً، واختبار النسخ الاحتياطي والاستعادة على Windows.** لذلك لا تُعد النسخة إصدار إنتاج نهائياً بعد.

## التحقق الآلي

- `.github/workflows/postgresql-sync-tests.yml`: اختبارات Python ومخطط PostgreSQL والصلاحيات.
- `.github/workflows/dotnet-api.yml`: بناء .NET واختبارات API على PostgreSQL.
- `.github/workflows/flutter-client.yml`: تحليل واختبارات وبناء Android والويب وWindows وiOS.
- `.github/workflows/windows-installer.yml`: تجميع مثبت Windows وفحص صياغة PowerShell.

لا تعتبر نجاح CI بديلاً عن اختبار اتصال PostgreSQL فعلي أو مزامنة حقيقية من حساب FieldClimate.
