import 'package:flutter/material.dart';

import '../core/app_settings.dart';
import '../core/app_theme.dart';
import '../core/validators.dart';
import '../services/auth_service.dart';
import '../widgets/common_widgets.dart';

class OnboardingScreen extends StatelessWidget {
  final VoidCallback onFinish;
  const OnboardingScreen({super.key, required this.onFinish});

  @override
  Widget build(BuildContext context) {
    const features = [
      (
        Icons.alarm_rounded,
        'Lembre seus horários',
        'Veja o que tomar hoje e marque com um toque.',
      ),
      (
        Icons.calendar_month_rounded,
        'Acompanhe pelo calendário',
        'Cores mostram os dias em dia, com atraso ou esquecidos.',
      ),
      (
        Icons.smart_toy_rounded,
        'Tire dúvidas sobre bulas',
        'Respostas curtas e diretas sobre seus remédios.',
      ),
    ];

    return Scaffold(
      body: SafeArea(
        // Em telas baixas (celular deitado) o conteúdo rola em vez de ser cortado.
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 48,
              ),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    Spacer(),
                    DosyLogo(size: 90),
                    SizedBox(height: 24),
                    Text(
                      'Bem-vindo ao Dosy',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 28),
                    for (final f in features)
                      Padding(
                        padding: EdgeInsets.only(bottom: 14),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor: AppColors.card,
                              child: Icon(f.$1, color: AppColors.primary),
                            ),
                            SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    f.$2,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                  Text(
                                    f.$3,
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    SizedBox(height: 8),
                    Text(
                      'Escolha o tamanho da letra:',
                      style: TextStyle(
                        fontSize: 16,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    SizedBox(height: 10),
                    Row(
                      children: [
                        for (final option in FontSizeOption.values)
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: 4),
                              child: AppCard(
                                onTap: () => AppSettings.setFontSize(option),
                                borderColor:
                                    option == AppSettings.fontSize.value
                                    ? AppColors.primary
                                    : AppColors.border,
                                borderWidth:
                                    option == AppSettings.fontSize.value
                                    ? 3
                                    : 1,
                                padding: EdgeInsets.symmetric(vertical: 10),
                                child: Column(
                                  children: [
                                    Text(
                                      'Aa',
                                      textScaler: TextScaler.linear(
                                        option.scale,
                                      ),
                                      style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                    Text(
                                      option.label,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(fontSize: 13),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    Spacer(),
                    SizedBox(height: 16),
                    FilledButton(onPressed: onFinish, child: Text('Começar')),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Campo de senha com botão de "mostrar/esconder".
class PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? Function(String?) validator;
  final TextInputAction action;
  final VoidCallback? onSubmitted;
  final bool showCounter;

  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    required this.validator,
    this.action = TextInputAction.next,
    this.onSubmitted,
    this.showCounter = false,
  });

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _hidden,
      maxLength: widget.showCounter ? Limits.passwordMax : null,
      inputFormatters: InputFormatters.password,
      textInputAction: widget.action,
      autofillHints: [AutofillHints.password],
      validator: widget.validator,
      onFieldSubmitted: (_) => widget.onSubmitted?.call(),
      decoration: InputDecoration(
        labelText: widget.label,
        prefixIcon: Icon(Icons.lock_outline),
        suffixIcon: IconButton(
          tooltip: _hidden ? 'Mostrar senha' : 'Esconder senha',
          icon: Icon(
            _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      ),
    );
  }
}

class LoginScreen extends StatefulWidget {
  final VoidCallback onLoginSuccess;
  final VoidCallback onGoToRegister;
  const LoginScreen({
    super.key,
    required this.onLoginSuccess,
    required this.onGoToRegister,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);
    final result = await AuthService.instance.login(
      email: _emailCtrl.text,
      password: _passCtrl.text,
    );
    if (!mounted) return;
    setState(() => _loading = false);

    if (result.success) {
      widget.onLoginSuccess();
    } else {
      AppSnack.error(context, result.error!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: AutofillGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DosyLogo(size: 70),
                  SizedBox(height: 40),
                  TextFormField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: [AutofillHints.email],
                    inputFormatters: InputFormatters.email,
                    validator: Validators.email,
                    decoration: InputDecoration(
                      labelText: 'E-mail',
                      prefixIcon: Icon(Icons.mail_outline),
                    ),
                  ),
                  SizedBox(height: 16),
                  PasswordField(
                    controller: _passCtrl,
                    label: 'Senha',
                    action: TextInputAction.done,
                    validator: (v) => Validators.required(v, field: 'a senha'),
                    onSubmitted: _handleLogin,
                  ),
                  SizedBox(height: 28),
                  LoadingButton(
                    label: 'Entrar',
                    loading: _loading,
                    onPressed: _handleLogin,
                  ),
                  SizedBox(height: 8),
                  TextButton(
                    onPressed: widget.onGoToRegister,
                    child: Text('Criar nova conta'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CadastroScreen extends StatefulWidget {
  final VoidCallback onRegisterSuccess;
  final VoidCallback onBackToLogin;
  const CadastroScreen({
    super.key,
    required this.onRegisterSuccess,
    required this.onBackToLogin,
  });

  @override
  State<CadastroScreen> createState() => _CadastroScreenState();
}

class _CadastroScreenState extends State<CadastroScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [_nameCtrl, _emailCtrl, _passCtrl, _confirmCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _register() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);
    final result = await AuthService.instance.register(
      name: _nameCtrl.text,
      email: _emailCtrl.text,
      password: _passCtrl.text,
    );
    if (!mounted) return;
    setState(() => _loading = false);

    if (result.success) {
      widget.onRegisterSuccess();
    } else {
      AppSnack.error(context, result.error!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Criar Conta'),
        leading: IconButton(
          icon: Icon(Icons.arrow_back),
          onPressed: widget.onBackToLogin,
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            children: [
              TextFormField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                maxLength: Limits.nameMax,
                inputFormatters: InputFormatters.personName,
                validator: Validators.personName,
                decoration: InputDecoration(
                  labelText: 'Nome completo',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              SizedBox(height: 8),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                inputFormatters: InputFormatters.email,
                validator: Validators.email,
                decoration: InputDecoration(
                  labelText: 'E-mail',
                  prefixIcon: Icon(Icons.mail_outline),
                ),
              ),
              SizedBox(height: 16),
              PasswordField(
                controller: _passCtrl,
                label: 'Senha (6 a 20, com letra e número)',
                validator: Validators.password,
                showCounter: true,
              ),
              SizedBox(height: 8),
              PasswordField(
                controller: _confirmCtrl,
                label: 'Repita a senha',
                action: TextInputAction.done,
                validator: Validators.confirmPassword(() => _passCtrl.text),
                onSubmitted: _register,
              ),
              SizedBox(height: 28),
              LoadingButton(
                label: 'Cadastrar',
                loading: _loading,
                onPressed: _register,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
