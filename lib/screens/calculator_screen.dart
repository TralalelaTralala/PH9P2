import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/database_service.dart';
import '../services/grade_calculator.dart';
import '../widgets/common.dart';

/// What-if калькулятор: гіпотетичні бали за неоцінені завдання.
class CalculatorScreen extends StatefulWidget {
  final int courseId;
  const CalculatorScreen({super.key, required this.courseId});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  CourseSummary? _summary;
  List<Assignment> _items = [];
  final Map<int, double> _hypo = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final db = DatabaseService.instance;
      final s = await db.getCourseSummary(widget.courseId);
      final items = await db.getAssignments(widget.courseId);
      if (!mounted || s == null) return;
      setState(() {
        _summary = s;
        _items = items;
        for (final a in items.where((a) => !a.isGraded)) {
          _hypo[a.id!] = (a.maxScore * s.course.targetGrade / 100).roundToDouble().clamp(0, a.maxScore);
        }
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    if (s == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    final current = GradeCalculator.currentGrade(s.stats);
    final projected = GradeCalculator.projectedGrade(_items, _hypo);
    final pending = _items.where((a) => !a.isGraded).toList();
    final graded = _items.where((a) => a.isGraded).toList();

    return Scaffold(
      appBar: AppBar(title: Text('Калькулятор: ${s.course.code}')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  StatTile(label: 'Зараз', value: fmtPct(current), color: gradeColor(current)),
                  const Icon(Icons.arrow_forward),
                  StatTile(label: 'Прогноз', value: fmtPct(projected), color: gradeColor(projected)),
                  Column(children: [
                    GradeBadge(percent: projected, size: 52),
                    const SizedBox(height: 4),
                    Text(projected == null ? '' : '${GradeCalculator.gradePoints(projected).toStringAsFixed(1)} / 4.0',
                        style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Скільки треба в середньому на решті завдань',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  if (pending.isEmpty)
                    const Text('Усі завдання вже оцінені - підсумок відомий.')
                  else
                    for (final (target, label) in [
                      (s.course.targetGrade, 'Ціль ${s.course.targetGrade.toStringAsFixed(0)} %'),
                      (93.0, 'A (93 %)'),
                      (83.0, 'B (83 %)'),
                      (73.0, 'C (73 %)'),
                    ])
                      _neededRow(label, GradeCalculator.neededScore(s.stats, target)),
                ],
              ),
            ),
          ),
          if (pending.isNotEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 12, 4, 4),
              child: Text('Гіпотетичні бали', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
          for (final a in pending) _slider(a),
          if (graded.isNotEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 12, 4, 4),
              child: Text('Вже оцінено', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
          for (final a in graded)
            ListTile(
              dense: true,
              leading: Icon(a.type.icon),
              title: Text(a.name),
              subtitle: Text('вага ${a.weight.toStringAsFixed(0)} %'),
              trailing: Text('${a.earnedScore!.toStringAsFixed(0)}/${a.maxScore.toStringAsFixed(0)} · ${fmtPct(a.percent)}'),
            ),
        ],
      ),
    );
  }

  Widget _neededRow(String label, double? needed) {
    String text;
    Color? color;
    if (needed == null) {
      text = '-';
    } else if (needed > 100) {
      text = '${needed.toStringAsFixed(0)} % - недосяжно';
      color = Colors.red.shade700;
    } else if (needed <= 0) {
      text = 'вже гарантовано';
      color = Colors.green.shade700;
    } else {
      text = '${needed.toStringAsFixed(1)} %';
      color = gradeColor(100 - needed + 60);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(text, style: TextStyle(fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Widget _slider(Assignment a) {
    final v = _hypo[a.id!] ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(a.type.icon, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text('${a.name} (вага ${a.weight.toStringAsFixed(0)} %)')),
                Text('${v.toStringAsFixed(0)}/${a.maxScore.toStringAsFixed(0)}',
                    style: TextStyle(fontWeight: FontWeight.bold, color: gradeColor(v / a.maxScore * 100))),
              ],
            ),
            Slider(
              value: v,
              min: 0,
              max: a.maxScore,
              divisions: a.maxScore.round().clamp(1, 200),
              label: v.toStringAsFixed(0),
              onChanged: (nv) => setState(() => _hypo[a.id!] = nv),
            ),
          ],
        ),
      ),
    );
  }
}
