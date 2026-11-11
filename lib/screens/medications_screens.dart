import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/date_helpers.dart';
import '../core/responsive.dart';
import '../core/validators.dart';
import '../models/app_models.dart';
import '../services/storage_service.dart';
import '../widgets/common_widgets.dart';

class MedicationsScreen extends StatefulWidget {
  const MedicationsScreen({super.key});

  @override
  State<MedicationsScreen> createState() => _MedicationsScreenState();
}

class _MedicationsScreenState extends State<MedicationsScreen> {
  final StorageService _db = StorageService.instance;
  List<Medication> _meds = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadMeds();
  }

  Future<void> _loadMeds() async {
    final meds = await _db.getMedications();
    meds.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    if (!mounted) return;
    setState(() {
      _meds = meds;
      _loading = false;
    });
  }

  Future<void> _openForm({Medication? existing}) async {
    if (existing == null && _meds.length >= Limits.maxMedications) {
      AppSnack.error(
        context,
        'Você atingiu o limite de ${Limits.maxMedications} medicamentos.',
      );
      return;
    }
    final otherNames = _meds
        .where((m) => m.id != existing?.id)
        .map((m) => m.name.toLowerCase())
        .toSet();
    final saved = await Navigator.push<Medication>(
      context,
      AppRoute(
        builder: (_) =>
            MedicationFormScreen(existing: existing, takenNames: otherNames),
      ),
    );
    if (saved == null) return;

    try {
      await _db.upsertMedication(saved);
      await _loadMeds();
      if (mounted) {
        AppSnack.success(
          context,
          existing == null
              ? '${saved.name} cadastrado!'
              : '${saved.name} atualizado!',
        );
      }
    } on StateError catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    }
  }

  Future<void> _delete(Medication med) async {
    final ok = await confirmDialog(
      context,
      title: 'Excluir ${med.name}?',
      message:
          'O remédio sai da sua lista. O histórico de doses já registradas continua no calendário.',
      confirmLabel: 'Excluir',
      destructive: true,
    );
    if (!ok) return;
    await _db.deleteMedication(med.id);
    await _loadMeds();
    if (mounted) AppSnack.info(context, '${med.name} excluído.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Meus Medicamentos')),
      body: _loading
          ? Center(child: CircularProgressIndicator())
          : _meds.isEmpty
          ? Padding(
              padding: EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.topCenter,
                child: EmptyState(
                  icon: Icons.medication_outlined,
                  title: 'Nenhum medicamento cadastrado',
                  message: 'Toque em "Novo Medicamento" para começar.',
                ),
              ),
            )
          : ListView.separated(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: _meds.length,
              separatorBuilder: (_, _) => SizedBox(height: 10),
              itemBuilder: (context, index) => _MedicationCard(
                med: _meds[index],
                onEdit: () => _openForm(existing: _meds[index]),
                onDelete: () => _delete(_meds[index]),
              ),
            ),
      // Fica à esquerda para não ficar embaixo do balão da IA (à direita).
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        onPressed: () => _openForm(),
        icon: Icon(Icons.add),
        label: Text(
          'Novo Medicamento',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class _MedicationCard extends StatelessWidget {
  final Medication med;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _MedicationCard({
    required this.med,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onEdit,
      padding: EdgeInsets.fromLTRB(16, 12, 4, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${med.name} • ${med.dosage}',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
                ),
              ),
              IconButton(
                tooltip: 'Editar',
                onPressed: onEdit,
                icon: Icon(Icons.edit_outlined, color: AppColors.primary),
              ),
              IconButton(
                tooltip: 'Excluir',
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.brandRed,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in med.times)
                StatusChip(
                  label: t,
                  color: AppColors.primary,
                  icon: Icons.schedule,
                ),
              StatusChip(
                label: '${med.stock} em estoque',
                color: med.lowStock ? AppColors.late : AppColors.textSecondary,
                icon: Icons.inventory_2_outlined,
              ),
            ],
          ),
          SizedBox(height: 8),
          Text(
            med.frequency,
            style: TextStyle(fontSize: 14.5, color: AppColors.textSecondary),
          ),
          if (med.instructions.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(top: 4, right: 12),
              child: Text(
                med.instructions,
                style: TextStyle(
                  fontSize: 14.5,
                  color: AppColors.primary,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Formulário de cadastro/edição de remédio, com todas as validações.
class MedicationFormScreen extends StatefulWidget {
  final Medication? existing;

  /// Nomes já usados (em minúsculas) para não deixar cadastrar repetido.
  final Set<String> takenNames;

  const MedicationFormScreen({
    super.key,
    this.existing,
    this.takenNames = const {},
  });

  @override
  State<MedicationFormScreen> createState() => _MedicationFormScreenState();
}

class _MedicationFormScreenState extends State<MedicationFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _doseCtrl;
  late final TextEditingController _instCtrl;
  late final TextEditingController _stockCtrl;

  late String _unit;
  late String _frequency;
  late String _firstTime;
  late List<String> _customTimes;

  bool get _isEditing => widget.existing != null;
  bool get _isCustom => _frequency == Frequency.custom;

  List<String> get _resultTimes => _isCustom
      ? DateHelpers.sortTimes(_customTimes)
      : Frequency.generateTimes(_frequency, _firstTime);

  @override
  void initState() {
    super.initState();
    final med = widget.existing;
    _nameCtrl = TextEditingController(text: med?.name ?? '');
    _doseCtrl = TextEditingController(text: med?.doseValue ?? '');
    _instCtrl = TextEditingController(text: med?.instructions ?? '');
    _stockCtrl = TextEditingController(text: (med?.stock ?? 30).toString());
    _unit = DoseUnits.all.contains(med?.unit) ? med!.unit : DoseUnits.all.first;
    _frequency = Frequency.all.contains(med?.frequency)
        ? med!.frequency
        : (med == null ? Frequency.once : Frequency.custom);
    _firstTime = med?.times.first ?? '08:00';
    _customTimes = _isCustom ? List.of(med?.times ?? []) : [];
  }

  @override
  void dispose() {
    for (final c in [_nameCtrl, _doseCtrl, _instCtrl, _stockCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickFirstTime() async {
    final picked = await DateHelpers.pickTime(
      context,
      initial: DateHelpers.parseTime(_firstTime),
    );
    if (picked != null) {
      setState(() => _firstTime = DateHelpers.formatTime(picked));
    }
  }

  Future<void> _addCustomTime() async {
    if (_customTimes.length >= Limits.maxCustomTimes) {
      AppSnack.error(
        context,
        'Máximo de ${Limits.maxCustomTimes} horários por remédio.',
      );
      return;
    }
    final picked = await DateHelpers.pickTime(context);
    if (picked == null || !mounted) return;
    final value = DateHelpers.formatTime(picked);
    if (_customTimes.contains(value)) {
      AppSnack.error(context, 'O horário $value já foi adicionado.');
      return;
    }
    setState(
      () => _customTimes = DateHelpers.sortTimes([..._customTimes, value]),
    );
  }

  String? _validateName(String? value) {
    final base = Validators.medicationName(value);
    if (base != null) return base;
    if (widget.takenNames.contains(value!.trim().toLowerCase())) {
      return 'Este remédio já está cadastrado.';
    }
    return null;
  }

  void _save() {
    FocusScope.of(context).unfocus();
    final formOk = _formKey.currentState!.validate();
    if (_isCustom && _customTimes.isEmpty) {
      AppSnack.error(context, 'Adicione pelo menos um horário.');
      return;
    }
    if (!formOk) return;

    final name = _nameCtrl.text.trim();
    final dose = _doseCtrl.text.trim().replaceAll('.', ',');
    Navigator.pop(
      context,
      Medication(
        id:
            widget.existing?.id ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        name: name[0].toUpperCase() + name.substring(1),
        doseValue: dose.endsWith(',')
            ? dose.substring(0, dose.length - 1)
            : dose,
        unit: _unit,
        times: _resultTimes,
        frequency: _frequency,
        instructions: _instCtrl.text.trim().isEmpty
            ? 'Conforme receita médica'
            : _instCtrl.text.trim(),
        stock: int.parse(_stockCtrl.text.trim()),
        startDate:
            widget.existing?.startDate ?? DateHelpers.dateKey(DateTime.now()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing ? 'Editar Medicamento' : 'Cadastrar Medicamento',
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: ListView(
            padding: EdgeInsets.all(16),
            children: [
              TextFormField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                maxLength: Limits.medNameMax,
                inputFormatters: InputFormatters.medicationName,
                validator: _validateName,
                decoration: InputDecoration(
                  labelText: 'Nome do medicamento *',
                  hintText: 'Ex: Losartana',
                  prefixIcon: Icon(Icons.medication_outlined),
                ),
              ),
              SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _doseCtrl,
                      keyboardType: TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      textInputAction: TextInputAction.next,
                      inputFormatters: InputFormatters.dose,
                      validator: Validators.dose,
                      decoration: InputDecoration(
                        labelText: 'Dose *',
                        hintText: 'Ex: 50',
                      ),
                    ),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      initialValue: _unit,
                      decoration: InputDecoration(labelText: 'Medida'),
                      dropdownColor: AppColors.card,
                      items: DoseUnits.all
                          .map(
                            (e) => DropdownMenuItem(value: e, child: Text(e)),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _unit = v ?? _unit),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _frequency,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Frequência',
                  prefixIcon: Icon(Icons.repeat_rounded),
                ),
                dropdownColor: AppColors.card,
                items: Frequency.all
                    .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                    .toList(),
                onChanged: (v) => setState(() {
                  _frequency = v ?? _frequency;
                  if (_isCustom && _customTimes.isEmpty) {
                    _customTimes = [_firstTime];
                  }
                }),
              ),
              SizedBox(height: 12),
              if (!_isCustom) ...[
                AppCard(
                  onTap: _pickFirstTime,
                  child: Row(
                    children: [
                      Icon(Icons.alarm_rounded, color: AppColors.textSecondary),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Horário da 1ª dose',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ),
                      Text(
                        _firstTime,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Horários gerados: ${_resultTimes.join(' • ')}',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
              ] else ...[
                Text(
                  'Horários (${_customTimes.length}/${Limits.maxCustomTimes})',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ..._customTimes.map(
                      (t) => InputChip(
                        label: Text(
                          t,
                          style: TextStyle(
                            color: AppColors.onPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        backgroundColor: AppColors.primary,
                        deleteIconColor: AppColors.onPrimary,
                        onDeleted: () => setState(() => _customTimes.remove(t)),
                      ),
                    ),
                    if (_customTimes.length < Limits.maxCustomTimes)
                      ActionChip(
                        avatar: Icon(Icons.add_alarm, color: AppColors.primary),
                        label: Text(
                          'Adicionar horário',
                          style: TextStyle(color: AppColors.primary),
                        ),
                        backgroundColor: AppColors.background,
                        onPressed: _addCustomTime,
                      ),
                  ],
                ),
              ],
              SizedBox(height: 16),
              TextFormField(
                controller: _instCtrl,
                maxLength: Limits.instructionsMax,
                maxLines: 2,
                minLines: 1,
                textCapitalization: TextCapitalization.sentences,
                validator: (v) =>
                    Validators.optionalText(v, Limits.instructionsMax),
                decoration: InputDecoration(
                  labelText: 'Instruções de uso',
                  hintText: 'Ex: Tomar com água após o café',
                ),
              ),
              SizedBox(height: 4),
              TextFormField(
                controller: _stockCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: InputFormatters.stock,
                validator: Validators.stock,
                decoration: InputDecoration(
                  labelText: 'Quantidade em estoque *',
                  helperText: 'Diminui sozinho a cada dose tomada.',
                  prefixIcon: Icon(Icons.inventory_2_outlined),
                ),
              ),
              SizedBox(height: 24),
              FilledButton(
                onPressed: _save,
                child: Text(
                  _isEditing ? 'Salvar alterações' : 'Salvar Medicamento',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
