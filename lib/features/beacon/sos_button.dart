import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'beacon_controller.dart';

/// Bouton SOS circulaire de 200 × 200 px.
///
/// Balise active, il pulse 2 s toutes les 10 s, au rythme du cycle d'émission
/// BLE : l'écran ne se redessine pas en continu et économise la batterie.
class SosButton extends StatefulWidget {
  const SosButton({
    required this.phase,
    required this.relayCount,
    required this.onActivate,
    super.key,
  });

  static const diameter = 200.0;

  final BeaconPhase phase;
  final int relayCount;
  final VoidCallback onActivate;

  @override
  State<SosButton> createState() => _SosButtonState();
}

class _SosButtonState extends State<SosButton>
    with SingleTickerProviderStateMixin {
  static const _emission = Duration(seconds: 2);
  static const _cycle = Duration(seconds: 10);

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: _emission,
  );
  Timer? _cycleTimer;

  bool get _isActive => widget.phase == BeaconPhase.active;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(SosButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.phase != widget.phase) _syncPulse();
  }

  void _syncPulse() {
    final shouldPulse = _isActive && !MediaQuery.disableAnimationsOf(context);
    if (shouldPulse == (_cycleTimer != null)) return;
    if (shouldPulse) {
      _pulse.forward(from: 0);
      _cycleTimer = Timer.periodic(_cycle, (_) => _pulse.forward(from: 0));
    } else {
      _cycleTimer?.cancel();
      _cycleTimer = null;
      _pulse.reset();
    }
  }

  @override
  void dispose() {
    _cycleTimer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  String get _relayLabel => switch (widget.relayCount) {
    0 => 'Recherche de relais…',
    1 => '1 relais proche',
    final n => '$n relais proches',
  };

  @override
  Widget build(BuildContext context) {
    final (title, subtitle) = switch (widget.phase) {
      BeaconPhase.idle => ('ACTIVER\nLE SOS', 'Appuyez pour alerter'),
      BeaconPhase.starting => ('ACTIVATION…', 'Démarrage du Bluetooth'),
      BeaconPhase.active => ('BALISE SOS\nACTIVE', _relayLabel),
    };
    return Semantics(
      button: widget.phase == BeaconPhase.idle,
      liveRegion: _isActive,
      label: '${title.replaceAll('\n', ' ')}. $subtitle',
      excludeSemantics: true,
      onTap: widget.phase == BeaconPhase.idle ? widget.onActivate : null,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _RingsPainter(pulse: _pulse, isActive: _isActive),
          child: GestureDetector(
            onTap: widget.phase == BeaconPhase.idle ? widget.onActivate : null,
            child: Container(
              width: SosButton.diameter,
              height: SosButton.diameter,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _isActive ? AppColors.danger : AppColors.surface,
                border: Border.all(
                  color: _isActive
                      ? Color.lerp(AppColors.danger, Colors.white, 0.25)!
                      : AppColors.danger,
                  width: 5,
                ),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 25,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Icon(Icons.cell_tower_rounded, size: 34),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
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
}

/// Halo fixe et ondes d'émission, dessinés autour du bouton sans occuper de
/// place dans la mise en page.
class _RingsPainter extends CustomPainter {
  _RingsPainter({required this.pulse, required this.isActive})
    : super(repaint: pulse);

  static const _reach = 40.0;

  final Animation<double> pulse;
  final bool isActive;

  @override
  void paint(Canvas canvas, Size size) {
    if (!isActive) return;
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final ring = Paint()..style = PaintingStyle.stroke;

    canvas.drawCircle(
      center,
      radius + 6,
      Paint()
        ..color = AppColors.danger.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    for (final (offset, alpha) in const [(16.0, 0.55), (34.0, 0.28)]) {
      canvas.drawCircle(
        center,
        radius + offset,
        ring
          ..strokeWidth = 2.5
          ..color = AppColors.danger.withValues(alpha: alpha),
      );
    }
    if (!pulse.isAnimating) return;
    for (final delay in const [0.0, 0.35]) {
      final t = ((pulse.value - delay) / 0.65).clamp(0.0, 1.0);
      if (t == 0 || t == 1) continue;
      canvas.drawCircle(
        center,
        radius + _reach * Curves.easeOut.transform(t),
        ring
          ..strokeWidth = 5
          ..color = AppColors.danger.withValues(alpha: math.sin(t * math.pi)),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.isActive != isActive;
}
