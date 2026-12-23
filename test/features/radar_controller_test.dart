import 'package:dzrescue_mesh/core/mesh/mesh_gateway.dart';
import 'package:dzrescue_mesh/core/protocol/sos_packet.dart';
import 'package:dzrescue_mesh/core/ranging/rssi_distance_estimator.dart';
import 'package:dzrescue_mesh/features/radar/radar_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_gateway.dart';

void main() {
  late FakeGateway gateway;
  late RadarController radar;
  late DateTime now;

  setUp(() {
    now = t0;
    gateway = FakeGateway();
    radar = RadarController(gateway: gateway, ownUserId: 7, now: () => now);
  });
  tearDown(() => radar.dispose());

  void receiveDirect(int rssi, {int count = 5}) {
    for (var i = 0; i < count; i++) {
      now = now.add(const Duration(seconds: 1));
      gateway.receive(victim(), at: now, rssi: rssi);
    }
  }

  test('estime la distance une fois la fenêtre remplie', () {
    receiveDirect(-80, count: 4);
    expect(radar.signal, SignalState.direct);
    expect(radar.radioRange, isNull);
    receiveDirect(-80, count: 1);
    expect(radar.radioRange!.zone, ProximityZone.near);
  });

  test('un relais proche ne rapproche pas la victime', () {
    receiveDirect(-100);
    final before = radar.radioRange!.meters;
    for (var i = 0; i < 10; i++) {
      gateway.receive(victim(ttl: 9), at: now, rssi: -40, from: 'relais');
    }
    expect(radar.radioRange!.meters, before);
  });

  test('sans trame directe, aucune distance radio', () {
    gateway.receive(victim(ttl: 4), at: now, rssi: -40);
    expect(radar.signal, SignalState.relayed);
    expect(radar.radioRange, isNull);
  });

  test('un signal trop ancien est déclaré perdu', () {
    receiveDirect(-80);
    now = now.add(const Duration(seconds: 16));
    expect(radar.radioRange, isNull);
    now = now.add(const Duration(minutes: 1));
    expect(radar.signal, SignalState.lost);
  });

  test("une copie relayée en retard n'écrase pas l'état récent", () {
    final old = victim(status: VictimStatus.lost, fix: fixAt(36, 4));
    final recent = victim(
      messageId: 2,
      status: VictimStatus.critical,
      fix: fixAt(36, 4, at: t0.add(const Duration(minutes: 5))),
    );
    gateway
      ..receive(old, at: now)
      ..receive(recent, at: now)
      ..receive(old.relayed()!, at: now);
    expect(radar.selected!.packet.status, VictimStatus.critical);
  });

  test('un second message relayé et plus ancien est ignoré aussi', () {
    gateway
      ..receive(
        victim(
          messageId: 2,
          status: VictimStatus.critical,
          fix: fixAt(36, 4, at: t0),
        ),
        at: now,
      )
      ..receive(
        victim(
          ttl: 5,
          status: VictimStatus.lost,
          fix: fixAt(36, 4, at: t0.subtract(const Duration(minutes: 5))),
        ),
        at: now,
      );
    expect(radar.selected!.packet.status, VictimStatus.critical);
  });

  test('indique si le secouriste se rapproche ou s\'éloigne', () {
    receiveDirect(-95);
    expect(radar.trend, RangeTrend.unknown);
    receiveDirect(-85, count: 8);
    expect(radar.trend, RangeTrend.approaching);
    receiveDirect(-97, count: 10);
    expect(radar.trend, RangeTrend.receding);
  });

  test('la direction suit la boussole et se tait trop près', () {
    // 0,001° de latitude ≈ 111 m : la victime est plein nord.
    gateway
      ..device.value = DeviceStatus(fix: fixAt(36, 4), headingDegrees: 90)
      ..receive(victim(fix: fixAt(36.001, 4)), at: now);
    expect(radar.relativeBearing, closeTo(270, 0.1));
    expect(radar.gpsRangeMeters, closeTo(111, 1));

    gateway.device.value = DeviceStatus(
      fix: fixAt(36.0009, 4),
      headingDegrees: 90,
    );
    expect(radar.relativeBearing, isNull);
  });

  test('sépare les victimes et ignore notre propre SOS', () {
    gateway
      ..receive(victim(userId: 7, ttl: 9), at: now)
      ..receive(victim(), at: now)
      ..receive(victim(userId: 9000), at: now);
    expect(radar.victimCount, 2);
    expect(radar.selected!.label, '#DZ-8492');
    radar.selectNext();
    expect(radar.selected!.label, '#DZ-9000');
    radar.selectNext();
    expect(radar.selected!.label, '#DZ-8492');
  });
}
