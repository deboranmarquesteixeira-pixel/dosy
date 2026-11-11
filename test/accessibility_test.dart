import 'dart:convert';

import 'package:dosy_flutter/core/app_settings.dart';
import 'package:dosy_flutter/core/date_helpers.dart';
import 'package:dosy_flutter/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Abre cada tela no tamanho de um celular pequeno, com cada tema e cada tamanho de letra,
/// e falha se algum texto ou botão ficar cortado (erro de "overflow").
void main() {
  final today = DateHelpers.dateKey(DateTime.now());

  Map<String, Object> seed() => {
    'dosy_onboarding_done': true,
    'dosy_logged_in': true,
    'dosy_clean_user_v2': jsonEncode({
      'name': 'Maria da Silva',
      'email': 'maria@dosy.test',
      'passwordHash': 'x',
    }),
    'dosy_clean_meds_v2': jsonEncode([
      {
        'id': 'm1',
        'name': 'Hidroclorotiazida',
        'doseValue': '25',
        'unit': 'mg',
        'times': ['08:00', '20:00'],
        'frequency': '2x ao dia (12 em 12h)',
        'instructions': 'Tomar de manhã com bastante água',
        'stock': 3,
        'startDate': today,
      },
    ]),
  };

  for (final theme in AppThemeOption.values) {
    for (final font in FontSizeOption.values) {
      testWidgets(
        'telas cabem no celular: ${theme.label} + letra ${font.label}',
        (tester) async {
          SharedPreferences.setMockInitialValues(seed());
          AppSettings.theme.value = theme;
          AppSettings.fontSize.value = font;
          tester.view.physicalSize = const Size(360, 740);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(DosyApp());
          await tester.pumpAndSettle();
          expect(find.text('Doses de hoje'), findsOneWidget);

          for (final tab in ['Remédios', 'Agenda', 'Perfil', 'Início']) {
            await tester.tap(find.text(tab).last);
            await tester.pumpAndSettle();
          }

          // Abre o balão da IA.
          await tester.tap(find.byTooltip('Tirar dúvida com o assistente'));
          await tester.pumpAndSettle();
          expect(find.text('Assistente Dosy'), findsOneWidget);
        },
      );
    }
  }
}
