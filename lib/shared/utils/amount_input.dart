import 'package:flutter/services.dart';

/// Turns "1,250.50" (what the amount fields now show) into 1250.5.
double parseAmount(String? text) => double.tryParse((text ?? '').replaceAll(',', '')) ?? 0;

/// Amount field formatter: shows thousands commas while typing and allows up
/// to 2 decimal places (kobo).
class AmountInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var raw = newValue.text.replaceAll(RegExp(r'[^0-9.]'), '');
    final firstDot = raw.indexOf('.');
    if (firstDot != -1) {
      raw = raw.substring(0, firstDot + 1) + raw.substring(firstDot + 1).replaceAll('.', '');
    }
    final parts = raw.split('.');
    var whole = parts[0];
    final hasDot = parts.length > 1;
    var frac = hasDot ? parts[1] : '';
    if (frac.length > 2) frac = frac.substring(0, 2);
    // strip leading zeros (keep a single 0)
    whole = whole.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final buf = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
      buf.write(whole[i]);
    }
    final text = hasDot ? '$buf.$frac' : buf.toString();
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
