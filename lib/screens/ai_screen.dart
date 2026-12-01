import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_theme.dart';
import '../core/date_helpers.dart';
import '../core/dose_schedule.dart';
import '../core/validators.dart';
import '../models/app_models.dart';
import '../services/ai_service.dart';
import '../services/storage_service.dart';
import '../widgets/common_widgets.dart';

class AiBulaScreen extends StatefulWidget {
  const AiBulaScreen({super.key});

  @override
  State<AiBulaScreen> createState() => _AiBulaScreenState();
}

class _AiBulaScreenState extends State<AiBulaScreen> {
  final StorageService _db = StorageService.instance;
  final AiService _ai = AiService();
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scroll = ScrollController();

  List<ChatMessage> _messages = [];
  List<Medication> _meds = [];
  List<DoseSlot> _today = [];
  List<String> _followUps = [];
  bool _loading = false;

  /// Modo Contingência: usa a IA local (Ollama) em vez da nuvem.
  bool _modoContingencia = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      _db.getChatHistory(),
      _db.getMedications(),
      _db.getHistory(),
    ]);
    final now = DateTime.now();
    final meds = results[1] as List<Medication>;
    if (!mounted) return;
    setState(() {
      _messages = results[0] as List<ChatMessage>;
      _meds = meds;
      _today = DoseSchedule.slotsForDay(
        medications: meds,
        recordsByKey: DoseSchedule.indexRecords(results[2] as List<DoseRecord>),
        day: now,
        now: now,
      );
    });
    _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send(String text) async {
    final question = text.trim();
    if (question.isEmpty || _loading) return;
    if (question.length < 2) {
      AppSnack.error(context, 'Escreva um pouco mais sobre a sua dúvida.');
      return;
    }

    // FLUXO DO DIAGRAMA DE INTEGRAÇÃO
    // Passo 1 (Usuário → ChatScreen): a pessoa digitou e tocou em enviar.
    final previous = List<ChatMessage>.of(_messages);
    final userMessage = ChatMessage(
      text: question,
      isUser: true,
      timestamp: DateHelpers.formatDateTimeHour(DateTime.now()),
    );

    // Passo 2 (ChatScreen → StorageService): salva a pergunta no banco local
    // ANTES de chamar a IA (se o app fechar, a pergunta não se perde).
    await _db.appendChatMessage(userMessage);
    if (!mounted) return;

    // Passo 3 (ChatScreen → ApiService): mostra "Digitando..." e pede a resposta.
    setState(() {
      _messages.add(userMessage);
      _loading = true;
      _followUps = [];
      _inputCtrl.clear();
    });
    _scrollToEnd();

    // Passos 4 e 5 acontecem dentro do ApiService (HTTP POST → 200 OK com JSON).
    final reply = await _ai.ask(
      question: question,
      medications: _meds,
      todaySlots: _today,
      recentMessages: previous,
      contingencia: _modoContingencia,
    );

    // Passo 6 (ApiService → ChatScreen): resposta vira ChatMessage(isUser: false)
    // e a tela é atualizada com setState().
    final aiMessage = ChatMessage(
      text: reply.text,
      isUser: false,
      timestamp: DateHelpers.formatDateTimeHour(DateTime.now()),
    );

    // Passo 7 (→ StorageService): guarda a resposta para manter o histórico completo.
    await _db.appendChatMessage(aiMessage);
    if (!mounted) return;
    setState(() {
      _messages.add(aiMessage);
      _followUps = reply.followUps;
      _loading = false;
    });
    _scrollToEnd();
  }

  Future<void> _clearChat() async {
    final ok = await confirmDialog(
      context,
      title: 'Limpar conversa?',
      message: 'Todas as mensagens serão apagadas.',
      confirmLabel: 'Limpar',
      destructive: true,
    );
    if (!ok) return;
    await _db.clearChatHistory();
    setState(() {
      _messages = [];
      _followUps = [];
    });
  }

  @override
  Widget build(BuildContext context) {
    // Não sugere de novo a pergunta que acabou de ser feita.
    final lastQuestion = _messages
        .lastWhere(
          (m) => m.isUser,
          orElse: () => ChatMessage(text: '', isUser: true, timestamp: ''),
        )
        .text;
    final starters = AiService.starterQuestions(
      _meds,
      _today,
    ).where((q) => q != lastQuestion).toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            Text('Assistente Dosy'),
            Text(
              _modoContingencia ? 'modo contingência' : _ai.providerLabel,
              style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: 'Limpar conversa',
              onPressed: _clearChat,
              icon: Icon(Icons.delete_sweep_outlined),
            ),
        ],
      ),
      body: Column(
        children: [
          // Modo Contingência: troca a nuvem pela IA local (Ollama / LM Studio).
          Container(
            width: double.infinity,
            color: AppColors.card,
            padding: EdgeInsets.only(left: 16, right: 8),
            child: Row(
              children: [
                Icon(Icons.dns_outlined, color: AppColors.primary),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _modoContingencia
                        ? 'Modo Contingência: IA local (sem nuvem)'
                        : 'Modo Contingência (IA local)',
                    style: TextStyle(fontSize: 14),
                  ),
                ),
                Switch(
                  value: _modoContingencia,
                  onChanged: _loading
                      ? null
                      : (valor) {
                          setState(() => _modoContingencia = valor);
                          // já carrega a IA local enquanto a pessoa digita
                          if (valor) _ai.warmUpLocal(_meds, _today);
                        },
                ),
              ],
            ),
          ),
          if (!_ai.isOnlineAvailable && !_modoContingencia)
            Container(
              width: double.infinity,
              color: AppColors.late.withValues(alpha: 0.15),
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                'Modo offline: respondo sobre seus horários e os remédios mais comuns.',
                style: TextStyle(fontSize: 14, color: AppColors.late),
              ),
            ),
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: EdgeInsets.all(16),
              children: [
                _TodaySummary(slots: _today),
                SizedBox(height: 12),
                if (_messages.isEmpty) ...[
                  Text(
                    'Toque em uma pergunta ou escreva a sua:',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  SizedBox(height: 10),
                  _SuggestionChips(questions: starters, onTap: _send),
                ],
                ..._messages.map((m) => _ChatBubble(message: m)),
                if (_loading) const _TypingIndicator(),
                if (!_loading && _messages.isNotEmpty) ...[
                  SizedBox(height: 8),
                  _SuggestionChips(
                    questions: _followUps.isNotEmpty
                        ? _followUps
                        : starters.take(3).toList(),
                    onTap: _send,
                  ),
                ],
              ],
            ),
          ),
          _InputBar(
            controller: _inputCtrl,
            enabled: !_loading,
            onSend: () => _send(_inputCtrl.text),
          ),
        ],
      ),
    );
  }
}

/// Resumo automático de hoje, sempre visível no topo do chat.
class _TodaySummary extends StatelessWidget {
  final List<DoseSlot> slots;
  const _TodaySummary({required this.slots});

  @override
  Widget build(BuildContext context) {
    final done = slots.where((s) => s.isDone).length;
    final overdue = slots.where((s) => s.state == SlotState.overdue).length;
    final next = slots.where((s) => s.state == SlotState.upcoming).firstOrNull;

    final String text;
    if (slots.isEmpty) {
      text = 'Nenhuma dose agendada para hoje.';
    } else if (done == slots.length) {
      text = 'Hoje: todas as $done doses registradas. 🎉';
    } else {
      final parts = ['Hoje: $done de ${slots.length} doses'];
      if (overdue > 0) parts.add('$overdue atrasada${overdue > 1 ? 's' : ''}');
      if (next != null) {
        parts.add('próxima: ${next.medicationName} às ${next.time}');
      }
      text = parts.join(' • ');
    }

    return AppCard(
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderColor: overdue > 0 ? AppColors.late : null,
      child: Row(
        children: [
          Icon(
            Icons.today_rounded,
            color: overdue > 0 ? AppColors.late : AppColors.primary,
            size: 20,
          ),
          SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(fontSize: 14))),
        ],
      ),
    );
  }
}

class _SuggestionChips extends StatelessWidget {
  final List<String> questions;
  final ValueChanged<String> onTap;
  const _SuggestionChips({required this.questions, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: questions
          .map(
            (q) => ActionChip(
              backgroundColor: AppColors.background,
              side: BorderSide(color: AppColors.border),
              label: Text(
                q,
                style: TextStyle(color: AppColors.primary, fontSize: 14),
              ),
              onPressed: () => onTap(q),
            ),
          )
          .toList(),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final ChatMessage message;
  const _ChatBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () {
          Clipboard.setData(
            ClipboardData(
              text: message.text.replaceAll('**', '').replaceAll('_', ''),
            ),
          );
          AppSnack.info(context, 'Texto copiado.');
        },
        child: Container(
          margin: EdgeInsets.symmetric(vertical: 5),
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          constraints: BoxConstraints(
            maxWidth: math.min(MediaQuery.sizeOf(context).width * 0.85, 560),
          ),
          decoration: BoxDecoration(
            color: isUser ? AppColors.primary : AppColors.card,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(isUser ? 16 : 4),
              bottomRight: Radius.circular(isUser ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              isUser
                  ? Text(
                      message.text,
                      style: TextStyle(
                        fontSize: 15.5,
                        color: AppColors.onPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  : FormattedText(message.text),
              SizedBox(height: 4),
              Text(
                message.timestamp,
                style: TextStyle(
                  fontSize: 13,
                  color: isUser
                      ? AppColors.onPrimary.withValues(alpha: 0.75)
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mostra **negrito** (em destaque) e _itálico_ que vêm na resposta do assistente.
class FormattedText extends StatelessWidget {
  final String text;
  const FormattedText(this.text, {super.key});

  static final RegExp _pattern = RegExp(r'\*\*(.+?)\*\*|_(.+?)_');

  @override
  Widget build(BuildContext context) {
    final spans = <TextSpan>[];
    var last = 0;
    for (final m in _pattern.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start)));
      }
      if (m.group(1) != null) {
        spans.add(
          TextSpan(
            text: m.group(1),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: m.group(2),
            style: TextStyle(
              fontStyle: FontStyle.italic,
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
        );
      }
      last = m.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));

    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontSize: 15.5,
          height: 1.45,
          color: AppColors.textPrimary,
        ),
        children: spans,
      ),
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            ),
            SizedBox(width: 10),
            Text(
              'Digitando...',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onSend;
  const _InputBar({
    required this.controller,
    required this.enabled,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(12, 8, 8, 8),
      color: AppColors.card,
      child: SafeArea(
        top: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                enabled: enabled,
                minLines: 1,
                maxLines: 4,
                maxLength: Limits.chatMessageMax,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                textInputAction: TextInputAction.send,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  hintText: 'Ex: Para que serve a Losartana?',
                  fillColor: AppColors.background,
                  counterText: '',
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            SizedBox(width: 6),
            IconButton.filled(
              tooltip: 'Enviar',
              style: IconButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: Size(48, 48),
              ),
              onPressed: enabled ? onSend : null,
              icon: Icon(Icons.send_rounded, color: AppColors.onPrimary),
            ),
          ],
        ),
      ),
    );
  }
}
