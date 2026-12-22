import 'package:flutter/material.dart';
import '../../features/auth/presentation/screens/set_pin_screen.dart';
import '../../features/auth/presentation/screens/verify_pin_screen.dart';
import '../services/pin_service.dart';
import '../services/auth_preferences_service.dart';

/// Call this immediately before any action that moves real money out of the
/// wallet (send to MHU user, send to bank). Returns true only once the
/// transaction has been authorized -- if the user has never set a PIN yet,
/// this prompts them to set one up first (can't verify a PIN that doesn't
/// exist), and only returns true if that setup completes successfully.
///
/// If the user has turned on "Biometric for Payments" (Security /
/// PIN settings), this tries fingerprint/Face ID first -- on success that's
/// enough to authorize, no PIN entry needed. If biometrics fail, get
/// cancelled, or aren't turned on, it falls back to the PIN pad exactly as
/// before, so a PIN is always available as a fallback.
Future<bool> requireTransactionPin(BuildContext context) async {
  final pinService = PinService();
  final hasPin = await pinService.hasTransactionPin();

  if (!hasPin) {
    if (!context.mounted) return false;
    final setResult = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SetPinScreen(
          title: 'Set Transaction PIN',
          subtitle: 'Set a PIN to authorize money leaving your wallet',
          onSave: (pin) => pinService.setTransactionPin(pin),
        ),
      ),
    );
    return setResult == true;
  }

  final authPrefs = AuthPreferencesService();
  final biometricPaymentEnabled = await authPrefs.isBiometricPaymentEnabled();
  if (biometricPaymentEnabled) {
    final canUse = await authPrefs.canUseBiometrics();
    if (canUse) {
      final ok = await authPrefs.authenticateWithBiometrics();
      if (ok) return true;
      // Fall through to the PIN pad rather than blocking the transaction
      // outright -- a failed/cancelled fingerprint scan shouldn't be a
      // dead end. Surfaced with a message now (was silent before) because
      // on Android, when a phone has BOTH fingerprint and face enrolled,
      // the OS's BiometricPrompt is known to only honor the fingerprint
      // sensor for a "strong biometric" request and will reject/ignore a
      // face-only attempt -- this is a platform limitation (confirmed
      // against flutter/flutter#107210), not something local_auth's public
      // API lets an app override. Without this message, that looked like
      // Face ID silently "not working" rather than a deliberate fallback.
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Biometric authentication didn't go through — enter your PIN instead. "
              '(On some Android phones with both fingerprint and face set up, '
              'the system only accepts fingerprint here.)',
            ),
            duration: Duration(seconds: 4),
          ),
        );
      }
    }
  }

  if (!context.mounted) return false;
  final result = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => VerifyPinScreen(
        title: 'Confirm Transaction',
        subtitle: 'Enter your transaction PIN to continue',
        onVerify: (pin) => pinService.verifyTransactionPin(pin),
      ),
    ),
  );
  return result == true;
}
