import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'tax_knowledge_base.dart';

class PdfService {
  Future<void> pickAndProcessPdf() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );

    if (result != null) {
      final file = result.files.single;
      final fileName = file.name;
      List<int>? fileBytes;

      if (kIsWeb) {
        fileBytes = file.bytes;
      } else {
        if (file.path != null) {
          fileBytes = await File(file.path!).readAsBytes();
        }
      }

      if (fileBytes != null) {
        final document = PdfDocument(inputBytes: fileBytes);
        final text = PdfTextExtractor(document).extractText();
        document.dispose();

        if (text.trim().isNotEmpty) {
          _processTextIntoChunks(text, fileName);
        }
      }
    }
  }

  void _processTextIntoChunks(String text, String fileName) {
    // Simple chunking strategy: split by paragraphs or a fixed length
    final paragraphs = text.split('\n\n');
    
    for (int i = 0; i < paragraphs.length; i++) {
      final content = paragraphs[i].trim();
      if (content.length < 50) continue; // Skip very short paragraphs

      // Create a chunk
      final chunk = TaxChunk(
        id: 'pdf_${fileName}_$i',
        title: 'From PDF: $fileName (Part ${i + 1})',
        keywords: _extractKeywords(content),
        content: content,
      );

      TaxKnowledgeBase.addChunk(chunk);
    }
  }

  List<String> _extractKeywords(String content) {
    // Simple keyword extraction: common words in the text
    final words = content.toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), '')
        .split(RegExp(r'\s+'))
        .where((w) => w.length > 4) // Only words longer than 4 chars
        .toSet()
        .toList();
    
    // Take first 10 keywords for simplicity
    return words.take(10).toList();
  }
}
