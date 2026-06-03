import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Active UI language. Three supported in this demo: English, Uzbek, Russian.
class LocaleProvider extends ChangeNotifier {
  LocaleProvider() {
    _load();
  }

  static const _key = 'locale';
  static const _storage = FlutterSecureStorage();
  static const supported = ['en', 'uz', 'ru'];

  String _lang = 'en';
  String get lang => _lang;

  Future<void> _load() async {
    final raw = await _storage.read(key: _key);
    if (raw != null && supported.contains(raw)) {
      _lang = raw;
      notifyListeners();
    }
  }

  Future<void> setLang(String code) async {
    if (!supported.contains(code) || code == _lang) return;
    _lang = code;
    notifyListeners();
    await _storage.write(key: _key, value: code);
  }
}
