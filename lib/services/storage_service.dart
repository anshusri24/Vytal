import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'dart:convert';

class StorageService {
  // Your Cloudinary credentials
  static const String _cloudName = 'dkik9gay4';
  static const String _uploadPreset = 'doc_scanner_preset';

  // ─── Upload Document (Web-compatible using bytes) ──────────
  Future<String> uploadDocumentBytes({
    required Uint8List fileBytes,
    required String fileName,
    required String contentType,
  }) async {
    try {
      final uri = Uri.parse(
        'https://api.cloudinary.com/v1_1/$_cloudName/auto/upload',
      );

      final request = http.MultipartRequest('POST', uri)
        ..fields['upload_preset'] = _uploadPreset
        ..fields['public_id'] = fileName
        ..files.add(
          http.MultipartFile.fromBytes('file', fileBytes, filename: fileName),
        );

      final response = await request.send();
      final responseData = await response.stream.bytesToString();
      final jsonData = json.decode(responseData);

      if (response.statusCode == 200) {
        return jsonData['secure_url'];
      } else {
        throw Exception('Upload failed: ${jsonData['error']['message']}');
      }
    } catch (e) {
      throw Exception('Upload failed: $e');
    }
  }

  // ─── Delete File from Cloudinary ──────────────────────────
  Future<void> deleteFile(String fileName) async {
    // Cloudinary deletion requires API secret (do server-side)
    // For now, just remove from Firestore
  }

  // ─── Get File Size in Readable Format ─────────────────────
  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
