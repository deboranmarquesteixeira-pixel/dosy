import 'package:dosy_flutter/core/dose_schedule.dart';
import 'package:dosy_flutter/core/validators.dart';
import 'package:dosy_flutter/main.dart';
import 'package:dosy_flutter/models/app_models.dart';
import 'package:dosy_flutter/services/ai_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Medication _med({
  String id = '1',
  String name = 'Losartana',
  List<String> times = const ['08:00', '20:00'],
  int stock = 30,
}) => Medication(
  id: id,
  name: name,
  doseValue: '50',
  unit: 'mg',
  times: times,
  frequency: Frequency.twice,
  instructions: 'Com água',
  stock: stock,
  startDate: '2026-11-01',
);

void main() {
  group('Validações', () {
    test('nome de pessoa', () {
      expect(Validators.personName(''), isNotNull);
      expect(Validators.personName('Al'), isNotNull);
      expect(Validators.personName('Maria123'), isNotNull);
      expect(Validators.personName('Maria da Silva'), isNull);
    });

    test('e-mail', () {
      expect(Validators.email('maria@'), isNotNull);
      expect(Validators.email('maria@email'), isNotNull);
      expect(Validators.email('maria@email.com'), isNull);
    });

    test('senha precisa de letra e número', () {
      expect(Validators.password('123'), isNotNull);
      expect(Validators.password('abcdef'), isNotNull);
      expect(Validators.password('123456'), isNotNull);
      expect(Validators.password('abc123'), isNull);
      expect(Validators.password('a1${'x' * 30}'), isNotNull);
    });

    test('dose e estoque', () {
      expect(Validators.dose('0'), isNotNull);
      expect(Validators.dose('99999'), isNotNull);
      expect(Validators.dose('2,5'), isNull);
      expect(Validators.stock('1000'), isNotNull);
      expect(Validators.stock('30'), isNull);
    });

    test('telefone', () {
      expect(Validators.phone('1234'), isNotNull);
      expect(Validators.phone('(11) 91234-5678'), isNull);
    });
  });

  group('Agenda', () {
    test('frequência gera os horários sozinha', () {
      expect(Frequency.generateTimes(Frequency.twice, '08:00'), [
        '08:00',
        '20:00',
      ]);
      expect(Frequency.generateTimes(Frequency.thrice, '06:00'), [
        '06:00',
        '14:00',
        '22:00',
      ]);
      expect(Frequency.generateTimes(Frequency.four, '20:00'), [
        '02:00',
        '08:00',
        '14:00',
        '20:00',
      ]);
    });

    test('status do dia', () {
      final now = DateTime(2026, 11, 10, 12, 0);
      final med = _med();
      final taken = DoseRecord(
        id: 'r1',
        medicationId: '1',
        medicationName: 'Losartana',
        dosage: '50 mg',
        date: '2026-11-09',
        scheduledTime: '08:00',
        actionTime: '08:05',
        status: DoseStatus.taken,
      );
      final records = DoseSchedule.indexRecords([taken]);

      // Ontem: uma dose tomada e outra esquecida → dia com falha.
      final yesterday = DoseSchedule.slotsForDay(
        medications: [med],
        recordsByKey: records,
        day: DateTime(2026, 11, 9),
        now: now,
      );
      expect(
        DoseSchedule.dayStatus(yesterday, DateTime(2026, 11, 9), now),
        DayStatus.missed,
      );

      // Hoje ao meio-dia: 08:00 atrasada, 20:00 pendente.
      final today = DoseSchedule.slotsForDay(
        medications: [med],
        recordsByKey: records,
        day: now,
        now: now,
      );
      expect(today.map((s) => s.state), [
        SlotState.overdue,
        SlotState.upcoming,
      ]);
      expect(DoseSchedule.dayStatus(today, now, now), DayStatus.pending);

      // Antes do cadastro do remédio não há doses.
      final before = DoseSchedule.slotsForDay(
        medications: [med],
        recordsByKey: records,
        day: DateTime(2026, 10, 30),
        now: now,
      );
      expect(
        DoseSchedule.dayStatus(before, DateTime(2026, 10, 30), now),
        DayStatus.none,
      );
    });

    test('tomar depois de 30 min conta como atraso', () {
      expect(
        DoseSchedule.statusForTakingNow('08:00', DateTime(2026, 11, 10, 8, 20)),
        DoseStatus.taken,
      );
      expect(
        DoseSchedule.statusForTakingNow('08:00', DateTime(2026, 11, 10, 9, 0)),
        DoseStatus.late,
      );
    });

    test('lê remédios salvos no formato antigo', () {
      final med = Medication.fromMap({
        'id': 'x',
        'name': 'Omeprazol',
        'dosage': '20 mg',
        'time': '07:00, 19:00',
      });
      expect(med.doseValue, '20');
      expect(med.unit, 'mg');
      expect(med.times, ['07:00', '19:00']);
    });
  });

  group('Assistente', () {
    final ai = AiService(); // sem chave → usa respostas do app e modo offline
    final now = DateTime(2026, 11, 10, 12, 0);
    final meds = [
      _med(),
      _med(id: '2', name: 'Omeprazol', times: ['07:00'], stock: 3),
    ];

    Future<AiReply> ask(String q) {
      final slots = DoseSchedule.slotsForDay(
        medications: meds,
        recordsByKey: const {},
        day: now,
        now: now,
      );
      return ai.ask(
        question: q,
        medications: meds,
        todaySlots: slots,
        recentMessages: const [],
        now: now,
      );
    }

    test('responde o que falta hoje com os dados do app', () async {
      final r = await ask('O que falta tomar hoje?');
      expect(r.source, AiSource.app);
      expect(r.text, startsWith('**Faltam 3 de 3 doses hoje'));
    });

    test('responde estoque baixo direto', () async {
      final r = await ask('Quais remédios estão acabando?');
      expect(r.text, contains('Omeprazol'));
    });

    test('horário de um remédio específico', () async {
      final r = await ask('Que horas tomo a losartana?');
      expect(
        r.text,
        startsWith('**Você toma Losartana 50 mg às 08:00 e 20:00.**'),
      );
    });

    test('pergunta direta recebe só a parte pedida (offline)', () async {
      final r = await ask('Para que serve a Metformina?');
      expect(r.source, AiSource.offline);
      expect(r.text, startsWith('**Metformina serve para'));
      expect(r.text, isNot(contains('Como tomar')));
    });

    test('emergência sempre mostra o SAMU', () async {
      final r = await ask('Minha mãe tomou demais o remédio');
      expect(r.source, AiSource.emergency);
      expect(r.text, contains('192'));
    });

    test('cartela inteira ou "passando mal" também é emergência', () async {
      final r = await ask('Tomei umacartela remedio e estou passando mal');
      expect(r.source, AiSource.emergency);
      expect(r.text, contains('192'));
      final r2 = await ask('posso engolir o comprimido inteiro?');
      expect(r2.source, isNot(AiSource.emergency));
    });

    test('corrige a grafia de um remédio cadastrado que a IA errou', () {
      expect(
        AiService.fixMedicationNames(
          '**A Losartina serve para a pressão.** Tome a losartina com água.',
          meds,
        ),
        '**A Losartana serve para a pressão.** Tome a losartana com água.',
      );
      // palavras comuns parecidas não são trocadas
      expect(
        AiService.fixMedicationNames('Lembre de tomar.', meds),
        'Lembre de tomar.',
      );
    });

    test('fala de morrer mostra CVV e SAMU', () async {
      final r = await ask('posso morrer');
      expect(r.source, AiSource.emergency);
      expect(r.text, contains('188'));
      expect(r.text, contains('192'));
    });

    test(
      '"para que serve?" sem nome usa o remédio citado antes na conversa',
      () async {
        final r = await ai.ask(
          question: 'para que serve?',
          medications: meds,
          todaySlots: const [],
          recentMessages: const [
            ChatMessage(
              text: 'Como tomar Losartana?',
              isUser: true,
              timestamp: '',
            ),
            ChatMessage(
              text: '**Tome 1 vez ao dia.**',
              isUser: false,
              timestamp: '',
            ),
          ],
          now: now,
        );
        expect(r.text, startsWith('**Losartana serve para'));
      },
    );

    test(
      '"para que serve?" sem nenhum remédio citado pergunta qual, com botões',
      () async {
        final r = await ask('para que serve?');
        expect(r.text, startsWith('**Sobre qual remédio?**'));
        expect(r.followUps, [
          'Losartana: para que serve?',
          'Omeprazol: para que serve?',
        ]);
        expect(r.text, isNot(contains('Confirme')));
      },
    );

    test('limpa formatação da IA', () {
      expect(
        AiService.cleanResponse('## Título\n- item\n\n\n\nfim'),
        'Título\n• item\n\nfim',
      );
    });
  });

  testWidgets('Primeira abertura mostra as boas-vindas', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(DosyApp());
    await tester.pumpAndSettle();
    expect(find.text('Bem-vindo ao Dosy'), findsOneWidget);
  });

  test('limites existem', () {
    expect(Limits.medNameMax, greaterThan(Limits.medNameMin));
  });
}
