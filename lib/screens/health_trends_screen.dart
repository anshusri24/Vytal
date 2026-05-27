import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/medical_ai_service.dart';
import '../services/health_report_service.dart';

class HealthTrendsScreen extends StatefulWidget {
  const HealthTrendsScreen({super.key});

  @override
  State<HealthTrendsScreen> createState() => _HealthTrendsScreenState();
}

class _HealthTrendsScreenState extends State<HealthTrendsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _reportService = HealthReportService();
  final _aiService = MedicalAiService();

  List<Map<String, dynamic>> _records = [];
  ComparativeAnalysis? _comparison;
  bool _loadingRecords = true;
  bool _loadingComparison = false;
  String? _error;

  static const _blue = Color(0xFF1565C0);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.index == 2 && _comparison == null) {
        _loadComparison();
      }
    });
    _loadRecords();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadRecords() async {
    try {
      final records = await _reportService.getAllRecordsChronological();
      setState(() {
        _records = records;
        _loadingRecords = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loadingRecords = false;
      });
    }
  }

  Future<void> _loadComparison() async {
    if (_records.isEmpty) return;
    setState(() => _loadingComparison = true);
    try {
      final comparison = await _aiService.compareAllReports(_records);
      setState(() {
        _comparison = comparison;
        _loadingComparison = false;
      });
    } catch (e) {
      setState(() {
        _comparison = ComparativeAnalysis.error(e.toString());
        _loadingComparison = false;
      });
    }
  }

  // Build chart data for a specific metric across all records
  List<FlSpot> _getSpotsForMetric(String metricName) {
    final spots = <FlSpot>[];
    for (int i = 0; i < _records.length; i++) {
      final metrics = _records[i]['metrics'] as List? ?? [];
      for (final m in metrics) {
        if ((m['name'] as String?)
                ?.toLowerCase()
                .contains(metricName.toLowerCase()) ==
            true) {
          final val = (m['numeric_value'] as num?)?.toDouble();
          if (val != null && val > 0) {
            spots.add(FlSpot(i.toDouble(), val));
          }
        }
      }
    }
    return spots;
  }

  Set<String> get _allMetricNames {
    final names = <String>{};
    for (final r in _records) {
      final metrics = r['metrics'] as List? ?? [];
      for (final m in metrics) {
        final name = m['name'] as String?;
        if (name != null && name.isNotEmpty) names.add(name);
      }
    }
    return names;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      appBar: AppBar(
        title: const Text(
          'Health Trends',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: _blue,
        foregroundColor: Colors.white,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: const [
            Tab(icon: Icon(Icons.show_chart), text: 'Graphs'),
            Tab(icon: Icon(Icons.list), text: 'Reports'),
            Tab(icon: Icon(Icons.compare), text: 'Compare'),
          ],
        ),
      ),
      body: _loadingRecords
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _ErrorView(message: _error!)
              : _records.isEmpty
                  ? _EmptyView()
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _GraphsTab(
                          records: _records,
                          metricNames: _allMetricNames,
                          getSpotsForMetric: _getSpotsForMetric,
                        ),
                        _ReportsTab(records: _records),
                        _CompareTab(
                          comparison: _comparison,
                          isLoading: _loadingComparison,
                          onRefresh: _loadComparison,
                        ),
                      ],
                    ),
    );
  }
}

// ─── Graphs Tab ───────────────────────────────────────────────────────────────

class _GraphsTab extends StatelessWidget {
  final List<Map<String, dynamic>> records;
  final Set<String> metricNames;
  final List<FlSpot> Function(String) getSpotsForMetric;

  const _GraphsTab({
    required this.records,
    required this.metricNames,
    required this.getSpotsForMetric,
  });

  @override
  Widget build(BuildContext context) {
    if (metricNames.isEmpty) {
      return const Center(
          child: Text('No metrics available yet.',
              style: TextStyle(color: Color(0xFF94A3B8))));
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${records.length} report${records.length == 1 ? '' : 's'} analysed',
          style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
        ),
        const SizedBox(height: 12),
        ...metricNames.map((name) {
          final spots = getSpotsForMetric(name);
          if (spots.length < 2) return const SizedBox.shrink();
          return _MetricChart(
            metricName: name,
            spots: spots,
            records: records,
          );
        }),
      ],
    );
  }
}

class _MetricChart extends StatelessWidget {
  final String metricName;
  final List<FlSpot> spots;
  final List<Map<String, dynamic>> records;

  const _MetricChart({
    required this.metricName,
    required this.spots,
    required this.records,
  });

  Color get _lineColor {
    final colors = [
      const Color(0xFF1565C0),
      const Color(0xFF16A34A),
      const Color(0xFFD97706),
      const Color(0xFFDC2626),
      const Color(0xFF7C3AED),
      const Color(0xFF0891B2),
    ];
    return colors[metricName.length % colors.length];
  }

  double get _minY {
    if (spots.isEmpty) return 0;
    return (spots.map((s) => s.y).reduce((a, b) => a < b ? a : b) * 0.9)
        .floorToDouble();
  }

  double get _maxY {
    if (spots.isEmpty) return 100;
    return (spots.map((s) => s.y).reduce((a, b) => a > b ? a : b) * 1.1)
        .ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration:
                    BoxDecoration(color: _lineColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(
                metricName,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              const Spacer(),
              _TrendBadge(spots: spots),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 160,
            child: LineChart(
              LineChartData(
                minY: _minY,
                maxY: _maxY,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: (_maxY - _minY) / 4,
                  getDrawingHorizontalLine: (_) => const FlLine(
                    color: Color(0xFFE2E8F0),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 40,
                      getTitlesWidget: (val, meta) => Text(
                        val.toStringAsFixed(0),
                        style: const TextStyle(
                            fontSize: 10, color: Color(0xFF94A3B8)),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (val, meta) {
                        final idx = val.toInt();
                        if (idx < 0 || idx >= records.length) {
                          return const SizedBox.shrink();
                        }
                        final date = records[idx]['analysed_at'] as String?;
                        if (date == null) return const SizedBox.shrink();
                        try {
                          final d = DateTime.parse(date);
                          return Text(
                            '${d.day}/${d.month}',
                            style: const TextStyle(
                                fontSize: 10, color: Color(0xFF94A3B8)),
                          );
                        } catch (_) {
                          return Text(
                            'R${idx + 1}',
                            style: const TextStyle(
                                fontSize: 10, color: Color(0xFF94A3B8)),
                          );
                        }
                      },
                    ),
                  ),
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: _lineColor,
                    barWidth: 2.5,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, pct, bar, idx) =>
                          FlDotCirclePainter(
                        radius: 4,
                        color: Colors.white,
                        strokeWidth: 2,
                        strokeColor: _lineColor,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      color: _lineColor.withValues(alpha: 0.08),
                    ),
                  ),
                ],
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (touchedSpots) => touchedSpots
                        .map(
                          (s) => LineTooltipItem(
                            s.y.toStringAsFixed(1),
                            TextStyle(
                                color: _lineColor, fontWeight: FontWeight.w700),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendBadge extends StatelessWidget {
  final List<FlSpot> spots;
  const _TrendBadge({required this.spots});

  @override
  Widget build(BuildContext context) {
    if (spots.length < 2) return const SizedBox.shrink();
    final first = spots.first.y;
    final last = spots.last.y;
    final diff = last - first;
    final pct = first == 0 ? 0.0 : (diff / first * 100);
    final isUp = diff > 0;
    final color = isUp ? const Color(0xFFEA580C) : const Color(0xFF16A34A);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(isUp ? Icons.arrow_upward : Icons.arrow_downward,
              size: 11, color: color),
          const SizedBox(width: 3),
          Text(
            '${pct.abs().toStringAsFixed(1)}%',
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

// ─── Reports Tab ─────────────────────────────────────────────────────────────

class _ReportsTab extends StatelessWidget {
  final List<Map<String, dynamic>> records;
  const _ReportsTab({required this.records});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: records.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final r = records[records.length - 1 - i]; // newest first
        final score = r['overall_score'] as int? ?? 0;
        final status = r['overall_status'] as String? ?? 'normal';
        final docType = r['document_type'] as String? ?? '';
        final date = r['analysed_at'] as String? ?? '';

        Color statusColor;
        switch (status) {
          case 'good':
            statusColor = const Color(0xFF16A34A);
            break;
          case 'attention_needed':
            statusColor = const Color(0xFFD97706);
            break;
          case 'critical':
            statusColor = const Color(0xFFDC2626);
            break;
          default:
            statusColor = const Color(0xFF0284C7);
        }

        String formattedDate = '';
        try {
          final d = DateTime.parse(date);
          formattedDate =
              '${d.day}/${d.month}/${d.year}  ${d.hour}:${d.minute.toString().padLeft(2, '0')}';
        } catch (_) {
          formattedDate = date;
        }

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              // Score circle
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: statusColor.withValues(alpha: 0.3), width: 1.5),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$score',
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '/100',
                      style: TextStyle(color: statusColor, fontSize: 9),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      docType.replaceAll('_', ' ').toUpperCase(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formattedDate,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF94A3B8)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      r['summary'] as String? ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  status.replaceAll('_', ' '),
                  style: TextStyle(
                      color: statusColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─── Compare Tab ─────────────────────────────────────────────────────────────

class _CompareTab extends StatelessWidget {
  final ComparativeAnalysis? comparison;
  final bool isLoading;
  final VoidCallback onRefresh;

  const _CompareTab({
    required this.comparison,
    required this.isLoading,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('AI is comparing your reports…',
                style: TextStyle(color: Color(0xFF94A3B8))),
          ],
        ),
      );
    }

    if (comparison == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.compare, size: 48, color: Color(0xFFCBD5E1)),
            const SizedBox(height: 16),
            const Text('Tap to compare all your reports',
                style: TextStyle(color: Color(0xFF94A3B8))),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Run Comparison'),
              onPressed: onRefresh,
            ),
          ],
        ),
      );
    }

    if (comparison!.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.error_outline, size: 48, color: Color(0xFFEF5350)),
            const SizedBox(height: 16),
            Text(comparison!.errorMessage ?? 'Comparison failed',
                textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: onRefresh, child: const Text('Retry')),
          ]),
        ),
      );
    }

    final c = comparison!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _VerdictCard(comparison: c),
        const SizedBox(height: 14),
        _ScoreChangeCard(comparison: c),
        const SizedBox(height: 14),
        _ThreeColumnSummary(comparison: c),
        const SizedBox(height: 14),
        if (c.metricTrends.isNotEmpty) ...[
          const _SectionLabel('Metric by Metric'),
          const SizedBox(height: 8),
          ...c.metricTrends.map((t) => _MetricTrendRow(trend: t)),
          const SizedBox(height: 14),
        ],
        if (c.actionItems.isNotEmpty) ...[
          const _SectionLabel('Action Items'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: c.actionItems
                  .asMap()
                  .entries
                  .map(
                    (e) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1565C0)
                                  .withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '${e.key + 1}',
                                style: const TextStyle(
                                  color: Color(0xFF1565C0),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(e.value,
                                style:
                                    const TextStyle(fontSize: 14, height: 1.5)),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (c.doctorAdvice.isNotEmpty) ...[
          const _SectionLabel('Talk to Your Doctor'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7ED),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.medical_information,
                    color: Colors.orange, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(c.doctorAdvice,
                      style: const TextStyle(fontSize: 14, height: 1.6)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        OutlinedButton.icon(
          icon: const Icon(Icons.refresh),
          label: const Text('Re-run Comparison'),
          onPressed: onRefresh,
        ),
        const SizedBox(height: 32),
      ],
    );
  }
}

class _VerdictCard extends StatelessWidget {
  final ComparativeAnalysis comparison;
  const _VerdictCard({required this.comparison});

  Map<String, dynamic> get _verdictStyle {
    switch (comparison.verdict) {
      case 'significantly_improving':
        return {
          'emoji': '🚀',
          'label': 'Significantly Improving',
          'color': const Color(0xFF16A34A),
        };
      case 'improving':
        return {
          'emoji': '📈',
          'label': 'Improving',
          'color': const Color(0xFF0284C7),
        };
      case 'stable':
        return {
          'emoji': '➡️',
          'label': 'Stable',
          'color': const Color(0xFF64748B),
        };
      case 'mixed':
        return {
          'emoji': '📊',
          'label': 'Mixed Progress',
          'color': const Color(0xFFD97706),
        };
      case 'needs_attention':
        return {
          'emoji': '⚠️',
          'label': 'Needs Attention',
          'color': const Color(0xFFDC2626),
        };
      default:
        return {
          'emoji': '📊',
          'label': 'Unknown',
          'color': const Color(0xFF64748B),
        };
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = _verdictStyle;
    final color = style['color'] as Color;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Text(style['emoji'] as String, style: const TextStyle(fontSize: 36)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  style['label'] as String,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  comparison.verdictExplanation,
                  style: const TextStyle(fontSize: 13, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScoreChangeCard extends StatelessWidget {
  final ComparativeAnalysis comparison;
  const _ScoreChangeCard({required this.comparison});

  @override
  Widget build(BuildContext context) {
    final change = comparison.scoreChange;
    final isPos = change >= 0;
    final color = isPos ? const Color(0xFF16A34A) : const Color(0xFFDC2626);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(children: [
              const Text('First Report',
                  style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
              const SizedBox(height: 4),
              Text(
                '${comparison.healthScoreStart}',
                style:
                    const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
              ),
              const Text('/100',
                  style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
            ]),
          ),
          Column(children: [
            Icon(
              isPos ? Icons.trending_up : Icons.trending_down,
              color: color,
              size: 28,
            ),
            Text(
              '${isPos ? '+' : ''}$change',
              style: TextStyle(
                  color: color, fontWeight: FontWeight.w700, fontSize: 16),
            ),
          ]),
          Expanded(
            child: Column(children: [
              const Text('Latest Report',
                  style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
              const SizedBox(height: 4),
              Text(
                '${comparison.healthScoreLatest}',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              const Text('/100',
                  style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
            ]),
          ),
        ],
      ),
    );
  }
}

class _ThreeColumnSummary extends StatelessWidget {
  final ComparativeAnalysis comparison;
  const _ThreeColumnSummary({required this.comparison});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _AreaColumn(
            title: '✅ Improving',
            items: comparison.improvingAreas,
            color: const Color(0xFF16A34A),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _AreaColumn(
            title: '📊 Stable',
            items: comparison.stableAreas,
            color: const Color(0xFF0284C7),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _AreaColumn(
            title: '⚠️ Worsening',
            items: comparison.worseningAreas,
            color: const Color(0xFFDC2626),
          ),
        ),
      ],
    );
  }
}

class _AreaColumn extends StatelessWidget {
  final String title;
  final List<String> items;
  final Color color;
  const _AreaColumn(
      {required this.title, required this.items, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
                color: color, fontWeight: FontWeight.w700, fontSize: 11),
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Text('None', style: TextStyle(color: color, fontSize: 11))
          else
            ...items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '• $item',
                  style:
                      const TextStyle(fontSize: 11, color: Color(0xFF475569)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MetricTrendRow extends StatelessWidget {
  final MetricTrend trend;
  const _MetricTrendRow({required this.trend});

  Color get _color {
    switch (trend.trend) {
      case 'improving':
        return const Color(0xFF16A34A);
      case 'worsening':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF0284C7);
    }
  }

  IconData get _icon {
    switch (trend.trend) {
      case 'improving':
        return Icons.trending_up;
      case 'worsening':
        return Icons.trending_down;
      default:
        return Icons.trending_flat;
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
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Icon(_icon, color: _color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trend.metricName,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 13),
                ),
                Text(
                  trend.explanation,
                  style:
                      const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                trend.firstValue,
                style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF94A3B8),
                    decoration: TextDecoration.lineThrough),
              ),
              Text(
                trend.latestValue,
                style: TextStyle(
                    color: _color, fontWeight: FontWeight.w700, fontSize: 13),
              ),
              Text(
                '${trend.changePct >= 0 ? '+' : ''}${trend.changePct.toStringAsFixed(1)}%',
                style: TextStyle(color: _color, fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel(this.label);

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: Color(0xFF64748B),
        letterSpacing: 1,
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  const _ErrorView({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.error_outline, size: 48, color: Color(0xFFEF5350)),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.bar_chart, size: 64, color: Color(0xFFCBD5E1)),
          SizedBox(height: 16),
          Text('No health reports yet',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          SizedBox(height: 8),
          Text('Upload and analyse a medical report\nto see your trends here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF94A3B8), height: 1.5)),
        ],
      ),
    );
  }
}
