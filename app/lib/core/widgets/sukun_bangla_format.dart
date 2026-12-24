/// Display-only Bangla formatting helpers that do not depend on Intl locale
/// initialization, so they render identically on every device and in tests.
library;

const _banglaDigits = '০১২৩৪৫৬৭৮৯';

const _banglaWeekdays = [
  'সোমবার',
  'মঙ্গলবার',
  'বুধবার',
  'বৃহস্পতিবার',
  'শুক্রবার',
  'শনিবার',
  'রবিবার',
];

const _banglaMonths = [
  'জানুয়ারি',
  'ফেব্রুয়ারি',
  'মার্চ',
  'এপ্রিল',
  'মে',
  'জুন',
  'জুলাই',
  'আগস্ট',
  'সেপ্টেম্বর',
  'অক্টোবর',
  'নভেম্বর',
  'ডিসেম্বর',
];

String banglaDigits(Object value) => value.toString().replaceAllMapped(
  RegExp(r'[0-9]'),
  (match) => _banglaDigits[int.parse(match.group(0)!)],
);

/// e.g. "সোমবার, ২ নভেম্বর"
String banglaWeekdayDate(DateTime date) => banglaDigits(
  '${_banglaWeekdays[date.weekday - 1]}, ${date.day} ${_banglaMonths[date.month - 1]}',
);

/// e.g. "সকাল ৬:৩০"
///
/// Only UTC values move to the phone's zone. A prayer time is a `TZDateTime`
/// already in the zone of the chosen place, and its `toLocal` would shift it
/// to the timezone package's own default, UTC.
String banglaClock(DateTime time) {
  final local = time.isUtc ? time.toLocal() : time;
  return banglaHourMinute(local.hour, local.minute);
}

/// The [banglaClock] text for a plain time of day with no date. Every screen
/// uses this one rule, so the same reminder never reads as বিকেল in one place
/// and সন্ধ্যা in another.
String banglaHourMinute(int hour, int minute) {
  final twelve = hour % 12 == 0 ? 12 : hour % 12;
  final period = switch (hour) {
    < 4 => 'রাত',
    < 12 => 'সকাল',
    < 16 => 'দুপুর',
    < 18 => 'বিকেল',
    < 20 => 'সন্ধ্যা',
    _ => 'রাত',
  };
  return banglaDigits('$period $twelve:${minute.toString().padLeft(2, '0')}');
}

/// e.g. "০২/১১/২০২৬"
String banglaDate(DateTime date) => banglaDigits(
  '${date.day.toString().padLeft(2, '0')}/'
  '${date.month.toString().padLeft(2, '0')}/${date.year}',
);
