import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/database_service.dart';
import '../services/grade_calculator.dart';
import '../widgets/common.dart';

/// Статистика: GPA по семестрах (лінійний графік), розподіл оцінок,
/// середні бали за типом завдань, загальні агрегати.
class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  bool _loading = true;
  List<(Semester, double?)> _trend = [];
  Map<String, int> _distribution = {};
  List<(AssignmentType, double, int)> _byType = [];
  Map<String, num> _totals = {};
  double? _cumulative;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final db = DatabaseService.instance;
      final semesters = (await db.getSemesters()).reversed.toList(); // від старих до нових
      final all = await db.getCourseSummaries();
      final trend = [
        for (final s in semesters) (s, GradeCalculator.gpa(all.where((c) => c.course.semesterId == s.id))),
      ];
      final dist = {for (final l in ['A', 'B', 'C', 'D', 'F']) l: 0};
      for (final c in all) {
        final g = GradeCalculator.currentGrade(c.stats);
        if (g != null) dist[GradeCalculator.letterGroup(g)] = dist[GradeCalculator.letterGroup(g)]! + 1;
      }
      final byType = await db.averageByType();
      final totals = await db.overallTotals();
      if (!mounted) return;
      setState(() {
        _trend = trend;
        _distribution = dist;
        _byType = byType;
        _totals = totals;
        _cumulative = GradeCalculator.gpa(all);
        _loading = false;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Статистика')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  _totalsCard(),
                  _section('Динаміка GPA по семестрах', _gpaChart()),
                  _section('Розподіл оцінок за курси', _distributionChart()),
                  _section('Середній бал за типом завдань', _byTypeList()),
                ],
              ),
      );

  Widget _section(String title, Widget child) => Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 16),
              child,
            ],
          ),
        ),
      );

  Widget _totalsCard() => Card(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  StatTile(label: 'Загальний GPA', value: fmtGpa(_cumulative), color: gpaColor(_cumulative)),
                  StatTile(label: 'Середній бал (AVG)', value: fmtPct((_totals['avg_score'] ?? 0).toDouble())),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  StatTile(label: 'Семестрів', value: '${_totals['semesters']}'),
                  StatTile(label: 'Курсів', value: '${_totals['courses']}'),
                  StatTile(label: 'Кредитів (SUM)', value: '${_totals['credits']}'),
                  StatTile(label: 'Оцінено', value: '${_totals['graded']}/${_totals['assignments']}'),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _gpaChart() {
    final points = <FlSpot>[
      for (var i = 0; i < _trend.length; i++)
        if (_trend[i].$2 != null) FlSpot(i.toDouble(), double.parse(_trend[i].$2!.toStringAsFixed(2))),
    ];
    if (points.isEmpty) return const Text('Немає даних');
    final color = Theme.of(context).colorScheme.primary;
    return SizedBox(
      height: 220,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: 4,
          minX: -0.3,
          maxX: _trend.length - 0.7,
          gridData: const FlGridData(drawVerticalLine: false, horizontalInterval: 1),
          borderData: FlBorderData(show: false),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(
                    '${_trend[s.x.toInt()].$1.name}\nGPA ${s.y.toStringAsFixed(2)}',
                    const TextStyle(color: Colors.white),
                  ),
              ],
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 1,
                reservedSize: 28,
                getTitlesWidget: (v, meta) => SideTitleWidget(meta: meta, child: Text(v.toStringAsFixed(0))),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 1,
                reservedSize: 32,
                getTitlesWidget: (v, meta) {
                  final i = v.round();
                  if (i < 0 || i >= _trend.length || (v - i).abs() > .01) return const SizedBox();
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(_trend[i].$1.name, style: const TextStyle(fontSize: 11)),
                  );
                },
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: points,
              isCurved: true,
              curveSmoothness: .25,
              color: color,
              barWidth: 3,
              dotData: FlDotData(
                getDotPainter: (s, _, _, _) =>
                    FlDotCirclePainter(radius: 5, color: gpaColor(s.y), strokeColor: Colors.white, strokeWidth: 2),
              ),
              belowBarData: BarAreaData(show: true, color: color.withValues(alpha: .12)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _distributionChart() {
    const colors = {
      'A': Color(0xFF2E7D32),
      'B': Color(0xFF689F38),
      'C': Color(0xFFF9A825),
      'D': Color(0xFFEF6C00),
      'F': Color(0xFFC62828),
    };
    final letters = _distribution.keys.toList();
    final maxY = (_distribution.values.fold<int>(0, (a, b) => a > b ? a : b) + 1).toDouble();
    return SizedBox(
      height: 200,
      child: BarChart(
        BarChartData(
          maxY: maxY,
          gridData: const FlGridData(drawVerticalLine: false, horizontalInterval: 1),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 1,
                reservedSize: 28,
                getTitlesWidget: (v, meta) => SideTitleWidget(meta: meta, child: Text(v.toStringAsFixed(0))),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (v, meta) => SideTitleWidget(
                  meta: meta,
                  child: Text(letters[v.toInt()], style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < letters.length; i++)
              BarChartGroupData(x: i, barRods: [
                BarChartRodData(
                  toY: _distribution[letters[i]]!.toDouble(),
                  color: colors[letters[i]],
                  width: 28,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                ),
              ]),
          ],
        ),
      ),
    );
  }

  Widget _byTypeList() {
    if (_byType.isEmpty) return const Text('Немає оцінених завдань');
    return Column(
      children: [
        for (final (type, avg, count) in _byType)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(type.icon, size: 20),
                const SizedBox(width: 8),
                SizedBox(width: 64, child: Text(type.label)),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: avg / 100, minHeight: 10, color: gradeColor(avg)),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 90,
                  child: Text('${avg.toStringAsFixed(1)} % ($count)', textAlign: TextAlign.right),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
