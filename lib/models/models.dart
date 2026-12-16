import 'package:flutter/material.dart';

String dateToDb(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
DateTime dateFromDb(String s) => DateTime.parse(s);

/// Семестр.
class Semester {
  final int? id;
  final String name;
  final DateTime startDate;
  final DateTime endDate;
  final bool isCurrent;

  const Semester({
    this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    this.isCurrent = false,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'start_date': dateToDb(startDate),
        'end_date': dateToDb(endDate),
        'is_current': isCurrent ? 1 : 0,
      };

  factory Semester.fromMap(Map<String, Object?> m) => Semester(
        id: m['id'] as int,
        name: m['name'] as String,
        startDate: dateFromDb(m['start_date'] as String),
        endDate: dateFromDb(m['end_date'] as String),
        isCurrent: (m['is_current'] as int) == 1,
      );

  Semester copyWith({String? name, DateTime? startDate, DateTime? endDate, bool? isCurrent}) => Semester(
        id: id,
        name: name ?? this.name,
        startDate: startDate ?? this.startDate,
        endDate: endDate ?? this.endDate,
        isCurrent: isCurrent ?? this.isCurrent,
      );
}

/// Курс (дисципліна) у семестрі.
class Course {
  final int? id;
  final int semesterId;
  final String name;
  final String code;
  final int credits;
  final String instructor;
  final int color;

  /// Цільова оцінка у відсотках (0..100).
  final double targetGrade;

  const Course({
    this.id,
    required this.semesterId,
    required this.name,
    required this.code,
    required this.credits,
    this.instructor = '',
    this.color = 0xFF3F51B5,
    this.targetGrade = 90,
  });

  Color get colorValue => Color(color);

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'semester_id': semesterId,
        'name': name,
        'code': code,
        'credits': credits,
        'instructor': instructor,
        'color': color,
        'target_grade': targetGrade,
      };

  factory Course.fromMap(Map<String, Object?> m) => Course(
        id: m['id'] as int,
        semesterId: m['semester_id'] as int,
        name: m['name'] as String,
        code: m['code'] as String,
        credits: m['credits'] as int,
        instructor: (m['instructor'] as String?) ?? '',
        color: m['color'] as int,
        targetGrade: (m['target_grade'] as num).toDouble(),
      );
}

enum AssignmentType {
  exam('Іспит', Icons.school),
  quiz('Тест', Icons.quiz),
  homework('ДЗ', Icons.edit_note);

  final String label;
  final IconData icon;
  const AssignmentType(this.label, this.icon);

  static AssignmentType fromName(String s) =>
      AssignmentType.values.firstWhere((t) => t.name == s, orElse: () => AssignmentType.homework);
}

/// Завдання курсу. [weight] - відсоток від підсумкової оцінки.
/// [earnedScore] == null означає, що завдання ще не оцінене.
class Assignment {
  final int? id;
  final int courseId;
  final String name;
  final AssignmentType type;
  final double weight;
  final double maxScore;
  final double? earnedScore;
  final DateTime dueDate;

  const Assignment({
    this.id,
    required this.courseId,
    required this.name,
    required this.type,
    required this.weight,
    required this.maxScore,
    this.earnedScore,
    required this.dueDate,
  });

  bool get isGraded => earnedScore != null;
  double? get percent => earnedScore == null ? null : earnedScore! / maxScore * 100;

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'course_id': courseId,
        'name': name,
        'type': type.name,
        'weight': weight,
        'max_score': maxScore,
        'earned_score': earnedScore,
        'due_date': dateToDb(dueDate),
      };

  factory Assignment.fromMap(Map<String, Object?> m) => Assignment(
        id: m['id'] as int,
        courseId: m['course_id'] as int,
        name: m['name'] as String,
        type: AssignmentType.fromName(m['type'] as String),
        weight: (m['weight'] as num).toDouble(),
        maxScore: (m['max_score'] as num).toDouble(),
        earnedScore: (m['earned_score'] as num?)?.toDouble(),
        dueDate: dateFromDb(m['due_date'] as String),
      );
}

enum AttendanceStatus {
  present('Присутній', Icons.check_circle, Colors.green),
  late('Запізнився', Icons.watch_later, Colors.orange),
  absent('Відсутній', Icons.cancel, Colors.red);

  final String label;
  final IconData icon;
  final Color color;
  const AttendanceStatus(this.label, this.icon, this.color);

  static AttendanceStatus fromName(String s) =>
      AttendanceStatus.values.firstWhere((t) => t.name == s, orElse: () => AttendanceStatus.present);
}

class Attendance {
  final int? id;
  final int courseId;
  final DateTime date;
  final AttendanceStatus status;

  const Attendance({this.id, required this.courseId, required this.date, required this.status});

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'course_id': courseId,
        'date': dateToDb(date),
        'status': status.name,
      };

  factory Attendance.fromMap(Map<String, Object?> m) => Attendance(
        id: m['id'] as int,
        courseId: m['course_id'] as int,
        date: dateFromDb(m['date'] as String),
        status: AttendanceStatus.fromName(m['status'] as String),
      );
}

/// Агрегати по курсу, отримані SQL-запитом (SUM / COUNT).
class CourseStats {
  /// SUM(earned/max * weight) по оцінених завданнях.
  final double weightedEarned;

  /// SUM(weight) по оцінених завданнях.
  final double gradedWeight;

  /// SUM(weight) по всіх завданнях.
  final double totalWeight;
  final int assignmentCount;
  final int gradedCount;
  final int attendanceTotal;
  final int presentCount;
  final int lateCount;
  final int absentCount;

  const CourseStats({
    this.weightedEarned = 0,
    this.gradedWeight = 0,
    this.totalWeight = 0,
    this.assignmentCount = 0,
    this.gradedCount = 0,
    this.attendanceTotal = 0,
    this.presentCount = 0,
    this.lateCount = 0,
    this.absentCount = 0,
  });
}

/// Курс разом з розрахованими показниками (для списків).
class CourseSummary {
  final Course course;
  final CourseStats stats;
  const CourseSummary(this.course, this.stats);
}
