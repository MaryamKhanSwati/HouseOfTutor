import 'package:flutter/material.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/academic_service.dart';

const assessmentTypes = <String, String>{
  'Quiz': 'Quiz',
  'Assignment': 'Assignment',
  'MonthlyTest': 'Monthly Test',
  'MidTerm': 'Mid-Term Exam',
  'Final': 'Final Exam',
};

/// A number from JSON as short text: 80, 72.5 or "-".
String num2(dynamic value) {
  if (value is! num) return '-';
  final text = value.toStringAsFixed(2);
  return text.contains('.')
      ? text.replaceFirst(RegExp(r'\.?0+$'), '')
      : text;
}

String percent(dynamic value) => value is num ? '${num2(value)}%' : '-';

String day(dynamic value) {
  final date = DateTime.tryParse('${value ?? ''}');
  if (date == null) return '-';
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

String dayTime(dynamic value) {
  final date = DateTime.tryParse('${value ?? ''}');
  if (date == null) return '-';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${day(value)}, ${two(date.hour)}:${two(date.minute)}';
}

List<Map<String, dynamic>> rows(dynamic value) => value is List
    ? value.map((e) => Map<String, dynamic>.from(e as Map)).toList()
    : <Map<String, dynamic>>[];

Widget academicBadge(String label) {
  final color = switch (label) {
    'Passed' || 'Published' || 'Strong' || 'Improving' || 'Reviewed' =>
      'Present',
    'Failed' || 'Weak' || 'Declining' || 'Pending' || 'Absent' => 'Absent',
    'Good' || 'Draft' || 'Late Submitted' => 'Late',
    'Submitted' || 'Consistent' => 'Scheduled',
    _ => label,
  };
  return AttendanceBadge(status: color, label: label);
}

String trendText(dynamic trend) {
  if (trend is! Map || trend['change'] == null) return 'Not enough results yet';
  final change = trend['change'] as num;
  return '${trend['status']} (${change > 0 ? '+' : ''}${num2(change)} points)';
}

/// Runs a request, shows the server's message and returns true on success.
Future<bool> academicAction(
  BuildContext context,
  Future<dynamic> Function() action, {
  String? success,
}) async {
  try {
    final result = await action();
    if (context.mounted) {
      showAttendanceMessage(context,
          success ?? (result is Map ? '${result['message']}' : 'Done.'));
    }
    return true;
  } catch (error) {
    if (context.mounted) {
      showAttendanceMessage(context, error.toString(), error: true);
    }
    return false;
  }
}

Future<void> saveDownload(
    BuildContext context, String path, String fileName) async {
  try {
    final saved = await AcademicService.download(path, fileName);
    if (saved && context.mounted) showAttendanceMessage(context, 'File saved.');
  } catch (error) {
    if (context.mounted) {
      showAttendanceMessage(context, error.toString(), error: true);
    }
  }
}

Future<bool> confirmAcademic(
        BuildContext context, String title, String message) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    ) ??
    false;

Future<DateTime?> pickDay(BuildContext context, DateTime? current) =>
    showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

Future<DateTime?> pickDayTime(BuildContext context, DateTime? current) async {
  final date = await pickDay(context, current);
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(current ?? DateTime(2000, 1, 1, 23, 59)),
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/// Server dates carry no time zone (they are Pakistan time).
String isoLocal(DateTime value) => value.toIso8601String().split('.').first;

class AcademicMetrics extends StatelessWidget {
  const AcademicMetrics(this.items, {super.key});

  final Map<String, String> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final columns = box.maxWidth > 600 ? 4 : 2;
          final width = (box.maxWidth - (columns - 1) * 8) / columns;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in items.entries)
                  Container(
                    width: width,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: attendanceBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.value,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: attendancePrimary,
                          ),
                        ),
                        AttendanceNote(item.key),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      );
}

/// Horizontal percentage bars, for subjects and topics.
class PercentBars extends StatelessWidget {
  const PercentBars(this.values, {super.key, this.weakBelow});

  final List<(String, num?)> values;
  final num? weakBelow;

  @override
  Widget build(BuildContext context) => AttendanceCard(
        children: [
          for (final (label, value) in values)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(label,
                            style: const TextStyle(color: attendanceText)),
                      ),
                      Text(percent(value),
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: ((value ?? 0) / 100).clamp(0.0, 1.0).toDouble(),
                    minHeight: 9,
                    borderRadius: BorderRadius.circular(5),
                    color: value != null &&
                            weakBelow != null &&
                            value < weakBelow!
                        ? attendanceDanger
                        : attendancePrimary,
                    backgroundColor: attendanceBorder,
                  ),
                ],
              ),
            ),
        ],
      );
}

/// A 0-100% line chart, oldest on the left.
class PercentLine extends StatelessWidget {
  const PercentLine(this.points, {super.key, required this.label});

  final List<(String, num)> points;
  final String label;

  @override
  Widget build(BuildContext context) => AttendanceCard(
        children: [
          AttendanceNote(label),
          const SizedBox(height: 8),
          Semantics(
            label: '$label: ${points.map((p) => '${p.$1} ${percent(p.$2)}').join(', ')}',
            child: SizedBox(
              height: 170,
              width: double.infinity,
              child: CustomPaint(painter: _LinePainter(points)),
            ),
          ),
          if (points.isNotEmpty)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                AttendanceNote(points.first.$1),
                if (points.length > 1) AttendanceNote(points.last.$1),
              ],
            ),
        ],
      );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.points);

  final List<(String, num)> points;

  void _text(Canvas canvas, String value, Offset at) {
    TextPainter(
      text: TextSpan(
        text: value,
        style: const TextStyle(fontSize: 10, color: attendanceMuted),
      ),
      textDirection: TextDirection.ltr,
    )
      ..layout()
      ..paint(canvas, at);
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 30.0, top = 14.0, bottom = 6.0;
    final width = size.width - left - 14;
    final height = size.height - top - bottom;
    double y(num value) => top + height * (1 - (value / 100).clamp(0, 1));

    final grid = Paint()..color = attendanceBorder;
    for (final mark in [0, 50, 100]) {
      canvas.drawLine(Offset(left, y(mark)), Offset(size.width, y(mark)), grid);
      _text(canvas, '$mark', Offset(2, y(mark) - 7));
    }
    if (points.isEmpty) return;

    final at = [
      for (var i = 0; i < points.length; i++)
        Offset(
          left + 7 + (points.length == 1 ? width / 2 : width * i / (points.length - 1)),
          y(points[i].$2),
        ),
    ];
    final line = Paint()
      ..color = attendancePrimary
      ..strokeWidth = 2.5;
    for (var i = 1; i < at.length; i++) {
      canvas.drawLine(at[i - 1], at[i], line);
    }
    for (var i = 0; i < at.length; i++) {
      canvas.drawCircle(at[i], 4, Paint()..color = attendancePrimary);
      if (points.length <= 8) {
        _text(canvas, num2(points[i].$2), at[i] - const Offset(8, 16));
      }
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.points != points;
}

/// Asks for a short reason (at least 5 characters). Null when cancelled.
Future<String?> askReason(
  BuildContext context, {
  required String title,
  required String action,
  required int max,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _ReasonDialog(title: title, action: action, max: max),
    );

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title, required this.action, required this.max});

  final String title;
  final String action;
  final int max;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _reason.text.trim();
    if (text.length < 5) {
      setState(() => _error = 'Write at least 5 characters.');
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _reason,
          autofocus: true,
          minLines: 2,
          maxLines: 4,
          maxLength: widget.max,
          decoration: attendanceInput('Reason').copyWith(errorText: _error),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _submit, child: Text(widget.action)),
        ],
      );
}

const List<String> assessmentFileTypes = [
  'pdf', 'doc', 'docx', 'ppt', 'pptx', 'xls', 'xlsx', 'txt', 'zip', 'jpg', 'jpeg', 'png',
];

/// Downloads the question paper of an assessment.
Widget questionFileButton(BuildContext context, int assessmentId, dynamic fileName) => Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => saveDownload(
            context, '/api/assessments/$assessmentId/question-file', '$fileName'),
        icon: const Icon(Icons.download),
        label: Text('Question file: $fileName'),
      ),
    );
