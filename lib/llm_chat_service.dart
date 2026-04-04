import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

class ChatMessage {
  final String role;
  final String text;
  const ChatMessage({required this.role, required this.text});

  Map<String, dynamic> toGeminiContent() => {
    'role': role,
    'parts': [
      {'text': text},
    ],
  };
}

class LlmChatService {
  static const String _hfModelUrl =
      'https://api-inference.huggingface.co/models/mistralai/Mistral-7B-Instruct-v0.2';
  static const int _historyTurnLimit = 6;

  Future<String> generateReply({
    required List<ChatMessage> history,
    required String userMessage,
    String ragContext = '',
  }) async {
    final hfToken = dotenv.env['HF_TOKEN'] ?? '';

    final buffer = StringBuffer();
    final recentHistory = history.length > _historyTurnLimit
        ? history.sublist(history.length - _historyTurnLimit)
        : history;

    buffer.write('<s>[INST]');
    buffer.write(
      'You are TaxGPT, a precise tax assistant. Follow these rules: '
      'prefer the retrieved context over general knowledge, cite the source titles when useful, '
      'say clearly when the context is insufficient, and do not invent facts. '
      'Keep answers concise but complete.\n\n',
    );

    if (ragContext.isNotEmpty) {
      buffer.write('Retrieved context:\n$ragContext\n\n');
    }

    if (recentHistory.isNotEmpty) {
      buffer.write('Conversation so far:\n');
      for (final msg in recentHistory) {
        final roleLabel = msg.role == 'user' ? 'User' : 'Assistant';
        buffer.write('$roleLabel: ${msg.text}\n');
      }
      buffer.write('\n');
    }

    buffer.write(
      'Answer the user\'s latest question using the retrieved context when relevant.\n\n',
    );
    buffer.write('User: $userMessage [/INST]');

    final fullPrompt = buffer.toString();

    try {
      final response = await http
          .post(
            Uri.parse(_hfModelUrl),
            headers: {
              'Authorization': 'Bearer $hfToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'inputs': fullPrompt,
              'parameters': {'max_new_tokens': 500, 'return_full_text': false},
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        // Hugging Face returns an array: [{"generated_text": "..."}]
        if (data is List && data.isNotEmpty) {
          return data[0]['generated_text']?.toString().trim() ??
              "Sorry, I could not answer that.";
        }
        return "Sorry, I could not answer that.";
      } else if (response.statusCode == 503) {
        // Model is loading
        return "The AI model is currently warming up. Please try again in a few seconds.";
      } else {
        debugPrint('HF Error: ${response.statusCode} - ${response.body}');
        return _offlineAnswer(userMessage);
      }
    } catch (e) {
      debugPrint('Connection Exception: $e');
      return _offlineAnswer(userMessage);
    }
  }

  String _offlineAnswer(String question) {
    return "I'm having trouble connecting to the AI. Please check your internet and try again.";
  }
}
