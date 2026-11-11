import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/date_helpers.dart';
import '../core/dose_schedule.dart';
import '../models/app_models.dart';
import '../services/storage_service.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dose_widgets.dart';

/// Cor de cada situação do dia (a mesma usada na legenda).
class DayStyle {
  DayStyle._();

  static Color? color(DayStatus status) {
    switch (status) {
      case DayStatus.allTaken:
        return AppColors.taken;
      case DayStatus.withLate:
        return AppColors.late;
      case DayStatus.missed:
        return AppColors.missed;
      case DayStatus.pending:
        return AppColors.primary;
      case DayStatus.future:
        return AppColors.pending;
      case DayStatus.none:
        return null;
    }
  }

  static const List<(DayStatus, String)> legend = [
    (DayStatus.allTaken, 'Tudo tomado'),
    (DayStatus.withLate, 'Com atraso'),
    (DayStatus.missed, 'Esquecido'),
    (DayStatus.pending, 'Em andamento'),
    (DayStatus.future, 'Agendado'),
  ];
}

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final StorageService _db = StorageService.instance;
  late DateTime _month;
  late DateTime _selected;
  List<Medication> _meds = [];
  Map<String, DoseRecord> _records = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _selected = DateHelpers.dateOnly(now);
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait([_db.getMedications(), _db.getHistory()]);
    if (!mounted) return;
    setState(() {
      _meds = results[0] as List<Medication>;
      _records = DoseSchedule.indexRecords(results[1] as List<DoseRecord>);
      _loading = false;
    });
  }

  List<DoseSlot> _slotsOf(DateTime day, DateTime now) =>
      DoseSchedule.slotsForDay(
        medications: _meds,
        recordsByKey: _records,
        day: day,
        now: now,
      );

  void _changeMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
      final today = DateTime.now();
      _selected = (_month.year == today.year && _month.month == today.month)
          ? DateHelpers.dateOnly(today)
          : DateTime(_month.year, _month.month, 1);
    });
  }

  Future<void> _pickMonth() async {
    final picked = await showMonthYearPicker(context, _month);
    if (picked == null || !mounted) return;
    final today = DateTime.now();
    setState(() {
      _month = picked;
      _selected = (picked.year == today.year && picked.month == today.month)
          ? DateHelpers.dateOnly(today)
          : DateTime(picked.year, picked.month, 1);
    });
  }

  void _goToToday() {
    final now = DateTime.now();
    setState(() {
      _month = DateTime(now.year, now.month);
      _selected = DateHelpers.dateOnly(now);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final now = DateTime.now();
    final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
    final days = List.generate(
      daysInMonth,
      (i) => DateTime(_month.year, _month.month, i + 1),
    );
    final slotsByDay = {for (final d in days) d.day: _slotsOf(d, now)};
    final statusByDay = {
      for (final d in days)
        d.day: DoseSchedule.dayStatus(slotsByDay[d.day]!, d, now),
    };

    final pastSlots = days
        .where((d) => !d.isAfter(now))
        .expand((d) => slotsByDay[d.day]!);
    final hasDue = pastSlots.any((s) => s.state != SlotState.upcoming);
    final adherence = DoseSchedule.adherencePercent(pastSlots);
    final perfectDays = statusByDay.values
        .where((s) => s == DayStatus.allTaken)
        .length;
    final missedDays = statusByDay.values
        .where((s) => s == DayStatus.missed)
        .length;
    final selectedSlots = _selected.month == _month.month
        ? slotsByDay[_selected.day]!
        : <DoseSlot>[];

    return Scaffold(
      appBar: AppBar(
        title: Text('Agenda'),
        actions: [TextButton(onPressed: _goToToday, child: Text('Hoje'))],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.fromLTRB(12, 4, 12, 110),
          children: [
            AppCard(
              padding: EdgeInsets.fromLTRB(10, 4, 10, 10),
              child: Column(
                children: [
                  _MonthHeader(
                    month: _month,
                    onPrev: () => _changeMonth(-1),
                    onNext: () => _changeMonth(1),
                    onPick: _pickMonth,
                  ),
                  _WeekdayRow(),
                  SizedBox(height: 4),
                  // Arrastar para o lado troca de mês.
                  GestureDetector(
                    onHorizontalDragEnd: (d) {
                      final v = d.primaryVelocity ?? 0;
                      if (v.abs() > 200) _changeMonth(v < 0 ? 1 : -1);
                    },
                    child: _MonthGrid(
                      month: _month,
                      selected: _selected,
                      today: DateHelpers.dateOnly(now),
                      statusByDay: statusByDay,
                      onSelect: (d) => setState(() => _selected = d),
                    ),
                  ),
                  Divider(height: 18),
                  const _Legend(),
                ],
              ),
            ),
            SizedBox(height: 10),
            Row(
              children: [
                _SummaryTile(
                  label: 'Adesão no mês',
                  value: hasDue ? '$adherence%' : '—',
                  color: !hasDue
                      ? AppColors.textSecondary
                      : (adherence >= 80 ? AppColors.taken : AppColors.late),
                ),
                SizedBox(width: 8),
                _SummaryTile(
                  label: 'Dias completos',
                  value: '$perfectDays',
                  color: AppColors.taken,
                ),
                SizedBox(width: 8),
                _SummaryTile(
                  label: 'Dias com falha',
                  value: '$missedDays',
                  color: AppColors.missed,
                ),
              ],
            ),
            SizedBox(height: 6),
            SectionTitle(
              '${DateHelpers.weekdayNames[_selected.weekday - 1]}, ${DateHelpers.formatShortDate(_selected)}',
              trailing: selectedSlots.isEmpty
                  ? null
                  : Text(
                      '${selectedSlots.where((s) => s.isDone).length}/${selectedSlots.length} doses',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
            ),
            if (selectedSlots.isEmpty)
              EmptyState(
                icon: Icons.event_available_outlined,
                title: 'Nenhuma dose neste dia',
                message: 'Escolha outro dia no calendário.',
              )
            else
              ...selectedSlots.map(
                (s) => Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: DoseTile(slot: s, compact: true),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MonthHeader extends StatelessWidget {
  final DateTime month;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onPick;
  const _MonthHeader({
    required this.month,
    required this.onPrev,
    required this.onNext,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Mês anterior',
          iconSize: 30,
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: onPrev,
        ),
        Expanded(
          child: Semantics(
            button: true,
            label: 'Escolher mês e ano',
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onPick,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        '${DateHelpers.monthNames[month.month - 1]} ${month.year}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      size: 28,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Próximo mês',
          iconSize: 30,
          icon: const Icon(Icons.chevron_right_rounded),
          onPressed: onNext,
        ),
      ],
    );
  }
}

/// Janela para pular direto para um mês, no estilo do calendário do Windows:
/// - tela de meses: ano com setas ▲▼ e os 12 meses em grade;
/// - tocando no ano: grade de anos da década (▲▼ trocam de década).
Future<DateTime?> showMonthYearPicker(BuildContext context, DateTime initial) {
  const short = [
    'jan',
    'fev',
    'mar',
    'abr',
    'mai',
    'jun',
    'jul',
    'ago',
    'set',
    'out',
    'nov',
    'dez',
  ];
  final now = DateTime.now();
  var year = initial.year;
  var choosingYear = false;

  Widget circle({
    required String label,
    required bool selected,
    required bool current,
    required bool faded,
    required String semantics,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      selected: selected,
      label: semantics,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? AppColors.primary : null,
            border: current && !selected
                ? Border.all(color: AppColors.primary, width: 2)
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 17,
              fontWeight: selected || current
                  ? FontWeight.w800
                  : FontWeight.w500,
              color: selected
                  ? AppColors.onPrimary
                  : (faded
                        ? AppColors.textSecondary.withValues(alpha: 0.55)
                        : AppColors.textPrimary),
            ),
          ),
        ),
      ),
    );
  }

  return showDialog<DateTime>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        final decadeStart = year - year % 10;
        final step = choosingYear ? 10 : 1;

        final header = Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: choosingYear ? 'Voltar para os meses' : 'Escolher o ano',
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setLocal(() => choosingYear = !choosingYear),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          // Encolhe o texto se não couber (ex: "2020 - 2029" com letra grande).
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              choosingYear
                                  ? '$decadeStart - ${decadeStart + 9}'
                                  : '$year',
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                        Icon(
                          choosingYear
                              ? Icons.arrow_drop_up_rounded
                              : Icons.arrow_drop_down_rounded,
                          color: AppColors.primary,
                          size: 30,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: choosingYear ? 'Década anterior' : 'Ano anterior',
              iconSize: 34,
              icon: const Icon(Icons.arrow_drop_up_rounded),
              onPressed: () => setLocal(() => year -= step),
            ),
            IconButton(
              tooltip: choosingYear ? 'Próxima década' : 'Próximo ano',
              iconSize: 34,
              icon: const Icon(Icons.arrow_drop_down_rounded),
              onPressed: () => setLocal(() => year += step),
            ),
          ],
        );

        final List<Widget> cells;
        if (choosingYear) {
          // 16 anos: 2 antes da década, a década inteira e 4 depois (como no Windows).
          cells = [
            for (var y = decadeStart - 2; y < decadeStart + 14; y++)
              circle(
                label: '$y',
                selected: y == year,
                current: y == now.year,
                faded: y < decadeStart || y > decadeStart + 9,
                semantics: 'Ano $y',
                onTap: () => setLocal(() {
                  year = y;
                  choosingYear = false;
                }),
              ),
          ];
        } else {
          cells = [
            for (var m = 1; m <= 12; m++)
              circle(
                label: short[m - 1],
                selected: year == initial.year && m == initial.month,
                current: year == now.year && m == now.month,
                faded: false,
                semantics: '${DateHelpers.monthNames[m - 1]} de $year',
                onTap: () => Navigator.pop(ctx, DateTime(year, m)),
              ),
          ];
        }

        return AlertDialog(
          backgroundColor: AppColors.card,
          contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                header,
                const SizedBox(height: 6),
                Text(
                  choosingYear
                      ? 'Toque no ano'
                      : 'Toque no mês (ou no ano, para trocar)',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  children: cells,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(120, 48)),
              onPressed: () =>
                  Navigator.pop(ctx, DateTime(now.year, now.month)),
              child: const Text('Ir para hoje'),
            ),
          ],
        );
      },
    ),
  );
}

class _WeekdayRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      children: DateHelpers.weekdayInitials
          .map(
            (d) => Expanded(
              child: Text(
                d,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  final DateTime month;
  final DateTime selected;
  final DateTime today;
  final Map<int, DayStatus> statusByDay;
  final ValueChanged<DateTime> onSelect;

  const _MonthGrid({
    required this.month,
    required this.selected,
    required this.today,
    required this.statusByDay,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    // weekday: segunda=1 ... domingo=7. Como a semana começa no domingo, domingo = 0 casas vazias.
    final leading = DateTime(month.year, month.month, 1).weekday % 7;
    final daysInMonth = DateUtils.getDaysInMonth(month.year, month.month);

    return GridView.builder(
      shrinkWrap: true,
      physics: NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisExtent:
            28 +
            12 *
                MediaQuery.textScalerOf(
                  context,
                ).scale(1), // compacto, mas cresce com a letra
        mainAxisSpacing: 3,
        crossAxisSpacing: 3,
      ),
      itemCount: leading + daysInMonth,
      itemBuilder: (context, index) {
        if (index < leading) return SizedBox.shrink();
        final day = index - leading + 1;
        final date = DateTime(month.year, month.month, day);
        return _DayCell(
          day: day,
          status: statusByDay[day] ?? DayStatus.none,
          isToday: DateUtils.isSameDay(date, today),
          isSelected: DateUtils.isSameDay(date, selected),
          onTap: () => onSelect(date),
        );
      },
    );
  }
}

class _DayCell extends StatelessWidget {
  final int day;
  final DayStatus status;
  final bool isToday;
  final bool isSelected;
  final VoidCallback onTap;

  const _DayCell({
    required this.day,
    required this.status,
    required this.isToday,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = DayStyle.color(status);
    final showDot = color != null;

    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Dia $day${isToday ? ', hoje' : ''}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : null,
            borderRadius: BorderRadius.circular(10),
            border: isToday && !isSelected
                ? Border.all(color: AppColors.primary, width: 1.5)
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '$day',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: isSelected || isToday
                      ? FontWeight.w800
                      : FontWeight.w500,
                  color: isSelected
                      ? AppColors.onPrimary
                      : AppColors.textPrimary,
                ),
              ),
              SizedBox(height: 3),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: showDot
                      ? (isSelected ? AppColors.onPrimary : color)
                      : Colors.transparent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget item(Widget mark, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
      ],
    );

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 6,
      children: [
        for (final (status, label) in DayStyle.legend)
          item(
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: DayStyle.color(status),
                shape: BoxShape.circle,
              ),
            ),
            label,
          ),
        item(
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.primary, width: 1.5),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          'Hoje',
        ),
      ],
    );
  }
}

class _SummaryTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _SummaryTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: AppCard(
        padding: EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
