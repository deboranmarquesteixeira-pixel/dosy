import 'dart:convert';

import '../core/date_helpers.dart';
import '../core/validators.dart';
import '../models/app_models.dart';
import 'storage_engine.dart';

/// Guarda tudo no próprio aparelho (SharedPreferences).
/// É um "singleton": o app inteiro usa a mesma instância.
class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();
  factory StorageService() => instance;

  // As chaves antigas foram mantidas para não perder os dados de quem já usa o app.
  static const String _userKey = 'dosy_clean_user_v2';
  static const String _medsKey = 'dosy_clean_meds_v2';
  static const String _historyKey = 'dosy_history_v3';
  static const String _respKey = 'dosy_clean_resp_v2';
  static const String _chatKey = 'dosy_clean_chat_v2';
  static const String _loggedInKey = 'dosy_logged_in';
  static const String _onboardingKey = 'dosy_onboarding_done';

  /// Guarda o histórico só dos últimos meses para o app não ficar pesado.
  static const int _historyDaysKept = 180;

  /// Motor de gravação (padrão: SharedPreferences). Pode ser trocado nos testes
  /// ou por Hive/SQLite sem mexer nas telas.
  StorageEngine _engine = SharedPreferencesEngine();

  // ignore: use_setters_to_change_properties
  void useEngine(StorageEngine engine) => _engine = engine;

  // ---------------- Sessão ----------------

  Future<bool> isLoggedIn() async =>
      (await _engine.readBool(_loggedInKey)) ?? false;
  Future<void> setLoggedIn(bool value) async =>
      _engine.writeBool(_loggedInKey, value);

  Future<bool> isOnboardingDone() async =>
      (await _engine.readBool(_onboardingKey)) ?? false;
  Future<void> setOnboardingDone() async =>
      _engine.writeBool(_onboardingKey, true);

  // ---------------- Usuário ----------------

  Future<UserProfile> getUserProfile() async {
    final str = await _engine.readString(_userKey);
    if (str == null || str.isEmpty) return UserProfile.empty();
    try {
      return UserProfile.fromJson(str);
    } on FormatException {
      return UserProfile.empty();
    }
  }

  Future<void> saveUserProfile(UserProfile profile) async =>
      _engine.writeString(_userKey, profile.toJson());

  // ---------------- Medicamentos ----------------

  Future<List<Medication>> getMedications() =>
      _readList(_medsKey, Medication.fromMap);

  Future<void> saveMedications(List<Medication> meds) =>
      _writeList(_medsKey, meds.map((m) => m.toMap()));

  Future<void> upsertMedication(Medication med) async {
    final meds = await getMedications();
    final index = meds.indexWhere((m) => m.id == med.id);
    if (index >= 0) {
      meds[index] = med;
    } else {
      if (meds.length >= Limits.maxMedications) {
        throw StateError(
          'Limite de ${Limits.maxMedications} medicamentos atingido.',
        );
      }
      meds.add(med);
    }
    await saveMedications(meds);
  }

  Future<void> deleteMedication(String id) async {
    final meds = await getMedications();
    meds.removeWhere((m) => m.id == id);
    await saveMedications(meds);
  }

  // ---------------- Histórico de doses ----------------

  Future<List<DoseRecord>> getHistory() =>
      _readList(_historyKey, DoseRecord.fromMap);

  /// Registra uma dose. Se já existia registro para o mesmo horário, ele é substituído.
  /// Também atualiza o estoque do remédio (tirou 1 ao tomar, devolve 1 ao desfazer).
  Future<void> recordDose({
    required Medication med,
    required String date,
    required String scheduledTime,
    required DoseStatus status,
    required DateTime now,
  }) async {
    final history = await getHistory();
    final key = DoseRecord.slotKeyOf(med.id, date, scheduledTime);
    final previous = history.where((r) => r.slotKey == key).toList();
    history.removeWhere((r) => r.slotKey == key);

    history.add(
      DoseRecord(
        id: now.microsecondsSinceEpoch.toString(),
        medicationId: med.id,
        medicationName: med.name,
        dosage: med.dosage,
        date: date,
        scheduledTime: scheduledTime,
        actionTime: DateHelpers.formatDateTimeHour(now),
        status: status,
      ),
    );
    await _saveHistory(history);

    final wasTaken = previous.any((r) => r.status != DoseStatus.skipped);
    final isTaken = status != DoseStatus.skipped;
    if (wasTaken != isTaken) await _changeStock(med.id, isTaken ? -1 : 1);
  }

  Future<void> undoDose({
    required String medicationId,
    required String date,
    required String scheduledTime,
  }) async {
    final history = await getHistory();
    final key = DoseRecord.slotKeyOf(medicationId, date, scheduledTime);
    final removed = history.where((r) => r.slotKey == key).toList();
    if (removed.isEmpty) return;
    history.removeWhere((r) => r.slotKey == key);
    await _saveHistory(history);
    if (removed.any((r) => r.status != DoseStatus.skipped)) {
      await _changeStock(medicationId, 1);
    }
  }

  Future<void> _changeStock(String medId, int delta) async {
    final meds = await getMedications();
    final index = meds.indexWhere((m) => m.id == medId);
    if (index < 0) return;
    final newStock = (meds[index].stock + delta).clamp(0, Limits.stockMax);
    meds[index] = meds[index].copyWith(stock: newStock);
    await saveMedications(meds);
  }

  Future<void> _saveHistory(List<DoseRecord> history) {
    final limit = DateHelpers.dateKey(
      DateTime.now().subtract(const Duration(days: _historyDaysKept)),
    );
    final kept = history.where((r) => r.date.compareTo(limit) >= 0);
    return _writeList(_historyKey, kept.map((r) => r.toMap()));
  }

  // ---------------- Responsáveis ----------------

  Future<List<Responsible>> getResponsibles() =>
      _readList(_respKey, Responsible.fromMap);

  Future<void> saveResponsibles(List<Responsible> list) =>
      _writeList(_respKey, list.map((r) => r.toMap()));

  // ---------------- Chat ----------------

  Future<List<ChatMessage>> getChatHistory() =>
      _readList(_chatKey, ChatMessage.fromMap);

  Future<void> saveChatHistory(List<ChatMessage> messages) {
    final start = messages.length > Limits.chatHistoryMax
        ? messages.length - Limits.chatHistoryMax
        : 0;
    return _writeList(_chatKey, messages.sublist(start).map((m) => m.toMap()));
  }

  /// Grava UMA mensagem no fim do histórico (passos 2 e 7 do diagrama:
  /// a pergunta é salva antes de chamar a IA e a resposta logo depois).
  Future<void> appendChatMessage(ChatMessage message) async {
    final messages = await getChatHistory();
    messages.add(message);
    await saveChatHistory(messages);
  }

  Future<void> clearChatHistory() async => _engine.remove(_chatKey);

  // ---------------- Dados de teste ----------------

  /// Preenche o app com exemplos para testar e apresentar: 3 remédios, 2 cuidadores e
  /// histórico desde o mês passado, de forma que o calendário mostre TODOS os status
  /// da legenda (tudo tomado, com atraso, esquecido, em andamento e agendado).
  /// Substitui remédios, histórico e cuidadores atuais (a conta do usuário não muda).
  Future<void> loadDemoData({DateTime? now}) async {
    final today = DateHelpers.dateOnly(now ?? DateTime.now());
    final start = DateTime(today.year, today.month - 1, 1);
    final startKey = DateHelpers.dateKey(start);

    final losartana = Medication(
      id: 'demo-losartana',
      name: 'Losartana',
      doseValue: '50',
      unit: 'mg',
      times: const ['08:00', '20:00'],
      frequency: Frequency.twice,
      instructions: 'Tomar com um copo de água',
      stock: 40,
      startDate: startKey,
    );
    final omeprazol = Medication(
      id: 'demo-omeprazol',
      name: 'Omeprazol',
      doseValue: '20',
      unit: 'mg',
      times: const ['07:00'],
      frequency: Frequency.once,
      instructions: 'Em jejum, 30 min antes do café',
      stock: 25,
      startDate: startKey,
    );
    final sinvastatina = Medication(
      id: 'demo-sinvastatina',
      name: 'Sinvastatina',
      doseValue: '20',
      unit: 'mg',
      times: const ['21:00'],
      frequency: Frequency.once,
      instructions: 'À noite, antes de dormir',
      stock: 4, // estoque baixo de propósito, para aparecer o alerta
      startDate: startKey,
    );
    final meds = [losartana, omeprazol, sinvastatina];

    DoseRecord record(
      Medication m,
      DateTime day,
      String time,
      DoseStatus status,
      String at,
    ) => DoseRecord(
      id: '${m.id}-${DateHelpers.dateKey(day)}-$time',
      medicationId: m.id,
      medicationName: m.name,
      dosage: m.dosage,
      date: DateHelpers.dateKey(day),
      scheduledTime: time,
      actionTime: at,
      status: status,
    );

    final history = <DoseRecord>[];
    var i = 0;
    for (
      var day = start;
      day.isBefore(today);
      day = DateTime(day.year, day.month, day.day + 1), i++
    ) {
      for (final m in meds) {
        for (final time in m.times) {
          // Esquecido: a dose das 20h da Losartana não foi registrada.
          if (i % 9 == 4 && m == losartana && time == '20:00') continue;
          // Esquecido: a pessoa marcou "não vou tomar" no Omeprazol.
          if (i % 11 == 7 && m == omeprazol) {
            history.add(record(m, day, time, DoseStatus.skipped, '07:10'));
            continue;
          }
          // Com atraso: Losartana das 8h tomada às 9h10.
          if (i % 4 == 2 && m == losartana && time == '08:00') {
            history.add(record(m, day, time, DoseStatus.late, '09:10'));
            continue;
          }
          history.add(
            record(
              m,
              day,
              time,
              DoseStatus.taken,
              DateHelpers.addHours(time, 0),
            ),
          );
        }
      }
    }
    // Hoje: Omeprazol no horário, Losartana das 8h com atraso e o resto pendente
    // (o dia aparece como "em andamento" no calendário).
    history.add(record(omeprazol, today, '07:00', DoseStatus.taken, '07:03'));
    history.add(record(losartana, today, '08:00', DoseStatus.late, '09:10'));

    await saveMedications(meds);
    await _saveHistory(history);
    await saveResponsibles(const [
      Responsible(
        id: 'demo-ana',
        name: 'Ana Souza',
        relation: 'Filho(a)',
        phone: '(11) 98765-4321',
        email: 'ana.souza@email.com',
      ),
      Responsible(
        id: 'demo-carlos',
        name: 'Carlos Lima',
        relation: 'Cuidador(a)',
        phone: '(11) 91234-5678',
        receiveAlerts: false,
      ),
    ]);
  }

  static const String _demoKey = 'dosy_demo_loaded';

  /// Carrega os exemplos só uma vez e só se não houver remédios nem histórico.
  Future<void> loadDemoDataIfEmpty() async {
    if ((await _engine.readBool(_demoKey)) ?? false) return;
    if ((await getMedications()).isNotEmpty ||
        (await getHistory()).isNotEmpty) {
      return;
    }
    await loadDemoData();
    await _engine.writeBool(_demoKey, true);
  }

  // ---------------- Auxiliares ----------------

  Future<List<T>> _readList<T>(
    String key,
    T Function(Map<String, dynamic>) fromMap,
  ) async {
    final str = await _engine.readString(key);
    if (str == null || str.isEmpty) return [];
    try {
      final decoded = jsonDecode(str) as List<dynamic>;
      return decoded.whereType<Map<String, dynamic>>().map(fromMap).toList();
    } on FormatException {
      return []; // Dado corrompido: começa vazio em vez de travar o app.
    }
  }

  Future<void> _writeList(
    String key,
    Iterable<Map<String, dynamic>> items,
  ) async => _engine.writeString(key, jsonEncode(items.toList()));
}
