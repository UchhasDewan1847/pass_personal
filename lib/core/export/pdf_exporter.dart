import 'dart:typed_data';
import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../model/vault_item.dart';

/// Renders the full vault to a PDF. When [password] is given, the document is
/// encrypted with AES-256 — openable in any standard PDF reader with the
/// password, unreadable without it. A null password produces a PLAIN file;
/// callers must warn the user before choosing that.
class PdfExporter {
  Future<Uint8List> export(
    List<VaultItem> items, {
    String? password,
    DateTime? generatedAt,
  }) async {
    final doc = PdfDocument();
    doc.documentInformation.title = 'PassPersonal export';

    if (password != null) {
      doc.security
        ..userPassword = password
        ..ownerPassword = password
        ..algorithm = PdfEncryptionAlgorithm.aesx256Bit;
    }

    final titleFont =
        PdfStandardFont(PdfFontFamily.helvetica, 16, style: PdfFontStyle.bold);
    final headerFont =
        PdfStandardFont(PdfFontFamily.helvetica, 12, style: PdfFontStyle.bold);
    final bodyFont = PdfStandardFont(PdfFontFamily.helvetica, 10);

    var page = doc.pages.add();
    final width = page.getClientSize().width;

    final stamp = (generatedAt ?? DateTime.now()).toLocal();
    var result = PdfTextElement(
      text: 'PassPersonal — vault export\n'
          'Generated ${stamp.toString().split('.').first}\n'
          '${password == null ? 'NOT ENCRYPTED — store with care.' : 'Encrypted (AES-256).'}\n',
      font: titleFont,
    ).draw(
      page: page,
      bounds: Rect.fromLTWH(0, 0, width, 0),
      format: PdfLayoutFormat(layoutType: PdfLayoutType.paginate),
    )!;

    for (final item in items) {
      result = PdfTextElement(
        text: '\n${item.title}  (${item.category.label})',
        font: headerFont,
      ).draw(
        page: result.page,
        bounds: Rect.fromLTWH(0, result.bounds.bottom + 8, width, 0),
        format: PdfLayoutFormat(layoutType: PdfLayoutType.paginate),
      )!;

      final grid = PdfGrid()..columns.add(count: 2);
      grid.columns[0].width = width * 0.35;
      for (final field in item.fields) {
        final row = grid.rows.add();
        row.cells[0].value = field.label;
        row.cells[1].value = field.value;
      }
      if (item.notes.isNotEmpty) {
        final row = grid.rows.add();
        row.cells[0].value = 'Notes';
        row.cells[1].value = item.notes;
      }
      grid.style = PdfGridStyle(font: bodyFont, cellPadding: PdfPaddings(
        left: 4, right: 4, top: 3, bottom: 3,
      ));

      if (grid.rows.count > 0) {
        result = grid.draw(
          page: result.page,
          bounds: Rect.fromLTWH(0, result.bounds.bottom + 4, width, 0),
          format: PdfLayoutFormat(layoutType: PdfLayoutType.paginate),
        )!;
      }
    }

    final bytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    return bytes;
  }
}
