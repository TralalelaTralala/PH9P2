import 'package:flutter_test/flutter_test.dart';
import 'package:grade_tracker/models/models.dart';
import 'package:grade_tracker/services/database_service.dart';
import 'package:grade_tracker/services/grade_calculator.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  final db = DatabaseService.instance;

  setUp(() async {
    await db.close();
    db.factoryOverride = databaseFactoryFfi;
    db.pathOverride = inMemoryDatabasePath;
    await db.init();
  });

  tearDown(() => db.close());

  test('singleton', () {
    expect(identical(DatabaseService.instance, db), isTrue);
  });

  test('CRUD semesters / courses / assignments', () async {
    final sid = await db.saveSemester(Semester(
        name: 'S1', startDate: DateTime(2026, 9, 1), endDate: DateTime(2026, 12, 31), isCurrent: true));
    final cid = await db.saveCourse(Course(semesterId: sid, name: 'Math', code: 'M1', credits: 5));
    await db.saveAssignment(Assignment(
        courseId: cid, name: 'HW', type: AssignmentType.homework, weight: 40,
        maxScore: 50, earnedScore: 45, dueDate: DateTime(2026, 10, 1)));
    await db.saveAssignment(Assignment(
        courseId: cid, name: 'Exam', type: AssignmentType.exam, weight: 60,
        maxScore: 100, dueDate: DateTime(2026, 12, 20)));

    final s = (await db.getCourseSummary(cid))!;
    expect(s.stats.assignmentCount, 2);
    expect(s.stats.gradedCount, 1);
    expect(s.stats.weightedEarned, closeTo(36, 1e-9)); // 45/50*40
    expect(s.stats.gradedWeight, 40);
    expect(s.stats.totalWeight, 100);
    expect(GradeCalculator.currentGrade(s.stats), closeTo(90, 1e-9));
    // Щоб мати 93 % підсумково: (93 - 36) / 60 = 95 %
    expect(GradeCalculator.neededScore(s.stats, 93), closeTo(95, 1e-9));

    // update
    await db.saveCourse(s.course.copyWithName('Math 2'));
    expect((await db.getCourseSummary(cid))!.course.name, 'Math 2');
  });

  test('weights over 100 % are rejected', () async {
    final sid = await db.saveSemester(
        Semester(name: 'S', startDate: DateTime(2026, 1, 1), endDate: DateTime(2026, 6, 1)));
    final cid = await db.saveCourse(Course(semesterId: sid, name: 'X', code: 'X', credits: 3));
    await db.saveAssignment(Assignment(
        courseId: cid, name: 'A', type: AssignmentType.exam, weight: 80, maxScore: 100, dueDate: DateTime(2026)));
    expect(
      () => db.saveAssignment(Assignment(
          courseId: cid, name: 'B', type: AssignmentType.exam, weight: 30, maxScore: 100, dueDate: DateTime(2026))),
      throwsA(isA<DbException>()),
    );
  });

  test('ON DELETE CASCADE removes courses, assignments, attendance', () async {
    await db.seedDemoData();
    final totals = await db.overallTotals();
    expect(totals['semesters'], 3);
    expect(totals['courses'], 9);
    final sem = (await db.getSemesters()).first;
    await db.deleteSemester(sem.id!);
    final after = await db.overallTotals();
    expect(after['semesters'], 2);
    expect(after['courses'], 6);
    final raw = await (await db.database).rawQuery(
        'SELECT COUNT(*) n FROM attendance a LEFT JOIN courses c ON c.id = a.course_id WHERE c.id IS NULL');
    expect(raw.first['n'], 0);
  });

  test('current semester, date filter, transaction for current flag', () async {
    await db.seedDemoData();
    expect((await db.getCurrentSemester())!.name, 'Осінь 2026');
    final spring = (await db.getSemesters()).firstWhere((s) => s.name == 'Весна 2026');
    await db.setCurrentSemester(spring.id!);
    final cur = (await db.getSemesters()).where((s) => s.isCurrent).toList();
    expect(cur.single.name, 'Весна 2026');

    // Без прапорця - за датою
    await (await db.database).update('semesters', {'is_current': 0});
    expect((await db.getCurrentSemester(DateTime(2026, 3, 10)))!.name, 'Весна 2026');

    final fall = (await db.getSemesters()).firstWhere((s) => s.name == 'Осінь 2026');
    final up = await db.upcomingAssignments(fall.id!, from: DateTime(2026, 12, 16));
    expect(up, isNotEmpty);
    expect(up.every((e) => !e.$1.isGraded), isTrue);
  });

  test('attendance, search, stats', () async {
    await db.seedDemoData();
    final mob = (await db.searchCourses('CS305')).single.$1;
    expect(GradeCalculator.attendancePercent(mob.stats), closeTo(14 / 15 * 100, 1e-9));
    await db.markAttendance(mob.course.id!, DateTime(2026, 12, 16), AttendanceStatus.present);
    await db.markAttendance(mob.course.id!, DateTime(2026, 12, 16), AttendanceStatus.late);
    final list = await db.getAttendance(mob.course.id!);
    expect(list.length, 16);
    expect(list.first.status, AttendanceStatus.late);

    final byType = await db.averageByType();
    expect(byType.length, 3);
    final all = await db.getCourseSummaries();
    expect(GradeCalculator.gpa(all), isNotNull);
  });
}

extension on Course {
  Course copyWithName(String n) => Course(
      id: id, semesterId: semesterId, name: n, code: code, credits: credits,
      instructor: instructor, color: color, targetGrade: targetGrade);
}
