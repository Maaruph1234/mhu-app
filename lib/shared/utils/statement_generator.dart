import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'transaction_display.dart';
import '../services/supabase_providers.dart' show formatCurrency;

/// Monthly account statement PDF -- mirrors the website's StatementModal.tsx
/// exactly (same balance math, same "successful transactions only" rule),
/// but built with pw.MultiPage/TableHelper instead of html2canvas+jsPDF, so
/// a long month of transactions gets real multi-page pagination instead of
/// one very tall single page.
///
/// Only "successful" transactions are counted, same reasoning as the
/// website: a "pending" bank transfer already debited the wallet
/// optimistically (see payvessel-payout/index.ts), but a failed one is
/// refunded by directly adjusting wallet_balance rather than writing a
/// reversal row, so there's no clean ledger entry for it -- counting only
/// settled rows keeps opening/closing balance exact.
///
/// There's no stored balance-history table, so opening/closing balance for
/// an arbitrary past month is derived from the one number available -- the
/// CURRENT wallet_balance -- by walking backwards:
///   closingBalance (end of month) = currentBalance - sum of signed amounts
///     for successful transactions AFTER the month ends
///   openingBalance (start of month) = closingBalance - sum of signed
///     amounts for successful transactions WITHIN the month
class StatementGenerator {
  static const _gradientStart = 0xFF0D6EFD;
  static const _gradientEnd = 0xFF0047AB;

  static double _signed(Map<String, dynamic> row) {
    final type = (row['type'] as String?) ?? '';
    final amount = (row['amount'] as num?)?.toDouble() ?? 0;
    return TransactionDisplay.isCreditType(type) ? amount : -amount;
  }

  /// Builds the statement PDF and emails it to the signed-in user's own
  /// address (send-statement-email). Returns the address it was sent to.
  static Future<String> generateAndEmail({required DateTime from, required DateTime to}) async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) throw Exception('Not signed in');

    // Inclusive of both picked days.
    final periodStart = DateTime(from.year, from.month, from.day);
    final periodEnd = DateTime(to.year, to.month, to.day + 1);
    final periodLabel = '${DateFormat('d MMM y').format(from)} - ${DateFormat('d MMM y').format(to)}';

    final userRow = await client
        .from('users')
        .select('wallet_balance, display_name, email')
        .eq('id', user.id)
        .maybeSingle();
    final currentBalance = (userRow?['wallet_balance'] as num?)?.toDouble() ?? 0;

    final afterRows = await client
        .from('transactions')
        .select('type, amount')
        .eq('user_id', user.id)
        .eq('status', 'successful')
        .gte('created_at', periodEnd.toIso8601String());
    final sumAfterPeriodEnd = (afterRows as List)
        .fold<double>(0, (sum, r) => sum + _signed(r as Map<String, dynamic>));

    final withinRows = await client
        .from('transactions')
        .select()
        .eq('user_id', user.id)
        .eq('status', 'successful')
        .gte('created_at', periodStart.toIso8601String())
        .lt('created_at', periodEnd.toIso8601String())
        .order('created_at', ascending: true);
    final rows = (withinRows as List).cast<Map<String, dynamic>>();

    final closingBalance = currentBalance - sumAfterPeriodEnd;
    final sumWithinPeriod = rows.fold<double>(0, (sum, r) => sum + _signed(r));
    final openingBalance = closingBalance - sumWithinPeriod;

    double running = openingBalance;
    double totalCredits = 0;
    double totalDebits = 0;
    final displayRows = <TransactionDisplay>[];
    final runningBalances = <double>[];
    for (final r in rows) {
      final tx = TransactionDisplay.fromRow(r);
      running += tx.isCredit ? tx.amount : -tx.amount;
      if (tx.isCredit) {
        totalCredits += tx.amount;
      } else {
        totalDebits += tx.amount;
      }
      displayRows.add(tx);
      runningBalances.add(running);
    }

    final bytes = await _buildPdfBytes(
      periodLabel: periodLabel,
      accountName: (userRow?['display_name'] as String?) ??
          (userRow?['email'] as String?) ??
          'Account holder',
      openingBalance: openingBalance,
      closingBalance: closingBalance,
      totalCredits: totalCredits,
      totalDebits: totalDebits,
      rows: displayRows,
      runningBalances: runningBalances,
    );

    final fmt = DateFormat('yyyy-MM-dd');
    final res = await client.functions.invoke('send-statement-email', body: {
      'pdfBase64': base64Encode(bytes),
      'filename': 'MHU-Statement-${fmt.format(from)}_to_${fmt.format(to)}.pdf',
      'periodLabel': periodLabel,
    });
    final data = res.data as Map<String, dynamic>? ?? {};
    if (data['error'] != null) throw Exception(data['error'].toString());
    return (data['sentTo'] as String?) ?? (user.email ?? 'your email');
  }

  static Future<Uint8List> _buildPdfBytes({
    required String periodLabel,
    required String accountName,
    required double openingBalance,
    required double closingBalance,
    required double totalCredits,
    required double totalDebits,
    required List<TransactionDisplay> rows,
    required List<double> runningBalances,
  }) async {
    // Embed Inter explicitly: the pdf package's default font has no ₦ glyph.
    final regularFont = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf'));
    final boldFont = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Bold.ttf'));
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont));
    final logoBytes = await rootBundle.load('assets/images/logo.png');
    final logo = pw.MemoryImage(logoBytes.buffer.asUint8List());

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 20, 28, 24),
        header: (context) {
          if (context.pageNumber == 1) return pw.SizedBox();
          return pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 8),
            decoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.7)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('MHU Global — Statement', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
                pw.Text(periodLabel, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
              ],
            ),
          );
        },
        footer: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 8),
          child: pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500),
          ),
        ),
        build: (context) => [
          // --- Letterhead banner (once, top of page 1) ---
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 18, horizontal: 20),
            decoration: pw.BoxDecoration(
              gradient: pw.LinearGradient(
                colors: [PdfColor.fromInt(_gradientStart), PdfColor.fromInt(_gradientEnd)],
                begin: pw.Alignment.topLeft,
                end: pw.Alignment.bottomRight,
              ),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.ClipRRect(
                  horizontalRadius: 22,
                  verticalRadius: 22,
                  child: pw.Image(logo, width: 44, height: 44, fit: pw.BoxFit.cover),
                ),
                pw.SizedBox(width: 14),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('MHU Global Investment Ltd',
                        style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
                    pw.SizedBox(height: 2),
                    pw.Text('Account Statement — $periodLabel',
                        style: const pw.TextStyle(fontSize: 10, color: PdfColors.white)),
                    pw.Text(accountName, style: const pw.TextStyle(fontSize: 9, color: PdfColors.white)),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // --- Summary boxes ---
          pw.Row(
            children: [
              pw.Expanded(child: _summaryBox('Opening balance', formatCurrency(openingBalance), PdfColor.fromInt(_gradientEnd))),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _summaryBox('Closing balance', formatCurrency(closingBalance), PdfColor.fromInt(_gradientEnd))),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              pw.Expanded(child: _summaryBox('Total credits', '+${formatCurrency(totalCredits)}', PdfColors.green700)),
              pw.SizedBox(width: 8),
              pw.Expanded(child: _summaryBox('Total debits', '-${formatCurrency(totalDebits)}', PdfColors.grey900)),
            ],
          ),
          pw.SizedBox(height: 18),

          // --- Transaction table ---
          if (rows.isEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 24),
              child: pw.Center(
                child: pw.Text('No transactions in this period.', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
              ),
            )
          else
            pw.TableHelper.fromTextArray(
              context: context,
              headers: ['Date', 'Description', 'Amount', 'Balance'],
              data: [
                for (var i = 0; i < rows.length; i++)
                  [
                    rows[i].createdAt != null ? DateFormat('MMM d, y').format(rows[i].createdAt!) : '—',
                    rows[i].subtitle.isNotEmpty ? '${rows[i].title} · ${rows[i].subtitle}' : rows[i].title,
                    '${rows[i].isCredit ? '+' : '-'}${formatCurrency(rows[i].amount)}',
                    formatCurrency(runningBalances[i]),
                  ],
              ],
              headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.centerRight,
                3: pw.Alignment.centerRight,
              },
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              border: null,
              rowDecoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey200, width: 0.5)),
              ),
            ),

          pw.SizedBox(height: 20),
          pw.Center(
            child: pw.Text(
              'Thank you for choosing MHU! Together we grow.',
              style: pw.TextStyle(fontSize: 9, fontStyle: pw.FontStyle.italic, color: PdfColor.fromInt(_gradientEnd)),
            ),
          ),
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _summaryBox(String label, String value, PdfColor valueColor) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: pw.BoxDecoration(color: PdfColors.grey100, borderRadius: pw.BorderRadius.circular(6)),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600)),
          pw.SizedBox(height: 2),
          pw.Text(value, style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: valueColor)),
        ],
      ),
    );
  }
}
