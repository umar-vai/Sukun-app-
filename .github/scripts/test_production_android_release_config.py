"""Offline safeguards for production Android client config and Play-only releases.

Never builds Android packages, contacts Firebase/Google Play, or reads real secrets.
"""
from pathlib import Path
import json
import os
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]
GUARD = ROOT / ".github/scripts/verify-production-android-client.sh"
AAB = (ROOT / ".github/workflows/play-release-prep.yml").read_text(encoding="utf-8")
APP = (ROOT / "app/lib/app/app.dart").read_text(encoding="utf-8")
ACCOUNT = (ROOT / "app/lib/features/account/presentation/unified_account_screen.dart").read_text(encoding="utf-8")
WELCOME = (ROOT / "app/lib/features/home/presentation/public_welcome_screen.dart").read_text(encoding="utf-8")
MAIN_ACTIVITY = (ROOT / "app/android/app/src/main/kotlin/com/sukunlife/app/MainActivity.kt").read_text(encoding="utf-8")
MANIFEST = (ROOT / "app/android/app/src/main/AndroidManifest.xml").read_text(encoding="utf-8")
UPDATE_FEED = json.loads((ROOT / "app/web/updates/android.json").read_text(encoding="utf-8"))

VALID = {
    "PRODUCTION_FIREBASE_PROJECT_ID": "sukun-prod-test-project",
    "PRODUCTION_FIREBASE_SENDER_ID": "123456789012",
    "PRODUCTION_FIREBASE_ANDROID_API_KEY": "AIzaSy_example_valid_test_key_123456",
    "PRODUCTION_FIREBASE_ANDROID_APP_ID": "1:123456789012:android:012345abcdef",
}


class AndroidReleaseConfigTest(unittest.TestCase):
    def verify(self, overrides, expected):
        values = dict(VALID, **overrides)
        result = subprocess.run(
            ["bash", str(GUARD)], env={**os.environ, **values},
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(result.returncode == 0, expected, result.stderr)
        self.assertNotIn(VALID["PRODUCTION_FIREBASE_ANDROID_API_KEY"],
                         result.stderr + result.stdout)

    def test_complete_public_client(self):
        self.verify({}, True)

    def test_rejects_missing_project(self):
        self.verify({"PRODUCTION_FIREBASE_PROJECT_ID": ""}, False)

    def test_rejects_missing_sender(self):
        self.verify({"PRODUCTION_FIREBASE_SENDER_ID": ""}, False)

    def test_rejects_missing_api_key(self):
        self.verify({"PRODUCTION_FIREBASE_ANDROID_API_KEY": ""}, False)

    def test_rejects_wrong_android_app_sender(self):
        self.verify({"PRODUCTION_FIREBASE_ANDROID_APP_ID":
                     "1:999999999999:android:012345abcdef"}, False)

    def test_play_aab_has_production_firebase(self):
        for value in (
            "FIREBASE_PROJECT_ID=$PRODUCTION_FIREBASE_PROJECT_ID",
            "FIREBASE_MESSAGING_SENDER_ID=$PRODUCTION_FIREBASE_SENDER_ID",
            "FIREBASE_ANDROID_API_KEY=$PRODUCTION_FIREBASE_ANDROID_API_KEY",
            "FIREBASE_ANDROID_APP_ID=$PRODUCTION_FIREBASE_ANDROID_APP_ID",
            "ENABLE_GOOGLE_OAUTH=true",
            "ENABLE_MEMBER_SIGNUP=true",
            "verify-production-android-client.sh",
        ):
            with self.subTest(value=value):
                self.assertIn(value, AAB)

    def test_play_upload_is_manual_main_only_and_internal_track_only(self):
        self.assertIn("workflow_dispatch:", AAB)
        self.assertIn("github.ref == 'refs/heads/main'", AAB)
        self.assertIn('CONFIRM_INTERNAL_UPLOAD" == "true"', AAB)
        self.assertIn("tracks: internal", AAB)
        self.assertNotIn("tracks: production", AAB)
        self.assertIn("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON", AAB)
        self.assertIn(
            "r0adkll/upload-google-play@e738b9dd8f2476ea806d921b64aacd24f34515a5",
            AAB,
        )
        self.assertNotIn("flutter build apk", AAB)

    def test_legacy_direct_apk_distribution_is_disabled(self):
        self.assertFalse(UPDATE_FEED["enabled"])
        self.assertEqual(UPDATE_FEED["apk_url"], "")
        self.assertEqual(UPDATE_FEED["sha256"], "")
        for path in (
            ".github/workflows/android-sideload-release.yml",
            ".github/workflows/prepare-draft-android-update.yml",
            ".github/workflows/qa-connected-android.yml",
            "app/lib/core/updates/android_release.dart",
            "app/lib/core/updates/android_update_service.dart",
            "app/lib/core/updates/android_update_panel.dart",
        ):
            self.assertFalse((ROOT / path).exists(), path)

    def test_app_uses_play_store_not_direct_apk_installer(self):
        self.assertNotIn("AndroidUpdateAutoPopup", APP)
        self.assertNotIn("checkAndroidUpdateManually", ACCOUNT)
        self.assertIn(
            "play.google.com/store/apps/details?id=com.sukunlife.app",
            ACCOUNT,
        )
        self.assertNotIn("AndroidUpdateService", WELCOME)
        self.assertNotIn("downloads.sukunlife.com", WELCOME)
        self.assertNotIn("enqueueVerifiedApk", MAIN_ACTIVITY)
        self.assertNotIn("openInstaller", MAIN_ACTIVITY)
        self.assertNotIn("REQUEST_INSTALL_PACKAGES", MANIFEST)
        self.assertNotIn("apkprovider", MANIFEST)


if __name__ == "__main__":
    unittest.main()
