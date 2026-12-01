import 'dart:async';

import 'package:http/http.dart' as http;

import '../core/date_helpers.dart';
import '../core/dose_schedule.dart';
import '../models/app_models.dart';
import 'api/api_config.dart';
import 'api/api_service.dart';
import 'api/chat_response_parser.dart';

/// Resposta do assistente + de onde ela veio (para mostrar um selo na tela).
class AiReply {
  final String text;
  final AiSource source;
  final List<String> followUps;
  const AiReply(this.text, this.source, {this.followUps = const []});
}

enum AiSource { app, online, local, offline, emergency }

/// Assistente de bulas.
///
/// Ordem de decisão (do mais rápido/seguro para o mais caro):
/// 1. Emergência (overdose, intoxicação) → resposta fixa com telefones, sem IA.
/// 2. Perguntas sobre os dados do próprio app (o que falta hoje, estoque, lista) → resposta
///    calculada na hora, sempre correta.
/// 3. Pergunta sobre remédio → IA online com regras de resposta curta e direta:
///    via ApiService (camada 3): Claude (pago, opcional), Groq/OpenAI ou Gemini (grátis).
/// 4. Sem internet / sem chave → resumo offline das bulas mais comuns.
///
/// Modo Contingência (arquitetura híbrida): no passo 3, em vez da nuvem, a pergunta vai
/// para a IA local (Ollama / LM Studio). Se ela não responder, cai no passo 4 (resposta
/// simulada do modo offline). Emergência e dados do app continuam iguais.
class AiService {
  AiService({http.Client? client, ApiKeys keys = ApiKeys.fromEnvironment})
    : _api = ApiService(client: client, keys: keys);

  /// CAMADA 3 — quem fala com a internet. O AiService só decide O QUE perguntar.
  final ApiService _api;

  static const String disclaimer =
      'Confirme sempre com seu médico ou farmacêutico.';

  bool get isOnlineAvailable => _api.hasAnyKey;

  /// Nome que aparece no topo do chat.
  String get providerLabel => _api.label;

  Future<AiReply> ask({
    required String question,
    required List<Medication> medications,
    required List<DoseSlot> todaySlots,
    required List<ChatMessage> recentMessages,
    bool contingencia = false,
    DateTime? now,
  }) async {
    final when = now ?? DateTime.now();

    final emergency = _emergencyAnswer(_normalize(question));
    if (emergency != null) return AiReply(emergency, AiSource.emergency);

    // "Oi", "obrigada", "tchau": responde na hora, com simpatia (funciona até sem internet).
    final smallTalk = smallTalkAnswer(question);
    if (smallTalk != null) {
      return AiReply(
        smallTalk,
        AiSource.app,
        followUps: starterQuestions(medications, todaySlots).take(3).toList(),
      );
    }

    // Pergunta sem o nome do remédio ("para que serve?", "posso tomar com café?"):
    // usa o último remédio citado na conversa; se não houver, pergunta qual é com botões.
    if (_medNameIn(question, medications) == null &&
        _isMedQuestion(_normalize(question)) &&
        !_mentionsUnknownDrug(_normalize(question))) {
      final fromChat = _lastMedInChat(recentMessages, medications);
      final base = _withoutQuestionMark(question);
      if (fromChat != null) {
        question = '$fromChat: $base?';
      } else if (medications.isNotEmpty) {
        return AiReply(
          '**Sobre qual remédio?** Toque em um nome abaixo.',
          AiSource.app,
          followUps: medications
              .take(4)
              .map((m) => '${m.name}: $base?')
              .toList(),
        );
      } else {
        return const AiReply(
          '**Qual é o nome do remédio?**\n• Ex: "Para que serve a Losartana?"',
          AiSource.app,
        );
      }
    }

    final q = _normalize(question);
    final followUps = suggestFollowUps(question, medications);

    final local = _appDataAnswer(q, medications, todaySlots, when);
    if (local != null) {
      return AiReply(local, AiSource.app, followUps: followUps);
    }

    // Modo Contingência: IA local primeiro; se não houver, resposta simulada (offline).
    if (contingencia) {
      final localAi = await _askLocal(
        question,
        medications,
        todaySlots,
        recentMessages,
        when,
      );
      if (localAi != null) {
        return AiReply(
          '${fixMedicationNames(localAi, medications)}\n\n_Modo Contingência: respondido pela IA local (${ApiEndpoints.localModel})._',
          AiSource.local,
          followUps: followUps,
        );
      }
      return AiReply(
        '${_offlineAnswer(q, question)}\n\n_Modo Contingência: a IA local não está ligada, resposta simulada do modo offline._',
        AiSource.offline,
        followUps: followUps,
      );
    }

    if (isOnlineAvailable) {
      final online = await _askOnline(
        question,
        medications,
        todaySlots,
        recentMessages,
        when,
      );
      if (online != null) {
        return AiReply(
          fixMedicationNames(online, medications),
          AiSource.online,
          followUps: followUps,
        );
      }
    }

    return AiReply(
      _offlineAnswer(q, question),
      AiSource.offline,
      followUps: followUps,
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Emergência
  // ---------------------------------------------------------------------------

  static const List<String> _emergencyTerms = [
    'overdose',
    'intoxic',
    'envenen',
    'tomei demais',
    'tomei muito',
    'tomei varios',
    'tomei a caixa',
    'tomou demais',
    'tomou muito',
    'tomou varios',
    'tomou a caixa',
    'tomamos demais',
    'tomei todos',
    'tomei todas',
    'tomou todos',
    'tomou todas',
    'cartela',
    'caixa inteira',
    'vidro inteiro',
    'remedio a mais',
    'dose a mais',
    'dose dupla sem querer',
    'passando mal',
    'passou mal',
    'muito mal',
    'engoliu',
    'crianca tomou',
    'desmaio',
    'desmaiou',
    'falta de ar',
    'nao consigo respirar',
    'convuls',
    'alergia forte',
    'inchaco na boca',
    'dor no peito',
  ];

  /// Sinais de sofrimento emocional ou risco de vida: sempre mostra quem pode ajudar.
  static const List<String> _distressTerms = [
    'morrer',
    'morte',
    'suicid',
    'me matar',
    'se matar',
    'tirar minha vida',
    'tirar a vida',
    'nao quero viver',
    'acabar com tudo',
    'acabar com a vida',
    'me machucar',
    'tomar todos',
    'tomar tudo de uma vez',
  ];

  String? _emergencyAnswer(String q) {
    if (_distressTerms.any(q.contains)) {
      return '**Você não está sozinho(a). Fale com alguém agora.**\n'
          '• CVV (apoio emocional, 24h, grátis): ligue **188**\n'
          '• Se houver risco imediato ou se tomou remédio demais: SAMU **192**\n'
          '• Chame um familiar ou cuidador para ficar com você.\n'
          '• Se a dúvida é sobre um efeito do remédio, me diga o nome dele.';
    }
    if (!_emergencyTerms.any(q.contains)) return null;
    return '**Isso pode ser uma emergência. Procure ajuda agora.**\n'
        '• SAMU: ligue **192**\n'
        '• Disque-Intoxicação (Anvisa): **0800 722 6001**\n'
        '• Tenha a caixa do remédio em mãos para informar o nome e a quantidade.\n'
        '• Não provoque vômito sem orientação.';
  }

  // ---------------------------------------------------------------------------
  // 2. Respostas com os dados do app (instantâneas)
  // ---------------------------------------------------------------------------

  String? _appDataAnswer(
    String q,
    List<Medication> meds,
    List<DoseSlot> today,
    DateTime now,
  ) {
    // "Que horas eu tomo a Losartana?" → horário cadastrado daquele remédio.
    final mentioned = meds
        .where((m) => q.contains(_normalize(m.name.split(' ').first)))
        .firstOrNull;
    if (mentioned != null &&
        _hasAny(q, [
          'que horas',
          'qual horario',
          'quando tomo',
          'quando devo tomar',
          'meu horario',
        ])) {
      final times = mentioned.times;
      final when = times.length == 1
          ? 'às ${times.first}'
          : 'às ${times.sublist(0, times.length - 1).join(', ')} e ${times.last}';
      return '**Você toma ${mentioned.name} ${mentioned.dosage} $when.**\n'
          '• Frequência: ${mentioned.frequency}.\n'
          '• Instruções: ${mentioned.instructions}.';
    }

    final asksToday = _hasAny(q, [
      'falta tomar',
      'o que tomar hoje',
      'tomar hoje',
      'doses de hoje',
      'resumo do dia',
      'resumo de hoje',
      'ja tomei',
    ]);
    final asksNext = _hasAny(q, [
      'proxima dose',
      'proximo remedio',
      'proximo horario',
      'qual a proxima',
      'que horas tomo',
    ]);
    final asksList = _hasAny(q, [
      'meus remedios',
      'minha lista',
      'quais remedios',
      'remedios cadastrados',
      'o que eu tomo',
      'quais eu tomo',
    ]);
    final asksStock = _hasAny(q, [
      'estoque',
      'acabando',
      'comprar',
      'quantos comprimidos',
      'quanto tenho',
    ]);

    if (!asksToday && !asksNext && !asksList && !asksStock) return null;

    if (meds.isEmpty) {
      return '**Você ainda não tem remédios cadastrados.**\n'
          '• Toque em **Remédios** na barra de baixo e depois em **Novo Medicamento**.';
    }

    if (asksStock) {
      final low = meds.where((m) => m.lowStock).toList();
      final lines = meds.map(
        (m) =>
            '• ${m.name}: **${m.stock}** ${m.stock == 1 ? 'unidade' : 'unidades'}${m.lowStock ? ' ⚠️' : ''}',
      );
      final head = low.isEmpty
          ? '**Seu estoque está ok.**'
          : '**${low.length == 1 ? '1 remédio está acabando' : '${low.length} remédios estão acabando'}: ${low.map((m) => m.name).join(', ')}.**';
      return '$head\n${lines.join('\n')}';
    }

    if (asksList) {
      final lines = meds.map(
        (m) => '• **${m.name}** ${m.dosage} — ${m.timesLabel}',
      );
      return '**Você tem ${meds.length} ${meds.length == 1 ? 'remédio cadastrado' : 'remédios cadastrados'}:**\n${lines.join('\n')}';
    }

    final open = today.where((s) => s.isOpen).toList();
    final next = open.where((s) => s.state == SlotState.upcoming).firstOrNull;

    if (asksNext && !asksToday) {
      if (next == null) {
        return open.isEmpty
            ? '**Você já registrou todas as doses de hoje.** 🎉'
            : '**Não há próximas doses hoje, mas ${open.length} ${open.length == 1 ? 'está atrasada' : 'estão atrasadas'}:**\n'
                  '${open.map((s) => '• ${s.medicationName} ${s.dosage} — era às ${s.time}').join('\n')}';
      }
      return '**Próxima dose: ${next.medicationName} ${next.dosage} às ${next.time}.**';
    }

    final done = today.where((s) => s.isDone).length;
    if (today.isEmpty) return '**Nenhuma dose agendada para hoje.**';
    if (open.isEmpty) {
      return '**Tudo certo: você registrou as $done doses de hoje.** 🎉';
    }

    final lines = open.map((s) {
      final tag = s.state == SlotState.overdue ? ' (atrasada)' : '';
      return '• ${s.time} — ${s.medicationName} ${s.dosage}$tag';
    });
    return '**Faltam ${open.length} de ${today.length} doses hoje:**\n${lines.join('\n')}\n'
        'Marque como tomada na tela **Início**.';
  }

  // ---------------------------------------------------------------------------
  // 3. IA online
  // ---------------------------------------------------------------------------

  String _systemPrompt(
    List<Medication> meds,
    List<DoseSlot> today,
    DateTime now,
  ) {
    final medsText = meds.isEmpty
        ? 'nenhum'
        : meds
              .map(
                (m) =>
                    '${m.name} ${m.dosage} às ${m.timesLabel} (${m.instructions})',
              )
              .join('; ');
    final todayText = today.isEmpty
        ? 'nenhuma dose hoje'
        : today
              .map(
                (s) => '${s.time} ${s.medicationName}: ${_slotLabel(s.state)}',
              )
              .join('; ');

    return '''
Você é o assistente de remédios do app Dosy. Quem usa são idosos (muitos enxergam pouco) e seus cuidadores, no Brasil.

JEITO DE CONVERSAR:
- Seja simpático e natural, como uma pessoa atenciosa conversando com um avô ou uma avó.
- Se a pessoa cumprimentar ("oi", "bom dia") ou agradecer, responda de volta com carinho em 1 frase e pergunte como pode ajudar com os remédios.
- A pessoa pode escrever com erros de digitação, sem acento ou abreviado ("loratadinaa", "pq", "vc"). Entenda pelo sentido: se o nome parecer um remédio conhecido, assuma o mais provável e diga qual entendeu (ex: "**Entendi Loratadina.** ...").
- Se a pessoa escrever só o nome de um remédio, explique para que ele serve.
- Perguntas curtas como "pq?", "e aí?", "e o outro?" continuam a conversa anterior: use as mensagens anteriores para responder.
- Se o assunto não for saúde ou remédios, explique com gentileza que você é o assistente de remédios do Dosy e por isso ajuda só com saúde e medicamentos.

REGRAS DE RESPOSTA (obrigatórias):
1. A PRIMEIRA linha responde de forma direta, em negrito com **asteriscos duplos**. Ex: "**Sim, pode tomar com comida.**" ou "**A Losartana serve para controlar a pressão alta.**"
2. Depois, se precisar, no máximo 4 tópicos curtos começando com "• ". Só inclua o que ajuda a responder.
3. Máximo de 80 palavras no total. Português simples e frases curtas. Sem termos técnicos sem explicar.
4. NÃO repita a pergunta, NÃO use títulos (#), NÃO escreva avisos de "consulte o médico" (o app já adiciona).
5. Nunca invente nem mude dose. Se perguntarem quanto tomar, use a dose cadastrada pelo usuário; se não houver, diga para seguir a receita.
6. Só peça o nome do remédio se for impossível adivinhar qual é. Nesse caso, peça com gentileza, em 1 linha.
7. Se houver sinal de emergência, mande ligar 192 (SAMU).

DADOS DO USUÁRIO:
- Agora: ${DateHelpers.weekdayNames[now.weekday - 1]}, ${DateHelpers.formatShortDate(now)} às ${DateHelpers.formatDateTimeHour(now)}
- Remédios cadastrados: $medsText
- Doses de hoje: $todayText
''';
  }

  /// Passos 3 a 6 do diagrama: envia ao ApiService e recebe o ChatMessage já interpretado.
  Future<String?> _askOnline(
    String question,
    List<Medication> meds,
    List<DoseSlot> today,
    List<ChatMessage> recent,
    DateTime now,
  ) async {
    final result = await _api.send(
      systemPrompt: _systemPrompt(meds, today, now),
      conversation: [
        ...recent,
        ChatMessage(text: question, isUser: true, timestamp: ''),
      ],
    );
    if (result.ok) return _withDisclaimer(result.message!.text);
    switch (result.failure) {
      case ApiFailure.rateLimited:
        return '**O assistente atingiu o limite grátis por agora.**\n• Tente de novo em alguns minutos.';
      case ApiFailure.refused:
        return '**Não consigo responder essa pergunta.**\n• Procure seu médico ou farmacêutico.';
      default:
        return null; // sem chave, sem internet ou erro: cai no modo offline
    }
  }

  /// Modo Contingência: mesma pergunta, mesmo prompt e mesma conversa, mas para a IA local.
  /// Prompt curto para a IA local (~220 pedaços de palavra, contra ~790 do da
  /// nuvem). No processador, ler o prompt longo levava uns 15 s; o curto, 5 s
  /// na primeira vez e quase nada nas seguintes, porque o Ollama guarda a leitura
  /// do começo do prompt. Por isso as regras vêm antes e os dados do dia no fim.
  static String localSystemPrompt(List<Medication> meds, List<DoseSlot> today) {
    final medsText = meds.isEmpty
        ? 'nenhum'
        : meds
              .map((m) => '${m.name} ${m.dosage} às ${m.times.join(' e ')}')
              .join('; ');
    final open = today
        .where(
          (s) => s.state == SlotState.overdue || s.state == SlotState.upcoming,
        )
        .map((s) => '${s.medicationName} ${s.time}')
        .toList();
    return 'Você é o assistente de remédios do app Dosy, para idosos no Brasil. '
        'Seja gentil e use português simples.\n'
        'Regras: responda bem curto. Primeira linha direta em **negrito**; '
        'depois no máximo 2 tópicos curtos com "• "; até 40 palavras no '
        'total; nunca invente dose; se for '
        'emergência, mande ligar 192.\n'
        'Remédios: $medsText.\n'
        'Hoje faltam: ${open.isEmpty ? 'nada' : open.join('; ')}.';
  }

  /// Carrega a IA local na memória quando a pessoa liga o Modo Contingência,
  /// para a primeira pergunta não esperar o modelo carregar (~10 s).
  Future<void> warmUpLocal(List<Medication> meds, List<DoseSlot> today) =>
      _api.warmUpLocal(localSystemPrompt(meds, today));

  Future<String?> _askLocal(
    String question,
    List<Medication> meds,
    List<DoseSlot> today,
    List<ChatMessage> recent,
    DateTime now,
  ) async {
    // Só a última troca (pergunta + resposta): cada palavra a mais leva tempo
    // para o processador ler, e o modelo pequeno se confunde com conversa longa.
    final lastTurn = recent.length > 2
        ? recent.sublist(recent.length - 2)
        : recent;
    final result = await _api.sendLocal(
      systemPrompt: localSystemPrompt(meds, today),
      conversation: [
        // envia a resposta como a IA escreveu, sem as notas que o app
        // acrescenta: assim o Ollama reaproveita o que já leu
        for (final m in lastTurn)
          m.isUser
              ? m
              : ChatMessage(
                  text: withoutAppNotes(m.text),
                  isUser: false,
                  timestamp: m.timestamp,
                ),
        ChatMessage(text: question, isUser: true, timestamp: ''),
      ],
    );
    if (!result.ok) return null;
    // o app já põe o aviso "Confirme sempre...": tira se a IA repetir
    final text = result.message!.text
        .split('\n')
        .where((l) => !l.toLowerCase().contains('confirme sempre'))
        .join('\n');
    return _withDisclaimer(trimUnfinished(text));
  }

  /// Tira as linhas em itálico que o app acrescenta às respostas
  /// ("_Confirme sempre..._", "_Modo Contingência..._").
  static String withoutAppNotes(String text) => text
      .split('\n')
      .where((l) => !l.trimLeft().startsWith('_'))
      .join('\n')
      .trimRight();

  /// Se a IA local bater no limite de tamanho (num_predict), a última frase pode
  /// ficar cortada no meio. Nesse caso, tira essa última linha incompleta.
  static String trimUnfinished(String text) {
    final t = text.trimRight();
    if (t.isEmpty || RegExp(r'[.!?*)]$').hasMatch(t)) return t;
    final cut = t.lastIndexOf('\n');
    return cut > 0 ? t.substring(0, cut).trimRight() : t;
  }

  /// A IA às vezes erra a grafia de um remédio que a pessoa cadastrou ("Losartina" em vez
  /// de "Losartana"). Para um idoso isso confunde, então o app corrige: uma palavra a no
  /// máximo 2 letras de diferença de um remédio cadastrado (e com a mesma inicial) vira o
  /// nome certo.
  static String fixMedicationNames(String text, List<Medication> meds) {
    final names = meds
        .map((m) => m.name.split(' ').first)
        .where((n) => n.length >= 5)
        .toSet();
    if (names.isEmpty) return text;
    return text.replaceAllMapped(RegExp(r'[A-Za-zÀ-ÿ]{5,}'), (match) {
      final word = match[0]!;
      for (final name in names) {
        final w = word.toLowerCase();
        final n = name.toLowerCase();
        if (w == n || w[0] != n[0]) continue;
        if ((w.length - n.length).abs() <= 2 && _editDistance(w, n) <= 2) {
          return word[0] == word[0].toUpperCase()
              ? name[0].toUpperCase() + name.substring(1)
              : name.toLowerCase();
        }
      }
      return word;
    });
  }

  static int _editDistance(String a, String b) {
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        cur[j] = [
          prev[j] + 1,
          cur[j - 1] + 1,
          prev[j - 1] + cost,
        ].reduce((x, y) => x < y ? x : y);
      }
      prev = cur;
    }
    return prev[b.length];
  }

  /// O aviso "confirme com seu médico" só vai em respostas com orientação (tópicos),
  /// não em perguntas de volta como "qual é o remédio?".
  static String _withDisclaimer(String text) =>
      text.contains('•') ? '$text\n\n_${disclaimer}_' : text;

  static const List<String> _medQuestionTerms = [
    'serve',
    'como tomar',
    'como tomo',
    'como devo',
    'efeito',
    'colateral',
    'reacao',
    'posso tomar',
    'pode tomar',
    'contraindic',
    'bula',
    'faz mal',
    'interacao',
    'interage',
    'com alcool',
    'em jejum',
    'com comida',
    'com cafe',
    'gravida',
    'quanto tempo',
  ];

  static bool _isMedQuestion(String q) => _medQuestionTerms.any(q.contains);

  /// Palavras comuns em perguntas sobre remédio (não são nome de remédio).
  static const Set<String> _commonWords = {
    'para',
    'serve',
    'como',
    'tomar',
    'tomo',
    'devo',
    'posso',
    'pode',
    'esse',
    'essa',
    'este',
    'esta',
    'isso',
    'remedio',
    'remedios',
    'medicamento',
    'comprimido',
    'comprimidos',
    'efeito',
    'efeitos',
    'colateral',
    'colaterais',
    'reacao',
    'reacoes',
    'quando',
    'quanto',
    'tempo',
    'noite',
    'manha',
    'tarde',
    'agua',
    'cafe',
    'leite',
    'alcool',
    'bebida',
    'cerveja',
    'vinho',
    'comida',
    'jejum',
    'gravida',
    'depois',
    'antes',
    'junto',
    'mesmo',
    'tambem',
    'ainda',
    'muito',
    'pouco',
    'amanha',
    'qual',
    'quais',
    'interacao',
    'interage',
    'contraindicacao',
    'contraindicacoes',
    'bula',
    'faz',
    'mal',
    'dele',
    'dela',
    'outro',
    'outra',
    'tomei',
    'tomando',
    'favor',
    'sobre',
    'saber',
    'queria',
    'gostaria',
    'dizer',
    'explica',
    'explicar',
    'pressao',
    'dor',
    'febre',
    'cabeca',
    'estomago',
    'diabetes',
    'colesterol',
    'refeicao',
    'refeicoes',
  };

  /// A pergunta cita um remédio que não conhecemos (ex: "Hidroclorotiazida")?
  /// Se sim, ela vai direto para a IA em vez de perguntar "qual remédio?".
  static bool _mentionsUnknownDrug(String q) => q
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .split(' ')
      .any((w) => w.length >= 5 && !_commonWords.contains(w));

  /// Nome do remédio citado no texto (dos cadastrados ou das bulas conhecidas), ou null.
  static String? _medNameIn(String text, List<Medication> meds) {
    final t = _normalize(text);
    for (final m in meds) {
      if (t.contains(_normalize(m.name.split(' ').first))) return m.name;
    }
    return _bulas.where((b) => b.keys.any(t.contains)).firstOrNull?.name;
  }

  /// Último remédio citado na conversa (primeiro nas perguntas da pessoa, depois nas respostas).
  static String? _lastMedInChat(
    List<ChatMessage> messages,
    List<Medication> meds,
  ) {
    for (final onlyUser in [true, false]) {
      for (final m in messages.reversed.take(8)) {
        if (onlyUser && !m.isUser) continue;
        final name = _medNameIn(m.text, meds);
        if (name != null) return name;
      }
    }
    return null;
  }

  static String _withoutQuestionMark(String text) =>
      text.trim().replaceAll(RegExp(r'[?!. ]+$'), '');

  /// Limpeza de formatação — agora feita pelo JSON Parser da camada 3.
  static String cleanResponse(String raw) =>
      ChatResponseParser.cleanResponse(raw);

  // ---------------------------------------------------------------------------
  // 4. Modo offline: respostas curtas para os remédios mais comuns
  // ---------------------------------------------------------------------------

  static const List<_BulaInfo> _bulas = [
    _BulaInfo(
      name: 'Losartana',
      keys: ['losartana'],
      useFor: 'controlar a pressão alta e proteger os rins',
      howToTake:
          '1 vez ao dia, com um copo de água, com ou sem comida, sempre no mesmo horário',
      sideEffects: 'tontura ao levantar rápido e cansaço',
      caution: 'Levante-se devagar. Não pare de tomar por conta própria.',
    ),
    _BulaInfo(
      name: 'Omeprazol',
      keys: ['omeprazol'],
      useFor: 'diminuir o ácido do estômago (gastrite e refluxo)',
      howToTake:
          'em jejum, 30 minutos antes do café da manhã, engolindo a cápsula inteira com água',
      sideEffects: 'dor de cabeça leve, gases ou intestino solto',
      caution: 'Uso longo deve ser acompanhado pelo médico.',
    ),
    _BulaInfo(
      name: 'Metformina',
      keys: ['metformina', 'glifage'],
      useFor: 'controlar o açúcar no sangue no diabetes tipo 2',
      howToTake: 'junto ou logo depois das refeições, para não dar enjoo',
      sideEffects:
          'enjoo, diarreia ou gosto metálico na boca no começo do tratamento',
      caution: 'Evite bebida alcoólica e jejum prolongado.',
    ),
    _BulaInfo(
      name: 'Sinvastatina',
      keys: ['sinvastatina'],
      useFor: 'baixar o colesterol ruim (LDL) e os triglicerídeos',
      howToTake: '1 vez ao dia, à noite',
      sideEffects: 'dor muscular, prisão de ventre ou dor de barriga',
      caution: 'Avise o médico se sentir dor muscular forte ou sem motivo.',
    ),
    _BulaInfo(
      name: 'Dipirona',
      keys: ['dipirona', 'novalgina'],
      useFor: 'aliviar dor e baixar a febre',
      howToTake:
          'de 6 em 6 horas, se precisar, sem passar do limite diário da receita',
      sideEffects: 'queda de pressão e, raramente, alergia',
      caution: 'Se a febre durar mais de 3 dias, procure atendimento.',
    ),
    _BulaInfo(
      name: 'Paracetamol',
      keys: ['paracetamol', 'tylenol'],
      useFor: 'aliviar dor e baixar a febre',
      howToTake:
          'de 6 em 6 ou de 8 em 8 horas, sem passar do limite diário da receita',
      sideEffects: 'são raros na dose certa',
      caution: 'Dose acima do limite faz mal ao fígado. Evite álcool.',
    ),
    _BulaInfo(
      name: 'Atenolol',
      keys: ['atenolol'],
      useFor: 'controlar a pressão alta e os batimentos do coração',
      howToTake: '1 vez ao dia, sempre no mesmo horário',
      sideEffects: 'cansaço, mãos frias e tontura',
      caution: 'Não pare de repente: pode subir a pressão.',
    ),
    _BulaInfo(
      name: 'Levotiroxina',
      keys: ['levotiroxina', 'puran', 'synthroid', 'euthyrox'],
      useFor: 'repor o hormônio da tireoide',
      howToTake: 'em jejum, com água, 30 a 60 minutos antes do café da manhã',
      sideEffects: 'palpitação ou insônia quando a dose está alta',
      caution: 'Não tome junto com cálcio, ferro ou antiácido.',
    ),
  ];

  String _offlineAnswer(String q, String original) {
    if (_hasAny(q, [
      'esqueci',
      'esquecer',
      'atrasei',
      'perdi a dose',
      'pulei',
    ])) {
      return '**Tome assim que lembrar, a não ser que já esteja perto da próxima dose.**\n'
          '• Perto da próxima? Pule a esquecida e siga o horário normal.\n'
          '• **Nunca tome 2 doses juntas** para compensar.\n'
          '• Registre no Dosy para seu cuidador acompanhar.\n\n_${disclaimer}_';
    }

    final bula = _bulas.where((b) => b.keys.any(q.contains)).firstOrNull;
    if (bula == null) {
      return '**Não encontrei esse remédio no modo offline.**\n'
          '• Digite o nome exato (ex: Losartana, Omeprazol, Metformina).\n'
          '• Com internet e a chave da IA configurada, eu consigo responder sobre qualquer remédio.';
    }

    final String answer;
    if (_hasAny(q, ['alcool', 'bebida', 'cerveja', 'vinho'])) {
      answer =
          '**Evite bebida alcoólica enquanto usa ${bula.name}.**\n'
          '• O álcool pode aumentar efeitos como tontura e sonolência.\n'
          '• ${bula.caution}';
    } else if (_hasAny(q, [
      'para que serve',
      'serve para',
      'pra que serve',
      'indicado',
      'indicacao',
    ])) {
      answer = '**${bula.name} serve para ${bula.useFor}.**';
    } else if (_hasAny(q, [
      'como tomar',
      'como tomo',
      'como devo',
      'jejum',
      'horario',
      'comida',
      'refeic',
    ])) {
      answer = '**Tome ${bula.name} ${bula.howToTake}.**';
    } else if (_hasAny(q, ['efeito', 'reacao', 'colateral', 'faz mal'])) {
      answer =
          '**Efeitos mais comuns de ${bula.name}: ${bula.sideEffects}.**\n• ${bula.caution}';
    } else {
      answer =
          '**${bula.name} serve para ${bula.useFor}.**\n'
          '• Como tomar: ${bula.howToTake}.\n'
          '• Efeitos comuns: ${bula.sideEffects}.\n'
          '• Atenção: ${bula.caution}';
    }
    return '$answer\n\n_${disclaimer}_';
  }

  // ---------------------------------------------------------------------------
  // Conversa simples: cumprimentos, agradecimentos e despedidas
  // ---------------------------------------------------------------------------

  static final RegExp _greeting = RegExp(
    r'^(oi+e*|ola+|opa|eae|e ai|hey|bom dia|boa tarde|boa noite)( tudo bem| td bem| tudo bom| como vai)?$',
  );
  static final RegExp _thanks = RegExp(
    r'^(muito )?(obrigad[oa]|obg|brigad[oa]|valeu|vlw|agradeco)( mesmo)?$',
  );
  static final RegExp _bye = RegExp(
    r'^(tchau|ate mais|ate logo|ate amanha|fui)$',
  );
  static final RegExp _ok = RegExp(
    r'^(ok|okay|blz|beleza|certo|entendi|ta bom|tabom)$',
  );

  /// Responde só quando a mensagem INTEIRA é um cumprimento, um "obrigada" ou um
  /// "tchau". "Oi, para que serve a Losartana?" continua indo para a IA normalmente.
  static String? smallTalkAnswer(String text) {
    final q = _normalize(text).replaceAll(RegExp(r'[^a-z ]'), '').trim();
    if (q.isEmpty) return null;
    if (_greeting.hasMatch(q)) {
      return '**Oi! Que bom falar com você.**\n'
          'Sou o assistente de remédios do Dosy. Pode me perguntar sobre seus remédios '
          'ou tocar em uma das sugestões abaixo.';
    }
    if (_thanks.hasMatch(q)) {
      return '**De nada! Fico feliz em ajudar.**\n'
          'Se tiver outra dúvida sobre seus remédios, é só perguntar.';
    }
    if (_bye.hasMatch(q)) {
      return '**Até logo! Cuide-se.**\nEstou aqui quando precisar.';
    }
    if (_ok.hasMatch(q)) {
      return '**Combinado!**\nSe precisar de algo sobre seus remédios, é só falar.';
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Sugestões automáticas de perguntas
  // ---------------------------------------------------------------------------

  /// Perguntas prontas para a tela inicial do chat, montadas com os dados do usuário.
  static List<String> starterQuestions(
    List<Medication> meds,
    List<DoseSlot> today,
  ) {
    final list = <String>[];
    if (today.any((s) => s.isOpen)) list.add('O que falta tomar hoje?');
    if (meds.isNotEmpty) list.add('Qual a próxima dose?');
    for (final m in meds.take(2)) {
      list.add('Para que serve ${m.name}?');
    }
    if (meds.any((m) => m.lowStock)) list.add('Quais remédios estão acabando?');
    list.add('Esqueci uma dose, o que faço?');
    if (meds.isEmpty) {
      list.addAll(['Para que serve Losartana?', 'Como tomar Omeprazol?']);
    }
    return list.take(5).toList();
  }

  /// Depois de uma pergunta sobre um remédio, sugere as próximas dúvidas mais comuns.
  static List<String> suggestFollowUps(String question, List<Medication> meds) {
    final q = _normalize(question);
    final name = meds
        .map((m) => m.name)
        .firstWhere(
          (n) => q.contains(_normalize(n.split(' ').first)),
          orElse: () =>
              _bulas.where((b) => b.keys.any(q.contains)).firstOrNull?.name ??
              '',
        );
    if (name.isEmpty) return const [];

    final options = <String, List<String>>{
      'Para que serve $name?': ['serve'],
      'Como tomar $name?': ['como tomar', 'como tomo', 'como devo'],
      'Efeitos colaterais de $name': ['efeito', 'colateral', 'reacao'],
      'Posso tomar $name com álcool?': ['alcool', 'bebida', 'cerveja'],
    };
    return options.entries
        .where((e) => !e.value.any(q.contains))
        .map((e) => e.key)
        .take(3)
        .toList();
  }

  // ---------------------------------------------------------------------------
  // Auxiliares
  // ---------------------------------------------------------------------------

  static String _slotLabel(SlotState s) {
    switch (s) {
      case SlotState.taken:
        return 'tomada';
      case SlotState.late:
        return 'tomada com atraso';
      case SlotState.skipped:
        return 'não tomada';
      case SlotState.overdue:
        return 'atrasada';
      case SlotState.upcoming:
        return 'pendente';
      case SlotState.missed:
        return 'perdida';
    }
  }

  static bool _hasAny(String q, List<String> terms) => terms.any(q.contains);

  /// Minúsculas e sem acento, para "Próxima" e "proxima" serem iguais.
  static String _normalize(String text) {
    const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
    const to = 'aaaaaeeeeiiiiooooouuuucn';
    final lower = text.toLowerCase();
    final buffer = StringBuffer();
    for (final ch in lower.split('')) {
      final i = from.indexOf(ch);
      buffer.write(i >= 0 ? to[i] : ch);
    }
    return buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}

class _BulaInfo {
  final String name;
  final List<String> keys;
  final String useFor;
  final String howToTake;
  final String sideEffects;
  final String caution;

  const _BulaInfo({
    required this.name,
    required this.keys,
    required this.useFor,
    required this.howToTake,
    required this.sideEffects,
    required this.caution,
  });
}
