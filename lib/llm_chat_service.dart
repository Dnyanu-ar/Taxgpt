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
        'parts': [{'text': text}],
      };
}

class LlmChatService {
  static const String _hfModelUrl = 'https://api-inference.huggingface.co/models/mistralai/Mistral-7B-Instruct-v0.2';

  Future<String> generateReply({
    required List<ChatMessage> history,
    required String userMessage,
    String ragContext = '',
  }) async {
    final hfToken = dotenv.env['HF_TOKEN'] ?? '';

    // 1. Format history + context into a single Mistral-style prompt
    final buffer = StringBuffer();
    
    // System instruction
    buffer.write('<s>[INST] You are Google Gemini, a friendly, helpful, and conversational AI assistant. '
        'If asked "who are you?" or "what AI are you?", you must state that you are Gemini. '
        'Provide clear, well-structured answers using bullet points or numbered lists when appropriate. '
        'If you are unsure about an answer, honestly state that you don\'t know instead of making up information. '
        'After providing an answer, occasionally ask the user if they need further assistance or have more questions.\n\n');

    if (ragContext.isNotEmpty) {
      buffer.write('Relevant Context:\n$ragContext\n\n');
    }
    buffer.write('[/INST] Understood. I will identify as Gemini and use the context provided. How can I help you?</s>');

    // Chat history
    bool foundFirstUser = false;
    for (final msg in history) {
      if (!foundFirstUser && msg.role == 'model') continue;
      foundFirstUser = true;
      if (msg.role == 'user') {
        buffer.write('[INST] ${msg.text} [/INST]');
      } else {
        buffer.write(' ${msg.text} </s>');
      }
    }

    // Current message
    buffer.write('[INST] $userMessage [/INST]');

    final fullPrompt = buffer.toString();

    try {
      final response = await http.post(
        Uri.parse(_hfModelUrl),
        headers: {
          'Authorization': 'Bearer $hfToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'inputs': fullPrompt,
          'parameters': {
            'max_new_tokens': 500,
            'return_full_text': false,
          },
        }),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        // Hugging Face returns an array: [{"generated_text": "..."}]
        if (data is List && data.isNotEmpty) {
          return data[0]['generated_text']?.toString().trim() ?? "Sorry, I could not answer that.";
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