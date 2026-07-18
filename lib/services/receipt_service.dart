import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/models.dart';
import 'settings_service.dart';

/// Builds and dispatches printable/shareable receipts.
///
/// Printing is implemented via the `printing` package, which hands the
/// generated PDF to the platform's native print pipeline. On Android/iOS
/// this surfaces every printer the OS already knows about — including
/// Bluetooth and USB thermal printers paired through the system print
/// service — without MSDhaba needing printer-model-specific ESC/POS
/// driver code. On desktop/web it opens the normal OS print dialog.
class ReceiptService {
  ReceiptService._();
  static final ReceiptService instance = ReceiptService._();

  Future<String> get _hotelName async {
    await SettingsService.instance.ready;
    final name = SettingsService.instance.getString('business_name');
    if (name.isNotEmpty) return name;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('business_name')?.trim().isNotEmpty == true
        ? prefs.getString('business_name')!.trim()
        : 'MSDhaba Restaurant';
  }

  Future<String> get _hotelAddress async {
    await SettingsService.instance.ready;
    return SettingsService.instance.getString('business_address');
  }

  // ── Plain-text receipt (for WhatsApp / SMS / fallback) ─────────────────
  Future<String> buildReceiptText(Order order) async {
    final hotel = await _hotelName;
    final buf = StringBuffer();
    buf.writeln('*$hotel*');
    buf.writeln('Bill: ${order.billId}');
    buf.writeln(
        'Date: ${order.timestamp.day.toString().padLeft(2, '0')}/${order.timestamp.month.toString().padLeft(2, '0')}/${order.timestamp.year}  ${order.timestamp.hour.toString().padLeft(2, '0')}:${order.timestamp.minute.toString().padLeft(2, '0')}');
    buf.writeln('Table/Customer: ${order.tableNo}');
    if (order.splitLabel.isNotEmpty) buf.writeln('(${order.splitLabel})');
    buf.writeln('-----------------------------');
    for (final c in order.items) {
      buf.writeln(
          '${c.item.name} x${c.quantity}  ₹${c.total.toStringAsFixed(2)}');
      if (c.notes.trim().isNotEmpty) buf.writeln('  note: ${c.notes.trim()}');
    }
    buf.writeln('-----------------------------');
    buf.writeln('*Total: ₹${order.amount.toStringAsFixed(2)}*');
    buf.writeln('Payment: ${order.paymentMethod}');
    buf.writeln('');
    buf.writeln('Thank you for visiting!');
    return buf.toString();
  }

  // ── PDF receipt (80mm thermal-roll width) ───────────────────────────────
  Future<Uint8List> buildReceiptPdf(Order order) async {
    final hotel = await _hotelName;
    final address = await _hotelAddress;
    final doc = pw.Document();

    pw.Font? font;
    try {
      // Use a bundled font if available; otherwise pdf falls back to Helvetica.
      final data = await rootBundle.load('assets/fonts/Poppins-Regular.ttf');
      font = pw.Font.ttf(data);
    } catch (_) {
      font = null;
    }

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(80 * PdfPageFormat.mm, double.infinity,
            marginAll: 8 * PdfPageFormat.mm),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(hotel,
                  style: pw.TextStyle(
                      font: font,
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold)),
              if (address.isNotEmpty)
                pw.Text(address,
                    style: pw.TextStyle(font: font, fontSize: 8),
                    textAlign: pw.TextAlign.center),
              pw.SizedBox(height: 6),
              pw.Divider(),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Bill: ${order.billId}',
                      style: pw.TextStyle(font: font, fontSize: 9)),
                  pw.Text(
                      '${order.timestamp.day.toString().padLeft(2, '0')}/${order.timestamp.month.toString().padLeft(2, '0')}/${order.timestamp.year} '
                      '${order.timestamp.hour.toString().padLeft(2, '0')}:${order.timestamp.minute.toString().padLeft(2, '0')}',
                      style: pw.TextStyle(font: font, fontSize: 9)),
                ],
              ),
              pw.Align(
                alignment: pw.Alignment.centerLeft,
                child: pw.Text(
                    'Table/Customer: ${order.tableNo}${order.splitLabel.isNotEmpty ? ' (${order.splitLabel})' : ''}',
                    style: pw.TextStyle(font: font, fontSize: 9)),
              ),
              if (order.customerName.isNotEmpty)
                pw.Align(
                  alignment: pw.Alignment.centerLeft,
                  child: pw.Text('Customer: ${order.customerName}',
                      style: pw.TextStyle(font: font, fontSize: 9)),
                ),
              pw.Divider(),
              pw.Table(
                columnWidths: const {
                  0: pw.FlexColumnWidth(3),
                  1: pw.FlexColumnWidth(1),
                  2: pw.FlexColumnWidth(1.4),
                },
                children: [
                  pw.TableRow(children: [
                    pw.Text('Item',
                        style: pw.TextStyle(
                            font: font,
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold)),
                    pw.Text('Qty',
                        style: pw.TextStyle(
                            font: font,
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold)),
                    pw.Text('Amt',
                        textAlign: pw.TextAlign.right,
                        style: pw.TextStyle(
                            font: font,
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold)),
                  ]),
                  for (final c in order.items)
                    pw.TableRow(children: [
                      pw.Text(
                          c.notes.trim().isEmpty
                              ? c.item.name
                              : '${c.item.name}\n(${c.notes.trim()})',
                          style: pw.TextStyle(font: font, fontSize: 9)),
                      pw.Text('${c.quantity}',
                          style: pw.TextStyle(font: font, fontSize: 9)),
                      pw.Text('${c.total.toStringAsFixed(2)}',
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(font: font, fontSize: 9)),
                    ]),
                ],
              ),
              pw.Divider(),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('TOTAL',
                      style: pw.TextStyle(
                          font: font,
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold)),
                  pw.Text('Rs ${order.amount.toStringAsFixed(2)}',
                      style: pw.TextStyle(
                          font: font,
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold)),
                ],
              ),
              pw.SizedBox(height: 4),
              pw.Align(
                alignment: pw.Alignment.centerLeft,
                child: pw.Text('Payment: ${order.paymentMethod}',
                    style: pw.TextStyle(font: font, fontSize: 9)),
              ),
              pw.SizedBox(height: 10),
              pw.Text('Thank you for visiting!',
                  style: pw.TextStyle(font: font, fontSize: 9)),
            ],
          );
        },
      ),
    );
    return doc.save();
  }

  /// Sends the receipt to the platform print pipeline. This brings up the
  /// native print dialog where any paired Bluetooth/USB/network/thermal
  /// printer can be selected.
  Future<void> printReceipt(Order order) async {
    final bytes = await buildReceiptPdf(order);
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: 'Receipt-${order.billId}',
    );
  }

  /// Shares the PDF receipt via any installed app (WhatsApp, email, etc.)
  /// using the OS share sheet.
  Future<void> sharePdf(Order order) async {
    final bytes = await buildReceiptPdf(order);
    await Printing.sharePdf(bytes: bytes, filename: '${order.billId}.pdf');
  }

  /// Opens WhatsApp (or the OS chooser if WhatsApp isn't installed) with a
  /// pre-filled text receipt addressed to [phone]. [phone] should include
  /// the country code, digits only (e.g. "919876543210"); if empty, opens
  /// WhatsApp's generic share composer instead.
  Future<bool> sendWhatsApp(Order order, {String phone = ''}) async {
    final text = await buildReceiptText(order);
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final uri = cleanPhone.isNotEmpty
        ? Uri.parse(
            'https://wa.me/$cleanPhone?text=${Uri.encodeComponent(text)}')
        : Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
