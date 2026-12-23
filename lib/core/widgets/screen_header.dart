import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// En-tête d'écran avec retour de 56 px, atteignable avec des gants.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({required this.title, this.statusColor, super.key});

  final String title;

  /// Couleur du voyant affiché avant le titre, s'il y en a un.
  final Color? statusColor;

  @override
  Widget build(BuildContext context) {
    final statusColor = this.statusColor;
    return SizedBox(
      height: AppSizes.minTouchTarget,
      child: Row(
        children: [
          if (Navigator.canPop(context))
            SizedBox.square(
              dimension: AppSizes.minTouchTarget,
              child: IconButton(
                tooltip: 'Retour',
                alignment: Alignment.centerLeft,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back_rounded, size: 28),
              ),
            ),
          if (statusColor != null) ...[
            Icon(Icons.circle, size: 14, color: statusColor),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(title, style: AppText.title),
            ),
          ),
        ],
      ),
    );
  }
}
