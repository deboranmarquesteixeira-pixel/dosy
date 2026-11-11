import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Tamanhos de tela usados para adaptar o layout.
class Breakpoints {
  Breakpoints._();

  /// A partir desta largura (tablet deitado / computador) o menu vai para a lateral.
  static const double wide = 840;

  /// Largura máxima do conteúdo para não ficar "esticado" no computador.
  static const double contentMax = 760;

  /// Largura máxima de telas de formulário simples (login, cadastro).
  static const double formMax = 460;

  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= wide;
}

/// Centraliza o conteúdo e limita a largura em telas grandes. No celular não muda nada.
class ResponsiveCenter extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const ResponsiveCenter({
    super.key,
    required this.child,
    this.maxWidth = Breakpoints.contentMax,
  });

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.background,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      ),
    );
  }
}

/// Use no lugar de MaterialPageRoute: a tela aberta também fica centralizada no computador.
class AppRoute<T> extends MaterialPageRoute<T> {
  AppRoute({
    required WidgetBuilder builder,
    double maxWidth = Breakpoints.contentMax,
  }) : super(
         builder: (context) =>
             ResponsiveCenter(maxWidth: maxWidth, child: builder(context)),
       );
}
