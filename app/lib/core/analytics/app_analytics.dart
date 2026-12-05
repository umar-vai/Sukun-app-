import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Usage analytics for closed-test and release monitoring.
///
/// Privacy contract (AGENTS.md section 7):
/// * Only the opaque Supabase user UUID and the role name are attached.
/// * Never pass names, emails, phone numbers, prescription text, notes or
///   resource titles. Event parameters are limited to the fixed enums below.
/// * Every call is a silent no-op when Firebase is not configured (tests,
///   previews, builds without FIREBASE_* defines) and never throws.
abstract final class AppAnalytics {
  static FirebaseAnalytics? get _analytics {
    if (Firebase.apps.isEmpty) return null;
    return FirebaseAnalytics.instance;
  }

  /// Call when the signed-in identity changes. Pass null on sign-out.
  static Future<void> setIdentity({String? userId, String? role}) async {
    try {
      final analytics = _analytics;
      if (analytics == null) return;
      await analytics.setUserId(id: userId);
      await analytics.setUserProperty(name: 'app_role', value: role);
    } on Object catch (error) {
      debugPrint('AppAnalytics.setIdentity skipped: ${error.runtimeType}');
    }
  }

  /// A patient care task changed state: completed, snoozed or skipped.
  static Future<void> careTaskUpdated(String status) =>
      _log('care_task_updated', {'status': status});

  /// A personal routine check-in: done or skipped.
  static Future<void> routineOutcome(String outcome) =>
      _log('routine_outcome', {'outcome': outcome});

  static Future<void> _log(String name, Map<String, Object> params) async {
    try {
      await _analytics?.logEvent(name: name, parameters: params);
    } on Object catch (error) {
      debugPrint('AppAnalytics.$name skipped: ${error.runtimeType}');
    }
  }
}
