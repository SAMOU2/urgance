import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../geo/gps_fix.dart';
import '../protocol/sos_packet.dart';
import 'mesh_gateway.dart';

/// Radio simulée, pour essayer les écrans sans matériel. N'ÉMET AUCUN SIGNAL.
///
/// Un secouriste marche vers une victime puis s'en éloigne. Les trames sont de
/// vrais paquets de 24 octets avec un RSSI bruité : elles traversent le même
/// décodage et le même filtrage que des trames radio.
class DemoMeshGateway implements MeshGateway {
  DemoMeshGateway({math.Random? random}) : _random = random ?? math.Random() {
    _frames = StreamController<ScannedFrame>.broadcast(
      onListen: () => _timer = Timer.periodic(_tickInterval, (_) => _tick()),
      onCancel: () => _timer?.cancel(),
    );
    _updateDevice();
  }

  static const _tickInterval = Duration(seconds: 1);
  static const _victimLatitude = 36.4581;
  static const _victimLongitude = 4.1294;
  static const _metersPerDegree = 111195.0;
  static const _farthest = 52.0;
  static const _nearest = 3.0;

  final math.Random _random;
  late final StreamController<ScannedFrame> _frames;
  final _device = ValueNotifier(const DeviceStatus());
  final _startedAt = DateTime.now();
  late final int _victimMessageId = SosPacket.newMessageId(_random);

  Timer? _timer;
  int _ticks = 0;
  double _distance = _farthest;
  double _step = -1;
  SosPacket? _ownPacket;
  int _ownPacketTicks = 0;

  @override
  bool get isSimulated => true;

  @override
  ValueListenable<DeviceStatus> get device => _device;

  @override
  Stream<ScannedFrame> get frames => _frames.stream;

  @override
  Future<void> startAdvertising(Uint8List payload) async {
    if (_ownPacket == null) _ownPacketTicks = 0;
    _ownPacket = SosPacket.tryDecode(payload);
  }

  @override
  Future<void> stopAdvertising() async => _ownPacket = null;

  void dispose() {
    _timer?.cancel();
    _frames.close();
    _device.dispose();
  }

  void _tick() {
    _ticks++;
    _distance += _step;
    if (_distance <= _nearest || _distance >= _farthest) _step = -_step;
    if (_ticks % 5 == 0) _updateDevice();

    final victim = SosPacket(
      messageId: _victimMessageId,
      userId: 8492,
      status: VictimStatus.injured,
      batteryLevel: SosPacket.batteryLevelFromPercent(18),
      fix: GpsFix(
        latitude: _victimLatitude,
        longitude: _victimLongitude,
        timestamp: _startedAt.subtract(const Duration(minutes: 2)),
      ),
    );
    final noise = (_random.nextDouble() - 0.5) * 6;
    final rssi = -59 - 30 * math.log(_distance) / math.ln10 + noise;
    _emit(victim, rssi.round(), 'victime');
    // Copie relayée au signal fort : ne doit pas fausser la distance.
    _emit(victim.relayed()!, -62, 'relais-0');

    final own = _ownPacket;
    if (own != null) {
      _ownPacketTicks++;
      final relays = math.min(_ownPacketTicks ~/ 2, 4);
      for (var i = 0; i < relays; i++) {
        _emit(own.relayed()!, -75, 'relais-$i');
      }
    }
  }

  void _emit(SosPacket packet, int rssi, String sourceId) {
    _frames.add(
      ScannedFrame(
        bytes: packet.encode(),
        rssi: rssi,
        sourceId: sourceId,
        receivedAt: DateTime.now(),
      ),
    );
  }

  /// Place le secouriste au sud de la victime, à la distance simulée.
  void _updateDevice() {
    _device.value = DeviceStatus(
      batteryPercent: 78,
      fix: GpsFix(
        latitude: _victimLatitude - _distance / _metersPerDegree,
        longitude: _victimLongitude,
        timestamp: DateTime.now(),
      ),
      headingDegrees: (330 + 20 * math.sin(_ticks / 10)) % 360,
    );
  }
}
