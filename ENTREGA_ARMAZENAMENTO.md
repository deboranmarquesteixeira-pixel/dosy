# Dosy — Apresentação do Progresso do Projeto

**Disciplina:** Programação para Dispositivos Móveis — Centro Universitário UniBTA

**Professor:** Wilmer Jair Beltrán Zambrano

**Integrantes do grupo:**
- Debora Nogueira Marques Teixeira Aguiar
- André Luis De Sousa Santos
- Kayky Almeida de Souza
- Rafael Reis Alves
- Thainá Almeida Lopes

**Data:** 12/11/2026

---

## 1. O que é o Dosy

O **Dosy** é um aplicativo Flutter de controle de medicamentos pensado para **idosos e cuidadores**. Com ele é possível:

- cadastrar remédios com dose, horários e estoque;
- marcar cada dose como tomada, tomada com atraso ou não tomada;
- acompanhar tudo num **calendário com legenda de cores**;
- cadastrar cuidadores;
- tirar dúvidas sobre bulas com um **assistente de IA**.

Também há opções de acessibilidade: três tamanhos de letra e três temas de cor (escuro, claro e alto contraste).

Este documento descreve em detalhe o **design de armazenamento** escolhido (item pedido para esta entrega). Também mostra como o projeto segue o **Diagrama de Integração** visto em aula (etapas 2, 3 e 4).

---

## 2. Arquitetura por camadas (Diagrama de Integração)

![Figura 1 — Arquitetura em camadas (diagrama de componentes UML)](docs/diagrama_camadas.svg)

*Figura 1 — Arquitetura em camadas do Dosy (diagrama de componentes UML). Setas tracejadas = dependência («usa»); seta cheia = requisição HTTP.*

| Camada do diagrama | Arquivo(s) no projeto | Responsabilidade |
|---|---|---|
| 1. Interface e UI | `lib/screens/ai_screen.dart`, `lib/widgets/*`, `lib/models/app_models.dart` | Telas, balões do chat, modelos com POO e *null safety* |
| **2. Persistência local** | `lib/services/storage_service.dart`, `lib/services/storage_engine.dart` | Ler e gravar dados no aparelho |
| **3. Rede e API HTTP** | `lib/services/api/api_service.dart`, `api_config.dart`, `chat_response_parser.dart` | Montar o HTTP POST, enviar, tratar erros e converter o JSON em `ChatMessage` |
| **4. API externa** | (nuvem) | Groq (formato OpenAI), Google Gemini e Claude (opcional) |

O `AiService` (`lib/services/ai_service.dart`) fica **entre** a tela e a camada 3. Ele decide **o que** perguntar e quando nem precisa de internet: emergência, perguntas sobre os próprios horários e o modo offline. Já o `ApiService` sabe **como** falar com a internet.

---

## 3. Design de Armazenamento (requisito desta entrega)

### 3.1 Motor escolhido: **SharedPreferences**

O Dosy guarda tudo **no próprio aparelho**, em pares **chave → valor**, usando o pacote [`shared_preferences`](https://pub.dev/packages/shared_preferences). Listas e objetos são convertidos para **texto JSON** antes de gravar.

**Por que SharedPreferences e não Hive ou SQLite?**

| Critério | SharedPreferences ✅ | Hive | SQLite (sqflite) |
|---|---|---|---|
| Tamanho dos dados do Dosy | Pequeno: dezenas de remédios e alguns meses de histórico | Bom para médio/grande | Bom para grande |
| Funciona no Android, iOS **e Web/Chrome** | Sim | Sim | Não funciona na Web sem adaptação |
| Precisa gerar código ou criar tabelas | Não | Precisa de *adapters* | Precisa criar tabelas (SQL) |
| Consultas complexas (filtros, junções) | Não precisa no Dosy: os filtros são feitos em Dart | Limitado | Sim |
| Curva de aprendizado | Baixa | Média | Média/alta |

**Conclusão:** para o volume de dados do Dosy (uma pessoa, alguns remédios, até 180 dias de histórico), o SharedPreferences é simples, funciona em todas as plataformas que o app usa (inclusive o Chrome, onde o projeto é testado) e não exige estrutura de banco. Mesmo assim, o código foi feito para **permitir trocar o motor** no futuro (ver 3.2).

### 3.2 Padrão de projeto: serviço + motor trocável

![Figura 2 — Classes da camada de armazenamento (diagrama de classes UML)](docs/diagrama_classes_armazenamento.svg)

*Figura 2 — Diagrama de classes UML da camada de armazenamento. Triângulo vazado tracejado = realização (implementa a interface).*

- **`StorageEngine`** é um contrato: as operações básicas de ler, gravar e apagar uma chave.
- **`SharedPreferencesEngine`** é a implementação usada no app.
- **`StorageService`** é a única classe que as telas usam para guardar dados. Ela é um *singleton* (uma instância só para o app todo). Ela converte objetos ↔ JSON e aplica as regras: limites, estoque e histórico.
- **Vantagem:** para trocar por **Hive** ou **SQLite**, basta criar outra classe que implemente `StorageEngine` e chamar `StorageService.instance.useEngine(...)`. **Nenhuma tela muda.** Os testes automáticos já fazem isso com um motor "de memória" (`test/storage_layer_test.dart`).

### 3.3 O que é guardado (chaves)

| Chave | Tipo | Conteúdo |
|---|---|---|
| `dosy_clean_user_v2` | JSON (objeto) | Perfil do usuário e preferências |
| `dosy_clean_meds_v2` | JSON (lista) | Medicamentos cadastrados |
| `dosy_history_v3` | JSON (lista) | Histórico de doses (tomada, atraso, não tomada) |
| `dosy_clean_resp_v2` | JSON (lista) | Cuidadores/responsáveis |
| `dosy_clean_chat_v2` | JSON (lista) | Conversa com o assistente |
| `dosy_logged_in` | bool | Se a sessão está aberta |
| `dosy_onboarding_done` | bool | Se a tela de boas-vindas já foi vista |
| `dosy_theme` | texto | Tema de cor escolhido (escuro, claro, alto contraste) |
| `dosy_font_size` | texto | Tamanho da letra (normal, grande, muito grande) |
| `dosy_demo_loaded` | bool | Se os dados de exemplo já foram carregados (modo de teste) |

> As chaves terminam em `_v2`/`_v3` para permitir **mudar o formato no futuro** sem misturar com dados antigos.

### 3.4 Modelo dos dados (exemplos reais do JSON gravado)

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

**Registro de dose** (`DoseRecord`): cada dose é identificada por **remédio + dia + horário**.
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
`status` pode ser `taken` (no horário), `late` (mais de 30 min depois) ou `skipped` (não tomada). Doses **sem registro** em dias passados aparecem como **esquecidas** no calendário. Esse cálculo é feito na hora (`lib/core/dose_schedule.dart`) e não é gravado.

**Usuário** (`UserProfile`): a senha **não** é gravada, só o *hash*:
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

**Cuidador** (`Responsible`) e **Mensagem do chat** (`ChatMessage`):
```json
{ "id": "demo-ana", "name": "Ana Souza", "relation": "Filho(a)", "phone": "(11) 98765-4321", "email": "ana.souza@email.com", "receiveAlerts": true }
```
```json
{ "text": "**Losartana serve para controlar a pressão alta.**", "isUser": false, "timestamp": "09:41" }
```

Todos os modelos têm `toMap()` e `fromMap()` (ida e volta para JSON) e usam **null safety**: se um campo estiver faltando, entra um valor padrão em vez de travar o app.

### 3.5 Principais operações

| Operação | O que faz |
|---|---|
| `upsertMedication(med)` | Cadastra um remédio novo ou atualiza um existente (mesmo `id`). Bloqueia acima de 30 remédios. |
| `deleteMedication(id)` | Remove o remédio. O **histórico continua** no calendário. |
| `recordDose(...)` | Grava ou substitui o registro daquela dose **e atualiza o estoque**: tirou 1 ao tomar e devolve 1 se mudar para "não tomada". |
| `undoDose(...)` | Desfaz o registro e devolve a unidade ao estoque. |
| `appendChatMessage(msg)` | Acrescenta **uma** mensagem ao histórico do chat (passos 2 e 7 do diagrama). |
| `loadDemoData()` | Preenche exemplos com todos os status do calendário (para testes e apresentação). |

### 3.6 Regras, limites e robustez

- **Histórico de doses:** guarda só os **últimos 180 dias**, para o app não ficar pesado.
- **Chat:** guarda só as **60 mensagens mais recentes**.
- **Limites de cadastro:** 30 remédios, 6 horários por remédio e 5 cuidadores.
- **Dado corrompido não trava o app:** se o JSON de uma chave estiver inválido, o serviço devolve lista vazia em vez de dar erro (há teste para isso).
- **Validação antes de gravar:** todos os campos têm limite de caracteres e filtro de digitação, definidos em `lib/core/validators.dart`. Exemplos: dose só com números e no máximo 5000; telefone com máscara.

### 3.7 Segurança e privacidade

- **Senha:** gravada só como **hash SHA-256** com "sal" (e-mail + prefixo do app). Não dá para descobrir a senha olhando o armazenamento.
- **Chaves das APIs de IA:** **não** ficam no código nem no armazenamento do app. Elas vêm do arquivo `env.json`, que está no `.gitignore` e não vai para o GitHub, e entram no app na hora de compilar (`--dart-define-from-file`).
- **Dados de saúde (LGPD):** ficam **só no aparelho** da pessoa. Nada é enviado para servidor próprio. Para a IA vai apenas o texto da pergunta e a lista de remédios/horários do dia, necessários para responder.

### 3.8 Compatibilidade com versões antigas

O app lê dados gravados pela **primeira versão** do Dosy sem perdê-los:
- remédios antigos com `"dosage": "50 mg"` e `"time": "08:00, 20:00"` são convertidos para o formato novo (`doseValue`, `unit`, `times`);
- contas antigas com senha em texto puro são aceitas **uma vez** no login e, em seguida, convertidas para *hash*.

### 3.9 Onde os dados ficam fisicamente

| Plataforma | Local |
|---|---|
| Android | Arquivo XML privado do app (`shared_prefs`) |
| iOS | `NSUserDefaults` |
| Web / Chrome | `localStorage` do navegador (chaves com prefixo `flutter.`) |

> No teste pelo Chrome (`rodar.bat`), cada execução abre um navegador limpo. Por isso existe o modo de exemplos, que preenche o app automaticamente.

---

## 4. Fluxo de dados passo a passo (chat com a IA)

Implementado em `lib/screens/ai_screen.dart` (método `_send`), com cada passo comentado no código:

![Figura 3 — Fluxo do chat (diagrama de sequência UML)](docs/diagrama_sequencia.svg)

*Figura 3 — Diagrama de sequência UML dos 7 passos. Seta cheia = chamada; seta tracejada = retorno; retângulos estreitos sobre as linhas = ativação.*

| # | Origem → Destino | No Dosy |
|---|---|---|
| 1 | Usuário → ChatScreen | Campo de texto com limite de 300 caracteres e botão enviar |
| 2 | ChatScreen → StorageService | `appendChatMessage(pergunta)` **antes** de chamar a IA |
| 3 | ChatScreen → ApiService | Indicador "Digitando..." e chamada assíncrona |
| 4 | ApiService → Nuvem | `POST` com `Content-Type: application/json` e a chave no cabeçalho (`Authorization: Bearer …` na Groq/OpenAI e `x-goog-api-key` no Gemini) |
| 5 | Nuvem → ApiService | Trata 200 OK, 401 (chave errada), 429 (limite grátis) e falta de internet |
| 6 | ApiService → ChatScreen | `ChatResponseParser` lê o JSON de cada provedor e cria o `ChatMessage` |
| 7 | → StorageService | `appendChatMessage(resposta)` |

---

## 5. Camadas 3 e 4 em detalhe (Integração com IA)

- **Vários provedores, com reserva:** o `ApiService` tenta **Claude** (se houver chave paga), depois **Groq** (formato OpenAI, grátis) e depois **Gemini** (grátis). Se um falhar, tenta o próximo. Se nenhum responder, o app usa o **modo offline**, com respostas prontas para os remédios mais comuns.
- **Payloads diferentes por API:** a OpenAI/Groq usa `messages` com papéis `system`/`user`/`assistant`. O Gemini usa `systemInstruction` e `contents` com papéis `user`/`model`.
- **Modelos que saem do ar:** em 11/11/2026 a Groq aposentou os modelos Llama de conversa. O `ApiService` percebe o erro 400/404, consulta a lista atual de modelos e escolhe outro **sozinho**.
- **Respostas curtas para idosos:** o *prompt* de sistema obriga a 1ª linha a ser a resposta direta, em **negrito**, com no máximo 4 tópicos e 80 palavras.
- **Segurança:** perguntas com sinais de emergência ("tomei demais", "posso morrer") **não vão para a IA**. O app mostra na hora o SAMU (192), o Disque-Intoxicação e o CVV (188).

---

## 6. Testes automáticos

46 testes (`flutter test`), entre eles:

- **Camada 2:** gravação da pergunta e da resposta em ordem, limite de 60 mensagens, dado corrompido, estoque ao tomar a dose. Usa um motor de memória no lugar do SharedPreferences.
- **Camada 3:** montagem dos *payloads* OpenAI e Gemini e leitura do JSON das três APIs.
- **Camada 4:** respostas simuladas, troca automática de provedor, modelo aposentado e limite grátis.
- **Interface:** todas as telas abertas nas 9 combinações de tema e tamanho de letra num celular pequeno, sem nada cortado.

---

## 7. Como rodar

```bash
cd dosy_flutter
.\rodar.bat
```

Na primeira vez, o `rodar.bat` pede a chave grátis da Groq e salva no `env.json`. Conta de teste: `teste@dosy.com` / `teste123`.

---

## 8. Próximos passos

- Lembretes com **notificação** no horário de cada dose.
- Trocar o motor para **Hive** se o histórico crescer muito (já preparado pelo `StorageEngine`).
- Guardar a senha com **`flutter_secure_storage`** (chaveiro do sistema).
- Sincronizar com a nuvem (ex.: Supabase) para o cuidador ver as doses em outro celular.
