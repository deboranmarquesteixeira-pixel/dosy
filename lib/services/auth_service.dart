import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/app_models.dart';
import 'storage_service.dart';

/// Resultado de uma tentativa de login/cadastro: deu certo ou a mensagem de erro.
class AuthResult {
  final bool success;
  final String? error;
  const AuthResult.ok() : success = true, error = null;
  const AuthResult.fail(this.error) : success = false;
}

/// Login local (a conta fica salva só neste aparelho).
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();
  factory AuthService() => instance;

  final StorageService _db = StorageService.instance;

  /// Transforma a senha em um código que não dá para "desfazer".
  static String hashPassword(String email, String password) {
    final bytes = utf8.encode('dosy:${email.trim().toLowerCase()}:$password');
    return sha256.convert(bytes).toString();
  }

  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final existing = await _db.getUserProfile();
    if (existing.exists &&
        existing.email.toLowerCase() == email.trim().toLowerCase()) {
      return const AuthResult.fail(
        'Já existe uma conta com este e-mail. Faça login.',
      );
    }
    await _db.saveUserProfile(
      UserProfile(
        name: name.trim(),
        email: email.trim().toLowerCase(),
        passwordHash: hashPassword(email, password),
      ),
    );
    await _db.setLoggedIn(true);
    return const AuthResult.ok();
  }

  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    final profile = await _db.getUserProfile();
    if (!profile.exists) {
      return const AuthResult.fail(
        'Nenhuma conta encontrada neste aparelho. Toque em "Criar nova conta".',
      );
    }

    final sameEmail = profile.email.toLowerCase() == email.trim().toLowerCase();
    var validPassword =
        profile.passwordHash == hashPassword(profile.email, password);

    // Conta criada na versão antiga (senha em texto puro): confere e já converte para hash.
    if (!validPassword &&
        profile.passwordHash.isEmpty &&
        profile.legacyPassword.isNotEmpty) {
      validPassword = profile.legacyPassword == password;
      if (validPassword && sameEmail) {
        profile.passwordHash = hashPassword(profile.email, password);
        await _db.saveUserProfile(profile);
      }
    }

    if (!sameEmail || !validPassword) {
      return const AuthResult.fail('E-mail ou senha incorretos.');
    }
    await _db.setLoggedIn(true);
    return const AuthResult.ok();
  }

  Future<AuthResult> changePassword({
    required String current,
    required String newPassword,
  }) async {
    final profile = await _db.getUserProfile();
    if (profile.passwordHash != hashPassword(profile.email, current)) {
      return const AuthResult.fail('A senha atual está incorreta.');
    }
    if (current == newPassword) {
      return const AuthResult.fail(
        'A nova senha precisa ser diferente da atual.',
      );
    }
    profile.passwordHash = hashPassword(profile.email, newPassword);
    await _db.saveUserProfile(profile);
    return const AuthResult.ok();
  }

  Future<void> logout() => _db.setLoggedIn(false);
}
