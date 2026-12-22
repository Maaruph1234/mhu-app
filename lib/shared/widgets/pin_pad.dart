import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_sizes.dart';
import '../../core/theme/text_styles.dart';

/// Reusable numeric PIN keypad + dot progress indicator, shared by every
/// PIN screen (set/confirm and verify, for both the login PIN and the
/// transaction PIN). Self-contained: manages its own digit buffer and
/// calls [onCompleted] once [length] digits have been entered. The parent
/// resets it between attempts via a GlobalKey<PinPadState> + clear().
///
/// Big, spacious keys: they fill the screen width in 3 columns and are 76 px
/// tall, with a soft tile background, so they are easy to hit.
class PinPad extends StatefulWidget {
  final int length;
  final ValueChanged<String> onCompleted;

  const PinPad({super.key, this.length = 4, required this.onCompleted});

  @override
  State<PinPad> createState() => PinPadState();
}

class PinPadState extends State<PinPad> {
  String _pin = '';

  static const double _keyHeight = 76;

  void clear() => setState(() => _pin = '');

  void _onKey(String digit) {
    if (_pin.length >= widget.length) return;
    setState(() => _pin += digit);
    if (_pin.length == widget.length) {
      final completed = _pin;
      // Let the dot fill render for a beat before handing off, otherwise
      // the last dot never visibly appears if onCompleted immediately
      // triggers a clear() (e.g. on a wrong PIN).
      Future.microtask(() => widget.onCompleted(completed));
    }
  }

  void _onBackspace() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.length, (i) {
            final filled = i < _pin.length;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: filled ? AppColors.primaryBlue : Colors.transparent,
                border: Border.all(color: AppColors.primaryBlue, width: 2),
              ),
            );
          }),
        ),
        const SizedBox(height: AppSizes.xl),
        _buildRow(['1', '2', '3']),
        const SizedBox(height: 12),
        _buildRow(['4', '5', '6']),
        const SizedBox(height: 12),
        _buildRow(['7', '8', '9']),
        const SizedBox(height: 12),
        Row(
          children: [
            const Expanded(child: SizedBox(height: _keyHeight)),
            const SizedBox(width: 12),
            Expanded(child: _buildKey('0')),
            const SizedBox(width: 12),
            Expanded(
              child: SizedBox(
                height: _keyHeight,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _onBackspace,
                  child: const Center(
                    child: Icon(Icons.backspace_outlined, color: AppColors.darkText, size: 28),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRow(List<String> keys) {
    final children = <Widget>[];
    for (var i = 0; i < keys.length; i++) {
      if (i > 0) children.add(const SizedBox(width: 12));
      children.add(Expanded(child: _buildKey(keys[i])));
    }
    return Row(children: children);
  }

  Widget _buildKey(String digit) {
    return SizedBox(
      height: _keyHeight,
      child: Material(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _onKey(digit),
          child: Center(
            child: Text(digit, style: AppTextStyles.h1.copyWith(fontSize: 30, fontWeight: FontWeight.w600)),
          ),
        ),
      ),
    );
  }
}
