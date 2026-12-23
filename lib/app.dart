import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/geo/gps_fix.dart';
import 'core/mesh/mesh_gateway.dart';
import 'core/theme/app_theme.dart';
import 'features/beacon/beacon_controller.dart';
import 'features/beacon/beacon_screen.dart';
import 'features/home/home_screen.dart';
import 'features/radar/radar_screen.dart';

class DzRescueApp extends StatefulWidget {
  const DzRescueApp({required this.gateway, required this.userId, super.key});

  final MeshGateway gateway;
  final int userId;

  @override
  State<DzRescueApp> createState() => _DzRescueAppState();
}

class _DzRescueAppState extends State<DzRescueApp> {
  // Au niveau de l'application : le SOS survit aux changements d'écran.
  late final _beacon = BeaconController(
    gateway: widget.gateway,
    userId: widget.userId,
  );

  @override
  void dispose() {
    _beacon.dispose();
    super.dispose();
  }

  void _push(BuildContext context, Widget screen) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

  void _openMap(BuildContext context, GpsFix fix) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Carte hors-ligne pas encore intégrée. Position : ${fix.label}',
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'DzRescue Mesh',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: widget.gateway.isSimulated
          ? _SimulationBanner(child: child!)
          : child!,
    ),
    home: Builder(
      builder: (context) => HomeScreen(
        beacon: _beacon,
        onOpenBeacon: () => _push(context, BeaconScreen(controller: _beacon)),
        onOpenRadar: () => _push(
          context,
          Builder(
            builder: (context) => RadarScreen(
              gateway: widget.gateway,
              ownUserId: widget.userId,
              onOpenMap: (fix) => _openMap(context, fix),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Bandeau permanent : personne ne doit croire qu'un SOS simulé est parti.
class _SimulationBanner extends StatelessWidget {
  const _SimulationBanner({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.background,
    child: Column(
      children: [
        Material(
          color: AppColors.warning,
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'DÉMO — AUCUN SIGNAL RÉEL ÉMIS',
                  textAlign: TextAlign.center,
                  style: AppText.body.copyWith(color: AppColors.background),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: child,
          ),
        ),
      ],
    ),
  );
}
