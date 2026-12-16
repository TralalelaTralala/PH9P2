import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/grade_calculator.dart';

final _dateFmt = DateFormat('dd.MM.yyyy');
String fmtDate(DateTime d) => _dateFmt.format(d);
String fmtPct(double? v) => v == null ? '-' : '${v.toStringAsFixed(1)} %';
String fmtGpa(double? v) => v == null ? '-' : v.toStringAsFixed(2);

Color gradeColor(double? percent) {
  if (percent == null) return Colors.grey;
  if (percent >= 90) return Colors.green.shade700;
  if (percent >= 80) return Colors.lightGreen.shade700;
  if (percent >= 70) return Colors.amber.shade800;
  if (percent >= 60) return Colors.orange.shade800;
  return Colors.red.shade700;
}

Color gpaColor(double? gpa) => gradeColor(gpa == null ? null : gpa / 4 * 100);

/// Кружок з літерною оцінкою.
class GradeBadge extends StatelessWidget {
  final double? percent;
  final double size;
  const GradeBadge({super.key, required this.percent, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final c = gradeColor(percent);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.withValues(alpha: .12),
        shape: BoxShape.circle,
        border: Border.all(color: c, width: 2),
      ),
      child: Text(
        percent == null ? '-' : GradeCalculator.letter(percent!),
        style: TextStyle(color: c, fontWeight: FontWeight.bold, fontSize: size * .36),
      ),
    );
  }
}

/// Плитка показника: підпис + значення.
class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  final IconData? icon;
  const StatTile({super.key, required this.label, required this.value, this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) Icon(icon, size: 20, color: color ?? Colors.grey.shade700),
        Text(value, style: t.titleLarge?.copyWith(color: color, fontWeight: FontWeight.bold)),
        Text(label, style: t.bodySmall, textAlign: TextAlign.center),
      ],
    );
  }
}

void showError(BuildContext context, Object e) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.red.shade700));
}

void showInfo(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<bool> confirmDelete(BuildContext context, String title, String message) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Скасувати')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Видалити'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Виконує дію з обробкою помилок. Повертає true, якщо успішно.
Future<bool> runSafe(BuildContext context, Future<void> Function() action, {String? success}) async {
  try {
    await action();
    if (success != null && context.mounted) showInfo(context, success);
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

const courseColors = <int>[
  0xFF3949AB, 0xFF1E88E5, 0xFF00ACC1, 0xFF00897B, 0xFF43A047,
  0xFFFDD835, 0xFFFB8C00, 0xFFF4511E, 0xFFE53935, 0xFF8E24AA,
];
