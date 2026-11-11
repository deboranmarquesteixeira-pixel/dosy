import 'package:flutter/material.dart';

import 'app_settings.dart';

/// Conjunto de cores de um tema (escuro, claro ou alto contraste).
class AppPalette {
  final Brightness brightness;
  final Color background;
  final Color card;
  final Color border;
  final Color primary;
  final Color onPrimary;
  final Color brandRed;
  final Color textPrimary;
  final Color textSecondary;
  final Color taken;
  final Color late;
  final Color missed;
  final Color pending;

  const AppPalette({
    required this.brightness,
    required this.background,
    required this.card,
    required this.border,
    required this.primary,
    required this.onPrimary,
    required this.brandRed,
    required this.textPrimary,
    required this.textSecondary,
    required this.taken,
    required this.late,
    required this.missed,
    required this.pending,
  });

  /// Fundo escuro (padrão).
  static const dark = AppPalette(
    brightness: Brightness.dark,
    background: Color(0xFF0F172A),
    card: Color(0xFF1E293B),
    border: Color(0xFF475569),
    primary: Color(0xFF22D3EE),
    onPrimary: Color(0xFF0F172A),
    brandRed: Color(0xFFE32636),
    textPrimary: Colors.white,
    textSecondary: Color(0xFFB6C2D2),
    taken: Color(0xFF10B981),
    late: Color(0xFFF59E0B),
    missed: Color(0xFFF87171),
    pending: Color(0xFF8A9AB0),
  );

  /// Fundo branco, com cores mais escuras para dar contraste.
  static const light = AppPalette(
    brightness: Brightness.light,
    background: Color(0xFFF1F4F9),
    card: Colors.white,
    border: Color(0xFFB8C4D4),
    primary: Color(0xFF0E7490),
    onPrimary: Colors.white,
    brandRed: Color(0xFFC8102E),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF3F4B5C),
    taken: Color(0xFF047857),
    late: Color(0xFFB45309),
    missed: Color(0xFFB91C1C),
    pending: Color(0xFF5B6B80),
  );

  /// Preto puro com amarelo: para quem enxerga pouco.
  static const highContrast = AppPalette(
    brightness: Brightness.dark,
    background: Colors.black,
    card: Color(0xFF141414),
    border: Color(0xFFE0E0E0),
    primary: Color(0xFFFFD600),
    onPrimary: Colors.black,
    brandRed: Color(0xFFFF5252),
    textPrimary: Colors.white,
    textSecondary: Color(0xFFEEEEEE),
    taken: Color(0xFF00E676),
    late: Color(0xFFFFAB40),
    missed: Color(0xFFFF6E6E),
    pending: Color(0xFFBDBDBD),
  );

  static AppPalette of(AppThemeOption option) {
    switch (option) {
      case AppThemeOption.dark:
        return dark;
      case AppThemeOption.light:
        return light;
      case AppThemeOption.highContrast:
        return highContrast;
    }
  }
}

/// Cores do tema escolhido. Sempre use AppColors em vez de escrever o hex na tela.
class AppColors {
  AppColors._();

  static AppPalette get _p => AppPalette.of(AppSettings.theme.value);

  static Color get background => _p.background;
  static Color get card => _p.card;
  static Color get border => _p.border;
  static Color get primary => _p.primary;

  /// Cor do texto/ícone em cima de um botão com a cor principal.
  static Color get onPrimary => _p.onPrimary;
  static Color get brandRed => _p.brandRed;
  static Color get textPrimary => _p.textPrimary;
  static Color get textSecondary => _p.textSecondary;

  // Cores de status (mesma lógica do MedAlert)
  static Color get taken => _p.taken;
  static Color get late => _p.late;
  static Color get missed => _p.missed;
  static Color get pending => _p.pending;
}

class AppTheme {
  AppTheme._();

  static ThemeData build(AppPalette p) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: p.brightness == Brightness.light
          ? BorderSide(color: p.border)
          : BorderSide.none,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      scaffoldBackgroundColor: p.background,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: p.primary,
            brightness: p.brightness,
          ).copyWith(
            primary: p.primary,
            onPrimary: p.onPrimary,
            secondary: p.primary,
            surface: p.card,
            onSurface: p.textPrimary,
            error: p.missed,
          ),
      textTheme: ThemeData(
        brightness: p.brightness,
      ).textTheme.apply(bodyColor: p.textPrimary, displayColor: p.textPrimary),
      iconTheme: IconThemeData(color: p.textPrimary),
      appBarTheme: AppBarTheme(
        backgroundColor: p.background,
        foregroundColor: p.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.card,
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: p.primary, width: 2),
        ),
        errorBorder: border.copyWith(borderSide: BorderSide(color: p.missed)),
        focusedErrorBorder: border.copyWith(
          borderSide: BorderSide(color: p.missed, width: 2),
        ),
        labelStyle: TextStyle(color: p.textSecondary),
        hintStyle: TextStyle(color: p.pending),
        counterStyle: TextStyle(color: p.textSecondary, fontSize: 13.5),
        helperStyle: TextStyle(color: p.textSecondary),
        errorMaxLines: 3,
        prefixIconColor: p.textSecondary,
        suffixIconColor: p.textSecondary,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.primary,
          foregroundColor: p.onPrimary,
          minimumSize: const Size.fromHeight(54),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.primary,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      dialogTheme: DialogThemeData(backgroundColor: p.card),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.background),
      popupMenuTheme: PopupMenuThemeData(color: p.card),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.selected) ? p.onPrimary : p.textSecondary,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.primary : p.border,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.card,
        indicatorColor: p.primary.withValues(alpha: 0.22),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontSize: 14,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w500,
            color: s.contains(WidgetState.selected)
                ? p.primary
                : p.textSecondary,
          ),
        ),
      ),
      dividerColor: p.border,
    );
  }
}
