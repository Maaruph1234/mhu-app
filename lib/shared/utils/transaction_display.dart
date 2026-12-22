import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/supabase_providers.dart' show formatCurrency;

/// Maps a raw row from the real `transactions` table (columns: id, user_id,
/// title, subtitle, amount, type, status, reference, created_at -- see
/// supabase/schema.sql in the website repo, same shared Supabase project)
/// into everything a transaction list/detail UI needs to render.
///
/// This replaces the hardcoded fake transaction arrays that used to live
/// directly in TransactionHistoryScreen and RecentTransactions -- those
/// showed made-up data ("Chidinma Okafor"-style placeholders) regardless of
/// what actually happened in the account. Real rows are already written
/// server-side by transfer_funds (RPC), xpresswallet-transfer,
/// vtpass-purchase, xpresswallet-webhook (wallet funding), payvessel-cards,
/// payvessel-esim, payvessel-flight and payvessel-identity -- this file
/// only has to display them correctly, not create them.
class TransactionDisplay {
  final String type;
  final String title;
  final String subtitle;
  final double amount;
  final String amountLabel;
  final bool isCredit;
  final IconData icon;
  final Color color;
  final String status;
  final String reference;
  final DateTime? createdAt;
  final String dateLabel;
  // Who paid whom (recipient_/sender_ name, bank, account, session_id) -- set
  // by the transfer functions; null on older rows and non-transfer types.
  final Map<String, dynamic>? details;

  const TransactionDisplay({
    required this.type,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.amountLabel,
    required this.isCredit,
    required this.icon,
    required this.color,
    required this.status,
    required this.reference,
    required this.createdAt,
    required this.dateLabel,
    this.details,
  });

  // Types that add money to the wallet. Everything else is treated as a
  // debit. Confirmed against every edge function / RPC that currently
  // inserts into `transactions` (Sept 2026):
  //   credits: transfer_in, fund_wallet, card_withdraw
  //   debits:  transfer_out, bank_transfer_out, airtime, data, electricity,
  //            tv_subscription, exam_pin, card_fund, card_terminate,
  //            card_fee, card_create, esim_purchase, flight_booking,
  //            identity_verification
  static const Set<String> _creditTypes = {
    'transfer_in',
    'fund_wallet',
    'card_withdraw',
  };

  static const Map<String, IconData> _icons = {
    'transfer_in': Icons.download_rounded,
    'transfer_out': Icons.send_rounded,
    'bank_transfer_out': Icons.account_balance_rounded,
    'fund_wallet': Icons.account_balance_wallet_rounded,
    'airtime': Icons.phone_android_rounded,
    'data': Icons.wifi_rounded,
    'electricity': Icons.flash_on_rounded,
    'tv_subscription': Icons.tv_rounded,
    'exam_pin': Icons.school_rounded,
    'card_fund': Icons.credit_card_rounded,
    'card_withdraw': Icons.credit_card_rounded,
    'card_terminate': Icons.credit_card_off_rounded,
    'card_fee': Icons.credit_card_rounded,
    'card_create': Icons.add_card_rounded,
    'esim_purchase': Icons.sim_card_rounded,
    'flight_booking': Icons.flight_rounded,
    'identity_verification': Icons.badge_rounded,
    'dispatch': Icons.delivery_dining_rounded,
  };

  static const Map<String, Color> _colors = {
    'transfer_in': Color(0xFF10B981),
    'transfer_out': Color(0xFF3B82F6),
    'bank_transfer_out': Color(0xFF3B82F6),
    'fund_wallet': Color(0xFF10B981),
    'airtime': Color(0xFF8B5CF6),
    'data': Color(0xFF8B5CF6),
    'electricity': Color(0xFFEF4444),
    'tv_subscription': Color(0xFFEF4444),
    'exam_pin': Color(0xFF8B5CF6),
    'card_fund': Color(0xFF6366F1),
    'card_withdraw': Color(0xFF10B981),
    'card_terminate': Color(0xFFEF4444),
    'card_fee': Color(0xFF6366F1),
    'card_create': Color(0xFF6366F1),
    'esim_purchase': Color(0xFF8B5CF6),
    'flight_booking': Color(0xFF0EA5E9),
    'identity_verification': Color(0xFF64748B),
    'dispatch': Color(0xFFF59E0B),
  };

  static String _titleFor(String type) {
    if (type.isEmpty) return 'Transaction';
    return type
        .split('_')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  /// Human-readable "Transaction Type" label for the receipt (e.g.
  /// "bank_transfer_out" -> "Bank Transfer Out"). Exposed publicly since
  /// receipt_sheet.dart/receipt_generator.dart need it and `type` alone
  /// (the raw DB value) isn't presentable as-is.
  static String friendlyType(String type) => _titleFor(type);

  /// Whether a raw `type` value adds money to the wallet -- exposed
  /// publicly (matching `friendlyType` above) so statement_generator.dart
  /// can classify raw rows fetched directly from Supabase the same way
  /// this class does, without a second, possibly-drifting copy of
  /// _creditTypes.
  static bool isCreditType(String type) => _creditTypes.contains(type);

  factory TransactionDisplay.fromRow(Map<String, dynamic> row) {
    final type = (row['type'] as String?) ?? '';
    final isCredit = _creditTypes.contains(type);
    final amount = (row['amount'] as num?)?.toDouble() ?? 0;
    final createdAt = row['created_at'] != null
        ? DateTime.tryParse(row['created_at'] as String)?.toLocal()
        : null;

    // Older rows (written before vtpass-purchase/index.ts and
    // provibill-purchase/index.ts stopped baking the backend processor's
    // name into the title) may still have "... via VTpass"/"... via
    // Provibill" stored in the DB. Strip that here so historical rows clean
    // up immediately without needing a data backfill.
    final rawTitle = (row['title'] as String?)
        ?.replaceAll(RegExp(r'\s*via\s+(VTpass|Provibill)\s*', caseSensitive: false), '')
        .trim();
    final rawSubtitle = (row['subtitle'] as String?)?.trim();
    final status = (row['status'] as String?)?.trim().isNotEmpty == true
        ? (row['status'] as String).trim()
        : 'successful';

    return TransactionDisplay(
      type: type,
      title: (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : _titleFor(type),
      subtitle: (rawSubtitle != null && rawSubtitle.isNotEmpty) ? rawSubtitle : status,
      amount: amount,
      amountLabel: '${isCredit ? '+' : '-'} ${formatCurrency(amount)}',
      isCredit: isCredit,
      icon: _icons[type] ?? Icons.receipt_long_rounded,
      color: _colors[type] ?? const Color(0xFF64748B),
      status: status,
      reference: (row['reference'] as String?) ?? '',
      createdAt: createdAt,
      dateLabel: _formatDate(createdAt),
      details: row['details'] is Map ? Map<String, dynamic>.from(row['details'] as Map) : null,
    );
  }

  static String _formatDate(DateTime? dt) {
    if (dt == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final that = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(that).inDays;
    final time = DateFormat('h:mm a').format(dt);
    if (diff == 0) return 'Today, $time';
    if (diff == 1) return 'Yesterday, $time';
    if (diff > 1 && diff < 7) return '$diff days ago, $time';
    return '${DateFormat('MMM d, yyyy').format(dt)}, $time';
  }
}
