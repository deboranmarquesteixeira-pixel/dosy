# Dosy

Aplicativo Flutter de controle de medicamentos para **idosos e cuidadores**.
Projeto da disciplina **Programação para Dispositivos Móveis — UniBTA**.

**Integrantes:** Debora Nogueira Marques Teixeira Aguiar · Kayky Almeida de Souza · Thainá Almeida Lopes

**Entrega 2 (arquitetura híbrida Nuvem + IA local, Modo Contingência e evidências):** [ENTREGA_2.md](ENTREGA_2.md)

**Entrega 1 completa (telas, arquitetura, armazenamento, diagramas UML, código e testes):** [ENTREGA_1.md](ENTREGA_1.md)

**Design de armazenamento (detalhado):** [ENTREGA_ARMAZENAMENTO.md](ENTREGA_ARMAZENAMENTO.md)

## Funcionalidades

- Cadastro de remédios com dose, horários automáticos (1x a 4x ao dia ou personalizados) e estoque
- Doses do dia: tomada, com atraso ou não tomada — o estoque diminui sozinho
- Calendário compacto com legenda de cores e seletor de mês/ano
- Assistente de bulas com IA (balão flutuante), respostas curtas e diretas, com Modo Contingência (IA local via Ollama)
- Cuidadores, troca de senha e acessibilidade: 3 tamanhos de letra e 3 temas (escuro, claro, alto contraste)
- Layout para celular e computador

## Arquitetura (Diagrama de Integração)

| Camada | Onde está |
|---|---|
| 1. Interface e UI | `lib/screens/`, `lib/widgets/`, `lib/models/` |
| 2. Persistência local | `lib/services/storage_service.dart` + `storage_engine.dart` (SharedPreferences) |
| 3. Rede e API HTTP | `lib/services/api/` — `ApiService`, payloads e `ChatResponseParser` |
| 4. Provedores de IA | Nuvem: Groq (formato OpenAI, grátis), Google Gemini (grátis) e Claude (opcional). Local: Ollama ou LM Studio (Modo Contingência) |

Detalhes e diagramas UML em [ENTREGA_1.md](ENTREGA_1.md), [ENTREGA_2.md](ENTREGA_2.md) e [ENTREGA_ARMAZENAMENTO.md](ENTREGA_ARMAZENAMENTO.md).

## Como replicar o projeto do zero

### 1. Pré-requisitos

| Programa | Para quê | Onde baixar |
|---|---|---|
| **Git** | Baixar o projeto | https://git-scm.com/downloads |
| **Flutter 3.35 ou mais novo** (Dart 3.9+) | Compilar e rodar o app. Testado com o Flutter 3.47.7 | https://docs.flutter.dev/get-started/install |
| **Google Chrome** | Rodar o app no computador | https://www.google.com/chrome |
| Android Studio (opcional) | Rodar num celular Android ou emulador | https://developer.android.com/studio |
| Ollama (opcional) | IA local do Modo Contingência | https://ollama.com/download |

Para conferir se o Flutter está pronto:

```bash
flutter doctor
```

No Windows, se o `flutter pub get` pedir, ative o **Modo de Desenvolvedor** em Configurações → Sistema → Para desenvolvedores.

### 2. Baixar o projeto e as dependências

```bash
git clone https://github.com/deboranmarquesteixeira-pixel/dosy.git
cd dosy
flutter pub get
```

### 3. Configurar a chave da IA (grátis)

A chave **não fica no código**. Ela vai num arquivo `env.json`, que está no `.gitignore` e nunca vai para o GitHub.

1. Crie uma chave grátis da Groq em https://console.groq.com/keys (começa com `gsk_`).
2. Copie o modelo do arquivo:
   - Windows: `copy env.example.json env.json`
   - Mac / Linux: `cp env.example.json env.json`
3. Abra o `env.json` e cole a chave no lugar de `cole_sua_chave_aqui`:

```json
{
  "GROQ_API_KEY": "gsk_...",
  "GEMINI_API_KEY": "",
  "ANTHROPIC_API_KEY": ""
}
```

`GEMINI_API_KEY` (grátis, em https://aistudio.google.com/apikey) e `ANTHROPIC_API_KEY` (paga) são opcionais. Sem nenhuma chave, o app funciona em **modo offline**: horários, estoque, emergências e as bulas mais comuns.

### 4. Rodar no Chrome

**Windows (atalho):** o `rodar.bat` faz os passos 3 e 4 sozinho. Ele pede a chave na primeira vez.

```bash
.
odar.bat
```

**Qualquer sistema (Windows, Mac ou Linux):**

```bash
flutter run -d chrome --dart-define-from-file=env.json --dart-define=DEMO_DATA=true
```

- `DEMO_DATA=true` abre o app já preenchido com remédios, histórico de doses e cuidadores de exemplo.
- Conta de teste: `teste@dosy.com` / `teste123`. Também dá para criar uma conta nova na tela de cadastro.

### 5. Modo Contingência com IA local (opcional)

Com o Ollama instalado, baixe o modelo uma vez:

```bash
ollama pull llama3.2
```

Deixe o Ollama aberto (ele roda em `http://localhost:11434`). No app, abra o assistente (balão do robô) e ligue o interruptor **Modo Contingência**. A resposta vem da IA local, sem internet e sem chave. Se o Ollama estiver desligado, o app usa a resposta simulada do modo offline.

Para usar outro endereço ou o **LM Studio**, informe na hora de rodar:

```bash
# Ollama em outro computador da rede
flutter run -d chrome --dart-define-from-file=env.json --dart-define=LOCAL_AI_URL=http://192.168.0.10:11434/api/chat

# LM Studio (servidor local ligado, com um modelo carregado)
flutter run -d chrome --dart-define-from-file=env.json --dart-define=LOCAL_AI_URL=http://localhost:1234/v1/chat/completions --dart-define=LOCAL_AI_MODEL=nome-do-modelo
```

Para o Ollama aceitar conexões de outro computador, rode o servidor com `OLLAMA_HOST=0.0.0.0` e libere a origem do app com `OLLAMA_ORIGINS=*`.

### 6. Rodar num celular Android (opcional)

1. No celular: **Configurações → Sobre o telefone**, toque 7 vezes em "Número da versão" e ative a **Depuração USB** nas Opções do desenvolvedor.
2. Ligue o celular no computador pelo cabo e aceite a permissão na tela do celular.
3. Confira se ele aparece e rode:

```bash
flutter devices
flutter run --dart-define-from-file=env.json --dart-define=DEMO_DATA=true
```

Para gerar o instalador (`.apk`):

```bash
flutter build apk --dart-define-from-file=env.json
```

O arquivo fica em `build/app/outputs/flutter-apk/app-release.apk`.

> No celular, a IA local precisa do endereço do computador na rede (`LOCAL_AI_URL`), porque `localhost` aponta para o próprio celular. No **emulador** do Android Studio, o computador é `10.0.2.2`:
>
> ```bash
> flutter run --dart-define-from-file=env.json --dart-define=DEMO_DATA=true --dart-define=LOCAL_AI_URL=http://10.0.2.2:11434/api/chat
> ```
>
> A IA local roda no processador do computador (sem placa de vídeo dedicada). Ao ligar o Modo Contingência, o app já carrega o modelo; depois disso cada resposta leva de 3 a 12 segundos, e o app espera até 20 segundos antes de usar a resposta simulada.

### 7. Testes e verificação do código

```bash
flutter analyze
flutter test
```

56 testes: validações, agenda, armazenamento (camada 2), integração com as APIs com respostas simuladas (camadas 3 e 4), Modo Contingência, conversa natural do assistente, correção de nomes de remédio e todas as telas nas 9 combinações de tema e tamanho de letra.

### Problemas comuns

| Problema | Solução |
|---|---|
| `flutter` não é reconhecido | Instale o Flutter e adicione a pasta `flutter/bin` ao PATH. Feche e abra o terminal. |
| O assistente diz "modo offline" | Falta a chave no `env.json`, ou o app foi rodado sem `--dart-define-from-file=env.json`. |
| "O assistente atingiu o limite grátis" | O plano grátis da Groq tem limite por minuto. Espere um pouco ou adicione a `GEMINI_API_KEY`. |
| Modo Contingência sempre com resposta simulada | O Ollama não está aberto, ou o modelo não foi baixado (`ollama pull llama3.2`). |
| O app abre sem os dados de exemplo | Rode com `--dart-define=DEMO_DATA=true`, ou use Perfil → "Carregar dados de teste". |

## Estrutura

```
lib/
  main.dart               tema, sessão, navegação e balão da IA
  core/                   tema, validações (Limits), datas, regras da agenda, acessibilidade
  models/app_models.dart  Usuário, Medicamento, Registro de dose, Cuidador, ChatMessage
  services/
    storage_service.dart  camada 2 — lê e grava no aparelho
    storage_engine.dart   camada 2 — motor (SharedPreferences), trocável
    api/                  camada 3 — ApiService, configuração e JSON Parser
    ai_service.dart       regras do assistente (emergência, dados do app, offline)
    auth_service.dart     login, cadastro e senha com hash
  screens/                telas
  widgets/                componentes reaproveitados
docs/                     diagramas UML (SVG) e imagens das telas
test/                     testes automáticos
```
