import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/document_model.dart';

class FirestoreService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  String get _uid => _auth.currentUser!.uid;

  // ─── Save Document Metadata ────────────────────────────────
  Future<String> saveDocument({
    required String fileName,
    required String downloadUrl,
    required String fileType,
    required int fileSize,
    String extractedText = '',
  }) async {
    final docRef = await _firestore
        .collection('users')
        .doc(_uid)
        .collection('documents')
        .add({
      'fileName': fileName,
      'downloadUrl': downloadUrl,
      'fileType': fileType,
      'fileSize': fileSize,
      'uid': _uid,
      'extractedText': extractedText,
      'uploadedAt': DateTime.now().toIso8601String(),
    });
    return docRef.id;
  }

  // ─── Get ONLY Current User's Documents ────────────────────
  Stream<List<DocumentModel>> getUserDocuments() {
    return _firestore
        .collection('users')
        .doc(_uid)
        .collection('documents')
        .orderBy('uploadedAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => DocumentModel.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  // ─── Delete a Document Record ──────────────────────────────
  Future<void> deleteDocument(String docId) async {
    await _firestore
        .collection('users')
        .doc(_uid)
        .collection('documents')
        .doc(docId)
        .delete();
  }

  // ─── Get User Profile ──────────────────────────────────────
  Future<Map<String, dynamic>?> getUserProfile() async {
    final doc = await _firestore.collection('users').doc(_uid).get();
    return doc.data();
  }

  // ─── Save / Update User Profile ✅ NEW ─────────────────────
  Future<void> saveUserToFirestore(Map<String, dynamic> userData) async {
    await _firestore
        .collection('users')
        .doc(_uid)
        .set(userData, SetOptions(merge: true));
    // merge: true → only updates provided fields, won't delete existing ones
  }
}
