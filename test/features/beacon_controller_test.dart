import 'package:dzrescue_mesh/core/mesh/mesh_gateway.dart';
import 'package:dzrescue_mesh/core/protocol/sos_packet.dart';
import 'package:dzrescue_mesh/features/beacon/beacon_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_gateway.dart';

void main() {
  late FakeGateway gateway;
  late BeaconController beacon;

  setUp(() {
    gateway = FakeGateway(device: const DeviceStatus(batteryPercent: 18));
    beacon = BeaconController(gateway: gateway, userId: 7, now: () => t0);
  });
  tearDown(() => beacon.dispose());

  test('émet immédiatement, même sans position GPS', () async {
    await beacon.start();
    expect(beacon.isActive, isTrue);
    expect(gateway.sent.single.fix, isNull);
    expect(gateway.sent.single.ttl, SosPacket.initialTtl);
    expect(gateway.sent.single.batteryLevel, 3);
  });

  test("n'annonce jamais une balise active si l'émission échoue", () async {
    gateway.failure = const MeshException('Activez le Bluetooth.');
    await beacon.start();
    expect(beacon.phase, BeaconPhase.idle);
    expect(beacon.error, 'Activez le Bluetooth.');

    gateway.failure = null;
    await beacon.start();
    expect(beacon.isActive, isTrue);
    expect(beacon.error, isNull);
  });

  test('un échec en cours de route fait retomber la balise', () async {
    await beacon.start();
    gateway.failure = const MeshException('Bluetooth coupé.');
    await beacon.setStatus(VictimStatus.critical);
    expect(beacon.isActive, isFalse);
    expect(beacon.error, 'Bluetooth coupé.');
  });

  test('chaque mise à jour part sous un nouveau Message ID', () async {
    await beacon.start();
    await beacon.setStatus(VictimStatus.critical);
    gateway.device.value = DeviceStatus(
      batteryPercent: 18,
      fix: fixAt(36.4581, 4.1294),
    );
    await pumpEventQueue();

    expect(gateway.sent, hasLength(3));
    expect(gateway.sent.map((p) => p.messageId).toSet(), hasLength(3));
    expect(gateway.sent[1].status, VictimStatus.critical);
    expect(gateway.sent[2].fix, isNotNull);
  });

  test('ne réémet pas quand rien de transmissible ne change', () async {
    await beacon.start();
    gateway.device.value = const DeviceStatus(
      batteryPercent: 19,
      headingDegrees: 90,
    );
    await pumpEventQueue();
    expect(gateway.sent, hasLength(1));
  });

  test('compte les téléphones distincts qui répètent notre SOS', () async {
    await beacon.start();
    final echo = gateway.sent.single.relayed()!;
    gateway
      ..receive(echo, at: t0, from: 'a')
      ..receive(echo, at: t0, from: 'a')
      ..receive(echo, at: t0, from: 'b')
      ..receive(victim(ttl: 9), at: t0, from: 'c');
    expect(beacon.relayCount, 2);
  });

  test("l'arrêt coupe l'émission", () async {
    await beacon.start();
    await beacon.stop();
    expect(beacon.phase, BeaconPhase.idle);
    expect(gateway.stopCount, 1);
  });
}
