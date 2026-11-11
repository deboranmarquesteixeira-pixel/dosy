import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/date_helpers.dart';
import '../core/dose_schedule.dart';
import '../models/app_models.dart';
import '../services/storage_service.dart';
import '../widgets/common_widgets.dart';
import '../widgets/dose_widgets.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onOpenAssistant;
  final VoidCallback onOpenMedsTab;
  const HomeScreen({
    super.key,
    required this.onOpenAssistant,
    required this.onOpenMedsTab,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final StorageService _db = StorageService.instance;
  UserProfile? _user;
  List<Medication> _meds = [];
  List<DoseSlot> _slots = [];
  bool _loading = true;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _loadData();
    // Atualiza a cada minuto para as doses mudarem para "atrasada" sozinhas.
    _clock = Timer.periodic(Duration(minutes: 1), (_) => _loadData());
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    final results = await Future.wait([
      _db.getUserProfile(),
      _db.getMedications(),
      _db.getHistory(),
    ]);
    final meds = results[1] as List<Medication>;
    final now = DateTime.now();
    final slots = DoseSchedule.slotsForDay(
      medications: meds,
      recordsByKey: DoseSchedule.indexRecords(results[2] as List<DoseRecord>),
      day: now,
      now: now,
    );
    if (!mounted) return;
    setState(() {
      _user = results[0] as UserProfile;
      _meds = meds;
      _slots = slots;
      _loading = false;
    });
  }

  Future<void> _take(DoseSlot slot) async {
    final med = slot.medication;
    if (med == null) return;
    final now = DateTime.now();
    final status = DoseSchedule.statusForTakingNow(slot.time, now);
    await _db.recordDose(
      med: med,
      date: slot.date,
      scheduledTime: slot.time,
      status: status,
      now: now,
    );
    await _loadData();
    if (!mounted) return;
    AppSnack.success(
      context,
      status == DoseStatus.late
          ? '${med.name} registrado (com atraso).'
          : '${med.name} registrado. Muito bem!',
    );
  }

  Future<void> _skip(DoseSlot slot) async {
    final med = slot.medication;
    if (med == null) return;
    final ok = await confirmDialog(
      context,
      title: 'Não vai tomar?',
      message:
          'A dose de ${med.name} das ${slot.time} será marcada como não tomada.',
      confirmLabel: 'Marcar',
      destructive: true,
    );
    if (!ok) return;
    await _db.recordDose(
      med: med,
      date: slot.date,
      scheduledTime: slot.time,
      status: DoseStatus.skipped,
      now: DateTime.now(),
    );
    await _loadData();
  }

  Future<void> _undo(DoseSlot slot) async {
    await _db.undoDose(
      medicationId: slot.medicationId,
      date: slot.date,
      scheduledTime: slot.time,
    );
    await _loadData();
    if (mounted) AppSnack.info(context, 'Registro desfeito.');
  }

  @override
  Widget build(BuildContext context) {
    final firstName = _user?.firstName ?? '';
    final done = _slots.where((s) => s.isDone).length;
    final total = _slots.length;
    final progress = total == 0 ? 0.0 : done / total;
    final overdue = _slots.where((s) => s.state == SlotState.overdue).length;
    final lowStock = _meds.where((m) => m.lowStock).toList();
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              firstName.isEmpty ? 'Olá!' : 'Olá, $firstName',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20),
            ),
            Text(
              '${DateHelpers.weekdayNames[now.weekday - 1]}, ${now.day} de ${DateHelpers.monthNames[now.month - 1].toLowerCase()}',
              style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                // Espaço embaixo para o balão da IA não cobrir o último botão.
                padding: EdgeInsets.fromLTRB(16, 16, 16, 110),
                children: [
                  _ProgressCard(
                    done: done,
                    total: total,
                    progress: progress,
                    overdue: overdue,
                  ),
                  if (lowStock.isNotEmpty) ...[
                    SizedBox(height: 12),
                    AppCard(
                      borderColor: AppColors.late,
                      onTap: widget.onOpenMedsTab,
                      child: Row(
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            color: AppColors.late,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Estoque baixo: ${lowStock.map((m) => '${m.name} (${m.stock})').join(', ')}',
                              style: TextStyle(fontSize: 14.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  SizedBox(height: 16),
                  SectionTitle(
                    'Doses de hoje',
                    trailing: total == 0
                        ? null
                        : Text(
                            '$done/$total',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                  ),
                  if (_slots.isEmpty)
                    EmptyState(
                      icon: Icons.medication_outlined,
                      title: _meds.isEmpty
                          ? 'Sua lista está vazia'
                          : 'Nenhuma dose hoje',
                      message: _meds.isEmpty
                          ? 'Cadastre seu primeiro medicamento para acompanhar.'
                          : 'Aproveite o dia!',
                      action: _meds.isEmpty
                          ? FilledButton.icon(
                              style: FilledButton.styleFrom(
                                minimumSize: Size(0, 48),
                              ),
                              onPressed: widget.onOpenMedsTab,
                              icon: Icon(Icons.add),
                              label: Text('Cadastrar Medicamento'),
                            )
                          : null,
                    )
                  else
                    ..._slots.map(
                      (slot) => Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: DoseTile(
                          slot: slot,
                          onTake: () => _take(slot),
                          onSkip: () => _skip(slot),
                          onUndo: () => _undo(slot),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  final int done;
  final int total;
  final double progress;
  final int overdue;

  const _ProgressCard({
    required this.done,
    required this.total,
    required this.progress,
    required this.overdue,
  });

  @override
  Widget build(BuildContext context) {
    final String message;
    if (total == 0) {
      message = 'Nenhuma dose agendada para hoje.';
    } else if (done == total) {
      message = 'Todas as doses de hoje registradas! 🎉';
    } else {
      message =
          '$done de $total doses registradas${overdue > 0 ? ' • $overdue atrasada${overdue > 1 ? 's' : ''}' : ''}';
    }

    return AppCard(
      padding: EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Progresso de hoje',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              StatusChip(
                label: '${(progress * 100).round()}%',
                color: AppColors.primary,
              ),
            ],
          ),
          SizedBox(height: 14),
          LinearProgressIndicator(
            value: progress,
            minHeight: 10,
            borderRadius: BorderRadius.circular(8),
            backgroundColor: AppColors.background,
            valueColor: AlwaysStoppedAnimation(AppColors.primary),
          ),
          SizedBox(height: 12),
          Text(
            message,
            style: TextStyle(
              color: overdue > 0 ? AppColors.late : AppColors.textSecondary,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }
}
