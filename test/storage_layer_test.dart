// Testes da CAMADA 2 do diagrama (StorageService + Motor Selecionado).
import 'package:dosy_flutter/models/app_models.dart';
import 'package:dosy_flutter/services/storage_engine.dart';
import 'package:dosy_flutter/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Motor "de mentira" que guarda tudo na memória.
/// Mostra que o StorageService funciona com QUALQUER motor (SharedPreferences, Hive, SQLite...).
class MemoryEngine implements StorageEngine {
  final Map<String, Object> data = {};

  @override
  Future<String?> readString(String key) async => data[key] as String?;
  @override
  Future<void> writeString(String key, String value) async => data[key] = value;
  @override
  Future<bool?> readBool(String key) async => data[key] as bool?;
  @override
  Future<void> writeBool(String key, bool value) async => data[key] = value;
  @override
  Future<void> remove(String key) async => data.remove(key);
}

void main() {
  late MemoryEngine engine;
  final storage = StorageService.instance;

  setUp(() {
    engine = MemoryEngine();
    storage.useEngine(engine);
  });

  test('passos 2 e 7: pergunta e resposta ficam salvas, em ordem', () async {
    await storage.appendChatMessage(
      const ChatMessage(
        text: 'Para que serve?',
        isUser: true,
        timestamp: '10:00',
      ),
    );
    await storage.appendChatMessage(
      const ChatMessage(
        text: '**Pressão alta.**',
        isUser: false,
        timestamp: '10:00',
      ),
    );

    final history = await storage.getChatHistory();
    expect(history.map((m) => m.isUser), [true, false]);
    expect(engine.data.keys, contains('dosy_clean_chat_v2'));
  });

  test('o chat guarda no máximo 60 mensagens (as mais novas)', () async {
    for (var i = 0; i < 70; i++) {
      await storage.appendChatMessage(
        ChatMessage(text: 'msg $i', isUser: i.isEven, timestamp: ''),
      );
    }
    final history = await storage.getChatHistory();
    expect(history, hasLength(60));
    expect(history.last.text, 'msg 69');
  });

  test('dado corrompido não trava o app: volta lista vazia', () async {
    engine.data['dosy_clean_meds_v2'] = '{isso não é json';
    expect(await storage.getMedications(), isEmpty);
  });

  test('tomar uma dose grava no histórico e tira 1 do estoque', () async {
    const med = Medication(
      id: 'm1',
      name: 'Losartana',
      doseValue: '50',
      unit: 'mg',
      times: ['08:00'],
      frequency: Frequency.once,
      instructions: '',
      stock: 10,
      startDate: '2026-11-01',
    );
    await storage.saveMedications([med]);
    await storage.recordDose(
      med: med,
      date: '2026-11-11',
      scheduledTime: '08:00',
      status: DoseStatus.taken,
      now: DateTime(2026, 11, 11, 8, 5),
    );
    expect((await storage.getMedications()).single.stock, 9);
    expect((await storage.getHistory()).single.status, DoseStatus.taken);
  });
}
