import 'package:flutter/material.dart';

import '../core/app_settings.dart';
import '../core/app_theme.dart';
import '../core/responsive.dart';
import '../core/validators.dart';
import '../models/app_models.dart';
import '../services/auth_service.dart';
import '../services/storage_service.dart';
import '../widgets/common_widgets.dart';
import 'auth_screens.dart' show PasswordField;

class ProfileAndSettingsHub extends StatefulWidget {
  final VoidCallback onLogout;
  const ProfileAndSettingsHub({super.key, required this.onLogout});

  @override
  State<ProfileAndSettingsHub> createState() => _ProfileAndSettingsHubState();
}

class _ProfileAndSettingsHubState extends State<ProfileAndSettingsHub> {
  final StorageService _db = StorageService.instance;
  UserProfile? _profile;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await _db.getUserProfile();
    if (mounted) setState(() => _profile = p);
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, AppRoute(builder: (_) => screen));
    _load();
  }

  Future<void> _loadDemo() async {
    final ok = await confirmDialog(
      context,
      title: 'Carregar dados de teste?',
      message:
          'Coloca 3 remédios, 2 cuidadores e o histórico desde o mês passado, com todos os '
          'status do calendário. Substitui os remédios, o histórico e os cuidadores atuais.',
      confirmLabel: 'Carregar',
    );
    if (!ok) return;
    await _db.loadDemoData();
    if (!mounted) return;
    AppSnack.success(context, 'Dados de teste carregados! Veja a Agenda.');
  }

  Future<void> _logout() async {
    final ok = await confirmDialog(
      context,
      title: 'Sair da conta?',
      message: 'Seus dados continuam salvos neste aparelho.',
      confirmLabel: 'Sair',
      destructive: true,
    );
    if (!ok) return;
    await AuthService.instance.logout();
    widget.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    if (profile == null) {
      return Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(title: Text('Perfil e Ajustes')),
      body: ListView(
        padding: EdgeInsets.all(16),
        children: [
          AppCard(
            padding: EdgeInsets.all(20),
            onTap: () => _open(EditProfileScreen(profile: profile)),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: AppColors.background,
                  child: Text(
                    profile.firstName.isEmpty
                        ? '?'
                        : profile.firstName[0].toUpperCase(),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.name.isEmpty ? 'Usuário Dosy' : profile.name,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        profile.email,
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                      if (profile.phone.isNotEmpty)
                        Text(
                          profile.phone,
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                    ],
                  ),
                ),
                Icon(Icons.edit_outlined, color: AppColors.primary),
              ],
            ),
          ),
          SizedBox(height: 18),
          _menuTile(
            Icons.text_fields_rounded,
            'Letra e cores (acessibilidade)',
            () => _open(AccessibilityScreen()),
          ),
          _menuTile(
            Icons.notifications_outlined,
            'Lembretes',
            () => _open(PreferencesScreen(profile: profile)),
          ),
          _menuTile(
            Icons.people_outline_rounded,
            'Cuidadores e Responsáveis',
            () => _open(ResponsiblesScreen()),
          ),
          _menuTile(
            Icons.lock_outline_rounded,
            'Alterar Senha',
            () => _open(ChangePasswordScreen()),
          ),
          _menuTile(
            Icons.science_outlined,
            'Carregar dados de teste',
            _loadDemo,
          ),
          SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              side: BorderSide(color: AppColors.brandRed),
            ),
            onPressed: _logout,
            icon: Icon(Icons.logout_rounded, color: AppColors.brandRed),
            label: Text(
              'Sair da Conta',
              style: TextStyle(
                color: AppColors.brandRed,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          SizedBox(height: 16),
          Center(
            child: Text(
              'Dosy • versão 1.1.0',
              style: TextStyle(color: AppColors.pending, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _menuTile(IconData icon, String title, VoidCallback onTap) {
    return Padding(
      padding: EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: ListTile(
          leading: Icon(icon, color: AppColors.primary),
          title: Text(
            title,
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
          ),
          trailing: Icon(
            Icons.chevron_right_rounded,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Editar perfil
// ---------------------------------------------------------------------------

class EditProfileScreen extends StatefulWidget {
  final UserProfile profile;
  const EditProfileScreen({super.key, required this.profile});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl = TextEditingController(
    text: widget.profile.name,
  );
  late final TextEditingController _phoneCtrl = TextEditingController(
    text: widget.profile.phone,
  );
  late String _role = widget.profile.role == 'Cuidador'
      ? 'Cuidador'
      : 'Paciente';

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final p = widget.profile
      ..name = _nameCtrl.text.trim()
      ..phone = _phoneCtrl.text.trim()
      ..role = _role;
    await StorageService.instance.saveUserProfile(p);
    if (!mounted) return;
    AppSnack.success(context, 'Perfil atualizado!');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Editar Perfil')),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameCtrl,
              maxLength: Limits.nameMax,
              textCapitalization: TextCapitalization.words,
              inputFormatters: InputFormatters.personName,
              validator: Validators.personName,
              decoration: InputDecoration(
                labelText: 'Nome completo',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            SizedBox(height: 4),
            TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              inputFormatters: InputFormatters.phone,
              validator: (v) => (v ?? '').isEmpty ? null : Validators.phone(v),
              decoration: InputDecoration(
                labelText: 'Telefone (opcional)',
                hintText: '(11) 91234-5678',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
            ),
            SizedBox(height: 16),
            Text('Eu sou:', style: TextStyle(color: AppColors.textSecondary)),
            SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(
                  value: 'Paciente',
                  label: Text('Paciente'),
                  icon: Icon(Icons.person),
                ),
                ButtonSegment(
                  value: 'Cuidador',
                  label: Text('Cuidador'),
                  icon: Icon(Icons.volunteer_activism),
                ),
              ],
              selected: {_role},
              onSelectionChanged: (s) => setState(() => _role = s.first),
            ),
            SizedBox(height: 28),
            FilledButton(onPressed: _save, child: Text('Salvar')),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Alterar senha
// ---------------------------------------------------------------------------

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [_currentCtrl, _newCtrl, _confirmCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    final result = await AuthService.instance.changePassword(
      current: _currentCtrl.text,
      newPassword: _newCtrl.text,
    );
    if (!mounted) return;
    setState(() => _loading = false);
    if (!result.success) {
      AppSnack.error(context, result.error!);
      return;
    }
    AppSnack.success(context, 'Senha alterada com sucesso!');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Alterar Senha')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.all(16),
          children: [
            PasswordField(
              controller: _currentCtrl,
              label: 'Senha atual',
              validator: (v) => Validators.required(v, field: 'a senha atual'),
            ),
            SizedBox(height: 16),
            PasswordField(
              controller: _newCtrl,
              label: 'Nova senha (6 a 20, letra e número)',
              validator: Validators.password,
              showCounter: true,
            ),
            SizedBox(height: 8),
            PasswordField(
              controller: _confirmCtrl,
              label: 'Repita a nova senha',
              action: TextInputAction.done,
              validator: Validators.confirmPassword(() => _newCtrl.text),
              onSubmitted: _save,
            ),
            SizedBox(height: 28),
            LoadingButton(
              label: 'Alterar senha',
              loading: _loading,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Preferências
// ---------------------------------------------------------------------------

class PreferencesScreen extends StatefulWidget {
  final UserProfile profile;
  const PreferencesScreen({super.key, required this.profile});

  @override
  State<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<PreferencesScreen> {
  UserProfile get p => widget.profile;

  Future<void> _update(void Function() change) async {
    setState(change);
    await StorageService.instance.saveUserProfile(p);
  }

  @override
  Widget build(BuildContext context) {
    Widget toggle(
      IconData icon,
      String title,
      String subtitle,
      bool value,
      ValueChanged<bool> onChanged,
    ) => Padding(
      padding: EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: SwitchListTile(
          secondary: Icon(icon, color: AppColors.primary),
          title: Text(
            title,
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
          ),
          subtitle: Text(
            subtitle,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
          ),
          value: value,
          onChanged: onChanged,
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text('Lembretes')),
      body: ListView(
        padding: EdgeInsets.all(16),
        children: [
          toggle(
            Icons.notifications_outlined,
            'Lembretes',
            'Avisar no horário de cada dose.',
            p.notificationsEnabled,
            (v) => _update(() => p.notificationsEnabled = v),
          ),
          toggle(
            Icons.volume_up_outlined,
            'Som',
            'Tocar som nos lembretes.',
            p.soundEnabled,
            (v) => _update(() => p.soundEnabled = v),
          ),
          toggle(
            Icons.vibration_rounded,
            'Vibração',
            'Vibrar nos lembretes.',
            p.vibrationEnabled,
            (v) => _update(() => p.vibrationEnabled = v),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Letra e cores (acessibilidade)
// ---------------------------------------------------------------------------

/// Tamanho da letra e cores do app. Pensado para quem enxerga pouco:
/// opções grandes, com prévia, e a mudança acontece na hora.
class AccessibilityScreen extends StatelessWidget {
  const AccessibilityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final font = AppSettings.fontSize.value;
    final theme = AppSettings.theme.value;

    return Scaffold(
      appBar: AppBar(title: Text('Letra e cores')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          SectionTitle('Tamanho da letra'),
          for (final option in FontSizeOption.values)
            Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: _ChoiceCard(
                selected: option == font,
                onTap: () => AppSettings.setFontSize(option),
                leading: Text(
                  'Aa',
                  // A prévia mostra o tamanho real de cada opção.
                  textScaler: TextScaler.linear(option.scale),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
                title: option.label,
              ),
            ),
          SizedBox(height: 12),
          SectionTitle('Cores do app'),
          for (final option in AppThemeOption.values)
            Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: _ChoiceCard(
                selected: option == theme,
                onTap: () => AppSettings.setTheme(option),
                leading: _ThemePreview(palette: AppPalette.of(option)),
                title: option.label,
                subtitle: option.description,
              ),
            ),
          SizedBox(height: 8),
          Text(
            'As mudanças valem na hora para o app todo e ficam salvas neste aparelho.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget leading;
  final String title;
  final String? subtitle;

  const _ChoiceCard({
    required this.selected,
    required this.onTap,
    required this.leading,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: AppCard(
        onTap: onTap,
        borderColor: selected ? AppColors.primary : AppColors.border,
        borderWidth: selected ? 3 : 1,
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            SizedBox(width: 64, child: Center(child: leading)),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? AppColors.primary : AppColors.textSecondary,
              size: 28,
            ),
          ],
        ),
      ),
    );
  }
}

/// Miniatura mostrando como fica cada tema.
class _ThemePreview extends StatelessWidget {
  final AppPalette palette;
  const _ThemePreview({required this.palette});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 40,
      padding: EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 6, width: 30, color: palette.textPrimary),
          SizedBox(height: 4),
          Container(
            height: 10,
            width: 40,
            decoration: BoxDecoration(
              color: palette.primary,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Cuidadores
// ---------------------------------------------------------------------------

class ResponsiblesScreen extends StatefulWidget {
  const ResponsiblesScreen({super.key});

  @override
  State<ResponsiblesScreen> createState() => _ResponsiblesScreenState();
}

class _ResponsiblesScreenState extends State<ResponsiblesScreen> {
  static const int _max = 5;
  final StorageService _db = StorageService.instance;
  List<Responsible> _list = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await _db.getResponsibles();
    if (mounted) setState(() => _list = l);
  }

  Future<void> _add() async {
    if (_list.length >= _max) {
      AppSnack.error(context, 'Máximo de $_max cuidadores.');
      return;
    }
    final created = await showModalBottomSheet<Responsible>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      builder: (_) => const _ResponsibleForm(),
    );
    if (created == null) return;
    _list.add(created);
    await _db.saveResponsibles(_list);
    _load();
  }

  Future<void> _remove(Responsible r) async {
    final ok = await confirmDialog(
      context,
      title: 'Remover ${r.name}?',
      message: 'Ele(a) deixará de ver seus alertas.',
      confirmLabel: 'Remover',
      destructive: true,
    );
    if (!ok) return;
    _list.removeWhere((e) => e.id == r.id);
    await _db.saveResponsibles(_list);
    _load();
  }

  Future<void> _toggle(Responsible r, bool value) async {
    final i = _list.indexWhere((e) => e.id == r.id);
    _list[i] = r.copyWith(receiveAlerts: value);
    await _db.saveResponsibles(_list);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Cuidadores')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.onPrimary,
        onPressed: _add,
        icon: Icon(Icons.person_add_alt_1),
        label: Text('Adicionar'),
      ),
      body: _list.isEmpty
          ? Padding(
              padding: EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.topCenter,
                child: EmptyState(
                  icon: Icons.people_outline,
                  title: 'Nenhum cuidador',
                  message:
                      'Adicione um familiar ou cuidador para acompanhar suas doses.',
                ),
              ),
            )
          : ListView(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: _list
                  .map(
                    (r) => Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: AppCard(
                        padding: EdgeInsets.fromLTRB(16, 8, 4, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${r.name} • ${r.relation}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                  Text(
                                    r.phone,
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                  if (r.email.isNotEmpty)
                                    Text(
                                      r.email,
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 14,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Tooltip(
                              message: 'Receber alertas',
                              child: Switch(
                                value: r.receiveAlerts,
                                onChanged: (v) => _toggle(r, v),
                              ),
                            ),
                            IconButton(
                              onPressed: () => _remove(r),
                              icon: Icon(
                                Icons.delete_outline,
                                color: AppColors.brandRed,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
    );
  }
}

class _ResponsibleForm extends StatefulWidget {
  const _ResponsibleForm();

  @override
  State<_ResponsibleForm> createState() => _ResponsibleFormState();
}

class _ResponsibleFormState extends State<_ResponsibleForm> {
  static const List<String> _relations = [
    'Filho(a)',
    'Cônjuge',
    'Neto(a)',
    'Irmão(ã)',
    'Cuidador(a)',
    'Outro',
  ];

  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  String _relation = _relations.first;

  @override
  void dispose() {
    for (final c in [_nameCtrl, _phoneCtrl, _emailCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      Responsible(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: _nameCtrl.text.trim(),
        relation: _relation,
        phone: _phoneCtrl.text.trim(),
        email: _emailCtrl.text.trim().toLowerCase(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        20,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Novo cuidador',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 16),
              TextFormField(
                controller: _nameCtrl,
                maxLength: Limits.nameMax,
                textCapitalization: TextCapitalization.words,
                inputFormatters: InputFormatters.personName,
                validator: Validators.personName,
                decoration: InputDecoration(labelText: 'Nome *'),
              ),
              DropdownButtonFormField<String>(
                initialValue: _relation,
                dropdownColor: AppColors.card,
                decoration: InputDecoration(labelText: 'Parentesco'),
                items: _relations
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: (v) => setState(() => _relation = v ?? _relation),
              ),
              SizedBox(height: 16),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                inputFormatters: InputFormatters.phone,
                validator: Validators.phone,
                decoration: InputDecoration(
                  labelText: 'Telefone *',
                  hintText: '(11) 91234-5678',
                ),
              ),
              SizedBox(height: 16),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                inputFormatters: InputFormatters.email,
                validator: Validators.optionalEmail,
                decoration: InputDecoration(labelText: 'E-mail (opcional)'),
              ),
              SizedBox(height: 20),
              FilledButton(onPressed: _save, child: Text('Salvar cuidador')),
            ],
          ),
        ),
      ),
    );
  }
}
