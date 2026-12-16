import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../services/database_service.dart';
import '../widgets/common.dart';

final _decimal = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];
double? _parse(String s) => double.tryParse(s.trim().replaceAll(',', '.'));
String _fmtNum(double? v) => v == null ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString());

InputDecoration _dec(String label, IconData icon, {String? suffix, String? hint}) => InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixText: suffix,
      border: const OutlineInputBorder(),
    );

/// Поле вибору дати.
class _DateField extends StatelessWidget {
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  const _DateField({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () async {
          final d = await showDatePicker(
            context: context,
            initialDate: value,
            firstDate: DateTime(2015),
            lastDate: DateTime(2040),
          );
          if (d != null) onChanged(d);
        },
        child: InputDecorator(
          decoration: _dec(label, Icons.calendar_today),
          child: Text(fmtDate(value)),
        ),
      );
}

Widget _saveButton(String text, VoidCallback onPressed) => Padding(
      padding: const EdgeInsets.only(top: 24),
      child: SizedBox(
        height: 48,
        child: FilledButton.icon(onPressed: onPressed, icon: const Icon(Icons.save), label: Text(text)),
      ),
    );

String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Обовʼязкове поле' : null;

// ============================== SEMESTER ==============================

class SemesterForm extends StatefulWidget {
  final Semester? semester;
  const SemesterForm({super.key, this.semester});

  @override
  State<SemesterForm> createState() => _SemesterFormState();
}

class _SemesterFormState extends State<SemesterForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.semester?.name);
  late DateTime _start = widget.semester?.startDate ?? DateTime(DateTime.now().year, 9, 1);
  late DateTime _end = widget.semester?.endDate ?? DateTime(DateTime.now().year, 12, 31);
  late bool _current = widget.semester?.isCurrent ?? false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final s = Semester(
      id: widget.semester?.id,
      name: _name.text.trim(),
      startDate: _start,
      endDate: _end,
      isCurrent: _current,
    );
    if (await runSafe(context, () => DatabaseService.instance.saveSemester(s)) && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.semester == null ? 'Новий семестр' : 'Редагування семестру')),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextFormField(
                controller: _name,
                validator: _required,
                decoration: _dec('Назва *', Icons.school, hint: 'Весна 2027'),
              ),
              const SizedBox(height: 12),
              _DateField(label: 'Початок', value: _start, onChanged: (d) => setState(() => _start = d)),
              const SizedBox(height: 12),
              _DateField(label: 'Кінець', value: _end, onChanged: (d) => setState(() => _end = d)),
              const SizedBox(height: 8),
              SwitchListTile(
                title: const Text('Поточний семестр'),
                value: _current,
                onChanged: (v) => setState(() => _current = v),
              ),
              _saveButton('Зберегти семестр', _save),
            ],
          ),
        ),
      );
}

// ============================== COURSE ==============================

class CourseForm extends StatefulWidget {
  final int semesterId;
  final Course? course;
  const CourseForm({super.key, required this.semesterId, this.course});

  @override
  State<CourseForm> createState() => _CourseFormState();
}

class _CourseFormState extends State<CourseForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.course?.name);
  late final _code = TextEditingController(text: widget.course?.code);
  late final _credits = TextEditingController(text: widget.course?.credits.toString() ?? '3');
  late final _instructor = TextEditingController(text: widget.course?.instructor);
  late double _target = widget.course?.targetGrade ?? 90;
  late int _color = widget.course?.color ?? courseColors.first;

  @override
  void dispose() {
    for (final c in [_name, _code, _credits, _instructor]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final c = Course(
      id: widget.course?.id,
      semesterId: widget.semesterId,
      name: _name.text.trim(),
      code: _code.text.trim().toUpperCase(),
      credits: int.parse(_credits.text),
      instructor: _instructor.text.trim(),
      color: _color,
      targetGrade: _target,
    );
    if (await runSafe(context, () => DatabaseService.instance.saveCourse(c)) && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.course == null ? 'Новий курс' : 'Редагування курсу')),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextFormField(controller: _name, validator: _required, decoration: _dec('Назва курсу *', Icons.book)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                        controller: _code, validator: _required, decoration: _dec('Код *', Icons.tag)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _credits,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0 ? 'Більше 0' : null,
                      decoration: _dec('Кредити *', Icons.star_outline),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(controller: _instructor, decoration: _dec('Викладач', Icons.person)),
              const SizedBox(height: 16),
              Text('Цільова оцінка: ${_target.toStringAsFixed(0)} %',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              Slider(
                value: _target,
                min: 50,
                max: 100,
                divisions: 50,
                label: '${_target.toStringAsFixed(0)} %',
                onChanged: (v) => setState(() => _target = v),
              ),
              const Text('Колір', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (i, c) in courseColors.indexed)
                    Semantics(
                      button: true,
                      selected: c == _color,
                      label: 'Колір ${i + 1}',
                      child: GestureDetector(
                        onTap: () => setState(() => _color = c),
                        child: CircleAvatar(
                          radius: 18,
                          backgroundColor: Color(c),
                          child: c == _color ? const Icon(Icons.check, color: Colors.white) : null,
                        ),
                      ),
                    ),
                ],
              ),
              _saveButton('Зберегти курс', _save),
            ],
          ),
        ),
      );
}

// ============================== ASSIGNMENT ==============================

class AssignmentForm extends StatefulWidget {
  final int courseId;
  final Assignment? assignment;
  const AssignmentForm({super.key, required this.courseId, this.assignment});

  @override
  State<AssignmentForm> createState() => _AssignmentFormState();
}

class _AssignmentFormState extends State<AssignmentForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.assignment?.name);
  late final _weight = TextEditingController(text: _fmtNum(widget.assignment?.weight));
  late final _max = TextEditingController(text: _fmtNum(widget.assignment?.maxScore ?? 100));
  late final _earned = TextEditingController(text: _fmtNum(widget.assignment?.earnedScore));
  late AssignmentType _type = widget.assignment?.type ?? AssignmentType.homework;
  late DateTime _due = widget.assignment?.dueDate ?? DateTime.now().add(const Duration(days: 7));

  @override
  void dispose() {
    for (final c in [_name, _weight, _max, _earned]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final a = Assignment(
      id: widget.assignment?.id,
      courseId: widget.courseId,
      name: _name.text.trim(),
      type: _type,
      weight: _parse(_weight.text)!,
      maxScore: _parse(_max.text)!,
      earnedScore: _earned.text.trim().isEmpty ? null : _parse(_earned.text),
      dueDate: _due,
    );
    if (await runSafe(context, () => DatabaseService.instance.saveAssignment(a)) && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.assignment == null ? 'Нове завдання' : 'Редагування завдання')),
        body: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextFormField(controller: _name, validator: _required, decoration: _dec('Назва *', Icons.assignment)),
              const SizedBox(height: 12),
              SegmentedButton<AssignmentType>(
                segments: [
                  for (final t in AssignmentType.values)
                    ButtonSegment(value: t, label: Text(t.label), icon: Icon(t.icon)),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _weight,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: _decimal,
                validator: (v) {
                  final w = _parse(v ?? '');
                  if (w == null) return 'Введіть число';
                  if (w <= 0 || w > 100) return 'Від 0 до 100';
                  return null;
                },
                decoration: _dec('Вага *', Icons.pie_chart_outline, suffix: '% підсумкової'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _earned,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: _decimal,
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final e = _parse(v);
                        final m = _parse(_max.text);
                        if (e == null) return 'Число';
                        if (m != null && (e < 0 || e > m)) return '0..${_fmtNum(m)}';
                        return null;
                      },
                      decoration: _dec('Отримано', Icons.check, hint: 'порожньо = ще ні'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _max,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: _decimal,
                      validator: (v) => (_parse(v ?? '') ?? 0) <= 0 ? 'Більше 0' : null,
                      decoration: _dec('Максимум *', Icons.emoji_events_outlined),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _DateField(label: 'Дедлайн', value: _due, onChanged: (d) => setState(() => _due = d)),
              _saveButton('Зберегти завдання', _save),
            ],
          ),
        ),
      );
}
