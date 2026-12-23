import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicDashboard.dart';
import 'package:house_of_tutor/AcademicWidgets.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/academic_service.dart';

/// Read-only academic monitoring plus the threshold settings.
class AdminAcademics extends StatefulWidget {
  const AdminAcademics({super.key});

  @override
  State<AdminAcademics> createState() => _AdminAcademicsState();
}

class _AdminAcademicsState extends State<AdminAcademics> {
  bool _weakOnly = false;

  @override
  Widget build(BuildContext context) => AttendancePage<Map<String, dynamic>>(
        title: 'Academic Performance',
        load: () async => Map<String, dynamic>.from(
            await AcademicService.get('/api/admin/academics/overview') as Map),
        builder: (context, data) {
          final totals = Map<String, dynamic>.from(data['totals'] as Map);
          final students = rows(data['students']);
          final shown = _weakOnly
              ? students
                  .where((s) => s['consistentlyWeak'] == true || s['isWeak'] == true)
                  .toList()
              : students;
          final subjects = rows(data['subjects']);
          return [
            AttendanceButton(
              title: 'Threshold and retake settings',
              onPressed: () => openAttendancePage(context, const AcademicSettings()),
            ),
            AttendanceButton(
              title: 'Download performance report (PDF)',
              outlined: true,
              onPressed: () => saveDownload(context,
                  '/api/admin/academics/report.pdf', 'academic-performance.pdf'),
            ),
            const AttendanceSection('Assessment statistics'),
            AcademicMetrics({
              'Assessments': '${totals['assessments']}',
              'Draft': '${totals['draft']}',
              'Published': '${totals['published']}',
              'Closed': '${totals['closed']}',
              'Published results': '${totals['publishedResults']}',
              'Pending results': '${totals['pendingResults']}',
              'Average': percent(totals['averagePercentage']),
              'Pass rate': percent(totals['passRate']),
            }),
            for (final t in rows(totals['byType']))
              AttendanceNote('${assessmentTypes[t['type']]}: ${t['count']}'),
            const AttendanceSection('Subject-wise performance'),
            if (subjects.isEmpty)
              const AttendanceEmpty('No assessments yet.')
            else
              PercentBars([
                for (final s in subjects) ('${s['courseTitle']}', s['average'] as num?)
              ]),
            const AttendanceSection('Tutor assessment activity'),
            for (final t in rows(data['tutors']))
              AttendanceCard(children: [
                AttendanceTitle('${t['name']}'),
                AttendanceNote(
                    '${t['assessments']} assessment(s), ${t['draft']} draft · ${t['publishedResults']} published and ${t['pendingResults']} pending results · average ${percent(t['average'])}'),
              ]),
            const AttendanceSection('Weak topics'),
            if (rows(data['weakTopics']).isEmpty)
              const AttendanceEmpty('No weak topics in published results.'),
            for (final t in rows(data['weakTopics']))
              AttendanceCard(children: [
                AttendanceTitle('${t['topicName']} · ${percent(t['average'])}'),
                AttendanceNote(
                    '${t['courseTitle']} · ${t['weakStudents']} of ${t['students']} student(s) weak'),
              ]),
            const AttendanceSection('Student progress'),
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                label: const Text('Weak students only'),
                selected: _weakOnly,
                onSelected: (v) => setState(() => _weakOnly = v),
              ),
            ),
            if (shown.isEmpty) const AttendanceEmpty('No students to show.'),
            for (final s in shown)
              AttendanceCard(
                onTap: () => openAttendancePage(
                    context,
                    AcademicDashboard(
                      path: '/api/admin/academics/students/${s['studentId']}',
                      title: '${s['name']}',
                    )),
                children: [
                  AttendanceTitle('${s['name']}'),
                  AttendanceNote('Average ${percent(s['average'])} · ${s['results']} result(s)'),
                  Wrap(spacing: 6, children: [
                    if (s['trend'] != 'NotEnoughData') academicBadge('${s['trend']}'),
                    if (s['isWeak'] == true) academicBadge('Weak'),
                    if (s['consistentlyWeak'] == true)
                      const AttendanceBadge(status: 'Absent', label: 'Consistently weak'),
                  ]),
                ],
              ),
          ];
        },
      );
}

class AcademicSettings extends StatefulWidget {
  const AcademicSettings({super.key});

  @override
  State<AcademicSettings> createState() => _AcademicSettingsState();
}

class _AcademicSettingsState extends State<AcademicSettings> {
  final _weak = TextEditingController();
  final _strong = TextEditingController();
  final _margin = TextEditingController();
  final _hours = TextEditingController();
  String _policy = 'Latest';

  @override
  void dispose() {
    for (final c in [_weak, _strong, _margin, _hours]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final weak = num.tryParse(_weak.text.trim());
    final strong = num.tryParse(_strong.text.trim());
    final margin = num.tryParse(_margin.text.trim());
    final hours = int.tryParse(_hours.text.trim());
    if (weak == null || strong == null || margin == null || hours == null) {
      showAttendanceMessage(context, 'Fill in every field with a number.', error: true);
      return;
    }
    await academicAction(
        context,
        () => AcademicService.put('/api/admin/academics/settings', {
              'weakThreshold': weak,
              'strongThreshold': strong,
              'trendMargin': margin,
              'deadlineReminderHours': hours,
              'retakePolicy': _policy,
            }));
  }

  Widget _field(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: attendanceInput(label),
        ),
      );

  @override
  Widget build(BuildContext context) => AttendancePage<bool>(
        title: 'Academic Settings',
        load: () async {
          final s = await AcademicService.get('/api/admin/academics/settings') as Map;
          _weak.text = num2(s['weakThreshold']);
          _strong.text = num2(s['strongThreshold']);
          _margin.text = num2(s['trendMargin']);
          _hours.text = '${s['deadlineReminderHours']}';
          _policy = '${s['retakePolicy']}';
          return true;
        },
        builder: (context, _) => [
          _field(_weak, 'Weak topic: average below (%)'),
          _field(_strong, 'Strong topic: average at or above (%)'),
          _field(_margin, 'Consistent: change within (points)'),
          _field(_hours, 'Deadline reminder (hours before)'),
          AttendanceDropdown<String>(
            label: 'Retake result that counts',
            placeholder: 'Choose',
            selected: [_policy],
            onChanged: (v) => setState(() => _policy = v.first),
            options: const [
              AttendanceOption('Latest', 'Latest attempt'),
              AttendanceOption('Best', 'Best attempt'),
              AttendanceOption('Original', 'Original attempt'),
            ],
          ),
          AttendanceButton(title: 'Save settings', onPressed: _save),
        ],
      );
}
