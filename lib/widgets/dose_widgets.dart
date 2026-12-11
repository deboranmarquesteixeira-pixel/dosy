import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/dose_schedule.dart';
import 'common_widgets.dart';

/// Cor, ícone e texto de cada situação de dose — usado na Home e no Calendário.
class SlotStyle {
  final Color color;
  final IconData icon;
  final String label;
  SlotStyle(this.color, this.icon, this.label);

  static SlotStyle of(SlotState state) {
    switch (state) {
      case SlotState.taken:
        return SlotStyle(AppColors.taken, Icons.check_circle_rounded, 'Tomado');
      case SlotState.late:
        return SlotStyle(
          AppColors.late,
          Icons.watch_later_rounded,
          'Com atraso',
        );
      case SlotState.skipped:
        return SlotStyle(AppColors.missed, Icons.cancel_rounded, 'Não tomado');
      case SlotState.missed:
        return SlotStyle(AppColors.missed, Icons.cancel_rounded, 'Esquecido');
      case SlotState.overdue:
        return SlotStyle(
          AppColors.late,
          Icons.error_outline_rounded,
          'Atrasado',
        );
      case SlotState.upcoming:
        return SlotStyle(AppColors.primary, Icons.schedule_rounded, 'Pendente');
    }
  }
}

/// Linha de uma dose com botões de ação (Home) ou só leitura (Calendário).
class DoseTile extends StatelessWidget {
  final DoseSlot slot;
  final VoidCallback? onTake;
  final VoidCallback? onSkip;
  final VoidCallback? onUndo;
  final bool compact;

  const DoseTile({
    super.key,
    required this.slot,
    this.onTake,
    this.onSkip,
    this.onUndo,
    this.compact = false,
  });

  bool get _actionable => onTake != null && slot.medication != null;

  @override
  Widget build(BuildContext context) {
    final style = SlotStyle.of(slot.state);
    final record = slot.record;
    final detail = record == null
        ? (slot.medication?.instructions ?? '')
        : '${style.label} às ${record.actionTime}';
    final subtitle = detail.isEmpty ? slot.dosage : '${slot.dosage} • $detail';
    final timeText = Text(
      slot.time,
      maxLines: 1,
      softWrap: false,
      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
    );
    // Com a letra "Muito grande" não cabe uma coluna só para o horário:
    // ele passa para cima do nome do remédio, sem quebrar em "07:0" / "0".
    final stacked = MediaQuery.textScalerOf(context).scale(1) >= 1.3;

    return AppCard(
      padding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: compact ? 10 : 14,
      ),
      borderColor: slot.state == SlotState.overdue
          ? AppColors.late
          : (slot.isDone ? AppColors.taken.withValues(alpha: 0.5) : null),
      child: Row(
        children: [
          if (!stacked) ...[
            // Largura mínima de 52, mas cresce com a letra para o horário
            // nunca quebrar em duas linhas.
            ConstrainedBox(
              constraints: BoxConstraints(minWidth: 52),
              child: Column(
                children: [
                  timeText,
                  SizedBox(height: 4),
                  Icon(style.icon, color: style.color, size: 20),
                ],
              ),
            ),
            Container(
              width: 1,
              height: 38,
              color: AppColors.border,
              margin: EdgeInsets.symmetric(horizontal: 10),
            ),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (stacked) ...[
                  Row(
                    children: [
                      Icon(style.icon, color: style.color, size: 20),
                      SizedBox(width: 6),
                      timeText,
                    ],
                  ),
                  SizedBox(height: 2),
                ],
                Text(
                  slot.medicationName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    decoration: slot.isDone ? TextDecoration.lineThrough : null,
                    decorationColor: AppColors.textSecondary,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (!_actionable || compact) ...[
                  SizedBox(height: 4),
                  StatusChip(label: style.label, color: style.color),
                ],
                // Letra muito grande: os botões descem para baixo do nome,
                // usando a largura toda do cartão.
                if (stacked && _actionable && !compact) ...[
                  SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: _actions(style),
                  ),
                ],
              ],
            ),
          ),
          if (!stacked && _actionable && !compact) _actions(style),
        ],
      ),
    );
  }

  Widget _actions(SlotStyle style) {
    if (slot.record != null) {
      return IconButton(
        tooltip: 'Desfazer',
        onPressed: onUndo,
        icon: Icon(Icons.undo_rounded, color: AppColors.textSecondary),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Não vou tomar',
          onPressed: onSkip,
          icon: Icon(Icons.close_rounded, color: AppColors.textSecondary),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: Size(76, 42),
            padding: EdgeInsets.symmetric(horizontal: 14),
          ),
          onPressed: onTake,
          child: Text('Tomar'),
        ),
      ],
    );
  }
}
