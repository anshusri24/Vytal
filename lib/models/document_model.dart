class DocumentModel {
  final String id;
  final String fileName;
  final String downloadUrl;
  final String fileType;
  final int fileSize;
  final DateTime uploadedAt;
  final String extractedText;

  DocumentModel({
    required this.id,
    required this.fileName,
    required this.downloadUrl,
    required this.fileType,
    required this.fileSize,
    required this.uploadedAt,
    this.extractedText = '',
  });

  factory DocumentModel.fromMap(String id, Map<String, dynamic> map) {
    return DocumentModel(
      id: id,
      fileName: map['fileName'] ?? '',
      downloadUrl: map['downloadUrl'] ?? '',
      fileType: map['fileType'] ?? '',
      fileSize: map['fileSize'] ?? 0,
      uploadedAt: DateTime.parse(
        map['uploadedAt'] ?? DateTime.now().toIso8601String(),
      ),
      extractedText: map['extractedText'] ?? '',
    );
  }
}
