//import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'extracted_text_screen.dart';

class DocumentPreviewScreen extends StatelessWidget {
  final Uint8List imageBytes;
  final String extractedText;
  final String fileName;
  final String documentId; // ← ADD THIS to your existing screen

  const DocumentPreviewScreen({
    super.key,
    required this.imageBytes,
    required this.extractedText,
    required this.fileName,
    required this.documentId, // ← ADD THIS
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        title: Text(
          fileName,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          overflow: TextOverflow.ellipsis,
        ),
        backgroundColor: const Color(0xFF1565C0),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.copy),
            tooltip: 'Copy extracted text',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: extractedText));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Text copied to clipboard'),
                  duration: Duration(seconds: 1),
                ),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Document image ──────────────────────────────────────────────
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                imageBytes,
                width: double.infinity,
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(height: 16),

            // ── Extracted text ──────────────────────────────────────────────
            Row(
              children: [
                const Text(
                  'EXTRACTED TEXT',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF90A4AE),
                    letterSpacing: 1,
                  ),
                ),
                const Spacer(),
                if (extractedText.isNotEmpty)
                  Text(
                    '${extractedText.split(' ').length} words',
                    style:
                        const TextStyle(fontSize: 11, color: Color(0xFF90A4AE)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: extractedText.isEmpty
                  ? const Text(
                      'No text could be extracted from this document.',
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                    )
                  : SelectableText(
                      extractedText,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        height: 1.7,
                        color: Color(0xFF334155),
                      ),
                    ),
            ),
            const SizedBox(height: 24),

            // ── Analyse button ──────────────────────────────────────────────
            if (extractedText.isNotEmpty)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.auto_fix_high),
                  label: const Text('Correct & Analyse Medical Report'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1565C0),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ExtractedTextScreen(
                          fileName: fileName,
                          extractedText: extractedText,
                          documentId: documentId,
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
