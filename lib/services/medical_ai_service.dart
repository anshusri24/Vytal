import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;

class MedicalAiService {
  // 🔑 IMPORTANT: Do NOT hardcode your API key here.
  // ✅ Option 1 (Quick): Paste your new key here temporarily for testing
  // ✅ Option 2 (Safe): Use --dart-define at build time:
  //    flutter run --dart-define=OPENAI_KEY=sk-proj-...
  //    Then read it with: const String.fromEnvironment('OPENAI_KEY')
  // 🚨 Your old key was exposed — rotate it at: https://platform.openai.com/api-keys
  static const String _apiKey =
      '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'; // 🔑 replace this
  static const String _apiUrl = 'https://api.openai.com/v1/chat/completions';
  static const String _model = 'gpt-4o-mini';

  // ─── Core API caller with auto-retry ─────────────────────────────────────
  Future<String> _callOpenAI(String prompt) async {
    for (int attempt = 1; attempt <= 3; attempt++) {
      final response = await http.post(
        Uri.parse(_apiUrl),
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': _model,
          'temperature': 0.1,
          'max_tokens': 1500,
          'response_format': {'type': 'json_object'},
          'messages': [
            {
              'role': 'system',
              'content':
                  'You are a medical AI. Reply with valid JSON only. No markdown.',
            },
            {'role': 'user', 'content': prompt}
          ],
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['choices'][0]['message']['content'] ?? '';
      } else if (response.statusCode == 429 && attempt < 3) {
        await Future.delayed(Duration(seconds: attempt * 5));
        continue;
      } else {
        throw Exception(
            'OpenAI API error ${response.statusCode}: ${response.body}');
      }
    }
    throw Exception('OpenAI API failed after 3 attempts');
  }

  // ─── 1. Correct OCR Text ──────────────────────────────────────────────────
  Future<MedicalCorrectionResult> correctText(
    String ocrText, {
    String? modelOverride,
  }) async {
    final trimmed =
        ocrText.length > 2000 ? ocrText.substring(0, 2000) : ocrText;

    final prompt = '''Fix OCR errors in this medical text. Return JSON:
{
  "document_type": "lab_report|prescription|radiology|discharge_summary|other",
  "organization": {"raw": "", "corrected": "", "confidence": 0},
  "document_title": {"raw": "", "corrected": "", "confidence": 0},
  "corrections": [{"id": 1, "original": "", "corrected": "", "correction_type": "medical_term|general|no_change", "confidence": 0, "notes": null}],
  "full_corrected_text": "corrected text here",
  "metadata": {"codes_found": [], "total_corrections": 0, "avg_confidence": 0, "warnings": []}
}
Text: $trimmed''';

    try {
      final raw = await _callOpenAI(prompt);
      final cleaned =
          raw.replaceAll('```json', '').replaceAll('```', '').trim();
      final json = jsonDecode(cleaned) as Map<String, dynamic>;
      return MedicalCorrectionResult.fromJson(json, ocrText);
    } catch (e) {
      return MedicalCorrectionResult.error(ocrText, e.toString());
    }
  }

  // ─── 2. Analyse Health Report ─────────────────────────────────────────────
  Future<HealthAnalysisResult> analyseReport({
    required String correctedText,
    required String documentType,
    required Map<String, dynamic> userProfile,
    String? modelOverride,
  }) async {
    final trimmed = correctedText.length > 2000
        ? correctedText.substring(0, 2000)
        : correctedText;

    // ✅ documentType and correctedText are always unique per document
    final prompt =
        '''Analyse this $documentType medical report. Patient: age=${userProfile['age'] ?? '?'}, gender=${userProfile['gender'] ?? '?'}. Return JSON:
{
  "summary": "2-3 sentence plain English summary",
  "overall_status": "good|normal|attention_needed|critical",
  "overall_score": 75,
  "key_findings": [{"finding": "", "status": "normal|high|low|critical", "explanation": ""}],
  "metrics": [{"name": "", "value": "", "unit": "", "numeric_value": 0.0, "status": "normal|high|low|critical", "normal_range": "", "explanation": ""}],
  "recommendations": ["advice"],
  "doctor_notes": "what to discuss with doctor",
  "urgency": "routine|soon|urgent"
}
Report: $trimmed''';

    try {
      final raw = await _callOpenAI(prompt);
      final cleaned =
          raw.replaceAll('```json', '').replaceAll('```', '').trim();
      final json = jsonDecode(cleaned) as Map<String, dynamic>;
      return HealthAnalysisResult.fromJson(json);
    } catch (e) {
      return HealthAnalysisResult.error(e.toString());
    }
  }

  // ─── 3. Compare All Reports ───────────────────────────────────────────────
  Future<ComparativeAnalysis> compareAllReports(
    List<Map<String, dynamic>> reports, {
    String? modelOverride,
  }) async {
    if (reports.isEmpty) return ComparativeAnalysis.empty();

    final reportsJson = jsonEncode(reports
        .map((r) => {
              'date': r['analysed_at'],
              'type': r['document_type'],
              'score': r['overall_score'],
              'metrics': r['metrics'],
            })
        .toList());

    final prompt =
        '''Compare these patient health reports over time. Return JSON:
{
  "verdict": "significantly_improving|improving|stable|mixed|needs_attention",
  "verdict_explanation": "2-3 sentence explanation",
  "health_score_start": 0,
  "health_score_latest": 0,
  "score_change": 0,
  "improving_areas": ["area"],
  "stable_areas": ["area"],
  "worsening_areas": ["area"],
  "metric_trends": [{"metric_name": "", "first_value": "", "latest_value": "", "change_pct": 0.0, "trend": "improving|stable|worsening", "explanation": ""}],
  "action_items": ["action"],
  "doctor_advice": "advice"
}
Data: $reportsJson''';

    try {
      final raw = await _callOpenAI(prompt);
      final cleaned =
          raw.replaceAll('```json', '').replaceAll('```', '').trim();
      final json = jsonDecode(cleaned) as Map<String, dynamic>;
      return ComparativeAnalysis.fromJson(json);
    } catch (e) {
      return ComparativeAnalysis.error(e.toString());
    }
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// DATA MODELS
// ═══════════════════════════════════════════════════════════════════════════

class MedicalCorrectionResult {
  final String originalText;
  final String correctedText;
  final String documentType;
  final Map<String, dynamic> organization;
  final Map<String, dynamic> documentTitle;
  final List<CorrectionItem> corrections;
  final Map<String, dynamic> metadata;
  final bool hasError;
  final String? errorMessage;

  MedicalCorrectionResult({
    required this.originalText,
    required this.correctedText,
    required this.documentType,
    required this.organization,
    required this.documentTitle,
    required this.corrections,
    required this.metadata,
    this.hasError = false,
    this.errorMessage,
  });

  factory MedicalCorrectionResult.fromJson(
          Map<String, dynamic> j, String originalText) =>
      MedicalCorrectionResult(
        originalText: originalText,
        correctedText: j['full_corrected_text'] ?? originalText,
        documentType: j['document_type'] ?? 'unknown',
        organization: {
          'raw': j['organization']?['raw'] ?? '',
          'corrected': j['organization']?['corrected'] ?? '',
          'confidence':
              (j['organization']?['confidence'] as num?)?.toInt() ?? 0,
        },
        documentTitle: {
          'raw': j['document_title']?['raw'] ?? '',
          'corrected': j['document_title']?['corrected'] ?? '',
          'confidence':
              (j['document_title']?['confidence'] as num?)?.toInt() ?? 0,
        },
        corrections: (j['corrections'] as List? ?? [])
            .map((e) => CorrectionItem.fromJson(e))
            .toList(),
        metadata: Map<String, dynamic>.from(j['metadata'] ?? {}),
      );

  factory MedicalCorrectionResult.error(String original, String error) =>
      MedicalCorrectionResult(
        originalText: original,
        correctedText: original,
        documentType: 'unknown',
        organization: {},
        documentTitle: {},
        corrections: [],
        metadata: {},
        hasError: true,
        errorMessage: error,
      );

  Map<String, dynamic> toMap() => {
        'original_text': originalText,
        'corrected_text': correctedText,
        'document_type': documentType,
        'organization': organization,
        'document_title': documentTitle,
        'corrections': corrections.map((c) => c.toMap()).toList(),
        'metadata': metadata,
        'corrected_at': DateTime.now().toIso8601String(),
        'has_error': hasError,
        if (errorMessage != null) 'error_message': errorMessage,
      };
}

class CorrectionItem {
  final int id;
  final String original;
  final String corrected;
  final String correctionType;
  final int confidence;
  final String? notes;

  CorrectionItem({
    required this.id,
    required this.original,
    required this.corrected,
    required this.correctionType,
    required this.confidence,
    this.notes,
  });

  factory CorrectionItem.fromJson(Map<String, dynamic> j) => CorrectionItem(
        id: (j['id'] as num?)?.toInt() ?? 0,
        original: j['original'] ?? '',
        corrected: j['corrected'] ?? '',
        correctionType: j['correction_type'] ?? 'general',
        confidence: (j['confidence'] as num?)?.toInt() ?? 0,
        notes: j['notes'],
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'original': original,
        'corrected': corrected,
        'correction_type': correctionType,
        'confidence': confidence,
        'notes': notes,
      };

  bool get wasChanged => original != corrected;
}

// ─── Health Analysis ──────────────────────────────────────────────────────────

class HealthAnalysisResult {
  final String summary;
  final String overallStatus;
  final int overallScore;
  final List<KeyFinding> keyFindings;
  final List<HealthMetric> metrics;
  final List<String> recommendations;
  final String doctorNotes;
  final String urgency;
  final bool hasError;
  final String? errorMessage;

  HealthAnalysisResult({
    required this.summary,
    required this.overallStatus,
    required this.overallScore,
    required this.keyFindings,
    required this.metrics,
    required this.recommendations,
    required this.doctorNotes,
    required this.urgency,
    this.hasError = false,
    this.errorMessage,
  });

  factory HealthAnalysisResult.fromJson(Map<String, dynamic> j) =>
      HealthAnalysisResult(
        summary: j['summary'] ?? '',
        overallStatus: j['overall_status'] ?? 'normal',
        overallScore: (j['overall_score'] as num?)?.toInt() ?? 0,
        keyFindings: (j['key_findings'] as List? ?? [])
            .map((e) => KeyFinding.fromJson(e))
            .toList(),
        metrics: (j['metrics'] as List? ?? [])
            .map((e) => HealthMetric.fromJson(e))
            .toList(),
        recommendations: List<String>.from(j['recommendations'] ?? []),
        doctorNotes: j['doctor_notes'] ?? '',
        urgency: j['urgency'] ?? 'routine',
      );

  factory HealthAnalysisResult.error(String error) => HealthAnalysisResult(
        summary: '',
        overallStatus: 'unknown',
        overallScore: 0,
        keyFindings: [],
        metrics: [],
        recommendations: [],
        doctorNotes: '',
        urgency: 'routine',
        hasError: true,
        errorMessage: error,
      );

  Map<String, dynamic> toMap() => {
        'summary': summary,
        'overall_status': overallStatus,
        'overall_score': overallScore,
        'key_findings': keyFindings.map((f) => f.toMap()).toList(),
        'metrics': metrics.map((m) => m.toMap()).toList(),
        'recommendations': recommendations,
        'doctor_notes': doctorNotes,
        'urgency': urgency,
        'analysed_at': DateTime.now().toIso8601String(),
        'has_error': hasError,
        if (errorMessage != null) 'error_message': errorMessage,
      };
}

class KeyFinding {
  final String finding;
  final String status;
  final String explanation;

  KeyFinding({
    required this.finding,
    required this.status,
    required this.explanation,
  });

  factory KeyFinding.fromJson(Map<String, dynamic> j) => KeyFinding(
        finding: j['finding'] ?? '',
        status: j['status'] ?? 'normal',
        explanation: j['explanation'] ?? '',
      );

  Map<String, dynamic> toMap() =>
      {'finding': finding, 'status': status, 'explanation': explanation};
}

class HealthMetric {
  final String name;
  final String value;
  final String unit;
  final double numericValue;
  final String status;
  final String normalRange;
  final String explanation;

  HealthMetric({
    required this.name,
    required this.value,
    required this.unit,
    required this.numericValue,
    required this.status,
    required this.normalRange,
    required this.explanation,
  });

  factory HealthMetric.fromJson(Map<String, dynamic> j) => HealthMetric(
        name: j['name'] ?? '',
        value: j['value'] ?? '',
        unit: j['unit'] ?? '',
        numericValue: (j['numeric_value'] as num?)?.toDouble() ?? 0.0,
        status: j['status'] ?? 'normal',
        normalRange: j['normal_range'] ?? '',
        explanation: j['explanation'] ?? '',
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'value': value,
        'unit': unit,
        'numeric_value': numericValue,
        'status': status,
        'normal_range': normalRange,
        'explanation': explanation,
      };
}

// ─── Comparative Analysis ─────────────────────────────────────────────────────

class ComparativeAnalysis {
  final String verdict;
  final String verdictExplanation;
  final int healthScoreStart;
  final int healthScoreLatest;
  final int scoreChange;
  final List<String> improvingAreas;
  final List<String> stableAreas;
  final List<String> worseningAreas;
  final List<MetricTrend> metricTrends;
  final List<String> actionItems;
  final String doctorAdvice;
  final bool hasError;
  final String? errorMessage;

  ComparativeAnalysis({
    required this.verdict,
    required this.verdictExplanation,
    required this.healthScoreStart,
    required this.healthScoreLatest,
    required this.scoreChange,
    required this.improvingAreas,
    required this.stableAreas,
    required this.worseningAreas,
    required this.metricTrends,
    required this.actionItems,
    required this.doctorAdvice,
    this.hasError = false,
    this.errorMessage,
  });

  factory ComparativeAnalysis.fromJson(Map<String, dynamic> j) =>
      ComparativeAnalysis(
        verdict: j['verdict'] ?? 'stable',
        verdictExplanation: j['verdict_explanation'] ?? '',
        healthScoreStart: (j['health_score_start'] as num?)?.toInt() ?? 0,
        healthScoreLatest: (j['health_score_latest'] as num?)?.toInt() ?? 0,
        scoreChange: (j['score_change'] as num?)?.toInt() ?? 0,
        improvingAreas: List<String>.from(j['improving_areas'] ?? []),
        stableAreas: List<String>.from(j['stable_areas'] ?? []),
        worseningAreas: List<String>.from(j['worsening_areas'] ?? []),
        metricTrends: (j['metric_trends'] as List? ?? [])
            .map((e) => MetricTrend.fromJson(e))
            .toList(),
        actionItems: List<String>.from(j['action_items'] ?? []),
        doctorAdvice: j['doctor_advice'] ?? '',
      );

  factory ComparativeAnalysis.empty() => ComparativeAnalysis(
        verdict: 'stable',
        verdictExplanation: 'No reports yet.',
        healthScoreStart: 0,
        healthScoreLatest: 0,
        scoreChange: 0,
        improvingAreas: [],
        stableAreas: [],
        worseningAreas: [],
        metricTrends: [],
        actionItems: [],
        doctorAdvice: '',
      );

  factory ComparativeAnalysis.error(String error) => ComparativeAnalysis(
        verdict: 'stable',
        verdictExplanation: '',
        healthScoreStart: 0,
        healthScoreLatest: 0,
        scoreChange: 0,
        improvingAreas: [],
        stableAreas: [],
        worseningAreas: [],
        metricTrends: [],
        actionItems: [],
        doctorAdvice: '',
        hasError: true,
        errorMessage: error,
      );
}

class MetricTrend {
  final String metricName;
  final String firstValue;
  final String latestValue;
  final double changePct;
  final String trend;
  final String explanation;

  MetricTrend({
    required this.metricName,
    required this.firstValue,
    required this.latestValue,
    required this.changePct,
    required this.trend,
    required this.explanation,
  });

  factory MetricTrend.fromJson(Map<String, dynamic> j) => MetricTrend(
        metricName: j['metric_name'] ?? '',
        firstValue: j['first_value'] ?? '',
        latestValue: j['latest_value'] ?? '',
        changePct: (j['change_pct'] as num?)?.toDouble() ?? 0.0,
        trend: j['trend'] ?? 'stable',
        explanation: j['explanation'] ?? '',
      );
}
