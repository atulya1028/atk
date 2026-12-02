import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_storage_stub.dart' if (dart.library.html) 'app_storage_web.dart';

class AppStorage {
  AppStorage._();

  static const _secureStorage = FlutterSecureStorage();
  static final Map<String, String> _memory = <String, String>{};

  static Future<SharedPreferences?> _prefs() async {
    if (kIsWeb) return null;
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  static Future<void> write({required String key, required String value}) async {
    _memory[key] = value;
    if (kIsWeb) {
      setWebLocalStorage(key, value);
    }
    final prefs = await _prefs();
    if (prefs != null) {
      try {
        await prefs.setString(key, value);
      } catch (_) {}
    }
    try {
      await _secureStorage.write(key: key, value: value);
    } catch (_) {
      // Insecure web contexts (HTTP non-localhost) lack window.crypto.subtle.
      // Gracefully fall back to localStorage, SharedPreferences, and memory.
    }
  }

  static Future<String?> read({required String key}) async {
    if (_memory.containsKey(key) && _memory[key] != null && _memory[key]!.isNotEmpty) {
      return _memory[key];
    }
    if (kIsWeb) {
      final local = getWebLocalStorage(key);
      if (local != null && local.isNotEmpty) {
        _memory[key] = local;
        return local;
      }
    }
    final prefs = await _prefs();
    if (prefs != null) {
      try {
        final prefValue = prefs.getString(key);
        if (prefValue != null && prefValue.isNotEmpty) {
          _memory[key] = prefValue;
          return prefValue;
        }
      } catch (_) {}
    }
    try {
      final secure = await _secureStorage.read(key: key);
      if (secure != null && secure.isNotEmpty) {
        _memory[key] = secure;
        return secure;
      }
    } catch (_) {
      // Ignore insecure context failure
    }
    return _memory[key];
  }

  static Future<void> delete({required String key}) async {
    _memory.remove(key);
    if (kIsWeb) {
      removeWebLocalStorage(key);
    }
    final prefs = await _prefs();
    if (prefs != null) {
      try {
        await prefs.remove(key);
      } catch (_) {}
    }
    try {
      await _secureStorage.delete(key: key);
    } catch (_) {}
  }

  static Future<void> deleteAll() async {
    _memory.clear();
    if (kIsWeb) {
      clearWebLocalStorage();
    }
    final prefs = await _prefs();
    if (prefs != null) {
      try {
        for (final key in prefs.getKeys().where((k) => k.startsWith('atk_'))) {
          await prefs.remove(key);
        }
      } catch (_) {}
    }
    try {
      await _secureStorage.deleteAll();
    } catch (_) {}
  }
}
