# Notifications Architecture

Phase 7 adds patient care reminders without turning notification delivery into a source of clinical instructions.

## Local care reminders

- Flutter schedules local notifications only from server-authorized `task_instances` returned by `ensure_patient_reminder_tasks`.
- The database RPC generates task instances only when the active plan action is `approved`, has `reminder_enabled = true`, and contains an explicit `exact_time`.
- Missing times are never inferred from a time window or from AI output.
- The app keeps a 31-day task horizon and at most 48 pending local notifications, leaving headroom under iOS pending-notification limits.
- Notification text is intentionally generic so private care details are not displayed on a locked screen.
- Patient-selected snooze times are explicit and replace the original task notification.
- Done and Skip cancel that task notification.
- A full reminder refresh cancels every previously tracked care reminder before installing the current active-plan schedule.
- When a care plan becomes inactive or archived, a database trigger cancels its future pending/snoozed tasks and scheduled backend notification events.

Local notifications use inexact allow-while-idle delivery on Android. This avoids requesting exact-alarm privileges and does not claim to bypass device battery, Focus, or Do Not Disturb policies.

## Push notifications

Flutter uses Firebase client configuration supplied through public runtime defines. Firebase server credentials are never included in Flutter or checked into the repository.

On plan publication, the admin app invokes the authenticated `send-notification` Edge Function. The function:

1. verifies the Supabase bearer token;
2. verifies the caller's database-backed `super_admin` role;
3. verifies that the requested plan is active;
4. loads only active device registrations for that plan's patient;
5. sends a generic `plan_updated` message through FCM HTTP v1;
6. records per-device delivery events and a non-sensitive admin audit summary;
7. deactivates tokens rejected as invalid/unregistered.

The payload contains only the event type and care-plan identifier. It does not contain prescription text, action content, staff notes, Firebase credentials, or another patient's identifiers. Foreground, background, and notification-open handling all trigger a local reminder refresh. Plan publication remains successful if push delivery is temporarily unavailable.

Server-only Supabase secrets:

```text
FIREBASE_SERVICE_ACCOUNT_JSON
FIREBASE_PROJECT_ID
```

`FIREBASE_PROJECT_ID` is checked against the service-account project when supplied. Secret values must never be printed, returned to Flutter, committed, or put into analytics.

## Device ownership and isolation

- `register_notification_device` derives `user_id` and `patient_id` from `auth.uid()` and the active patient record.
- Flutter cannot supply a patient ID.
- One installation replaces its own stale token, but a different user cannot take over an existing token.
- `remove_notification_device` deletes only the authenticated user's matching installation.
- Direct authenticated insert/update/delete grants on `notification_devices` are revoked; the validated RPCs are the write boundary.
- Existing RLS keeps device registrations, notification events, and reminder tasks isolated per patient.

## Public universal notices

Universal notices are non-clinical announcements, separate from patient notification events and care reminders. A verified Super Admin can save a draft, preview its text/image/link, publish it to the public notice inbox, and archive it. Published, unexpired notices are readable by Guest, Member, and Patient through the same Flutter routes. Drafts are admin-only under database RLS. Notice changes have audit entries; archive preserves history.

The inbox retains published notices for later reading. The prominent detail panel can be opened from the inbox or from a validated notice ID in a native push tap. An optional image is stored in a dedicated public, non-clinical Storage bucket; no patient images, prescriptions, or private links belong there. External links must use HTTPS.

Native Android/iOS push is a separate opt-in FCM topic, `sukun_public_notices_v1`. The server-only sender claims publication outbox records and sends a public notice ID and title to the topic. A provider-accepted message does **not** prove delivery to every phone. The sender requires both a private cron token and the `SUKUN_UNIVERSAL_PUSH_RELEASE_READY` server gate; its GitHub schedule has a separate repository-variable gate. Keep both closed until native Firebase configuration, phone consent/topic registration, locked/background/cold-start tap, opt-out, and duplicate-send checks pass. Web browser-closed push requires a separately tested service worker/VAPID path; the Pages preview supplies the in-app inbox.

## Reliable background delivery on Android (2026-11)

Prayer waqt and care reminders are local alarms. On phones with aggressive power management (Honor/Huawei EMUI, Xiaomi, Oppo, Vivo, Samsung) the OS can freeze or delete them unless the user allows background activity.

- A native `sukunlife/power_settings` channel (`MainActivity.kt`) reports battery-optimisation state, opens the system one-tap "allow background activity" dialog, and opens the vendor autostart or protected-apps screen when known (falls back to app settings). Nothing is granted silently. `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` is declared for this; review it against Play policy before a Play Store release (the sideload build is unaffected).
- `ReliableDeliveryCard` is shown after the user enables prayer alerts and permanently on the notification health screen.
- Prayer alerts schedule 30 days (150 alarms) on Android instead of 14, plus a quiet "open the app to renew" notice 3 days before the last alarm. Android restores alarms after a reboot; a force stop still clears them.
- `PrayerNotificationService.diagnostics()` records alarm count, last refresh, last failure and end date, displayed on the health screen.
- Refreshes never cancel the whole reminder set first (2026-11-20). Prayer, care and personal reminders are re-scheduled in place under the same IDs, then only IDs that are no longer wanted *and still pending* are cancelled (`staleReminderIds`). Before this, every app resume and every Patient Home reload cancelled all alarms first, which left a short window with no alarms and, because the plugin's `cancel()` also dismisses a shown notification, wiped already delivered waqt and amal reminders from the tray. A failed pass now keeps the alarms it installed instead of rolling back to zero.
- Exact timing: Play-distributed builds use `SCHEDULE_EXACT_ALARM` with user-approved special access, including Android 13+. The restricted `USE_EXACT_ALARM` permission is removed at manifest merge. `PreciseAlarmWarning` offers the existing permission request when access is unavailable; scheduling falls back to inexact delivery without it. Verify permission grant, denial, app resume and actual reminder delivery on an Android device before Closed Testing. See https://developer.android.com/develop/background-work/services/alarms and https://support.google.com/googleplay/android-developer/answer/16558241.
- Not done: a background job that renews the schedule without opening the app. It would need prayer calculation in a background isolate (new dependency). The renewal notice covers that gap for now.
- Universal admin notices remain gated by `SUKUN_UNIVERSAL_PUSH_RELEASE_READY` (GitHub variable and Edge Function secret) and need `SUKUN_UNIVERSAL_BROADCAST_CRON_TOKEN`; none of these were visible in the repository's GitHub secrets and variables when checked.

## Notice centre and badge (2026-11-20)

`/announcements` is the notice centre. Signed-in Members and Patients see two tabs; guests and staff see only the notice list.

- **আমল রিমাইন্ডার**: every amal whose reminder time has passed today and is still open. Care tasks use `careReminderTime` (same rule as the phone alarm, including snooze); personal routine actions use `personalReminderTimeOn` and count only when personal reminders are enabled. The list is derived from server data (`getToday`, routine actions and today's check-ins), not from delivered notifications, because Android local alarms leave no record. A missed or dismissed notification therefore still leaves the amal here until it is done or skipped. Each item opens the same route as the notification tap, or can be marked done in place.
- **সুকুন লাইফ নোটিশ**: published notices; ones without a seen receipt (`UniversalNoticeSeenStore`) are marked "নতুন". Opening a notice records the receipt.
- `noticeCenterProvider` builds both counts and never throws. The home notice button shows a badge with the total (unseen notices plus pending amal); the guest bottom "নোটিশ" tab shows it too. The badge refreshes on app resume, pull to refresh and when returning from the notice centre or a task. It does not refresh on a timer while the app stays open.
