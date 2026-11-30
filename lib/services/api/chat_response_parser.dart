import 'dart:convert';

import '../../core/date_helpers.dart';
import '../../models/app_models.dart';
import 'api_config.dart';

/// CAMADA 3 — "JSON Parser" do diagrama: Response (JSON) → ChatMessage.
///
/// Cada API devolve o texto num lugar diferente do JSON:
/// - OpenAI / Groq: choices[0].message.content
/// - Gemini:        candidates[0].content.parts[*].text
/// - Claude:        content[*] com type == "text"
class ChatResponseParser {
  ChatResponseParser._();

  /// Lê o corpo da resposta HTTP (sempre em UTF-8, por causa dos acentos).
  static Map<String, dynamic>? decode(List<int> bodyBytes) {
    try {
      final data = jsonDecode(utf8.decode(bodyBytes));
      return data is Map<String, dynamic> ? data : null;
    } on FormatException {
      return null;
    }
  }

  /// Extrai só o texto da resposta, conforme o provedor.
  static String? extractText(AiProvider provider, Map<String, dynamic> json) {
    final String? text;
    switch (provider) {
      case AiProvider.openAiCompatible:
        final choices = json['choices'];
        text = choices is List && choices.isNotEmpty
            ? (choices.first['message']?['content'] as String?)
            : null;
      case AiProvider.gemini:
        final candidates = json['candidates'];
        if (candidates is! List || candidates.isEmpty) return null;
        final parts = candidates.first['content']?['parts'];
        text = parts is List
            ? parts
                  .whereType<Map<String, dynamic>>()
                  .where(
                    (p) => p['thought'] != true,
                  ) // ignora o "raciocínio", se vier
                  .map((p) => p['text'] as String? ?? '')
                  .join('\n')
            : null;
      case AiProvider.local:
        // Ollama (/api/chat com stream: false): { "message": { "content": "..." } }
        // LM Studio (/v1/chat/completions, formato OpenAI): { "choices": [ { "message": ... } ] }
        final message = json['message'];
        final choices = json['choices'];
        if (message is Map) {
          text = message['content'] as String?;
        } else if (choices is List && choices.isNotEmpty) {
          text = choices.first['message']?['content'] as String?;
        } else {
          text = null;
        }
      case AiProvider.claude:
        text = (json['content'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .where((b) => b['type'] == 'text')
            .map((b) => b['text'] as String? ?? '')
            .join('\n');
    }
    final trimmed = text?.trim() ?? '';
    return trimmed.isEmpty ? null : cleanResponse(trimmed);
  }

  /// O Claude pode recusar por segurança (HTTP 200 com stop_reason = "refusal").
  static bool isRefusal(AiProvider provider, Map<String, dynamic> json) =>
      provider == AiProvider.claude && json['stop_reason'] == 'refusal';

  /// Monta a mensagem do assistente que vai para a tela e para o banco local.
  static ChatMessage toChatMessage(String text, {DateTime? at}) => ChatMessage(
    text: text,
    isUser: false,
    timestamp: DateHelpers.formatDateTimeHour(at ?? DateTime.now()),
  );

  /// Limpa a formatação que a IA às vezes manda (títulos, listas com "-" ou "*",
  /// linhas em branco demais) para ficar no padrão do app ("• " e **negrito**).
  static String cleanResponse(String raw) {
    final lines = raw.replaceAll('\r', '').split('\n').map((line) {
      var l = line.trimRight();
      l = l.replaceFirst(RegExp(r'^\s*#{1,6}\s*'), '');
      l = l.replaceFirst(RegExp(r'^\s*[-*]\s+'), '• ');
      l = l.replaceFirst(RegExp(r'^\s*\d+[.)]\s+'), '• ');
      return l;
    }).toList();
    return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }
}
