import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/services/pin_service.dart';
import '../../../../shared/services/auth_preferences_service.dart';
import 'set_pin_screen.dart';

/// What "Change PIN" on the profile screen now actually opens (it used to
/// be a no-op -- onTap: () {} -- with no PIN system behind it at all).
/// Manages two independent PINs: the local login PIN (device quick-login)
/// and the server-side transaction PIN (required before money leaves the
/// wallet).
class PinSettingsScreen extends StatefulWidget {
  /// true = only the biometrics toggles; false = only the PINs.
  final bool biometricsOnly;
  const PinSettingsScreen({super.key, this.biometricsOnly = false});

  @override
  State<PinSettingsScreen> createState() => _PinSettingsScreenState();
}

class _PinSettingsScreenState extends State<PinSettingsScreen> {
  final _pinService = PinService();
  final _authPrefs = AuthPreferencesService();
  bool _hasLoginPin = false;
  bool _hasTransactionPin = false;
  bool _canUseBiometrics = false;
  bool _biometricLoginEnabled = false;
  bool _biometricPaymentEnabled = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final login = await _pinService.hasLoginPin();
    bool txn = false;
    try {
      txn = await _pinService.hasTransactionPin();
    } catch (_) {
      // Not signed in yet, or pin_schema.sql hasn't been deployed --
      // either way, show "not set" rather than crashing this screen.
    }
    final canUseBiometrics = await _authPrefs.canUseBiometrics();
    final biometricLogin = await _authPrefs.isBiometricEnabled();
    final biometricPayment = await _authPrefs.isBiometricPaymentEnabled();

    // Self-heal accounts that already had a login PIN or biometric login
    // turned on before this screen started saving the email for them --
    // otherwise those users would stay stuck with no quick-login button on
    // the login screen until they toggled something again.
    if (login || biometricLogin) await _saveEmailForQuickLogin();

    if (mounted) {
      setState(() {
        _hasLoginPin = login;
        _hasTransactionPin = txn;
        _canUseBiometrics = canUseBiometrics;
        _biometricLoginEnabled = biometricLogin;
        _biometricPaymentEnabled = biometricPayment;
        _loading = false;
      });
    }
  }

  void _toggleBiometricLogin(bool value) async {
    if (value) {
      final ok = await _authPrefs.authenticateWithBiometrics();
      if (!ok) {
        // Used to fail here with zero feedback -- the switch just stayed
        // off with nothing explaining why.
        _showBiometricFailedMessage();
        return;
      }
      // The login screen only shows the biometric/PIN quick-login buttons
      // when there's a saved email on file, and that used to only ever get
      // saved from the manual email+password login screen -- so anyone who
      // set this up right after signing up (never having gone through that
      // screen) would enable it here and then see nothing on the login
      // screen at all. Save it here too, at the moment it's actually
      // turned on, using whichever account is currently signed in.
      await _saveEmailForQuickLogin();
    }
    await _authPrefs.setBiometricEnabled(value);
    if (mounted) setState(() => _biometricLoginEnabled = value);
  }

  Future<void> _saveEmailForQuickLogin() async {
    final email = Supabase.instance.client.auth.currentUser?.email;
    if (email != null) await _authPrefs.saveEmailForBiometric(email);
  }

  void _toggleBiometricPayment(bool value) async {
    if (value) {
      final ok = await _authPrefs.authenticateWithBiometrics();
      if (!ok) {
        _showBiometricFailedMessage();
        return;
      }
    }
    await _authPrefs.setBiometricPaymentEnabled(value);
    if (mounted) setState(() => _biometricPaymentEnabled = value);
  }

  void _showBiometricFailedMessage() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          "Couldn't verify your fingerprint/Face ID. Make sure one is set up in your device settings, then try again.",
        ),
      ),
    );
  }

  Future<void> _setLoginPin() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SetPinScreen(
          title: _hasLoginPin ? 'Change Login PIN' : 'Set Login PIN',
          subtitle: 'Used to quickly log in on this device',
          onSave: (pin) => _pinService.setLoginPin(pin),
        ),
      ),
    );
    if (saved == true) {
      // Same reasoning as _toggleBiometricLogin -- the login screen needs a
      // saved email to show the PIN quick-login button at all.
      await _saveEmailForQuickLogin();
      _load();
    }
  }

  Future<void> _setTransactionPin() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SetPinScreen(
          title: _hasTransactionPin ? 'Change Transaction PIN' : 'Set Transaction PIN',
          subtitle: 'Required to authorize money leaving your wallet',
          onSave: (pin) => _pinService.setTransactionPin(pin),
        ),
      ),
    );
    if (saved == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(widget.biometricsOnly ? 'Biometrics' : 'PINs', style: AppTextStyles.h3),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primaryBlue))
          : ListView(
              padding: const EdgeInsets.all(AppSizes.pagePadding),
              children: [
                if (!widget.biometricsOnly) ...[
                Text('Set your PIN', style: AppTextStyles.labelLarge.copyWith(color: AppColors.greyText)),
                const SizedBox(height: AppSizes.sm),
                _PinTile(
                  icon: Icons.lock_outline_rounded,
                  title: 'Login PIN',
                  subtitle: _hasLoginPin ? 'Set' : 'Not set',
                  isSet: _hasLoginPin,
                  onTap: _setLoginPin,
                ),
                const SizedBox(height: AppSizes.md),
                _PinTile(
                  icon: Icons.security_rounded,
                  title: 'Transaction PIN',
                  subtitle: _hasTransactionPin ? 'Set' : 'Not set',
                  isSet: _hasTransactionPin,
                  onTap: _setTransactionPin,
                ),
                ],
                if (widget.biometricsOnly && !_canUseBiometrics)
                  Text('Biometrics are not available on this device.',
                      style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText)),
                if (widget.biometricsOnly && _canUseBiometrics) ...[
                  _BiometricToggle(
                    icon: Icons.login_rounded,
                    title: 'Use for login',
                    value: _biometricLoginEnabled,
                    onChanged: _toggleBiometricLogin,
                  ),
                  const SizedBox(height: AppSizes.md),
                  _BiometricToggle(
                    icon: Icons.payments_outlined,
                    title: 'Use for payments',
                    value: _biometricPaymentEnabled,
                    onChanged: _toggleBiometricPayment,
                  ),
                ],
              ],
            ),
    );
  }
}

class _BiometricToggle extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _BiometricToggle({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.lightBlue,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: Icon(icon, color: AppColors.primaryBlue, size: 22),
          ),
          const SizedBox(width: AppSizes.md),
          Expanded(
            child: Text(title, style: AppTextStyles.labelMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          Switch(value: value, activeColor: AppColors.primaryBlue, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _PinTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isSet;
  final VoidCallback onTap;

  const _PinTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isSet,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.lightBlue,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: Icon(icon, color: AppColors.primaryBlue, size: 22),
          ),
          const SizedBox(width: AppSizes.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: AppTextStyles.labelMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSizes.sm),
          OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: AppSizes.xs),
              side: const BorderSide(color: AppColors.primaryBlue),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusRound)),
            ),
            child: Text(
              isSet ? 'Change' : 'Set up',
              style: AppTextStyles.labelMedium.copyWith(color: AppColors.primaryBlue, fontSize: 13),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
