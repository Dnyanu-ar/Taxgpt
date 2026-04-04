import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_generative_ai/google_generative_ai.dart';

import 'tax_knowledge_base.dart';

class TaxRagService {
  static const String _embeddingModel = 'text-embedding-004';
  static const double _semanticWeight = 0.65;
  static const double _lexicalWeight = 0.35;
  static const int _maxContextChars = 2600;
  static const int _maxChunksPerSource = 2;
  static const int _maxCitations = 6;

  final Map<String, List<double>> _embeddingCache = {};
  String _kbSignature = '';
  GenerativeModel? _embeddingClient;

  /// Hybrid retrieval: lexical pre-filter + semantic embedding rerank.
  Future<List<TaxChunk>> retrieve(String query, {int topK = 6}) async {
    final q = _normalize(query);
    if (q.isEmpty) return const [];

    final allChunks = TaxKnowledgeBase.chunks;
    if (allChunks.isEmpty) return const [];

    _syncCacheWithKnowledgeBase(allChunks);

    // 1) Fast lexical ranking to narrow the candidate pool.
    final lexicalRanked = _lexicalRank(q, allChunks);
    if (lexicalRanked.isEmpty) return const [];

    final candidateCount = math.min(
      lexicalRanked.length,
      math.max(topK * 4, 12),
    );
    final candidates = lexicalRanked
        .take(candidateCount)
        .toList(growable: false);

    // 2) Semantic rerank with embeddings (falls back if API key/network is unavailable).
    final semanticRanked = await _semanticRerank(q, candidates);
    if (semanticRanked.isNotEmpty) {
      return semanticRanked
          .take(topK)
          .map((e) => e.chunk)
          .toList(growable: false);
    }

    // 3) Robust lexical fallback.
    return lexicalRanked
        .where((e) => e.score > 10.0)
        .take(topK)
        .map((e) => e.chunk)
        .toList(growable: false);
  }

  List<({TaxChunk chunk, double score})> _lexicalRank(
    String normalizedQuery,
    List<TaxChunk> allChunks,
  ) {
    final qTokens = _tokenize(normalizedQuery);
    final scored = <({TaxChunk chunk, double score})>[];

    // Calculate document frequency for IDF-like weighting.
    final Map<String, int> docFreq = {};
    for (final token in qTokens) {
      int count = 0;
      for (final chunk in allChunks) {
        if (_normalize(chunk.content).contains(token) ||
            _normalize(chunk.title).contains(token)) {
          count++;
        }
      }
      docFreq[token] = count;
    }

    for (final chunk in allChunks) {
      double score = 0;
      final chunkText = _normalize('${chunk.title} ${chunk.content}');
      final chunkTokens = _tokenize(chunkText);
      final chunkLength = math.max(chunkTokens.length, 1);
      final matchedTokens = <String>{};

      // 1) Strong keyword boosts.
      for (final kw in chunk.keywords) {
        final nkw = _normalize(kw);
        if (nkw.isEmpty) continue;
        if (normalizedQuery.contains(nkw)) score += 15.0;
      }

      // 2) Token overlap with length-normalized TF-IDF style weighting.
      for (final t in qTokens) {
        if (t.length < 3) continue;

        final tf = _countOccurrences(chunkText, t);
        final df = docFreq[t] ?? 1;
        final idf = 1.0 / (df + 1);

        if (tf > 0) matchedTokens.add(t);

        double tokenScore = (tf / math.sqrt(chunkLength)) * idf * 8.0;

        // Title matches are highly relevant.
        if (_normalize(chunk.title).contains(t)) {
          tokenScore *= 2.5;
        }

        score += tokenScore;
      }

      if (matchedTokens.isNotEmpty) {
        final coverage =
            matchedTokens.length /
            math.max(qTokens.where((t) => t.length >= 3).length, 1);
        score += coverage * 5.0;
      }

      if (_normalize(chunk.title).contains(normalizedQuery)) {
        score += 20.0;
      }

      scored.add((chunk: chunk, score: score));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored;
  }

  Future<List<({TaxChunk chunk, double score})>> _semanticRerank(
    String normalizedQuery,
    List<({TaxChunk chunk, double score})> candidates,
  ) async {
    final queryEmbedding = await _embedText(normalizedQuery);
    if (queryEmbedding == null || queryEmbedding.isEmpty) {
      return const [];
    }

    final maxLexicalScore = candidates.fold<double>(
      1.0,
      (maxSoFar, item) => item.score > maxSoFar ? item.score : maxSoFar,
    );

    final reranked = <({TaxChunk chunk, double score})>[];
    for (final candidate in candidates) {
      final chunkEmbedding = await _getChunkEmbedding(candidate.chunk);
      if (chunkEmbedding == null || chunkEmbedding.isEmpty) continue;

      final cosine = _cosineSimilarity(queryEmbedding, chunkEmbedding);
      final semanticScore = (cosine + 1.0) / 2.0; // normalize [-1,1] -> [0,1]
      final lexicalScore = (candidate.score / maxLexicalScore).clamp(0.0, 1.0);

      final blended =
          (_semanticWeight * semanticScore) + (_lexicalWeight * lexicalScore);
      reranked.add((chunk: candidate.chunk, score: blended));
    }

    reranked.sort((a, b) => b.score.compareTo(a.score));

    return _diversifyRankedChunks(
      reranked.where((e) => e.score > 0.2).toList(growable: false),
      maxPerSource: _maxChunksPerSource,
      maxResults: candidates.length,
    );
  }

  void _syncCacheWithKnowledgeBase(List<TaxChunk> chunks) {
    final signature = chunks.map((c) => c.id).join('|');
    if (signature == _kbSignature) return;
    _kbSignature = signature;
    _embeddingCache.clear();
  }

  Future<List<double>?> _getChunkEmbedding(TaxChunk chunk) async {
    final cached = _embeddingCache[chunk.id];
    if (cached != null) return cached;

    final text = '${chunk.title}\n${chunk.content}';
    final embedding = await _embedText(text);
    if (embedding != null && embedding.isNotEmpty) {
      _embeddingCache[chunk.id] = embedding;
    }
    return embedding;
  }

  Future<List<double>?> _embedText(String text) async {
    try {
      final key = dotenv.env['GEMINI_API_KEY'] ?? '';
      if (key.isEmpty) return null;

      _embeddingClient ??= GenerativeModel(model: _embeddingModel, apiKey: key);

      final clipped = text.length > 6000 ? text.substring(0, 6000) : text;
      final response = await _embeddingClient!.embedContent(
        Content.text(clipped),
      );
      return response.embedding.values;
    } catch (e) {
      debugPrint('Embedding error: $e');
      return null;
    }
  }

  double _cosineSimilarity(List<double> a, List<double> b) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    final len = math.min(a.length, b.length);

    double dot = 0;
    double normA = 0;
    double normB = 0;
    for (int i = 0; i < len; i++) {
      dot += a[i] * b[i];
      normA += a[i] * a[i];
      normB += b[i] * b[i];
    }

    if (normA == 0 || normB == 0) return 0.0;
    return dot / (math.sqrt(normA) * math.sqrt(normB));
  }

  String buildSourceCitationNote(
    List<TaxChunk> chunks, {
    int maxSources = _maxCitations,
  }) {
    final unique = _diversifyChunks(
      chunks,
      maxPerSource: 1,
      maxResults: maxSources,
    );

    if (unique.isEmpty) return '';

    final buffer = StringBuffer();
    buffer.writeln('**Sources:**');
    for (int i = 0; i < unique.length; i++) {
      final c = unique[i];
      buffer.writeln('${i + 1}. ${c.title} [${c.id}]');
    }
    return buffer.toString().trim();
  }

  String buildPdfCitationNote(List<TaxChunk> chunks, {int maxSources = 3}) {
    final pdfChunks = chunks.where(_isPdfChunk).toList(growable: false);
    return buildSourceCitationNote(pdfChunks, maxSources: maxSources);
  }

  int _countOccurrences(String text, String token) {
    int count = 0;
    int index = 0;
    while ((index = text.indexOf(token, index)) != -1) {
      count++;
      index += token.length;
    }
    return count;
  }

  String buildContext(List<TaxChunk> chunks) {
    if (chunks.isEmpty) return '';
    final selected = _diversifyChunks(chunks, maxPerSource: 1, maxResults: 8);

    final buffer = StringBuffer();
    buffer.writeln(
      'Use the retrieved notes below to answer the user. Prefer the most specific source. Cite source titles or ids when relevant. If the notes do not contain the answer, say what is missing instead of guessing:\n',
    );
    var usedChars = 0;
    for (final c in selected) {
      final entry = '=== ${c.title} [${c.id}] ===\n${c.content}\n\n';
      if (usedChars > 0 && usedChars + entry.length > _maxContextChars) {
        buffer.writeln('...[context truncated]');
        break;
      }
      usedChars += entry.length;
      buffer.writeln('=== ${c.title} [${c.id}] ===');
      buffer.writeln(c.content);
      buffer.writeln();
    }
    return buffer.toString().trim();
  }

  String fallbackAnswer(String question, List<TaxChunk> chunks) {
    if (chunks.isEmpty) {
      return 'I am **Gemini**, your AI assistant. I couldn\'t find specific details in your uploaded documents, but I can still help you with any general question you have! What would you like to know?';
    }

    final q = _normalize(question);
    final qTokens = _tokenize(q);

    // 1. Detect Intent
    bool isDeadline =
        q.contains('when') ||
        q.contains('date') ||
        q.contains('deadline') ||
        q.contains('last day');
    bool isRate =
        q.contains('rate') ||
        q.contains('percentage') ||
        q.contains('%') ||
        q.contains('how much');
    bool isLimit =
        q.contains('limit') ||
        q.contains('max') ||
        q.contains('deduction') ||
        q.contains('80c');

    final results = <String>[];

    for (final chunk in chunks.take(3)) {
      final sentences = chunk.content.split(RegExp(r'(?<=[.!?])\s+'));
      String? bestMatch;
      double maxScore = -1;

      for (final s in sentences) {
        if (s.trim().isEmpty) continue;
        double score = 0;
        final sTokens = _tokenize(s);

        for (final t in qTokens) {
          if (t.length < 3) continue;
          if (sTokens.contains(t)) score += 1.0;
        }

        // Boost sentences containing numbers if looking for rates/limits
        if ((isRate || isLimit) &&
            RegExp(r'\d+%|\d+\s?lakh|\d+,\d+').hasMatch(s)) {
          score += 1.5;
        }

        // Boost sentences with months/dates if looking for deadlines
        if (isDeadline &&
            RegExp(
              r'january|february|march|april|may|june|july|august|september|october|november|december|deadline|due date',
            ).hasMatch(s.toLowerCase())) {
          score += 1.5;
        }

        if (score > maxScore) {
          maxScore = score;
          bestMatch = s.trim();
        }
      }

      if (bestMatch != null && maxScore > 0) {
        results.add(bestMatch);
      } else {
        results.add(_shorten(chunk.content));
      }
    }

    final uniqueResults = <String>[];
    final seen = <String>{};
    for (final result in results) {
      final normalized = _normalize(result);
      if (normalized.isEmpty || !seen.add(normalized)) continue;
      uniqueResults.add(result);
    }

    final buffer = StringBuffer();
    if (isDeadline)
      buffer.writeln('📅 **Upcoming Deadlines:**');
    else if (isRate)
      buffer.writeln('📈 **Relevant Tax Rates & Limits:**');
    else
      buffer.writeln('💡 **Here\'s what I found:**');

    buffer.writeln();
    buffer.writeln(uniqueResults.join(' '));

    if (q.contains('gst') || q.contains('cgst') || q.contains('sgst')) {
      buffer.writeln('\n\n---');
      buffer.writeln(
        'Try our **GST Calculator** tool in the app to get exact values for your purchases.',
      );
    } else if (isLimit || q.contains('tax') || q.contains('slab')) {
      buffer.writeln('\n\n---');
      buffer.writeln(
        'Check out the **Tax Regime Comparator** to see which regime works best for you.',
      );
    }

    return buffer.toString().trim();
  }

  String _normalize(String s) => s.toLowerCase().trim();

  bool _isPdfChunk(TaxChunk chunk) => chunk.id.startsWith('pdf_');

  String _sourceKey(TaxChunk chunk) {
    final title = chunk.title.toLowerCase().trim();
    final partIndex = title.lastIndexOf(' (part ');
    if (partIndex > 0) {
      return title.substring(0, partIndex).trim();
    }
    return chunk.id.startsWith('pdf_')
        ? chunk.id.split('_').take(2).join('_')
        : chunk.id;
  }

  List<({TaxChunk chunk, double score})> _diversifyRankedChunks(
    List<({TaxChunk chunk, double score})> ranked, {
    required int maxPerSource,
    required int maxResults,
  }) {
    if (ranked.isEmpty) return const [];

    final perSourceCounts = <String, int>{};
    final selected = <({TaxChunk chunk, double score})>[];

    for (final item in ranked) {
      final sourceKey = _sourceKey(item.chunk);
      final count = perSourceCounts[sourceKey] ?? 0;
      if (count >= maxPerSource) continue;

      perSourceCounts[sourceKey] = count + 1;
      selected.add(item);
      if (selected.length >= maxResults) break;
    }

    return selected;
  }

  List<TaxChunk> _diversifyChunks(
    List<TaxChunk> chunks, {
    required int maxPerSource,
    required int maxResults,
  }) {
    if (chunks.isEmpty) return const [];

    final perSourceCounts = <String, int>{};
    final selected = <TaxChunk>[];

    for (final chunk in chunks) {
      final sourceKey = _sourceKey(chunk);
      final count = perSourceCounts[sourceKey] ?? 0;
      if (count >= maxPerSource) continue;

      perSourceCounts[sourceKey] = count + 1;
      selected.add(chunk);
      if (selected.length >= maxResults) break;
    }

    return selected;
  }

  List<String> _tokenize(String s) {
    final norm = _normalize(s);
    return norm
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.isNotEmpty)
        .toList(growable: false);
  }

  String _shorten(String s) {
    final clean = s.replaceAll('\n', ' ').trim();
    if (clean.length <= 180) return clean;
    return clean.substring(0, 177).trimRight() + '...';
  }
}
