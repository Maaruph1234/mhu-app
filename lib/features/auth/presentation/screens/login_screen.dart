import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../../shared/services/auth_preferences_service.dart';
import '../../../../shared/services/pin_service.dart';
import '../../../../shared/services/profile_service.dart';
import '../../../../shared/widgets/mhu_button.dart';
import '../../../../shared/widgets/mhu_text_field.dart';
import 'verify_pin_screen.dart';
import 'device_otp_screen.dart';
import '../../../../shared/utils/error_display.dart';

/// Email + password login, matching the web app's plain
/// `signInWithPassword` flow (src/context/AuthContext.tsx) -- no SMS/OTP
/// step here. Biometric quick-login re-authenticates an existing session
/// (or falls back to a normal email/password sign-in if the session has
/// expired), using the saved email as the account identifier instead of a
/// phone number.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _canUseBiometrics = false;
  bool _canUsePin = false;
  String? _savedEmail;
  final _authPrefs = AuthPreferencesService();
  final _pinService = PinService();

  @override
  void initState() {
    super.initState();
    _checkQuickLoginOptions();
  }

  Future<void> _checkQuickLoginOptions() async {
    final canUseBiometrics = await _authPrefs.canUseBiometrics();
    final biometricEnabled = await _authPrefs.isBiometricEnabled();
    final savedEmail = await _authPrefs.getSavedEmail();
    final hasPin = await _pinService.hasLoginPin();
    if (mounted) {
      setState(() {
        _canUseBiometrics = canUseBiometrics && biometricEnabled && savedEmail != null;
        _canUsePin = hasPin && savedEmail != null;
        _savedEmail = savedEmail;
        // Pre-fill the email field too, so a returning user who falls back
        // to password login (or just doesn't have PIN/biometrics set up)
        // still isn't stuck retyping an address the app already has saved.
        if (savedEmail != null && _emailController.text.isEmpty) {
          _emailController.text = savedEmail;
        }
      });
    }
  }

  /// Lets someone signing into a different account clear the remembered
  /// email instead of being stuck seeing (and quick-login-prompted for)
  /// the previous user's address.
  void _useDifferentAccount() {
    setState(() {
      _savedEmail = null;
      _canUseBiometrics = false;
      _canUsePin = false;
      _emailController.clear();
    });
  }

  /// Shared by both the biometric and PIN quick-login paths: re-authenticate
  /// an existing Supabase session, or fall back to a normal password
  /// sign-in if that session has expired.
  Future<void> _afterQuickLoginSuccess() async {
    final session = Supabase.instance.client.auth.currentSession;
    if (session != null) {
      await _authPrefs.recordLoginTime();
      if (mounted) context.go(AppRoutes.home);
    } else {
      final savedEmail = await _authPrefs.getSavedEmail();
      if (savedEmail != null && mounted) {
        // Session expired -- fall back to a normal password sign-in.
        _emailController.text = savedEmail;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please re-enter your password to continue.'),
          ),
        );
      }
    }
  }

  // After 3 failed biometric/PIN unlocks, drop the saved session and require
  // the password.
  int _quickFails = 0;

  Future<void> _quickLoginFailed() async {
    _quickFails++;
    if (_quickFails < 3) return;
    await Supabase.instance.client.auth.signOut();
    if (!mounted) return;
    setState(() {
      _canUseBiometrics = false;
      _canUsePin = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Too many failed attempts. Enter your password to continue.')),
    );
  }

  int _bioFails = 0;

  void _loginWithBiometrics() async {
    final success = await _authPrefs.authenticateWithBiometrics();
    if (!success) {
      _bioFails++;
      if (_bioFails >= 3 && _canUsePin) {
        // Biometrics keep failing: fall back to the login PIN automatically.
        _bioFails = 0;
        _loginWithPin();
        return;
      }
      await _quickLoginFailed();
      return;
    }
    _bioFails = 0;
    _quickFails = 0;
    await _afterQuickLoginSuccess();
  }

  void _loginWithPin() async {
    final verified = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => VerifyPinScreen(
          title: 'Welcome back',
          subtitle: 'Enter your login PIN',
          onVerify: (pin) => _pinService.verifyLoginPin(pin),
        ),
      ),
    );
    if (verified == true) {
      _quickFails = 0;
      await _afterQuickLoginSuccess();
    } else if (verified == false) {
      // VerifyPinScreen only returns false after 3 wrong PINs.
      _quickFails = 3;
      await _quickLoginFailed();
    }
  }

  Future<void> _forgotPassword() async {
    final controller = TextEditingController(text: _emailController.text);
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset password'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(hintText: 'you@example.com'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Send link'),
          ),
        ],
      ),
    );
    if (email == null || email.isEmpty || !mounted) return;
    try {
      // The reset link always opens in a browser (email clients don't open
      // app deep links from plain <a> hrefs), so it's pointed at the
      // website's own reset-password page -- src/pages/auth/
      // ResetPassword.tsx -- which lets the user actually type a new
      // password, then they come back and log in here with it. Building a
      // native in-app equivalent would need custom URL scheme / app links
      // configuration on top of this and isn't needed for the flow to work.
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
        redirectTo: 'https://mhuglobal.com/reset-password',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password reset link sent.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(describeError(e)),
          ),
        );
      }
    }
  }

  void _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      // Goes through login-with-lockout: 3 wrong passwords in a row locks
      // sign-in for 15 min (then 1 hour, then 24 hours).
      final fn = await Supabase.instance.client.functions.invoke(
        'login-with-lockout',
        body: {'email': _emailController.text.trim(), 'password': _passwordController.text},
      );
      final fnData = fn.data as Map<String, dynamic>? ?? {};
      final sessionJson = fnData['session'] as Map<String, dynamic>?;
      if (sessionJson == null) {
        throw Exception(fnData['error'] ?? 'Could not sign in.');
      }
      final res = await Supabase.instance.client.auth.setSession(sessionJson['refresh_token'] as String);
      final user = res.user;
      if (user != null) {
        await ensureUserProfile(
          userId: user.id,
          email: user.email ?? _emailController.text.trim(),
          displayName:
              (user.userMetadata?['full_name'] as String?) ?? '',
          phoneNumber: (user.userMetadata?['phone'] as String?) ?? '',
        );
      }
      final loginEmail = _emailController.text.trim();
      final skipDeviceOtp = fnData['skip_device_otp'] == true;
      if (user != null && !skipDeviceOtp && !await _authPrefs.isDeviceTrusted(user.id, loginEmail)) {
        // New device / fresh install: confirm with an emailed code first.
        if (!mounted) return;
        final ok = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => DeviceOtpScreen(
              userId: user.id,
              email: user.email ?? loginEmail,
              phone: (user.userMetadata?['phone'] as String?) ?? '',
            ),
          ),
        );
        if (ok != true) {
          await Supabase.instance.client.auth.signOut();
          if (mounted) {
            setState(() => _isLoading = false);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Verification needed to sign in on this device.')),
            );
          }
          return;
        }
        await _authPrefs.markDeviceTrusted(user.id);
      }
      await _authPrefs.saveEmailForBiometric(loginEmail);
      await _authPrefs.recordLoginTime();
      if (mounted) {
        setState(() => _isLoading = false);
        context.go(AppRoutes.home);
      }
    } on FunctionException catch (e) {
      // Wrong password / locked: the function's message is the user-facing text.
      final d = e.details;
      final msg = d is Map && d['error'] != null ? d['error'].toString() : describeError(e);
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        final text = e.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(text)),
        );
      }
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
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
                const SizedBox(height: AppSizes.xl),
                Center(
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryBlue.withOpacity(0.15),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.asset(
                        'assets/images/logo.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSizes.lg),
                Center(
                  child: Text(AppStrings.welcomeBack, style: AppTextStyles.h1),
                ),
                Center(
                  child: Text(
                    'Log in to your MHU wallet',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: AppColors.greyText,
                    ),
                  ),
                ),
                const SizedBox(height: AppSizes.xxl),

                if (_savedEmail != null) ...[
                  Center(
                    child: Column(
                      children: [
                        Text(
                          'Sign in as',
                          style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText),
                        ),
                        const SizedBox(height: 2),
                        Text(_savedEmail!, style: AppTextStyles.labelLarge),
                        if (_canUseBiometrics || _canUsePin) ...[
                          const SizedBox(height: 2),
                          Text(
                            _canUseBiometrics && _canUsePin
                                ? 'with your PIN, password, or biometrics'
                                : _canUseBiometrics
                                    ? 'with biometrics or your password'
                                    : 'with your PIN or password',
                            style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText),
                          ),
                        ],
                        TextButton(
                          onPressed: _useDifferentAccount,
                          child: const Text('Not you? Use a different account'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSizes.md),
                ],

                if (_canUseBiometrics || _canUsePin) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_canUseBiometrics)
                        _QuickLoginOption(
                          icon: Icons.fingerprint_rounded,
                          label: 'Biometrics',
                          onTap: _loginWithBiometrics,
                        ),
                      if (_canUseBiometrics && _canUsePin)
                        const SizedBox(width: AppSizes.xl),
                      if (_canUsePin)
                        _QuickLoginOption(
                          icon: Icons.pin_rounded,
                          label: 'PIN',
                          onTap: _loginWithPin,
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSizes.xl),
                  Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSizes.md,
                        ),
                        child: Text('OR', style: AppTextStyles.bodySmall),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: AppSizes.xl),
                ],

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
                  label: AppStrings.password,
                  hint: 'Your password',
                  controller: _passwordController,
                  isPassword: true,
                  prefixIcon: Icons.lock_outline_rounded,
                  textInputAction: TextInputAction.done,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter your password';
                    }
                    return null;
                  },
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _forgotPassword,
                    child: Text(
                      AppStrings.forgotPassword,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.primaryBlue,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSizes.md),
                MhuButton(
                  label: AppStrings.login,
                  onPressed: _isLoading ? null : _login,
                  isLoading: _isLoading,
                ),

                const SizedBox(height: AppSizes.xl),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      AppStrings.dontHaveAccount,
                      style: AppTextStyles.bodyMedium.copyWith(
                        color: AppColors.greyText,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.push(AppRoutes.register),
                      child: Text(
                        AppStrings.signUp,
                        style: AppTextStyles.labelMedium.copyWith(
                          color: AppColors.primaryBlue,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickLoginOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickLoginOption({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: AppColors.lightBlue,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.primaryBlue, size: 32),
          ),
          const SizedBox(height: AppSizes.xs),
          Text(label, style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText)),
        ],
      ),
    );
  }
}
