import 'package:flutter/material.dart';

import 'core/app_settings.dart';
import 'core/app_theme.dart';
import 'core/responsive.dart';
import 'screens/ai_screen.dart';
import 'screens/auth_screens.dart';
import 'screens/calendar_screen.dart';
import 'screens/home_screen.dart';
import 'screens/medications_screens.dart';
import 'screens/profile_screens.dart';
import 'models/app_models.dart';
import 'services/auth_service.dart';
import 'services/storage_service.dart';
import 'widgets/ai_bubble.dart';
import 'widgets/common_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.load(); // tema e tamanho da letra escolhidos antes
  // Rodando pelo rodar.bat (modo de teste): o app já abre com exemplos de remédios,
  // histórico com todos os status e cuidadores, se ainda não houver nada cadastrado.
  if (const bool.fromEnvironment('DEMO_DATA')) {
    await StorageService.instance.loadDemoDataIfEmpty();
    // Conta de teste (só se ainda não existir nenhuma): teste@dosy.com / teste123
    final db = StorageService.instance;
    if (!(await db.getUserProfile()).exists) {
      await db.saveUserProfile(
        UserProfile(
          name: 'Maria Teste',
          email: 'teste@dosy.com',
          passwordHash: AuthService.hashPassword('teste@dosy.com', 'teste123'),
        ),
      );
    }
  }
  runApp(DosyApp());
}

class DosyApp extends StatefulWidget {
  const DosyApp({super.key});

  @override
  State<DosyApp> createState() => _DosyAppState();
}

class _DosyAppState extends State<DosyApp> {
  @override
  void initState() {
    super.initState();
    AppSettings.changes.addListener(_onSettingsChanged);
  }

  @override
  void dispose() {
    AppSettings.changes.removeListener(_onSettingsChanged);
    super.dispose();
  }

  /// Quando a pessoa troca a cor ou a letra, redesenha todas as telas abertas
  /// (sem perder o que estava preenchido).
  void _onSettingsChanged() {
    setState(() {});
    void rebuild(Element el) {
      el.markNeedsBuild();
      el.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(AppSettings.theme.value);
    final scale = AppSettings.fontSize.value.scale;

    return MaterialApp(
      title: 'Dosy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(palette),
      builder: (context, child) => MediaQuery(
        // Respeita o tamanho de letra do celular e soma o escolhido no app (com limite).
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(
            (MediaQuery.textScalerOf(context).scale(1) * scale).clamp(1.0, 1.8),
          ),
        ),
        child: child!,
      ),
      home: AppFlowController(),
    );
  }
}

enum AppStage { loading, onboarding, login, register, main }

/// Decide qual tela mostrar: boas-vindas, login, cadastro ou o app.
class AppFlowController extends StatefulWidget {
  const AppFlowController({super.key});

  @override
  State<AppFlowController> createState() => _AppFlowControllerState();
}

class _AppFlowControllerState extends State<AppFlowController> {
  final StorageService _db = StorageService.instance;
  AppStage _stage = AppStage.loading;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  /// Ao abrir o app: pula as boas-vindas se já viu e entra direto se já estava logado.
  Future<void> _restoreSession() async {
    final onboardingDone = await _db.isOnboardingDone();
    final loggedIn = await _db.isLoggedIn();
    final profile = await _db.getUserProfile();
    if (!mounted) return;
    setState(() {
      if (!onboardingDone) {
        _stage = AppStage.onboarding;
      } else if (loggedIn && profile.exists) {
        _stage = AppStage.main;
      } else {
        _stage = profile.exists ? AppStage.login : AppStage.register;
      }
    });
  }

  void _go(AppStage stage) => setState(() => _stage = stage);

  void _onLoggedIn() => setState(() {
    _tabIndex = 0;
    _stage = AppStage.main;
  });

  /// Abre o chat com o assistente (o "balão" flutuante).
  Future<void> _openAssistant() async {
    await Navigator.push(context, AppRoute(builder: (_) => AiBulaScreen()));
    // Ao voltar, recarrega a aba (a IA pode ter mostrado algo que a pessoa marcou).
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    switch (_stage) {
      case AppStage.loading:
        return Scaffold(body: Center(child: CircularProgressIndicator()));
      case AppStage.onboarding:
        return ResponsiveCenter(
          maxWidth: Breakpoints.formMax,
          child: OnboardingScreen(
            onFinish: () async {
              await _db.setOnboardingDone();
              final profile = await _db.getUserProfile();
              _go(profile.exists ? AppStage.login : AppStage.register);
            },
          ),
        );
      case AppStage.login:
        return ResponsiveCenter(
          maxWidth: Breakpoints.formMax,
          child: LoginScreen(
            onLoginSuccess: _onLoggedIn,
            onGoToRegister: () => _go(AppStage.register),
          ),
        );
      case AppStage.register:
        return ResponsiveCenter(
          maxWidth: Breakpoints.formMax,
          child: CadastroScreen(
            onRegisterSuccess: _onLoggedIn,
            onBackToLogin: () => _go(AppStage.login),
          ),
        );
      case AppStage.main:
        return _buildMain();
    }
  }

  Widget _buildMain() {
    final tabs = <Widget>[
      HomeScreen(
        onOpenAssistant: _openAssistant,
        onOpenMedsTab: () => setState(() => _tabIndex = 1),
      ),
      MedicationsScreen(),
      CalendarScreen(),
      ProfileAndSettingsHub(onLogout: () => _go(AppStage.login)),
    ];

    const destinations = [
      (Icons.home_outlined, Icons.home_rounded, 'Início'),
      (Icons.medication_outlined, Icons.medication_rounded, 'Remédios'),
      (Icons.calendar_month_outlined, Icons.calendar_month_rounded, 'Agenda'),
      (Icons.person_outline_rounded, Icons.person_rounded, 'Perfil'),
    ];

    // A KeyedSubtree faz cada aba recarregar os dados ao ser aberta.
    final content = ResponsiveCenter(
      child: KeyedSubtree(key: ValueKey(_tabIndex), child: tabs[_tabIndex]),
    );
    void select(int i) => setState(() => _tabIndex = i);
    final bubble = AiBubble(onPressed: _openAssistant);

    // Computador / tablet deitado: menu na lateral.
    if (Breakpoints.isWide(context)) {
      return Scaffold(
        floatingActionButton: bubble,
        body: Row(
          children: [
            NavigationRail(
              backgroundColor: AppColors.card,
              indicatorColor: AppColors.primary.withValues(alpha: 0.22),
              selectedIndex: _tabIndex,
              onDestinationSelected: select,
              labelType: NavigationRailLabelType.all,
              leading: Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: DosyLogo(size: 36),
              ),
              selectedLabelTextStyle: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
              unselectedLabelTextStyle: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
              ),
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(
                    icon: Icon(d.$1, color: AppColors.textSecondary),
                    selectedIcon: Icon(d.$2, color: AppColors.primary),
                    label: Text(d.$3),
                  ),
              ],
            ),
            Expanded(child: content),
          ],
        ),
      );
    }

    // Celular: menu embaixo e balão da IA no canto.
    return Scaffold(
      body: content,
      floatingActionButton: bubble,
      bottomNavigationBar: NavigationBar(
        height: 72,
        selectedIndex: _tabIndex,
        onDestinationSelected: select,
        destinations: [
          for (final d in destinations)
            NavigationDestination(
              icon: Icon(d.$1, size: 28, color: AppColors.textSecondary),
              selectedIcon: Icon(d.$2, size: 28, color: AppColors.primary),
              label: d.$3,
            ),
        ],
      ),
    );
  }
}
