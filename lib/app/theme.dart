import 'package:material_ui/material_ui.dart';

import '../core/widgets/motion.dart';

/// ShareLess design tokens: paper, ink and a highlighter.
///
/// The app blacks out text, so the palette is a printed page: warm paper,
/// near-black ink for text and actions, and one marker yellow for things the
/// app found. Status colours are muted and used sparingly.
abstract final class AppColors {
  static const ink = Color(0xFF151513);
  static const paper = Color(0xFFF6F5F1);
  static const marker = Color(0xFFFFD84D);
  static const markerDark = Color(0xFFE9C341);

  /// Actions and selection. Use `context.colors.primary` where the colour
  /// must flip in dark mode.
  static const primary = ink;

  static const safe = Color(0xFF2E7D4F);
  static const risk = Color(0xFFC23B22);
  static const warning = Color(0xFFB26B00);
  static const info = Color(0xFF3A5BA0);

  static const lightBackground = paper;
  static const lightCard = Color(0xFFFFFFFF);
  static const lightBorder = Color(0xFFE2E0D8);
  static const lightMuted = Color(0xFF6F6D66);

  static const darkBackground = Color(0xFF10100F);
  static const darkCard = Color(0xFF1A1A18);
  static const darkBorder = Color(0xFF2D2C29);
  static const darkMuted = Color(0xFF9C9A92);
  static const darkInk = Color(0xFFF1EFE8);
}

abstract final class AppRadii {
  static const card = 12.0;
  static const button = 8.0;
  static const chip = 4.0;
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
    required this.marker,
  });

  final Color card;
  final Color border;
  final Color muted;

  /// Faint fill for wells and progress tracks.
  final Color tint;
  final Color safeBg;
  final Color riskBg;
  final Color warningBg;

  /// Main text colour (ink).
  final Color title;

  /// Highlighter colour for found items.
  final Color marker;

  static const light = AppPalette(
    card: AppColors.lightCard,
    border: AppColors.lightBorder,
    muted: AppColors.lightMuted,
    tint: Color(0xFFEDEBE4),
    safeBg: Color(0xFFE9F2EC),
    riskBg: Color(0xFFF7E8E4),
    warningBg: Color(0xFFF7EEDD),
    title: AppColors.ink,
    marker: AppColors.marker,
  );

  static const dark = AppPalette(
    card: AppColors.darkCard,
    border: AppColors.darkBorder,
    muted: AppColors.darkMuted,
    tint: Color(0xFF24231F),
    safeBg: Color(0xFF16241B),
    riskBg: Color(0xFF2B1915),
    warningBg: Color(0xFF2B2213),
    title: AppColors.darkInk,
    marker: AppColors.markerDark,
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
    Color? marker,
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
      marker: marker ?? this.marker,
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
      marker: Color.lerp(marker, other.marker, t)!,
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
    final ink = palette.title;
    final background = dark ? AppColors.darkBackground : AppColors.lightBackground;
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.ink, brightness: brightness).copyWith(
      primary: ink,
      onPrimary: background,
      secondary: palette.marker,
      onSecondary: AppColors.ink,
      error: AppColors.risk,
      surface: background,
      onSurface: ink,
      onSurfaceVariant: palette.muted,
      surfaceContainerHighest: palette.tint,
      outline: palette.border,
      outlineVariant: palette.border,
    );
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: _font,
      scaffoldBackgroundColor: background,
      extensions: [palette],
    );
    final t = base.textTheme;
    final textTheme = t.copyWith(
      headlineLarge: t.headlineLarge?.copyWith(fontSize: 26, fontWeight: FontWeight.w700, color: ink, height: 1.15, letterSpacing: -0.6),
      headlineMedium: t.headlineMedium?.copyWith(fontSize: 23, fontWeight: FontWeight.w700, color: ink, height: 1.2, letterSpacing: -0.5),
      headlineSmall: t.headlineSmall?.copyWith(fontSize: 21, fontWeight: FontWeight.w700, color: ink, height: 1.25, letterSpacing: -0.4),
      titleLarge: t.titleLarge?.copyWith(fontSize: 18, fontWeight: FontWeight.w600, color: ink, letterSpacing: -0.2),
      titleMedium: t.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w600, color: ink),
      titleSmall: t.titleSmall?.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: ink),
      bodyLarge: t.bodyLarge?.copyWith(fontSize: 16, color: ink, height: 1.45),
      bodyMedium: t.bodyMedium?.copyWith(fontSize: 15, color: ink, height: 1.45),
      bodySmall: t.bodySmall?.copyWith(fontSize: 13, color: palette.muted, height: 1.4),
      labelLarge: t.labelLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
      labelMedium: t.labelMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
      labelSmall: t.labelSmall?.copyWith(fontSize: 12, fontWeight: FontWeight.w500, color: palette.muted),
    );
    final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.button));
    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: ink,
        titleTextStyle: textTheme.titleLarge,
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
          backgroundColor: ink,
          foregroundColor: background,
          disabledBackgroundColor: palette.tint,
          disabledForegroundColor: palette.muted,
          minimumSize: const Size(48, 50),
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 50),
          shape: buttonShape,
          side: BorderSide(color: dark ? palette.muted : ink),
          foregroundColor: ink,
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ink,
          textStyle: textTheme.labelLarge,
          minimumSize: const Size(48, 44),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: ink)),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? ink : null),
        checkColor: WidgetStatePropertyAll(background),
        side: BorderSide(color: palette.muted, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.card,
        contentPadding: const EdgeInsets.all(14),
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
          borderSide: BorderSide(color: ink, width: 1.4),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: palette.card,
        selectedColor: palette.marker,
        checkmarkColor: AppColors.ink,
        side: BorderSide(color: palette.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.chip)),
        labelStyle: textTheme.labelMedium?.copyWith(color: ink),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(color: AppColors.ink),
        showCheckmark: false,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? ink : Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? background : ink),
          side: WidgetStatePropertyAll(BorderSide(color: dark ? palette.muted : ink)),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.button))),
        ),
      ),
      dividerTheme: DividerThemeData(color: palette.border, thickness: 1, space: 1),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: background,
        indicatorColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        height: 64,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => textTheme.labelSmall?.copyWith(
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? ink : palette.muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? ink : palette.muted, size: 24),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? background : palette.muted),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? ink : palette.tint),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? ink : palette.border),
      ),
      // iOS and macOS keep the native swipe-back transition.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeSlidePageTransitionsBuilder(),
          TargetPlatform.fuchsia: FadeSlidePageTransitionsBuilder(),
          TargetPlatform.linux: FadeSlidePageTransitionsBuilder(),
          TargetPlatform.windows: FadeSlidePageTransitionsBuilder(),
        },
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? AppColors.darkInk : AppColors.ink,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: dark ? AppColors.ink : AppColors.paper),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: ink, linearTrackColor: palette.tint),
      listTileTheme: ListTileThemeData(iconColor: palette.muted, textColor: ink),
    );
  }
}
