import '../models/models.dart';

/// Усі розрахунки оцінок і GPA. Чисті функції, легко тестуються.
class GradeCalculator {
  GradeCalculator._();

  /// Поточна оцінка курсу у %, нормована на вагу вже оцінених завдань:
  /// SUM(earned/max * weight) / SUM(weight оцінених) * 100.
  static double? currentGrade(CourseStats s) =>
      s.gradedWeight > 0 ? s.weightedEarned / s.gradedWeight * 100 : null;

  /// Шкала: відсоток -> (літера, бали 4.0).
  static const scale = <(double, String, double)>[
    (93, 'A', 4.0),
    (90, 'A-', 3.7),
    (87, 'B+', 3.3),
    (83, 'B', 3.0),
    (80, 'B-', 2.7),
    (77, 'C+', 2.3),
    (73, 'C', 2.0),
    (70, 'C-', 1.7),
    (67, 'D+', 1.3),
    (60, 'D', 1.0),
    (0, 'F', 0.0),
  ];

  static (String, double) _lookup(double percent) =>
      scale.firstWhere((e) => percent >= e.$1, orElse: () => scale.last).let((e) => (e.$2, e.$3));

  static String letter(double percent) => _lookup(percent).$1;
  static double gradePoints(double percent) => _lookup(percent).$2;

  /// Група літери для розподілу (A, B, C, D, F).
  static String letterGroup(double percent) => letter(percent)[0];

  /// GPA = SUM(grade_points * credits) / SUM(credits) по курсах, що мають оцінку.
  static double? gpa(Iterable<CourseSummary> courses) {
    var points = 0.0;
    var credits = 0;
    for (final c in courses) {
      final g = currentGrade(c.stats);
      if (g == null) continue;
      points += gradePoints(g) * c.course.credits;
      credits += c.course.credits;
    }
    return credits == 0 ? null : points / credits;
  }

  /// What-if: який середній % потрібен на неоцінених завданнях,
  /// щоб підсумкова оцінка дорівнювала [target] %.
  /// null - якщо неоцінених завдань немає.
  static double? neededScore(CourseStats s, double target) {
    final remaining = s.totalWeight - s.gradedWeight;
    if (remaining <= 0) return null;
    return (target / 100 * s.totalWeight - s.weightedEarned) / remaining * 100;
  }

  /// Прогноз підсумкової оцінки, якщо неоцінені завдання отримають
  /// гіпотетичні бали [hypothetical] (id -> бали).
  static double? projectedGrade(List<Assignment> items, Map<int, double> hypothetical) {
    var weighted = 0.0;
    var weight = 0.0;
    for (final a in items) {
      final score = hypothetical[a.id] ?? a.earnedScore;
      if (score == null) continue;
      weighted += score / a.maxScore * a.weight;
      weight += a.weight;
    }
    return weight > 0 ? weighted / weight * 100 : null;
  }

  /// Відвідуваність у %: (присутній + запізнився) / усього.
  static double? attendancePercent(CourseStats s) =>
      s.attendanceTotal == 0 ? null : (s.presentCount + s.lateCount) / s.attendanceTotal * 100;
}

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
