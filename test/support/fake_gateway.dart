import 'dart:async';

import 'package:dzrescue_mesh/core/geo/gps_fix.dart';
import 'package:dzrescue_mesh/core/mesh/mesh_gateway.dart';
import 'package:dzrescue_mesh/core/protocol/sos_packet.dart';
import 'package:flutter/foundation.dart';

/// Instant de référence des tests.
final t0 = DateTime.utc(2026, 1, 15, 14, 32);

GpsFix fixAt(double latitude, double longitude, {DateTime? at}) =>
    GpsFix(latitude: latitude, longitude: longitude, timestamp: at ?? t0);

class FakeGateway implements MeshGateway {
  FakeGateway({DeviceStatus device = const DeviceStatus()})
    : device = ValueNotifier(device);

  @override
  final ValueNotifier<DeviceStatus> device;

  final _frames = StreamController<ScannedFrame>.broadcast(sync: true);
  final List<SosPacket> sent = [];
  int stopCount = 0;
  MeshException? failure;

  @override
  bool get isSimulated => false;

  @override
  Stream<ScannedFrame> get frames => _frames.stream;

  @override
  Future<void> startAdvertising(Uint8List payload) async {
    if (failure case final failure?) throw failure;
    sent.add(SosPacket.tryDecode(payload)!);
  }

  @override
  Future<void> stopAdvertising() async => stopCount++;

  void receive(
    SosPacket packet, {
    required DateTime at,
    int rssi = -70,
    String from = 'a',
  }) => _frames.add(
    ScannedFrame(
      bytes: packet.encode(),
      rssi: rssi,
      sourceId: from,
      receivedAt: at,
    ),
  );
}

SosPacket victim({
  int messageId = 1,
  int userId = 8492,
  VictimStatus status = VictimStatus.injured,
  int ttl = SosPacket.initialTtl,
  GpsFix? fix,
}) => SosPacket(
  messageId: messageId,
  userId: userId,
  status: status,
  batteryLevel: SosPacket.batteryLevelFromPercent(18),
  fix: fix,
  ttl: ttl,
);
