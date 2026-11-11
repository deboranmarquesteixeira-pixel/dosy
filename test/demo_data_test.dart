import 'package:dosy_flutter/core/dose_schedule.dart';
import 'package:dosy_flutter/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('dados de teste mostram todos os status da legenda no mês', () async {
    SharedPreferences.setMockInitialValues({});
    final db = StorageService.instance;
    final now = DateTime(2026, 11, 11, 12, 0);
    await db.loadDemoData(now: now);

    final meds = await db.getMedications();
    final records = DoseSchedule.indexRecords(await db.getHistory());
    final statuses = <DayStatus>{};
    for (var d = 1; d <= 30; d++) {
      final day = DateTime(2026, 11, d);
      final slots = DoseSchedule.slotsForDay(
        medications: meds,
        recordsByKey: records,
        day: day,
        now: now,
      );
      statuses.add(DoseSchedule.dayStatus(slots, day, now));
    }

    expect(
      statuses,
      containsAll([
        DayStatus.allTaken,
        DayStatus.withLate,
        DayStatus.missed,
        DayStatus.pending, // hoje
        DayStatus.future,
      ]),
    );
    expect(await db.getResponsibles(), hasLength(2));
    expect(meds.any((m) => m.lowStock), isTrue);
  });
}
