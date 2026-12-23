import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/mesh/mesh_gateway.dart';
import '../../core/protocol/sos_packet.dart';

enum BeaconPhase { idle, starting, active }

/// Pilote la balise SOS de la victime.
class BeaconController extends ChangeNotifier {
  BeaconController({
    required MeshGateway gateway,
    required this.userId,
    math.Random? random,
    DateTime Function() now = DateTime.now,
  }) : _gateway = gateway,
       _random = random ?? math.Random.secure(),
       _now = now {
    _framesSubscription = gateway.frames.listen(_onFrame);
    gateway.device.addListener(_onDeviceChanged);
  }

  /// Un relais qui n'a plus répété notre SOS depuis ce délai est hors de portée.
  static const relayTimeout = Duration(seconds: 60);

  final int userId;
  final MeshGateway _gateway;
  final math.Random _random;
  final DateTime Function() _now;
  final Map<String, DateTime> _relays = {};

  late final StreamSubscription<ScannedFrame> _framesSubscription;
  Timer? _pruneTimer;
  BeaconPhase _phase = BeaconPhase.idle;
  VictimStatus _status = VictimStatus.lost;
  String? _error;
  DateTime? _sentFixTime;
  int? _sentBatteryLevel;

  BeaconPhase get phase => _phase;
  bool get isActive => _phase == BeaconPhase.active;
  VictimStatus get status => _status;
  DeviceStatus get device => _gateway.device.value;

  /// Raison du dernier échec d'émission, ou `null`.
  String? get error => _error;

  /// Téléphones proches qui répètent actuellement notre SOS.
  int get relayCount => _relays.length;

  Future<void> start() async {
    if (_phase != BeaconPhase.idle) return;
    _phase = BeaconPhase.starting;
    _error = null;
    notifyListeners();
    // L'interface n'annonce « active » qu'une fois l'émission confirmée.
    if (await _broadcast() && _phase == BeaconPhase.starting) {
      _phase = BeaconPhase.active;
      _pruneTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _pruneRelays(),
      );
      notifyListeners();
    }
  }

  Future<void> stop() async {
    _toIdle();
    notifyListeners();
    await _gateway.stopAdvertising();
  }

  Future<void> setStatus(VictimStatus status) async {
    if (status == _status) return;
    _status = status;
    notifyListeners();
    if (isActive) await _broadcast();
  }

  /// Émet l'état courant sous un nouveau Message ID : avec l'ancien, le cache
  /// de déduplication des relais écarterait la mise à jour.
  Future<bool> _broadcast() async {
    final device = this.device;
    // Batterie inconnue : on annonce 0 plutôt qu'une autonomie rassurante.
    final battery = SosPacket.batteryLevelFromPercent(
      device.batteryPercent ?? 0,
    );
    _sentFixTime = device.fix?.timestamp;
    _sentBatteryLevel = battery;
    final packet = SosPacket(
      messageId: SosPacket.newMessageId(_random),
      userId: userId,
      status: _status,
      batteryLevel: battery,
      fix: device.fix,
    );
    try {
      await _gateway.startAdvertising(packet.encode());
      return true;
    } on MeshException catch (e) {
      _toIdle();
      _error = e.message;
      notifyListeners();
      return false;
    }
  }

  void _toIdle() {
    _phase = BeaconPhase.idle;
    _pruneTimer?.cancel();
    _relays.clear();
  }

  void _onDeviceChanged() {
    notifyListeners();
    if (!isActive) return;
    final battery = device.batteryPercent;
    final batteryChanged =
        battery != null &&
        SosPacket.batteryLevelFromPercent(battery) != _sentBatteryLevel;
    if (batteryChanged || device.fix?.timestamp != _sentFixTime) {
      unawaited(_broadcast());
    }
  }

  void _onFrame(ScannedFrame frame) {
    if (!isActive) return;
    final packet = SosPacket.tryDecode(frame.bytes);
    if (packet == null || packet.userId != userId || packet.isDirect) return;
    final isNew = !_relays.containsKey(frame.sourceId);
    _relays[frame.sourceId] = frame.receivedAt;
    if (isNew) notifyListeners();
  }

  void _pruneRelays() {
    final before = _relays.length;
    final now = _now();
    _relays.removeWhere((_, seen) => now.difference(seen) > relayTimeout);
    if (_relays.length != before) notifyListeners();
  }

  @override
  void dispose() {
    _pruneTimer?.cancel();
    _framesSubscription.cancel();
    _gateway.device.removeListener(_onDeviceChanged);
    super.dispose();
  }
}
