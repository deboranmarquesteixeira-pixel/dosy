# Dosy: Entrega 1, Avanço do Projeto

**Disciplina:** Programação para Dispositivos Móveis, Centro Universitário UniBTA

**Professor:** Wilmer Jair Beltrán Zambrano

**Integrantes do grupo:**

- Debora Nogueira Marques Teixeira Aguiar
- Kayky Almeida de Souza
- Thainá Almeida Lopes

**Repositório:** https://github.com/deboranmarquesteixeira-pixel/dosy

**Data:** 13/11/2026

---

## Sumário

1. O que é o Dosy
2. Telas e funcionalidades
3. Arquitetura por camadas (Diagrama de Integração)
4. Design de armazenamento
5. Fluxo de dados do chat (7 passos)
6. Integração com a IA (camadas 3 e 4)
7. Código: estrutura e trechos principais
8. Validações e acessibilidade
9. Testes automáticos
10. Como rodar
11. Próximos passos

---

## 1. O que é o Dosy

O **Dosy** é um aplicativo Flutter para controle de medicamentos, pensado para **idosos e cuidadores**. Ele foi baseado no MedAlert e resolve um problema comum: esquecer de tomar um remédio, tomar fora do horário ou não saber se ainda há estoque.

Com o Dosy é possível:

- cadastrar remédios com dose, horários e estoque;
- marcar cada dose como **tomada**, **tomada com atraso** ou **não tomada**. O estoque diminui sozinho;
- acompanhar tudo num **calendário com legenda de cores**;
- cadastrar **cuidadores**;
- tirar dúvidas sobre bulas com um **assistente de IA** (balão flutuante);
- ajustar o **tamanho da letra** e o **tema de cor** para quem enxerga pouco.

O app funciona em **celular e computador** (layout responsivo). No computador, a barra de navegação passa para a lateral.

**Tecnologias:** Flutter 3 / Dart 3, Material 3, `shared_preferences` (armazenamento local), `http` (integração com APIs), `crypto` (hash da senha).

---

## 2. Telas e funcionalidades

As imagens abaixo foram capturadas do app rodando, com os dados de exemplo carregados.

| Início | Remédios | Agenda |
|---|---|---|
| ![Tela inicial](docs/telas/inicio.png) | ![Lista de remédios](docs/telas/remedios.png) | ![Calendário](docs/telas/agenda.png) |
| Progresso e doses do dia, com os botões "Tomar" e "✕" (não tomei) | Remédios cadastrados, dose, horários e estoque | Calendário compacto com legenda de cores |

| Assistente de IA | Perfil | Acessibilidade |
|---|---|---|
| ![Assistente de IA](docs/telas/assistente.png) | ![Perfil](docs/telas/perfil.png) | ![Acessibilidade](docs/telas/acessibilidade.png) |
| Chat sobre bulas, aberto pelo balão flutuante (no print, em modo offline) | Conta, cuidadores, lembretes e senha | 3 tamanhos de letra e 3 temas |

**Resumo das funcionalidades:**

| Área | O que faz |
|---|---|
| Conta | Boas-vindas, cadastro, login, troca de senha e saída. Senha guardada só como *hash* |
| Remédios | Cadastrar, editar e excluir. Horários automáticos (1x a 4x ao dia) ou personalizados (até 6). Estoque com aviso quando está acabando |
| Doses do dia | Marcar tomada, com atraso (mais de 30 min depois) ou não tomada. Desfazer. O estoque é ajustado sozinho |
| Agenda | Calendário do mês com a cor de cada dia: tudo tomado, com atraso, esquecido, em andamento ou agendado. Seletor de mês e ano. Detalhe das doses ao tocar no dia |
| Assistente de IA | Respostas curtas sobre bulas, horários e estoque. Emergências mostram o SAMU (192), o Disque-Intoxicação e o CVV (188) na hora |
| Cuidadores | Até 5 cuidadores, com telefone e e-mail |
| Acessibilidade | Letra normal, grande ou muito grande. Tema escuro, claro ou alto contraste |

---

## 3. Arquitetura por camadas (Diagrama de Integração)

O projeto segue o **Diagrama de Integração** visto em aula. As etapas 2, 3 e 4 são o foco desta entrega.

![Figura 1: Arquitetura em camadas (diagrama de componentes UML)](docs/diagrama_camadas.svg)

*Figura 1: Arquitetura em camadas do Dosy (diagrama de componentes UML). Setas tracejadas indicam dependência («usa»). A seta cheia indica a requisição HTTP.*

| Camada do diagrama | Arquivo(s) no projeto | Responsabilidade |
|---|---|---|
| 1. Interface e UI | `lib/screens/*`, `lib/widgets/*`, `lib/models/app_models.dart` | Telas, balões do chat, modelos com POO e *null safety* |
| **2. Persistência local** | `lib/services/storage_service.dart`, `lib/services/storage_engine.dart` | Ler e gravar dados no aparelho |
| **3. Rede e API HTTP** | `lib/services/api/api_service.dart`, `api_config.dart`, `chat_response_parser.dart` | Montar o HTTP POST, enviar, tratar erros e converter o JSON em `ChatMessage` |
| **4. API externa** | (nuvem) | Groq (formato OpenAI), Google Gemini e Claude (opcional) |

O `AiService` (`lib/services/ai_service.dart`) fica **entre** a tela e a camada 3. Ele decide **o que** perguntar e quando a internet nem é necessária: emergências, perguntas sobre os próprios horários e o modo offline. Já o `ApiService` sabe **como** conversar com a internet.

---

## 4. Design de armazenamento

### 4.1 Motor escolhido: SharedPreferences

O Dosy guarda tudo **no próprio aparelho**, em pares **chave → valor**, usando o pacote [`shared_preferences`](https://pub.dev/packages/shared_preferences). Antes de gravar, listas e objetos são convertidos para **texto JSON**.

**Por que SharedPreferences e não Hive ou SQLite?**

| Critério | SharedPreferences (escolhido) | Hive | SQLite (sqflite) |
|---|---|---|---|
| Tamanho dos dados do Dosy | Pequeno: dezenas de remédios e alguns meses de histórico | Bom para médio/grande | Bom para grande |
| Funciona no Android, iOS **e Web/Chrome** | Sim | Sim | Não funciona na Web sem adaptação |
| Precisa gerar código ou criar tabelas | Não | Precisa de *adapters* | Precisa criar tabelas (SQL) |
| Consultas complexas (filtros, junções) | Não são necessárias: os filtros são feitos em Dart | Limitado | Sim |
| Curva de aprendizado | Baixa | Média | Média/alta |

**Conclusão:** o volume de dados do Dosy é pequeno: uma pessoa, alguns remédios e até 180 dias de histórico. Para isso, o SharedPreferences é simples, funciona em todas as plataformas que o app usa (inclusive o Chrome, onde o projeto é testado) e não exige estrutura de banco. Mesmo assim, o código permite **trocar o motor** no futuro (ver 4.2).

### 4.2 Padrão de projeto: serviço + motor trocável

![Figura 2: Classes da camada de armazenamento (diagrama de classes UML)](docs/diagrama_classes_armazenamento.svg)

*Figura 2: Diagrama de classes UML da camada de armazenamento. O triângulo vazado tracejado indica realização (implementa a interface).*

- **`StorageEngine`** é um contrato com as operações básicas: ler, gravar e apagar uma chave.
- **`SharedPreferencesEngine`** é a implementação usada no app.
- **`StorageService`** é a única classe que as telas usam para guardar dados. É um *singleton* (uma instância só para o app todo). Converte objetos em JSON e aplica as regras: limites, estoque e histórico.
- **Vantagem:** para trocar por **Hive** ou **SQLite**, basta criar outra classe que implemente `StorageEngine` e chamar `StorageService.instance.useEngine(...)`. **Nenhuma tela muda.** Os testes automáticos já fazem isso com um motor "de memória".

### 4.3 O que é guardado (chaves)

| Chave | Tipo | Conteúdo |
|---|---|---|
| `dosy_clean_user_v2` | JSON (objeto) | Perfil do usuário e preferências |
| `dosy_clean_meds_v2` | JSON (lista) | Medicamentos cadastrados |
| `dosy_history_v3` | JSON (lista) | Histórico de doses (tomada, atraso, não tomada) |
| `dosy_clean_resp_v2` | JSON (lista) | Cuidadores |
| `dosy_clean_chat_v2` | JSON (lista) | Conversa com o assistente |
| `dosy_logged_in` | bool | Se a sessão está aberta |
| `dosy_onboarding_done` | bool | Se a tela de boas-vindas já foi vista |
| `dosy_theme` | texto | Tema de cor escolhido |
| `dosy_font_size` | texto | Tamanho da letra |
| `dosy_demo_loaded` | bool | Se os dados de exemplo já foram carregados |

> As chaves terminam em `_v2`/`_v3` para permitir **mudar o formato no futuro** sem misturar com dados antigos.

### 4.4 Modelo dos dados (exemplos do JSON gravado)

**Medicamento** (`Medication`):
```json
{
  "id": "1731320400000000",
  "name": "Losartana",
  "doseValue": "50",
  "unit": "mg",
  "times": ["08:00", "20:00"],
  "frequency": "2x ao dia (12 em 12h)",
  "instructions": "Tomar com um copo de água",
  "stock": 40,
  "startDate": "2026-10-01"
}
```

**Registro de dose** (`DoseRecord`). Cada dose é identificada por **remédio + dia + horário**:
```json
{
  "id": "1731322200000000",
  "medicationId": "1731320400000000",
  "medicationName": "Losartana",
  "dosage": "50 mg",
  "date": "2026-11-11",
  "scheduledTime": "08:00",
  "actionTime": "09:10",
  "status": "late"
}
```
O campo `status` pode ser `taken` (no horário), `late` (mais de 30 min depois) ou `skipped` (não tomada). Doses **sem registro** em dias passados aparecem como **esquecidas** no calendário. Esse cálculo é feito na hora (`lib/core/dose_schedule.dart`) e não é gravado.

**Usuário** (`UserProfile`). A senha **não** é gravada, só o *hash*:
```json
{
  "name": "Maria Teste",
  "email": "teste@dosy.com",
  "phone": "(11) 98765-4321",
  "role": "Paciente",
  "passwordHash": "9f2c…(SHA-256)",
  "notificationsEnabled": true,
  "soundEnabled": true,
  "vibrationEnabled": true
}
```

Todos os modelos têm `toMap()` e `fromMap()` (ida e volta para JSON) e usam **null safety**: se um campo estiver faltando, entra um valor padrão em vez de travar o app.

### 4.5 Principais operações

| Operação | O que faz |
|---|---|
| `upsertMedication(med)` | Cadastra um remédio novo ou atualiza um existente (mesmo `id`). Bloqueia acima de 30 remédios |
| `deleteMedication(id)` | Remove o remédio. O **histórico continua** no calendário |
| `recordDose(...)` | Grava ou substitui o registro daquela dose **e atualiza o estoque** |
| `undoDose(...)` | Desfaz o registro e devolve a unidade ao estoque |
| `appendChatMessage(msg)` | Acrescenta **uma** mensagem ao histórico do chat (passos 2 e 7 do diagrama) |
| `loadDemoData()` | Preenche exemplos com todos os status do calendário (para testes e apresentação) |

### 4.6 Regras, limites e segurança

- **Histórico de doses:** guarda só os **últimos 180 dias**. **Chat:** guarda só as **60 mensagens mais recentes**.
- **Limites de cadastro:** 30 remédios, 6 horários por remédio e 5 cuidadores.
- **Dado corrompido não trava o app:** se o JSON de uma chave estiver inválido, o serviço devolve uma lista vazia em vez de dar erro.
- **Senha:** gravada só como **hash SHA-256** com "sal" (e-mail + prefixo do app).
- **Chaves das APIs de IA:** **não** ficam no código. Elas vêm do arquivo `env.json`, que está no `.gitignore` e não vai para o GitHub, e entram no app na hora de compilar (`--dart-define-from-file`).
- **Dados de saúde (LGPD):** ficam **só no aparelho**. Para a IA vai apenas o texto da pergunta e a lista de remédios e horários do dia.
- **Compatibilidade:** o app lê dados da primeira versão do Dosy (formato antigo de dose e horário) e converte senhas antigas em texto puro para *hash* no primeiro login.

### 4.7 Onde os dados ficam fisicamente

| Plataforma | Local |
|---|---|
| Android | Arquivo XML privado do app (`shared_prefs`) |
| iOS | `NSUserDefaults` |
| Web / Chrome | `localStorage` do navegador (chaves com prefixo `flutter.`) |

---

## 5. Fluxo de dados do chat (7 passos)

O fluxo está implementado em `lib/screens/ai_screen.dart` (método `_send`), com cada passo comentado no código:

![Figura 3: Fluxo do chat (diagrama de sequência UML)](docs/diagrama_sequencia.svg)

*Figura 3: Diagrama de sequência UML dos 7 passos. Seta cheia indica uma chamada, seta tracejada indica um retorno e os retângulos estreitos indicam ativação.*

| # | Origem → Destino | No Dosy |
|---|---|---|
| 1 | Usuário → ChatScreen | Campo de texto com limite de 300 caracteres e botão enviar |
| 2 | ChatScreen → StorageService | `appendChatMessage(pergunta)` **antes** de chamar a IA |
| 3 | ChatScreen → ApiService | Indicador "Digitando..." e chamada assíncrona |
| 4 | ApiService → Nuvem | `POST` com `Content-Type: application/json` e a chave no cabeçalho |
| 5 | Nuvem → ApiService | Trata 200 OK, 401 (chave errada), 429 (limite grátis) e falta de internet |
| 6 | ApiService → ChatScreen | `ChatResponseParser` lê o JSON de cada provedor e cria o `ChatMessage` |
| 7 | → StorageService | `appendChatMessage(resposta)` |

---

## 6. Integração com a IA (camadas 3 e 4)

- **Vários provedores, com reserva:** o `ApiService` tenta **Claude** (se houver chave paga), depois **Groq** (formato OpenAI, grátis) e depois **Gemini** (grátis). Se um falhar, tenta o próximo. Se nenhum responder, o app usa o **modo offline**, com respostas prontas para os remédios mais comuns.
- **Payloads diferentes por API:** a Groq usa `messages` com papéis `system`/`user`/`assistant`. O Gemini usa `systemInstruction` e `contents` com papéis `user`/`model`.
- **Modelos que saem do ar:** se a API responder 400 ou 404 por causa do modelo, o `ApiService` consulta a lista atual de modelos e escolhe outro **sozinho**.
- **Respostas curtas para idosos:** o *prompt* de sistema obriga a primeira linha a ser a resposta direta, em **negrito**, com no máximo 4 tópicos e 80 palavras.
- **Segurança:** perguntas com sinais de emergência ("tomei demais", "posso morrer") **não vão para a IA**. O app mostra na hora o SAMU (192), o Disque-Intoxicação e o CVV (188).

---

## 7. Código: estrutura e trechos principais

### 7.1 Estrutura de pastas

```
lib/
  main.dart               tema, sessão, navegação e balão da IA
  core/                   tema, validações (Limits), datas, regras da agenda, acessibilidade
  models/app_models.dart  Usuário, Medicamento, Registro de dose, Cuidador, ChatMessage
  services/
    storage_service.dart  camada 2: lê e grava no aparelho
    storage_engine.dart   camada 2: motor (SharedPreferences), trocável
    api/                  camada 3: ApiService, configuração e JSON Parser
    ai_service.dart       regras do assistente (emergência, dados do app, offline)
    auth_service.dart     login, cadastro e senha com hash
  screens/                telas
  widgets/                componentes reaproveitados
docs/                     diagramas UML e imagens das telas
test/                     testes automáticos
```

### 7.2 Camada 2: o contrato do motor de armazenamento

`lib/services/storage_engine.dart`
```dart
abstract class StorageEngine {
  Future<String?> readString(String key);
  Future<void> writeString(String key, String value);
  Future<bool?> readBool(String key);
  Future<void> writeBool(String key, bool value);
  Future<void> remove(String key);
}

class SharedPreferencesEngine implements StorageEngine {
  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  @override
  Future<String?> readString(String key) async => (await _prefs).getString(key);

  @override
  Future<void> writeString(String key, String value) async =>
      (await _prefs).setString(key, value);
  // readBool, writeBool e remove seguem o mesmo padrão
}
```

### 7.3 Camada 2: gravar um remédio respeitando o limite

`lib/services/storage_service.dart`
```dart
Future<void> upsertMedication(Medication med) async {
  final meds = await getMedications();
  final index = meds.indexWhere((m) => m.id == med.id);
  if (index >= 0) {
    meds[index] = med;              // já existe: atualiza
  } else {
    if (meds.length >= Limits.maxMedications) {
      throw StateError('Limite de ${Limits.maxMedications} medicamentos atingido.');
    }
    meds.add(med);                  // novo: acrescenta
  }
  await saveMedications(meds);      // converte para JSON e grava
}
```

### 7.4 Camada 3: envio com troca automática de provedor

`lib/services/api/api_service.dart`
```dart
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
      AiProvider.openAiCompatible =>
          await _sendOpenAiCompatible(systemPrompt, messages),
      AiProvider.gemini => await _sendGemini(systemPrompt, messages),
    };
    if (result.ok) return result;   // deu certo: devolve a resposta
    lastFailure = result.failure ?? lastFailure;
  }
  return ApiResult.failed(lastFailure);  // nenhum respondeu: modo offline
}
```

### 7.5 Camada 1: os 7 passos dentro da tela do chat

`lib/screens/ai_screen.dart` (resumido)
```dart
Future<void> _send(String text) async {
  // Passo 1: o usuário digitou e tocou em enviar.
  final userMessage = ChatMessage(text: question, isUser: true, timestamp: agora);

  // Passo 2: salva a pergunta ANTES de chamar a IA.
  await _db.appendChatMessage(userMessage);

  // Passo 3: mostra "Digitando..." e pede a resposta.
  setState(() { _messages.add(userMessage); _loading = true; });

  // Passos 4 e 5 acontecem dentro do ApiService (HTTP POST → 200 OK com JSON).
  final reply = await _ai.ask(question: question, medications: _meds, ...);

  // Passo 6: a resposta vira ChatMessage(isUser: false) e a tela é atualizada.
  final aiMessage = ChatMessage(text: reply.text, isUser: false, timestamp: agora);

  // Passo 7: guarda a resposta para manter o histórico completo.
  await _db.appendChatMessage(aiMessage);
  setState(() { _messages.add(aiMessage); _loading = false; });
}
```

O código completo está no repositório do GitHub (link no início deste documento).

---

## 8. Validações e acessibilidade

**Todos os limites ficam num lugar só** (`lib/core/validators.dart`, classe `Limits`). Para mudar um limite, basta mudar ali.

| Campo | Regra |
|---|---|
| Nome da pessoa | 3 a 50 caracteres, só letras e espaços |
| E-mail | Até 80 caracteres, formato `nome@email.com` |
| Senha | 6 a 20 caracteres, com letra e número |
| Telefone | Máscara `(11) 98765-4321`, 11 dígitos |
| Nome do remédio | 2 a 40 caracteres |
| Dose | Só números, até 6 caracteres e no máximo 5000 |
| Instruções | Até 120 caracteres |
| Estoque | Só números, até 999 |
| Pergunta no chat | Até 300 caracteres |

Além da mensagem de erro, os campos **bloqueiam a digitação** de caracteres inválidos (por exemplo, letras no campo de dose).

**Acessibilidade (pensada para idosos):**

- 3 tamanhos de letra: normal, grande e muito grande. A escolha já aparece na tela de boas-vindas;
- 3 temas: escuro, claro e alto contraste (preto e amarelo);
- botões grandes, textos curtos e respostas da IA com no máximo 80 palavras.

---

## 9. Testes automáticos

São **46 testes** (`flutter test`), todos passando:

- **Camada 2:** gravação da pergunta e da resposta em ordem, limite de 60 mensagens, dado corrompido e estoque ao tomar a dose. Usa um motor de memória no lugar do SharedPreferences;
- **Camada 3:** montagem dos *payloads* OpenAI e Gemini e leitura do JSON das três APIs;
- **Camada 4:** respostas simuladas, troca automática de provedor, modelo aposentado e limite grátis;
- **Interface:** todas as telas abertas nas 9 combinações de tema e tamanho de letra num celular pequeno, sem nada cortado;
- **Regras:** validações dos campos, cálculo da agenda e dados de exemplo.

---

## 10. Como rodar

```bash
git clone https://github.com/deboranmarquesteixeira-pixel/dosy.git
cd dosy
flutter pub get
.\rodar.bat
```

- Na primeira vez, o `rodar.bat` pede a chave grátis da Groq (https://console.groq.com/keys) e a salva no `env.json`, que não vai para o GitHub.
- O app abre no Chrome já com dados de exemplo. Conta de teste: `teste@dosy.com` / `teste123`.
- Sem chave, o assistente funciona em **modo offline**.
- Para rodar os testes: `flutter test`.

---

## 11. Próximos passos

- Lembretes com **notificação** no horário de cada dose (`flutter_local_notifications`).
- Trocar o motor para **Hive** se o histórico crescer muito (o `StorageEngine` já permite).
- Guardar a senha com **`flutter_secure_storage`** (chaveiro do sistema).
- Sincronizar com a nuvem (por exemplo, Supabase) para o cuidador ver as doses em outro celular.
