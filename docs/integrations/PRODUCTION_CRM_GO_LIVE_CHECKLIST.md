# প্রোডাকশনে CRM সংযোগ চালুর চেকলিস্ট

তৈরি: ২০২৬-১২-১৫। অবস্থা: **শুধু প্রস্তুত, প্রোডাকশনে কিছুই চালানো হয়নি।**
প্রোডাকশন প্রজেক্ট: `vydfafumxptanpkmtrpr`। প্রতিটি ধাপ মালিকের অনুমতিতে হবে
(`docs/PRODUCTION_ENVIRONMENT.md`)। শুরু করার শর্ত: CRM ডেভেলপার স্টেজিং-এ Postman দিয়ে সব রুট সফলভাবে টেস্ট করেছেন।

প্রোডাকশনে আগেই আছে (২০২৬-১১-২০, মালিক চালিয়েছেন): ফ্যামিলি অ্যাকাউন্ট আর CRM ইন্টিগ্রেশন কোরের পাঁচটি মাইগ্রেশন।
এখনো নেই: টেমপ্লেট মাস্টার মাইগ্রেশন, `crm-integration` ফাংশন, তার সিক্রেট, সার্ভিস ইউজার, প্রোগ্রেস পাঠানোর নিয়মিত কাজ।

## ধাপ ১: ব্যাকআপ

Supabase ড্যাশবোর্ডে প্রোডাকশনের সর্বশেষ ব্যাকআপ আছে কিনা দেখুন।

## ধাপ ২: টেমপ্লেট মাস্টার মাইগ্রেশন (ডাটাবেস)

1. SQL Editor-এ `docs/integrations/production_template_master_dryrun.sql` চালান। এটা শেষে সব ফেরত নেয়, কিছুই থাকে না।
   ঠিক থাকলে শেষ লাইনে আসবে: `DRY RUN OK (rolled back)`, টেমপ্লেট সংখ্যা (৫১ এর কাছাকাছি), `templates_master = app`।
   যেকোনো `PRE-FLIGHT FAILED` বা `POST-CHECK FAILED` এলে থামুন, ফলাফলটা পাঠান।
2. ড্রাই রানের ফলাফল দেখে ঠিক থাকলে `docs/integrations/production_template_master_apply.sql` একবার চালান।
   ঠিক থাকলে আসবে: `APPLIED OK`। দ্বিতীয়বার চালালে নিজেই থেমে যাবে (নিরাপদ)।
3. এই মাইগ্রেশনের পর সুইচ থাকে `app`: অ্যাপের টেমপ্লেট এডিটর আগের মতোই চলে, CRM থেকে টেমপ্লেট সেভ হয় না। চালু অ্যাপের কোনো পরিবর্তন লাগে না।

লোকালে যাচাই করা হয়েছে: ড্রাই রান, আসল অ্যাপ্লাই, দ্বিতীয়বার চালালে থেমে যাওয়া, আর অ্যাপ্লাইয়ের পর কোনো টেমপ্লেটের রিভিশন বদলায়নি।

## ধাপ ৩: সার্ভিস ইউজার

SQL Editor-এ `docs/integrations/production_crm_actor.sql` চালান। শেষে একটা `crm_integration_actor_user_id` আসবে, সেটা লিখে রাখুন।
এই ইউজারের কোনো পাসওয়ার্ড নেই, কেউ লগইন করতে পারবে না। রোল শুধু `raqi`।
একই SQL স্টেজিং-এ ব্যবহার করা হয়েছিল।

## ধাপ ৪: ফাংশন ডিপ্লয়

`crm-integration` ফাংশন প্রোডাকশনে ডিপ্লয় করতে হবে, স্টেজিং-এর ভার্সন ৫ এর মতো একই কোড।
**`verify_jwt` অবশ্যই `false` রাখতে হবে।** CRM JWT পাঠায় না, HMAC সাইন পাঠায়।
এই কাজটা এজেন্ট করতে পারে (অনুমতি দিলে)। নিজে করতে চাইলে:

```bash
supabase functions deploy crm-integration --project-ref vydfafumxptanpkmtrpr --no-verify-jwt
```

## ধাপ ৫: সিক্রেট বসানো (মালিকের হাতে)

কী গুলো আলাদা গোপন ফাইলে দেওয়া হয়েছে (`PRODUCTION_SECRETS_FOR_OWNER.txt`), গিটে নেই।
প্রোডাকশন ড্যাশবোর্ড, Edge Functions, Secrets-এ বসান:

| নাম | মান |
| --- | --- |
| `CRM_INTEGRATION_KEYS` | গোপন ফাইল থেকে |
| `CRM_DISPATCH_SECRET` | গোপন ফাইল থেকে |
| `CRM_INTEGRATION_ACTOR_USER_ID` | ধাপ ৩ এর আইডি |

পরে, CRM ডেভেলপার webhook দিলে: `CRM_PROGRESS_WEBHOOK_URL`, `CRM_PROGRESS_WEBHOOK_KEY_ID`, `CRM_PROGRESS_WEBHOOK_SECRET`।

যাচাই: সাইন ছাড়া কল করলে `401 unauthorized` আসবে। `503 server_not_configured` এলে কোনো সিক্রেট বাকি আছে।

## ধাপ ৬: ডেভেলপারকে প্রোডাকশন কী দেওয়া

গোপন ফাইলের ৩ নম্বর অংশ (Base URL, key id `crm-prod-1`, secret) শুধু ডেভেলপারকে সরাসরি দিন।
প্রথমে একটা টেস্ট রোগী দিয়ে চেষ্টা করবেন। ঠিক থাকলে আসল রোগী।

## ধাপ ৭: প্রোগ্রেস পাঠানোর নিয়মিত কাজ

গিটহাব অ্যাকশন `.github/workflows/crm-outbox-dispatch.yml` প্রতি ৫ মিনিটে প্রোগ্রেস CRM-এ পাঠায়। এটা এখন বন্ধ আছে।
চালু করতে (webhook সিক্রেট বসানোর পরে), গিটহাব রিপো, Settings, Secrets and variables, Actions-এ যান:
* Secret: `CRM_DISPATCH_SECRET_PROD` = `CRM_DISPATCH_SECRET`-এর একই মান
* Variable: `SUKUN_CRM_OUTBOX_READY` = `true`

তারপর Actions থেকে একবার হাতে চালিয়ে দেখুন, ফলাফলে `delivered` আর `failed` সংখ্যা আসবে।

## ধাপ ৮: টেমপ্লেট কাটওভার (D11 তারিখে)

1. কাটওভারের আগে CRM সব টেমপ্লেট একবার `GET /templates` দিয়ে নিয়ে নেবে।
2. নির্ধারিত দিনে SQL Editor-এ:

```sql
update private.integration_flags set value = 'crm', updated_at = now() where key = 'templates_master';
```

3. এর পর অ্যাপের এডিটর শুধু দেখার জন্য থাকবে, আর CRM থেকে সেভ সাথে সাথে লাইভ হবে।

ফেরত যেতে (কোনো ডাটা হারায় না):

```sql
update private.integration_flags set value = 'app', updated_at = now() where key = 'templates_master';
```

## ধাপ ৯: রেকর্ড রাখা

প্রতিটা ধাপের তারিখ আর ফলাফল `docs/PRODUCTION_ENVIRONMENT.md`-এ লিখে রাখতে হবে।

## পুরো ফিরিয়ে নেওয়া

* CRM বন্ধ করতে: `CRM_INTEGRATION_KEYS` সিক্রেট মুছে দিন (সব কল `503` হবে), আর `SUKUN_CRM_OUTBOX_READY` বন্ধ করুন।
* টেমপ্লেট: সুইচ `app` করুন (উপরে)।
* ডাটাবেস মাইগ্রেশন ফেরত নেওয়ার দরকার নেই। সুইচ `app` থাকলে সবকিছু আগের মতো চলে।
