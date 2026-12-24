import 'dart:math' as math;

import 'package:sukun_life/features/islamic_utilities/domain/utility_location.dart';

/// District towns of Bangladesh with approximate centres. Used only to give a
/// device position a readable name on the phone itself, so the position is
/// never sent to a naming service. Never used to calculate prayer times.
const _districts = <(String, double, double)>[
  ('ঢাকা', 23.81, 90.41),
  ('গাজীপুর', 24.00, 90.42),
  ('নারায়ণগঞ্জ', 23.62, 90.50),
  ('নরসিংদী', 23.92, 90.72),
  ('মুন্সীগঞ্জ', 23.54, 90.53),
  ('মানিকগঞ্জ', 23.86, 90.00),
  ('টাঙ্গাইল', 24.25, 89.92),
  ('কিশোরগঞ্জ', 24.44, 90.78),
  ('ফরিদপুর', 23.61, 89.84),
  ('রাজবাড়ী', 23.76, 89.64),
  ('গোপালগঞ্জ', 23.01, 89.83),
  ('মাদারীপুর', 23.16, 90.19),
  ('শরীয়তপুর', 23.22, 90.35),
  ('চট্টগ্রাম', 22.36, 91.78),
  ('কক্সবাজার', 21.43, 91.98),
  ('রাঙ্গামাটি', 22.64, 92.20),
  ('খাগড়াছড়ি', 23.11, 91.98),
  ('বান্দরবান', 22.20, 92.22),
  ('ফেনী', 23.02, 91.40),
  ('নোয়াখালী', 22.87, 91.10),
  ('লক্ষ্মীপুর', 22.94, 90.84),
  ('কুমিল্লা', 23.46, 91.18),
  ('চাঁদপুর', 23.23, 90.65),
  ('ব্রাহ্মণবাড়িয়া', 23.96, 91.11),
  ('সিলেট', 24.89, 91.87),
  ('মৌলভীবাজার', 24.48, 91.77),
  ('হবিগঞ্জ', 24.38, 91.41),
  ('সুনামগঞ্জ', 25.07, 91.40),
  ('রাজশাহী', 24.37, 88.60),
  ('নাটোর', 24.42, 88.98),
  ('নওগাঁ', 24.80, 88.94),
  ('চাঁপাইনবাবগঞ্জ', 24.60, 88.27),
  ('পাবনা', 24.01, 89.24),
  ('সিরাজগঞ্জ', 24.45, 89.70),
  ('বগুড়া', 24.85, 89.37),
  ('জয়পুরহাট', 25.10, 89.02),
  ('খুলনা', 22.82, 89.55),
  ('বাগেরহাট', 22.66, 89.79),
  ('সাতক্ষীরা', 22.72, 89.07),
  ('যশোর', 23.17, 89.21),
  ('নড়াইল', 23.17, 89.51),
  ('মাগুরা', 23.49, 89.42),
  ('ঝিনাইদহ', 23.54, 89.17),
  ('কুষ্টিয়া', 23.90, 89.12),
  ('চুয়াডাঙ্গা', 23.64, 88.85),
  ('মেহেরপুর', 23.76, 88.63),
  ('বরিশাল', 22.70, 90.36),
  ('ভোলা', 22.69, 90.65),
  ('পটুয়াখালী', 22.36, 90.33),
  ('বরগুনা', 22.16, 90.12),
  ('ঝালকাঠি', 22.64, 90.20),
  ('পিরোজপুর', 22.58, 89.97),
  ('রংপুর', 25.74, 89.26),
  ('দিনাজপুর', 25.63, 88.64),
  ('ঠাকুরগাঁও', 26.03, 88.46),
  ('পঞ্চগড়', 26.34, 88.55),
  ('নীলফামারী', 25.93, 88.86),
  ('লালমনিরহাট', 25.92, 89.45),
  ('কুড়িগ্রাম', 25.81, 89.64),
  ('গাইবান্ধা', 25.33, 89.54),
  ('ময়মনসিংহ', 24.75, 90.40),
  ('জামালপুর', 24.94, 89.94),
  ('শেরপুর', 25.02, 90.02),
  ('নেত্রকোনা', 24.88, 90.73),
];

const _maxDistanceKm = 60.0;

extension UtilityLocationLabel on UtilityLocation {
  /// Short Bangla name for the screen. A device position is named after the
  /// nearest district town, as an area because the match is approximate.
  String get displayName {
    if (source == UtilityLocationSource.manual) return name;
    final district = _nearestDistrict;
    return district == null ? 'বর্তমান অবস্থান' : '$district এলাকা';
  }

  /// The same place in as few letters as possible, for the home prayer box.
  String get shortName => source == UtilityLocationSource.manual
      ? name
      : _nearestDistrict ?? 'বর্তমান স্থান';

  String? get _nearestDistrict {
    // The time zone keeps positions just across the border unnamed.
    if (timezone != 'Asia/Dhaka') return null;
    var best = double.infinity;
    var label = '';
    for (final (district, lat, lng) in _districts) {
      // A flat approximation is accurate enough over a few dozen kilometres.
      final dy = (lat - latitude) * 111.2;
      final dx = (lng - longitude) * 111.2 * math.cos(latitude * math.pi / 180);
      final distance = math.sqrt(dx * dx + dy * dy);
      if (distance < best) {
        best = distance;
        label = district;
      }
    }
    return best <= _maxDistanceKm ? label : null;
  }
}
