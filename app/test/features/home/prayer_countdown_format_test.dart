import 'package:flutter_test/flutter_test.dart';
import 'package:sukun_life/features/home/presentation/unified_home_screen.dart';

void main() {
  test('countdown shows 50 minutes and decrements every second', () {
    expect(formatPrayerCountdown(const Duration(minutes: 50)), '০০:৫০:০০');
    expect(
      formatPrayerCountdown(const Duration(minutes: 49, seconds: 59)),
      '০০:৪৯:৫৯',
    );
    expect(formatPrayerCountdown(Duration.zero), '০০:০০:০০');
    expect(formatPrayerCountdown(const Duration(seconds: -2)), '০০:০০:০০');
    expect(
      formatPrayerCountdown(const Duration(hours: 2, minutes: 3, seconds: 4)),
      '০২:০৩:০৪',
    );
  });
}
