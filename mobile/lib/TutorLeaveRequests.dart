import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicWidgets.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/academic_service.dart';

/// Leave asked by students for single one-to-one classes.
class TutorLeaveRequests extends StatefulWidget {
  const TutorLeaveRequests({super.key});

  @override
  State<TutorLeaveRequests> createState() => _TutorLeaveRequestsState();
}

class _TutorLeaveRequestsState extends State<TutorLeaveRequests> {
  final _page = GlobalKey<AttendancePageState<List<Map<String, dynamic>>>>();
  bool _busy = false;

  Future<void> _decide(Map<String, dynamic> item, bool approve) async {
    if (_busy ||
        !await confirmAcademic(
          context,
          approve ? 'Approve leave' : 'Reject leave',
          '${item['studentName']}, ${day(item['classDate'])}, ${item['time']}',
        ) ||
        !mounted) {
      return;
    }
    setState(() => _busy = true);
    await academicAction(
      context,
      () => AcademicService.put(
          '/api/Tutor/decide-leave/${item['requestId']}', {'approve': approve}),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => AttendancePage<List<Map<String, dynamic>>>(
        key: _page,
        title: 'Class Leave Requests',
        load: () async => rows(await AcademicService.get('/api/Tutor/leave-requests')),
        builder: (context, items) => [
          if (items.isEmpty) const AttendanceEmpty('No leave requests.'),
          for (final item in items)
            AttendanceCard(children: [
              AttendanceTitle('${item['studentName']}'),
              AttendanceNote('${item['courseTitle']}'),
              AttendanceNote('${day(item['classDate'])}, ${item['time']}'),
              AttendanceNote('Reason: ${item['leaveReason']}'),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: AttendanceBadge(
                  status: switch (item['leaveStatus']) {
                    'Approved' => 'Present',
                    'Rejected' => 'Absent',
                    _ => 'Late',
                  },
                  label: '${item['leaveStatus']}',
                ),
              ),
              if (item['canDecide'] == true) ...[
                AttendanceButton(
                    title: 'Approve', busy: _busy, onPressed: () => _decide(item, true)),
                AttendanceButton(
                    title: 'Reject',
                    outlined: true,
                    danger: true,
                    onPressed: () => _decide(item, false)),
              ],
            ]),
        ],
      );
}
