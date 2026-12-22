import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/widgets/pin_pad.dart';

/// Generic "enter your PIN to continue" screen -- used both to unlock the
/// app with the login PIN and to authorize a transaction with the
/// transaction PIN. Pops with `true` once [onVerify] returns true.
class VerifyPinScreen extends StatefulWidget {
  final String title;
  final String subtitle;
  final Future<bool> Function(String pin) onVerify;
  final VoidCallback? onForgot;
  final String forgotLabel;

  const VerifyPinScreen({
    super.key,
    required this.title,
    required this.onVerify,
    this.subtitle = 'Enter your 4-digit PIN',
    this.onForgot,
    this.forgotLabel = 'Forgot PIN?',
  });

  @override
  State<VerifyPinScreen> createState() => _VerifyPinScreenState();
}

class _VerifyPinScreenState extends State<VerifyPinScreen> {
  final _padKey = GlobalKey<PinPadState>();
  String? _error;
  bool _checking = false;
  int _wrong = 0;

  void _onCompleted(String pin) async {
    setState(() {
      _checking = true;
      _error = null;
    });
    bool ok;
    try {
      ok = await widget.onVerify(pin);
    } catch (e) {
      ok = false;
    }
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      _wrong++;
      // 3 wrong PINs in a row: close with `false` so the caller can fall back
      // to the password.
      if (_wrong >= 3) {
        Navigator.of(context).pop(false);
        return;
      }
      setState(() {
        _error = 'Incorrect PIN. ${3 - _wrong} attempt${3 - _wrong == 1 ? '' : 's'} left.';
        _checking = false;
      });
      _padKey.currentState?.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned(
              top: AppSizes.sm,
              left: AppSizes.sm,
              child: IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSizes.pagePadding),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        color: AppColors.lightBlue,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.lock_outline_rounded, size: 30, color: AppColors.primaryBlue),
                    ),
                    const SizedBox(height: AppSizes.md),
                    Text(widget.title, style: AppTextStyles.h2, textAlign: TextAlign.center),
                    const SizedBox(height: 4),
                    Text(
                      widget.subtitle,
                      style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
                      textAlign: TextAlign.center,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: AppSizes.sm),
                      Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
                    ],
                    const SizedBox(height: AppSizes.xl),
                    if (_checking)
                      const Padding(
                        padding: EdgeInsets.all(AppSizes.xl),
                        child: CircularProgressIndicator(color: AppColors.primaryBlue),
                      )
                    else
                      PinPad(key: _padKey, onCompleted: _onCompleted),
                    if (widget.onForgot != null) ...[
                      const SizedBox(height: AppSizes.lg),
                      TextButton(
                        onPressed: widget.onForgot,
                        child: Text(widget.forgotLabel, style: AppTextStyles.labelMedium.copyWith(color: AppColors.primaryBlue)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
