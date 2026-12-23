import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../beacon/beacon_controller.dart';

/// Choix du mode : deux zones géantes, utilisables sous stress.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    required this.beacon,
    required this.onOpenBeacon,
    required this.onOpenRadar,
    super.key,
  });

  final BeaconController beacon;
  final VoidCallback onOpenBeacon;
  final VoidCallback onOpenRadar;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.screenPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('DzRescue Mesh', style: AppText.title),
            const SizedBox(height: 16),
            Expanded(
              child: ListenableBuilder(
                listenable: beacon,
                builder: (context, _) => _ModeButton(
                  icon: Icons.sos_rounded,
                  title: "J'ai besoin d'aide",
                  subtitle: beacon.isActive
                      ? 'Balise active : toucher pour la gérer'
                      : 'Émettre un SOS',
                  background: AppColors.danger,
                  foreground: AppColors.textPrimary,
                  onTap: onOpenBeacon,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _ModeButton(
                icon: Icons.radar_rounded,
                title: 'Je cherche quelqu\'un',
                subtitle: 'Ouvrir le radar secouriste',
                background: AppColors.surface,
                foreground: AppColors.radar,
                onTap: onOpenRadar,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: background,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: foreground.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(AppSizes.cardRadius),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                children: [
                  Icon(icon, size: 80, color: foreground),
                  const SizedBox(height: 10),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: foreground,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: AppText.body.copyWith(color: AppColors.textPrimary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
