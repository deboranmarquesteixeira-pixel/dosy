/// CAMADA 3 — Integração: configuração das APIs de IA.
///
/// As chaves NUNCA ficam no código. Elas vêm do arquivo `env.json`
/// (que não vai para o GitHub) ao rodar:
///   flutter run --dart-define-from-file=env.json
library;

/// Provedores de IA que o Dosy sabe chamar (CAMADA 4 do diagrama).
enum AiProvider {
  /// Claude (Anthropic) — pago, opcional.
  claude('Claude'),

  /// Groq — grátis. Usa o MESMO formato da OpenAI (/v1/chat/completions).
  openAiCompatible('IA grátis (Groq)'),

  /// Google Gemini — tem plano grátis. Endpoint REST v1beta.
  gemini('Gemini'),

  /// IA local (Ollama / LM Studio) no próprio computador ou na rede local.
  /// Usada só no Modo Contingência, quando a nuvem está fora do ar ou sem internet.
  local('IA local (Ollama)');

  const AiProvider(this.label);
  final String label;
}

/// Chaves de API. Em produção vêm do env.json; nos testes são passadas à mão.
class ApiKeys {
  final String claude;
  final String groq;
  final String gemini;

  const ApiKeys({this.claude = '', this.groq = '', this.gemini = ''});

  static const ApiKeys fromEnvironment = ApiKeys(
    claude: String.fromEnvironment('ANTHROPIC_API_KEY'),
    groq: String.fromEnvironment('GROQ_API_KEY'),
    gemini: String.fromEnvironment('GEMINI_API_KEY'),
  );

  /// Ordem de tentativa: primeiro o pago (se houver chave), depois os grátis.
  List<AiProvider> get available => [
    if (claude.isNotEmpty) AiProvider.claude,
    if (groq.isNotEmpty) AiProvider.openAiCompatible,
    if (gemini.isNotEmpty) AiProvider.gemini,
  ];
}

/// Endereços e modelos de cada API.
class ApiEndpoints {
  ApiEndpoints._();

  static const String claude = 'https://api.anthropic.com/v1/messages';
  static const String claudeModel = 'claude-opus-5-5';

  static const String openAiChat =
      'https://api.groq.com/openai/v1/chat/completions';
  static const String openAiModels = 'https://api.groq.com/openai/v1/models';

  /// Testados em 11/11/2026 (os Llama de conversa saíram do ar na Groq).
  static const List<String> openAiModelsPreferred = [
    'openai/gpt-oss-120b',
    'qwen/qwen3.8-27b',
    'openai/gpt-oss-20b',
  ];

  static const String geminiBase =
      'https://generativelanguage.googleapis.com/v1beta';
  static const List<String> geminiModelsPreferred = [
    'gemini-2.5-flash',
    'gemini-2.0-flash',
  ];

  static String geminiGenerate(String model) =>
      '$geminiBase/models/$model:generateContent';

  /// IA local (Modo Contingência). Padrão do Ollama: porta 11434.
  /// Para outro computador da rede ou para o LM Studio, troque na hora de rodar:
  ///   --dart-define=LOCAL_AI_URL=http://192.168.0.10:11434/api/chat
  static const String localChat = String.fromEnvironment(
    'LOCAL_AI_URL',
    defaultValue: 'http://localhost:11434/api/chat',
  );
  static const String localModel = String.fromEnvironment(
    'LOCAL_AI_MODEL',
    defaultValue: 'llama3.2',
  );
}
