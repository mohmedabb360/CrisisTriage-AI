import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// CrisisTriage-AI resmi kurumsal logosu ve uygulama ikonu bileşeni.
class CrisisLogo extends StatelessWidget {
  const CrisisLogo({
    super.key,
    this.size = 64,
    this.showContainer = true,
    this.fullBrand = false,
  });

  /// `fullBrand: false` iken kare ikon boyutu; `fullBrand: true` iken tam logo genişliği.
  final double size;
  final bool showContainer;

  /// `true` olduğunda metinli tam marka logosunu (`app_logo.png`) gösterir.
  final bool fullBrand;

  @override
  Widget build(BuildContext context) {
    if (fullBrand) {
      final image = Image.asset(
        'assets/images/app_logo.png',
        width: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      );

      if (!showContainer) {
        return image;
      }

      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: AppColors.primarySlate.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: image,
      );
    }

    final radius = BorderRadius.circular(size * 0.24);
    final iconImage = ClipRRect(
      borderRadius: radius,
      child: Image.asset(
        'assets/icon/app_icon.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
      ),
    );

    if (!showContainer) {
      return iconImage;
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.primarySlate.withValues(alpha: 0.16),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: iconImage,
    );
  }
}
