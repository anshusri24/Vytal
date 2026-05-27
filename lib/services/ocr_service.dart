import 'dart:typed_data';
import 'ocr_service_mobile.dart' if (dart.library.html) 'ocr_service_web.dart'
    as impl;

abstract class OcrService {
  // Factory constructor — returns correct implementation automatically
  factory OcrService() => impl.OcrServiceImpl();

  Future<String> extractTextFromBytes(Uint8List bytes);
  void dispose();
}
