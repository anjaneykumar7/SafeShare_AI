import 'package:flutter_test/flutter_test.dart';
import 'package:safeshare_ai/core/ai/ai_models.dart';
import 'package:safeshare_ai/core/ai/rules_summarizer.dart';

void main() {
  const summarizer = RulesSummarizer();

  test('summarizes a sanitized two-column OCR invoice', () {
    const text = 'AL RoadGear Motors\nINVOICE\nInvoice No: INV-2026-0342\nBill To:\nDate: 25 Nov 2026\n'
        '[NAME_1]\nDue: 02 Dec 2026\n[EMAIL_1]\nDescription\nQty\nAmount\nMotorcycle Service\n1\nRs 8,500\n'
        'Total\nRs 12,500\nPlease pay the total by 02 Dec 2026.';
    final s = summarizer.summarize(text);
    expect(s.documentType, 'Invoice');
    expect(s.provider, AiProviderKind.rules);
    expect(s.summary, contains('RoadGear Motors'));
    expect(s.summary, isNot(contains('AL ')));
    expect(s.summary, contains('Rs 12,500'));
    expect(s.keyFacts.any((f) => f.label == 'Total' && f.value == 'Rs 12,500'), isTrue);
    expect(s.importantDates.map((d) => d.value), contains('02 Dec 2026'));
    expect(s.actions.first, 'Pay Rs 12,500 by 02 Dec 2026.');
  });

  test('never reconstructs placeholders', () {
    final s = summarizer.summarize('Patient Name: [NAME_1]\nDOB: [DOB_1]\nDiagnosis: bronchitis. Follow-up visit on 03 Dec 2026.');
    expect(s.documentType, 'Medical record');
    final all = [s.summary, ...s.keyFacts.map((f) => f.value), ...s.actions].join(' ');
    expect(all, isNot(contains(RegExp(r'\d{2}/\d{2}/\d{4}'))));
  });
}
