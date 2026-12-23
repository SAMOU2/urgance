import 'dart:math' as math;
import 'dart:typed_data';

import '../geo/gps_fix.dart';

/// État physique déclaré par la victime (4 bits de poids fort de l'octet 7).
enum VictimStatus {
  lost(1, 'Perdu'),
  injured(2, 'Blessé'),
  critical(3, 'Critique');

  const VictimStatus(this.code, this.label);

  final int code;
  final String label;

  static VictimStatus? fromCode(int code) => switch (code) {
    1 => lost,
    2 => injured,
    3 => critical,
    _ => null,
  };
}

/// Paquet SOS de 24 octets, transporté dans les Manufacturer Specific Data.
///
/// Tous les entiers sont en big-endian (ordre réseau) :
///
/// | Offset | Taille | Type   | Champ                                      |
/// |-------:|-------:|--------|--------------------------------------------|
/// |      0 |      2 | uint16 | Magic ID (0xD201)                          |
/// |      2 |      4 | uint32 | Message ID (déduplication)                 |
/// |      6 |      1 | uint8  | TTL                                        |
/// |      7 |      1 | uint8  | État (bits 7–4) + batterie (bits 3–0)      |
/// |      8 |      4 | int32  | Latitude × 10⁷                             |
/// |     12 |      4 | int32  | Longitude × 10⁷                            |
/// |     16 |      4 | uint32 | Horodatage Unix (s) du relevé GPS          |
/// |     20 |      4 | uint32 | User ID                                    |
///
/// Le SOS doit partir même sans relevé GPS : dans ce cas latitude et longitude
/// valent [_noFix] (hors du domaine valide) et l'horodatage vaut 0.
class SosPacket {
  const SosPacket({
    required this.messageId,
    required this.userId,
    required this.status,
    required this.batteryLevel,
    this.fix,
    this.ttl = initialTtl,
  }) : assert(messageId >= 0 && messageId <= _maxUint32),
       assert(userId >= 0 && userId <= _maxUint32),
       assert(batteryLevel >= 0 && batteryLevel <= 15),
       assert(ttl >= 0 && ttl <= initialTtl);

  static const int size = 24;
  static const int magic = 0xD201;
  static const int initialTtl = 10;

  static const int _maxUint32 = 0xFFFFFFFF;
  static const int _noFix = -0x80000000;
  static const double _scale = 1e7;

  final int messageId;
  final int userId;
  final VictimStatus status;

  /// Niveau de batterie quantifié, 0 (vide) à 15 (plein).
  final int batteryLevel;

  /// Dernière position connue, ou `null` si aucun relevé n'est disponible.
  final GpsFix? fix;

  /// Nombre de sauts restants.
  final int ttl;

  int get batteryPercent => (batteryLevel * 100 / 15).round();

  /// Vrai si la trame vient de l'émetteur d'origine, pas d'un relais.
  ///
  /// Le RSSI d'une trame relayée mesure la distance au *relais* : seules les
  /// trames directes peuvent servir à estimer la distance à la victime.
  bool get isDirect => ttl == initialTtl;

  static int batteryLevelFromPercent(int percent) =>
      (percent.clamp(0, 100) * 15 / 100).round();

  static int newMessageId(math.Random random) => random.nextInt(1 << 32);

  /// Copie à rediffuser, ou `null` si le paquet a épuisé ses sauts.
  SosPacket? relayed() => ttl == 0
      ? null
      : SosPacket(
          messageId: messageId,
          userId: userId,
          status: status,
          batteryLevel: batteryLevel,
          fix: fix,
          ttl: ttl - 1,
        );

  Uint8List encode() {
    final fix = this.fix;
    final data = ByteData(size)
      ..setUint16(0, magic)
      ..setUint32(2, messageId)
      ..setUint8(6, ttl)
      ..setUint8(7, status.code << 4 | batteryLevel)
      ..setInt32(8, fix == null ? _noFix : (fix.latitude * _scale).round())
      ..setInt32(12, fix == null ? _noFix : (fix.longitude * _scale).round())
      ..setUint32(
        16,
        fix == null ? 0 : fix.timestamp.millisecondsSinceEpoch ~/ 1000,
      )
      ..setUint32(20, userId);
    return data.buffer.asUint8List();
  }

  /// Décode [bytes], ou renvoie `null` si ce n'est pas un paquet SOS valide.
  ///
  /// L'entrée vient de la radio : elle n'est jamais fiable. Un TTL supérieur à
  /// [initialTtl] est rejeté, sinon un émetteur hostile pourrait faire circuler
  /// un paquet bien au-delà des sauts prévus.
  static SosPacket? tryDecode(Uint8List bytes) {
    if (bytes.length != size) return null;
    final data = ByteData.sublistView(bytes);
    if (data.getUint16(0) != magic) return null;

    final ttl = data.getUint8(6);
    final statusAndBattery = data.getUint8(7);
    final status = VictimStatus.fromCode(statusAndBattery >> 4);
    if (ttl > initialTtl || status == null) return null;

    final latE7 = data.getInt32(8);
    final lonE7 = data.getInt32(12);
    GpsFix? fix;
    if (latE7 != _noFix || lonE7 != _noFix) {
      if (latE7.abs() > 90 * _scale || lonE7.abs() > 180 * _scale) return null;
      fix = GpsFix(
        latitude: latE7 / _scale,
        longitude: lonE7 / _scale,
        timestamp: DateTime.fromMillisecondsSinceEpoch(
          data.getUint32(16) * 1000,
          isUtc: true,
        ),
      );
    }

    return SosPacket(
      messageId: data.getUint32(2),
      userId: data.getUint32(20),
      status: status,
      batteryLevel: statusAndBattery & 0x0F,
      fix: fix,
      ttl: ttl,
    );
  }
}
