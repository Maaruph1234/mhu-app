import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'transaction_display.dart';
import '../services/supabase_providers.dart' show formatCurrency;

/// Builds the MHU receipt and offers it as a saved/shared PDF or PNG.
///
/// Design (Nov 2026): plain white page in MHU brand colours (blue), logo and
/// "Transaction Receipt" on top, big amount + status, then simple label/value
/// rows. The MHU logo is tiled faintly across the whole page as a watermark,
/// baked into the page itself so it is present in both the PDF and the PNG.
///
/// The bundled Inter font is embedded explicitly: the `pdf` package's default
/// font (Helvetica) has no ₦ glyph.
class ReceiptGenerator {
  static const _blue = PdfColor.fromInt(0xFF0D6EFD);
  static const _darkBlue = PdfColor.fromInt(0xFF0047AB);
  static const _red = PdfColor.fromInt(0xFFDC2626);
  static const _amber = PdfColor.fromInt(0xFFD97706);
  static const _grey = PdfColor.fromInt(0xFF6B7280);

  static String _statusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'failed':
        return 'Failed';
      case 'pending':
        return 'Pending';
      case 'successful':
      case 'success':
        return 'Successful';
      default:
        return status.isEmpty ? 'Successful' : '${status[0].toUpperCase()}${status.substring(1)}';
    }
  }

  static PdfColor _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'failed':
        return _red;
      case 'pending':
        return _amber;
      default:
        return _blue;
    }
  }

  /// Full-page background: opaque white (so a PNG export isn't transparent /
  /// black) with the logo tiled faintly in a staggered grid.
  static pw.Widget _background(pw.MemoryImage logo) {
    const tile = 44.0;
    const step = 78.0;
    const rows = 7;
    const cols = 5;
    return pw.FullPage(
      ignoreMargins: true,
      child: pw.Container(
        color: PdfColors.white,
        alignment: pw.Alignment.center,
        child: pw.Column(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: List.generate(rows, (r) {
            return pw.Padding(
              padding: pw.EdgeInsets.only(left: r.isOdd ? step / 2 : 0, bottom: step - tile),
              child: pw.Row(
                mainAxisSize: pw.MainAxisSize.min,
                children: List.generate(cols, (c) {
                  return pw.Padding(
                    padding: const pw.EdgeInsets.only(right: step - tile),
                    child: pw.Opacity(
                      opacity: 0.09,
                      child: pw.Image(logo, width: tile, height: tile, fit: pw.BoxFit.contain),
                    ),
                  );
                }),
              ),
            );
          }),
        ),
      ),
    );
  }

  static Future<Uint8List> _buildPdfBytes(TransactionDisplay tx) async {
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Bold.ttf'));
    final logoBytes = await rootBundle.load('assets/images/logo.png');
    final logo = pw.MemoryImage(logoBytes.buffer.asUint8List());

    final doc = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));
    final showDetail = tx.subtitle.isNotEmpty && tx.subtitle.toLowerCase() != tx.status.toLowerCase();
    final statusColor = _statusColor(tx.status);
    final d = tx.details ?? const <String, dynamic>{};
    final hasParties = (d['recipient_name'] ?? '').toString().isNotEmpty ||
        (d['sender_name'] ?? '').toString().isNotEmpty;

    doc.addPage(
      pw.Page(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a5,
          margin: const pw.EdgeInsets.fromLTRB(30, 30, 30, 26),
          buildBackground: (context) => _background(logo),
        ),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // --- Top bar: logo + brand on the left, title on the right ---
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Row(
                    children: [
                      pw.Image(logo, width: 34, height: 34),
                      pw.SizedBox(width: 8),
                      pw.Text('MHU', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: _darkBlue)),
                    ],
                  ),
                  pw.Text('Transaction Receipt', style: const pw.TextStyle(fontSize: 11)),
                ],
              ),
              pw.SizedBox(height: 26),

              // --- Amount + status + date ---
              pw.Center(
                child: pw.Text(
                  formatCurrency(tx.amount),
                  style: pw.TextStyle(fontSize: 26, fontWeight: pw.FontWeight.bold, color: _blue),
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Center(
                child: pw.Text('${_statusLabel(tx.status)} Transaction', style: pw.TextStyle(fontSize: 13, color: statusColor)),
              ),
              pw.SizedBox(height: 4),
              pw.Center(
                child: pw.Text(tx.dateLabel, style: const pw.TextStyle(fontSize: 8, color: _grey)),
              ),
              _dash(),

              // --- Recipient / Sender (transfers) ---
              if (hasParties) ...[
                _party('Recipient:', d['recipient_name'], d['recipient_bank'], d['recipient_account']),
                _dash(),
                _party('Sender:', d['sender_name'], d['sender_bank'], d['sender_account']),
                _dash(),
              ],

              // --- Transaction info ---
              pw.Text('Transaction Info:', style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 6),
              _row('Transaction Type', TransactionDisplay.friendlyType(tx.type)),
              if (!hasParties) _row('Transaction', tx.title.isEmpty ? '—' : tx.title),
              if (!hasParties && showDetail) _row('Description', tx.subtitle),
              _row('Transaction ID', tx.reference.isEmpty ? '—' : tx.reference),
              if ((d['session_id'] ?? '').toString().isNotEmpty) _row('Session ID', d['session_id'].toString()),
              _dash(),
              pw.Text(
                'Thank you for choosing MHU. Pay bills, buy airtime and data, and send money in one place.',
                style: const pw.TextStyle(fontSize: 8, color: _grey),
              ),
              pw.Spacer(),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  static pw.Widget _dash() => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 10),
        child: pw.Divider(height: 1, thickness: 0.5, color: PdfColors.grey500, borderStyle: pw.BorderStyle.dashed),
      );

  // "Recipient:" label on the left; name (bold) and "Bank | account" on the right.
  static pw.Widget _party(String label, dynamic name, dynamic bank, dynamic account) {
    final bankLine = [bank, account].where((e) => (e ?? '').toString().isNotEmpty).join('  |  ');
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(width: 80, child: pw.Text(label, style: const pw.TextStyle(fontSize: 10))),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                (name ?? '—').toString().toUpperCase(),
                textAlign: pw.TextAlign.right,
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
              ),
              if (bankLine.isNotEmpty) ...[
                pw.SizedBox(height: 3),
                pw.Text(bankLine, textAlign: pw.TextAlign.right, style: const pw.TextStyle(fontSize: 8.5, color: _grey)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _row(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 7),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(width: 108, child: pw.Text(label, style: const pw.TextStyle(fontSize: 9, color: _grey))),
          pw.Expanded(
            child: pw.Text(value, textAlign: pw.TextAlign.right, style: const pw.TextStyle(fontSize: 9.5)),
          ),
        ],
      ),
    );
  }

  static String _fileBase(TransactionDisplay tx) {
    final refPart = tx.reference.isEmpty ? DateTime.now().millisecondsSinceEpoch.toString() : tx.reference;
    return 'MHU-Receipt-$refPart';
  }

  /// Shares/saves the receipt as a PDF via the native share sheet.
  static Future<void> saveAsPdf(TransactionDisplay tx) async {
    final bytes = await _buildPdfBytes(tx);
    await Printing.sharePdf(bytes: bytes, filename: '${_fileBase(tx)}.pdf');
  }

  /// Shares/saves the receipt as a PNG image (the same PDF, rasterized).
  static Future<void> saveAsImage(TransactionDisplay tx) async {
    final bytes = await _buildPdfBytes(tx);
    final raster = await Printing.raster(bytes, pages: [0], dpi: 200).first;
    final png = await raster.toPng();

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${_fileBase(tx)}.png');
    await file.writeAsBytes(png, flush: true);

    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], fileNameOverrides: ['${_fileBase(tx)}.png']),
    );
  }
}
