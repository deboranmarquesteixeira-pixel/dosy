import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Temas de cor disponíveis em "Letra e cores".
enum AppThemeOption {
  dark('Escuro', 'Fundo escuro, cansa menos a vista'),
  light('Claro', 'Fundo branco, como papel'),
  highContrast('Alto contraste', 'Preto e amarelo, para quem enxerga pouco');

  const AppThemeOption(this.label, this.description);
  final String label;
  final String description;
}

/// Tamanhos de letra disponíveis.
enum FontSizeOption {
  normal('Normal', 1.0),
  large('Grande', 1.2),
  extraLarge('Muito grande', 1.4);

  const FontSizeOption(this.label, this.scale);
  final String label;
  final double scale;
}

/// Preferências de acessibilidade. Ficam salvas no aparelho (valem até antes do login)
/// e mudam o app inteiro na hora.
class AppSettings {
  AppSettings._();

  static const String _themeKey = 'dosy_theme';
  static const String _fontKey = 'dosy_font_size';

  static final ValueNotifier<AppThemeOption> theme = ValueNotifier(
    AppThemeOption.dark,
  );
  static final ValueNotifier<FontSizeOption> fontSize = ValueNotifier(
    FontSizeOption.normal,
  );

  /// Avisa quando qualquer uma das preferências muda.
  static final Listenable changes = Listenable.merge([theme, fontSize]);

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    theme.value = AppThemeOption.values.firstWhere(
      (t) => t.name == prefs.getString(_themeKey),
      orElse: () => AppThemeOption.dark,
    );
    fontSize.value = FontSizeOption.values.firstWhere(
      (f) => f.name == prefs.getString(_fontKey),
      orElse: () => FontSizeOption.normal,
    );
  }

  static Future<void> setTheme(AppThemeOption value) async {
    theme.value = value;
    await (await SharedPreferences.getInstance()).setString(
      _themeKey,
      value.name,
    );
  }

  static Future<void> setFontSize(FontSizeOption value) async {
    fontSize.value = value;
    await (await SharedPreferences.getInstance()).setString(
      _fontKey,
      value.name,
    );
  }
}
