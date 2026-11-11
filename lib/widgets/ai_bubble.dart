import 'package:flutter/material.dart';

import '../core/app_theme.dart';

/// Balão flutuante do assistente (estilo botão de WhatsApp), sempre no canto da tela.
class AiBubble extends StatelessWidget {
  final VoidCallback onPressed;
  const AiBubble({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Abrir assistente de remédios',
      child: Tooltip(
        message: 'Tirar dúvida com o assistente',
        child: Material(
          color: AppColors.primary,
          shape: CircleBorder(),
          elevation: 6,
          shadowColor: Colors.black54,
          child: InkWell(
            customBorder: CircleBorder(),
            onTap: onPressed,
            child: SizedBox(
              width: 68,
              height: 68,
              child: Icon(
                Icons.smart_toy_rounded,
                size: 36,
                color: AppColors.onPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
