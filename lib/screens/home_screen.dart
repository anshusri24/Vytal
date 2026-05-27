import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme/app_theme.dart';
//import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/storage_service.dart';
import 'package:vytal/services/ocr_service.dart';
import '../models/document_model.dart';
import '../services/health_report_service.dart';
//import 'login_screen.dart';
import 'extracted_text_screen.dart';
import 'document_preview_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  //final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();
  final StorageService _storageService = StorageService();
  final OcrService _ocrService = OcrService();
  final HealthReportService _reportService = HealthReportService();

  bool _isUploading = false;
  String _userName = '';

  bool _analysisLoading = false;
  List<Map<String, dynamic>> _allRecords = [];

  @override
  void initState() {
    super.initState();
    _loadUserName();
    _loadAnalysis();
  }

  @override
  void dispose() {
    _ocrService.dispose();
    super.dispose();
  }

  void _loadUserName() async {
    final profile = await _firestoreService.getUserProfile();
    if (mounted) {
      setState(() {
        _userName = profile?['name'] ??
            FirebaseAuth.instance.currentUser?.displayName ??
            'User';
      });
    }
  }

  Future<void> _loadAnalysis() async {
    if (_analysisLoading) return;
    setState(() => _analysisLoading = true);
    try {
      final records = await _reportService.getAllRecordsChronological();
      if (mounted) {
        setState(() {
          _allRecords = records;
          _analysisLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _analysisLoading = false);
    }
  }

  Future<void> _clearDuplicateRecords() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Clear Old Data',
            style: GoogleFonts.nunito(fontWeight: FontWeight.w700)),
        content: Text(
          'This will delete all old health records and analyses so you can re-analyse fresh. Your documents will NOT be deleted.\n\nContinue?',
          style: GoogleFonts.nunito(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel',
                style: GoogleFonts.nunito(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10))),
            child: Text('Clear',
                style: GoogleFonts.nunito(
                    color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      final db = FirebaseFirestore.instance;
      final records = await db
          .collection('users')
          .doc(uid)
          .collection('health_records')
          .get();
      for (final doc in records.docs) {
        await doc.reference.delete();
      }
      final docs =
          await db.collection('users').doc(uid).collection('documents').get();
      for (final doc in docs.docs) {
        await db
            .collection('users')
            .doc(uid)
            .collection('documents')
            .doc(doc.id)
            .collection('analyses')
            .doc('latest')
            .delete();
      }
      if (mounted) {
        setState(() => _allRecords = []);
        _showSnack('✅ Old data cleared! Now re-analyse your reports.');
      }
    } catch (e) {
      _showSnack('Error clearing data: $e', isError: true);
    }
  }

  Future<void> _uploadDocument() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      final Uint8List? bytes = file.bytes;
      if (bytes == null) {
        _showSnack('Could not read file.', isError: true);
        return;
      }
      setState(() => _isUploading = true);
      _showSnack('Processing...');
      final ext = file.extension?.toLowerCase() ?? 'jpg';
      final results = await Future.wait([
        _ocrService.extractTextFromBytes(bytes),
        _storageService.uploadDocumentBytes(
          fileBytes: bytes,
          fileName: '${DateTime.now().millisecondsSinceEpoch}_${file.name}',
          contentType: _getContentType(ext),
        ),
      ]);
      final extractedText = results[0];
      final downloadUrl = results[1];
      final docId = await _firestoreService.saveDocument(
        fileName: file.name,
        downloadUrl: downloadUrl,
        fileType: ext.toUpperCase(),
        fileSize: bytes.length,
        extractedText: extractedText,
      );
      setState(() => _isUploading = false);
      if (!mounted) return;
      await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DocumentPreviewScreen(
              imageBytes: bytes,
              extractedText: extractedText,
              fileName: file.name,
              documentId: docId,
            ),
          ));
      _loadAnalysis();
    } catch (e) {
      _showSnack('Upload failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _scanDocument() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: AppColors.textMuted.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 20),
            Text('Scan Document',
                style: GoogleFonts.nunito(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary)),
            const SizedBox(height: 20),
            _scanOption(ctx, Icons.camera_alt_outlined, AppColors.primary,
                'Take Photo', 'Use camera to scan document', 'camera'),
            const SizedBox(height: 12),
            _scanOption(
                ctx,
                Icons.photo_library_outlined,
                AppColors.success,
                'Choose from Gallery',
                'Pick existing image from gallery',
                'gallery'),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
    if (choice == null) return;
    try {
      final ImagePicker picker = ImagePicker();
      XFile? pickedFile;
      if (choice == 'camera') {
        pickedFile = await picker.pickImage(
            source: ImageSource.camera,
            imageQuality: 90,
            preferredCameraDevice: CameraDevice.rear);
      } else {
        pickedFile = await picker.pickImage(
            source: ImageSource.gallery, imageQuality: 90);
      }
      if (pickedFile == null) return;
      setState(() => _isUploading = true);
      _showSnack('Processing...');
      final bytes = await pickedFile.readAsBytes();
      final fileName = '${DateTime.now().millisecondsSinceEpoch}_scan.jpg';
      final results = await Future.wait([
        _ocrService.extractTextFromBytes(bytes),
        _storageService.uploadDocumentBytes(
            fileBytes: bytes, fileName: fileName, contentType: 'image/jpeg'),
      ]);
      final extractedText = results[0];
      final downloadUrl = results[1];
      final docId = await _firestoreService.saveDocument(
        fileName: fileName,
        downloadUrl: downloadUrl,
        fileType: 'JPG',
        fileSize: bytes.length,
        extractedText: extractedText,
      );
      setState(() => _isUploading = false);
      if (!mounted) return;
      await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DocumentPreviewScreen(
              imageBytes: bytes,
              extractedText: extractedText,
              fileName: fileName,
              documentId: docId,
            ),
          ));
      _loadAnalysis();
    } catch (e) {
      _showSnack('Scan failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _deleteDocument(DocumentModel doc) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('Delete Document',
            style: GoogleFonts.nunito(fontWeight: FontWeight.w700)),
        content: Text('Delete "${doc.fileName}"? This cannot be undone.',
            style: GoogleFonts.nunito(fontSize: 14)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel',
                style: GoogleFonts.nunito(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10))),
            child: Text('Delete',
                style: GoogleFonts.nunito(
                    color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await _firestoreService.deleteDocument(doc.id);
      _showSnack('Document deleted.');
    } catch (e) {
      _showSnack('Delete failed: $e', isError: true);
    }
  }

  void _viewExtractedText(DocumentModel doc) {
    Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ExtractedTextScreen(
            fileName: doc.fileName,
            extractedText: doc.extractedText,
            documentId: doc.id,
          ),
        ));
  }

  Future<void> _openDocument(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _showSnack('Could not open document', isError: true);
    }
  }

  // ✅ _signOut removed — sign out is handled in ProfileScreen

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content:
          Text(msg, style: GoogleFonts.nunito(fontWeight: FontWeight.w600)),
      backgroundColor: isError ? AppColors.error : AppColors.success,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(12),
    ));
  }

  String _getContentType(String ext) {
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      default:
        return 'application/octet-stream';
    }
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inDays == 0) return 'Today';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${date.day}/${date.month}/${date.year}';
  }

  void _openAllDocuments(List<DocumentModel> docs) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AllDocumentsScreen(
          docs: docs,
          onOpen: _openDocument,
          onViewText: _viewExtractedText,
          onDelete: _deleteDocument,
          formatDate: _formatDate,
        ),
      ),
    );
  }

  void _openProfile() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
    _loadUserName();
  }

  // ── BUILD ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          // ── AppBar ────────────────────────────────────────────────────────
          SliverAppBar(
            floating: true,
            snap: true,
            backgroundColor: AppColors.primaryDark,
            elevation: 0,
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.monitor_heart_outlined,
                      color: Colors.white, size: 18),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Vytal',
                        style: GoogleFonts.nunito(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: -0.3)),
                    Text('A Medical Record Vault',
                        style: GoogleFonts.nunito(
                            fontSize: 10,
                            color: Colors.white.withValues(alpha: 0.65),
                            fontWeight: FontWeight.w500)),
                  ],
                ),
              ],
            ),
            actions: [
              if (_userName.isNotEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text('Hi, $_userName',
                        style: GoogleFonts.nunito(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.85),
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              IconButton(
                icon: const Icon(Icons.cleaning_services,
                    color: Colors.orangeAccent, size: 20),
                tooltip: 'Clear duplicate records',
                onPressed: _clearDuplicateRecords,
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: GestureDetector(
                  onTap: _openProfile,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.4), width: 2),
                    ),
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: AppColors.accent,
                      child: Text(
                        _userName.isNotEmpty ? _userName[0].toUpperCase() : 'U',
                        style: GoogleFonts.nunito(
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            fontSize: 13),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          // ── Body ──────────────────────────────────────────────────────────
          SliverToBoxAdapter(
            child: StreamBuilder<List<DocumentModel>>(
              stream: _firestoreService.getUserDocuments(),
              builder: (context, snapshot) {
                final docs = snapshot.data ?? [];
                final isLoadingDocs =
                    snapshot.connectionState == ConnectionState.waiting;
                final recentDocs = docs.take(3).toList();

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Hero header ───────────────────────────────────────
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.primaryDark,
                            AppColors.primaryLight
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.only(
                          bottomLeft: Radius.circular(28),
                          bottomRight: Radius.circular(28),
                        ),
                      ),
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                      child: Column(
                        children: [
                          Text('My Health Records',
                              style: GoogleFonts.nunito(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white)),
                          const SizedBox(height: 4),
                          Text('Scan or upload your medical reports',
                              style: GoogleFonts.nunito(
                                  fontSize: 13,
                                  color: Colors.white.withValues(alpha: 0.7))),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Expanded(
                                child: _heroButton(
                                  icon: _isUploading
                                      ? null
                                      : Icons.upload_file_outlined,
                                  label: _isUploading
                                      ? 'Processing...'
                                      : 'Upload Document',
                                  isPrimary: true,
                                  isLoading: _isUploading,
                                  onTap: _isUploading ? null : _uploadDocument,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _heroButton(
                                  icon: Icons.document_scanner_outlined,
                                  label: 'Scan Document',
                                  isPrimary: false,
                                  isLoading: false,
                                  onTap: _isUploading ? null : _scanDocument,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // ── Summary cards ─────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          _summaryCard('${docs.length}', 'Reports',
                              AppColors.primary, Icons.description_outlined),
                          const SizedBox(width: 12),
                          _summaryCard(
                            _allRecords.isEmpty
                                ? '--'
                                : '${_allRecords.map((r) => (r['overall_score'] as num?)?.toInt() ?? 0).reduce((a, b) => a + b) ~/ _allRecords.length}',
                            'Avg Score',
                            AppColors.success,
                            Icons.favorite_outline_rounded,
                          ),
                          const SizedBox(width: 12),
                          _summaryCard(
                            _allRecords.isEmpty
                                ? '--'
                                : '${((_allRecords.last['overall_score'] as num?)?.toInt() ?? 0)}',
                            'Latest',
                            AppColors.warning,
                            Icons.monitor_heart_outlined,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // ── Analysis ──────────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _AnalysisSection(
                        records: _allRecords,
                        isLoading: _analysisLoading,
                        onRefresh: _loadAnalysis,
                        docCount: docs.length,
                      ),
                    ),

                    const SizedBox(height: 20),

                    // ── Documents header ──────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Recent Documents',
                              style: GoogleFonts.nunito(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary)),
                          if (docs.isNotEmpty)
                            TextButton(
                              onPressed: () => _openAllDocuments(docs),
                              child: Text('View all (${docs.length})',
                                  style: GoogleFonts.nunito(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13)),
                            ),
                        ],
                      ),
                    ),

                    // ── Document list ─────────────────────────────────────
                    if (isLoadingDocs)
                      const Padding(
                        padding: EdgeInsets.all(40),
                        child: Center(
                            child: CircularProgressIndicator(
                                color: AppColors.primary)),
                      )
                    else if (snapshot.hasError)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(
                            child: Text('Error: ${snapshot.error}',
                                style: GoogleFonts.nunito(
                                    color: AppColors.error))),
                      )
                    else if (docs.isEmpty)
                      _emptyState()
                    else ...[
                      ...recentDocs.map((doc) => Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                            child: _DocumentTile(
                              doc: doc,
                              onOpen: () => _openDocument(doc.downloadUrl),
                              onViewText: doc.extractedText.trim().isNotEmpty
                                  ? () => _viewExtractedText(doc)
                                  : null,
                              onDelete: () => _deleteDocument(doc),
                              formatDate: _formatDate,
                            ),
                          )),
                      if (docs.length > 3)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: GestureDetector(
                            onTap: () => _openAllDocuments(docs),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              decoration: BoxDecoration(
                                color:
                                    AppColors.primary.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                    color: AppColors.primary
                                        .withValues(alpha: 0.25)),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    'See all ${docs.length} documents',
                                    style: GoogleFonts.nunito(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Icon(Icons.arrow_forward_rounded,
                                      size: 16, color: AppColors.primary),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],

                    const SizedBox(height: 80),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroButton({
    required IconData? icon,
    required String label,
    required bool isPrimary,
    required bool isLoading,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
        decoration: BoxDecoration(
          color:
              isPrimary ? Colors.white : Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: isPrimary
              ? null
              : Border.all(color: Colors.white.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: isPrimary ? AppColors.primary : Colors.white,
                ),
              )
            else
              Icon(icon,
                  size: 18,
                  color: isPrimary ? AppColors.primary : Colors.white),
            const SizedBox(width: 8),
            Flexible(
              child: Text(label,
                  style: GoogleFonts.nunito(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isPrimary ? AppColors.primary : Colors.white,
                  ),
                  overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryCard(String value, String label, Color color, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.10),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(height: 10),
            Text(value,
                style: GoogleFonts.nunito(
                    fontSize: 22, fontWeight: FontWeight.w800, color: color)),
            Text(label,
                style: GoogleFonts.nunito(
                    fontSize: 11,
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _emptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Center(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: const BoxDecoration(
                color: AppColors.surfaceVariant,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.folder_open_outlined,
                  size: 48, color: AppColors.textMuted),
            ),
            const SizedBox(height: 16),
            Text('No documents yet',
                style: GoogleFonts.nunito(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            Text('Upload or scan your first medical\ndocument to get started',
                textAlign: TextAlign.center,
                style: GoogleFonts.nunito(
                    color: AppColors.textMuted, fontSize: 13, height: 1.5)),
          ],
        ),
      ),
    );
  }

  Widget _scanOption(BuildContext ctx, IconData icon, Color color, String title,
      String subtitle, String value) {
    return GestureDetector(
      onTap: () => Navigator.pop(ctx, value),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.surfaceVariant),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: GoogleFonts.nunito(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: AppColors.textPrimary)),
                  Text(subtitle,
                      style: GoogleFonts.nunito(
                          fontSize: 12, color: AppColors.textSecondary)),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded,
                size: 14, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
//  ALL DOCUMENTS SCREEN
// ════════════════════════════════════════════════════════════════════════════
class AllDocumentsScreen extends StatelessWidget {
  final List<DocumentModel> docs;
  final Future<void> Function(String url) onOpen;
  final void Function(DocumentModel doc) onViewText;
  final Future<void> Function(DocumentModel doc) onDelete;
  final String Function(DateTime) formatDate;

  const AllDocumentsScreen({
    super.key,
    required this.docs,
    required this.onOpen,
    required this.onViewText,
    required this.onDelete,
    required this.formatDate,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryDark,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('All Documents',
                style: GoogleFonts.nunito(
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    fontSize: 17)),
            Text('${docs.length} file${docs.length == 1 ? '' : 's'}',
                style: GoogleFonts.nunito(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.65),
                    fontWeight: FontWeight.w500)),
          ],
        ),
      ),
      body: docs.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: const BoxDecoration(
                      color: AppColors.surfaceVariant,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.folder_open_outlined,
                        size: 48, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 16),
                  Text('No documents yet',
                      style: GoogleFonts.nunito(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary)),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              itemCount: docs.length,
              itemBuilder: (context, index) {
                final doc = docs[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _DocumentTile(
                    doc: doc,
                    onOpen: () => onOpen(doc.downloadUrl),
                    onViewText: doc.extractedText.trim().isNotEmpty
                        ? () => onViewText(doc)
                        : null,
                    onDelete: () => onDelete(doc),
                    formatDate: formatDate,
                  ),
                );
              },
            ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
//  ANALYSIS SECTION
// ════════════════════════════════════════════════════════════════════════════
class _AnalysisSection extends StatelessWidget {
  final List<Map<String, dynamic>> records;
  final bool isLoading;
  final VoidCallback onRefresh;
  final int docCount;

  const _AnalysisSection({
    required this.records,
    required this.isLoading,
    required this.onRefresh,
    required this.docCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.07),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.primaryDark, AppColors.primaryLight],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.analytics_outlined,
                    color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Text('Overall Health Analysis',
                    style: GoogleFonts.nunito(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
                const Spacer(),
                GestureDetector(
                  onTap: onRefresh,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.refresh_rounded,
                            size: 13,
                            color: Colors.white.withValues(alpha: 0.9)),
                        const SizedBox(width: 4),
                        Text('Refresh',
                            style: GoogleFonts.nunito(
                                fontSize: 11,
                                color: Colors.white.withValues(alpha: 0.9),
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (isLoading)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: Column(children: [
                  const CircularProgressIndicator(color: AppColors.primary),
                  const SizedBox(height: 12),
                  Text('Loading your health analysis…',
                      style: GoogleFonts.nunito(
                          color: AppColors.textMuted, fontSize: 13)),
                ]),
              ),
            )
          else if (records.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: Column(children: [
                  Icon(Icons.bar_chart_rounded,
                      size: 48,
                      color: AppColors.textMuted.withValues(alpha: 0.4)),
                  const SizedBox(height: 10),
                  Text(
                    docCount == 0
                        ? 'Upload a document and analyse it\nto see your health trends'
                        : 'Analyse your documents to see\nhealth trends here',
                    style: GoogleFonts.nunito(
                        color: AppColors.textMuted, fontSize: 13, height: 1.5),
                    textAlign: TextAlign.center,
                  ),
                ]),
              ),
            )
          else
            _buildContent(),
        ],
      ),
    );
  }

  Widget _buildContent() {
    final scores =
        records.map((r) => (r['overall_score'] as num?)?.toInt() ?? 0).toList();
    final avgScore =
        scores.isEmpty ? 0 : scores.reduce((a, b) => a + b) ~/ scores.length;
    final latestRecord = records.last;
    final latestStatus = latestRecord['overall_status'] as String? ?? 'normal';
    final latestScore = (latestRecord['overall_score'] as num?)?.toInt() ?? 0;

    final typeCounts = <String, int>{};
    for (final r in records) {
      final t = (r['document_type'] as String? ?? 'other').replaceAll('_', ' ');
      typeCounts[t] = (typeCounts[t] ?? 0) + 1;
    }

    Color statusColor = AppColors.success;
    if (latestStatus == 'attention_needed') statusColor = AppColors.warning;
    if (latestStatus == 'critical') statusColor = AppColors.error;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            _statPill('${records.length}', 'Reports', AppColors.primary),
            const SizedBox(width: 8),
            _statPill('$avgScore/100', 'Avg Score', AppColors.success),
            const SizedBox(width: 8),
            _statPill('$latestScore/100', 'Latest', statusColor),
          ]),
          const SizedBox(height: 16),
          Text('Health Scores Over Time',
              style: GoogleFonts.nunito(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                  letterSpacing: 0.2)),
          const SizedBox(height: 10),
          _ScoreLineChart(records: records),
          const SizedBox(height: 16),
          if (typeCounts.isNotEmpty) ...[
            Text('Report Types',
                style: GoogleFonts.nunito(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.2)),
            const SizedBox(height: 10),
            _TypeSegmentBar(typeCounts: typeCounts),
            const SizedBox(height: 16),
          ],
          if ((latestRecord['summary'] as String? ?? '').isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: statusColor.withValues(alpha: 0.2), width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(Icons.auto_awesome_rounded,
                        size: 13, color: statusColor),
                    const SizedBox(width: 6),
                    Text('Latest Analysis',
                        style: GoogleFonts.nunito(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: statusColor)),
                  ]),
                  const SizedBox(height: 6),
                  Text(latestRecord['summary'] as String? ?? '',
                      style: GoogleFonts.nunito(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          height: 1.5)),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          Text(
            '⚠️ AI-generated analysis. Not a substitute for professional medical advice.',
            style: GoogleFonts.nunito(
                fontSize: 10,
                color: AppColors.textMuted,
                fontStyle: FontStyle.italic),
          ),
        ],
      ),
    );
  }

  Widget _statPill(String value, String label, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(children: [
          Text(value,
              style: GoogleFonts.nunito(
                  fontWeight: FontWeight.w800, fontSize: 13, color: color),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
          Text(label,
              style:
                  GoogleFonts.nunito(fontSize: 10, color: AppColors.textMuted),
              textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}

class _ScoreLineChart extends StatelessWidget {
  final List<Map<String, dynamic>> records;
  const _ScoreLineChart({required this.records});

  Color _scoreColor(int s) {
    if (s >= 75) return AppColors.chartGreen;
    if (s >= 50) return AppColors.chartAmber;
    return AppColors.chartRed;
  }

  String _label(Map<String, dynamic> r, int idx) {
    try {
      final dateStr = r['analysed_at'] as String? ?? '';
      if (dateStr.isNotEmpty) {
        final d = DateTime.parse(dateStr);
        return '${d.day}/${d.month}';
      }
    } catch (_) {}
    return 'R${idx + 1}';
  }

  @override
  Widget build(BuildContext context) {
    final recent =
        records.length > 8 ? records.sublist(records.length - 8) : records;
    final scores =
        recent.map((r) => (r['overall_score'] as num?)?.toInt() ?? 0).toList();
    return SizedBox(
      height: 110,
      child: CustomPaint(
        painter: _LineChartPainter(scores: scores),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(recent.length, (i) {
            final color = _scoreColor(scores[i]);
            return Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text('${scores[i]}',
                    style: GoogleFonts.nunito(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: color)),
                const SizedBox(height: 3),
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: Border.all(color: Colors.white, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                          color: color.withValues(alpha: 0.4),
                          blurRadius: 4,
                          spreadRadius: 1)
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(_label(recent[i], i),
                    style: GoogleFonts.nunito(
                        fontSize: 9, color: AppColors.textMuted)),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  final List<int> scores;
  _LineChartPainter({required this.scores});

  @override
  void paint(Canvas canvas, Size size) {
    if (scores.length < 2) return;
    final n = scores.length;
    final stepX = size.width / (n - 1);
    final chartH = size.height - 36.0;
    List<Offset> points = [];
    for (int i = 0; i < n; i++) {
      points.add(
          Offset(i * stepX, chartH - (scores[i] / 100.0) * (chartH - 20) - 20));
    }
    final fillPath = Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      final cp = Offset((points[i - 1].dx + points[i].dx) / 2,
          (points[i - 1].dy + points[i].dy) / 2);
      fillPath.quadraticBezierTo(
          points[i - 1].dx, points[i - 1].dy, cp.dx, cp.dy);
    }
    fillPath
      ..lineTo(points.last.dx, chartH)
      ..lineTo(points.first.dx, chartH)
      ..close();
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.18),
            AppColors.primary.withValues(alpha: 0.0),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );
    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      final cp = Offset((points[i - 1].dx + points[i].dx) / 2,
          (points[i - 1].dy + points[i].dy) / 2);
      linePath.quadraticBezierTo(
          points[i - 1].dx, points[i - 1].dy, cp.dx, cp.dy);
    }
    linePath.lineTo(points.last.dx, points.last.dy);
    canvas.drawPath(
        linePath,
        Paint()
          ..color = AppColors.primary
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_) => false;
}

class _TypeSegmentBar extends StatelessWidget {
  final Map<String, int> typeCounts;
  static const _colors = [
    AppColors.chartBlue,
    AppColors.chartGreen,
    AppColors.chartAmber,
    Color(0xFF7C3AED),
    Color(0xFF0891B2),
  ];
  const _TypeSegmentBar({required this.typeCounts});

  @override
  Widget build(BuildContext context) {
    final total = typeCounts.values.fold(0, (s, v) => s + v);
    final entries = typeCounts.entries.toList();
    return Column(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Row(
          children: entries.asMap().entries.map((e) {
            return Flexible(
              flex: e.value.value,
              child:
                  Container(height: 12, color: _colors[e.key % _colors.length]),
            );
          }).toList(),
        ),
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 12,
        runSpacing: 6,
        children: entries.asMap().entries.map((e) {
          final color = _colors[e.key % _colors.length];
          final pct = (e.value.value / total * 100).round();
          return Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                    color: color, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 5),
            Text('${e.value.key} $pct%',
                style: GoogleFonts.nunito(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary)),
          ]);
        }).toList(),
      ),
    ]);
  }
}

// ════════════════════════════════════════════════════════════════════════════
//  DOCUMENT TILE
// ════════════════════════════════════════════════════════════════════════════
class _DocumentTile extends StatelessWidget {
  final DocumentModel doc;
  final VoidCallback onOpen;
  final VoidCallback? onViewText;
  final VoidCallback onDelete;
  final String Function(DateTime) formatDate;

  const _DocumentTile({
    required this.doc,
    required this.onOpen,
    required this.onViewText,
    required this.onDelete,
    required this.formatDate,
  });

  Color _typeColor(String ext) {
    switch (ext.toLowerCase()) {
      case 'pdf':
        return AppColors.error;
      case 'png':
      case 'jpg':
      case 'jpeg':
        return AppColors.primary;
      default:
        return AppColors.warning;
    }
  }

  IconData _typeIcon(String ext) {
    switch (ext.toLowerCase()) {
      case 'pdf':
        return Icons.picture_as_pdf_outlined;
      case 'png':
      case 'jpg':
      case 'jpeg':
        return Icons.image_outlined;
      default:
        return Icons.description_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _typeColor(doc.fileType);
    final hasText = doc.extractedText.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_typeIcon(doc.fileType), size: 22, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(doc.fileName,
                    style: GoogleFonts.nunito(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Row(children: [
                  Text(
                    '${doc.fileType} · ${StorageService.formatFileSize(doc.fileSize)} · ${formatDate(doc.uploadedAt)}',
                    style: GoogleFonts.nunito(
                        fontSize: 11, color: AppColors.textMuted),
                  ),
                  if (hasText) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text('Text',
                          style: GoogleFonts.nunito(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary)),
                    ),
                  ],
                ]),
              ],
            ),
          ),
          Row(mainAxisSize: MainAxisSize.min, children: [
            _iconBtn(Icons.open_in_new_rounded, onOpen,
                color: AppColors.primary),
            _iconBtn(Icons.text_snippet_outlined, onViewText,
                color: hasText
                    ? const Color(0xFF7C3AED)
                    : AppColors.textMuted.withValues(alpha: 0.3)),
            _iconBtn(Icons.delete_outline_rounded, onDelete,
                color: AppColors.error.withValues(alpha: 0.7)),
          ]),
        ],
      ),
    );
  }

  Widget _iconBtn(IconData icon, VoidCallback? onTap, {required Color color}) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Icon(icon, size: 18, color: color),
      ),
    );
  }
}
