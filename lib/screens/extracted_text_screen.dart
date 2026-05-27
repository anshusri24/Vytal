import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/medical_ai_service.dart';
import '../services/health_report_service.dart';
import 'correction_result_screen.dart';

class ExtractedTextScreen extends StatefulWidget {
  final String fileName;
  final String extractedText;
  final String documentId;

  const ExtractedTextScreen({
    super.key,
    required this.fileName,
    required this.extractedText,
    required this.documentId,
  });

  @override
  State<ExtractedTextScreen> createState() => _ExtractedTextScreenState();
}

class _ExtractedTextScreenState extends State<ExtractedTextScreen> {
  final _aiService = MedicalAiService();
  final _reportService = HealthReportService();

  MedicalCorrectionResult? _result;
  bool _isLoading = false;
  String? _error;

  // ✅ Teal constants replacing the old blue
  static const _tealDark = Color(0xFF0D5C63);
  static const _teal = Color(0xFF14A098);
  static const _tealLight = Color(0xFFE0F4F4);

  @override
  void initState() {
    super.initState();
    _runCorrection();
  }

  Future<void> _runCorrection() async {
    if (widget.extractedText.trim().isEmpty) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final result = await _aiService.correctText(widget.extractedText);

      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && !result.hasError) {
        await _reportService.saveCorrection(
          documentId: widget.documentId,
          result: result,
        );
      }

      if (!mounted) return;
      setState(() {
        _result = result;
        _isLoading = false;
      });

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CorrectionResultScreen(
            result: result,
            documentId: widget.documentId,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F9), // ✅ matches app background
      appBar: AppBar(
        title: Text(
          widget.fileName,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          overflow: TextOverflow.ellipsis,
        ),
        backgroundColor: _tealDark, // ✅ teal instead of blue
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          if (!_isLoading)
            IconButton(
              icon: const Icon(Icons.auto_fix_high),
              tooltip: 'Re-run correction',
              onPressed: _runCorrection,
            ),
          IconButton(
            icon: const Icon(Icons.copy),
            tooltip: 'Copy text',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: widget.extractedText));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Text('Text copied'),
                  duration: const Duration(seconds: 1),
                  backgroundColor: _teal,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Processing banner ──────────────────────────────────────────────
          if (_isLoading)
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [_tealDark, _teal], // ✅ teal gradient banner
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
              ),
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(width: 12),
                  Text(
                    'Running medical AI correction…',
                    style: TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ],
              ),
            ),

          // ── Error banner ───────────────────────────────────────────────────
          if (_error != null)
            Container(
              width: double.infinity,
              color: const Color(0xFFFFEBEE),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.error_outline,
                      size: 16, color: Color(0xFFEF5350)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFFB71C1C),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _runCorrection,
                    child: const Text('Retry',
                        style: TextStyle(color: Color(0xFFEF5350))),
                  ),
                ],
              ),
            ),

          // ── Body ───────────────────────────────────────────────────────────
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Section label ────────────────────────────────────────
                  Row(
                    children: [
                      Container(
                        width: 4,
                        height: 16,
                        decoration: BoxDecoration(
                          color: _teal, // ✅ teal accent bar
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'EXTRACTED TEXT (Original OCR)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF4A6572),
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Padding(
                    padding: EdgeInsets.only(left: 12),
                    child: Text(
                      'Raw text extracted from your document',
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFF90A4AE),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // ── OCR text card ─────────────────────────────────────────
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _tealLight, // ✅ teal border
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: SelectableText(
                      widget.extractedText,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 14,
                        height: 1.7,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── View correction button ────────────────────────────────
                  if (_result != null)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.compare_arrows),
                        label: const Text('View Correction Result'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _teal, // ✅ teal button
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CorrectionResultScreen(
                              result: _result!,
                              documentId: widget.documentId,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
