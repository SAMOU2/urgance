import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/protocol/sos_packet.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/screen_header.dart';
import 'beacon_controller.dart';
import 'slide_to_cancel.dart';
import 'sos_button.dart';

/// Écran « Balise SOS » : mode victime.
///
/// Quitter l'écran n'arrête pas la balise : seul le curseur le fait.
class BeaconScreen extends StatelessWidget {
  const BeaconScreen({required this.controller, super.key});

  final BeaconController controller;

  void _activate() {
    HapticFeedback.heavyImpact();
    controller.start();
  }

  void _select(VictimStatus status) {
    HapticFeedback.selectionClick();
    controller.setStatus(status);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSizes.screenPadding,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const ScreenHeader(title: 'Balise SOS'),
                    _DeviceStatusCard(controller: controller),
                    Expanded(
                      child: Padding(
                        // Laisse la place au halo dessiné autour du bouton.
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: SosButton(
                            phase: controller.phase,
                            relayCount: controller.relayCount,
                            onActivate: _activate,
                          ),
                        ),
                      ),
                    ),
                    const Text('Votre état actuel :', style: AppText.body),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (final status in VictimStatus.values) ...[
                          if (status != VictimStatus.values.first)
                            const SizedBox(width: 10),
                          Expanded(
                            child: _StatusTile(
                              status: status,
                              isSelected: status == controller.status,
                              onTap: () => _select(status),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: SlideToCancel.height,
                      child: controller.isActive
                          ? SlideToCancel(
                              label: 'Glisser pour arrêter le SOS',
                              onConfirmed: controller.stop,
                            )
                          : _IdleMessage(error: controller.error),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Votre signal est relayé de proche en proche par '
                      'Bluetooth Low Energy (BLE)',
                      textAlign: TextAlign.center,
                      style: AppText.caption,
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DeviceStatusCard extends StatelessWidget {
  const _DeviceStatusCard({required this.controller});

  static const _lowBatteryPercent = 20;

  final BeaconController controller;

  @override
  Widget build(BuildContext context) {
    final fix = controller.device.fix;
    final battery = controller.device.batteryPercent;
    final isLow = battery != null && battery <= _lowBatteryPercent;
    final batteryText = battery == null ? 'inconnue' : '$battery %';
    return SurfaceCard(
      child: Column(
        children: [
          _StatusLine(
            icon: Icons.satellite_alt_rounded,
            text: fix == null
                ? 'Recherche GPS… le SOS peut partir'
                : 'GPS fixé • ${fix.label}',
            color: fix == null ? AppColors.warning : AppColors.textPrimary,
          ),
          const SizedBox(height: 8),
          _StatusLine(
            icon: isLow
                ? Icons.battery_alert_rounded
                : Icons.battery_std_rounded,
            text: controller.isActive
                ? 'Batterie $batteryText • Mode éco actif'
                : 'Batterie $batteryText',
            color: isLow ? AppColors.warning : AppColors.textPrimary,
          ),
        ],
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 20, color: color),
      const SizedBox(width: 10),
      Expanded(
        child: Text(text, style: AppText.body.copyWith(color: color)),
      ),
    ],
  );
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({
    required this.status,
    required this.isSelected,
    required this.onTap,
  });

  final VictimStatus status;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = switch (status) {
      VictimStatus.lost => Icons.explore_off_rounded,
      VictimStatus.injured => Icons.medical_services_outlined,
      VictimStatus.critical => Icons.warning_amber_rounded,
    };
    final foreground = isSelected ? AppColors.textPrimary : AppColors.danger;
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: isSelected ? AppColors.danger : AppColors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: isSelected || status == VictimStatus.critical
                ? AppColors.danger
                : AppColors.border,
          ),
          borderRadius: BorderRadius.circular(AppSizes.cardRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 84,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    isSelected ? Icons.check_circle_rounded : icon,
                    size: 28,
                    color: foreground,
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      status.label,
                      style: AppText.body.copyWith(color: foreground),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Occupe la place du curseur tant que la balise est inactive, pour que rien ne
/// bouge à l'activation.
class _IdleMessage extends StatelessWidget {
  const _IdleMessage({required this.error});

  final String? error;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    return Center(
      child: Text(
        error ?? 'Balise inactive : aucun signal émis.',
        textAlign: TextAlign.center,
        maxLines: 3,
        style: error == null
            ? AppText.body.copyWith(color: AppColors.textSecondary)
            : AppText.body.copyWith(color: AppColors.warning),
      ),
    );
  }
}
