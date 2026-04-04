import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ChatHistoryRepository {
  static const _keyPrefix = 'tax_chat_history_v1_';
  static const int _maxMessages = 120;
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static String _storageKey({required String userId}) => '$_keyPrefix$userId';

  static Future<List<Map<String, dynamic>>> loadMessages({
    required String userId,
  }) async {
    if (userId.trim().isEmpty || userId == 'guest') return [];

    try {
      final doc = await _db
          .collection('chat_histories')
          .doc(userId)
          .get()
          .timeout(const Duration(seconds: 5));
      if (doc.exists) {
        final data = doc.data();
        final rawMessages = data?['messages'];
        if (rawMessages is List) {
          return rawMessages
              .whereType<Map<String, dynamic>>()
              .toList(growable: false)
              .take(_maxMessages)
              .toList();
        }
      }
    } catch (_) {
      // Fall through to the legacy local cache.
    }

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey(userId: userId));
    if (raw == null || raw.trim().isEmpty) return [];

    try {
      final decoded = raw.isNotEmpty ? (jsonDecode(raw) as List<dynamic>) : [];
      final messages = decoded
          .whereType<Map<String, dynamic>>()
          .toList(growable: false)
          .take(_maxMessages)
          .toList();

      await saveMessages(userId: userId, messages: messages);
      return messages;
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveMessages({
    required String userId,
    required List<Map<String, dynamic>> messages,
  }) async {
    final trimmed = messages
        .take(messages.length > _maxMessages ? _maxMessages : messages.length)
        .toList(growable: false);

    if (userId.trim().isEmpty || userId == 'guest') {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey(userId: userId), jsonEncode(trimmed));
      return;
    }

    await _db.collection('chat_histories').doc(userId).set({
      'userId': userId,
      'messages': trimmed,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Future<void> clear({required String userId}) async {
    if (userId.trim().isEmpty || userId == 'guest') return;
    await _db.collection('chat_histories').doc(userId).delete();
  }
}
