# Sukun Life — Google Play-only Android distribution

**Decision:** 3 December 2026  
**Status:** Implementation in PR; do not treat this policy as live until the PR is merged and the Pages deployment is verified.

## Non-negotiable distribution rule

- Android app installation and every future Android update must be delivered through Google Play.
- Do not build, upload, link, or distribute APK sideload releases.
- Do not publish new APKs to GitHub Releases, Cloudflare R2, or `downloads.sukunlife.com`.
- The legacy direct-APK update manifest is disabled. The Flutter app no longer polls it or invokes Android's package installer.
- Existing historical APK assets, R2 objects, DNS records and redirect rules are retained. They are not used by the new app flow and have not been deleted.

## Everyday development

- Keep the same Flutter codebase and Web-first workflow.
- Normal pushes and pull requests run CI and the existing Flutter Web preview path.
- Normal pushes and pull requests do not build APK/AAB packages and do not upload anything to Google Play.
- Backend data, compatible Edge Function changes and remotely managed content can be released independently when the installed app already supports them. Flutter/native code or plugin changes require a new Play release.

## Internal testing release workflow

Workflow: `.github/workflows/play-release-prep.yml`  
GitHub Actions page: https://github.com/umar-vai/Sukun-app-/actions/workflows/play-release-prep.yml

1. Merge the reviewed change to `main`.
2. Open Actions → Google Play Internal Testing Release → Run workflow on `main`.
3. Enter the approved `version_name`, a unique `version_code`, and Bangla release notes (maximum 500 characters).
4. Tick `confirm_internal_upload`. Without this explicit approval the workflow stops.
5. The workflow checks the package ID, monotonic version code, Play upload-key SHA-256, production client configuration and service-account JSON structure.
6. It runs Flutter format/analyze/tests, builds one signed Android App Bundle, verifies its signature, then uploads that AAB to the **internal** Play testing track.
7. The workflow attaches a short-lived three-day AAB audit artifact. This is a Play upload artifact, not a sideload package.

The workflow is restricted to manual dispatch from `main`. The upload action is pinned to the reviewed `r0adkll/upload-google-play` v1.1.5 commit. Its only target is `tracks: internal`; it cannot publish to production.

## Required GitHub configuration

Repository secret (already reported added by the owner):

- `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`: complete Google Cloud service-account JSON. Never print it, paste it into chat, commit it, or include it in build artifacts.

GitHub environment: `play-production-prep`

Existing signing secrets and production client configuration must remain available there:

- `SUKUN_UPLOAD_KEYSTORE_BASE64`
- `SUKUN_UPLOAD_STORE_PASSWORD`
- `SUKUN_UPLOAD_KEY_ALIAS`
- `SUKUN_UPLOAD_KEY_PASSWORD`
- `SUKUN_PRODUCTION_SUPABASE_URL`
- `SUKUN_PRODUCTION_SUPABASE_PUBLISHABLE_KEY`
- `SUKUN_PRODUCTION_FIREBASE_SENDER_ID`
- `SUKUN_PRODUCTION_FIREBASE_ANDROID_API_KEY`
- `SUKUN_PRODUCTION_FIREBASE_ANDROID_APP_ID`

Environment variables:

- `SUKUN_PLAY_PACKAGE_NAME=com.sukunlife.app`
- `SUKUN_PLAY_UPLOAD_CERT_SHA256`: SHA-256 fingerprint of the approved Play upload key.
- `SUKUN_PLAY_LATEST_VERSION_CODE`: highest versionCode already uploaded to Google Play. Set it to `29` before the first automated release, then advance it after each successful upload.

The retired direct-APK feed reached versionCode 29. The workflow independently enforces a hard floor of 29 so it cannot accidentally build a lower version even if the environment variable is still 0. The next Play release must therefore use versionCode 30 or higher. Google Play itself also rejects reused version codes.

Google Play Android Developer API must be enabled in the service-account's Google Cloud project, and the service account must have app-specific Play Console permissions to view the app and release to testing tracks. The first actual upload is the end-to-end API permission check; a syntactically valid JSON secret alone does not prove API access.

## Tester delivery and production

- After the workflow succeeds, the AAB is on the Google Play internal testing track.
- Testers who have joined the internal test can update from the Play Store. Whether the update installs automatically depends on each tester's Play Store auto-update settings and device conditions.
- The app account screen opens the official Play Store listing instead of downloading an APK.
- The first automated workflow deliberately does not publish to production. After the internal test period, device QA and owner approval, production promotion must use a separate protected release gate and Google Play review where required.
- Never assume a GitHub push is equivalent to a Play upload, Play review, production release or device update.

## Legacy update-popup shutdown

The old Android builds contained a custom APK update checker. The PR disables its public JSON feed so already-installed old builds stop seeing the sideload prompt once the updated Flutter Web bundle is deployed. The next Play-distributed app version removes the checker, native APK installer channel, `REQUEST_INSTALL_PACKAGES` permission and APK FileProvider completely.

The old APK binaries and R2 objects are deliberately retained as historical artifacts. Do not delete Cloudflare objects, DNS records or existing GitHub Releases as part of this change without separate owner approval.

## Verification and release status

The PR's CI must pass before merge. After merge, verify the existing Flutter Web Pages deployment serves the same main commit and that `/updates/android.json` reports `enabled: false`. The first internal Play upload is a separate manually approved action and must be reported independently from the Web deployment.
