import 'package:flutter_test/flutter_test.dart';
import 'package:sukun_life/features/islamic_utilities/data/location_auto_update.dart';
import 'package:sukun_life/features/islamic_utilities/data/utility_location_gateway.dart';
import 'package:sukun_life/features/islamic_utilities/data/utility_preferences_store.dart';
import 'package:sukun_life/features/islamic_utilities/domain/prayer_settings.dart';
import 'package:sukun_life/features/islamic_utilities/domain/utility_location.dart';

UtilityLocation _device(double latitude, double longitude) => UtilityLocation(
  id: 'device',
  name: 'Current location',
  latitude: latitude,
  longitude: longitude,
  timezone: 'Asia/Dhaka',
  source: UtilityLocationSource.device,
);

final _dhaka = _device(23.81, 90.41);
final _sylhet = _device(24.89, 91.87);

class _Store implements UtilityPreferencesStore {
  _Store(UtilityLocation location) {
    choose(location);
  }

  late PrayerUtilitySettings settings;

  void choose(UtilityLocation location) => settings = PrayerUtilitySettings(
    location: location,
    calculationMethod: PrayerCalculationMethodOption.karachi,
    asrConvention: AsrConvention.hanafi,
  );

  @override
  Future<PrayerUtilitySettings> load() async => settings;

  @override
  Future<void> save(PrayerUtilitySettings value) async => settings = value;
}

class _Gateway implements UtilityLocationGateway {
  _Gateway(this.read);

  final UtilityLocation? Function() read;
  int reads = 0;

  @override
  Future<UtilityLocation?> currentLocationIfAllowed() async {
    reads++;
    return read();
  }

  @override
  Future<UtilityLocation> requestCurrentLocation() =>
      fail('Opening the app must never ask for permission.');

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<void> openLocationSettings() async {}
}

void main() {
  late DateTime now;
  late int rescheduled;

  setUp(() {
    now = DateTime(2026, 12, 25, 12);
    rescheduled = 0;
  });

  LocationAutoUpdater updater(_Store store, _Gateway gateway) =>
      LocationAutoUpdater(
        store: store,
        gateway: gateway,
        onMoved: () async => rescheduled++,
        clock: () => now,
      );

  test('a new district is saved and the reminders follow', () async {
    final store = _Store(_dhaka);
    expect(await updater(store, _Gateway(() => _sylhet)).run(), isTrue);
    expect(store.settings.location, same(_sylhet));
    expect(store.settings.asrConvention, AsrConvention.hanafi);
    expect(rescheduled, 1);
  });

  test('a city chosen by hand is never replaced or even checked', () async {
    final store = _Store(manualBangladeshCities.first);
    final gateway = _Gateway(() => _sylhet);
    expect(await updater(store, gateway).run(), isFalse);
    expect(store.settings.location, same(manualBangladeshCities.first));
    expect(gateway.reads, 0);
  });

  test('a short walk, no permission or no signal changes nothing', () async {
    for (final read in <UtilityLocation? Function()>[
      () => _device(23.815, 90.412),
      () => null,
      () => throw const LocationAccessException(LocationAccessFailure.timedOut),
    ]) {
      final store = _Store(_dhaka);
      expect(await updater(store, _Gateway(read)).run(), isFalse);
      expect(store.settings.location, same(_dhaka));
    }
    expect(rescheduled, 0);
  });

  test('a city chosen while the phone was being located wins', () async {
    final store = _Store(_dhaka);
    final gateway = _Gateway(() {
      store.choose(manualBangladeshCities.last);
      return _sylhet;
    });
    expect(await updater(store, gateway).run(), isFalse);
    expect(store.settings.location, same(manualBangladeshCities.last));
  });

  test('quick returns to the app do not wake the GPS again', () async {
    final gateway = _Gateway(() => _dhaka);
    final service = updater(_Store(_dhaka), gateway);
    await service.run();
    now = now.add(const Duration(minutes: 2));
    await service.run();
    expect(gateway.reads, 1);
    now = now.add(const Duration(minutes: 10));
    await service.run();
    expect(gateway.reads, 2);
  });
}
