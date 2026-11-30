import 'dart:math' as math;

/// Một toạ độ kèm độ chính xác (mét).
class GeoPoint {
  final double latitude;
  final double longitude;
  final double accuracy;

  const GeoPoint(this.latitude, this.longitude, {this.accuracy = 5});

  String get coords =>
      '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';
}

/// Toạ độ cửa hàng (lấy từ lịch làm việc đã được duyệt).
class ShopGeo {
  final double latitude;
  final double longitude;

  const ShopGeo(this.latitude, this.longitude);

  bool get isValid =>
      latitude != 0 &&
      longitude != 0 &&
      latitude.abs() <= 90 &&
      longitude.abs() <= 180;
}

/// Khoảng cách (mét) giữa 2 toạ độ theo công thức haversine.
double distanceMeters(double lat1, double lon1, double lat2, double lon2) {
  const r = 6378137.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLon = (lon2 - lon1) * math.pi / 180;
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * math.pi / 180) *
          math.cos(lat2 * math.pi / 180) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  return 2 * r * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

/// Dịch 1 toạ độ đi [meters] mét theo hướng [bearingDeg] (0 = Bắc, 90 = Đông).
GeoPoint offsetPoint(
  double latitude,
  double longitude,
  double meters, {
  double bearingDeg = 135,
}) {
  const r = 6378137.0;
  final br = bearingDeg * math.pi / 180;
  final lat1 = latitude * math.pi / 180;
  final lng1 = longitude * math.pi / 180;
  final dr = meters / r;

  final lat2 = math.asin(math.sin(lat1) * math.cos(dr) +
      math.cos(lat1) * math.sin(dr) * math.cos(br));
  final lng2 = lng1 +
      math.atan2(
        math.sin(br) * math.sin(dr) * math.cos(lat1),
        math.cos(dr) - math.sin(lat1) * math.sin(lat2),
      );

  return GeoPoint(lat2 * 180 / math.pi, lng2 * 180 / math.pi);
}

/// Vị trí "ghim" quanh cửa hàng: cách cửa hàng một khoảng ngẫu nhiên 1-20 m.
class PinnedLocation {
  final GeoPoint point;

  /// Khoảng cách thực tế tới cửa hàng (mét) của lần ghim này.
  final double meters;

  const PinnedLocation(this.point, this.meters);
}

class MockLocation {
  /// Khoảng cách ngẫu nhiên nhỏ nhất / lớn nhất (mét).
  static const double minMeters = 1;
  static const double maxMeters = 20;

  /// Mỗi lần bật công tắc sẽ ghim một vị trí mới, cách cửa hàng 1-20 m
  /// theo một hướng ngẫu nhiên.
  ///
  /// Bám đúng cách bản Android sinh giá trị (com.ams.v2.Pin2.roll):
  /// số mét là số nguyên ngẫu nhiên, hướng là góc ngẫu nhiên 0..360 độ,
  /// và độ chính xác gửi lên là 6 m.
  static PinnedLocation randomFromShop(ShopGeo shop, {math.Random? random}) {
    final rnd = random ?? math.Random();
    final minInt = minMeters.round();
    final maxInt = maxMeters.round();
    final meters = minInt + rnd.nextInt(maxInt - minInt + 1);
    final bearing = rnd.nextDouble() * 360;
    final p = offsetPoint(
      shop.latitude,
      shop.longitude,
      meters.toDouble(),
      bearingDeg: bearing,
    );
    return PinnedLocation(
      GeoPoint(p.latitude, p.longitude, accuracy: 6),
      meters.toDouble(),
    );
  }
}
