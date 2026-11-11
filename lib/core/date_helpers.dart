import 'package:flutter/material.dart';

/// Funções de data/hora usadas em todo o app (formato sempre 24h: "08:30").
class DateHelpers {
  DateHelpers._();

  static const List<String> monthNames = [
    'Janeiro',
    'Fevereiro',
    'Março',
    'Abril',
    'Maio',
    'Junho',
    'Julho',
    'Agosto',
    'Setembro',
    'Outubro',
    'Novembro',
    'Dezembro',
  ];

  /// Começa no domingo, igual ao calendário brasileiro.
  static const List<String> weekdayInitials = [
    'D',
    'S',
    'T',
    'Q',
    'Q',
    'S',
    'S',
  ];

  static const List<String> weekdayNames = [
    'Segunda',
    'Terça',
    'Quarta',
    'Quinta',
    'Sexta',
    'Sábado',
    'Domingo',
  ];

  /// "2026-11-10" — usado como chave para salvar e comparar dias.
  static String dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

  static DateTime? parseDateKey(String key) => DateTime.tryParse(key);

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static String formatTime(TimeOfDay t) => '${_two(t.hour)}:${_two(t.minute)}';

  static String formatDateTimeHour(DateTime d) =>
      '${_two(d.hour)}:${_two(d.minute)}';

  static String formatShortDate(DateTime d) =>
      '${_two(d.day)}/${_two(d.month)}';

  static TimeOfDay? parseTime(String value) {
    final parts = value.trim().split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return TimeOfDay(hour: h, minute: m);
  }

  static int toMinutes(String time) {
    final t = parseTime(time);
    return t == null ? 0 : t.hour * 60 + t.minute;
  }

  /// Soma horas a um horário e volta para o formato "HH:mm" (dá a volta no relógio).
  static String addHours(String time, int hours) {
    final total = (toMinutes(time) + hours * 60) % (24 * 60);
    return '${_two(total ~/ 60)}:${_two(total % 60)}';
  }

  /// Ordena e remove horários repetidos.
  static List<String> sortTimes(Iterable<String> times) {
    final unique = times.toSet().toList();
    unique.sort((a, b) => toMinutes(a).compareTo(toMinutes(b)));
    return unique;
  }

  /// Picker de horário sempre em formato 24h.
  static Future<TimeOfDay?> pickTime(
    BuildContext context, {
    TimeOfDay? initial,
  }) {
    return showTimePicker(
      context: context,
      initialTime: initial ?? TimeOfDay.now(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
}
