import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sukun_life/core/widgets/sukun_day_part.dart';
import 'package:sukun_life/features/home/presentation/unified_home_screen.dart';
import 'package:sukun_life/features/islamic_utilities/domain/prayer_schedule.dart';

void main() {
  DateTime at(int hour, int minute) => DateTime(2026, 12, 25, hour, minute);
  PrayerTimeEntry entry(String id, DateTime time) =>
      PrayerTimeEntry(id: id, label: id, time: time);
  final fajr = entry('fajr', at(5, 15));
  final schedule = PrayerDaySchedule(
    date: DateTime(2026, 12, 25),
    entries: [
      fajr,
      entry('sunrise', at(6, 37)),
      entry('dhuhr', at(12, 0)),
      entry('asr', at(15, 40)),
      entry('maghrib', at(17, 20)),
      entry('isha', at(18, 40)),
    ],
    currentPrayer: fajr,
    nextPrayer: fajr,
    qiblaBearing: 0,
  );

  test('the header follows the prayer times of the reader', () {
    expect(homeDayPart(at(5, 0), schedule), SukunDayPart.night);
    expect(homeDayPart(at(5, 15), schedule), SukunDayPart.dawn);
    expect(homeDayPart(at(7, 10), schedule), SukunDayPart.day);
    expect(homeDayPart(at(16, 55), schedule), SukunDayPart.evening);
    expect(homeDayPart(at(18, 40), schedule), SukunDayPart.night);
  });

  test('without times for today it follows the clock', () {
    expect(homeDayPart(at(5, 0), null), SukunDayPart.dawn);
    expect(homeDayPart(at(12, 0), null), SukunDayPart.day);
    expect(homeDayPart(at(18, 0), null), SukunDayPart.evening);
    expect(homeDayPart(at(23, 0), null), SukunDayPart.night);
    expect(homeDayPart(DateTime(2026, 12, 26, 5), schedule), SukunDayPart.dawn);
  });

  test('white text stays readable on every header', () {
    for (final part in SukunDayPart.values) {
      for (final color in [
        part.headerColor,
        Color.alphaBlend(part.discColor, part.headerColor),
      ]) {
        final contrast = 1.05 / (color.computeLuminance() + 0.05);
        expect(contrast, greaterThan(4.5), reason: '$part $color');
      }
    }
  });
}
