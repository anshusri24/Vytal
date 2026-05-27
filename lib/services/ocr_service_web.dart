import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'ocr_service.dart';

class OcrServiceImpl implements OcrService {
  // ✅ Same OpenAI key as medical_ai_service.dart
  // ✅ gpt-4o-mini supports vision (image reading) + is very cheap
  static const String _apiKey =
      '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'; // 🔑 replace this
  static const String _apiUrl = 'https://api.openai.com/v1/chat/completions';

  @override
  Future<String> extractTextFromBytes(Uint8List bytes) async {
    try {
      final base64Image = base64Encode(bytes);

      final response = await http.post(
        Uri.parse(_apiUrl),
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'gpt-4o-mini', // supports vision + cheap
          'max_tokens': 2000,
          'messages': [
            {
              'role': 'user',
              'content': [
                {
                  'type': 'image_url',
                  'image_url': {
                    'url': 'data:image/jpeg;base64,$base64Image',
                    'detail': 'high', // high detail for medical documents
                  },
                },
                {
                  'type': 'text',
                  'text': 'Extract ALL text from this document image exactly as it appears. '
                      'Include text even if blurry, faded, or partially visible. '
                      'Preserve original formatting and line breaks. '
                      'Return only the raw extracted text, nothing else.',
                }
              ],
            }
          ],
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['choices'][0]['message']['content'] ?? '';
      } else {
        debugPrint('OpenAI OCR error ${response.statusCode}: ${response.body}');
        return '';
      }
    } catch (e) {
      debugPrint('OpenAI OCR error: $e');
      return '';
    }
  }

  @override
  void dispose() {}
}
