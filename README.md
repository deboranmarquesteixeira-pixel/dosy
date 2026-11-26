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
| 4. API externa | Groq (formato OpenAI, grátis), Google Gemini (grátis) e Claude (opcional) |

Detalhes e diagramas UML em [ENTREGA_ARMAZENAMENTO.md](ENTREGA_ARMAZENAMENTO.md).

## Como rodar

No terminal, dentro da pasta do projeto:

```
.\rodar.bat
```

Na primeira vez ele pede a chave **grátis** do Groq (crie em https://console.groq.com/keys) e salva em `env.json` — esse arquivo está no `.gitignore` e **não vai para o GitHub**. Depois abre o app no Chrome já com dados de exemplo.

- Conta de teste: `teste@dosy.com` / `teste123`
- Sem chave: a IA funciona em modo offline (horários, estoque, emergências e bulas mais comuns)
- Opcional: `GEMINI_API_KEY` e `ANTHROPIC_API_KEY` no `env.json` (veja `env.example.json`)

## Testes

```
flutter test
```

52 testes: validações, agenda, armazenamento (camada 2), integração com as APIs com respostas simuladas (camadas 3 e 4) e todas as telas nas 9 combinações de tema e tamanho de letra.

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
docs/                     diagramas UML (SVG)
test/                     testes automáticos
```
