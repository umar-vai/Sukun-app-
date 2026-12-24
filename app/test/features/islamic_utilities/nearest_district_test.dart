import 'package:flutter_test/flutter_test.dart';
import 'package:sukun_life/features/islamic_utilities/domain/nearest_district.dart';
import 'package:sukun_life/features/islamic_utilities/domain/utility_location.dart';

void main() {
  UtilityLocation device(
    double latitude,
    double longitude, {
    String timezone = 'Asia/Dhaka',
  }) => UtilityLocation(
    id: 'device',
    name: 'Current location',
    latitude: latitude,
    longitude: longitude,
    timezone: timezone,
    source: UtilityLocationSource.device,
  );

  test('a chosen city keeps its name', () {
    for (final city in manualBangladeshCities) {
      expect(city.displayName, city.name);
    }
  });

  test('a device position is named after the nearest district town', () {
    expect(device(23.75, 90.39).displayName, 'ঢাকা এলাকা');
    expect(device(23.99, 90.38).displayName, 'গাজীপুর এলাকা');
    expect(device(21.45, 91.97).displayName, 'কক্সবাজার এলাকা');
    // Too far from any town to name honestly.
    expect(device(20.86, 92.30).displayName, 'বর্তমান অবস্থান');
  });

  test('every selectable city sits next to its own district town', () {
    for (final city in manualBangladeshCities) {
      expect(
        device(city.latitude, city.longitude).displayName,
        '${city.name} এলাকা',
      );
    }
  });

  test('outside Bangladesh no place is guessed', () {
    expect(
      device(23.83, 91.28, timezone: 'Asia/Kolkata').displayName,
      'বর্তমান অবস্থান',
    );
    expect(
      device(21.42, 39.83, timezone: 'Asia/Riyadh').displayName,
      'বর্তমান অবস্থান',
    );
  });
}
