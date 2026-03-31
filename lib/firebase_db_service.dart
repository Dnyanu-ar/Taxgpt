import 'package:cloud_firestore/cloud_firestore.dart';

class FirebaseDBService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Saves the user's email and PIN to Firestore
  static Future<void> saveUserCredentials(String email, String pin) async {
    if (email.isEmpty) return;

    try {
      await _db.collection('users').doc(email.trim().toLowerCase()).set({
        'email': email.trim().toLowerCase(),
        'securePin': pin, 
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      
      print("✅ Credentials saved to Firebase!");
    } catch (e) {
      print("❌ Error saving to Firebase: $e");
    }
  }
}