import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/database_service.dart';
import '../services/grade_calculator.dart';
import '../widgets/common.dart';
import 'calculator_screen.dart';
import 'forms.dart';

/// Деталі курсу: поточна оцінка, завдання, відвідуваність.
class CourseScreen extends StatefulWidget {
  final int courseId;
  const CourseScreen({super.key, required this.courseId});

  @override
  State<CourseScreen> createState() => _CourseScreenState();
}

class _CourseScreenState extends State<CourseScreen> {
  final _db = DatabaseService.instance;
  CourseSummary? _summary;
  List<Assignment> _assignments = [];
  List<Attendance> _attendance = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await _db.getCourseSummary(widget.courseId);
      final a = await _db.getAssignments(widget.courseId);
      final t = await _db.getAttendance(widget.courseId);
      if (!mounted) return;
      setState(() {
        _summary = s;
        _assignments = a;
        _attendance = t;
        _loading = false;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  Future<void> _deleteAssignment(Assignment a) async {
    if (await confirmDelete(context, 'Видалити завдання?', '«${a.name}» буде видалено.') && mounted) {
      if (await runSafe(context, () => _db.deleteAssignment(a.id!), success: 'Завдання видалено')) _load();
    }
  }

  Future<void> _mark(AttendanceStatus s, [DateTime? date]) async {
    final d = date ?? DateTime.now();
    if (await runSafe(context, () => _db.markAttendance(widget.courseId, d, s),
        success: '${fmtDate(d)}: ${s.label}')) {
      _load();
    }
  }

  Future<void> _markOtherDay() async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (d == null || !mounted) return;
    final s = await showModalBottomSheet<AttendanceStatus>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final st in AttendanceStatus.values)
              ListTile(
                leading: Icon(st.icon, color: st.color),
                title: Text(st.label),
                onTap: () => Navigator.pop(ctx, st),
              ),
          ],
        ),
      ),
    );
    if (s != null) _mark(s, d);
  }

  @override
  Widget build(BuildContext context) {
    final cs = _summary;
    if (_loading || cs == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: _loading ? const CircularProgressIndicator() : const Text('Курс не знайдено')),
      );
    }
    final c = cs.course;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(c.name),
          backgroundColor: c.colorValue.withValues(alpha: .15),
          actions: [
            IconButton(
              tooltip: 'Калькулятор оцінок',
              icon: const Icon(Icons.calculate_outlined),
              onPressed: () => _open(CalculatorScreen(courseId: c.id!)),
            ),
            IconButton(
              tooltip: 'Редагувати курс',
              icon: const Icon(Icons.edit),
              onPressed: () => _open(CourseForm(semesterId: c.semesterId, course: c)),
            ),
          ],
          bottom: const TabBar(tabs: [
            Tab(icon: Icon(Icons.assignment), text: 'Завдання'),
            Tab(icon: Icon(Icons.event_available), text: 'Відвідуваність'),
          ]),
        ),
        floatingActionButton: Builder(
          builder: (ctx) => FloatingActionButton.extended(
            onPressed: () => _open(AssignmentForm(courseId: c.id!)),
            icon: const Icon(Icons.add),
            label: const Text('Завдання'),
          ),
        ),
        body: TabBarView(children: [_assignmentsTab(cs), _attendanceTab(cs)]),
      ),
    );
  }

  Widget _header(CourseSummary cs) {
    final c = cs.course;
    final grade = GradeCalculator.currentGrade(cs.stats);
    final needed = GradeCalculator.neededScore(cs.stats, c.targetGrade);
    final att = GradeCalculator.attendancePercent(cs.stats);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                GradeBadge(percent: grade, size: 64),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Поточна оцінка', style: Theme.of(context).textTheme.bodySmall),
                      Text(fmtPct(grade),
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(color: gradeColor(grade), fontWeight: FontWeight.bold)),
                      Text('${c.code} · ${c.credits} кр. · ${c.instructor}',
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: cs.stats.totalWeight == 0 ? 0 : cs.stats.gradedWeight / 100,
                minHeight: 8,
                color: c.colorValue,
              ),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Оцінено ${cs.stats.gradedWeight.toStringAsFixed(0)} % з ${cs.stats.totalWeight.toStringAsFixed(0)} % ваги'
                ' · ${cs.stats.gradedCount}/${cs.stats.assignmentCount} завдань',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const Divider(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                StatTile(
                    icon: Icons.flag,
                    label: 'Ціль',
                    value: '${c.targetGrade.toStringAsFixed(0)} %'),
                StatTile(
                  icon: Icons.trending_up,
                  label: 'Треба на решті',
                  value: needed == null ? '-' : '${needed.toStringAsFixed(0)} %',
                  color: needed == null
                      ? null
                      : needed > 100
                          ? Colors.red.shade700
                          : needed <= 0
                              ? Colors.green.shade700
                              : null,
                ),
                StatTile(
                    icon: Icons.event_available,
                    label: 'Відвідуваність',
                    value: att == null ? '-' : '${att.toStringAsFixed(0)} %',
                    color: att == null ? null : gradeColor(att)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _assignmentsTab(CourseSummary cs) => ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
        children: [
          _header(cs),
          if (_assignments.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Завдань ще немає', textAlign: TextAlign.center),
            ),
          for (final a in _assignments)
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: cs.course.colorValue.withValues(alpha: .15),
                  child: Icon(a.type.icon, color: cs.course.colorValue),
                ),
                title: Text(a.name),
                subtitle: Text('${a.type.label} · вага ${a.weight.toStringAsFixed(0)} % · до ${fmtDate(a.dueDate)}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          a.isGraded
                              ? '${_n(a.earnedScore!)}/${_n(a.maxScore)}'
                              : '?/${_n(a.maxScore)}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(a.isGraded ? fmtPct(a.percent) : 'не оцінено',
                            style: TextStyle(fontSize: 12, color: gradeColor(a.percent))),
                      ],
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Дії із завданням',
                      onSelected: (v) => v == 'edit'
                          ? _open(AssignmentForm(courseId: a.courseId, assignment: a))
                          : _deleteAssignment(a),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Редагувати')),
                        PopupMenuItem(value: 'delete', child: Text('Видалити')),
                      ],
                    ),
                  ],
                ),
                onTap: () => _open(AssignmentForm(courseId: a.courseId, assignment: a)),
              ),
            ),
        ],
      );

  Widget _attendanceTab(CourseSummary cs) {
    final s = cs.stats;
    final att = GradeCalculator.attendancePercent(s);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(att == null ? 'Немає відміток' : '${att.toStringAsFixed(1)} %',
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(color: gradeColor(att), fontWeight: FontWeight.bold)),
                const Text('відвідуваність (присутній + запізнився)'),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    StatTile(label: 'Присутній', value: '${s.presentCount}', color: Colors.green.shade700),
                    StatTile(label: 'Запізнився', value: '${s.lateCount}', color: Colors.orange.shade800),
                    StatTile(label: 'Відсутній', value: '${s.absentCount}', color: Colors.red.shade700),
                    StatTile(label: 'Усього', value: '${s.attendanceTotal}'),
                  ],
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Відмітити сьогодні (${fmtDate(DateTime.now())})',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final st in AttendanceStatus.values)
                      FilledButton.tonalIcon(
                        onPressed: () => _mark(st),
                        icon: Icon(st.icon, color: st.color),
                        label: Text(st.label),
                      ),
                    TextButton.icon(
                      onPressed: _markOtherDay,
                      icon: const Icon(Icons.calendar_month),
                      label: const Text('Інша дата'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        for (final a in _attendance)
          ListTile(
            leading: Icon(a.status.icon, color: a.status.color),
            title: Text(fmtDate(a.date)),
            subtitle: Text(a.status.label),
            trailing: IconButton(
              tooltip: 'Видалити відмітку',
              icon: const Icon(Icons.close),
              onPressed: () async {
                if (await runSafe(context, () => _db.deleteAttendance(a.id!))) _load();
              },
            ),
          ),
      ],
    );
  }

  static String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}
