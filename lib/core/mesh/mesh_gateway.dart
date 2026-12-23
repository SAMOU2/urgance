import 'package:flutter/foundation.dart';

import '../geo/gps_fix.dart';

/// Trame BLE brute remontée par le scanner natif.
class ScannedFrame {
  const ScannedFrame({
    required this.bytes,
    required this.rssi,
    required this.sourceId,
    required this.receivedAt,
  });

  /// Charge utile des Manufacturer Specific Data, non validée.
  final Uint8List bytes;

  /// Puissance reçue, en dBm.
  final int rssi;

  /// Identifiant radio du téléphone qui a émis cette trame (victime ou relais).
  final String sourceId;

  final DateTime receivedAt;
}

/// État des capteurs du téléphone. Une valeur `null` est encore inconnue.
class DeviceStatus {
  const DeviceStatus({this.batteryPercent, this.fix, this.headingDegrees});

  final int? batteryPercent;
  final GpsFix? fix;

  /// Cap de la boussole, en degrés depuis le nord géographique.
  final double? headingDegrees;
}

/// Émission impossible : Bluetooth coupé, permission refusée, puce incompatible.
class MeshException implements Exception {
  const MeshException(this.message);

  /// Message affichable, qui indique à l'utilisateur quoi faire.
  final String message;

  @override
  String toString() => 'MeshException: $message';
}

/// Frontière entre l'interface Dart et la radio.
///
/// L'implémentation de production s'appuiera sur un MethodChannel (commandes)
/// et un EventChannel (trames) vers Kotlin et Swift.
abstract interface class MeshGateway {
  /// Vrai si aucune onde radio n'est réellement émise.
  bool get isSimulated;

  ValueListenable<DeviceStatus> get device;

  /// Flux broadcast de toutes les trames captées, relayées ou directes.
  Stream<ScannedFrame> get frames;

  /// Diffuse [payload] en boucle, en remplaçant la trame précédente.
  ///
  /// Lève une [MeshException] si plus rien n'est émis.
  Future<void> startAdvertising(Uint8List payload);

  Future<void> stopAdvertising();
}
