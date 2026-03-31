import 'tax_knowledge_base.dart';

class TaxRagService {
  /// Very lightweight "retrieval" based on keyword/token overlap and frequency.
  Future<List<TaxChunk>> retrieve(String query, {int topK = 6}) async {
    final q = _normalize(query);
    if (q.isEmpty) return const [];

    final qTokens = _tokenize(q);
    final scored = <({TaxChunk chunk, double score})>[];

    // Calculate document frequency for "IDF" like weight (simplified)
    final allChunks = TaxKnowledgeBase.chunks;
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

      // 1. Keyword hit scoring (High priority)
      for (final kw in chunk.keywords) {
        final nkw = _normalize(kw);
        if (nkw.isEmpty) continue;
        if (q.contains(nkw)) score += 15.0; // Boosted keywords
      }

      // 2. Token overlap with weighting
      final chunkText = _normalize('${chunk.title} ${chunk.content}');
      for (final t in qTokens) {
        if (t.length < 3) continue;

        // Simplified TF-IDF:
        // Term frequency (how many times it appears in this chunk)
        final tf = _countOccurrences(chunkText, t);
        // Inverse document frequency (rare words are worth more)
        final df = docFreq[t] ?? 1;
        final idf = 1.0 / (df + 1);

        double tokenScore = tf * idf * 5.0;

        // Title bonus
        if (_normalize(chunk.title).contains(t)) {
          tokenScore *= 2.5;
        }

        score += tokenScore;
      }

      scored.add((chunk: chunk, score: score));
    }

    scored.sort((a, b) => b.score.compareTo(a.score));

    // 3. Strict filtering: If no chunk has a decent score, return an empty list
    // This prevents generic "fallback" answers when the query doesn't match anything.
    final filtered = scored
        .where((e) => e.score > 10.0)
        .take(topK)
        .map((e) => e.chunk)
        .toList();

    return filtered;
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
    final buffer = StringBuffer();
    buffer.writeln(
      'Use the following notes to answer the user. If a note is not enough, say what you need:\n',
    );
    for (final c in chunks) {
      buffer.writeln('=== ${c.title} ===');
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
    final sources = <String>{};

    for (final chunk in chunks.take(3)) {
      sources.add(chunk.title);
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
        results.add('- **${chunk.title}**: $bestMatch');
      } else {
        results.add('- **${chunk.title}**: ${_shorten(chunk.content)}');
      }
    }

    final buffer = StringBuffer();
    if (isDeadline)
      buffer.writeln('📅 **Upcoming Deadlines:**');
    else if (isRate)
      buffer.writeln('📈 **Relevant Tax Rates & Limits:**');
    else
      buffer.writeln('💡 **Here\'s what I found:**');

    buffer.writeln();
    buffer.writeln(results.join('\n\n'));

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

    buffer.writeln('\n\n📚 **Sources:** ${sources.join(", ")}');

    return buffer.toString().trim();
  }

  String _normalize(String s) => s.toLowerCase().trim();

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
