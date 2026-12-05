# Closed test monitoring (2026-12-05)

Closed test: Play Console track "Closed testing - Alpha". 12 opted-in testers
must stay opted in for 14 continuous days (counter started 2026-12-03, so the
earliest "Apply for production" date is about 2026-12-17).

## Where to look

| Question | Source |
| --- | --- |
| Opt-in count, days completed | Play Console Dashboard, Production card |
| Installs, crashes, ANRs | Play Console Statistics and Android vitals |
| Who did what, per tester | `scripts/reports/closed_test_engagement_report.sql` (Supabase SQL Editor, read only) |
| Active users, engagement time, event counts | Firebase Analytics (from 2.0.6+32) |

## Firebase Analytics contract

Implemented in `app/lib/core/analytics/app_analytics.dart`.

* Attached identity: Supabase user UUID and role name only.
* Events: automatic session/engagement events, plus `care_task_updated`
  (status) and `routine_outcome` (outcome).
* Never send names, emails, phones, prescription text, notes or resource titles.
* No-op when Firebase is not configured (tests, previews).
* Crashlytics is intentionally deferred. It needs the Gradle plugin and a
  `google-services.json`, which the current dart-define Firebase setup lacks.
  Android vitals already reports crashes.

## Release gates before uploading 2.0.6+32

1. Run `flutter pub get` and commit the regenerated `app/pubspec.lock`
   (it was not regenerated when this change was written).
2. `flutter analyze` and `flutter test` must pass.
3. Update the Play Console Data safety form (app activity and device or other
   IDs collected for analytics) and the privacy policy BEFORE the release that
   contains analytics reaches production.
4. Keep the versionCode above 31 (`pubspec.yaml` is now `2.0.6+32`).
5. Uploading a new closed-test release does not reset the 14 day counter as
   long as testers stay opted in.
