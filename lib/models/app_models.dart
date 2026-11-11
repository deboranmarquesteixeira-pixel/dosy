import 'dart:convert';

import '../core/date_helpers.dart';

// ---------------------------------------------------------------------------
// Usuário
// ---------------------------------------------------------------------------

class UserProfile {
  String name;
  String email;
  String phone;
  String role;

  /// A senha nunca é guardada em texto puro: guardamos só o "hash" (impressão digital).
  String passwordHash;
  bool notificationsEnabled;
  bool soundEnabled;
  bool vibrationEnabled;
  bool largeFont;

  UserProfile({
    required this.name,
    required this.email,
    this.phone = '',
    this.role = 'Paciente',
    this.passwordHash = '',
    this.notificationsEnabled = true,
    this.soundEnabled = true,
    this.vibrationEnabled = true,
    this.largeFont = false,
  });

  /// Senha da versão antiga do app (texto puro). Só é lida para migrar e nunca é salva de novo.
  String legacyPassword = '';

  bool get exists => email.isNotEmpty;

  String get firstName =>
      name.trim().isEmpty ? '' : name.trim().split(' ').first;

  Map<String, dynamic> toMap() => {
    'name': name,
    'email': email,
    'phone': phone,
    'role': role,
    'passwordHash': passwordHash,
    'notificationsEnabled': notificationsEnabled,
    'soundEnabled': soundEnabled,
    'vibrationEnabled': vibrationEnabled,
    'largeFont': largeFont,
  };

  factory UserProfile.fromMap(Map<String, dynamic> map) => UserProfile(
    name: map['name'] as String? ?? '',
    email: map['email'] as String? ?? '',
    phone: map['phone'] as String? ?? '',
    role: map['role'] as String? ?? 'Paciente',
    passwordHash: map['passwordHash'] as String? ?? '',
    notificationsEnabled: map['notificationsEnabled'] as bool? ?? true,
    soundEnabled: map['soundEnabled'] as bool? ?? true,
    vibrationEnabled: map['vibrationEnabled'] as bool? ?? true,
    largeFont: map['largeFont'] as bool? ?? false,
  )..legacyPassword = map['password'] as String? ?? '';

  String toJson() => jsonEncode(toMap());

  factory UserProfile.fromJson(String source) =>
      UserProfile.fromMap(jsonDecode(source) as Map<String, dynamic>);

  static UserProfile empty() => UserProfile(name: '', email: '');
}

// ---------------------------------------------------------------------------
// Medicamento
// ---------------------------------------------------------------------------

class Frequency {
  Frequency._();

  static const String once = '1x ao dia';
  static const String twice = '2x ao dia (12 em 12h)';
  static const String thrice = '3x ao dia (8 em 8h)';
  static const String four = '4x ao dia (6 em 6h)';
  static const String custom = 'Horários personalizados';

  static const List<String> all = [once, twice, thrice, four, custom];

  /// Gera os horários automaticamente a partir do primeiro horário.
  static List<String> generateTimes(String frequency, String firstTime) {
    switch (frequency) {
      case twice:
        return DateHelpers.sortTimes([
          firstTime,
          DateHelpers.addHours(firstTime, 12),
        ]);
      case thrice:
        return DateHelpers.sortTimes(
          [0, 8, 16].map((h) => DateHelpers.addHours(firstTime, h)),
        );
      case four:
        return DateHelpers.sortTimes(
          [0, 6, 12, 18].map((h) => DateHelpers.addHours(firstTime, h)),
        );
      default:
        return [firstTime];
    }
  }
}

class DoseUnits {
  DoseUnits._();
  static const List<String> all = ['mg', 'ml', 'comp.', 'gotas', 'cáps.', 'UI'];
}

class Medication {
  final String id;
  final String name;
  final String doseValue;
  final String unit;
  final List<String> times;
  final String frequency;
  final String instructions;
  final int stock;

  /// Dia em que o remédio foi cadastrado (o calendário não cobra doses antes disso).
  final String startDate;

  const Medication({
    required this.id,
    required this.name,
    required this.doseValue,
    required this.unit,
    required this.times,
    required this.frequency,
    required this.instructions,
    required this.stock,
    required this.startDate,
  });

  String get dosage => '$doseValue $unit';
  String get timesLabel => times.join(' • ');
  bool get lowStock => stock <= 5;

  Medication copyWith({int? stock}) => Medication(
    id: id,
    name: name,
    doseValue: doseValue,
    unit: unit,
    times: times,
    frequency: frequency,
    instructions: instructions,
    stock: stock ?? this.stock,
    startDate: startDate,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'doseValue': doseValue,
    'unit': unit,
    'times': times,
    'frequency': frequency,
    'instructions': instructions,
    'stock': stock,
    'startDate': startDate,
  };

  /// Também lê o formato antigo (campo "dosage" e "time" em texto) para não perder dados.
  factory Medication.fromMap(Map<String, dynamic> map) {
    var doseValue = map['doseValue'] as String? ?? '';
    var unit = map['unit'] as String? ?? '';
    if (doseValue.isEmpty && map['dosage'] is String) {
      final parts = (map['dosage'] as String).trim().split(' ');
      doseValue = parts.first;
      unit = parts.length > 1 ? parts.sublist(1).join(' ') : 'mg';
    }

    List<String> times;
    if (map['times'] is List) {
      times = (map['times'] as List).map((e) => e.toString()).toList();
    } else {
      times = (map['time'] as String? ?? '08:00')
          .split(',')
          .map((t) => t.trim())
          .where((t) => DateHelpers.parseTime(t) != null)
          .toList();
    }
    if (times.isEmpty) times = ['08:00'];

    return Medication(
      id:
          map['id'] as String? ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      name: map['name'] as String? ?? '',
      doseValue: doseValue,
      unit: unit.isEmpty ? 'mg' : unit,
      times: DateHelpers.sortTimes(times),
      frequency: map['frequency'] as String? ?? Frequency.once,
      instructions: map['instructions'] as String? ?? '',
      stock: (map['stock'] as num?)?.toInt() ?? 30,
      startDate:
          map['startDate'] as String? ?? DateHelpers.dateKey(DateTime.now()),
    );
  }
}

// ---------------------------------------------------------------------------
// Histórico de doses
// ---------------------------------------------------------------------------

/// Status que o usuário registra.
enum DoseStatus {
  taken('Tomado'),
  late('Tomado com atraso'),
  skipped('Não tomado');

  const DoseStatus(this.label);
  final String label;

  static DoseStatus fromName(String? name) => DoseStatus.values.firstWhere(
    (s) => s.name == name,
    orElse: () => DoseStatus.taken,
  );
}

class DoseRecord {
  final String id;
  final String medicationId;
  final String medicationName;
  final String dosage;
  final String date; // yyyy-MM-dd
  final String scheduledTime; // HH:mm
  final String actionTime; // HH:mm
  final DoseStatus status;

  const DoseRecord({
    required this.id,
    required this.medicationId,
    required this.medicationName,
    required this.dosage,
    required this.date,
    required this.scheduledTime,
    required this.actionTime,
    required this.status,
  });

  /// Chave única de uma dose: remédio + dia + horário.
  String get slotKey => slotKeyOf(medicationId, date, scheduledTime);

  static String slotKeyOf(String medId, String date, String time) =>
      '$medId|$date|$time';

  Map<String, dynamic> toMap() => {
    'id': id,
    'medicationId': medicationId,
    'medicationName': medicationName,
    'dosage': dosage,
    'date': date,
    'scheduledTime': scheduledTime,
    'actionTime': actionTime,
    'status': status.name,
  };

  factory DoseRecord.fromMap(Map<String, dynamic> map) => DoseRecord(
    id: map['id'] as String? ?? '',
    medicationId: map['medicationId'] as String? ?? '',
    medicationName: map['medicationName'] as String? ?? '',
    dosage: map['dosage'] as String? ?? '',
    date: map['date'] as String? ?? '',
    scheduledTime: map['scheduledTime'] as String? ?? '',
    actionTime: map['actionTime'] as String? ?? '',
    status: DoseStatus.fromName(map['status'] as String?),
  );
}

// ---------------------------------------------------------------------------
// Cuidadores / responsáveis
// ---------------------------------------------------------------------------

class Responsible {
  final String id;
  final String name;
  final String relation;
  final String phone;
  final String email;
  final bool receiveAlerts;

  const Responsible({
    required this.id,
    required this.name,
    required this.relation,
    required this.phone,
    this.email = '',
    this.receiveAlerts = true,
  });

  Responsible copyWith({bool? receiveAlerts}) => Responsible(
    id: id,
    name: name,
    relation: relation,
    phone: phone,
    email: email,
    receiveAlerts: receiveAlerts ?? this.receiveAlerts,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'relation': relation,
    'phone': phone,
    'email': email,
    'receiveAlerts': receiveAlerts,
  };

  factory Responsible.fromMap(Map<String, dynamic> map) => Responsible(
    id: map['id'] as String? ?? '',
    name: map['name'] as String? ?? '',
    relation: map['relation'] as String? ?? '',
    phone: map['phone'] as String? ?? '',
    email: map['email'] as String? ?? '',
    receiveAlerts: map['receiveAlerts'] as bool? ?? true,
  );
}

// ---------------------------------------------------------------------------
// Chat da IA
// ---------------------------------------------------------------------------

class ChatMessage {
  final String text;
  final bool isUser;
  final String timestamp;

  const ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() => {
    'text': text,
    'isUser': isUser,
    'timestamp': timestamp,
  };

  factory ChatMessage.fromMap(Map<String, dynamic> map) => ChatMessage(
    text: map['text'] as String? ?? '',
    isUser: map['isUser'] as bool? ?? false,
    timestamp: map['timestamp'] as String? ?? '',
  );
}
