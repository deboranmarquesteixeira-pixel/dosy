import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../../models/app_models.dart';
import 'api_config.dart';
import 'chat_response_parser.dart';

/// Por que a chamada não trouxe resposta (para a tela explicar à pessoa).
enum ApiFailure {
  noKey,
  unauthorized,
  rateLimited,
  network,
  emptyResponse,
  refused,
}

/// Resultado de uma ida à API: a mensagem da IA OU o motivo da falha.
class ApiResult {
  final ChatMessage? message;
  final AiProvider? provider;
  final ApiFailure? failure;

  const ApiResult.success(ChatMessage this.message, AiProvider this.provider)
    : failure = null;
  const ApiResult.failed(ApiFailure this.failure)
    : message = null,
      provider = null;

  bool get ok => message != null;
}

/// CAMADA 3 — Rede e API HTTP ("ApiService" do diagrama).
///
/// Passo 4: monta o HTTP POST com o prompt e a chave (cabeçalhos de autenticação)
///          em JSON e envia para a nuvem.
/// Passo 5: recebe o 200 OK com o JSON da IA.
/// Passo 6: usa o [ChatResponseParser] para virar um ChatMessage(isUser: false).
///
/// Tenta os provedores em ordem (Claude → Groq/OpenAI → Gemini) e, se um falhar,
/// passa para o próximo. Se nenhum responder, devolve o motivo e o app usa o modo offline.
class ApiService {
  ApiService({http.Client? client, this.keys = ApiKeys.fromEnvironment})
    : _client = client ?? http.Client();

  final http.Client _client;
  final ApiKeys keys;

  static const Duration timeout = Duration(seconds: 45);

  /// Quantas mensagens anteriores vão junto (para entender "e os efeitos?").
  static const int contextMessages = 6;

  bool get hasAnyKey => keys.available.isNotEmpty;

  String get label =>
      hasAnyKey ? 'com ${keys.available.first.label}' : 'modo offline';

  Future<ApiResult> send({
    required String systemPrompt,
    required List<ChatMessage> conversation,
  }) async {
    if (!hasAnyKey) return const ApiResult.failed(ApiFailure.noKey);

    final messages = buildConversation(conversation);
    var lastFailure = ApiFailure.network;

    for (final provider in keys.available) {
      final result = switch (provider) {
        AiProvider.claude => await _sendClaude(systemPrompt, messages),
        AiProvider.openAiCompatible => await _sendOpenAiCompatible(
          systemPrompt,
          messages,
        ),
        AiProvider.gemini => await _sendGemini(systemPrompt, messages),
        AiProvider.local => await _sendLocal(systemPrompt, messages),
      };
      if (result.ok) return result;
      lastFailure = result.failure ?? lastFailure;
    }
    return ApiResult.failed(lastFailure);
  }

  // ---------------------------------------------------------------------------
  // Payloads (HTTP POST em JSON). São "static" para dar para testar sozinhos.
  // ---------------------------------------------------------------------------

  /// As APIs exigem começar com "user" e alternar user/assistant.
  static List<Map<String, String>> buildConversation(
    List<ChatMessage> conversation,
  ) {
    final recent = conversation.length > contextMessages + 1
        ? conversation.sublist(conversation.length - contextMessages - 1)
        : conversation;
    final messages = <Map<String, String>>[];
    for (final m in recent) {
      final role = m.isUser ? 'user' : 'assistant';
      if (messages.isEmpty && role != 'user') continue;
      if (messages.isNotEmpty && messages.last['role'] == role) {
        messages.last['content'] = '${messages.last['content']}\n${m.text}';
      } else {
        messages.add({'role': role, 'content': m.text});
      }
    }
    return messages;
  }

  /// Formato OpenAI (/v1/chat/completions) — usado pela Groq.
  static Map<String, dynamic> openAiPayload(
    String model,
    String system,
    List<Map<String, String>> messages,
  ) => {
    'model': model,
    'messages': [
      {'role': 'system', 'content': system},
      ...messages,
    ],
    'temperature': 0.2,
    // Folga para o modelo "pensar" antes de responder (a resposta final é curta).
    'max_tokens': 1000,
    if (model.startsWith('openai/gpt-oss')) 'reasoning_effort': 'low',
  };

  /// Formato Google Gemini (REST v1beta: generateContent).
  static Map<String, dynamic> geminiPayload(
    String model,
    String system,
    List<Map<String, String>> messages,
  ) => {
    'systemInstruction': {
      'parts': [
        {'text': system},
      ],
    },
    'contents': [
      for (final m in messages)
        {
          'role': m['role'] == 'assistant' ? 'model' : 'user',
          'parts': [
            {'text': m['content']},
          ],
        },
    ],
    'generationConfig': {
      'temperature': 0.2,
      'maxOutputTokens': 1000,
      // No 2.5 Flash, desliga o "pensar" para não gastar a resposta com isso.
      if (model.contains('2.5-flash')) 'thinkingConfig': {'thinkingBudget': 0},
    },
  };

  /// Formato Claude (Anthropic Messages API).
  static Map<String, dynamic> claudePayload(
    String system,
    List<Map<String, String>> messages,
  ) => {
    'model': ApiEndpoints.claudeModel,
    'max_tokens': 16000,
    'system': system,
    'messages': messages,
    // Respostas curtas de chat: esforço baixo = resposta mais rápida.
    'output_config': {'effort': 'low'},
    // Se o modelo recusar por segurança, a própria API tenta outro modelo.
    'fallbacks': 'default',
  };

  // ---------------------------------------------------------------------------
  // Envio para cada provedor (CAMADA 4: API externa na nuvem)
  // ---------------------------------------------------------------------------

  Future<ApiResult> _sendClaude(
    String system,
    List<Map<String, String>> messages,
  ) async {
    final response = await _post(
      ApiEndpoints.claude,
      headers: {
        'x-api-key': keys.claude,
        'anthropic-version': '2026-10-21',
        'anthropic-beta': 'server-side-fallback-2026-07-01',
        // Necessário só quando o app roda no navegador (Flutter Web).
        if (kIsWeb) 'anthropic-dangerous-direct-browser-access': 'true',
      },
      body: claudePayload(system, messages),
    );
    return _parse(AiProvider.claude, response);
  }

  /// Groq: tenta os modelos em ordem; se algum tiver saído do ar, pergunta a lista atual.
  Future<ApiResult> _sendOpenAiCompatible(
    String system,
    List<Map<String, String>> messages,
  ) async {
    final models = [...ApiEndpoints.openAiModelsPreferred];
    final tried = <String>{};
    var askedList = false;
    var failure = ApiFailure.network;

    while (models.isNotEmpty) {
      final model = models.removeAt(0);
      if (!tried.add(model)) continue;
      final response = await _post(
        ApiEndpoints.openAiChat,
        headers: {'Authorization': 'Bearer ${keys.groq}'},
        body: openAiPayload(model, system, messages),
      );
      final result = _parse(AiProvider.openAiCompatible, response);
      if (result.ok ||
          result.failure == ApiFailure.unauthorized ||
          result.failure == ApiFailure.rateLimited) {
        return result;
      }
      failure = result.failure ?? failure;
      if (_isModelGone(response) && !askedList && models.isEmpty) {
        askedList = true;
        models.addAll(await _listOpenAiChatModels());
      }
    }
    return ApiResult.failed(failure);
  }

  Future<ApiResult> _sendGemini(
    String system,
    List<Map<String, String>> messages,
  ) async {
    final models = [...ApiEndpoints.geminiModelsPreferred];
    final tried = <String>{};
    var askedList = false;
    var failure = ApiFailure.network;

    while (models.isNotEmpty) {
      final model = models.removeAt(0);
      if (!tried.add(model)) continue;
      final response = await _post(
        ApiEndpoints.geminiGenerate(model),
        headers: {'x-goog-api-key': keys.gemini},
        body: geminiPayload(model, system, messages),
      );
      final result = _parse(AiProvider.gemini, response);
      if (result.ok ||
          result.failure == ApiFailure.unauthorized ||
          result.failure == ApiFailure.rateLimited) {
        return result;
      }
      failure = result.failure ?? failure;
      if (_isModelGone(response) && !askedList && models.isEmpty) {
        askedList = true;
        models.addAll(await _listGeminiModels());
      }
    }
    return ApiResult.failed(failure);
  }

  // ---------------------------------------------------------------------------
  // Modo Contingência: IA local (arquitetura híbrida Nuvem + IA Local)
  // ---------------------------------------------------------------------------

  /// Tempo máximo para a IA local responder antes de cair na resposta simulada.
  /// Sem placa de vídeo, o modelo roda no processador: com o modelo já carregado
  /// (ver [warmUpLocal]) as respostas levaram de 2 a 8,5 s no notebook; o resto
  /// é margem para o emulador Android.
  static const Duration localTimeout = Duration(seconds: 20);

  /// Opções do Ollama para responder mais rápido no processador:
  /// - num_predict: no máximo ~90 pedaços de palavra (a resposta já é curta);
  /// - num_ctx: memória de conversa menor (2048) e sempre a mesma, para o Ollama
  ///   não recarregar o modelo a cada pergunta;
  /// - keep_alive: mantém o modelo na memória por 30 minutos.
  static const Map<String, dynamic> localOptions = {
    'num_predict': 90,
    'num_ctx': 2048,
    'temperature': 0.3,
  };
  static const String localKeepAlive = '30m';

  /// Carrega o modelo na memória ANTES da primeira pergunta (é chamado quando a
  /// pessoa liga o Modo Contingência). Também já deixa o prompt de sistema lido,
  /// e o Ollama reaproveita essa leitura nas próximas perguntas.
  Future<void> warmUpLocal(String systemPrompt) =>
      _warming ??= _warmUp(systemPrompt).whenComplete(() => _warming = null);

  /// Aquecimento em andamento. Se a pessoa perguntar antes de ele terminar, a
  /// pergunta espera o modelo carregar e só então os 20 s começam a contar.
  Future<void>? _warming;

  Future<void> _warmUp(String systemPrompt) async {
    try {
      await _client
          .post(
            Uri.parse(ApiEndpoints.localChat),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              ...localPayload(systemPrompt, const []),
              'options': {...localOptions, 'num_predict': 1},
            }),
          )
          .timeout(const Duration(seconds: 60));
    } catch (_) {
      // Ollama desligado: tudo bem, a pergunta cai na resposta simulada.
    }
  }

  /// Envia a MESMA conversa (multi-turno) para a IA local, sem chave e sem nuvem.
  /// A tela (ChatScreen) e o armazenamento (StorageService) não mudam:
  /// só o destino do HTTP POST é trocado aqui dentro.
  Future<ApiResult> sendLocal({
    required String systemPrompt,
    required List<ChatMessage> conversation,
  }) => _sendLocal(systemPrompt, buildConversation(conversation));

  Future<ApiResult> _sendLocal(
    String system,
    List<Map<String, String>> messages,
  ) async {
    if (_warming != null) await _warming;
    http.Response? response;
    try {
      response = await _client
          .post(
            Uri.parse(ApiEndpoints.localChat),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(localPayload(system, messages)),
          )
          .timeout(localTimeout);
    } catch (_) {
      response = null; // Ollama desligado ou não instalado
    }
    return _parse(AiProvider.local, response);
  }

  /// Formato do Ollama (/api/chat), igual ao do Laboratório 7.
  static Map<String, dynamic> localPayload(
    String system,
    List<Map<String, String>> messages,
  ) => {
    'model': ApiEndpoints.localModel,
    'messages': [
      {'role': 'system', 'content': system},
      ...messages,
    ],
    'stream': false,
    'keep_alive': localKeepAlive,
    'options': localOptions,
  };

  // ---------------------------------------------------------------------------
  // Auxiliares
  // ---------------------------------------------------------------------------

  Future<http.Response?> _post(
    String url, {
    required Map<String, String> headers,
    required Map<String, dynamic> body,
  }) async {
    try {
      return await _client
          .post(
            Uri.parse(url),
            headers: {'Content-Type': 'application/json', ...headers},
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } catch (_) {
      return null; // sem internet ou demorou demais
    }
  }

  ApiResult _parse(AiProvider provider, http.Response? response) {
    if (response == null) return const ApiResult.failed(ApiFailure.network);
    if (response.statusCode == 401 || response.statusCode == 403) {
      return const ApiResult.failed(ApiFailure.unauthorized);
    }
    if (response.statusCode == 429) {
      return const ApiResult.failed(ApiFailure.rateLimited);
    }
    if (response.statusCode != 200) {
      return const ApiResult.failed(ApiFailure.network);
    }

    final json = ChatResponseParser.decode(response.bodyBytes);
    if (json == null) return const ApiResult.failed(ApiFailure.emptyResponse);
    if (ChatResponseParser.isRefusal(provider, json)) {
      return const ApiResult.failed(ApiFailure.refused);
    }

    final text = ChatResponseParser.extractText(provider, json);
    if (text == null) return const ApiResult.failed(ApiFailure.emptyResponse);
    return ApiResult.success(ChatResponseParser.toChatMessage(text), provider);
  }

  static bool _isModelGone(http.Response? r) =>
      r != null && (r.statusCode == 400 || r.statusCode == 404);

  /// Modelos que não servem para conversa (áudio, segurança etc.).
  static const List<String> _notChatModel = [
    'whisper',
    'orpheus',
    'guard',
    'tts',
    'allam',
  ];

  Future<List<String>> _listOpenAiChatModels() async {
    try {
      final r = await _client
          .get(
            Uri.parse(ApiEndpoints.openAiModels),
            headers: {'Authorization': 'Bearer ${keys.groq}'},
          )
          .timeout(timeout);
      if (r.statusCode != 200) return [];
      final json = ChatResponseParser.decode(r.bodyBytes) ?? {};
      return (json['data'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .map((m) => m['id'] as String? ?? '')
          .where((id) => id.isNotEmpty && !_notChatModel.any(id.contains))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<String>> _listGeminiModels() async {
    try {
      final r = await _client
          .get(
            Uri.parse('${ApiEndpoints.geminiBase}/models'),
            headers: {'x-goog-api-key': keys.gemini},
          )
          .timeout(timeout);
      if (r.statusCode != 200) return [];
      final json = ChatResponseParser.decode(r.bodyBytes) ?? {};
      return (json['models'] as List? ?? [])
          .whereType<Map<String, dynamic>>()
          .where(
            (m) => (m['supportedGenerationMethods'] as List? ?? []).contains(
              'generateContent',
            ),
          )
          .map((m) => (m['name'] as String? ?? '').replaceFirst('models/', ''))
          .where((name) => name.contains('flash'))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
