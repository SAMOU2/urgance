import 'package:dzrescue_mesh/core/ranging/rssi_distance_estimator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DistanceEstimate estimateOf(List<int> samples) {
    final estimator = RssiDistanceEstimator();
    samples.forEach(estimator.add);
    return estimator.estimate!;
  }

  test('applique le modèle log-distance', () {
    final estimator = RssiDistanceEstimator();
    expect(estimator.distanceFor(-59), closeTo(1, 1e-9));
    expect(estimator.distanceFor(-89), closeTo(10, 1e-9));
    expect(
      RssiDistanceEstimator(pathLossExponent: 2.7).distanceFor(-86),
      closeTo(10, 1e-9),
    );
  });

  test('écarte le minimum et le maximum de la fenêtre', () {
    final estimate = estimateOf([-80, -30, -82, -120, -81]);
    expect(estimate.filteredRssi, -81);
    expect(estimate.isStable, isTrue);
  });

  test('ne garde que les cinq dernières mesures', () {
    final estimate = estimateOf([-40, -40, -40, -90, -90, -90, -90, -90]);
    expect(estimate.filteredRssi, -90);
    expect(estimate.sampleCount, 5);
  });

  test('reste défini mais instable avec peu de mesures', () {
    expect(RssiDistanceEstimator().estimate, isNull);
    expect(estimateOf([-70]).filteredRssi, -70);
    expect(estimateOf([-70, -80]).filteredRssi, -75);
    expect(estimateOf([-70, -80, -72]).filteredRssi, -72);
    expect(estimateOf([-70, -80, -72, -71]).isStable, isFalse);
  });

  test('ignore les valeurs « RSSI indisponible »', () {
    final estimator = RssiDistanceEstimator()
      ..add(127)
      ..add(0);
    expect(estimator.estimate, isNull);
  });

  test('classe les distances en trois zones', () {
    expect(ProximityZone.fromMeters(9.9), ProximityZone.near);
    expect(ProximityZone.fromMeters(10), ProximityZone.medium);
    expect(ProximityZone.fromMeters(40), ProximityZone.medium);
    expect(ProximityZone.fromMeters(40.1), ProximityZone.far);
  });
}
