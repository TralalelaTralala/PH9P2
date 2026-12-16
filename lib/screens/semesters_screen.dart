import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/database_service.dart';
import '../services/grade_calculator.dart';
import '../widgets/common.dart';
import 'course_screen.dart';
import 'forms.dart';
import 'search_screen.dart';
import 'semester_screen.dart';
import 'statistics_screen.dart';

/// Головний екран: семестри з GPA, загальний GPA, найближчі дедлайни.
class SemestersScreen extends StatefulWidget {
  const SemestersScreen({super.key});

  @override
  State<SemestersScreen> createState() => _SemestersScreenState();
}

class _SemestersScreenState extends State<SemestersScreen> {
  final _db = DatabaseService.instance;
  bool _loading = true;
  List<Semester> _semesters = [];
  Map<int, List<CourseSummary>> _bySemester = {};
  List<CourseSummary> _all = [];
  Semester? _current;
  List<(Assignment, Course)> _upcoming = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final semesters = await _db.getSemesters();
      final all = await _db.getCourseSummaries();
      final current = await _db.getCurrentSemester();
      final upcoming = current == null ? <(Assignment, Course)>[] : await _db.upcomingAssignments(current.id!);
      final by = <int, List<CourseSummary>>{};
      for (final c in all) {
        by.putIfAbsent(c.course.semesterId, () => []).add(c);
      }
      if (!mounted) return;
      setState(() {
        _semesters = semesters;
        _all = all;
        _bySemester = by;
        _current = current;
        _upcoming = upcoming;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      showError(context, e);
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  Future<void> _onMenu(String action, Semester s) async {
    switch (action) {
      case 'edit':
        await _open(SemesterForm(semester: s));
      case 'current':
        if (await runSafe(context, () => _db.setCurrentSemester(s.id!), success: '«${s.name}» тепер поточний')) {
          _load();
        }
      case 'delete':
        final n = _bySemester[s.id]?.length ?? 0;
        if (await confirmDelete(context, 'Видалити семестр?',
                '«${s.name}» і всі його курси ($n), завдання та відвідуваність буде видалено (ON DELETE CASCADE).') &&
            mounted) {
          if (await runSafe(context, () => _db.deleteSemester(s.id!), success: 'Семестр видалено')) _load();
        }
    }
  }

  Future<void> _seed() async {
    if (await runSafe(context, _db.seedDemoData, success: 'Демо-дані додано')) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Мої оцінки'),
        actions: [
          IconButton(
            tooltip: 'Пошук курсів',
            icon: const Icon(Icons.search),
            onPressed: () => _open(const SearchScreen()),
          ),
          IconButton(
            tooltip: 'Статистика',
            icon: const Icon(Icons.bar_chart),
            onPressed: () => _open(const StatisticsScreen()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(const SemesterForm()),
        icon: const Icon(Icons.add),
        label: const Text('Семестр'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _semesters.isEmpty
              ? _empty()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                    children: [
                      _summaryCard(),
                      if (_upcoming.isNotEmpty) _deadlinesCard(),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(4, 16, 4, 8),
                        child: Text('Семестри', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      ),
                      for (final s in _semesters) _semesterTile(s),
                    ],
                  ),
                ),
    );
  }

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.school_outlined, size: 80, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              const Text('Семестрів поки немає', style: TextStyle(fontSize: 18)),
              const SizedBox(height: 8),
              const Text('Додайте семестр кнопкою нижче або завантажте приклад.', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _seed,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Завантажити демо-дані'),
              ),
            ],
          ),
        ),
      );

  Widget _summaryCard() {
    final gpa = GradeCalculator.gpa(_all);
    final credits = _all
        .where((c) => GradeCalculator.currentGrade(c.stats) != null)
        .fold<int>(0, (s, c) => s + c.course.credits);
    final curGpa = _current == null ? null : GradeCalculator.gpa(_bySemester[_current!.id] ?? []);
    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                StatTile(label: 'Загальний GPA', value: fmtGpa(gpa), color: gpaColor(gpa)),
                StatTile(label: 'Поточний семестр', value: fmtGpa(curGpa), color: gpaColor(curGpa)),
                StatTile(label: 'Кредитів', value: '$credits'),
              ],
            ),
            if (_current != null) ...[
              const Divider(height: 24),
              InkWell(
                onTap: () => _open(SemesterScreen(semesterId: _current!.id!)),
                child: Row(
                  children: [
                    const Icon(Icons.event_available, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Зараз: ${_current!.name} (${fmtDate(_current!.startDate)} - ${fmtDate(_current!.endDate)})'),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _deadlinesCard() {
    final today = DateTime.now();
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(children: [
              Icon(Icons.alarm, size: 20),
              SizedBox(width: 8),
              Text('Найближчі дедлайни', style: TextStyle(fontWeight: FontWeight.bold)),
            ]),
          ),
          for (final (a, c) in _upcoming)
            ListTile(
              dense: true,
              leading: Icon(a.type.icon, color: c.colorValue),
              title: Text('${a.name} · ${c.code}'),
              subtitle: Text('${fmtDate(a.dueDate)} · вага ${a.weight.toStringAsFixed(0)} %'),
              trailing: Text('через ${a.dueDate.difference(DateTime(today.year, today.month, today.day)).inDays} дн.'),
              onTap: () => _open(CourseScreen(courseId: c.id!)),
            ),
        ],
      ),
    );
  }

  Widget _semesterTile(Semester s) {
    final courses = _bySemester[s.id] ?? [];
    final gpa = GradeCalculator.gpa(courses);
    final credits = courses.fold<int>(0, (sum, c) => sum + c.course.credits);
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
        leading: CircleAvatar(
          radius: 26,
          backgroundColor: gpaColor(gpa).withValues(alpha: .15),
          child: Text(fmtGpa(gpa),
              style: TextStyle(color: gpaColor(gpa), fontWeight: FontWeight.bold, fontSize: 13)),
        ),
        title: Row(
          children: [
            Flexible(child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600))),
            if (s.isCurrent) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text('поточний', style: TextStyle(color: Colors.white, fontSize: 11)),
              ),
            ],
          ],
        ),
        subtitle: Text('${fmtDate(s.startDate)} - ${fmtDate(s.endDate)}\n'
            '${courses.length} курсів · $credits кредитів'),
        isThreeLine: true,
        onTap: () => _open(SemesterScreen(semesterId: s.id!)),
        trailing: PopupMenuButton<String>(
          tooltip: 'Дії',
          onSelected: (v) => _onMenu(v, s),
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'edit', child: Text('Редагувати')),
            if (!s.isCurrent) const PopupMenuItem(value: 'current', child: Text('Зробити поточним')),
            const PopupMenuItem(value: 'delete', child: Text('Видалити')),
          ],
        ),
      ),
    );
  }
}
