import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/mesh/mesh_gateway.dart';
import '../../core/protocol/sos_packet.dart';
import '../../core/ranging/rssi_distance_estimator.dart';

enum SignalState {
  /// Aucune victime captée depuis l'ouverture du radar.
  searching,

  /// La victime est captée directement : la distance RSSI est valable.
  direct,

  /// Seuls des relais sont captés : le RSSI ne dit rien de la victime.
  relayed,

  /// Plus aucune trame récente.
  lost,
}

enum RangeTrend { unknown, approaching, steady, receding }

/// Historique radio d'une victime.
class VictimTrack {
  VictimTrack._(this.packet, this.lastHeardAt);

  /// Dernières informations connues.
  SosPacket packet;
  DateTime lastHeardAt;
  DateTime? lastDirectAt;
  int? directRssi;
  int? relayRssi;

  final Set<int> _seenMessageIds = {};
  final RssiDistanceEstimator _estimator = RssiDistanceEstimator();
  final List<(DateTime, double)> _history = [];

  String get label => '#DZ-${packet.userId.toString().padLeft(4, '0')}';

  void _onFrame(SosPacket packet, int rssi, DateTime at) {
    final isUnseen = _seenMessageIds.add(packet.messageId);
    // Une copie relayée peut arriver longtemps après l'original : elle ne doit
    // pas écraser un état plus récent.
    if (packet.isDirect ||
        (isUnseen && !_fixTime(packet).isBefore(_fixTime(this.packet)))) {
      this.packet = packet;
    }
    lastHeardAt = at;

    if (!packet.isDirect) {
      relayRssi = rssi;
      return;
    }
    final previous = lastDirectAt;
    if (previous == null ||
        at.difference(previous) > RadarController.directTimeout) {
      _estimator.reset();
      _history.clear();
    }
    lastDirectAt = at;
    directRssi = rssi;
    _estimator.add(rssi);
    final estimate = _estimator.estimate;
    if (estimate != null && estimate.isStable) {
      _history
        ..removeWhere((entry) => at.difference(entry.$1) > _trendWindow)
        ..add((at, estimate.filteredRssi));
    }
  }

  RangeTrend get _trend {
    if (_history.length < 2) return RangeTrend.unknown;
    final (latestAt, latest) = _history.last;
    final (firstAt, first) = _history.first;
    if (latestAt.difference(firstAt) < _trendMinSpan) return RangeTrend.unknown;
    return switch (latest - first) {
      >= _trendThresholdDb => RangeTrend.approaching,
      <= -_trendThresholdDb => RangeTrend.receding,
      _ => RangeTrend.steady,
    };
  }

  static const _trendWindow = Duration(seconds: 12);
  static const _trendMinSpan = Duration(seconds: 5);
  static const _trendThresholdDb = 3.0;

  static DateTime _fixTime(SosPacket packet) =>
      packet.fix?.timestamp ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

/// Suit les victimes captées et en dérive distance, tendance et direction.
class RadarController extends ChangeNotifier {
  RadarController({
    required MeshGateway gateway,
    required this.ownUserId,
    DateTime Function() now = DateTime.now,
  }) : _gateway = gateway,
       _now = now {
    _framesSubscription = gateway.frames.listen(_onFrame);
    gateway.device.addListener(notifyListeners);
    // Fait avancer les âges affichés et détecte la perte de signal.
    _clock = Timer.periodic(
      const Duration(seconds: 1),
      (_) => notifyListeners(),
    );
  }

  /// Un cycle d'émission en mode survie (2 s + 8 s), plus une marge.
  static const directTimeout = Duration(seconds: 15);
  static const heardTimeout = Duration(seconds: 60);

  /// Sous cette distance l'erreur GPS dépasse l'écart entre les deux positions :
  /// toute direction affichée serait inventée.
  static const minBearingDistance = 15.0;

  /// Notre propre SOS, répété par les relais, ne doit pas s'afficher ici.
  final int ownUserId;

  final MeshGateway _gateway;
  final DateTime Function() _now;
  final Map<int, VictimTrack> _tracks = {};

  late final StreamSubscription<ScannedFrame> _framesSubscription;
  late final Timer _clock;
  int? _selectedUserId;

  int get victimCount => _tracks.length;

  int get selectedIndex => _tracks.keys.toList().indexOf(_selectedUserId ?? -1);

  VictimTrack? get selected => _tracks[_selectedUserId];

  SignalState get signal {
    final track = selected;
    if (track == null) return SignalState.searching;
    final now = _now();
    final direct = track.lastDirectAt;
    if (direct != null && now.difference(direct) <= directTimeout) {
      return SignalState.direct;
    }
    return now.difference(track.lastHeardAt) <= heardTimeout
        ? SignalState.relayed
        : SignalState.lost;
  }

  /// Distance RSSI filtrée, uniquement sur signal direct et fenêtre remplie.
  DistanceEstimate? get radioRange {
    if (signal != SignalState.direct) return null;
    final estimate = selected!._estimator.estimate;
    return estimate != null && estimate.isStable ? estimate : null;
  }

  /// Distance entre les deux positions GPS, si elles sont connues.
  double? get gpsRangeMeters {
    final own = _gateway.device.value.fix;
    final victim = selected?.packet.fix;
    return own == null || victim == null ? null : own.distanceTo(victim);
  }

  RangeTrend get trend =>
      signal == SignalState.direct ? selected!._trend : RangeTrend.unknown;

  /// Direction de la victime par rapport à l'avant du téléphone (0–360°).
  ///
  /// Le RSSI ne donne aucune direction : elle vient des positions GPS et de la
  /// boussole. `null` si elle ne serait pas fiable.
  double? get relativeBearing {
    final device = _gateway.device.value;
    final own = device.fix;
    final victim = selected?.packet.fix;
    final heading = device.headingDegrees;
    if (own == null || victim == null || heading == null) return null;
    if (own.distanceTo(victim) < minBearingDistance) return null;
    return (own.bearingTo(victim) - heading) % 360;
  }

  /// Temps écoulé depuis [instant], jamais négatif (horloges désynchronisées).
  Duration ageOf(DateTime instant) {
    final age = _now().difference(instant);
    return age.isNegative ? Duration.zero : age;
  }

  void selectNext() {
    if (_tracks.isEmpty) return;
    final ids = _tracks.keys.toList();
    _selectedUserId = ids[(selectedIndex + 1) % ids.length];
    notifyListeners();
  }

  void _onFrame(ScannedFrame frame) {
    final packet = SosPacket.tryDecode(frame.bytes);
    if (packet == null || packet.userId == ownUserId) return;
    _tracks
        .putIfAbsent(
          packet.userId,
          () => VictimTrack._(packet, frame.receivedAt),
        )
        ._onFrame(packet, frame.rssi, frame.receivedAt);
    _selectedUserId ??= packet.userId;
    notifyListeners();
  }

  @override
  void dispose() {
    _clock.cancel();
    _framesSubscription.cancel();
    _gateway.device.removeListener(notifyListeners);
    super.dispose();
  }
}
