import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/ranging/rssi_distance_estimator.dart';

/// Vibre de plus en plus vite et fort à l'approche de la victime, pour guider
/// sans regarder l'écran.
class ProximityHaptics {
  Timer? _timer;
  ProximityZone? _zone;

  /// Change de rythme ; `null` coupe les vibrations.
  void update(ProximityZone? zone) {
    if (zone == _zone) return;
    _zone = zone;
    _timer?.cancel();
    if (zone == null) return;
    final interval = switch (zone) {
      ProximityZone.near => const Duration(milliseconds: 500),
      ProximityZone.medium => const Duration(milliseconds: 1200),
      ProximityZone.far => const Duration(milliseconds: 2500),
    };
    _vibrate(zone);
    _timer = Timer.periodic(interval, (_) => _vibrate(zone));
  }

  void dispose() => _timer?.cancel();

  static void _vibrate(ProximityZone zone) {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    switch (zone) {
      case ProximityZone.near:
        HapticFeedback.heavyImpact();
      case ProximityZone.medium:
        HapticFeedback.mediumImpact();
      case ProximityZone.far:
        HapticFeedback.lightImpact();
    }
  }
}
