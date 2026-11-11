import 'package:shared_preferences/shared_preferences.dart';

/// CAMADA 2 — Persistência local: o "Motor Selecionado" do diagrama.
///
/// O [StorageService] não sabe COMO os dados são gravados; ele só conversa com
/// este contrato. Para trocar SharedPreferences por Hive ou SQLite, basta criar
/// outra classe que implemente [StorageEngine] — nenhuma tela muda.
abstract class StorageEngine {
  Future<String?> readString(String key);
  Future<void> writeString(String key, String value);
  Future<bool?> readBool(String key);
  Future<void> writeBool(String key, bool value);
  Future<void> remove(String key);
}

/// Motor escolhido para o Dosy: SharedPreferences (chave → valor).
/// - Android: arquivo XML privado do app.
/// - iOS: NSUserDefaults.
/// - Web/Chrome: localStorage do navegador (chaves com prefixo "flutter.").
class SharedPreferencesEngine implements StorageEngine {
  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  @override
  Future<String?> readString(String key) async => (await _prefs).getString(key);

  @override
  Future<void> writeString(String key, String value) async =>
      (await _prefs).setString(key, value);

  @override
  Future<bool?> readBool(String key) async => (await _prefs).getBool(key);

  @override
  Future<void> writeBool(String key, bool value) async =>
      (await _prefs).setBool(key, value);

  @override
  Future<void> remove(String key) async => (await _prefs).remove(key);
}
