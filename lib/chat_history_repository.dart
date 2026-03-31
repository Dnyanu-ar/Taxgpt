import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class ChatHistoryRepository {
  static const _keyPrefix = 'tax_chat_history_v1_';
  static const int _maxMessages = 120;

  static String _storageKey({required String userId}) => '$_keyPrefix$userId';

  static Future<List<Map<String, dynamic>>> loadMessages({
    required String userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey(userId: userId));
    if (raw == null || raw.trim().isEmpty) return [];

    try {
      final decoded = raw.isNotEmpty ? (jsonDecode(raw) as List<dynamic>) : [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .toList(growable: false)
          .take(_maxMessages)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveMessages({
    required String userId,
    required List<Map<String, dynamic>> messages,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = messages
        .take(messages.length > _maxMessages ? _maxMessages : messages.length)
        .toList(growable: false);
    await prefs.setString(
      _storageKey(userId: userId),
      jsonEncode(trimmed),
    );
  }

  static Future<void> clear({
    required String userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey(userId: userId));
  }
}

