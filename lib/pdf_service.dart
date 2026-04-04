import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'tax_knowledge_base.dart';

class PdfService {
  static const int _targetChunkLength = 900;
  static const int _minimumChunkLength = 60;

  Future<({int filesProcessed, int filesSkipped, int chunksCreated})>
  processPdfAssetsFromPaths(
    List<String> paths, {
    TaxChunkScope scope = TaxChunkScope.global,
  }) async {
    if (paths.isEmpty) {
      return (filesProcessed: 0, filesSkipped: 0, chunksCreated: 0);
    }

    var filesProcessed = 0;
    var filesSkipped = 0;
    var chunksCreated = 0;

    for (final path in paths) {
      try {
        List<int> bytes;
        if (kIsWeb) {
          final data = await rootBundle.load(path);
          bytes = data.buffer.asUint8List();
        } else {
          final file = File(path);
          if (!file.existsSync()) {
            filesSkipped++;
            continue;
          }
          bytes = await file.readAsBytes();
        }

        final document = PdfDocument(inputBytes: bytes);
        final text = PdfTextExtractor(document).extractText();
        document.dispose();

        if (text.trim().isEmpty) {
          filesSkipped++;
          continue;
        }

        final fileName = _fileNameFromPath(path);
        final created = _processTextIntoChunks(text, fileName, scope: scope);
        if (created <= 0) {
          filesSkipped++;
          continue;
        }

        filesProcessed++;
        chunksCreated += created;
      } catch (_) {
        filesSkipped++;
      }
    }

    return (
      filesProcessed: filesProcessed,
      filesSkipped: filesSkipped,
      chunksCreated: chunksCreated,
    );
  }

  Future<({int filesProcessed, int filesSkipped, int chunksCreated})>
  processAllLocalPdfsInFolder(
    String folderPath, {
    TaxChunkScope scope = TaxChunkScope.global,
  }) async {
    if (kIsWeb) {
      return (filesProcessed: 0, filesSkipped: 0, chunksCreated: 0);
    }

    final directory = Directory(folderPath);
    if (!directory.existsSync()) {
      return (filesProcessed: 0, filesSkipped: 0, chunksCreated: 0);
    }

    final files = directory
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.toLowerCase().endsWith('.pdf'))
        .toList(growable: false);

    var filesProcessed = 0;
    var filesSkipped = 0;
    var chunksCreated = 0;

    for (final file in files) {
      try {
        final bytes = await file.readAsBytes();
        final document = PdfDocument(inputBytes: bytes);
        final text = PdfTextExtractor(document).extractText();
        document.dispose();

        if (text.trim().isEmpty) {
          filesSkipped++;
          continue;
        }

        final fileName = _fileNameFromPath(file.path);
        final created = _processTextIntoChunks(text, fileName, scope: scope);
        if (created <= 0) {
          filesSkipped++;
          continue;
        }

        filesProcessed++;
        chunksCreated += created;
      } catch (_) {
        filesSkipped++;
      }
    }

    return (
      filesProcessed: filesProcessed,
      filesSkipped: filesSkipped,
      chunksCreated: chunksCreated,
    );
  }

  Future<int> pickAndProcessPdf({
    TaxChunkScope scope = TaxChunkScope.personal,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );

    if (result == null) return 0;

    final file = result.files.single;
    final fileName = file.name;
    List<int>? fileBytes;

    if (kIsWeb) {
      fileBytes = file.bytes;
    } else if (file.path != null) {
      fileBytes = await File(file.path!).readAsBytes();
    }

    if (fileBytes == null) return 0;

    final document = PdfDocument(inputBytes: fileBytes);
    final text = PdfTextExtractor(document).extractText();
    document.dispose();

    if (text.trim().isEmpty) return 0;

    return _processTextIntoChunks(text, fileName, scope: scope);
  }

  int _processTextIntoChunks(
    String text,
    String fileName, {
    required TaxChunkScope scope,
  }) {
    final normalized = text.replaceAll('\r\n', '\n').trim();
    if (normalized.isEmpty) return 0;

    final segments = _chunkText(normalized);
    final sources = segments.isNotEmpty
        ? segments
        : _splitLongSegment(normalized);
    final finalSources = sources.isNotEmpty ? sources : [normalized];
    final safeName = _slugify(fileName);

    var createdCount = 0;
    for (var i = 0; i < finalSources.length; i++) {
      final content = finalSources[i].trim();
      if (content.isEmpty) continue;

      final chunk = TaxChunk(
        id: 'pdf_${safeName}_$i',
        title: 'PDF: $fileName (part ${i + 1})',
        keywords: _extractKeywords(fileName, content),
        content: content,
      );

      TaxKnowledgeBase.addChunk(chunk, scope: scope);
      createdCount++;
    }

    return createdCount;
  }

  List<String> _chunkText(String text) {
    final segments = <String>[];
    for (final paragraph in text.split(RegExp(r'\n{2,}'))) {
      final trimmedParagraph = paragraph.replaceAll('\n', ' ').trim();
      if (trimmedParagraph.isEmpty) continue;

      final sentenceParts = trimmedParagraph
          .split(RegExp(r'(?<=[.!?])\s+'))
          .expand((part) => part.split(RegExp(r'\s*\n+\s*')))
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty)
          .toList(growable: false);

      if (sentenceParts.isEmpty) {
        segments.add(trimmedParagraph);
      } else {
        segments.addAll(sentenceParts);
      }
    }

    if (segments.isEmpty) return const [];

    final chunks = <String>[];
    final currentSegments = <String>[];

    void flushCurrent({bool keepOverlap = true}) {
      if (currentSegments.isEmpty) return;
      chunks.add(currentSegments.join(' ').trim());
      final overlap = keepOverlap && currentSegments.length > 1
          ? [currentSegments.last]
          : <String>[];
      currentSegments
        ..clear()
        ..addAll(overlap);
    }

    for (final segment in segments) {
      final candidate = currentSegments.isEmpty
          ? segment
          : '${currentSegments.join(' ')} $segment';

      if (candidate.length > _targetChunkLength && currentSegments.isNotEmpty) {
        flushCurrent();
      }

      if (segment.length > _targetChunkLength && currentSegments.isEmpty) {
        chunks.addAll(_splitLongSegment(segment));
        continue;
      }

      currentSegments.add(segment);

      if (currentSegments.join(' ').length >= _targetChunkLength) {
        flushCurrent();
      }
    }

    flushCurrent(keepOverlap: false);

    return chunks
        .where((chunk) {
          final trimmed = chunk.trim();
          return trimmed.isNotEmpty && trimmed.length >= _minimumChunkLength;
        })
        .toList(growable: false);
  }

  List<String> _splitLongSegment(String segment) {
    final words = segment
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList(growable: false);
    if (words.length <= 1) return [segment.trim()];

    const wordsPerChunk = 140;
    const overlapWords = 24;
    final chunks = <String>[];

    var start = 0;
    while (start < words.length) {
      final end = (start + wordsPerChunk < words.length)
          ? start + wordsPerChunk
          : words.length;
      chunks.add(words.sublist(start, end).join(' ').trim());
      if (end >= words.length) break;
      start = end - overlapWords;
      if (start < 0) start = 0;
    }

    return chunks.where((chunk) => chunk.isNotEmpty).toList(growable: false);
  }

  List<String> _extractKeywords(String fileName, String content) {
    const stopWords = {
      'about',
      'above',
      'after',
      'again',
      'also',
      'among',
      'because',
      'been',
      'before',
      'being',
      'below',
      'between',
      'both',
      'could',
      'does',
      'doing',
      'down',
      'during',
      'each',
      'from',
      'into',
      'more',
      'most',
      'other',
      'over',
      'should',
      'than',
      'that',
      'their',
      'there',
      'these',
      'they',
      'this',
      'those',
      'through',
      'under',
      'until',
      'very',
      'what',
      'when',
      'where',
      'which',
      'while',
      'with',
      'would',
      'your',
      'pdf',
      'part',
    };

    final frequencies = <String, int>{};
    final tokens = [..._tokenize(fileName), ..._tokenize(content)];

    for (final token in tokens) {
      if (token.length < 3 || stopWords.contains(token)) continue;
      frequencies[token] = (frequencies[token] ?? 0) + 1;
    }

    final scored =
        frequencies.entries
            .map((entry) {
              var score = 1.0 / (entry.value + 1);
              if (RegExp(r'^\d{2,4}$').hasMatch(entry.key)) {
                score += 0.4;
              }
              return MapEntry(entry.key, score);
            })
            .toList(growable: false)
          ..sort((a, b) => b.value.compareTo(a.value));

    final titleTokens = _tokenize(
      fileName,
    ).where((token) => token.length >= 3 && !stopWords.contains(token));

    return <String>{
      ...titleTokens,
      ...scored.map((entry) => entry.key).take(8),
    }.take(10).toList(growable: false);
  }

  List<String> _tokenize(String content) {
    return content
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList(growable: false);
  }

  String _slugify(String input) {
    final slug = input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    return slug.isEmpty ? 'document' : slug;
  }

  String _fileNameFromPath(String path) {
    final normalized = path.replaceAll('\\\\', '/');
    final parts = normalized.split('/');
    return parts.isNotEmpty ? parts.last : path;
  }
}
