# Play privacy and account deletion release gate — 2026-12-02

Public static HTML lives in app/web/ and travels with the existing Flutter Pages artifact. Intended custom-domain routes: https://app.sukunlife.com/privacy-policy.html and https://app.sukunlife.com/account-deletion.html. Do not change DNS, the public marketing website, or the legacy dashboard. Verify both HTTP 200 pages contain the expected heading and cross-links after green CI deployment. No new APK/AAB required for this change alone.

## Owner approval before Play submission

- Confirm Sukun Life Counselling Service is the correct operating entity and privacy contact; the published helpline 01915109430 is listed on https://www.sukunlife.com/ and https://sukunlife.com/contact. Assign a support owner to receive deletion requests via that channel and test a request end-to-end. The public pages specify a support-assisted process, not a new automated deletion endpoint.
- Confirm actual retention periods, legal/clinical exceptions, backup retention, processing timeline, service providers, and actual data flows (including location, media, Google, Gemini, Firebase, family/CRM). Update the public disclosures and Play Data Safety to match the shipped build. No unverified numerical retention promises.
- Confirm health-data processing and AI provider terms/consent. Do not submit a false Data Safety or Health declaration.
- Establish a secure deletion runbook: verify ownership without collecting passwords or OTP; enumerate account-owned records and affected family profiles; handle CRM and backup copies; preserve only required legal/security records; remove associated eligible data and revoke auth sessions using authorized server-side operations; verify cross-account isolation; send confirmation. Test on synthetic accounts, not real patients. No destructive production operation authorized in this PR.
- Confirm public page access without sign-in; test in-app account and login links on web and on the next authorized Android build. Check guest access and signup path.
- Existing Android manifest includes self-hosted APK install and exact-alarm permissions; separately assess Play eligibility before native release.

Reference: https://support.google.com/googleplay/android-developer/answer/10144311 and https://support.google.com/googleplay/android-developer/answer/13327111.
