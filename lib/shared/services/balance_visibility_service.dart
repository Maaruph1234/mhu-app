import 'package:shared_preferences/shared_preferences.dart';

/// Persists the "hide my balance" toggle so it survives app restarts --
/// previously BalanceCard (home) and WalletScreen each kept this as plain
/// widget state, which meant it silently reset to visible every time the
/// app was closed and reopened. Shared by both screens so hiding the
/// balance in one place is reflected in the other too.
class BalanceVisibilityService {
  static const _keyBalanceHidden = 'balance_hidden';

  Future<bool> isHidden() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyBalanceHidden) ?? false;
  }

  Future<void> setHidden(bool hidden) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBalanceHidden, hidden);
  }
}
