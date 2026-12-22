import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../../../../shared/utils/error_display.dart';

/// Shown right after sign-up while the account is pending verification.
/// Mirrors src/pages/auth/VerifyOtp.tsx in the sibling React project: a
/// custom dual-channel OTP (NOT Supabase Auth's built-in "Confirm signup"
/// token), delivered via Resend (email) or SMSala (SMS) through the
/// send-signup-otp edge function, and checked via verify-signup-otp. That
/// function only confirms the account server-side -- it doesn't hand back
/// a session -- so on success this screen finishes by signing in itself
/// with the password carried over from RegisterScreen.
class CheckEmailScreen extends StatefulWidget {
  final String email;
  final String phone;
  final String password;
  final String userId;
  // Set when Payvessel's NIN check found a phone mismatch -- not a
  // blocking error (registration already went through), just a heads up.
  final String? phoneWarning;

  const CheckEmailScreen({
    super.key,
    required this.email,
    required this.phone,
    required this.password,
    required this.userId,
    this.phoneWarning,
  });

  @override
  State<CheckEmailScreen> createState() => _CheckEmailScreenState();
}

class _CheckEmailScreenState extends State<CheckEmailScreen> {
  final _codeController = TextEditingController();
  bool _verifying = false;
  String? _resendingChannel; // 'email' | 'sms' | null
  String? _resentChannel;
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _codeController.text.trim();
    if (code.length != 8) {
      setState(() => _error = 'Enter the 8-digit code');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final verifyRes = await Supabase.instance.client.functions.invoke(
        'verify-signup-otp',
        body: {'user_id': widget.userId, 'code': code},
      );
      final verifyData = verifyRes.data as Map<String, dynamic>? ?? {};
      if (verifyData['success'] != true) {
        throw Exception(verifyData['error'] as String? ?? 'Verification failed');
      }

      // The edge function only confirmed the account server-side -- sign
      // in ourselves with the password carried over from registration to
      // actually get a session, same as if the user had come back and
      // logged in after clicking a link.
      await Supabase.instance.client.auth.signInWithPassword(
        email: widget.email,
        password: widget.password,
      );

      if (!mounted) return;
      context.go(AppRoutes.home);
    } catch (e) {
      if (mounted) {
        setState(() => _error = describeError(e));
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _resend(String channel) async {
    setState(() {
      _resendingChannel = channel;
      _resentChannel = null;
      _error = null;
    });
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'send-signup-otp',
        body: {
          'user_id': widget.userId,
          'email': widget.email,
          'phone': widget.phone,
          'channel': channel,
        },
      );
      final data = res.data as Map<String, dynamic>? ?? {};
      if (data['success'] != true) {
        throw Exception(data['error'] as String? ?? 'Could not send the code');
      }
      if (mounted) setState(() => _resentChannel = channel);
    } catch (e) {
      if (mounted) {
        setState(() => _error = describeError(e));
      }
    } finally {
      if (mounted) setState(() => _resendingChannel = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSizes.pagePadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: AppSizes.xl),
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.lightBlue,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.mail_outline_rounded,
                  color: AppColors.primaryBlue,
                  size: 32,
                ),
              ),
              const SizedBox(height: AppSizes.xl),
              const Text('Verify your account', style: AppTextStyles.h1),
              const SizedBox(height: AppSizes.sm),
              Text(
                'We sent an 8-digit code to ${widget.email}',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.greyText,
                ),
              ),
              if (widget.phoneWarning != null) ...[
                const SizedBox(height: AppSizes.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.warningLight,
                    borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                  ),
                  child: Text(
                    widget.phoneWarning!,
                    style: const TextStyle(color: AppColors.warning, fontSize: 13),
                  ),
                ),
              ],
              const SizedBox(height: AppSizes.xl),
              TextField(
                controller: _codeController,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 8,
                style: AppTextStyles.h2.copyWith(letterSpacing: 4),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: '00000000',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                    borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: AppSizes.lg),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.error, fontSize: 13),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSizes.md),
              ],
              if (_resentChannel != null) ...[
                Text(
                  'Code resent via ${_resentChannel == 'email' ? 'email' : 'SMS'}.',
                  style: const TextStyle(color: AppColors.success, fontSize: 13),
                ),
                const SizedBox(height: AppSizes.md),
              ],
              MhuButton(
                label: 'Verify',
                isLoading: _verifying,
                onPressed: _verifying ? null : _verify,
              ),
              const SizedBox(height: AppSizes.lg),
              Text("Didn't get it? Resend via:", style: AppTextStyles.bodySmall),
              const SizedBox(height: AppSizes.sm),
              Row(
                children: [
                  if (widget.email.isNotEmpty)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: AppSizes.xs),
                        child: MhuButton(
                          label: 'Email',
                          variant: MhuButtonVariant.outline,
                          isLoading: _resendingChannel == 'email',
                          onPressed: _resendingChannel != null
                              ? null
                              : () => _resend('email'),
                        ),
                      ),
                    ),
                  if (widget.phone.isNotEmpty)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: AppSizes.xs),
                        child: MhuButton(
                          label: 'SMS',
                          variant: MhuButtonVariant.outline,
                          isLoading: _resendingChannel == 'sms',
                          onPressed: _resendingChannel != null
                              ? null
                              : () => _resend('sms'),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSizes.lg),
              TextButton(
                onPressed: () => context.go(AppRoutes.login),
                child: Text(
                  'Already confirmed? Log in',
                  style: AppTextStyles.labelMedium.copyWith(
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
