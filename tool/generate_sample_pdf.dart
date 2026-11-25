// Generates assets/samples/sample_statement.pdf: a synthetic, two-page bank
// statement with a real text layer, used to demo PDF redaction.
// All data is fictitious. Run: dart run tool/generate_sample_pdf.dart
import 'dart:io';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

Future<void> main() async {
  final regular = pw.Font.ttf(File('assets/fonts/Inter-Regular.ttf').readAsBytesSync().buffer.asByteData());
  final bold = pw.Font.ttf(File('assets/fonts/Inter-Bold.ttf').readAsBytesSync().buffer.asByteData());
  final theme = pw.ThemeData.withFont(base: regular, bold: bold);
  final doc = pw.Document(theme: theme);
  const purple = PdfColor.fromInt(0xFF673AB7);
  const navy = PdfColor.fromInt(0xFF302050);

  pw.Widget row(String a, String b, String c, {bool head = false}) => pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        color: head ? const PdfColor.fromInt(0xFFEDE7FC) : null,
        child: pw.Row(children: [
          pw.Expanded(flex: 2, child: pw.Text(a, style: pw.TextStyle(fontWeight: head ? pw.FontWeight.bold : null))),
          pw.Expanded(flex: 5, child: pw.Text(b, style: pw.TextStyle(fontWeight: head ? pw.FontWeight.bold : null))),
          pw.Expanded(flex: 2, child: pw.Text(c, textAlign: pw.TextAlign.right, style: pw.TextStyle(fontWeight: head ? pw.FontWeight.bold : null))),
        ]),
      );

  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(40),
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Container(height: 6, color: purple),
      pw.SizedBox(height: 16),
      pw.Text('Sahyadri Co-operative Bank', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: navy)),
      pw.Text('Account Statement - November 2026', style: const pw.TextStyle(fontSize: 12)),
      pw.SizedBox(height: 18),
      pw.Text('Account Holder: Ananya Iyer'),
      pw.Text('Address: Flat 4B, Lake View Apartments, 2nd Cross, Indiranagar'),
      pw.Text('Bengaluru, Karnataka - 560038'),
      pw.Text('Account number 30987654321   IFSC: SBIN0004321'),
      pw.Text('Registered mobile: 9123456780'),
      pw.Text('Email: ananya.iyer@example.net'),
      pw.SizedBox(height: 18),
      row('Date', 'Description', 'Amount', head: true),
      row('02 Nov 2026', 'Salary credit - Northwind Labs', '+ 85,000'),
      row('05 Nov 2026', 'UPI to rahul.sharma@okaxis', '- 12,500'),
      row('09 Nov 2026', 'Card 4111 1111 1111 1111 - Grocery', '- 3,240'),
      row('14 Nov 2026', 'Rent transfer', '- 28,000'),
      row('21 Nov 2026', 'Electricity bill', '- 1,860'),
      pw.SizedBox(height: 14),
      pw.Text('Closing balance: 1,24,900', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
      pw.Spacer(),
      pw.Text('SYNTHETIC SAMPLE - NOT A REAL DOCUMENT', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
    ]),
  ));
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(40),
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('KYC details on file', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: navy)),
      pw.SizedBox(height: 12),
      pw.Text('PAN: BNZPM2501F'),
      pw.Text('Aadhaar: 2345 6789 0124'),
      pw.Text('DOB: 14/08/1992'),
      pw.SizedBox(height: 12),
      pw.Text('Important: Update your nominee details before 31 Dec 2026.'),
      pw.Text('Please contact your branch if you did not make any of these transactions.'),
      pw.Spacer(),
      pw.Text('SYNTHETIC SAMPLE - NOT A REAL DOCUMENT', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
    ]),
  ));
  File('assets/samples/sample_statement.pdf').writeAsBytesSync(await doc.save());
  stdout.writeln('wrote assets/samples/sample_statement.pdf');
}
