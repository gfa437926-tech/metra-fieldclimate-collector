# FieldClimate / METOS

تطبيق مستقل لمراقبة وجمع بيانات محطات **METOS / FieldClimate**.

## البنية المستهدفة

- **Flutter**: تطبيق Android وWindows والويب، مع تجهيز iOS عندما تتوفر بيئة بناء Apple.
- **.NET 10**: API محلي يقرأ البيانات المخزنة ويقدمها للواجهة.
- **PostgreSQL**: قاعدة مستقلة باسم `fieldclimate_local` ومخطط `fieldclimate`.
- **Python worker**: مزامنة بيانات المحطات والقراءات من FieldClimate API باستخدام OAuth 2.0 من جهة الخادم فقط.

لا يعتمد مسار التشغيل المحلي على Supabase أو SQLite أو Docker أو Render. لا تُضمّن مفاتيح OAuth أو كلمات مرور قاعدة البيانات داخل Flutter أو ملفات الويب أو APK.

## الحالة الحالية على فرع الانتقال

الفرع `feat/local-postgresql-dotnet-flutter` يحتوي حالياً على:

- مخطط PostgreSQL أولي للمحطات والقراءات وسجل المزامنة.
- عامل Python أولي يكتب إلى PostgreSQL باستخدام upsert.
- API أولية بـ .NET لعرض حالة قاعدة البيانات والمحطات والقراءات.
- اختبارات وحدات لتحليل بيانات FieldClimate وتطبيعها.
- دليل متطلبات التثبيت المحلي.

**هذا الفرع ليس إصداراً جاهزاً للاستخدام النهائي بعد.** ما زال يلزم إكمال اختبارات التكامل مع PostgreSQL وFieldClimate API، خدمة تشغيل worker على Windows، مشروع Flutter كامل قابل للبناء، والمثبت النهائي.

## إعداد التطوير

1. ثبّت Python 3.12 أو أحدث وPostgreSQL مدعوماً.
2. أنشئ قاعدة مستقلة باسم `fieldclimate_local`.
3. طبّق `database/postgresql/001_initial_schema.sql` على هذه القاعدة فقط.
4. انسخ `.env.example` إلى `.env` واملأ بيانات OAuth وDSN محلياً.
5. ثبّت المتطلبات: `python -m pip install -r requirements.txt`.
6. شغّل اختبار التحليل: `python -m unittest discover -s tests -v`.
7. شغّل مزامنة واحدة: `python -m app.postgres_sync --once` (تشغيل الخدمة المستمر سيتم تغليفه كخدمة Windows في مرحلة التثبيت).

## API المحلية

- `GET /api/v1/health`
- `GET /api/v1/stations`
- `GET /api/v1/stations/{stationId}/readings?group=hourly|daily&limit=100`
- `GET /api/v1/sync/runs?limit=20`

عنوان الاستماع الافتراضي: `http://127.0.0.1:5187`. لا تفتح API على الشبكة المحلية دون إضافة مصادقة وإعداد شبكة صريح.

## التثبيت والأمان

راجع `docs/LOCAL-POSTGRESQL-SETUP.md`. يجب أن ينشئ المثبت قاعدة البيانات ودورها المحدود ويطبق migrations ويحفظ الأسرار في مخزن نظام التشغيل المحمي، دون أوامر طرفية من المستخدم ودون تغيير قواعد بيانات أو خدمات أخرى.

## التحقق الآلي

- `.github/workflows/postgresql-sync-tests.yml`: اختبارات Python.
- `.github/workflows/dotnet-api.yml`: بناء API.

لا تعتبر نجاح CI بديلاً عن اختبار اتصال PostgreSQL فعلي أو مزامنة فعلية من حساب FieldClimate.
