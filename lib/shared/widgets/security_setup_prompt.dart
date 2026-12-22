import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_sizes.dart';
import '../../core/theme/text_styles.dart';
import '../../features/auth/presentation/screens/set_pin_screen.dart';
import '../services/auth_preferences_service.dart';
import '../services/pin_service.dart';

/// Shown once per app launch (after any login or app update) when the user
/// hasn't set a transaction PIN and/or hasn't turned on biometrics.
bool _promptedThisLaunch = false;

Future<void> maybePromptSecuritySetup(BuildContext context) async {
  if (_promptedThisLaunch) return;
  _promptedThisLaunch = true;

  final prefs = AuthPreferencesService();
  final pins = PinService();

  bool hasTxnPin = true;
  try {
    hasTxnPin = await pins.hasTransactionPin();
  } catch (_) {
    hasTxnPin = true; // can't tell -- don't nag
  }
  final canBio = await prefs.canUseBiometrics();
  final bioOn = await prefs.isBiometricEnabled();
  final needBio = canBio && !bioOn;

  if (hasTxnPin && !needBio) return;
  if (!context.mounted) return;

  // Transaction PIN first (it protects money), then biometrics.
  if (!hasTxnPin) {
    final setNow = await _ask(
      context,
      icon: Icons.security_rounded,
      title: 'Set your transaction PIN',
      body: 'Your PIN confirms every payment and transfer. Set it now to keep your money safe.',
      action: 'Set PIN',
    );
    if (setNow == true && context.mounted) {
      await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => SetPinScreen(
            title: 'Set Transaction PIN',
            subtitle: 'Required to authorize money leaving your wallet',
            onSave: (pin) => pins.setTransactionPin(pin),
          ),
        ),
      );
    }
  }

  if (needBio && context.mounted) {
    final enable = await _ask(
      context,
      icon: Icons.fingerprint_rounded,
      title: 'Turn on biometrics',
      body: 'Log in and pay faster with your fingerprint or Face ID.',
      action: 'Enable',
    );
    if (enable == true) {
      final ok = await prefs.authenticateWithBiometrics();
      if (ok) {
        final email = Supabase.instance.client.auth.currentUser?.email;
        if (email != null) await prefs.saveEmailForBiometric(email);
        await prefs.setBiometricEnabled(true);
        await prefs.setBiometricPaymentEnabled(true);
      } else if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Biometrics not enabled. You can turn it on later in PIN & Biometrics.'),
          ),
        );
      }
    }
  }
}

Future<bool?> _ask(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String body,
  required String action,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isDismissible: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSizes.pagePadding, 24, AppSizes.pagePadding, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: AppColors.lightBlue, shape: BoxShape.circle),
              child: Icon(icon, color: AppColors.primaryBlue, size: 36),
            ),
            const SizedBox(height: 16),
            Text(title, style: AppTextStyles.h3, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              body,
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(action),
              ),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Not now'),
            ),
          ],
        ),
      ),
    ),
  );
}
