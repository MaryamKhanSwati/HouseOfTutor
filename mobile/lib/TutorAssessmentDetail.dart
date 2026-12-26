import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicWidgets.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/TutorAssessmentForm.dart';
import 'package:house_of_tutor/services/academic_service.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

/// Publish, enter marks, review submissions, correct results and create retakes.
class TutorAssessmentDetail extends StatefulWidget {
  const TutorAssessmentDetail({super.key, required this.assessmentId});

  final int assessmentId;

  @override
  State<TutorAssessmentDetail> createState() => _TutorAssessmentDetailState();
}

/// What the tutor has typed for one student and not yet saved.
class _Entry {
  _Entry(Map<String, dynamic> s)
      : marks = TextEditingController(text: s['marks'] == null ? '' : num2(s['marks'])),
        feedback = TextEditingController(text: '${s['feedback'] ?? ''}'),
        absent = s['isAbsent'] == true;

  final TextEditingController marks;
  final TextEditingController feedback;
  bool absent;
  bool changed = false;
}

class _TutorAssessmentDetailState extends State<TutorAssessmentDetail> {
  final _page = GlobalKey<AttendancePageState<Map<String, dynamic>>>();
  final Map<int, _Entry> _entries = {};
  bool _busy = false;

  String get _base => '/api/assessments/${widget.assessmentId}';

  Future<Map<String, dynamic>> _load() async {
    final data = Map<String, dynamic>.from(await AcademicService.get(_base) as Map);
    // Unsaved typing survives a refresh; everything else follows the server.
    for (final s in rows(data['students'])) {
      final id = s['studentId'] as int;
      if (_entries[id]?.changed != true || s['published'] == true) {
        _entries[id] = _Entry(s);
      }
    }
    return data;
  }

  Future<void> _run(Future<dynamic> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await academicAction(context, action);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) await _page.currentState?.reload();
  }

  Future<void> _uploadQuestion() async {
    final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: assessmentFileTypes);
    final path = picked?.files.single.path;
    if (path == null) return;
    await _run(() => AttendanceService.read(
        ApiClient.uploadFile('$_base/question-file', file: File(path), fields: const {})));
  }

  bool get _unsaved => _entries.values.any((e) => e.changed);

  Future<void> _saveMarks(Map<String, dynamic> a) async {
    final list = <Map<String, dynamic>>[];
    for (final s in rows(a['students'])) {
      final entry = _entries[s['studentId']]!;
      if (!entry.changed || s['published'] == true) continue;
      final text = entry.marks.text.trim();
      final marks = text.isEmpty ? null : num.tryParse(text);
      if (!entry.absent &&
          text.isNotEmpty &&
          (marks == null || marks < 0 || marks > (a['totalMarks'] as num))) {
        showAttendanceMessage(context,
            '${s['name']}: marks must be between 0 and ${num2(a['totalMarks'])}.',
            error: true);
        return;
      }
      list.add({
        'studentId': s['studentId'],
        'marks': entry.absent ? null : marks,
        'isAbsent': entry.absent,
        'feedback': entry.feedback.text.trim(),
      });
    }
    if (list.isEmpty) {
      showAttendanceMessage(context, 'No changes to save.');
      return;
    }
    await _run(() async {
      final result = await AcademicService.put('$_base/marks', {'entries': list});
      for (final e in _entries.values) {
        e.changed = false;
      }
      return result;
    });
  }

  Future<void> _publishResults() async {
    if (_unsaved) {
      showAttendanceMessage(context, 'Save your changes before publishing.', error: true);
      return;
    }
    if (await confirmAcademic(context, 'Publish results',
        'Students and parents will see all saved results. Have you checked them?')) {
      await _run(() => AcademicService.post('$_base/publish-results'));
    }
  }

  /// A small form used for corrections and reviews.
  Future<Map<String, dynamic>?> _markDialog(String title, Map<String, dynamic> s,
      {required bool correction}) {
    final marks = TextEditingController(text: s['marks'] == null ? '' : num2(s['marks']));
    final feedback = TextEditingController(text: '${s['feedback'] ?? ''}');
    final reason = TextEditingController();
    var absent = s['isAbsent'] == true;
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, update) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: marks,
                  enabled: !absent,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: attendanceInput('Marks'),
                ),
                if (correction)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Absent'),
                    value: absent,
                    onChanged: (v) => update(() => absent = v == true),
                  ),
                const SizedBox(height: 10),
                TextField(
                    controller: feedback,
                    maxLines: 3,
                    maxLength: 2000,
                    decoration: attendanceInput('Feedback')),
                if (correction)
                  TextField(
                      controller: reason,
                      maxLength: 500,
                      decoration: attendanceInput('Reason for correction (required)')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, {
                'marks': absent ? null : num.tryParse(marks.text.trim()),
                if (correction) 'isAbsent': absent,
                'feedback': feedback.text.trim(),
                if (correction) 'reason': reason.text.trim(),
              }),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _history(Map<String, dynamic> s) async {
    try {
      final history = rows(await AcademicService.get(
          '$_base/students/${s['studentId']}/history'));
      if (!mounted) return;
      String value(Map<String, dynamic> h, String marks, String absent) =>
          h[absent] == true ? 'Absent' : num2(h[marks]);
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text('Corrections · ${s['name']}'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final h in history)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                        '${value(h, 'oldMarks', 'oldIsAbsent')} → ${value(h, 'newMarks', 'newIsAbsent')}\n${h['reason']}\n${h['correctedBy']}, ${dayTime(h['correctedAt'])} (UTC)'),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Close'))
          ],
        ),
      );
    } catch (error) {
      if (mounted) showAttendanceMessage(context, '$error', error: true);
    }
  }

  Future<void> _retake(Map<String, dynamic> a) async {
    final students = rows(a['students']).where((s) => s['enrolled'] == true).toList();
    var chosen = <int>[
      for (final s in students)
        if (s['result'] == 'Failed' || s['result'] == 'Absent') s['studentId'] as int
    ];
    DateTime? date;
    DateTime? deadline;
    final assignment = a['assessmentType'] == 'Assignment';
    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, update) => AlertDialog(
          title: const Text('Create retake'),
          content: SizedBox(
            width: 400,
            child: ListView(
              shrinkWrap: true,
              children: [
                const Text('The original result is kept. Failed and absent students are preselected.'),
                AttendanceDropdown<int>(
                  label: 'Students',
                  placeholder: 'Choose students',
                  multiple: true,
                  selected: chosen,
                  onChanged: (v) => update(() => chosen = v),
                  options: [
                    for (final s in students)
                      AttendanceOption(s['studentId'] as int, '${s['name']}'),
                  ],
                ),
                AttendanceField(
                  label: 'Retake date',
                  value: date == null ? null : day(date!.toIso8601String()),
                  placeholder: 'Choose date',
                  icon: Icons.event,
                  onTap: () async {
                    final picked = await pickDay(dialog, date);
                    if (picked != null) update(() => date = picked);
                  },
                ),
                if (assignment)
                  AttendanceField(
                    label: 'Deadline',
                    value: deadline == null ? null : dayTime(deadline!.toIso8601String()),
                    placeholder: 'Choose date and time',
                    icon: Icons.schedule,
                    onTap: () async {
                      final picked = await pickDayTime(dialog, deadline);
                      if (picked != null) update(() => deadline = picked);
                    },
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, {
                'studentIds': chosen,
                'assessmentDate': date == null ? null : isoLocal(date!).split('T').first,
                'submissionDeadline': deadline == null ? null : isoLocal(deadline!),
              }),
              child: const Text('Create draft'),
            ),
          ],
        ),
      ),
    );
    if (body != null) await _run(() => AcademicService.post('$_base/retake', body));
  }

  @override
  Widget build(BuildContext context) => AttendancePage<Map<String, dynamic>>(
        key: _page,
        title: 'Assessment',
        load: _load,
        builder: (context, a) {
          final status = '${a['status']}';
          final students = rows(a['students']);
          final assignment = a['assessmentType'] == 'Assignment';
          return [
            AttendanceCard(children: [
              AttendanceTitle(
                  '${a['title']}${a['retakeOfAssessmentId'] != null ? ' (retake)' : ''}'),
              AttendanceNote('${a['courseTitle']} · ${assessmentTypes[a['assessmentType']]}'),
              AttendanceNote(
                  'Date ${day(a['assessmentDate'])} · total ${num2(a['totalMarks'])} · passing ${num2(a['passingMarks'])}'),
              if (assignment) AttendanceNote('Deadline ${dayTime(a['submissionDeadline'])}'),
              if ((a['topicNames'] as List).isNotEmpty)
                AttendanceNote('Topics: ${(a['topicNames'] as List).join(', ')}'),
              if (a['questionFileName'] != null)
                questionFileButton(context, widget.assessmentId, a['questionFileName']),
              const SizedBox(height: 6),
              Align(alignment: Alignment.centerLeft, child: academicBadge(status)),
              if (status == 'Draft') ...[
                AttendanceButton(
                  title: a['questionFileName'] == null ? 'Attach question file' : 'Replace question file',
                  outlined: true,
                  onPressed: _uploadQuestion,
                ),
                if (a['questionFileName'] != null)
                  AttendanceButton(
                    title: 'Remove question file',
                    outlined: true,
                    danger: true,
                    onPressed: () => _run(() => AttendanceService.read(
                        ApiClient.delete('$_base/question-file'))),
                  ),
                AttendanceButton(
                  title: 'Edit',
                  outlined: true,
                  onPressed: () async {
                    await openAttendancePage(context, TutorAssessmentForm(existing: a));
                    _page.currentState?.reload();
                  },
                ),
                AttendanceButton(
                  title: 'Publish to students',
                  busy: _busy,
                  onPressed: () async {
                    if (await confirmAcademic(context, 'Publish',
                        'Details cannot be edited after publishing.')) {
                      await _run(() => AcademicService.post('$_base/publish'));
                    }
                  },
                ),
              ] else ...[
                AttendanceButton(
                    title: 'Create retake / reassessment',
                    outlined: true,
                    onPressed: () => _retake(a)),
                if (status == 'Published')
                  AttendanceButton(
                    title: 'Close assessment',
                    outlined: true,
                    danger: true,
                    onPressed: () async {
                      if (await confirmAcademic(context, 'Close',
                          'No more submissions will be accepted. Marks can still be entered.')) {
                        await _run(() => AcademicService.post('$_base/close'));
                      }
                    },
                  ),
              ],
            ]),
            const AttendanceSection('Students'),
            if (students.isEmpty) const AttendanceEmpty('No enrolled students.'),
            for (final s in students) _studentCard(a, s),
            if (status != 'Draft' && students.isNotEmpty) ...[
              AttendanceButton(
                  title: 'Save marks as draft', busy: _busy, onPressed: () => _saveMarks(a)),
              AttendanceButton(title: 'Publish results', onPressed: _publishResults),
            ],
          ];
        },
      );

  Widget _studentCard(Map<String, dynamic> a, Map<String, dynamic> s) {
    final id = s['studentId'] as int;
    final entry = _entries[id]!;
    final published = s['published'] == true;
    final open = a['status'] != 'Draft' && !published && s['enrolled'] == true;
    final submission = s['submissionStatus'];
    return AttendanceCard(
      key: ValueKey(id),
      children: [
        AttendanceTitle('${s['name']}'),
        if (s['enrolled'] != true) const AttendanceNote('No longer enrolled.'),
        if (a['retakeOfAssessmentId'] != null)
          AttendanceNote('Original marks: ${num2(s['originalMarks'])}'),
        if (submission != null)
          Align(alignment: Alignment.centerLeft, child: academicBadge('$submission')),
        for (final file in rows(s['files']))
          TextButton.icon(
            onPressed: () => saveDownload(context,
                '/api/academics/files/${file['fileId']}', '${file['originalName']}'),
            icon: const Icon(Icons.download),
            label: Text(
                '${file['originalName']}${file['isCurrent'] == true ? '' : ' (replaced)'}'),
          ),
        if (open) ...[
          const SizedBox(height: 8),
          TextField(
            controller: entry.marks,
            enabled: !entry.absent,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: attendanceInput('Marks out of ${num2(a['totalMarks'])}'),
            onChanged: (_) => entry.changed = true,
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Absent'),
            value: entry.absent,
            onChanged: (v) => setState(() {
              entry.absent = v == true;
              entry.changed = true;
              if (entry.absent) entry.marks.clear();
            }),
          ),
          TextField(
            controller: entry.feedback,
            decoration: attendanceInput('Feedback (optional)'),
            onChanged: (_) => entry.changed = true,
          ),
          if (s['result'] != null)
            AttendanceNote('Saved draft: ${s['result']} ${percent(s['percentage'])}'),
          if (s['submittedAt'] != null)
            AttendanceButton(
              title: 'Review submission',
              outlined: true,
              onPressed: () async {
                final body = await _markDialog('Review · ${s['name']}', s, correction: false);
                if (body != null) {
                  entry.changed = false;
                  await _run(() => AcademicService.post('$_base/students/$id/review', body));
                }
              },
            ),
        ],
        if (published) ...[
          Text(s['isAbsent'] == true
              ? 'Published: Absent'
              : 'Published: ${num2(s['marks'])}/${num2(a['totalMarks'])} · ${percent(s['percentage'])} · ${s['result']}'),
          AttendanceButton(
            title: 'Correct result',
            outlined: true,
            onPressed: () async {
              final body = await _markDialog('Correct · ${s['name']}', s, correction: true);
              if (body != null) {
                await _run(() => AcademicService.post('$_base/students/$id/correct', body));
              }
            },
          ),
          if ((s['corrections'] ?? 0) > 0)
            TextButton(
                onPressed: () => _history(s),
                child: Text('Correction history (${s['corrections']})')),
        ],
        if (a['assessmentType'] == 'Assignment' && a['status'] != 'Draft' && !published)
          TextButton(
            onPressed: () async {
              final until = await pickDayTime(
                  context, DateTime.now().add(const Duration(days: 1)));
              if (until != null) {
                await _run(() => AcademicService.post(
                    '$_base/students/$id/allow-resubmission', {'until': isoLocal(until)}));
              }
            },
            child: const Text('Allow resubmission until…'),
          ),
        if (s['resubmissionUntil'] != null)
          AttendanceNote('Resubmission allowed until ${dayTime(s['resubmissionUntil'])}'),
      ],
    );
  }
}
