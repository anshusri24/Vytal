import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'medical_ai_service.dart';

class HealthReportService {
  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  String get _uid => _auth.currentUser!.uid;

  // ─── Save correction result ───────────────────────────────────────────────
  Future<void> saveCorrection({
    required String documentId,
    required MedicalCorrectionResult result,
  }) async {
    await _db
        .collection('users')
        .doc(_uid)
        .collection('documents')
        .doc(documentId)
        .collection('corrections')
        .doc('latest')
        .set(result.toMap(), SetOptions(merge: true));

    await _db
        .collection('users')
        .doc(_uid)
        .collection('documents')
        .doc(documentId)
        .set({
      'has_correction': true,
      'document_type': result.documentType,
      'corrected_text': result.correctedText,
      'total_corrections': result.metadata['total_corrections'] ?? 0,
      'corrected_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  // ─── Save health analysis ─────────────────────────────────────────────────
  Future<void> saveAnalysis({
    required String documentId,
    required HealthAnalysisResult result,
  }) async {
    final data = result.toMap();

    // Save under the document
    await _db
        .collection('users')
        .doc(_uid)
        .collection('documents')
        .doc(documentId)
        .collection('analyses')
        .doc('latest')
        .set(data, SetOptions(merge: true));

    // ✅ FIX: Use .set() with documentId instead of .add()
    // .add() was creating a NEW duplicate record every single time
    // Now each document has exactly ONE health record, updates on re-analysis
    await _db
        .collection('users')
        .doc(_uid)
        .collection('health_records')
        .doc(documentId) // ← KEY FIX: use documentId as the record ID
        .set({
      ...data,
      'document_id': documentId,
      'recorded_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    // Update the document summary
    await _db
        .collection('users')
        .doc(_uid)
        .collection('documents')
        .doc(documentId)
        .set({
      'has_analysis': true,
      'overall_status': result.overallStatus,
      'overall_score': result.overallScore,
      'urgency': result.urgency,
      'analysed_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  // ─── Get all health records chronologically ───────────────────────────────
  Future<List<Map<String, dynamic>>> getAllRecordsChronological() async {
    final snap = await _db
        .collection('users')
        .doc(_uid)
        .collection('health_records')
        .orderBy('recorded_at', descending: false)
        .get();

    return snap.docs.map((d) {
      final data = d.data();
      data['id'] = d.id;
      return data;
    }).toList();
  }

  // ─── Get analysis for a document ─────────────────────────────────────────
  Future<Map<String, dynamic>?> getAnalysis(String documentId) async {
    final snap = await _db
        .collection('users')
        .doc(_uid)
        .collection('documents')
        .doc(documentId)
        .collection('analyses')
        .doc('latest')
        .get();
    return snap.exists ? snap.data() : null;
  }

  // ─── Get correction for a document ───────────────────────────────────────
  Future<Map<String, dynamic>?> getCorrection(String documentId) async {
    final snap = await _db
        .collection('users')
        .doc(_uid)
        .collection('documents')
        .doc(documentId)
        .collection('corrections')
        .doc('latest')
        .get();
    return snap.exists ? snap.data() : null;
  }
}
