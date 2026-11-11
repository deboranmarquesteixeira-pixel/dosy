# Dosy

App em Flutter para controle de medicamentos, baseado no MedAlert.

## Como rodar

No terminal, dentro desta pasta:

```
.odar.bat
```

Na primeira vez ele pede a chave **grátis** do Groq (crie em https://console.groq.com/keys) e salva em `env.json`, que não vai para o GitHub. Depois abre o app no Chrome.

- Sem chave: a IA funciona em **modo offline** (horários, estoque, emergências e as bulas mais comuns).
- Opcional (pago): coloque também `ANTHROPIC_API_KEY` no `env.json` para usar o Claude.

Testes: `flutter test` (e `flutter test test/groq_test.dart --dart-define=GROQ_API_KEY=teste` para a parte do Groq, com respostas simuladas).

## Estrutura

```
lib/
  main.dart                 → tema, sessão e barra de navegação
  core/
    app_theme.dart          → cores e tema (AppColors)
    validators.dart         → limites (Limits), validações e filtros de digitação
    date_helpers.dart       → datas e horários (sempre 24h)
    dose_schedule.dart      → regras da agenda: tomado, atraso, esquecido
    app_settings.dart       → letra grande
  models/app_models.dart    → Usuário, Medicamento, Registro de dose, Cuidador, Chat
  services/
    database_service.dart   → salva tudo no aparelho
    auth_service.dart       → login, cadastro e troca de senha (com hash)
    ai_service.dart         → assistente de bulas
  screens/                  → uma tela (ou grupo de telas) por arquivo
  widgets/                  → componentes reaproveitados
test/widget_test.dart       → 17 testes
```

## Travas de digitação

| Campo | Regra |
|---|---|
| Nome | 3 a 50 letras, só letras e espaços |
| E-mail | formato válido, até 80 caracteres, sem espaços |
| Senha | 6 a 20 caracteres, pelo menos 1 letra e 1 número, sem espaços |
| Remédio | 2 a 40 caracteres, não pode repetir nome já cadastrado |
| Dose | só números (até 2 casas decimais), maior que 0 e até 5000 |
| Estoque | só números inteiros, até 999 |
| Instruções | até 120 caracteres |
| Horários personalizados | até 6 por remédio, sem horário repetido |
| Telefone | máscara (11) 91234-5678, 10 ou 11 dígitos |
| Pergunta para a IA | 3 a 300 caracteres |
| Limites gerais | 30 remédios, 5 cuidadores, 60 mensagens salvas no chat |

Todos os limites ficam em `lib/core/validators.dart` (classe `Limits`).

## Como a IA decide a resposta

1. **Emergência** (ex: "tomou demais", "intoxicação") → mostra SAMU 192 e Disque-Intoxicação na hora.
2. **Dados do app** ("o que falta hoje?", "próxima dose", "estoque", "que horas tomo X?") → resposta calculada na hora, sem internet.
3. **Bula** → Llama pelo Groq (grátis) ou Claude (se tiver chave) com regras: 1ª linha é a resposta direta, no máximo 4 tópicos e 80 palavras, sem cumprimentos.
4. **Sem internet/chave** → resumo offline que responde só a parte pedida (para que serve / como tomar / efeitos / álcool).

Depois de cada resposta, o app sugere as próximas perguntas sozinho.
