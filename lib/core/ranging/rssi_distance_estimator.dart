import 'dart:collection';
import 'dart:math' as math;

/// Zone de proximité. Le RSSI est trop bruité pour garantir un chiffre au mètre
/// près : la zone est l'information fiable, la distance un ordre de grandeur.
enum ProximityZone {
  near('Très proche (< 10 m)'),
  medium('Proche (10 – 40 m)'),
  far('Éloigné (> 40 m)');

  const ProximityZone(this.label);

  final String label;

  static ProximityZone fromMeters(double meters) => switch (meters) {
    < 10 => near,
    <= 40 => medium,
    _ => far,
  };
}

class DistanceEstimate {
  const DistanceEstimate({
    required this.meters,
    required this.filteredRssi,
    required this.sampleCount,
  });

  final double meters;
  final double filteredRssi;
  final int sampleCount;

  ProximityZone get zone => ProximityZone.fromMeters(meters);

  /// Faux tant que la fenêtre de mesure n'est pas remplie.
  bool get isStable => sampleCount == RssiDistanceEstimator.windowSize;
}

/// Estime une distance à partir du RSSI d'un seul émetteur.
///
/// Filtrage : moyenne glissante élaguée sur les [windowSize] dernières mesures
/// (minimum et maximum écartés), puis modèle log-distance
/// `d = 10^((txPower − rssi) / (10 × n))`.
class RssiDistanceEstimator {
  RssiDistanceEstimator({this.txPower = -59, this.pathLossExponent = 3.0})
    : assert(pathLossExponent >= 2.7 && pathLossExponent <= 3.5);

  static const int windowSize = 5;

  /// RSSI attendu à 1 m de l'émetteur (dBm). Varie selon les téléphones.
  final double txPower;

  /// Facteur d'atténuation n : 2,7 (relief dégagé) à 3,5 (forêt dense).
  final double pathLossExponent;

  final Queue<int> _window = Queue<int>();

  /// Ajoute une mesure (dBm). Android et iOS signalent un RSSI indisponible par
  /// 127, et iOS parfois par 0 : ces valeurs sont ignorées.
  void add(int rssi) {
    if (rssi >= 0 || rssi < -127) return;
    _window.addLast(rssi);
    if (_window.length > windowSize) _window.removeFirst();
  }

  void reset() => _window.clear();

  /// Estimation courante, ou `null` si aucune mesure n'a été reçue.
  DistanceEstimate? get estimate {
    if (_window.isEmpty) return null;
    final sorted = _window.toList()..sort();
    // Sous 3 mesures, écarter min et max ne laisserait rien.
    final kept = sorted.length < 3
        ? sorted
        : sorted.sublist(1, sorted.length - 1);
    final filtered = kept.reduce((a, b) => a + b) / kept.length;
    return DistanceEstimate(
      meters: distanceFor(filtered),
      filteredRssi: filtered,
      sampleCount: _window.length,
    );
  }

  double distanceFor(double rssi) =>
      math.pow(10, (txPower - rssi) / (10 * pathLossExponent)).toDouble();
}
