import 'package:flutter_test/flutter_test.dart';
import 'package:pass_personal/core/export/pdf_exporter.dart';
import 'package:pass_personal/core/model/vault_item.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

void main() {
  final exporter = PdfExporter();
  final items = [
    VaultItem(
      id: 'a',
      title: 'Facebook',
      category: ItemCategory.login,
      fields: const [
        ItemField(label: 'Email', value: 'me@example.com', isSensitive: false),
        ItemField(label: 'Password', value: 'hunter2'),
      ],
      notes: 'personal account',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
    VaultItem(
      id: 'b',
      title: 'Passport',
      category: ItemCategory.idDocument,
      fields: const [ItemField(label: 'Number', value: 'A1234567')],
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
  ];

  test('plain export produces a readable PDF containing the data', () async {
    final bytes = await exporter.export(items);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');

    final reopened = PdfDocument(inputBytes: bytes);
    final text = PdfTextExtractor(reopened).extractText();
    expect(text, contains('Facebook'));
    expect(text, contains('hunter2'));
    expect(text, contains('A1234567'));
    reopened.dispose();
  });

  test('protected export opens with the password', () async {
    final bytes = await exporter.export(items, password: 'export-pass');
    final reopened = PdfDocument(inputBytes: bytes, password: 'export-pass');
    final text = PdfTextExtractor(reopened).extractText();
    expect(text, contains('hunter2'));
    reopened.dispose();
  });

  test('protected export refuses the wrong password', () async {
    final bytes = await exporter.export(items, password: 'export-pass');
    expect(
      () => PdfDocument(inputBytes: bytes, password: 'wrong'),
      throwsA(anything),
    );
    // And the raw bytes must not leak plaintext values.
    final raw = String.fromCharCodes(bytes);
    expect(raw, isNot(contains('hunter2')));
    expect(raw, isNot(contains('A1234567')));
  });
}
