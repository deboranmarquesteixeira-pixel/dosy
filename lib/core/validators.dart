import 'package:flutter/services.dart';

/// Limites de todos os campos do app em um lugar só.
/// Se precisar mudar um limite, mude só aqui.
class Limits {
  Limits._();

  static const int nameMin = 3;
  static const int nameMax = 50;
  static const int emailMax = 80;
  static const int passwordMin = 6;
  static const int passwordMax = 20;
  static const int phoneDigits = 11; // DDD + 9 dígitos

  static const int medNameMin = 2;
  static const int medNameMax = 40;
  static const int doseMaxChars = 6; // ex: 1000.5
  static const double doseMaxValue = 5000;
  static const int instructionsMax = 120;
  static const int stockMax = 999;
  static const int maxCustomTimes = 6;
  static const int maxMedications = 30;

  static const int relationMax = 20;
  static const int chatMessageMax = 300;
  static const int chatHistoryMax = 60; // mensagens guardadas no aparelho
}

/// Funções de validação usadas pelos TextFormField (retornam a mensagem de erro ou null).
class Validators {
  Validators._();

  static final RegExp _email = RegExp(
    r'^[\w.+-]+@[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)*\.[a-zA-Z]{2,}$',
  );
  static final RegExp _personName = RegExp(r"^[A-Za-zÀ-ÖØ-öø-ÿ' ]+$");
  static final RegExp _hasLetter = RegExp(r'[A-Za-z]');
  static final RegExp _hasDigit = RegExp(r'\d');

  static String? personName(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Informe o nome.';
    if (v.length < Limits.nameMin) {
      return 'O nome precisa ter pelo menos ${Limits.nameMin} letras.';
    }
    if (v.length > Limits.nameMax) {
      return 'Máximo de ${Limits.nameMax} caracteres.';
    }
    if (!_personName.hasMatch(v)) return 'Use apenas letras e espaços.';
    return null;
  }

  static String? email(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Informe o e-mail.';
    if (v.length > Limits.emailMax) return 'E-mail muito longo.';
    if (!_email.hasMatch(v)) return 'E-mail inválido (ex: nome@email.com).';
    return null;
  }

  static String? password(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Informe a senha.';
    if (v.length < Limits.passwordMin) {
      return 'Mínimo de ${Limits.passwordMin} caracteres.';
    }
    if (v.length > Limits.passwordMax) {
      return 'Máximo de ${Limits.passwordMax} caracteres.';
    }
    if (v.contains(' ')) return 'A senha não pode ter espaços.';
    if (!_hasLetter.hasMatch(v) || !_hasDigit.hasMatch(v)) {
      return 'Use pelo menos 1 letra e 1 número.';
    }
    return null;
  }

  /// Só confere se foi preenchido (usado no login, para não revelar a regra).
  static String? required(String? value, {String field = 'este campo'}) {
    if ((value ?? '').trim().isEmpty) return 'Preencha $field.';
    return null;
  }

  static String? Function(String?) confirmPassword(String Function() original) {
    return (value) {
      if ((value ?? '').isEmpty) return 'Repita a senha.';
      if (value != original()) return 'As senhas não são iguais.';
      return null;
    };
  }

  static String? medicationName(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Informe o nome do medicamento.';
    if (v.length < Limits.medNameMin) return 'Nome muito curto.';
    if (v.length > Limits.medNameMax) {
      return 'Máximo de ${Limits.medNameMax} caracteres.';
    }
    if (!_hasLetter.hasMatch(v)) return 'O nome precisa ter letras.';
    return null;
  }

  static String? dose(String? value) {
    final v = (value ?? '').trim().replaceAll(',', '.');
    if (v.isEmpty) return 'Informe a dose.';
    final number = double.tryParse(v);
    if (number == null) return 'Use apenas números.';
    if (number <= 0) return 'Deve ser maior que zero.';
    if (number > Limits.doseMaxValue) {
      return 'Máx. ${Limits.doseMaxValue.toInt()}.';
    }
    return null;
  }

  static String? stock(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Informe a quantidade.';
    final number = int.tryParse(v);
    if (number == null) return 'Use apenas números inteiros.';
    if (number > Limits.stockMax) {
      return 'Máximo de ${Limits.stockMax} unidades.';
    }
    return null;
  }

  static String? optionalText(String? value, int max) {
    if ((value ?? '').trim().length > max) return 'Máximo de $max caracteres.';
    return null;
  }

  static String? phone(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return 'Informe o telefone.';
    if (digits.length < 10 || digits.length > Limits.phoneDigits) {
      return 'Telefone inválido. Use DDD + número.';
    }
    return null;
  }

  static String? optionalEmail(String? value) {
    if ((value ?? '').trim().isEmpty) return null;
    return email(value);
  }
}

/// Filtros que bloqueiam o teclado de digitar caracteres errados.
class InputFormatters {
  InputFormatters._();

  static final List<TextInputFormatter> personName = [
    FilteringTextInputFormatter.allow(RegExp(r"[A-Za-zÀ-ÖØ-öø-ÿ' ]")),
    LengthLimitingTextInputFormatter(Limits.nameMax),
  ];

  static final List<TextInputFormatter> email = [
    FilteringTextInputFormatter.deny(RegExp(r'\s')),
    LengthLimitingTextInputFormatter(Limits.emailMax),
  ];

  static final List<TextInputFormatter> password = [
    FilteringTextInputFormatter.deny(RegExp(r'\s')),
    LengthLimitingTextInputFormatter(Limits.passwordMax),
  ];

  static final List<TextInputFormatter> medicationName = [
    FilteringTextInputFormatter.allow(RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿ0-9 +\-./]')),
    LengthLimitingTextInputFormatter(Limits.medNameMax),
  ];

  /// Número com no máximo uma vírgula/ponto e 2 casas decimais.
  static final List<TextInputFormatter> dose = [
    FilteringTextInputFormatter.allow(RegExp(r'^\d{0,4}([.,]\d{0,2})?')),
    LengthLimitingTextInputFormatter(Limits.doseMaxChars + 1),
  ];

  static final List<TextInputFormatter> stock = [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(3),
  ];

  static final List<TextInputFormatter> phone = [_PhoneMaskFormatter()];
}

/// Formata o telefone enquanto digita: (11) 91234-5678
class _PhoneMaskFormatter extends TextInputFormatter {
  static final RegExp _nonDigit = RegExp(r'\D');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var d = newValue.text.replaceAll(_nonDigit, '');
    final oldDigits = oldValue.text.replaceAll(_nonDigit, '');
    // Apagou só um símbolo da máscara ("-", ")"): apaga o número antes dele.
    if (newValue.text.length < oldValue.text.length &&
        d == oldDigits &&
        d.isNotEmpty) {
      d = d.substring(0, d.length - 1);
    }
    if (d.length > Limits.phoneDigits) d = d.substring(0, Limits.phoneDigits);
    final buffer = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i == 0) buffer.write('(');
      if (i == 2) buffer.write(') ');
      if (i == (d.length == 11 ? 7 : 6)) buffer.write('-');
      buffer.write(d[i]);
    }
    final text = buffer.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
