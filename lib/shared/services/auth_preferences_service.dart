import 'package:shared_preferences/shared_preferences.dart';
import 'package:local_auth/local_auth.dart';

enum LoginFrequency { everyOpen, daily, weekly, never }

class AuthPreferencesService {
  static const _keyBiometricEnabled = 'biometric_enabled';
  static const _keyBiometricPaymentEnabled = 'biometric_payment_enabled';
  static const _keyLoginFrequency = 'login_frequency';
  static const _keyLastLoginTime = 'last_login_time';
  static const _keySavedPhone = 'saved_phone';
  static const _keySavedEmail = 'saved_email';

  final LocalAuthentication _localAuth = LocalAuthentication();

  Future<bool> canUseBiometrics() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      return canCheck && isSupported;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateWithBiometrics() async {
    try {
      return await _localAuth.authenticate(
        localizedReason: 'Authenticate to access MHU',
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
    } catch (e) {
      // Previously swallowed silently -- logged now so a real platform
      // error (e.g. the FlutterFragmentActivity requirement this project
      // was missing) shows up somewhere instead of just looking like a
      // toggle that does nothing.
      // ignore: avoid_print
      print('authenticateWithBiometrics failed: $e');
      return false;
    }
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBiometricEnabled, enabled);
  }

  Future<bool> isBiometricEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyBiometricEnabled) ?? false;
  }

  /// Separate from login biometrics -- a user might want fingerprint/Face
  /// ID to unlock the app but still prefer a PIN before money moves (or
  /// vice versa), so these are independent toggles.
  Future<void> setBiometricPaymentEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBiometricPaymentEnabled, enabled);
  }

  Future<bool> isBiometricPaymentEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyBiometricPaymentEnabled) ?? false;
  }

  Future<void> setLoginFrequency(LoginFrequency frequency) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLoginFrequency, frequency.name);
  }

  Future<LoginFrequency> getLoginFrequency() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_keyLoginFrequency) ?? 'everyOpen';
    return LoginFrequency.values.firstWhere(
      (e) => e.name == value,
      orElse: () => LoginFrequency.everyOpen,
    );
  }

  Future<void> recordLoginTime() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      _keyLastLoginTime,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<void> savePhoneForBiometric(String phone) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySavedPhone, phone);
  }

  Future<String?> getSavedPhone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keySavedPhone);
  }

  // Email is now the primary sign-in identifier (see login_screen.dart /
  // register_screen.dart -- registration matches the web app's BVN-gated,
  // email+password flow rather than phone/SMS OTP). Kept alongside the
  // phone helpers above rather than replacing them, since
  // security_settings_screen.dart still reads a phone off the Supabase
  // user where available.
  Future<void> saveEmailForBiometric(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySavedEmail, email);
  }

  Future<String?> getSavedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keySavedEmail);
  }

  /// Check if the session is still considered "fresh" based on
  /// the user's chosen login frequency preference
  Future<bool> isSessionStillValid() async {
    final frequency = await getLoginFrequency();
    if (frequency == LoginFrequency.never) return true;

    final prefs = await SharedPreferences.getInstance();
    final lastLoginMs = prefs.getInt(_keyLastLoginTime);
    if (lastLoginMs == null) return false;

    final lastLogin = DateTime.fromMillisecondsSinceEpoch(lastLoginMs);
    final now = DateTime.now();
    final diff = now.difference(lastLogin);

    switch (frequency) {
      case LoginFrequency.everyOpen:
        return false; // Always require re-auth
      case LoginFrequency.daily:
        return diff.inHours < 24;
      case LoginFrequency.weekly:
        return diff.inDays < 7;
      case LoginFrequency.never:
        return true;
    }
  }

  /// A device is "trusted" for an account once an email code was entered on
  /// it. Reinstalling the app wipes this, so the next login asks for a code
  /// again. Installs that predate this check (same email already saved on the
  /// device) are treated as trusted so existing users aren't asked on update.
  Future<bool> isDeviceTrusted(String userId, String email) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('device_trusted_$userId') == true) return true;
    final saved = prefs.getString(_keySavedEmail);
    if (saved != null && saved.toLowerCase() == email.toLowerCase()) {
      await prefs.setBool('device_trusted_$userId', true);
      return true;
    }
    return false;
  }

  Future<void> markDeviceTrusted(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('device_trusted_$userId', true);
  }

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyLastLoginTime);
  }
}
