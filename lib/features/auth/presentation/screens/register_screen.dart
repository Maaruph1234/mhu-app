import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../../../../shared/widgets/mhu_text_field.dart';
import '../../../../shared/utils/error_display.dart';

/// Sign-up flow: just account creation now (Sept 2026) -- no third-party
/// identity check gates registration anymore. That used to be a Payvessel
/// NIN lookup before any account could be created; removed along with the
/// rest of Payvessel. The real identity check now happens once, later, when
/// someone verifies their account to fund their wallet: Xpress Wallet's own
/// POST /wallet call validates their BVN against the BVN registry as part
/// of creating their dedicated Providus Bank account (see
/// xpresswallet-create-wallet and the "Verify your account" banner on the
/// home screen). Activation uses a custom dual-channel OTP (NOT Supabase
/// Auth's built-in "Confirm signup" email) -- send-signup-otp delivers the
/// code via Resend (email) or SMSala (SMS), whichever the user picks on
/// CheckEmailScreen, and verify-signup-otp confirms the account. Mirrors
/// src/pages/auth/Register.tsx + src/context/AuthContext.tsx in the sibling
/// React project exactly, so both apps behave identically against the
/// shared backend.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _referralController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _referralController.dispose();
    super.dispose();
  }

  void _register() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final verifiedFirstName = _firstNameController.text.trim();
      final verifiedLastName = _lastNameController.text.trim();
      final verifiedPhone = _phoneController.text.trim();
      final fullName = '$verifiedFirstName $verifiedLastName'.trim();
      final email = _emailController.text.trim();

      // Create the account via the signup-create-account edge function
      // (Admin API, email_confirm: false) INSTEAD of calling
      // Supabase.instance.client.auth.signUp() directly. signUp() -- even
      // left unconfirmed -- unavoidably fires Supabase's own built-in
      // "Confirm signup" email, completely separate from our custom OTP.
      // That's what was actually happening to testers: they'd get
      // Supabase's native link email (not ours), tap it, and land back on
      // the app/site with nothing confirmed, never seeing the 8-digit code
      // screen at all. Admin createUser sends no email of its own, so the
      // ONLY email/SMS anyone gets now is the one send-signup-otp sends
      // explicitly below. The public.users profile row is created
      // automatically by a database trigger the moment this inserts into
      // auth.users -- no client-side profile creation needed here anymore.
      final createRes = await Supabase.instance.client.functions.invoke(
        'signup-create-account',
        body: {
          'email': email,
          'password': _passwordController.text,
          'fullName': fullName,
          'phone': verifiedPhone,
          'referredBy': _referralController.text.trim(),
        },
      );
      final createData = createRes.data as Map<String, dynamic>? ?? {};
      final userId = createData['userId'] as String?;
      if (userId == null) {
        throw Exception(createData['error'] as String? ?? 'Could not create your account');
      }

      // This account is always created unconfirmed -- kick off the first
      // code now, over email by default; CheckEmailScreen lets the user
      // switch to SMS from there.
      await Supabase.instance.client.functions.invoke(
        'send-signup-otp',
        body: {
          'user_id': userId,
          'email': email,
          'phone': verifiedPhone,
          'channel': 'email',
        },
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      context.push(
        AppRoutes.checkEmail,
        extra: {
          'email': email,
          'phone': verifiedPhone,
          'password': _passwordController.text,
          'userId': userId,
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(describeError(e)),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSizes.pagePadding),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppSizes.md),
                IconButton(
                  onPressed: () => context.pop(),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded),
                  padding: EdgeInsets.zero,
                ),
                const SizedBox(height: AppSizes.md),
                const Text(AppStrings.createAccount, style: AppTextStyles.h1),
                const SizedBox(height: AppSizes.sm),
                Text(
                  'Fill in your details to get started',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.greyText,
                  ),
                ),
                const SizedBox(height: AppSizes.xl),

                Row(
                  children: [
                    Expanded(
                      child: MhuTextField(
                        label: 'First name',
                        hint: 'Aruf',
                        controller: _firstNameController,
                        prefixIcon: Icons.person_outline_rounded,
                        textInputAction: TextInputAction.next,
                        validator: (value) =>
                            (value == null || value.isEmpty)
                                ? 'Required'
                                : null,
                      ),
                    ),
                    const SizedBox(width: AppSizes.md),
                    Expanded(
                      child: MhuTextField(
                        label: 'Last name',
                        hint: 'Ibrahim',
                        controller: _lastNameController,
                        prefixIcon: Icons.person_outline_rounded,
                        textInputAction: TextInputAction.next,
                        validator: (value) =>
                            (value == null || value.isEmpty)
                                ? 'Required'
                                : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSizes.md),

                MhuTextField(
                  label: 'Email',
                  hint: 'you@example.com',
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  prefixIcon: Icons.email_outlined,
                  textInputAction: TextInputAction.next,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter your email';
                    }
                    if (!value.contains('@') || !value.contains('.')) {
                      return 'Enter a valid email address';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSizes.md),

                MhuTextField(
                  label: AppStrings.phoneNumber,
                  hint: '0800 123 4567',
                  controller: _phoneController,
                  isPhone: true,
                  prefixIcon: Icons.phone_outlined,
                  textInputAction: TextInputAction.next,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter your phone number';
                    }
                    if (value.length < 10) {
                      return 'Enter a valid phone number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSizes.md),

                MhuTextField(
                  label: AppStrings.password,
                  hint: 'At least 8 characters',
                  controller: _passwordController,
                  isPassword: true,
                  prefixIcon: Icons.lock_outline_rounded,
                  textInputAction: TextInputAction.next,
                  validator: (value) {
                    if (value == null || value.length < 8) {
                      return 'Password must be at least 8 characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSizes.md),

                MhuTextField(
                  label: 'Confirm password',
                  hint: 'Re-enter your password',
                  controller: _confirmPasswordController,
                  isPassword: true,
                  prefixIcon: Icons.lock_outline_rounded,
                  textInputAction: TextInputAction.next,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please confirm your password';
                    }
                    if (value != _passwordController.text) {
                      return 'Passwords do not match';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSizes.md),

                MhuTextField(
                  label: 'Referral code (optional)',
                  hint: 'e.g. 4F82A1C0',
                  controller: _referralController,
                  prefixIcon: Icons.card_giftcard_outlined,
                  textInputAction: TextInputAction.done,
                ),

                const SizedBox(height: AppSizes.xl),
                MhuButton(
                  label: AppStrings.signUp,
                  onPressed: _isLoading ? null : _register,
                  isLoading: _isLoading,
                ),
                const SizedBox(height: AppSizes.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      AppStrings.alreadyHaveAccount,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.greyText,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.pop(),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSizes.xs,
                        ),
                      ),
                      child: Text(
                        AppStrings.login,
                        style: AppTextStyles.labelMedium.copyWith(
                          color: AppColors.primaryBlue,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSizes.xl),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
