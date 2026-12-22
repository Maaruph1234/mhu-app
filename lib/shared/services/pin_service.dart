import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Two separate PINs, on purpose:
///
///  - Login PIN: a local, device-only quick-login convenience -- exactly
///    the same trust level as the existing biometric-login toggle on
///    login_screen.dart (it re-authenticates an already-valid Supabase
///    session; if that session expired, the caller falls back to a normal
///    email/password sign-in). Hashed (SHA-256) and stored in
///    SharedPreferences -- never sent to the backend, never used to gate
///    money movement.
///
///  - Transaction PIN: the one that actually has to be secure, because it
///    gates real money leaving the wallet (send to MHU user, send to
///    bank). Stored server-side as a bcrypt hash
///    (users.transaction_pin_hash) and verified via a SECURITY DEFINER RPC
///    -- see supabase/pin_schema.sql. Survives reinstalls and can't be
///    bypassed by clearing local app storage, unlike the login PIN.
class PinService {
  static const _keyLoginPinHash = 'login_pin_hash';

  // ── Login PIN (local, device-only) ─────────────────────────────
  // Legacy format (plain SHA-256 of a 4-6 digit PIN) is trivially reversible,
  // so new PINs are stored as "v2:<salt>:<hash>" -- random salt + 20,000
  // rounds of HMAC-SHA256. Old hashes still verify and are upgraded on first
  // successful use.
  String _legacyHash(String pin) => sha256.convert(utf8.encode(pin)).toString();

  String _hashV2(String pin, String salt) {
    var digest = Hmac(sha256, utf8.encode(salt)).convert(utf8.encode(pin)).bytes;
    for (var i = 0; i < 20000; i++) {
      digest = Hmac(sha256, utf8.encode(salt)).convert(digest).bytes;
    }
    return base64Encode(digest);
  }

  String _newSalt() {
    final r = Random.secure();
    return base64Encode(List<int>.generate(16, (_) => r.nextInt(256)));
  }

  static const _keyTxnPinMirror = 'txn_pin_mirror_hash';

  bool _matches(String? saved, String pin) {
    if (saved == null || !saved.startsWith('v2:')) return false;
    final parts = saved.split(':');
    return parts.length == 3 && parts[2] == _hashV2(pin, parts[1]);
  }

  Future<void> setLoginPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    // Login PIN must differ from the transaction PIN (checked against a
    // salted hash mirrored on this device when the transaction PIN is set).
    if (_matches(prefs.getString(_keyTxnPinMirror), pin)) {
      throw Exception('Your login PIN must be different from your transaction PIN.');
    }
    final salt = _newSalt();
    await prefs.setString(_keyLoginPinHash, 'v2:$salt:${_hashV2(pin, salt)}');
  }

  Future<bool> hasLoginPin() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyLoginPinHash) != null;
  }

  Future<bool> verifyLoginPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyLoginPinHash);
    if (saved == null) return false;
    if (saved.startsWith('v2:')) {
      final parts = saved.split(':');
      return parts.length == 3 && parts[2] == _hashV2(pin, parts[1]);
    }
    final ok = saved == _legacyHash(pin);
    if (ok) {
      try {
        await setLoginPin(pin); // upgrade the old hash
      } catch (_) {}
    }
    return ok;
  }

  Future<void> clearLoginPin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyLoginPinHash);
  }

  // ── Transaction PIN (server-side, via RPCs in pin_schema.sql) ──
  Future<void> setTransactionPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    if (_matches(prefs.getString(_keyLoginPinHash), pin)) {
      throw Exception('Your transaction PIN must be different from your login PIN.');
    }
    await Supabase.instance.client.rpc('set_transaction_pin', params: {'p_pin': pin});
    final salt = _newSalt();
    await prefs.setString(_keyTxnPinMirror, 'v2:$salt:${_hashV2(pin, salt)}');
  }

  Future<bool> hasTransactionPin() async {
    final res = await Supabase.instance.client.rpc('has_transaction_pin');
    return res as bool? ?? false;
  }

  Future<bool> verifyTransactionPin(String pin) async {
    final res = await Supabase.instance.client.rpc('verify_transaction_pin', params: {'p_pin': pin});
    return res as bool? ?? false;
  }
}
