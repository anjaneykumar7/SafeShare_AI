import 'package:material_ui/material_ui.dart';

/// SafeShare AI design tokens (PRD §6 "Design system").
abstract final class AppColors {
  static const primary = Color(0xFF673AB7);
  static const primaryDark = Color(0xFF5B2FB0);
  static const navy = Color(0xFF302050);
  static const accent = Color(0xFFA78BFA);
  static const surface = Color(0xFFF5F3FF);
  static const safe = Color(0xFF16A34A);
  static const risk = Color(0xFFDC2626);
  static const warning = Color(0xFFD97706);
  static const info = Color(0xFF2563EB);

  static const lightBackground = Color(0xFFFAF9FF);
  static const lightCard = Color(0xFFFFFFFF);
  static const lightBorder = Color(0xFFE9E4FA);
  static const lightMuted = Color(0xFF6B6584);

  static const darkBackground = Color(0xFF130E22);
  static const darkCard = Color(0xFF1E1734);
  static const darkBorder = Color(0xFF332A52);
  static const darkMuted = Color(0xFFAFA6CC);

  static const heroGradient = LinearGradient(
    colors: [Color(0xFF5B2FB0), Color(0xFF7C4DDB), Color(0xFF8E63F0)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const buttonGradient = LinearGradient(
    colors: [Color(0xFF6A3BD0), Color(0xFF8456EC)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );
}

abstract final class AppRadii {
  static const card = 16.0;
  static const button = 14.0;
  static const chip = 999.0;
}

abstract final class AppSpacing {
  static const page = 20.0;
  static const gap = 12.0;
}

/// Extra semantic colours that follow light/dark mode.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.card,
    required this.border,
    required this.muted,
    required this.tint,
    required this.safeBg,
    required this.riskBg,
    required this.warningBg,
    required this.title,
  });

  final Color card;
  final Color border;
  final Color muted;

  /// Very light purple used for chips, icon wells and highlights.
  final Color tint;
  final Color safeBg;
  final Color riskBg;
  final Color warningBg;
  final Color title;

  static const light = AppPalette(
    card: AppColors.lightCard,
    border: AppColors.lightBorder,
    muted: AppColors.lightMuted,
    tint: Color(0xFFF1ECFF),
    safeBg: Color(0xFFE8F7EE),
    riskBg: Color(0xFFFDECEC),
    warningBg: Color(0xFFFFF4E0),
    title: AppColors.navy,
  );

  static const dark = AppPalette(
    card: AppColors.darkCard,
    border: AppColors.darkBorder,
    muted: AppColors.darkMuted,
    tint: Color(0xFF2A2047),
    safeBg: Color(0xFF12301F),
    riskBg: Color(0xFF3A1618),
    warningBg: Color(0xFF3A2A10),
    title: Color(0xFFF2EEFF),
  );

  @override
  AppPalette copyWith({
    Color? card,
    Color? border,
    Color? muted,
    Color? tint,
    Color? safeBg,
    Color? riskBg,
    Color? warningBg,
    Color? title,
  }) {
    return AppPalette(
      card: card ?? this.card,
      border: border ?? this.border,
      muted: muted ?? this.muted,
      tint: tint ?? this.tint,
      safeBg: safeBg ?? this.safeBg,
      riskBg: riskBg ?? this.riskBg,
      warningBg: warningBg ?? this.warningBg,
      title: title ?? this.title,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      card: Color.lerp(card, other.card, t)!,
      border: Color.lerp(border, other.border, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      tint: Color.lerp(tint, other.tint, t)!,
      safeBg: Color.lerp(safeBg, other.safeBg, t)!,
      riskBg: Color.lerp(riskBg, other.riskBg, t)!,
      warningBg: Color.lerp(warningBg, other.warningBg, t)!,
      title: Color.lerp(title, other.title, t)!,
    );
  }
}

extension AppThemeX on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
  TextTheme get text => Theme.of(this).textTheme;
  ColorScheme get colors => Theme.of(this).colorScheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

abstract final class AppTheme {
  static const _font = 'Inter';

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final palette = dark ? AppPalette.dark : AppPalette.light;
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: brightness,
    ).copyWith(
      primary: dark ? AppColors.accent : AppColors.primary,
      onPrimary: dark ? const Color(0xFF1B1035) : Colors.white,
      secondary: AppColors.accent,
      error: AppColors.risk,
      surface: dark ? AppColors.darkBackground : AppColors.lightBackground,
      onSurface: palette.title,
    );
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: _font,
      scaffoldBackgroundColor: scheme.surface,
      extensions: [palette],
    );
    final t = base.textTheme;
    final textTheme = t.copyWith(
      headlineLarge: t.headlineLarge?.copyWith(fontSize: 30, fontWeight: FontWeight.w800, color: palette.title, height: 1.15),
      headlineMedium: t.headlineMedium?.copyWith(fontSize: 26, fontWeight: FontWeight.w800, color: palette.title, height: 1.2),
      headlineSmall: t.headlineSmall?.copyWith(fontSize: 24, fontWeight: FontWeight.w700, color: palette.title),
      titleLarge: t.titleLarge?.copyWith(fontSize: 22, fontWeight: FontWeight.w700, color: palette.title),
      titleMedium: t.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w600, color: palette.title),
      titleSmall: t.titleSmall?.copyWith(fontSize: 14, fontWeight: FontWeight.w600, color: palette.title),
      bodyLarge: t.bodyLarge?.copyWith(fontSize: 16, color: palette.title, height: 1.4),
      bodyMedium: t.bodyMedium?.copyWith(fontSize: 14, color: palette.title, height: 1.4),
      bodySmall: t.bodySmall?.copyWith(fontSize: 12, color: palette.muted, height: 1.35),
      labelLarge: t.labelLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
      labelMedium: t.labelMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
      labelSmall: t.labelSmall?.copyWith(fontSize: 12, fontWeight: FontWeight.w500, color: palette.muted),
    );
    final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.button));
    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        foregroundColor: palette.title,
        titleTextStyle: textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      cardTheme: CardThemeData(
        color: palette.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: BorderSide(color: palette.border),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 52),
          shape: buttonShape,
          side: BorderSide(color: scheme.primary, width: 1.4),
          foregroundColor: scheme.primary,
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: scheme.primary,
          textStyle: textTheme.labelLarge,
          minimumSize: const Size(48, 44),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.card,
        contentPadding: const EdgeInsets.all(16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
          borderSide: BorderSide(color: palette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
          borderSide: BorderSide(color: palette.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: palette.tint,
        selectedColor: scheme.primary,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: textTheme.labelMedium?.copyWith(color: palette.title),
      ),
      dividerTheme: DividerThemeData(color: palette.border, thickness: 1, space: 1),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: palette.card,
        indicatorColor: palette.tint,
        surfaceTintColor: Colors.transparent,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => textTheme.labelSmall?.copyWith(
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? scheme.primary : palette.muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? scheme.primary : palette.muted),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? scheme.primary : null,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.navy,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),
    );
  }
}
