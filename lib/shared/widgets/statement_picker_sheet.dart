import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_sizes.dart';
import '../../core/theme/text_styles.dart';
import '../utils/statement_generator.dart';

/// Bottom sheet for the "Statement" entry point on Transaction History --
/// pick a month/year, generate a monthly statement PDF (via
/// statement_generator.dart) and hand it to the native share sheet, same
/// way ReceiptGenerator does for a single receipt.
void showStatementPickerSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (context) => const _StatementPickerSheet(),
  );
}

class _StatementPickerSheet extends StatefulWidget {
  const _StatementPickerSheet();

  @override
  State<_StatementPickerSheet> createState() => _StatementPickerSheetState();
}

class _StatementPickerSheetState extends State<_StatementPickerSheet> {
  late DateTime _from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  late DateTime _to = DateTime.now();
  bool _generating = false;
  String? _error;

  Future<void> _generate() async {
    setState(() {
      _generating = true;
      _error = null;
    });
    try {
      final to = await StatementGenerator.generateAndEmail(from: _from, to: _to);
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        messenger.showSnackBar(SnackBar(content: Text('Statement sent to $to')));
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not generate statement: $e');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final years = [DateTime.now().year, DateTime.now().year - 1, DateTime.now().year - 2];

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(AppSizes.radiusXl),
          topRight: Radius.circular(AppSizes.radiusXl),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(AppSizes.pagePadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppSizes.md),
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text('Monthly statement', style: AppTextStyles.h3),
              const SizedBox(height: 4),
              Text(
                'Pick a start and end date and we\'ll email a PDF statement of your successful transactions to your account email.',
                style: AppTextStyles.bodySmall,
              ),
              const SizedBox(height: AppSizes.lg),
              Row(
                children: [
                  Expanded(child: _DateField(label: 'From', value: _from, onPick: (d) => setState(() {
                        _from = d;
                        if (_to.isBefore(_from)) _to = _from;
                      }), first: DateTime(2024), last: DateTime.now())),
                  const SizedBox(width: AppSizes.sm),
                  Expanded(child: _DateField(label: 'To', value: _to, onPick: (d) => setState(() {
                        _to = d;
                        if (_from.isAfter(_to)) _from = _to;
                      }), first: DateTime(2024), last: DateTime.now())),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSizes.sm),
                Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 12)),
              ],
              const SizedBox(height: AppSizes.lg),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _generating ? null : _generate,
                  icon: const Icon(Icons.email_outlined, size: 18),
                  label: Text(
                    _generating ? 'Sending…' : 'Email me the statement',
                    style: AppTextStyles.buttonText,
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
                  ),
                ),
              ),
              const SizedBox(height: AppSizes.sm),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  final String label;
  final DateTime value;
  final DateTime first;
  final DateTime last;
  final ValueChanged<DateTime> onPick;

  const _DateField({
    required this.label,
    required this.value,
    required this.first,
    required this.last,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        final d = await showDatePicker(context: context, initialDate: value, firstDate: first, lastDate: last);
        if (d != null) onPick(d);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSizes.md, vertical: AppSizes.sm),
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppTextStyles.caption),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(child: Text(DateFormat('d MMM y').format(value), style: AppTextStyles.bodyMedium)),
                const Icon(Icons.calendar_today_outlined, size: 16, color: AppColors.greyText),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
