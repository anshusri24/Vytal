import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/medical_ai_service.dart';
import '../services/health_report_service.dart';

class CorrectionResultScreen extends StatefulWidget {
  final MedicalCorrectionResult result;
  final String documentId;

  const CorrectionResultScreen({
    super.key,
    required this.result,
    required this.documentId,
  });

  @override
  State<CorrectionResultScreen> createState() => _CorrectionResultScreenState();
}

class _CorrectionResultScreenState extends State<CorrectionResultScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  bool _isAnalysing = false;
  HealthAnalysisResult? _analysisResult;
  String? _analyseError;

  // ✅ Teal constants replacing all old blue
  static const _tealDark = Color(0xFF0D5C63);
  static const _teal = Color(0xFF14A098);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (_tabController.index == 1 &&
          _analysisResult == null &&
          !_isAnalysing) {
        _runAnalysis();
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _fetchUserProfile() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return {};
      final snap =
          await FirebaseFirestore.instance.collection('users').doc(uid).get();
      return snap.data() ?? {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _runAnalysis() async {
    if (_isAnalysing) return;
    setState(() {
      _isAnalysing = true;
      _analyseError = null;
    });

    try {
      final aiService = MedicalAiService();
      final reportService = HealthReportService();
      final userProfile = await _fetchUserProfile();

      final analysis = await aiService.analyseReport(
        correctedText: widget.result.correctedText,
        documentType: widget.result.documentType,
        userProfile: userProfile,
      );

      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && !analysis.hasError) {
        await reportService.saveAnalysis(
          documentId: widget.documentId,
          result: analysis,
        );
      }

      if (!mounted) return;
      setState(() {
        _analysisResult = analysis;
        _isAnalysing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _analyseError = e.toString().replaceAll('Exception: ', '');
        _isAnalysing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final totalFixes = r.metadata['total_corrections'] ?? 0;
    final avgConf = r.metadata['avg_confidence'] ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F9), // ✅ teal-tinted background
      appBar: AppBar(
        title: const Text('Medical Correction',
            style: TextStyle(fontWeight: FontWeight.w700)),
        backgroundColor: _tealDark, // ✅ teal
        foregroundColor: Colors.white,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(88),
          child: Column(
            children: [
              // ── Stat chips ──────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _StatChip(
                          icon: Icons.auto_fix_high,
                          label: '$totalFixes fixes',
                          color: Colors.greenAccent),
                      const SizedBox(width: 8),
                      _StatChip(
                          icon: Icons.verified,
                          label: '$avgConf% confidence',
                          color: Colors.amberAccent),
                      const SizedBox(width: 8),
                      _StatChip(
                          icon: Icons.article_outlined,
                          label: r.documentType.replaceAll('_', ' '),
                          color: Colors.cyanAccent),
                    ],
                  ),
                ),
              ),
              // ── Tabs ────────────────────────────────────────────
              TabBar(
                controller: _tabController,
                indicatorColor: Colors.white,
                indicatorWeight: 3,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white60,
                tabs: const [
                  Tab(icon: Icon(Icons.spellcheck), text: 'Correction'),
                  Tab(icon: Icon(Icons.analytics), text: 'Analysis'),
                ],
              ),
            ],
          ),
        ),
      ),
      body: r.hasError
          ? _ErrorView(
              message: r.errorMessage ?? 'Unknown error', onRetry: null)
          : TabBarView(
              controller: _tabController,
              children: [
                _CorrectionTab(result: r),
                _AnalysisTab(
                  isLoading: _isAnalysing,
                  result: _analysisResult,
                  error: _analyseError,
                  onRetry: _runAnalysis,
                  tealDark: _tealDark,
                  teal: _teal,
                ),
              ],
            ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
//  TAB 1 — CORRECTION
// ════════════════════════════════════════════════════════════════════════════
class _CorrectionTab extends StatelessWidget {
  final MedicalCorrectionResult result;
  const _CorrectionTab({required this.result});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          _TextCard(
            icon: Icons.document_scanner,
            title: 'Extracted Text (Original OCR)',
            subtitle: 'Raw text extracted from your document',
            text: result.originalText,
            headerColor: const Color(0xFFEF5350),
            bgColor: const Color(0xFFFFF5F5),
            borderColor: const Color(0xFFFFCDD2),
            isOriginal: true,
          ),
          const SizedBox(height: 14),
          _TextCard(
            icon: Icons.check_circle,
            title: 'Corrected Text',
            subtitle: 'AI-corrected for medical accuracy',
            text: result.correctedText,
            headerColor: const Color(0xFF43A047),
            bgColor: const Color(0xFFF1FFF1),
            borderColor: const Color(0xFFC8E6C9),
            isOriginal: false,
            copyable: true,
          ),
          const SizedBox(height: 14),
          if (result.corrections.isNotEmpty)
            _ChangesSummary(corrections: result.corrections),
        ],
      ),
    );
  }
}

class _TextCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String text;
  final Color headerColor;
  final Color bgColor;
  final Color borderColor;
  final bool isOriginal;
  final bool copyable;

  const _TextCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.text,
    required this.headerColor,
    required this.bgColor,
    required this.borderColor,
    required this.isOriginal,
    this.copyable = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1.5),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: headerColor.withValues(alpha: 0.08),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(13)),
              border:
                  Border(bottom: BorderSide(color: borderColor, width: 1.5)),
            ),
            child: Row(
              children: [
                Icon(icon, color: headerColor, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: TextStyle(
                              color: headerColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 13)),
                      Text(subtitle,
                          style: const TextStyle(
                              color: Color(0xFF90A4AE), fontSize: 10)),
                    ],
                  ),
                ),
                if (copyable)
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: text));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: const Text('Corrected text copied'),
                          duration: const Duration(seconds: 1),
                          backgroundColor: const Color(0xFF14A098),
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: headerColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.copy, size: 13, color: headerColor),
                          const SizedBox(width: 4),
                          Text('Copy',
                              style: TextStyle(
                                  color: headerColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: SelectableText(
              text.isEmpty ? '(No text available)' : text,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                height: 1.75,
                color: isOriginal
                    ? const Color(0xFF455A64)
                    : const Color(0xFF1B5E20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChangesSummary extends StatelessWidget {
  final List<CorrectionItem> corrections;
  const _ChangesSummary({required this.corrections});

  @override
  Widget build(BuildContext context) {
    final changed = corrections.where((c) => c.wasChanged).toList();
    if (changed.isEmpty) return const SizedBox();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE0F4F4)), // ✅ teal border
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.edit_note,
                  size: 16, color: Color(0xFF0D5C63)), // ✅ teal
              const SizedBox(width: 6),
              Text('${changed.length} Changes Made',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: Color(0xFF0D5C63))), // ✅ teal
            ],
          ),
          const SizedBox(height: 10),
          ...changed.take(5).map((c) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.arrow_right,
                        size: 16, color: Color(0xFF90A4AE)),
                    const SizedBox(width: 4),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: const TextStyle(fontSize: 12),
                          children: [
                            TextSpan(
                              text: c.original,
                              style: const TextStyle(
                                  color: Color(0xFFEF5350),
                                  decoration: TextDecoration.lineThrough),
                            ),
                            const TextSpan(
                                text: '  →  ',
                                style: TextStyle(color: Color(0xFF90A4AE))),
                            TextSpan(
                              text: c.corrected,
                              style: const TextStyle(
                                  color: Color(0xFF43A047),
                                  fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              )),
          if (changed.length > 5)
            Text('+${changed.length - 5} more corrections',
                style: const TextStyle(color: Color(0xFF90A4AE), fontSize: 11)),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
//  TAB 2 — ANALYSIS
// ════════════════════════════════════════════════════════════════════════════
class _AnalysisTab extends StatelessWidget {
  final bool isLoading;
  final HealthAnalysisResult? result;
  final String? error;
  final VoidCallback onRetry;
  final Color tealDark;
  final Color teal;

  const _AnalysisTab({
    required this.isLoading,
    required this.result,
    required this.error,
    required this.onRetry,
    required this.tealDark,
    required this.teal,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: teal), // ✅ teal
            const SizedBox(height: 16),
            const Text('Analysing your medical report…',
                style: TextStyle(color: Colors.grey, fontSize: 14)),
            const SizedBox(height: 4),
            const Text('This takes a few seconds',
                style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
      );
    }

    if (error != null) {
      return _ErrorView(message: error!, onRetry: onRetry);
    }

    if (result == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.analytics_outlined,
                size: 64, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 16),
            const Text('Analysis not loaded yet',
                style: TextStyle(fontSize: 16, color: Colors.grey)),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                  backgroundColor: tealDark, // ✅ teal
                  foregroundColor: Colors.white),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Load Analysis'),
            ),
          ],
        ),
      );
    }

    final r = result!;
    if (r.hasError) {
      return _ErrorView(
          message: r.errorMessage ?? 'Analysis failed', onRetry: onRetry);
    }

    return _AnalysisContent(result: r, onRetry: onRetry);
  }
}

class _AnalysisContent extends StatelessWidget {
  final HealthAnalysisResult result;
  final VoidCallback onRetry;
  const _AnalysisContent({required this.result, required this.onRetry});

  // ✅ Status colors unchanged — these are semantic, not theme colors
  Color get _statusColor {
    switch (result.overallStatus) {
      case 'good':
        return const Color(0xFF16A34A);
      case 'normal':
        return const Color(0xFF0284C7);
      case 'attention_needed':
        return const Color(0xFFD97706);
      case 'critical':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF64748B);
    }
  }

  String get _statusLabel {
    switch (result.overallStatus) {
      case 'good':
        return '✅ All Good';
      case 'normal':
        return '🔵 Normal';
      case 'attention_needed':
        return '⚠️ Needs Attention';
      case 'critical':
        return '🚨 Critical';
      default:
        return '❔ Unknown';
    }
  }

  String get _urgencyText {
    switch (result.urgency) {
      case 'urgent':
        return '⚠️ See a doctor urgently';
      case 'soon':
        return '📅 Schedule appointment soon';
      default:
        return '✅ Routine check-up is fine';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // ── Score card ──────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0D5C63), Color(0xFF0A4A50)], // ✅ teal gradient
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF14A098).withValues(alpha: 0.3),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              // Score circle
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: Colors.white.withValues(alpha: 0.4), width: 2),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('${result.overallScore}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w700)),
                    const Text('/100',
                        style: TextStyle(color: Colors.white60, fontSize: 10)),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _statusColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(_statusLabel,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12)),
                    ),
                    const SizedBox(height: 8),
                    Text(result.summary,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 13, height: 1.5)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // ── Urgency ─────────────────────────────────────────────
        _InfoCard(
            child: Text(_urgencyText,
                style: const TextStyle(
                    fontWeight: FontWeight.w600, fontSize: 14))),
        const SizedBox(height: 14),

        // ── Metrics ─────────────────────────────────────────────
        if (result.metrics.isNotEmpty) ...[
          const _SectionTitle('📊 Test Results'),
          const SizedBox(height: 8),
          _MetricsBarChart(metrics: result.metrics),
          const SizedBox(height: 14),
        ],

        // ── Key findings ─────────────────────────────────────────
        if (result.keyFindings.isNotEmpty) ...[
          const _SectionTitle('🔍 Key Findings'),
          const SizedBox(height: 8),
          ...result.keyFindings.map((f) => _FindingCard(finding: f)),
          const SizedBox(height: 14),
        ],

        // ── Recommendations ──────────────────────────────────────
        if (result.recommendations.isNotEmpty) ...[
          const _SectionTitle('💡 What You Should Do'),
          const SizedBox(height: 8),
          _InfoCard(
            child: Column(
              children: result.recommendations
                  .asMap()
                  .entries
                  .map((e) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: const Color(0xFF14A098) // ✅ teal
                                    .withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Text('${e.key + 1}',
                                    style: const TextStyle(
                                        color: Color(0xFF14A098), // ✅ teal
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700)),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(e.value,
                                  style: const TextStyle(
                                      fontSize: 13, height: 1.5)),
                            ),
                          ],
                        ),
                      ))
                  .toList(),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // ── Doctor notes ─────────────────────────────────────────
        if (result.doctorNotes.isNotEmpty) ...[
          const _SectionTitle('🩺 Talk to Your Doctor'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFE0F4F4), // ✅ teal tint
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color:
                      const Color(0xFF14A098).withValues(alpha: 0.3)), // ✅ teal
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.medical_information,
                    color: Color(0xFF0D5C63), size: 20), // ✅ teal
                const SizedBox(width: 10),
                Expanded(
                  child: Text(result.doctorNotes,
                      style: const TextStyle(fontSize: 13, height: 1.6)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // ── Disclaimer ───────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.grey[50],
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.grey[200]!),
          ),
          child: const Text(
            '⚠️ This is AI-generated analysis for informational purposes only. '
            'Always consult a qualified medical professional for diagnosis and treatment.',
            style: TextStyle(fontSize: 11, color: Colors.grey, height: 1.5),
          ),
        ),
        const SizedBox(height: 10),

        // ── Re-analyse button ────────────────────────────────────
        OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: const Text('Re-analyse'),
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF0D5C63), // ✅ teal
            side: const BorderSide(color: Color(0xFF0D5C63)), // ✅ teal
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
//  Metrics Bar Chart
// ════════════════════════════════════════════════════════════════════════════
class _MetricsBarChart extends StatelessWidget {
  final List<HealthMetric> metrics;
  const _MetricsBarChart({required this.metrics});

  Color _barColor(String status) {
    switch (status) {
      case 'high':
        return const Color(0xFFEA580C);
      case 'low':
        return const Color(0xFF0284C7);
      case 'critical':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF16A34A);
    }
  }

  @override
  Widget build(BuildContext context) {
    final valid = metrics.where((m) => m.numericValue > 0).take(8).toList();
    if (valid.isEmpty) {
      return _InfoCard(
        child: Column(
          children: metrics
              .take(6)
              .map((m) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(m.name,
                              style: const TextStyle(fontSize: 12)),
                        ),
                        Text(
                          '${m.value} ${m.unit}',
                          style: TextStyle(
                              color: _barColor(m.status),
                              fontWeight: FontWeight.bold,
                              fontSize: 12),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: _barColor(m.status).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(m.status.toUpperCase(),
                              style: TextStyle(
                                  color: _barColor(m.status), fontSize: 9)),
                        ),
                      ],
                    ),
                  ))
              .toList(),
        ),
      );
    }

    final maxVal =
        valid.map((m) => m.numericValue).reduce((a, b) => a > b ? a : b);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE0F4F4)), // ✅ teal border
      ),
      child: Column(
        children: valid.map((m) {
          final ratio = maxVal > 0 ? m.numericValue / maxVal : 0.0;
          final barColor = _barColor(m.status);

          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(m.name,
                          style: const TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${m.value} ${m.unit}',
                      style: TextStyle(
                          color: barColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: barColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(m.status.toUpperCase(),
                          style: TextStyle(
                              color: barColor,
                              fontSize: 9,
                              fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ratio.clamp(0.0, 1.0),
                    minHeight: 8,
                    backgroundColor: barColor.withValues(alpha: 0.1),
                    valueColor: AlwaysStoppedAnimation<Color>(barColor),
                  ),
                ),
                if (m.explanation.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(m.explanation,
                      style: const TextStyle(
                          fontSize: 10, color: Color(0xFF94A3B8), height: 1.4)),
                ],
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _FindingCard extends StatelessWidget {
  final KeyFinding finding;
  const _FindingCard({required this.finding});

  Color get _color {
    switch (finding.status) {
      case 'high':
        return const Color(0xFFEA580C);
      case 'low':
        return const Color(0xFF0284C7);
      case 'critical':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF16A34A);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _color.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(top: 5),
            decoration: BoxDecoration(color: _color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(finding.finding,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 3),
                Text(finding.explanation,
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF64748B), height: 1.5)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: _color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(finding.status.toUpperCase(),
                style: TextStyle(
                    color: _color, fontSize: 9, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

// ─── Shared widgets ───────────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Text(title,
        style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
            color: Color(0xFF1A2E35))); // ✅ teal-dark text
  }
}

class _InfoCard extends StatelessWidget {
  final Widget child;
  const _InfoCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEEF2F5)),
      ),
      child: child,
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _StatChip(
      {required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white12,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 5),
        Text(label,
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 32),
          const Icon(Icons.error_outline, size: 64, color: Color(0xFFEF5350)),
          const SizedBox(height: 16),
          const Text('Something went wrong',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3E0),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Color(0xFF78350F), fontSize: 13, height: 1.6)),
          ),
          const SizedBox(height: 20),
          if (onRetry != null)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D5C63), // ✅ teal
                  foregroundColor: Colors.white),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try Again'),
            ),
        ],
      ),
    );
  }
}
