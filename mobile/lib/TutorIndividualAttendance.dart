import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicWidgets.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/academic_service.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

typedef _Data = ({List<Map<String, dynamic>> classes, List<Map<String, dynamic>> history});

String attendanceTopics(dynamic topics) =>
    rows(topics).map((t) => '${t['topicName']}').join(', ');

/// Badge colour for the student's reply to an attendance record.
AttendanceBadge verificationBadge(dynamic status) => AttendanceBadge(
      status: switch (status) {
        'Accepted' => 'Present',
        'Rejected' => 'Absent',
        _ => 'Late',
      },
      label: switch (status) {
        'Accepted' => 'Student accepted',
        'Rejected' => 'Student rejected',
        _ => 'Waiting for student',
      },
    );

/// Attendance of one-to-one classes, and the students' replies to all records.
class TutorIndividualAttendance extends StatefulWidget {
  const TutorIndividualAttendance({super.key, this.showReplies = false});

  final bool showReplies;

  @override
  State<TutorIndividualAttendance> createState() => _TutorIndividualAttendanceState();
}

class _TutorIndividualAttendanceState extends State<TutorIndividualAttendance> {
  static const _tabs = ['Classes', 'Student replies'];
  final _page = GlobalKey<AttendancePageState<_Data>>();
  late String _tab = widget.showReplies ? _tabs.last : _tabs.first;

  Future<_Data> _load() async {
    final results = await Future.wait([
      AcademicService.get('/api/Attendance/tutor/individual-classes'),
      AcademicService.get('/api/Attendance/tutor/attendance/history'),
    ]);
    return (classes: rows(results[0]), history: rows(results[1]));
  }

  Future<void> _mark(Map<String, dynamic> item) async {
    await openAttendancePage(
        context, TutorMarkIndividualAttendance(requestId: item['requestId'] as int));
    _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => AttendancePage<_Data>(
        key: _page,
        title: 'One-to-One Attendance',
        load: _load,
        builder: (context, data) => [
          AttendanceTabs(
              options: _tabs, value: _tab, onChanged: (tab) => setState(() => _tab = tab)),
          if (_tab == _tabs.first) ...[
            if (data.classes.isEmpty)
              const AttendanceEmpty('No classes in the last 45 days.'),
            for (final c in data.classes)
              AttendanceCard(
                onTap: c['canMark'] == true ? () => _mark(c) : null,
                children: [
                  AttendanceTitle('${c['studentName']}'),
                  AttendanceNote('${c['courseTitle']}'),
                  AttendanceNote('${niceDate('${c['classDate']}')}, ${c['time']}'),
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    if (c['isMarked'] == true) ...[
                      AttendanceBadge(status: '${c['attendanceStatus']}'),
                      verificationBadge(c['verificationStatus']),
                    ],
                  ]),
                  if (c['canMark'] == true)
                    AttendanceNote(
                        c['isMarked'] == true ? 'Tap to edit' : 'Tap to mark attendance'),
                ],
              ),
          ] else ...[
            if (data.history.isEmpty) const AttendanceEmpty('No attendance records yet.'),
            for (final r in data.history)
              AttendanceCard(children: [
                AttendanceTitle('${r['studentName']}'),
                AttendanceNote(
                    '${r['courseTitle']} · ${r['groupName'] ?? 'One-to-one'}'),
                AttendanceNote(
                    '${niceDate('${r['classDate']}')}, ${niceTimeRange('${r['startTime']}', '${r['endTime']}')}'),
                AttendanceNote('Topics: ${attendanceTopics(r['topics'])}'),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  AttendanceBadge(status: '${r['attendanceStatus']}'),
                  verificationBadge(r['verificationStatus']),
                ]),
                if (r['rejectionReason'] != null)
                  AttendanceNote('Reason: ${r['rejectionReason']}'),
              ]),
          ],
        ],
      );
}

class TutorMarkIndividualAttendance extends StatefulWidget {
  const TutorMarkIndividualAttendance({super.key, required this.requestId});

  final int requestId;

  @override
  State<TutorMarkIndividualAttendance> createState() =>
      _TutorMarkIndividualAttendanceState();
}

class _TutorMarkIndividualAttendanceState extends State<TutorMarkIndividualAttendance> {
  final _remarks = TextEditingController();
  String? _status;
  List<int> _topicIds = [];
  bool _busy = false;

  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  Future<Map<String, dynamic>> _load() async {
    final data = Map<String, dynamic>.from(await AcademicService.get(
        '/api/Attendance/tutor/individual-classes/${widget.requestId}/form') as Map);
    final existing = data['existing'] as Map?;
    _status = (existing?['attendanceStatus'] ?? data['suggestedStatus']) as String?;
    _topicIds = [...(existing?['topicIds'] as List? ?? []).cast<int>()];
    _remarks.text = '${existing?['remarks'] ?? ''}';
    return data;
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_status == null || _topicIds.isEmpty) {
      showAttendanceMessage(
          context, _status == null ? 'Select the attendance.' : 'Select at least one topic.',
          error: true);
      return;
    }
    setState(() => _busy = true);
    final ok = await academicAction(
      context,
      () => AcademicService.post(
          '/api/Attendance/tutor/individual-classes/${widget.requestId}', {
        'status': _status,
        'topicIds': _topicIds,
        'remarks': _remarks.text.trim(),
      }),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AttendancePage<Map<String, dynamic>>(
        title: 'Mark Attendance',
        load: _load,
        builder: (context, data) {
          final existing = data['existing'] as Map?;
          final topics = rows(data['topics']);
          return [
            AttendanceCard(children: [
              AttendanceTitle('${data['courseTitle']}'),
              AttendanceNote(
                  '${niceDate('${data['classDate']}')}, ${niceTimeRange('${data['startTime']}', '${data['endTime']}')}'),
              if (data['leaveStatus'] == 'Approved')
                AttendanceNote('You approved leave for this class: ${data['leaveReason']}'),
              if (existing?['rejectionReason'] != null)
                AttendanceNote('Student rejected: ${existing!['rejectionReason']}'),
            ]),
            StudentStatusCard(
              studentName: '${data['studentName']}',
              status: _status,
              onChanged: (status) => setState(() => _status = status),
            ),
            if (topics.isEmpty)
              const AttendanceEmpty('The admin has not added topics for this subject yet.')
            else
              AttendanceDropdown<int>(
                label: 'Topics of this class',
                placeholder: 'Select one or more',
                multiple: true,
                selected: _topicIds,
                onChanged: (ids) => setState(() => _topicIds = ids),
                options: [
                  for (final t in topics)
                    AttendanceOption(t['topicId'] as int, '${t['topicName']}',
                        note: t['alreadyCovered'] == true ? 'Already covered' : null),
                ],
              ),
            TextField(
              controller: _remarks,
              maxLength: 300,
              decoration: attendanceInput('Remarks (optional)'),
            ),
            AttendanceButton(title: 'Save Attendance', busy: _busy, onPressed: _save),
          ];
        },
      );
}
