#!/usr/bin/env python3
"""Static safeguards for the Google Play-only Android release path."""
from pathlib import Path
import json
import re
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
gradle = (root / "app/android/app/build.gradle.kts").read_text(encoding="utf-8")
manifest = (root / "app/android/app/src/main/AndroidManifest.xml").read_text(encoding="utf-8")
ignore = (root / ".gitignore").read_text(encoding="utf-8")
workflow = (root / ".github/workflows/play-release-prep.yml").read_text(encoding="utf-8")
update_feed = json.loads((root / "app/web/updates/android.json").read_text(encoding="utf-8"))
app_root = (root / "app/lib/app/app.dart").read_text(encoding="utf-8")
account = (root / "app/lib/features/account/presentation/unified_account_screen.dart").read_text(encoding="utf-8")
welcome = (root / "app/lib/features/home/presentation/public_welcome_screen.dart").read_text(encoding="utf-8")
main_activity = (root / "app/android/app/src/main/kotlin/com/sukunlife/app/MainActivity.kt").read_text(encoding="utf-8")

android_ns = "{http://schemas.android.com/apk/res/android}"
tools_ns = "{http://schemas.android.com/tools}"
permission_nodes = ET.fromstring(manifest).findall("uses-permission")
restricted = [p for p in permission_nodes
              if p.get(android_ns + "name") == "android.permission.USE_EXACT_ALARM"]
scheduled = [p for p in permission_nodes
             if p.get(android_ns + "name") == "android.permission.SCHEDULE_EXACT_ALARM"]

checks = {
    "restricted exact alarm permission explicitly removed": (
        len(restricted) == 1 and restricted[0].get(tools_ns + "node") == "remove"
    ),
    "user-approved exact scheduling available on modern Android": (
        len(scheduled) == 1
        and scheduled[0].get(android_ns + "maxSdkVersion") is None
        and scheduled[0].get(tools_ns + "node") != "remove"
    ),
    "app ID fixed": bool(re.search(r'applicationId\s*=\s*"com\.sukunlife\.app"', gradle)),
    "compile SDK 36": bool(re.search(r"compileSdk\s*=\s*36", gradle)),
    "target SDK 36": bool(re.search(r"targetSdk\s*=\s*36", gradle)),
    "no debug release signing": 'signingConfigs.getByName("debug")' not in gradle,
    "release signing fail-closed": "releaseTaskRequested && !uploadSigningConfigured" in gradle,
    "approved keystore injected": "SUKUN_UPLOAD_KEYSTORE_PATH" in gradle,
    "release network permission": 'android.permission.INTERNET' in manifest,
    "no Android auto backup": 'android:allowBackup="false"' in manifest,
    "ignore local signing secrets": all(x in ignore for x in ("**/android/key.properties", "*.jks", "*.keystore")),
    "manual workflow dispatch": "workflow_dispatch:" in workflow,
    "main branch release guard": "github.ref == 'refs/heads/main'" in workflow,
    "explicit internal upload approval": 'CONFIRM_INTERNAL_UPLOAD" == "true"' in workflow,
    "service account secret wired": "GOOGLE_PLAY_SERVICE_ACCOUNT_JSON" in workflow,
    "Play upload action pinned": "r0adkll/upload-google-play@e738b9dd8f2476ea806d921b64aacd24f34515a5" in workflow,
    "internal track only": "tracks: internal" in workflow and "tracks: production" not in workflow,
    "legacy direct APK version floor": "legacy_floor=29" in workflow,
    "signed bundle verification": "jarsigner -verify" in workflow,
    "legacy update feed disabled": update_feed.get("enabled") is False,
    "no automatic APK popup": "AndroidUpdateAutoPopup" not in app_root,
    "account update action opens Play Store": "play.google.com/store/apps/details?id=com.sukunlife.app" in account,
    "no direct APK download landing": "AndroidUpdateService" not in welcome and "downloads.sukunlife.com" not in welcome,
    "no native sideload channel": "enqueueVerifiedApk" not in main_activity and "openInstaller" not in main_activity,
    "no install-packages permission": "REQUEST_INSTALL_PACKAGES" not in manifest,
    "no APK FileProvider": "apkprovider" not in manifest,
    "old sideload workflows removed": all(
        not (root / path).exists()
        for path in (
            ".github/workflows/android-sideload-release.yml",
            ".github/workflows/prepare-draft-android-update.yml",
            ".github/workflows/qa-connected-android.yml",
        )
    ),
}
for name, ok in checks.items():
    print(f'{"PASS" if ok else "FAIL"} {name}')
if not all(checks.values()):
    raise SystemExit("Google Play-only Android release preflight FAILED")
print("Google Play-only Android release preflight PASSED (static policy only; no AAB built or uploaded).")
