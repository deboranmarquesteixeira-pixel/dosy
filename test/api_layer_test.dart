// Testes das CAMADAS 3 e 4 do diagrama (ApiService, payload, JSON Parser).
// As respostas das APIs são simuladas: não gasta nada e não precisa de chave real.
import 'dart:convert';

import 'package:dosy_flutter/models/app_models.dart';
import 'package:dosy_flutter/services/ai_service.dart';
import 'package:dosy_flutter/services/api/api_config.dart';
import 'package:dosy_flutter/services/api/api_service.dart';
import 'package:dosy_flutter/services/api/chat_response_parser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

const question = ChatMessage(
  text: 'Para que serve a Hidroclorotiazida?',
  isUser: true,
  timestamp: '',
);

void main() {
  group('JSON Parser (Response → ChatMessage)', () {
    test('lê o formato OpenAI/Groq', () {
      final text = ChatResponseParser.extractText(AiProvider.openAiCompatible, {
        'choices': [
          {
            'message': {'content': '**Pressão alta.**\n- Tome com água.'},
          },
        ],
      });
      expect(text, '**Pressão alta.**\n• Tome com água.');
    });

    test('lê o formato Gemini e ignora o "raciocínio"', () {
      final text = ChatResponseParser.extractText(AiProvider.gemini, {
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'pensando...', 'thought': true},
                {'text': '**Serve para pressão alta.**'},
              ],
            },
          },
        ],
      });
      expect(text, '**Serve para pressão alta.**');
    });

    test('lê o formato Claude e detecta recusa', () {
      final json = {
        'content': [
          {'type': 'thinking', 'thinking': ''},
          {'type': 'text', 'text': '**Sim.**'},
        ],
      };
      expect(
        ChatResponseParser.extractText(AiProvider.claude, json),
        '**Sim.**',
      );
      expect(
        ChatResponseParser.isRefusal(AiProvider.claude, {
          'stop_reason': 'refusal',
        }),
        isTrue,
      );
    });

    test('vira um ChatMessage da IA', () {
      final m = ChatResponseParser.toChatMessage(
        'Oi',
        at: DateTime(2026, 11, 11, 9, 5),
      );
      expect(m.isUser, isFalse);
      expect(m.timestamp, '09:05');
    });
  });

  group('Payload HTTP POST', () {
    test('conversa começa com "user" e alterna os papéis', () {
      final msgs = ApiService.buildConversation(const [
        ChatMessage(text: 'resposta antiga', isUser: false, timestamp: ''),
        ChatMessage(text: 'oi', isUser: true, timestamp: ''),
        ChatMessage(text: 'tudo bem?', isUser: true, timestamp: ''),
      ]);
      expect(msgs, [
        {'role': 'user', 'content': 'oi\ntudo bem?'},
      ]);
    });

    test('Gemini usa "model" no lugar de "assistant" e systemInstruction', () {
      final body = ApiService.geminiPayload('gemini-2.0-flash', 'regras', [
        {'role': 'user', 'content': 'a'},
        {'role': 'assistant', 'content': 'b'},
      ]);
      expect((body['systemInstruction'] as Map)['parts'], [
        {'text': 'regras'},
      ]);
      expect((body['contents'] as List).map((c) => c['role']), [
        'user',
        'model',
      ]);
    });
  });

  group('ApiService (camadas 3 e 4)', () {
    test(
      'Groq: se os modelos antigos saírem do ar, usa um modelo atual',
      () async {
        final calls = <String>[];
        final client = MockClient((req) async {
          if (req.method == 'GET') {
            return jsonResponse({
              'data': [
                {'id': 'meta-llama/llama-prompt-guard-9'},
                {'id': 'whisper-large-v9'},
                {'id': 'novo-modelo-9b'},
              ],
            });
          }
          expect(req.headers['Authorization'], 'Bearer chave-groq');
          final model = (jsonDecode(req.body) as Map)['model'] as String;
          calls.add(model);
          if (model != 'novo-modelo-9b') {
            return jsonResponse({'error': 'model_decommissioned'}, 400);
          }
          return jsonResponse({
            'choices': [
              {
                'message': {'content': '**Serve para pressão alta.**'},
              },
            ],
          });
        });

        final r = await ApiService(
          client: client,
          keys: const ApiKeys(groq: 'chave-groq'),
        ).send(systemPrompt: 's', conversation: const [question]);
        expect(r.ok, isTrue);
        expect(r.provider, AiProvider.openAiCompatible);
        expect(calls, [
          ...ApiEndpoints.openAiModelsPreferred,
          'novo-modelo-9b',
        ]);
      },
    );

    test('Gemini responde com a chave no cabeçalho x-goog-api-key', () async {
      final client = MockClient((req) async {
        expect(req.url.toString(), contains(':generateContent'));
        expect(req.headers['x-goog-api-key'], 'chave-gemini');
        return jsonResponse({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': '**Sim, pode.**'},
                ],
              },
            },
          ],
        });
      });
      final r = await ApiService(
        client: client,
        keys: const ApiKeys(gemini: 'chave-gemini'),
      ).send(systemPrompt: 's', conversation: const [question]);
      expect(r.message?.text, '**Sim, pode.**');
      expect(r.provider, AiProvider.gemini);
    });

    test('se a Groq estiver fora do ar, tenta o Gemini', () async {
      final client = MockClient((req) async {
        if (req.url.host.contains('groq')) return http.Response('erro', 500);
        return jsonResponse({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'resposta do Gemini'},
                ],
              },
            },
          ],
        });
      });
      final r = await ApiService(
        client: client,
        keys: const ApiKeys(groq: 'g', gemini: 'm'),
      ).send(systemPrompt: 's', conversation: const [question]);
      expect(r.provider, AiProvider.gemini);
    });

    test('sem chave nenhuma: não chama a internet', () async {
      final client = MockClient(
        (_) async => fail('não devia chamar a internet'),
      );
      final r = await ApiService(
        client: client,
        keys: const ApiKeys(),
      ).send(systemPrompt: 's', conversation: const [question]);
      expect(r.failure, ApiFailure.noKey);
    });
  });

  group('AiService usando o ApiService', () {
    test('limite grátis estourado avisa a pessoa', () async {
      final client = MockClient((_) async => http.Response('{}', 429));
      final reply =
          await AiService(
            client: client,
            keys: const ApiKeys(groq: 'g'),
          ).ask(
            question: 'Para que serve a Hidroclorotiazida?',
            medications: const [],
            todaySlots: const [],
            recentMessages: const [],
          );
      expect(reply.text, contains('limite grátis'));
    });

    test('resposta da API vem com o aviso de confirmar com o médico', () async {
      final client = MockClient(
        (_) async => jsonResponse({
          'choices': [
            {
              'message': {'content': '**Pressão alta.**\n- Tome com água.'},
            },
          ],
        }),
      );
      final reply =
          await AiService(
            client: client,
            keys: const ApiKeys(groq: 'g'),
          ).ask(
            question: 'Para que serve a Hidroclorotiazida?',
            medications: const [],
            todaySlots: const [],
            recentMessages: const [],
          );
      expect(reply.source, AiSource.online);
      expect(reply.text, endsWith('_${AiService.disclaimer}_'));
    });
  });

  group('Conversa simples (cumprimentos)', () {
    test('responde "oi", "obrigada" e "tchau" sem chamar a IA', () {
      expect(AiService.smallTalkAnswer('oie'), contains('Oi!'));
      expect(AiService.smallTalkAnswer('Bom dia, tudo bem?'), contains('Oi!'));
      expect(AiService.smallTalkAnswer('Obrigada!'), contains('De nada'));
      expect(AiService.smallTalkAnswer('tchau'), contains('Até logo'));
    });

    test('pergunta de verdade continua indo para a IA', () {
      expect(
        AiService.smallTalkAnswer('oi, para que serve a Losartana?'),
        isNull,
      );
      expect(AiService.smallTalkAnswer('loratadinaa'), isNull);
      expect(AiService.smallTalkAnswer('pq?'), isNull);
    });
  });

  group('Modo Contingência (IA local - arquitetura híbrida)', () {
    test('payload do Ollama leva o prompt de sistema e a conversa', () {
      final body = ApiService.localPayload('Regras do Dosy', [
        {'role': 'user', 'content': 'Oi'},
        {'role': 'assistant', 'content': 'Olá!'},
        {'role': 'user', 'content': 'E a Losartana?'},
      ]);
      expect(body['stream'], false);
      expect(body['model'], ApiEndpoints.localModel);
      final msgs = body['messages'] as List;
      expect(msgs.first['role'], 'system');
      expect(msgs.length, 4); // multi-turno: o contexto vai junto
    });

    test(
      'IA local: prompt curto e opções para responder rápido sem placa de vídeo',
      () {
        final body = ApiService.localPayload('Regras', const []);
        expect(body['keep_alive'], '30m');
        expect(body['options']['num_ctx'], 2048);
        expect(body['options']['num_predict'], 90);
        expect(
          AiService.trimUnfinished(
            '**Serve para o estômago.**\n• Tome em jejum.\n• Também pode',
          ),
          '**Serve para o estômago.**\n• Tome em jejum.',
        );
        final prompt = AiService.localSystemPrompt(const [], const []);
        expect(prompt.length, lessThan(600));
        expect(prompt, contains('192'));
      },
    );

    test('lê o formato de resposta do Ollama', () {
      final text = ChatResponseParser.extractText(AiProvider.local, {
        'message': {'role': 'assistant', 'content': 'Serve para pressão alta.'},
      });
      expect(text, 'Serve para pressão alta.');
    });

    test('lê também o formato do LM Studio (OpenAI)', () {
      final text = ChatResponseParser.extractText(AiProvider.local, {
        'choices': [
          {
            'message': {'role': 'assistant', 'content': 'Alivia alergias.'},
          },
        ],
      });
      expect(text, 'Alivia alergias.');
    });

    test(
      'com contingência ligada, vai para a IA local e NÃO para a nuvem',
      () async {
        final urls = <String>[];
        final client = MockClient((req) async {
          urls.add(req.url.toString());
          return jsonResponse({
            'message': {'content': '**Controla a pressão alta.**'},
          });
        });
        final reply =
            await AiService(
              client: client,
              keys: const ApiKeys(groq: 'g'),
            ).ask(
              question: 'Para que serve a Hidroclorotiazida?',
              medications: const [],
              todaySlots: const [],
              recentMessages: const [],
              contingencia: true,
            );
        expect(reply.source, AiSource.local);
        expect(urls.single, ApiEndpoints.localChat);
        expect(reply.text, contains('IA local'));
      },
    );

    test('IA local desligada: cai na resposta simulada (offline)', () async {
      final client = MockClient(
        (_) async => throw http.ClientException('Connection refused'),
      );
      final reply =
          await AiService(
            client: client,
            keys: const ApiKeys(groq: 'g'),
          ).ask(
            question: 'Para que serve a Losartana?',
            medications: const [],
            todaySlots: const [],
            recentMessages: const [],
            contingencia: true,
          );
      expect(reply.source, AiSource.offline);
      expect(reply.text, contains('resposta simulada'));
    });
  });
}
