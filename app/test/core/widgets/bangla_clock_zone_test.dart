import 'package:flutter_test/flutter_test.dart';
import 'package:sukun_life/core/widgets/sukun_bangla_format.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  test('a prayer time keeps the clock of its own place', () {
    tz_data.initializeTimeZones();
    final fajr = tz.TZDateTime(
      tz.getLocation('Asia/Dhaka'),
      2026,
      12,
      25,
      5,
      16,
    );
    expect(banglaClock(fajr), 'সকাল ৫:১৬');
  });

  test('a stored UTC time is still shown in the phone zone', () {
    final utc = DateTime.utc(2026, 12, 25, 6);
    final local = utc.toLocal();
    expect(banglaClock(utc), banglaHourMinute(local.hour, local.minute));
  });
}
