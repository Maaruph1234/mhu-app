import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/utils/error_display.dart';
import '../../../../shared/widgets/mhu_button.dart';

/// Shown after a correct password on a device that has never signed in to
/// this account (e.g. after deleting and reinstalling the app). Pops `true`
/// once the emailed code is confirmed.
class DeviceOtpScreen extends StatefulWidget {
  final String userId;
  final String email;
  final String phone;
  const DeviceOtpScreen({super.key, required this.userId, required this.email, required this.phone});

  @override
  State<DeviceOtpScreen> createState() => _DeviceOtpScreenState();
}

class _DeviceOtpScreenState extends State<DeviceOtpScreen> {
  final _code = TextEditingController();
  bool _sending = false;
  bool _verifying = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _send('email');
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send(String channel) async {
    setState(() {
      _sending = true;
      _notice = null;
    });
    try {
      final res = await Supabase.instance.client.functions.invoke('send-signup-otp', body: {
        'user_id': widget.userId,
        'email': widget.email,
        'phone': widget.phone,
        'channel': channel,
      });
      final data = res.data as Map<String, dynamic>? ?? {};
      if (data['success'] != true) throw Exception(data['error'] ?? 'Could not send the code');
      if (mounted) setState(() => _notice = channel == 'email' ? 'Code sent to ${widget.email}' : 'Code sent by SMS');
    } catch (e) {
      if (mounted) setState(() => _notice = describeError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (code.length != 8) {
      setState(() => _notice = 'Enter the 8-digit code');
      return;
    }
    setState(() {
      _verifying = true;
      _notice = null;
    });
    try {
      final res = await Supabase.instance.client.functions.invoke('verify-signup-otp', body: {
        'user_id': widget.userId,
        'code': code,
      });
      final data = res.data as Map<String, dynamic>? ?? {};
      if (data['success'] != true) throw Exception(data['error'] ?? 'Incorrect or expired code');
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _notice = describeError(e));
    } finally {
      if (mounted) setState(() => _verifying = false);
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
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSizes.pagePadding),
          child: Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(color: AppColors.lightBlue, shape: BoxShape.circle),
                child: const Icon(Icons.mark_email_read_outlined, color: AppColors.primaryBlue, size: 34),
              ),
              const SizedBox(height: AppSizes.lg),
              Text('Verify this device', style: AppTextStyles.h2),
              const SizedBox(height: AppSizes.sm),
              Text(
                "You're signing in on a new device. Enter the 8-digit code we sent to ${widget.email}.",
                style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSizes.xl),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 8,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 28, letterSpacing: 8, fontWeight: FontWeight.w600),
                decoration: const InputDecoration(counterText: '', hintText: '--------'),
              ),
              if (_notice != null) ...[
                const SizedBox(height: AppSizes.sm),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSizes.md),
                  decoration: BoxDecoration(
                    color: AppColors.lightBlue,
                    borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                  ),
                  child: Text(_notice!, style: AppTextStyles.bodySmall.copyWith(color: AppColors.darkBlue)),
                ),
              ],
              const SizedBox(height: AppSizes.lg),
              MhuButton(label: 'Verify', onPressed: _verifying ? null : _verify, isLoading: _verifying),
              const SizedBox(height: AppSizes.sm),
              TextButton(
                onPressed: _sending ? null : () => _send('email'),
                child: const Text('Resend code by email'),
              ),
              if (widget.phone.isNotEmpty)
                TextButton(
                  onPressed: _sending ? null : () => _send('sms'),
                  child: const Text('Send code by SMS instead'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
