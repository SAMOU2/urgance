import 'dart:typed_data';

import 'package:dzrescue_mesh/core/geo/gps_fix.dart';
import 'package:dzrescue_mesh/core/protocol/sos_packet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final packet = SosPacket(
    messageId: 0xDEADBEEF,
    userId: 8492,
    status: VictimStatus.injured,
    batteryLevel: 3,
    fix: GpsFix(
      latitude: 36.4581,
      longitude: -4.1294,
      timestamp: DateTime.utc(2026, 1, 15, 14, 32),
    ),
  );

  /// Copie des octets de [packet] avec quelques valeurs modifiées.
  Uint8List corrupted(Map<int, int> changes) {
    final bytes = packet.encode();
    changes.forEach((offset, value) => bytes[offset] = value);
    return bytes;
  }

  test('respecte la disposition binaire octet par octet', () {
    expect(packet.encode(), [
      0xD2, 0x01, // magic
      0xDE, 0xAD, 0xBE, 0xEF, // message ID
      0x0A, // TTL
      0x23, // blessé (2) + batterie 3/15
      0x15, 0xBB, 0x10, 0x88, // 364581000
      0xFD, 0x89, 0xE7, 0x50, // -41294000
      0x69, 0x68, 0xFA, 0x60, // 1768487520
      0x00, 0x00, 0x21, 0x2C, // user ID
    ]);
  });

  test('restitue tous les champs après un aller-retour', () {
    final decoded = SosPacket.tryDecode(packet.encode())!;
    expect(decoded.messageId, packet.messageId);
    expect(decoded.userId, packet.userId);
    expect(decoded.status, packet.status);
    expect(decoded.batteryLevel, packet.batteryLevel);
    expect(decoded.ttl, SosPacket.initialTtl);
    expect(decoded.fix!.latitude, closeTo(36.4581, 1e-7));
    expect(decoded.fix!.longitude, closeTo(-4.1294, 1e-7));
    expect(decoded.fix!.timestamp, packet.fix!.timestamp);
  });

  test('accepte les valeurs extrêmes', () {
    final extreme = SosPacket(
      messageId: 0xFFFFFFFF,
      userId: 0xFFFFFFFF,
      status: VictimStatus.critical,
      batteryLevel: 15,
      fix: GpsFix(latitude: -90, longitude: 180, timestamp: DateTime.utc(2106)),
    );
    final decoded = SosPacket.tryDecode(extreme.encode())!;
    expect(decoded.messageId, 0xFFFFFFFF);
    expect(decoded.batteryPercent, 100);
    expect(decoded.fix!.latitude, -90);
    expect(decoded.fix!.longitude, 180);
    expect(decoded.fix!.timestamp, DateTime.utc(2106));
  });

  test('un SOS sans GPS reste transmissible et distinct de 0°, 0°', () {
    const noFix = SosPacket(
      messageId: 1,
      userId: 2,
      status: VictimStatus.lost,
      batteryLevel: 8,
    );
    expect(SosPacket.tryDecode(noFix.encode())!.fix, isNull);

    final nullIsland = SosPacket(
      messageId: 1,
      userId: 2,
      status: VictimStatus.lost,
      batteryLevel: 8,
      fix: GpsFix(latitude: 0, longitude: 0, timestamp: DateTime.utc(2026)),
    );
    expect(SosPacket.tryDecode(nullIsland.encode())!.fix!.latitude, 0);
  });

  test('décode une vue décalée dans un tampon plus grand', () {
    final buffer = Uint8List(40)..setAll(7, packet.encode());
    final view = Uint8List.sublistView(buffer, 7, 7 + SosPacket.size);
    expect(SosPacket.tryDecode(view)!.userId, 8492);
  });

  test('rejette les trames étrangères, tronquées ou hostiles', () {
    expect(SosPacket.tryDecode(Uint8List(0)), isNull);
    expect(SosPacket.tryDecode(Uint8List(23)), isNull);
    expect(SosPacket.tryDecode(Uint8List(25)), isNull);
    expect(SosPacket.tryDecode(corrupted({0: 0x4C})), isNull, reason: 'magic');
    expect(SosPacket.tryDecode(corrupted({6: 11})), isNull, reason: 'TTL');
    expect(SosPacket.tryDecode(corrupted({7: 0x03})), isNull, reason: 'état');
    expect(SosPacket.tryDecode(corrupted({8: 0x7F})), isNull, reason: 'lat');
  });

  test('le TTL borne la propagation à dix sauts', () {
    var hops = 0;
    SosPacket? current = packet;
    while ((current = current!.relayed()) != null) {
      hops++;
      expect(current!.isDirect, isFalse);
      expect(current.messageId, packet.messageId);
    }
    expect(hops, 10);
  });
}
