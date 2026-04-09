import 'package:shared_preferences/shared_preferences.dart';

class ProService {
  static const _keyIsPro = 'is_pro';
  final SharedPreferences _prefs;

  ProService(this._prefs);

  bool get isPro => _prefs.getBool(_keyIsPro) ?? false;

  Future<void> activatePro() => _prefs.setBool(_keyIsPro, true);

  Future<void> deactivatePro() => _prefs.setBool(_keyIsPro, false);
}
