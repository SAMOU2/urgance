import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/geo/gps_fix.dart';
import '../../core/mesh/mesh_gateway.dart';
import '../../core/protocol/sos_packet.dart';
import '../../core/ranging/rssi_distance_estimator.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/screen_header.dart';
import 'proximity_haptics.dart';
import 'radar_controller.dart';
import 'radar_view.dart';

/// Écran « Radar Secouriste ».
class RadarScreen extends StatefulWidget {
  const RadarScreen({
    required this.gateway,
    required this.ownUserId,
    required this.onOpenMap,
    this.now = DateTime.now,
    super.key,
  });

  final MeshGateway gateway;
  final int ownUserId;

  /// Ouvre la carte topographique sur la dernière position de la victime.
  final ValueChanged<GpsFix> onOpenMap;

  final DateTime Function() now;

  @override
  State<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends State<RadarScreen> {
  late final RadarController _controller = RadarController(
    gateway: widget.gateway,
    ownUserId: widget.ownUserId,
    now: widget.now,
  );
  final _haptics = ProximityHaptics();

  @override
  void initState() {
    super.initState();
    _controller.addListener(
      () => _haptics.update(_controller.radioRange?.zone),
    );
  }

  @override
  void dispose() {
    _haptics.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final signal = _controller.signal;
          return CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSizes.screenPadding,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ScreenHeader(
                            title: 'Radar • ${_signalTitle(signal)}',
                            statusColor: _signalColor(signal),
                          ),
                          _VictimCard(controller: _controller),
                        ],
                      ),
                    ),
                    Expanded(
                      // Le radar rétrécit jusqu'à 200 px avant que l'écran ne
                      // défile : le bouton carte reste visible.
                      child: Stack(
                        children: [
                          const SizedBox(height: 200, width: double.infinity),
                          Positioned.fill(
                            child: _RadarPanel(controller: _controller),
                          ),
                        ],
                      ),
                    ),
                    _DetailsSheet(
                      controller: _controller,
                      onOpenMap: widget.onOpenMap,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  static String _signalTitle(SignalState signal) => switch (signal) {
    SignalState.searching => 'Recherche en cours',
    SignalState.direct => 'Signal détecté',
    SignalState.relayed => 'Signal relayé',
    SignalState.lost => 'Signal perdu',
  };

  static Color _signalColor(SignalState signal) => switch (signal) {
    SignalState.direct => AppColors.radar,
    SignalState.relayed => AppColors.warning,
    SignalState.lost => AppColors.danger,
    SignalState.searching => AppColors.textSecondary,
  };
}

String _formatAge(Duration age) => switch (age) {
  Duration(inSeconds: < 10) => "à l'instant",
  Duration(inMinutes: < 1) => 'il y a ${age.inSeconds} s',
  Duration(inHours: < 1) => 'il y a ${age.inMinutes} min',
  Duration(inDays: < 1) => 'il y a ${age.inHours} h',
  _ => 'il y a ${age.inDays} j',
};

class _VictimCard extends StatelessWidget {
  const _VictimCard({required this.controller});

  final RadarController controller;

  @override
  Widget build(BuildContext context) {
    final track = controller.selected;
    if (track == null) {
      return const SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Aucune victime captée', style: AppText.body),
            SizedBox(height: 6),
            Text(
              'Avancez lentement : un SOS est émis toutes les 10 secondes.',
              style: AppText.caption,
            ),
          ],
        ),
      );
    }
    final packet = track.packet;
    final heard = _formatAge(controller.ageOf(track.lastHeardAt));
    return SurfaceCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Victime : ${track.label}', style: AppText.body),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _Badge(
                      icon: Icons.warning_rounded,
                      label: packet.status.label,
                      color: packet.status == VictimStatus.lost
                          ? AppColors.warning
                          : AppColors.danger,
                    ),
                    _Badge(
                      icon: Icons.battery_std_rounded,
                      label: 'Batterie ~${packet.batteryPercent} %',
                      color: packet.batteryPercent <= 20
                          ? AppColors.warning
                          : AppColors.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('Reçu $heard', style: AppText.caption),
              ],
            ),
          ),
          if (controller.victimCount > 1)
            Semantics(
              button: true,
              label: 'Victime suivante',
              child: InkWell(
                onTap: controller.selectNext,
                borderRadius: BorderRadius.circular(AppSizes.cardRadius),
                child: SizedBox.square(
                  dimension: AppSizes.minTouchTarget + 8,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.skip_next_rounded, size: 30),
                      Text(
                        '${controller.selectedIndex + 1}/'
                        '${controller.victimCount}',
                        style: AppText.body,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label, required this.color});

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _RadarPanel extends StatelessWidget {
  const _RadarPanel({required this.controller});

  final RadarController controller;

  @override
  Widget build(BuildContext context) {
    final radio = controller.radioRange;
    // Hors portée directe, seule la position GPS peut encore guider.
    final gps = controller.signal == SignalState.relayed
        ? controller.gpsRangeMeters
        : null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Center(
            child: RadarView(
              meters: radio?.meters ?? gps,
              relativeBearing: controller.relativeBearing,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _RangeReadout(
              controller: controller,
              radio: radio,
              gpsMeters: gps,
            ),
          ),
        ],
      ),
    );
  }
}

class _RangeReadout extends StatelessWidget {
  const _RangeReadout({
    required this.controller,
    required this.radio,
    required this.gpsMeters,
  });

  final RadarController controller;
  final DistanceEstimate? radio;
  final double? gpsMeters;

  /// Au-delà de 10 m l'erreur dépasse le mètre : on arrondit à 5 m.
  static String _radioText(DistanceEstimate estimate) {
    final meters = estimate.meters;
    return switch (estimate.zone) {
      ProximityZone.near when meters < 1.5 => '~ 1 mètre',
      ProximityZone.near => '~ ${meters.round()} mètres',
      ProximityZone.medium => '~ ${(meters / 5).round() * 5} mètres',
      ProximityZone.far => '> 40 mètres',
    };
  }

  static String _gpsText(double meters) => meters < 1000
      ? '≈ ${math.max(10, (meters / 10).round() * 10)} m (GPS)'
      : '≈ ${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km (GPS)';

  @override
  Widget build(BuildContext context) {
    final radio = this.radio;
    final gps = gpsMeters;
    final (text, pill, color) = switch (controller.signal) {
      SignalState.searching => ('…', 'Recherche du signal', _neutral),
      SignalState.lost => ('Signal perdu', 'Revenez sur vos pas', _danger),
      SignalState.relayed => (
        gps == null ? 'Distance inconnue' : _gpsText(gps),
        'Relais capté, victime hors portée',
        AppColors.warning,
      ),
      SignalState.direct when radio == null => (
        'Mesure en cours…',
        'Restez immobile',
        AppColors.warning,
      ),
      SignalState.direct => (
        _radioText(radio!),
        radio.zone.label,
        switch (radio.zone) {
          ProximityZone.near => AppColors.radar,
          ProximityZone.medium => AppColors.warning,
          ProximityZone.far => _neutral,
        },
      ),
    };
    final trend = switch (controller.trend) {
      RangeTrend.approaching => (
        Icons.trending_up_rounded,
        'Vous vous rapprochez',
        AppColors.radar,
      ),
      RangeTrend.receding => (
        Icons.trending_down_rounded,
        'Vous vous éloignez',
        AppColors.danger,
      ),
      RangeTrend.steady || RangeTrend.unknown => null,
    };
    return Semantics(
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trend case (final icon, final label, final trendColor))
            _Halo(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  children: [
                    Icon(icon, size: 24, color: trendColor),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: AppText.body.copyWith(color: trendColor),
                    ),
                  ],
                ),
              ),
            ),
          _Halo(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 38,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  pill.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.background,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const _neutral = AppColors.textSecondary;
  static const _danger = AppColors.danger;
}

/// Fond sombre qui garde le texte lisible par-dessus les anneaux.
class _Halo extends StatelessWidget {
  const _Halo({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.background.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(AppSizes.cardRadius),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: child,
    ),
  );
}

class _DetailsSheet extends StatelessWidget {
  const _DetailsSheet({required this.controller, required this.onOpenMap});

  final RadarController controller;
  final ValueChanged<GpsFix> onOpenMap;

  Future<void> _copy(BuildContext context, GpsFix fix) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(
      ClipboardData(text: '${fix.latitude}, ${fix.longitude}'),
    );
    messenger.showSnackBar(
      const SnackBar(content: Text('Coordonnées copiées')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final track = controller.selected;
    final fix = track?.packet.fix;
    final (rssi, rssiNote) = switch (controller.signal) {
      SignalState.direct => (track?.directRssi, 'Reçu directement'),
      SignalState.relayed => (track?.relayRssi, 'Mesuré sur un relais'),
      SignalState.lost => (null, 'Aucune trame récente'),
      SignalState.searching => (null, 'En attente'),
    };
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSizes.screenPadding,
          8,
          AppSizes.screenPadding,
          14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DetailRow(
              icon: Icons.location_on_outlined,
              title: fix == null
                  ? 'Dernière position GPS'
                  : 'Dernière position GPS '
                        '(${_formatAge(controller.ageOf(fix.timestamp))})',
              value: fix?.label ?? 'Non transmise',
              trailing: fix == null
                  ? null
                  : IconButton(
                      tooltip: 'Copier les coordonnées',
                      constraints: const BoxConstraints.tightFor(
                        width: AppSizes.minTouchTarget,
                        height: AppSizes.minTouchTarget,
                      ),
                      onPressed: () => _copy(context, fix),
                      icon: const Icon(Icons.copy_rounded),
                    ),
            ),
            const Divider(height: 1, color: AppColors.border),
            _DetailRow(
              icon: Icons.signal_cellular_alt_rounded,
              title: 'Signal RSSI • $rssiNote',
              value: rssi == null ? '—' : '$rssi dBm',
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: AppSizes.minTouchTarget,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.radar,
                  foregroundColor: AppColors.background,
                  disabledBackgroundColor: AppColors.border,
                  disabledForegroundColor: AppColors.textSecondary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSizes.cardRadius),
                  ),
                ),
                onPressed: fix == null ? null : () => onOpenMap(fix),
                icon: const Icon(Icons.map_outlined),
                label: const FittedBox(
                  child: Text(
                    'Ouvrir la carte topographique',
                    style: AppText.body,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.title,
    required this.value,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget + 4),
    child: Row(
      children: [
        Icon(icon, size: 24, color: AppColors.radar),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(title, style: AppText.caption),
              Text(value, style: AppText.body),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}
