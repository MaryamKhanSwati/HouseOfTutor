import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicWidgets.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/TutorIndividualAttendance.dart'
    show attendanceTopics, verificationBadge;
import 'package:house_of_tutor/services/academic_service.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

/// The student accepts or rejects the attendance a tutor recorded.
class StudentAttendanceVerify extends StatefulWidget {
  const StudentAttendanceVerify({super.key});

  @override
  State<StudentAttendanceVerify> createState() => _StudentAttendanceVerifyState();
}

class _StudentAttendanceVerifyState extends State<StudentAttendanceVerify> {
  final _page = GlobalKey<AttendancePageState<List<Map<String, dynamic>>>>();
  bool _busy = false;

  Future<void> _reply(Map<String, dynamic> record, String decision) async {
    if (_busy) return;
    String? reason;
    if (decision == 'Rejected') {
      reason = await askReason(context,
          title: 'Why is this attendance wrong?', action: 'Reject', max: 500);
      if (reason == null || !mounted) return;
    }
    setState(() => _busy = true);
    await academicAction(
      context,
      () => AcademicService.put(
          '/api/Attendance/student/attendance/${record['kind']}/${record['attendanceId']}/verify',
          {'decision': decision, 'reason': reason}),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => AttendancePage<List<Map<String, dynamic>>>(
        key: _page,
        title: 'Confirm Attendance',
        load: () async {
          final all =
              rows(await AcademicService.get('/api/Attendance/student/attendance/history'));
          return [
            ...all.where((r) => r['canVerify'] == true),
            ...all.where((r) => r['canVerify'] != true),
          ];
        },
        builder: (context, records) => [
          if (records.isEmpty) const AttendanceEmpty('No attendance records yet.'),
          for (final r in records)
            AttendanceCard(children: [
              AttendanceTitle('${r['courseTitle']}'),
              AttendanceNote('${r['tutorName']} · ${r['groupName'] ?? 'One-to-one'}'),
              AttendanceNote(
                  '${niceDate('${r['classDate']}')}, ${niceTimeRange('${r['startTime']}', '${r['endTime']}')}'),
              AttendanceNote('Topics: ${attendanceTopics(r['topics'])}'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                AttendanceBadge(status: '${r['attendanceStatus']}'),
                if (r['canVerify'] != true) verificationBadge(r['verificationStatus']),
              ]),
              if (r['rejectionReason'] != null)
                AttendanceNote('Your reason: ${r['rejectionReason']}'),
              if (r['canVerify'] == true) ...[
                AttendanceButton(
                    title: 'Accept', busy: _busy, onPressed: () => _reply(r, 'Accepted')),
                AttendanceButton(
                    title: 'Reject',
                    outlined: true,
                    danger: true,
                    onPressed: () => _reply(r, 'Rejected')),
              ],
            ]),
        ],
      );
}
