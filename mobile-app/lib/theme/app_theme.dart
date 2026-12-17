import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Uygulama genelinde kullanılan renk paleti.
class AppColors {
  AppColors._();

  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color primaryText = Color(0xFF0F172A);
  static const Color secondaryText = Color(0xFF475569);
  static const Color border = Color(0xFFE2E8F0);

  static const Color emergencyRed = Color(0xFFB91C1C);
  static const Color criticalRed = Color(0xFFDC2626);
  static const Color cautionAmber = Color(0xFFD97706);
  static const Color safeGreen = Color(0xFF16A34A);

  static const Color criticalRedBg = Color(0xFFFEE2E2);
  static const Color cautionAmberBg = Color(0xFFFEF3C7);
  static const Color safeGreenBg = Color(0xFFDCFCE7);
}

class _TriageStyle {
  const _TriageStyle({
    required this.color,
    required this.backgroundColor,
    required this.labelTr,
    required this.icon,
  });

  final Color color;
  final Color backgroundColor;
  final String labelTr;
  final IconData icon;
}

/// CrisisTriage-AI için Material 3 tema ve triyaj durum yardımcıları.
class AppTheme {
  AppTheme._();

  static const double cardRadius = 16.0;

  static const Map<String, _TriageStyle> _triageStyles = {
    'RED': _TriageStyle(
      color: AppColors.criticalRed,
      backgroundColor: AppColors.criticalRedBg,
      labelTr: 'KIRMIZI KOD',
      icon: Icons.dangerous_rounded,
    ),
    'YELLOW': _TriageStyle(
      color: AppColors.cautionAmber,
      backgroundColor: AppColors.cautionAmberBg,
      labelTr: 'SARI KOD',
      icon: Icons.warning_amber_rounded,
    ),
    'GREEN': _TriageStyle(
      color: AppColors.safeGreen,
      backgroundColor: AppColors.safeGreenBg,
      labelTr: 'YEŞİL KOD',
      icon: Icons.verified_user_rounded,
    ),
  };

  static const _TriageStyle _fallbackTriageStyle = _TriageStyle(
    color: AppColors.secondaryText,
    backgroundColor: AppColors.border,
    labelTr: 'BİLİNMİYOR',
    icon: Icons.help_outline_rounded,
  );

  static _TriageStyle _styleFor(String code) =>
      _triageStyles[code.trim().toUpperCase()] ?? _fallbackTriageStyle;

  /// Triyaj koduna göre ana vurgu rengini döndürür.
  static Color triageColor(String code) => _styleFor(code).color;

  /// Triyaj koduna göre yumuşak arka plan rengini döndürür.
  static Color triageBackgroundColor(String code) =>
      _styleFor(code).backgroundColor;

  /// Triyaj koduna göre Türkçe etiket metnini döndürür.
  static String triageLabelTr(String code) => _styleFor(code).labelTr;

  /// Triyaj koduna göre uygun durum ikonunu döndürür.
  static IconData triageIcon(String code) => _styleFor(code).icon;

  /// Sayısal oranlar ve tarihler için teknik monospaced stil döndürür.
  static TextStyle monoStyle({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w500,
    Color color = AppColors.primaryText,
  }) {
    return GoogleFonts.redHatMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  /// Uygulamanın açık (varsayılan) Material 3 teması.
  static ThemeData get lightTheme {
    final baseTextTheme = GoogleFonts.instrumentSansTextTheme(
      const TextTheme(
        displaySmall: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryText,
        ),
        headlineMedium: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryText,
        ),
        headlineSmall: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryText,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: AppColors.primaryText,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: AppColors.primaryText,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          color: AppColors.primaryText,
          height: 1.4,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          color: AppColors.secondaryText,
          height: 1.4,
        ),
        labelLarge: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppColors.primaryText,
        ),
      ),
    );

    final textTheme = baseTextTheme.copyWith(
      displaySmall: GoogleFonts.redHatText(textStyle: baseTextTheme.displaySmall),
      headlineMedium: GoogleFonts.redHatText(textStyle: baseTextTheme.headlineMedium),
      headlineSmall: GoogleFonts.redHatText(textStyle: baseTextTheme.headlineSmall),
      titleLarge: GoogleFonts.redHatText(textStyle: baseTextTheme.titleLarge),
      titleMedium: GoogleFonts.redHatText(textStyle: baseTextTheme.titleMedium),
    );
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.emergencyRed,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppColors.emergencyRed,
      onPrimary: Colors.white,
      surface: AppColors.surface,
      onSurface: AppColors.primaryText,
      error: AppColors.criticalRed,
      onError: Colors.white,
      outline: AppColors.border,
    );

    final roundedShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(cardRadius),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.background,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.emergencyRed,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: GoogleFonts.redHatText(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          letterSpacing: 0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.emergencyRed,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.emergencyRed.withValues(alpha: 0.45),
          disabledForegroundColor: Colors.white.withValues(alpha: 0.85),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: roundedShape,
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primaryText,
          side: const BorderSide(color: AppColors.border, width: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          shape: roundedShape,
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        labelStyle: const TextStyle(color: AppColors.secondaryText),
        hintStyle: TextStyle(
          color: AppColors.secondaryText.withValues(alpha: 0.7),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: AppColors.emergencyRed,
            width: 1.8,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.criticalRed),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 1,
        space: 24,
      ),
      textTheme: textTheme,
    );
  }
}
