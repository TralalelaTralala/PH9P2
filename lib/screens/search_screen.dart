import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/database_service.dart';
import '../services/grade_calculator.dart';
import '../widgets/common.dart';
import 'course_screen.dart';

/// Пошук курсів у всіх семестрах (SQL LIKE).
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();
  List<(CourseSummary, String)> _results = [];
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search(String q) async {
    final my = ++_seq;
    try {
      final r = await DatabaseService.instance.searchCourses(q);
      if (mounted && my == _seq) setState(() => _results = r);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: TextField(
            controller: _ctrl,
            autofocus: true,
            onChanged: _search,
            decoration: const InputDecoration(
              hintText: 'Назва, код або викладач',
              border: InputBorder.none,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Очистити',
              icon: const Icon(Icons.clear),
              onPressed: () {
                _ctrl.clear();
                _search('');
              },
            ),
          ],
        ),
        body: _results.isEmpty
            ? const Center(child: Text('Нічого не знайдено'))
            : ListView.separated(
                itemCount: _results.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final (cs, semester) = _results[i];
                  final g = GradeCalculator.currentGrade(cs.stats);
                  return ListTile(
                    leading: GradeBadge(percent: g, size: 40),
                    title: Text(cs.course.name),
                    subtitle: Text('${cs.course.code} · $semester · ${cs.course.instructor}'),
                    trailing: Text(fmtPct(g), style: TextStyle(color: gradeColor(g), fontWeight: FontWeight.bold)),
                    onTap: () async {
                      await Navigator.push(
                          context, MaterialPageRoute(builder: (_) => CourseScreen(courseId: cs.course.id!)));
                      _search(_ctrl.text);
                    },
                  );
                },
              ),
      );
}
