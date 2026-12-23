import 'package:material_ui/material_ui.dart';

/// Palette OLED : le noir absolu éteint les pixels.
abstract final class AppColors {
  static const background = Color(0xFF000000);
  static const surface = Color(0xFF141417);
  static const border = Color(0xFF26262C);

  /// Alerte SOS et danger (victime).
  static const danger = Color(0xFFFF1744);

  /// Radar et proximité immédiate (secouriste).
  static const radar = Color(0xFF00E676);

  /// Signal moyen et points d'attention.
  static const warning = Color(0xFFFFAB00);

  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFFB4B4BC);
}

abstract final class AppSizes {
  /// Zone tactile minimale, utilisable avec des gants.
  static const minTouchTarget = 56.0;
  static const screenPadding = 20.0;
  static const cardRadius = 14.0;
}

abstract final class AppText {
  static const title = TextStyle(fontSize: 20, fontWeight: FontWeight.w700);
  static const body = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);
  static const caption = TextStyle(
    fontSize: 14,
    color: AppColors.textSecondary,
  );
}

ThemeData buildAppTheme() => ThemeData(
  brightness: Brightness.dark,
  scaffoldBackgroundColor: AppColors.background,
  canvasColor: AppColors.background,
  colorScheme: const ColorScheme.dark(
    primary: AppColors.radar,
    onPrimary: AppColors.background,
    error: AppColors.danger,
    surface: AppColors.surface,
    onSurface: AppColors.textPrimary,
  ),
  snackBarTheme: const SnackBarThemeData(
    backgroundColor: AppColors.surface,
    contentTextStyle: AppText.body,
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: AppColors.border),
      borderRadius: BorderRadius.all(Radius.circular(AppSizes.cardRadius)),
    ),
  ),
);

/// Carte de surface à bordure fine.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppSizes.cardRadius),
      border: Border.all(color: AppColors.border),
    ),
    child: Padding(padding: padding, child: child),
  );
}
