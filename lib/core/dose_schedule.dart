import '../models/app_models.dart';
import 'date_helpers.dart';

/// Situação de UMA dose (um remédio em um horário de um dia).
enum SlotState { taken, late, skipped, overdue, upcoming, missed }

/// Situação do DIA inteiro, usada para pintar o calendário e montar a legenda.
enum DayStatus { allTaken, withLate, missed, pending, future, none }

class DoseSlot {
  final Medication? medication;
  final String medicationId;
  final String medicationName;
  final String dosage;
  final String date;
  final String time;
  final DoseRecord? record;
  final SlotState state;

  const DoseSlot({
    required this.medication,
    required this.medicationId,
    required this.medicationName,
    required this.dosage,
    required this.date,
    required this.time,
    required this.record,
    required this.state,
  });

  bool get isDone => state == SlotState.taken || state == SlotState.late;
  bool get isOpen => state == SlotState.overdue || state == SlotState.upcoming;
}

/// Regras de agenda. Não depende de tela: dá para testar sozinho.
class DoseSchedule {
  DoseSchedule._();

  /// Depois de quantos minutos do horário a dose conta como "com atraso".
  static const int lateToleranceMinutes = 30;

  /// Depois de quantos minutos do horário a dose de hoje aparece como "atrasada".
  static const int overdueAfterMinutes = 30;

  static Map<String, DoseRecord> indexRecords(Iterable<DoseRecord> records) => {
    for (final r in records) r.slotKey: r,
  };

  static List<DoseSlot> slotsForDay({
    required List<Medication> medications,
    required Map<String, DoseRecord> recordsByKey,
    required DateTime day,
    required DateTime now,
  }) {
    final dayKey = DateHelpers.dateKey(day);
    final today = DateHelpers.dateOnly(now);
    final target = DateHelpers.dateOnly(day);
    final nowMinutes = now.hour * 60 + now.minute;
    final slots = <DoseSlot>[];
    final usedKeys = <String>{};

    for (final med in medications) {
      final start = DateHelpers.parseDateKey(med.startDate);
      if (start != null && target.isBefore(DateHelpers.dateOnly(start))) {
        continue;
      }

      for (final time in med.times) {
        final key = DoseRecord.slotKeyOf(med.id, dayKey, time);
        final record = recordsByKey[key];
        usedKeys.add(key);

        SlotState state;
        if (record != null) {
          state = _fromRecord(record.status);
        } else if (target.isBefore(today)) {
          state = SlotState.missed;
        } else if (target.isAfter(today)) {
          state = SlotState.upcoming;
        } else {
          state = DateHelpers.toMinutes(time) + overdueAfterMinutes < nowMinutes
              ? SlotState.overdue
              : SlotState.upcoming;
        }

        slots.add(
          DoseSlot(
            medication: med,
            medicationId: med.id,
            medicationName: med.name,
            dosage: med.dosage,
            date: dayKey,
            time: time,
            record: record,
            state: state,
          ),
        );
      }
    }

    // Registros de remédios que já foram apagados continuam aparecendo no histórico.
    for (final record in recordsByKey.values) {
      if (record.date != dayKey || usedKeys.contains(record.slotKey)) continue;
      slots.add(
        DoseSlot(
          medication: null,
          medicationId: record.medicationId,
          medicationName: record.medicationName,
          dosage: record.dosage,
          date: dayKey,
          time: record.scheduledTime,
          record: record,
          state: _fromRecord(record.status),
        ),
      );
    }

    slots.sort(
      (a, b) => DateHelpers.toMinutes(
        a.time,
      ).compareTo(DateHelpers.toMinutes(b.time)),
    );
    return slots;
  }

  static DayStatus dayStatus(List<DoseSlot> slots, DateTime day, DateTime now) {
    if (slots.isEmpty) return DayStatus.none;
    final target = DateHelpers.dateOnly(day);
    final today = DateHelpers.dateOnly(now);
    if (target.isAfter(today)) return DayStatus.future;

    final hasMissed = slots.any(
      (s) => s.state == SlotState.missed || s.state == SlotState.skipped,
    );
    if (hasMissed) return DayStatus.missed;
    if (slots.any((s) => s.isOpen)) return DayStatus.pending;
    if (slots.any((s) => s.state == SlotState.late)) return DayStatus.withLate;
    return DayStatus.allTaken;
  }

  /// Decide se a dose tomada agora conta como "no horário" ou "com atraso".
  static DoseStatus statusForTakingNow(String scheduledTime, DateTime now) {
    final nowMinutes = now.hour * 60 + now.minute;
    return nowMinutes >
            DateHelpers.toMinutes(scheduledTime) + lateToleranceMinutes
        ? DoseStatus.late
        : DoseStatus.taken;
  }

  /// Porcentagem de doses tomadas (no horário ou com atraso) entre as que já deviam ter sido tomadas.
  static int adherencePercent(Iterable<DoseSlot> slots) {
    final due = slots.where((s) => s.state != SlotState.upcoming).toList();
    if (due.isEmpty) return 100;
    final done = due.where((s) => s.isDone).length;
    return (done * 100 / due.length).round();
  }

  static SlotState _fromRecord(DoseStatus status) {
    switch (status) {
      case DoseStatus.taken:
        return SlotState.taken;
      case DoseStatus.late:
        return SlotState.late;
      case DoseStatus.skipped:
        return SlotState.skipped;
    }
  }
}
