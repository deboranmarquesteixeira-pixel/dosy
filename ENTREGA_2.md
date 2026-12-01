# Dosy: Entrega 2, Segundo Avanço do Projeto

**Disciplina:** Programação para Dispositivos Móveis, Centro Universitário UniBTA

**Professor:** Wilmer Jair Beltrán Zambrano

**Integrantes do grupo:**

- Debora Nogueira Marques Teixeira Aguiar
- Kayky Almeida de Souza
- Thainá Almeida Lopes

**Repositório:** https://github.com/deboranmarquesteixeira-pixel/dosy

**Data:** 26/11/2026 (versão revisada em 01/12/2026, com as correções do professor)

---

## Sumário

1. Especialização do assistente: domínio e identidade visual
2. Arquitetura híbrida de 4 camadas (Nuvem + IA Local)
3. Chaveamento transparente no ApiService
4. Evidências em execução
5. Segurança da chave de API
6. Testes automáticos
7. Como rodar (nuvem e IA local)

---

## 1. Especialização do assistente: domínio e identidade visual

**Domínio: assistente de saúde para idosos e cuidadores.** O assistente do Dosy tira dúvidas sobre os remédios que a pessoa usa: para que servem, como tomar, efeitos e cuidados. Ele também conhece os dados do próprio app (o que falta tomar hoje, a próxima dose, o estoque) e responde essas perguntas na hora, sem precisar de IA.

Regras do domínio aplicadas ao assistente:

- respostas curtas, com a primeira linha em negrito e no máximo 80 palavras;
- toda orientação termina com "Confirme sempre com seu médico ou farmacêutico";
- sinais de emergência ("tomei demais", "posso morrer") não vão para a IA: o app mostra na hora o SAMU (192), o Disque-Intoxicação e o CVV (188);
- perguntas sem o nome do remédio usam o último remédio citado na conversa (contexto multi-turno);
- conversa natural: responde "oi", "obrigada" e "tchau" com simpatia, entende erros de digitação (por exemplo, "loratadinaa" vira Loratadina) e continua a conversa em perguntas curtas como "pq?";
- assuntos fora de saúde recebem uma resposta gentil explicando que o assistente é especializado em remédios.

**Identidade visual pensada para quem enxerga pouco:**

| Elemento | Escolha |
|---|---|
| Tema padrão | Escuro: fundo azul-marinho (`#0F172A`) com destaque em ciano (`#22D3EE`), que cansa menos a vista |
| Outros temas | Claro (fundo cinza-claro, destaque `#0E7490`) e alto contraste (preto e amarelo `#FFD600`) |
| Cores de status | Verde = tomado, laranja = atraso, vermelho = esquecido, cinza = agendado |
| Tamanho da letra | Normal, grande ou muito grande, escolhido já na tela de boas-vindas |
| Assistente | Balão flutuante com ícone de robô, chips com perguntas prontas e linguagem simples |

| Início | Agenda | Acessibilidade |
|---|---|---|
| ![Início](docs/telas/inicio.png) | ![Agenda](docs/telas/agenda.png) | ![Acessibilidade](docs/telas/acessibilidade.png) |
| Doses do dia e o balão do assistente | Calendário com a legenda de cores | Tamanho da letra e temas de cor |

---

## 2. Arquitetura híbrida de 4 camadas (Nuvem + IA Local)

![Figura 1: Arquitetura híbrida (diagrama de componentes UML)](docs/diagrama_arquitetura_hibrida.svg)

*Figura 1: Arquitetura híbrida do Dosy (diagrama de componentes UML). Setas tracejadas indicam dependência («usa») ou resposta. Setas cheias indicam a requisição HTTP para cada provedor.*

| Camada | No Dosy | Responsabilidade |
|---|---|---|
| 1. Interface e UI | `ChatScreen` (`lib/screens/ai_screen.dart`), `ChatMessage` | Chat com balões, histórico, botão de limpar e interruptor "Modo Contingência" |
| 2. Persistência local | `StorageService` + SharedPreferences | Salva e carrega o histórico do chat em JSON |
| 3. Serviço e integração HTTP | `AiService`, `ApiService`, `ChatResponseParser` | Decide o destino, monta o HTTP POST com o contexto e lê o JSON |
| 4. Provedores de IA | Nuvem: Groq, Google Gemini, Claude (opcional). Local: Ollama ou LM Studio | Gera a resposta |

**Como funciona o Modo Contingência:**

| Interruptor | Para onde vai a pergunta | Se falhar |
|---|---|---|
| Desligado (padrão) | Nuvem: Groq ou Gemini (e Claude, se houver chave paga), com troca automática entre eles | Resposta simulada do modo offline |
| Ligado | IA local: `http://localhost:11434/api/chat` (Ollama, modelo `llama3.2`) | Resposta simulada do modo offline, após no máximo 40 segundos |

A IA local foi testada com o Ollama instalado no notebook do grupo: o assistente respondeu pelo modelo `llama3.2`, sem internet (ver seção 4).

**Por que o tempo de espera da IA local é de 40 segundos (e não 5, como no projeto base):**

- No projeto base, o modelo responde a uma pergunta curta, sem prompt de sistema. No Dosy, cada pergunta leva junto um prompt de sistema longo (regras de saúde, lista de remédios e doses do dia) e o histórico da conversa, então o modelo tem muito mais texto para ler antes de responder.
- O `llama3.2` roda no processador (CPU) do notebook, sem placa de vídeo. Na primeira pergunta, o Ollama ainda precisa carregar o modelo na memória, o que sozinho leva cerca de 10 segundos.
- Nos nossos testes, a resposta levou cerca de 14 segundos no notebook e passou de 20 segundos no emulador Android (que acessa o Ollama pela rede virtual `10.0.2.2`). Com 5 segundos, a IA local quase nunca chegaria a responder; com 20 segundos (valor da primeira versão), o emulador ainda caía na resposta simulada.
- Por isso o limite ficou em 40 segundos: dá margem para carregar o modelo e responder no celular. Se passar disso, o app não trava: mostra a resposta simulada do modo offline.

O endereço da IA local pode apontar para outro computador da rede ou para o LM Studio, sem mudar o código:

```bash
flutter run -d chrome --dart-define-from-file=env.json --dart-define=LOCAL_AI_URL=http://192.168.0.10:11434/api/chat
```

---

## 3. Chaveamento transparente no ApiService

A tela (`ChatScreen`) e a persistência (`StorageService`) **não mudam** quando o modo é trocado. A tela só passa o valor do interruptor. Quem decide o destino é a camada 3, e o `ApiService` troca apenas o endereço do HTTP POST. A conversa enviada é a mesma (multi-turno), e a resposta volta como o mesmo `ChatMessage`.

**Camada 1: a tela só informa o interruptor** (`lib/screens/ai_screen.dart`)

```dart
final reply = await _ai.ask(
  question: question,
  medications: _meds,
  todaySlots: _today,
  recentMessages: previous,          // contexto multi-turno
  contingencia: _modoContingencia,   // interruptor da tela
);
```

**Camada 3: o AiService escolhe nuvem ou IA local** (`lib/services/ai_service.dart`)

```dart
if (contingencia) {
  final localAi = await _askLocal(question, medications, todaySlots, recentMessages, when);
  if (localAi != null) {
    return AiReply('$localAi\n\n_Modo Contingência: respondido pela IA local._', AiSource.local);
  }
  // IA local desligada: resposta simulada do modo offline
  return AiReply('${_offlineAnswer(q, question)}\n\n_Modo Contingência: ..._', AiSource.offline);
}
// contingência desligada: nuvem (Groq / Gemini / Claude)
final online = await _askOnline(question, medications, todaySlots, recentMessages, when);
```

**Camada 3: o ApiService envia para a IA local** (`lib/services/api/api_service.dart`)

```dart
Future<ApiResult> _sendLocal(String system, List<Map<String, String>> messages) async {
  http.Response? response;
  try {
    response = await _client
        .post(
          Uri.parse(ApiEndpoints.localChat),   // http://localhost:11434/api/chat
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(localPayload(system, messages)),
        )
        .timeout(localTimeout);              // 40 segundos
  } catch (_) {
    response = null;                         // Ollama desligado ou não instalado
  }
  return _parse(AiProvider.local, response); // mesmo parser da nuvem
}

static Map<String, dynamic> localPayload(String system, List<Map<String, String>> messages) => {
  'model': ApiEndpoints.localModel,          // llama3.2
  'messages': [{'role': 'system', 'content': system}, ...messages],
  'stream': false,
};
```

**Contexto multi-turno:** antes de enviar, o `ApiService.buildConversation()` junta as mensagens recentes da conversa e alterna os papéis `user` / `assistant`. Esse mesmo contexto vai para a nuvem e para a IA local.

---

## 4. Evidências em execução

As imagens foram capturadas do app rodando no Chrome, com os dados de exemplo.

**Conversa com contexto e histórico salvo**

| Conversa multi-turno | Após recarregar o app |
|---|---|
| ![Multi-turno](docs/telas/avanco2/1_multiturno.png) | ![Recarregado](docs/telas/avanco2/2_recarregado.png) |
| Depois de "Para que serve Losartana?", a pergunta "E posso tomar com café?" foi respondida sobre a Losartana, sem repetir o nome | A página foi recarregada (F5) e o histórico continuou salvo |

**Modo Contingência**

| IA local desligada | IA local ligada (Ollama) |
|---|---|
| ![Contingência simulada](docs/telas/avanco2/3_contingencia.png) | ![IA local respondendo](docs/telas/avanco2/6_ia_local.png) |
| Interruptor ligado, mas o Ollama fechado: o app mostra a resposta simulada do modo offline | Com o Ollama rodando no notebook (modelo `llama3.2`), a resposta veio da IA local, sem internet e sem chave de API |

**Limpar o histórico**

| Botão de limpar | Histórico apagado |
|---|---|
| ![Confirmar limpeza](docs/telas/avanco2/4_confirmar.png) | ![Histórico limpo](docs/telas/avanco2/5_limpo.png) |
| O botão de lixeira pede confirmação | Depois de "Limpar", a conversa e o histórico salvo ficam vazios |

**Grafia dos remédios:** o modelo da nuvem às vezes escreve o nome de um remédio com erro (por exemplo, "Losartina"). Para não confundir o idoso, o app agora corrige o nome antes de mostrar a resposta, usando a grafia do remédio cadastrado. As imagens acima já mostram a versão corrigida.

---

## 5. Segurança da chave de API

- As chaves **não ficam no código**. O app lê com `String.fromEnvironment('GROQ_API_KEY')` (e `GEMINI_API_KEY`, `ANTHROPIC_API_KEY`).
- Os valores ficam no arquivo `env.json`, que está no `.gitignore` e não vai para o GitHub. Eles entram no app na hora de compilar: `--dart-define-from-file=env.json`.
- A IA local não usa chave.
- Nenhum trecho deste documento contém chave real.

---

## 6. Testes automáticos

São **55 testes** (`flutter test`), todos passando. Os testes novos desta entrega cobrem o Modo Contingência, a conversa natural e a segurança das respostas:

- o payload do Ollama leva o prompt de sistema e toda a conversa (multi-turno);
- o parser lê o formato de resposta do Ollama;
- com a contingência ligada, a pergunta vai para a IA local e **não** para a nuvem;
- com a IA local desligada, o app cai na resposta simulada;
- "oi", "obrigada" e "tchau" recebem resposta na hora, sem chamar a IA;
- perguntas de verdade (mesmo começando com "oi") e nomes com erro de digitação continuam indo para a IA;
- o parser também lê a resposta do LM Studio (formato OpenAI);
- "tomei uma cartela" ou "estou passando mal" mostram na hora o SAMU (192);
- um nome de remédio escrito errado pela IA ("Losartina") é corrigido para o nome cadastrado ("Losartana").

`flutter analyze`: nenhum problema encontrado.

---

## 7. Como rodar (nuvem e IA local)

**Nuvem (padrão):**

```bash
.\rodar.bat
```

**IA local (opcional, para o Modo Contingência responder com IA de verdade):**

```bash
ollama pull llama3.2
ollama serve
```

Com o Ollama rodando, basta ligar o interruptor **Modo Contingência** no chat. Sem o Ollama, o app continua funcionando com a resposta simulada.
