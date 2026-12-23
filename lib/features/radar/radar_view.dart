import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Radar circulaire à trois anneaux : 10, 20 et 40 m.
///
/// La cible n'apparaît comme un point que si sa direction est connue. Sinon,
/// un cercle à la bonne distance signifie « quelque part sur cet anneau ».
class RadarView extends StatefulWidget {
  const RadarView({this.meters, this.relativeBearing, super.key});

  static const ringMeters = [10, 20, 40];

  /// Distance estimée de la victime, ou `null` si elle est inconnue.
  final double? meters;

  /// Direction par rapport à l'avant du téléphone, en degrés, ou `null`.
  final double? relativeBearing;

  /// Position sur le rayon (0 = centre, 1 = bord), linéaire entre deux anneaux.
  static double radiusFraction(double meters) {
    var inner = 0;
    for (final (index, outer) in ringMeters.indexed) {
      if (meters <= outer) {
        final within = (meters - inner) / (outer - inner);
        return (index + within) / ringMeters.length;
      }
      inner = outer;
    }
    return 1;
  }

  @override
  State<RadarView> createState() => _RadarViewState();
}

class _RadarViewState extends State<RadarView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _sweep.stop();
    } else if (!_sweep.isAnimating) {
      _sweep.repeat();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _GridPainter(
                labelStyle: DefaultTextStyle.of(context).style.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.radar,
                  backgroundColor: AppColors.background,
                ),
              ),
            ),
          ),
          RepaintBoundary(
            child: RotationTransition(
              turns: _sweep,
              child: const CustomPaint(painter: _SweepPainter()),
            ),
          ),
          if (widget.meters case final meters?)
            CustomPaint(
              painter: _TargetPainter(
                fraction: RadarView.radiusFraction(meters),
                bearing: widget.relativeBearing,
              ),
            ),
        ],
      ),
    ),
  );
}

/// Marge conservée au bord pour que halo et réticule ne soient pas rognés.
double _radarRadius(Size size) => size.shortestSide / 2 - 14;

class _GridPainter extends CustomPainter {
  const _GridPainter({required this.labelStyle});

  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = _radarRadius(size);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = AppColors.radar.withValues(alpha: 0.35);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = AppColors.radar.withValues(alpha: 0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    for (var i = 0; i < 4; i++) {
      final direction = Offset.fromDirection(i * math.pi / 4, radius);
      canvas.drawLine(center - direction, center + direction, line);
    }
    for (var degrees = 0; degrees < 360; degrees += 5) {
      final angle = degrees * math.pi / 180;
      final length = degrees % 45 == 0 ? 12.0 : 6.0;
      canvas.drawLine(
        center + Offset.fromDirection(angle, radius),
        center + Offset.fromDirection(angle, radius - length),
        line,
      );
    }

    final rings = RadarView.ringMeters;
    for (final (index, meters) in rings.indexed) {
      final isOuter = index == rings.length - 1;
      final ringRadius = radius * (index + 1) / rings.length;
      canvas.drawCircle(
        center,
        ringRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isOuter ? 3 : 2
          ..color = AppColors.radar.withValues(alpha: isOuter ? 1 : 0.65),
      );
      _paintLabel(canvas, '$meters m', center - Offset(0, ringRadius));
    }
  }

  void _paintLabel(Canvas canvas, String text, Offset ringTop) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, ringTop + Offset(-painter.width / 2, 4));
    painter.dispose();
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.labelStyle != labelStyle;
}

class _SweepPainter extends CustomPainter {
  const _SweepPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = _radarRadius(size);
    const width = math.pi / 3;
    final bounds = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(
      bounds,
      0,
      width,
      true,
      Paint()
        ..shader = SweepGradient(
          endAngle: width,
          colors: [
            AppColors.radar.withValues(alpha: 0),
            AppColors.radar.withValues(alpha: 0.45),
          ],
        ).createShader(bounds),
    );
    canvas.drawLine(
      center,
      center + Offset.fromDirection(width, radius),
      Paint()
        ..strokeWidth = 2.5
        ..color = AppColors.radar,
    );
  }

  @override
  bool shouldRepaint(_SweepPainter oldDelegate) => false;
}

class _TargetPainter extends CustomPainter {
  const _TargetPainter({required this.fraction, required this.bearing});

  final double fraction;
  final double? bearing;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final distance = _radarRadius(size) * fraction;
    final bearing = this.bearing;
    final glow = Paint()
      ..color = AppColors.radar.withValues(alpha: 0.6)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);

    if (bearing == null) {
      canvas
        ..drawCircle(
          center,
          distance,
          glow
            ..style = PaintingStyle.stroke
            ..strokeWidth = 12,
        )
        ..drawCircle(
          center,
          distance,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..color = AppColors.radar,
        );
      return;
    }

    // Le haut du radar est l'avant du téléphone.
    final angle = (bearing - 90) * math.pi / 180;
    final target = center + Offset.fromDirection(angle, distance);
    final reticle = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = AppColors.radar;
    canvas
      ..drawCircle(target, 12, glow)
      ..drawCircle(target, 7, Paint()..color = AppColors.radar)
      ..drawCircle(target, 14, reticle);
    for (var i = 0; i < 4; i++) {
      final direction = i * math.pi / 2;
      canvas.drawLine(
        target + Offset.fromDirection(direction, 12),
        target + Offset.fromDirection(direction, 20),
        reticle,
      );
    }
  }

  @override
  bool shouldRepaint(_TargetPainter old) =>
      old.fraction != fraction || old.bearing != bearing;
}
