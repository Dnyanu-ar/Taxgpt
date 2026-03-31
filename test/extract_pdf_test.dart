import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

void main() {
  test('Extract text from PDFs and print as TaxChunks', () async {
    final pdfFiles = [
      'assests/Knowlegde/EY_Alert_Union_Budget_2026_27_1770017147.pdf',
      'assests/Knowlegde/India Union Budget 2026-27 (KPMG Analysis).pdf',
      'assests/Knowlegde/TDS & TCS Rate Chart w.e.f 01-04-2026.pdf',
    ];

    for (final filePath in pdfFiles) {
      final file = File(filePath);
      if (!file.existsSync()) {
        print('File not found: $filePath');
        continue;
      }

      print('\n--- Processing: $filePath ---');
      final bytes = await file.readAsBytes();
      final document = PdfDocument(inputBytes: bytes);
      final text = PdfTextExtractor(document).extractText();
      document.dispose();

      // Split text into manageable chunks
      final sections = text.split(RegExp(r'\n\n+'));
      
      for (int i = 0; i < sections.length; i++) {
        final content = sections[i].trim().replaceAll('\n', ' ');
        if (content.length < 150) continue;

        final id = filePath.split('/').last.replaceAll(' ', '_').toLowerCase() + '_$i';
        final title = 'Analysis from ${filePath.split('/').last} (Part ${i + 1})';
        final keywords = _extractKeywords(content);

        print('        TaxChunk(');
        print('          id: \'$id\',');
        print('          title: \'$title\',');
        print('          keywords: ${keywords.toString()},');
        print('          content:');
        print('              \'${content.replaceAll('\'', '\\\'')}\',');
        print('        ),');
      }
    }
  });
}

List<String> _extractKeywords(String content) {
  final words = content.toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), '')
      .split(RegExp(r'\s+'))
      .where((w) => w.length > 5)
      .toSet()
      .toList();
  return words.take(8).toList();
}
