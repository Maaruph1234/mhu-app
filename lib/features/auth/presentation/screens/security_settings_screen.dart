import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/services/auth_preferences_service.dart';
import 'pin_settings_screen.dart';

class SecuritySettingsScreen extends StatefulWidget {
  const SecuritySettingsScreen({super.key});

  @override
  State<SecuritySettingsScreen> createState() =>
      _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState extends State<SecuritySettingsScreen> {
  final _authPrefs = AuthPreferencesService();
  bool _biometricEnabled = false;
  bool _canUseBiometrics = false;
  LoginFrequency _frequency = LoginFrequency.everyOpen;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final canUse = await _authPrefs.canUseBiometrics();
    final enabled = await _authPrefs.isBiometricEnabled();
    final freq = await _authPrefs.getLoginFrequency();
    if (mounted) {
      setState(() {
        _canUseBiometrics = canUse;
        _biometricEnabled = enabled;
        _frequency = freq;
        _isLoading = false;
      });
    }
  }

  void _toggleBiometric(bool value) async {
    if (value) {
      final success = await _authPrefs.authenticateWithBiometrics();
      if (!success) return;

      final phone = Supabase.instance.client.auth.currentUser?.phone;
      if (phone != null) {
        await _authPrefs.savePhoneForBiometric(phone);
      }
    }
    await _authPrefs.setBiometricEnabled(value);
    setState(() => _biometricEnabled = value);
  }

  void _setFrequency(LoginFrequency freq) async {
    await _authPrefs.setLoginFrequency(freq);
    setState(() => _frequency = freq);
  }

  String _frequencyLabel(LoginFrequency freq) {
    switch (freq) {
      case LoginFrequency.everyOpen:
        return 'Every time I open the app';
      case LoginFrequency.daily:
        return 'Once a day';
      case LoginFrequency.weekly:
        return 'Once a week';
      case LoginFrequency.never:
        return 'Only when I log out';
    }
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
          onPressed: () => context.pop(),
        ),
        title: Text('Security', style: AppTextStyles.h3),
        bottom: PreferredSize(
          preferredSize: const Size(double.infinity, 1),
          child: Container(color: AppColors.border, height: 1),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primaryBlue),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(AppSizes.pagePadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const PinSettingsScreen()),
                    ),
                    child: Container(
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
                            child: const Icon(
                              Icons.pin_outlined,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                          const SizedBox(width: AppSizes.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('PIN & Biometrics', style: AppTextStyles.labelMedium),
                                Text(
                                  'Set your login and transaction PIN',
                                  style: AppTextStyles.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 14,
                            color: AppColors.greyText,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSizes.xl),
                  if (_canUseBiometrics) ...[
                    Text('Biometric Login', style: AppTextStyles.h3),
                    const SizedBox(height: AppSizes.sm),
                    Container(
                      padding: const EdgeInsets.all(AppSizes.md),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius:
                            BorderRadius.circular(AppSizes.radiusMd),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.lightBlue,
                              borderRadius: BorderRadius.circular(
                                AppSizes.radiusMd,
                              ),
                            ),
                            child: const Icon(
                              Icons.fingerprint_rounded,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                          const SizedBox(width: AppSizes.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Face ID / Fingerprint',
                                  style: AppTextStyles.labelMedium,
                                ),
                                Text(
                                  'Use biometrics to login faster',
                                  style: AppTextStyles.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: _biometricEnabled,
                            activeColor: AppColors.primaryBlue,
                            onChanged: _toggleBiometric,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSizes.xl),
                  ],
                  Text('Login Frequency', style: AppTextStyles.h3),
                  const SizedBox(height: AppSizes.sm),
                  Text(
                    'How often should MHU ask you to log in again?',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.greyText,
                    ),
                  ),
                  const SizedBox(height: AppSizes.md),
                  ...LoginFrequency.values.map((freq) {
                    final isSelected = _frequency == freq;
                    return GestureDetector(
                      onTap: () => _setFrequency(freq),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: AppSizes.sm),
                        padding: const EdgeInsets.all(AppSizes.md),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.lightBlue
                              : AppColors.white,
                          borderRadius:
                              BorderRadius.circular(AppSizes.radiusMd),
                          border: Border.all(
                            color: isSelected
                                ? AppColors.primaryBlue
                                : AppColors.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isSelected
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_off_rounded,
                              color: isSelected
                                  ? AppColors.primaryBlue
                                  : AppColors.greyText,
                              size: 20,
                            ),
                            const SizedBox(width: AppSizes.md),
                            Text(
                              _frequencyLabel(freq),
                              style: AppTextStyles.labelMedium,
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
    );
  }
}
