import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Uygulama genelinde kullanılan kurumsal renk paleti (v3.1).
class AppColors {
  AppColors._();

  /// Koyu Arduvaz — ana marka ve navigasyon rengi.
  static const Color primarySlate = Color(0xFF1E293B);

  /// Zemin Beyazı — uygulama arka planı.
  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);

  /// Birincil koyu metin rengi (yüksek kontrast).
  static const Color primaryText = Color(0xFF1E293B);

  /// Çelik Gri — ikincil metin, etiket ve detaylar.
  static const Color secondaryText = Color(0xFF64748B);
  static const Color border = Color(0xFFE2E8F0);
  static const Color cardBorder = Color(0xFFCBD5E1);

  /// Acil Durum Kırmızısı — acil çağrı, kritik uyarı ve tehlike aksiyonları.
  static const Color emergencyRed = Color(0xFFDC2626);
  static const Color criticalRed = Color(0xFFDC2626);

  /// Yalnızca triyaj durumları için anlamsal renkler.
  static const Color cautionAmber = Color(0xFFD97706);
  static const Color safeGreen = Color(0xFF16A34A);

  static const Color criticalRedBg = Color(0xFFFEE2E2);
  static const Color cautionAmberBg = Color(0xFFFEF3C7);
  static const Color safeGreenBg = Color(0xFFDCFCE7);
}

/// Uygulama genelinde tutarlı boşluk (spacing) ölçeği.
class AppSpacing {
  AppSpacing._();

  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 20.0;
  static const double xxl = 24.0;
}

/// Ekran, bölüm, kart ve rozetler için birleşik tipografi ölçeği.
class AppTypography {
  AppTypography._();

  static TextStyle screenTitle({Color color = AppColors.primaryText}) =>
      GoogleFonts.redHatText(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: color,
        letterSpacing: -0.2,
      );

  static TextStyle sectionTitle({Color color = AppColors.primaryText}) =>
      GoogleFonts.redHatText(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: color,
      );

  static TextStyle cardTitle({Color color = AppColors.primaryText}) =>
      GoogleFonts.redHatText(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: color,
      );

  static TextStyle body({Color color = AppColors.primaryText}) =>
      GoogleFonts.instrumentSans(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        color: color,
        height: 1.4,
      );

  static TextStyle caption({Color color = AppColors.secondaryText}) =>
      GoogleFonts.instrumentSans(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: color,
        height: 1.35,
      );

  static TextStyle badge({Color color = AppColors.primaryText}) =>
      GoogleFonts.instrumentSans(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: color,
      );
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
          fontSize: 15,
          color: AppColors.primaryText,
          height: 1.4,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          color: AppColors.secondaryText,
          height: 1.4,
        ),
        labelLarge: TextStyle(
          fontSize: 14,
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
      seedColor: AppColors.primarySlate,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppColors.primarySlate,
      onPrimary: Colors.white,
      secondary: AppColors.emergencyRed,
      onSecondary: Colors.white,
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
        backgroundColor: AppColors.primarySlate,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: GoogleFonts.redHatText(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          letterSpacing: 0.1,
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.surface,
        selectedItemColor: AppColors.primarySlate,
        unselectedItemColor: AppColors.secondaryText,
        elevation: 0,
        type: BottomNavigationBarType.fixed,
        selectedLabelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        unselectedLabelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: const BorderSide(color: AppColors.cardBorder),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primarySlate,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.primarySlate.withValues(alpha: 0.45),
          disabledForegroundColor: Colors.white.withValues(alpha: 0.85),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primarySlate,
          side: const BorderSide(color: AppColors.cardBorder, width: 1.3),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: roundedShape,
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        labelStyle: const TextStyle(color: AppColors.secondaryText),
        hintStyle: TextStyle(
          color: AppColors.secondaryText.withValues(alpha: 0.78),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: AppColors.primarySlate,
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
