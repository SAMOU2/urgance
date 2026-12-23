import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Curseur à glisser jusqu'au bout pour confirmer.
///
/// Le geste doit partir du curseur : un frottement dans une poche ou un appui
/// accidentel ne coupe pas le SOS.
class SlideToCancel extends StatefulWidget {
  const SlideToCancel({
    required this.label,
    required this.onConfirmed,
    super.key,
  });

  static const height = 64.0;
  static const confirmThreshold = 0.9;

  final String label;
  final VoidCallback onConfirmed;

  @override
  State<SlideToCancel> createState() => _SlideToCancelState();
}

class _SlideToCancelState extends State<SlideToCancel>
    with SingleTickerProviderStateMixin {
  static const _inset = 4.0;
  static const _thumb = SlideToCancel.height - 2 * _inset;

  late final AnimationController _position = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  void _onDragEnd() {
    if (_position.value >= SlideToCancel.confirmThreshold) {
      HapticFeedback.heavyImpact();
      widget.onConfirmed();
    }
    _position.animateBack(0);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    // Un lecteur d'écran ne peut pas glisser : son double appui est délibéré.
    onTap: widget.onConfirmed,
    excludeSemantics: true,
    child: SizedBox(
      height: SlideToCancel.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final travel = constraints.maxWidth - _thumb - 2 * _inset;
          return AnimatedBuilder(
            animation: _position,
            builder: (context, _) {
              final offset = travel * _position.value;
              return Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(
                          SlideToCancel.height / 2,
                        ),
                        border: Border.all(color: AppColors.border),
                      ),
                    ),
                  ),
                  Positioned(
                    left: _inset,
                    top: _inset,
                    bottom: _inset,
                    width: _thumb + offset,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.danger.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(_thumb / 2),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    left: _thumb + 2 * _inset + 4,
                    right: 16,
                    child: Row(
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(widget.label, style: AppText.body),
                          ),
                        ),
                        const Icon(
                          Icons.keyboard_double_arrow_right_rounded,
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: _inset + offset,
                    top: _inset,
                    width: _thumb,
                    height: _thumb,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (details) =>
                          _position.value += details.delta.dx / travel,
                      onHorizontalDragEnd: (_) => _onDragEnd(),
                      onHorizontalDragCancel: () => _position.animateBack(0),
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.danger,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.arrow_forward_rounded, size: 30),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    ),
  );
}
