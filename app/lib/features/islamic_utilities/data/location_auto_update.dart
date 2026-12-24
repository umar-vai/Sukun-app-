import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sukun_life/features/islamic_utilities/data/islamic_utilities_providers.dart';
import 'package:sukun_life/features/islamic_utilities/data/prayer_notification_service.dart';
import 'package:sukun_life/features/islamic_utilities/data/utility_location_gateway.dart';
import 'package:sukun_life/features/islamic_utilities/data/utility_preferences_store.dart';
import 'package:sukun_life/features/islamic_utilities/domain/utility_location.dart';

final locationAutoUpdaterProvider = Provider<LocationAutoUpdater>(
  (ref) => LocationAutoUpdater(
    store: ref.watch(utilityPreferencesStoreProvider),
    gateway: ref.watch(utilityLocationGatewayProvider),
    onMoved: () => ref.read(prayerNotificationServiceProvider).refresh(),
  ),
);

/// Follows the phone when the app is opened, for readers who chose "current
/// location". A city picked by hand is a decision and is never replaced, and
/// opening the app never asks for permission.
class LocationAutoUpdater {
  LocationAutoUpdater({
    required this.store,
    required this.gateway,
    required this.onMoved,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final UtilityPreferencesStore store;
  final UtilityLocationGateway gateway;

  /// Reschedules the prayer reminders for the new place.
  final Future<void> Function() onMoved;
  final DateTime Function() _clock;

  /// Prayer times shift by seconds within this distance.
  static const minimumMoveKm = 3.0;
  static const _retryAfter = Duration(minutes: 10);

  DateTime? _lastCheck;
  bool _running = false;

  /// True when a new place was saved.
  Future<bool> run() async {
    final now = _clock();
    final last = _lastCheck;
    if (_running || (last != null && now.difference(last) < _retryAfter)) {
      return false;
    }
    _running = true;
    try {
      final before = await store.load();
      if (!before.isComplete ||
          before.location!.source != UtilityLocationSource.device) {
        return false;
      }
      _lastCheck = now;
      final found = await gateway.currentLocationIfAllowed();
      if (found == null) return false;
      // Settings may have been changed while the phone was being located.
      final latest = await store.load();
      final saved = latest.location;
      if (!latest.isComplete || saved!.source != UtilityLocationSource.device) {
        return false;
      }
      if (saved.timezone == found.timezone &&
          _distanceKm(saved, found) < minimumMoveKm) {
        return false;
      }
      await store.save(latest.copyWith(location: found));
      try {
        await onMoved();
      } on Object {
        // The new place stays saved; opening the app retries scheduling.
      }
      return true;
    } on Object {
      // No signal or a slow fix: keep using the last saved place.
      return false;
    } finally {
      _running = false;
    }
  }

  static double _distanceKm(UtilityLocation a, UtilityLocation b) {
    double rad(double degrees) => degrees * math.pi / 180;
    final h =
        math.pow(math.sin(rad(b.latitude - a.latitude) / 2), 2) +
        math.cos(rad(a.latitude)) *
            math.cos(rad(b.latitude)) *
            math.pow(math.sin(rad(b.longitude - a.longitude) / 2), 2);
    return 12742 * math.asin(math.min(1, math.sqrt(h)));
  }
}
