import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/database_service.dart';
import '../services/grade_calculator.dart';
import '../widgets/common.dart';
import 'course_screen.dart';
import 'forms.dart';

/// Курси семестру з поточними оцінками.
class SemesterScreen extends StatefulWidget {
  final int semesterId;
  const SemesterScreen({super.key, required this.semesterId});

  @override
  State<SemesterScreen> createState() => _SemesterScreenState();
}

class _SemesterScreenState extends State<SemesterScreen> {
  final _db = DatabaseService.instance;
  Semester? _semester;
  List<CourseSummary> _courses = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await _db.getSemester(widget.semesterId);
      final c = await _db.getCourseSummaries(semesterId: widget.semesterId);
      if (!mounted) return;
      setState(() {
        _semester = s;
        _courses = c;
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

  Future<void> _delete(Course c) async {
    if (await confirmDelete(context, 'Видалити курс?',
            '«${c.name}» разом із завданнями та відвідуваністю буде видалено.') &&
        mounted) {
      if (await runSafe(context, () => _db.deleteCourse(c.id!), success: 'Курс видалено')) _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _semester;
    final gpa = GradeCalculator.gpa(_courses);
    final credits = _courses.fold<int>(0, (sum, c) => sum + c.course.credits);

    return Scaffold(
      appBar: AppBar(title: Text(s?.name ?? 'Семестр')),
      floatingActionButton: s == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _open(CourseForm(semesterId: s.id!)),
              icon: const Icon(Icons.add),
              label: const Text('Курс'),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : s == null
              ? const Center(child: Text('Семестр не знайдено'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                  children: [
                    Card(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            StatTile(label: 'GPA семестру', value: fmtGpa(gpa), color: gpaColor(gpa)),
                            StatTile(label: 'Курсів', value: '${_courses.length}'),
                            StatTile(label: 'Кредитів', value: '$credits'),
                          ],
                        ),
                      ),
                    ),
                    if (_courses.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Text('Курсів ще немає. Натисніть «Курс», щоб додати.', textAlign: TextAlign.center),
                      ),
                    for (final c in _courses) _courseTile(c),
                  ],
                ),
    );
  }

  Widget _courseTile(CourseSummary cs) {
    final c = cs.course;
    final grade = GradeCalculator.currentGrade(cs.stats);
    final att = GradeCalculator.attendancePercent(cs.stats);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 6, color: c.colorValue),
            Expanded(
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                leading: GradeBadge(percent: grade),
                title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  '${c.code} · ${c.credits} кр. · ${fmtPct(grade)}'
                  '${att != null ? '\nВідвідуваність ${att.toStringAsFixed(0)} %' : ''}',
                ),
                isThreeLine: att != null,
                onTap: () => _open(CourseScreen(courseId: c.id!)),
                trailing: PopupMenuButton<String>(
                  tooltip: 'Дії з курсом',
                  onSelected: (v) => v == 'edit'
                      ? _open(CourseForm(semesterId: c.semesterId, course: c))
                      : _delete(c),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Редагувати')),
                    PopupMenuItem(value: 'delete', child: Text('Видалити')),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
