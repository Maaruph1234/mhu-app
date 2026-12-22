import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_sizes.dart';
import '../../../../core/theme/text_styles.dart';
import '../../../../shared/widgets/pin_pad.dart';
import '../../../../shared/utils/error_display.dart';

/// Generic "create a new PIN" flow (enter, then confirm) -- used for both
/// the login PIN and the transaction PIN, with the caller supplying the
/// title and where the PIN actually gets saved. Pops with `true` on
/// success so callers can refresh their "PIN set" status.
class SetPinScreen extends StatefulWidget {
  final String title;
  final String subtitle;
  final Future<void> Function(String pin) onSave;

  const SetPinScreen({
    super.key,
    required this.title,
    required this.onSave,
    this.subtitle = 'Choose a 4-digit PIN',
  });

  @override
  State<SetPinScreen> createState() => _SetPinScreenState();
}

class _SetPinScreenState extends State<SetPinScreen> {
  final _padKey = GlobalKey<PinPadState>();
  String? _firstPin;
  String? _error;
  bool _saving = false;

  void _onCompleted(String pin) async {
    if (_firstPin == null) {
      setState(() {
        _firstPin = pin;
        _error = null;
      });
      _padKey.currentState?.clear();
      return;
    }

    if (pin != _firstPin) {
      setState(() {
        _error = "PINs didn't match. Start again.";
        _firstPin = null;
      });
      _padKey.currentState?.clear();
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.onSave(pin);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeError(e);
        _firstPin = null;
        _saving = false;
      });
      _padKey.currentState?.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = _firstPin == null ? widget.subtitle : 'Confirm your PIN';

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).pop(false),
        ),
        title: Text(widget.title, style: AppTextStyles.h3),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSizes.pagePadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                subtitle,
                style: AppTextStyles.bodyMedium.copyWith(color: AppColors.greyText),
                textAlign: TextAlign.center,
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSizes.sm),
                Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13), textAlign: TextAlign.center),
              ],
              const SizedBox(height: AppSizes.xl),
              if (_saving)
                const Padding(
                  padding: EdgeInsets.all(AppSizes.xl),
                  child: CircularProgressIndicator(color: AppColors.primaryBlue),
                )
              else
                PinPad(key: _padKey, onCompleted: _onCompleted),
            ],
          ),
        ),
      ),
    );
  }
}
