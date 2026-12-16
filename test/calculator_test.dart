import 'package:flutter_test/flutter_test.dart';
import 'package:grade_tracker/models/models.dart';
import 'package:grade_tracker/services/grade_calculator.dart';

CourseSummary _c(int credits, double percent) => CourseSummary(
      Course(semesterId: 1, name: 'c', code: 'c', credits: credits),
      CourseStats(weightedEarned: percent, gradedWeight: 100, totalWeight: 100),
    );

void main() {
  test('letter and grade points', () {
    expect(GradeCalculator.letter(95), 'A');
    expect(GradeCalculator.gradePoints(95), 4.0);
    expect(GradeCalculator.letter(91), 'A-');
    expect(GradeCalculator.gradePoints(84), 3.0);
    expect(GradeCalculator.letter(50), 'F');
    expect(GradeCalculator.gradePoints(50), 0);
  });

  test('GPA weighted by credits', () {
    // A (4.0) * 5 + B (3.0) * 3 = 29 / 8 = 3.625
    expect(GradeCalculator.gpa([_c(5, 95), _c(3, 85)]), closeTo(3.625, 1e-9));
    expect(GradeCalculator.gpa([]), isNull);
  });

  test('projected grade with hypothetical scores', () {
    final items = [
      Assignment(id: 1, courseId: 1, name: 'a', type: AssignmentType.homework,
          weight: 50, maxScore: 100, earnedScore: 80, dueDate: DateTime(2026)),
      Assignment(id: 2, courseId: 1, name: 'b', type: AssignmentType.exam,
          weight: 50, maxScore: 100, dueDate: DateTime(2026)),
    ];
    expect(GradeCalculator.projectedGrade(items, {}), 80);
    expect(GradeCalculator.projectedGrade(items, {2: 100}), 90);
  });

  test('needed score is null when everything is graded', () {
    const s = CourseStats(weightedEarned: 90, gradedWeight: 100, totalWeight: 100);
    expect(GradeCalculator.neededScore(s, 95), isNull);
  });
}
