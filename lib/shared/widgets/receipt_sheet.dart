import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_sizes.dart';
import '../../core/theme/text_styles.dart';
import '../utils/transaction_display.dart';
import '../services/supabase_providers.dart' show formatCurrency;
import '../utils/receipt_generator.dart';

/// Receipt bottom sheet (Nov 2026 redesign): plain white page in MHU brand
/// blue -- logo + "Transaction Receipt" on top, big amount, status, date, then
/// simple label/value rows -- with the MHU logo tiled faintly behind it.
/// Mirrors receipt_generator.dart's PDF/PNG export and the website's
/// ReceiptModal.tsx. Used from TransactionHistoryScreen and
/// TransactionSuccessScreen's "View Receipt" button.
void showReceiptSheet(BuildContext context, TransactionDisplay tx) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (context) => _ReceiptSheet(tx: tx),
  );
}

({Color color, String label}) _statusMeta(String status) {
  switch (status.toLowerCase()) {
    case 'successful':
    case 'success':
      return (color: AppColors.primaryBlue, label: 'Successful');
    case 'failed':
      return (color: AppColors.error, label: 'Failed');
    case 'pending':
      return (color: AppColors.warning, label: 'Pending');
    default:
      return (
        color: AppColors.primaryBlue,
        label: status.isEmpty ? 'Successful' : '${status[0].toUpperCase()}${status.substring(1)}',
      );
  }
}

class _ReceiptSheet extends StatefulWidget {
  final TransactionDisplay tx;
  const _ReceiptSheet({required this.tx});

  @override
  State<_ReceiptSheet> createState() => _ReceiptSheetState();
}

class _ReceiptSheetState extends State<_ReceiptSheet> {
  String? _saving;
  String? _error;

  Future<void> _save(String which, Future<void> Function(TransactionDisplay) action) async {
    setState(() {
      _saving = which;
      _error = null;
    });
    try {
      await action(widget.tx);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not save $which: $e');
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tx = widget.tx;
    final status = _statusMeta(tx.status);
    final showDetail = tx.subtitle.isNotEmpty && tx.subtitle.toLowerCase() != tx.status.toLowerCase();
    final d = tx.details ?? const <String, dynamic>{};
    final hasParties = (d['recipient_name'] ?? '').toString().isNotEmpty ||
        (d['sender_name'] ?? '').toString().isNotEmpty;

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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: AppSizes.sm),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Stack(
                  children: [
                    // Faint tiled logo watermark behind everything.
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ClipRect(
                          child: Opacity(
                            opacity: 0.07,
                            child: Wrap(
                              spacing: 34,
                              runSpacing: 34,
                              children: List.generate(
                                48,
                                (_) => Image.asset('assets/images/logo.png', width: 44, height: 44),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppSizes.pagePadding, AppSizes.lg, AppSizes.pagePadding, AppSizes.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Image.asset('assets/images/logo.png', width: 34, height: 34),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'MHU',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.darkBlue,
                                    ),
                                  ),
                                ],
                              ),
                              Text('Transaction Receipt', style: AppTextStyles.bodyMedium),
                            ],
                          ),
                          const SizedBox(height: AppSizes.xl),
                          Center(
                            child: Text(
                              formatCurrency(tx.amount),
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryBlue,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Center(
                            child: Text('${status.label} Transaction', style: AppTextStyles.h3.copyWith(color: status.color)),
                          ),
                          const SizedBox(height: 4),
                          Center(
                            child: Text(tx.dateLabel, style: AppTextStyles.caption),
                          ),
                          const _Dash(),
                          if (hasParties) ...[
                            _Party(label: 'Recipient:', name: d['recipient_name'], bank: d['recipient_bank'], account: d['recipient_account']),
                            const _Dash(),
                            _Party(label: 'Sender:', name: d['sender_name'], bank: d['sender_bank'], account: d['sender_account']),
                            const _Dash(),
                          ],
                          Text('Transaction Info:', style: AppTextStyles.labelMedium),
                          const SizedBox(height: 4),
                          _ReceiptRow(label: 'Transaction Type', value: TransactionDisplay.friendlyType(tx.type)),
                          if (!hasParties) _ReceiptRow(label: 'Transaction', value: tx.title.isEmpty ? '—' : tx.title),
                          if (!hasParties && showDetail) _ReceiptRow(label: 'Description', value: tx.subtitle),
                          _ReceiptRow(label: 'Transaction ID', value: tx.reference.isEmpty ? '—' : tx.reference),
                          if ((d['session_id'] ?? '').toString().isNotEmpty)
                            _ReceiptRow(label: 'Session ID', value: d['session_id'].toString()),
                          const _Dash(),
                          Text(
                            'Thank you for choosing MHU. Pay bills, buy airtime and data, and send money in one place. '
                            'MHU Global Investment Ltd.',
                            style: AppTextStyles.caption,
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: AppSizes.sm),
                            Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.error, fontSize: 12)),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSizes.pagePadding, AppSizes.sm, AppSizes.pagePadding, AppSizes.md),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        onPressed: _saving != null ? null : () => _save('image', ReceiptGenerator.saveAsImage),
                        icon: const Icon(Icons.image_outlined, size: 18),
                        label: Text(_saving == 'image' ? 'Saving…' : 'Share as image', style: AppTextStyles.labelMedium.copyWith(color: AppColors.primaryBlue)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.primaryBlue),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSizes.sm),
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: _saving != null ? null : () => _save('PDF', ReceiptGenerator.saveAsPdf),
                        icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                        label: Text(_saving == 'PDF' ? 'Saving…' : 'Share as PDF', style: AppTextStyles.buttonText),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSizes.radiusMd)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  final String label;
  final String value;
  const _ReceiptRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppTextStyles.bodySmall.copyWith(color: AppColors.greyText)),
          const SizedBox(width: AppSizes.md),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTextStyles.bodyMedium.copyWith(color: AppColors.darkText),
            ),
          ),
        ],
      ),
    );
  }
}

class _Dash extends StatelessWidget {
  const _Dash();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: LayoutBuilder(
        builder: (context, c) {
          final n = (c.maxWidth / 8).floor();
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(n, (_) => Container(width: 4, height: 1, color: AppColors.border)),
          );
        },
      ),
    );
  }
}

class _Party extends StatelessWidget {
  final String label;
  final dynamic name;
  final dynamic bank;
  final dynamic account;
  const _Party({required this.label, this.name, this.bank, this.account});

  @override
  Widget build(BuildContext context) {
    final bankLine = [bank, account].where((e) => (e ?? '').toString().isNotEmpty).join('  |  ');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 90, child: Text(label, style: AppTextStyles.bodyMedium)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                (name ?? '—').toString().toUpperCase(),
                textAlign: TextAlign.right,
                style: AppTextStyles.labelMedium,
              ),
              if (bankLine.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(bankLine, textAlign: TextAlign.right, style: AppTextStyles.caption),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
