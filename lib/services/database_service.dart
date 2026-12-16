import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/models.dart';
import 'db_factory_stub.dart' if (dart.library.js_interop) 'db_factory_web.dart';

/// Помилка роботи з БД з зрозумілим повідомленням для UI.
class DbException implements Exception {
  final String message;
  final Object? cause;
  DbException(this.message, [this.cause]);
  @override
  String toString() => message;
}

/// Singleton-сервіс SQLite.
class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  static const _dbName = 'grade_tracker.db';
  static const _version = 1;

  /// Для тестів: інша фабрика / шлях (наприклад, in-memory).
  DatabaseFactory? factoryOverride;
  String? pathOverride;

  Database? _db;

  Future<Database> get database async => _db ??= await _open();

  /// Ініціалізація при старті додатку.
  Future<void> init() async => database;

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<Database> _open() async {
    final factory = factoryOverride ?? platformDatabaseFactory();
    final path = pathOverride ?? p.join(await factory.getDatabasesPath(), _dbName);
    return factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _version,
        // Без цього SQLite ігнорує FOREIGN KEY і ON DELETE CASCADE.
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: _createSchema,
      ),
    );
  }

  Future<void> _createSchema(Database db, int version) async {
    final batch = db.batch();
    batch.execute('''
      CREATE TABLE semesters (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        is_current INTEGER NOT NULL DEFAULT 0
      )''');
    batch.execute('''
      CREATE TABLE courses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        semester_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        code TEXT NOT NULL,
        credits INTEGER NOT NULL CHECK (credits > 0),
        instructor TEXT,
        color INTEGER NOT NULL,
        target_grade REAL NOT NULL DEFAULT 90,
        FOREIGN KEY (semester_id) REFERENCES semesters(id) ON DELETE CASCADE
      )''');
    batch.execute('''
      CREATE TABLE assignments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        course_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        type TEXT NOT NULL CHECK (type IN ('exam', 'quiz', 'homework')),
        weight REAL NOT NULL CHECK (weight >= 0 AND weight <= 100),
        max_score REAL NOT NULL CHECK (max_score > 0),
        earned_score REAL,
        due_date TEXT NOT NULL,
        FOREIGN KEY (course_id) REFERENCES courses(id) ON DELETE CASCADE
      )''');
    batch.execute('''
      CREATE TABLE attendance (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        course_id INTEGER NOT NULL,
        date TEXT NOT NULL,
        status TEXT NOT NULL CHECK (status IN ('present', 'absent', 'late')),
        FOREIGN KEY (course_id) REFERENCES courses(id) ON DELETE CASCADE
      )''');
    batch.execute('CREATE INDEX idx_courses_semester ON courses(semester_id)');
    batch.execute('CREATE INDEX idx_assignments_course ON assignments(course_id)');
    batch.execute('CREATE INDEX idx_attendance_course ON attendance(course_id)');
    await batch.commit(noResult: true);
  }

  /// Обгортка: будь-яка помилка БД -> DbException з текстом для користувача.
  Future<T> _guard<T>(String action, Future<T> Function(Database db) body) async {
    try {
      return await body(await database);
    } on DbException {
      rethrow;
    } catch (e) {
      throw DbException('Помилка БД ($action): $e', e);
    }
  }

  // ======================= SEMESTERS =======================

  Future<List<Semester>> getSemesters() => _guard('семестри', (db) async {
        final rows = await db.query('semesters', orderBy: 'start_date DESC');
        return rows.map(Semester.fromMap).toList();
      });

  Future<Semester?> getSemester(int id) => _guard('семестр', (db) async {
        final rows = await db.query('semesters', where: 'id = ?', whereArgs: [id]);
        return rows.isEmpty ? null : Semester.fromMap(rows.first);
      });

  /// Поточний семестр: позначений is_current, інакше той,
  /// у діапазон дат якого потрапляє [today] (date filtering).
  Future<Semester?> getCurrentSemester([DateTime? today]) => _guard('поточний семестр', (db) async {
        var rows = await db.query('semesters', where: 'is_current = 1', limit: 1);
        if (rows.isEmpty) {
          rows = await db.query(
            'semesters',
            where: '? BETWEEN start_date AND end_date',
            whereArgs: [dateToDb(today ?? DateTime.now())],
            limit: 1,
          );
        }
        return rows.isEmpty ? null : Semester.fromMap(rows.first);
      });

  /// Insert / update. Якщо семестр поточний - у транзакції знімаємо
  /// прапорець з інших.
  Future<int> saveSemester(Semester s) => _guard('збереження семестру', (db) async {
        if (s.endDate.isBefore(s.startDate)) {
          throw DbException('Дата завершення раніше за дату початку');
        }
        return db.transaction((txn) async {
          if (s.isCurrent) await txn.update('semesters', {'is_current': 0});
          if (s.id == null) return txn.insert('semesters', s.toMap());
          await txn.update('semesters', s.toMap(), where: 'id = ?', whereArgs: [s.id]);
          return s.id!;
        });
      });

  Future<void> setCurrentSemester(int id) => _guard('поточний семестр', (db) async {
        await db.transaction((txn) async {
          await txn.update('semesters', {'is_current': 0});
          await txn.update('semesters', {'is_current': 1}, where: 'id = ?', whereArgs: [id]);
        });
      });

  /// Видалення каскадно видаляє курси, завдання та відвідуваність.
  Future<void> deleteSemester(int id) =>
      _guard('видалення семестру', (db) => db.delete('semesters', where: 'id = ?', whereArgs: [id]));

  // ======================= COURSES =======================

  /// Курси з агрегатами (JOIN + SUM / COUNT) одним запитом.
  static const _courseSummarySql = '''
    SELECT c.*,
      COALESCE(a.weighted_earned, 0) AS weighted_earned,
      COALESCE(a.graded_weight, 0)   AS graded_weight,
      COALESCE(a.total_weight, 0)    AS total_weight,
      COALESCE(a.cnt, 0)             AS assignment_count,
      COALESCE(a.graded, 0)          AS graded_count,
      COALESCE(t.total, 0)           AS att_total,
      COALESCE(t.present, 0)         AS att_present,
      COALESCE(t.late, 0)            AS att_late,
      COALESCE(t.absent, 0)          AS att_absent
    FROM courses c
    LEFT JOIN (
      SELECT course_id,
        SUM(CASE WHEN earned_score IS NOT NULL THEN earned_score * 1.0 / max_score * weight END) AS weighted_earned,
        SUM(CASE WHEN earned_score IS NOT NULL THEN weight END) AS graded_weight,
        SUM(weight) AS total_weight,
        COUNT(*) AS cnt,
        COUNT(earned_score) AS graded
      FROM assignments GROUP BY course_id
    ) a ON a.course_id = c.id
    LEFT JOIN (
      SELECT course_id,
        COUNT(*) AS total,
        SUM(CASE WHEN status = 'present' THEN 1 ELSE 0 END) AS present,
        SUM(CASE WHEN status = 'late' THEN 1 ELSE 0 END) AS late,
        SUM(CASE WHEN status = 'absent' THEN 1 ELSE 0 END) AS absent
      FROM attendance GROUP BY course_id
    ) t ON t.course_id = c.id
  ''';

  static CourseSummary _summaryFromRow(Map<String, Object?> r) => CourseSummary(
        Course.fromMap(r),
        CourseStats(
          weightedEarned: (r['weighted_earned'] as num).toDouble(),
          gradedWeight: (r['graded_weight'] as num).toDouble(),
          totalWeight: (r['total_weight'] as num).toDouble(),
          assignmentCount: r['assignment_count'] as int,
          gradedCount: r['graded_count'] as int,
          attendanceTotal: r['att_total'] as int,
          presentCount: r['att_present'] as int,
          lateCount: r['att_late'] as int,
          absentCount: r['att_absent'] as int,
        ),
      );

  Future<List<CourseSummary>> getCourseSummaries({int? semesterId}) => _guard('курси', (db) async {
        final rows = await db.rawQuery(
          '$_courseSummarySql ${semesterId != null ? 'WHERE c.semester_id = ?' : ''} ORDER BY c.name',
          [?semesterId],
        );
        return rows.map(_summaryFromRow).toList();
      });

  Future<CourseSummary?> getCourseSummary(int courseId) => _guard('курс', (db) async {
        final rows = await db.rawQuery('$_courseSummarySql WHERE c.id = ?', [courseId]);
        return rows.isEmpty ? null : _summaryFromRow(rows.first);
      });

  /// Пошук курсів за назвою, кодом або викладачем (LIKE).
  Future<List<(CourseSummary, String)>> searchCourses(String query) => _guard('пошук', (db) async {
        final q = '%${query.trim()}%';
        final rows = await db.rawQuery('''
          SELECT x.*, s.name AS semester_name FROM ($_courseSummarySql) x
          JOIN semesters s ON s.id = x.semester_id
          WHERE x.name LIKE ? OR x.code LIKE ? OR x.instructor LIKE ?
          ORDER BY s.start_date DESC, x.name
        ''', [q, q, q]);
        return rows.map((r) => (_summaryFromRow(r), r['semester_name'] as String)).toList();
      });

  Future<int> saveCourse(Course c) => _guard('збереження курсу', (db) async {
        if (c.id == null) return db.insert('courses', c.toMap());
        await db.update('courses', c.toMap(), where: 'id = ?', whereArgs: [c.id]);
        return c.id!;
      });

  Future<void> deleteCourse(int id) =>
      _guard('видалення курсу', (db) => db.delete('courses', where: 'id = ?', whereArgs: [id]));

  // ======================= ASSIGNMENTS =======================

  Future<List<Assignment>> getAssignments(int courseId) => _guard('завдання', (db) async {
        final rows = await db.query('assignments',
            where: 'course_id = ?', whereArgs: [courseId], orderBy: 'due_date');
        return rows.map(Assignment.fromMap).toList();
      });

  /// Сума ваг інших завдань курсу (щоб не перевищити 100 %).
  Future<double> _otherWeight(DatabaseExecutor db, int courseId, int? exceptId) async {
    final r = await db.rawQuery(
      'SELECT COALESCE(SUM(weight), 0) AS w FROM assignments WHERE course_id = ? AND id != ?',
      [courseId, exceptId ?? -1],
    );
    return (r.first['w'] as num).toDouble();
  }

  Future<int> saveAssignment(Assignment a) => _guard('збереження завдання', (db) async {
        if (a.earnedScore != null && (a.earnedScore! < 0 || a.earnedScore! > a.maxScore)) {
          throw DbException('Бали мають бути від 0 до ${a.maxScore}');
        }
        return db.transaction((txn) async {
          final other = await _otherWeight(txn, a.courseId, a.id);
          if (other + a.weight > 100.0001) {
            throw DbException(
                'Сума ваг перевищить 100 % (вже ${other.toStringAsFixed(0)} %, лишилось ${(100 - other).toStringAsFixed(0)} %)');
          }
          if (a.id == null) return txn.insert('assignments', a.toMap());
          await txn.update('assignments', a.toMap(), where: 'id = ?', whereArgs: [a.id]);
          return a.id!;
        });
      });

  Future<void> deleteAssignment(int id) =>
      _guard('видалення завдання', (db) => db.delete('assignments', where: 'id = ?', whereArgs: [id]));

  /// Найближчі неоцінені завдання поточного семестру (date filtering).
  Future<List<(Assignment, Course)>> upcomingAssignments(int semesterId, {DateTime? from, int limit = 5}) =>
      _guard('дедлайни', (db) async {
        final rows = await db.rawQuery('''
          SELECT a.*, c.id AS c_id, c.semester_id, c.name AS c_name, c.code, c.credits,
                 c.instructor, c.color, c.target_grade
          FROM assignments a JOIN courses c ON c.id = a.course_id
          WHERE c.semester_id = ? AND a.earned_score IS NULL AND a.due_date >= ?
          ORDER BY a.due_date LIMIT ?
        ''', [semesterId, dateToDb(from ?? DateTime.now()), limit]);
        return rows
            .map((r) => (
                  Assignment.fromMap(r),
                  Course.fromMap({...r, 'id': r['c_id'], 'name': r['c_name']}),
                ))
            .toList();
      });

  // ======================= ATTENDANCE =======================

  Future<List<Attendance>> getAttendance(int courseId) => _guard('відвідуваність', (db) async {
        final rows = await db.query('attendance',
            where: 'course_id = ?', whereArgs: [courseId], orderBy: 'date DESC');
        return rows.map(Attendance.fromMap).toList();
      });

  /// Одна відмітка на день: якщо вже є - оновлюємо статус.
  Future<void> markAttendance(int courseId, DateTime date, AttendanceStatus status) =>
      _guard('відвідуваність', (db) async {
        await db.transaction((txn) async {
          final d = dateToDb(date);
          final n = await txn.update('attendance', {'status': status.name},
              where: 'course_id = ? AND date = ?', whereArgs: [courseId, d]);
          if (n == 0) {
            await txn.insert('attendance', {'course_id': courseId, 'date': d, 'status': status.name});
          }
        });
      });

  Future<void> deleteAttendance(int id) =>
      _guard('відвідуваність', (db) => db.delete('attendance', where: 'id = ?', whereArgs: [id]));

  // ======================= STATISTICS =======================

  /// Загальні агрегати: COUNT, SUM, AVG.
  Future<Map<String, num>> overallTotals() => _guard('статистика', (db) async {
        final r = await db.rawQuery('''
          SELECT
            (SELECT COUNT(*) FROM semesters) AS semesters,
            (SELECT COUNT(*) FROM courses) AS courses,
            (SELECT COALESCE(SUM(credits), 0) FROM courses) AS credits,
            (SELECT COUNT(*) FROM assignments) AS assignments,
            (SELECT COUNT(earned_score) FROM assignments) AS graded,
            (SELECT COALESCE(AVG(earned_score * 100.0 / max_score), 0)
               FROM assignments WHERE earned_score IS NOT NULL) AS avg_score
        ''');
        return r.first.map((k, v) => MapEntry(k, v as num));
      });

  /// Середній % за типом завдання (GROUP BY + AVG + COUNT).
  Future<List<(AssignmentType, double, int)>> averageByType() => _guard('статистика', (db) async {
        final rows = await db.rawQuery('''
          SELECT type, AVG(earned_score * 100.0 / max_score) AS avg_pct, COUNT(*) AS cnt
          FROM assignments WHERE earned_score IS NOT NULL
          GROUP BY type ORDER BY type
        ''');
        return rows
            .map((r) => (
                  AssignmentType.fromName(r['type'] as String),
                  (r['avg_pct'] as num).toDouble(),
                  r['cnt'] as int,
                ))
            .toList();
      });

  // ======================= DEMO DATA =======================

  Future<bool> isEmpty() => _guard('перевірка', (db) async {
        final r = await db.rawQuery('SELECT COUNT(*) AS n FROM semesters');
        return (r.first['n'] as int) == 0;
      });

  /// Демо-дані в одній транзакції: або все, або нічого.
  Future<void> seedDemoData() => _guard('демо-дані', (db) async {
        await db.transaction((txn) async {
          Future<int> sem(String n, String s, String e, bool cur) => txn.insert('semesters',
              {'name': n, 'start_date': s, 'end_date': e, 'is_current': cur ? 1 : 0});
          Future<int> course(int sem, String n, String code, int cr, String ins, int color, double t) =>
              txn.insert('courses', {
                'semester_id': sem, 'name': n, 'code': code, 'credits': cr,
                'instructor': ins, 'color': color, 'target_grade': t,
              });
          Future<void> asg(int c, String n, String type, double w, double max, double? got, String due) =>
              txn.insert('assignments', {
                'course_id': c, 'name': n, 'type': type, 'weight': w,
                'max_score': max, 'earned_score': got, 'due_date': due,
              });
          Future<void> att(int c, String start, List<String> statuses) async {
            var d = DateTime.parse(start);
            for (final s in statuses) {
              await txn.insert('attendance', {'course_id': c, 'date': dateToDb(d), 'status': s});
              d = d.add(const Duration(days: 7));
            }
          }

          // --- Осінь 2025 ---
          final s1 = await sem('Осінь 2025', '2025-09-01', '2025-12-31', false);
          var c = await course(s1, 'Вища математика', 'MATH101', 5, 'Петренко О.В.', 0xFF1E88E5, 90);
          await asg(c, 'ДЗ 1-5', 'homework', 20, 100, 92, '2025-10-01');
          await asg(c, 'Модульний тест', 'quiz', 30, 50, 41, '2025-11-01');
          await asg(c, 'Іспит', 'exam', 50, 100, 85, '2025-12-20');
          c = await course(s1, 'Програмування', 'CS101', 4, 'Іваненко М.С.', 0xFF43A047, 95);
          await asg(c, 'Лабораторні', 'homework', 40, 100, 98, '2025-11-15');
          await asg(c, 'Іспит', 'exam', 60, 100, 94, '2025-12-22');
          c = await course(s1, 'Англійська мова', 'ENG101', 3, 'Smith J.', 0xFFFB8C00, 85);
          await asg(c, 'Есе', 'homework', 40, 20, 15, '2025-10-20');
          await asg(c, 'Іспит', 'exam', 60, 100, 78, '2025-12-18');

          // --- Весна 2026 ---
          final s2 = await sem('Весна 2026', '2026-02-01', '2026-06-30', false);
          c = await course(s2, 'Дискретна математика', 'MATH201', 4, 'Коваль Т.І.', 0xFF8E24AA, 90);
          await asg(c, 'ДЗ', 'homework', 30, 100, 95, '2026-03-15');
          await asg(c, 'Тест', 'quiz', 20, 20, 19, '2026-04-10');
          await asg(c, 'Іспит', 'exam', 50, 100, 91, '2026-06-15');
          c = await course(s2, 'Бази даних', 'CS202', 5, 'Мельник А.П.', 0xFF00897B, 95);
          await asg(c, 'Лабораторні', 'homework', 40, 100, 96, '2026-05-01');
          await asg(c, 'Іспит', 'exam', 60, 100, 97, '2026-06-20');
          c = await course(s2, 'Фізика', 'PHYS101', 3, 'Бондар Р.О.', 0xFFE53935, 80);
          await asg(c, 'Лабораторні', 'homework', 50, 100, 82, '2026-05-10');
          await asg(c, 'Іспит', 'exam', 50, 100, 76, '2026-06-18');

          // --- Осінь 2026 (поточний) ---
          final s3 = await sem('Осінь 2026', '2026-09-01', '2026-12-31', true);
          c = await course(s3, 'Мобільна розробка', 'CS305', 5, 'Ткаченко В.Ю.', 0xFF3949AB, 95);
          await asg(c, 'Практична 1-4', 'homework', 25, 100, 97, '2026-10-01');
          await asg(c, 'Практична 5-8', 'homework', 25, 100, 93, '2026-11-15');
          await asg(c, 'Тест Dart', 'quiz', 10, 20, 18, '2026-10-20');
          await asg(c, 'Курсовий проєкт', 'exam', 40, 100, null, '2026-12-25');
          await att(c, '2026-09-03', ['present', 'present', 'late', 'present', 'present', 'absent',
              'present', 'present', 'present', 'late', 'present', 'present', 'present', 'present', 'present']);
          c = await course(s3, 'Алгоритми', 'CS301', 4, 'Гончар Д.М.', 0xFF00ACC1, 90);
          await asg(c, 'ДЗ 1-3', 'homework', 20, 100, 85, '2026-10-05');
          await asg(c, 'Модуль 1', 'quiz', 20, 50, 40, '2026-10-25');
          await asg(c, 'Модуль 2', 'quiz', 20, 50, null, '2026-12-19');
          await asg(c, 'Іспит', 'exam', 40, 100, null, '2026-12-28');
          await att(c, '2026-09-02', ['present', 'absent', 'present', 'present', 'late', 'present',
              'absent', 'present', 'present', 'present', 'present', 'present', 'present', 'late', 'present']);
          c = await course(s3, 'Комп\'ютерні мережі', 'NET301', 3, 'Лисенко О.А.', 0xFFF4511E, 80);
          await asg(c, 'Лабораторні', 'homework', 40, 100, 74, '2026-11-01');
          await asg(c, 'Тест', 'quiz', 20, 30, 21, '2026-11-20');
          await asg(c, 'Іспит', 'exam', 40, 100, null, '2026-12-30');
          await att(c, '2026-09-04', ['present', 'present', 'absent', 'absent', 'present', 'late',
              'present', 'present', 'absent', 'present', 'present', 'present', 'present', 'present', 'present']);
        });
      });

  /// Повне очищення (каскад з семестрів).
  Future<void> clearAll() => _guard('очищення', (db) => db.delete('semesters'));
}
