import 'package:shared_preferences/shared_preferences.dart';

class ConnectionStore {
  static const _keyHistory = 'connection_history';
  static const _keyLastUrl = 'last_url';

  final SharedPreferences _prefs;

  ConnectionStore(this._prefs);

  String? get lastUrl => _prefs.getString(_keyLastUrl);

  List<String> get history {
    return _prefs.getStringList(_keyHistory) ?? [];
  }

  Future<void> saveConnection(String url) async {
    await _prefs.setString(_keyLastUrl, url);
    final list = history;
    list.remove(url);
    list.insert(0, url);
    if (list.length > 10) list.removeLast();
    await _prefs.setStringList(_keyHistory, list);
  }

  Future<void> clearHistory() async {
    await _prefs.remove(_keyHistory);
    await _prefs.remove(_keyLastUrl);
  }
}
