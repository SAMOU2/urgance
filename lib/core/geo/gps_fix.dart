import 'dart:math' as math;

/// Un relevé GPS : position WGS-84 et instant du relevé.
class GpsFix {
  const GpsFix({
    required this.latitude,
    required this.longitude,
    required this.timestamp,
  }) : assert(latitude >= -90 && latitude <= 90),
       assert(longitude >= -180 && longitude <= 180);

  final double latitude;
  final double longitude;
  final DateTime timestamp;

  /// Ex. « 36.4581° N, 4.1294° E ».
  String get label {
    final ns = latitude >= 0 ? 'N' : 'S';
    final ew = longitude >= 0 ? 'E' : 'O';
    return '${latitude.abs().toStringAsFixed(4)}° $ns, '
        '${longitude.abs().toStringAsFixed(4)}° $ew';
  }

  /// Distance orthodromique (haversine) en mètres.
  double distanceTo(GpsFix other) {
    final dLat = _rad(other.latitude - latitude);
    final dLon = _rad(other.longitude - longitude);
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(_rad(latitude)) *
            math.cos(_rad(other.latitude)) *
            math.pow(math.sin(dLon / 2), 2);
    return 2 * _earthRadiusM * math.asin(math.sqrt(a));
  }

  /// Cap initial vers [other], en degrés depuis le nord géographique (0–360).
  double bearingTo(GpsFix other) {
    final lat1 = _rad(latitude);
    final lat2 = _rad(other.latitude);
    final dLon = _rad(other.longitude - longitude);
    final y = math.sin(dLon) * math.cos(lat2);
    final x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
    return (math.atan2(y, x) * 180 / math.pi) % 360;
  }

  static const _earthRadiusM = 6371000.0;

  static double _rad(double deg) => deg * math.pi / 180;
}
