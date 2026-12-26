import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicWidgets.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/academic_service.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

/// What each student of a study group owes, and the button that ends the group.
class TutorEndGroup extends StatefulWidget {
  const TutorEndGroup({super.key, required this.groupId});

  final int groupId;

  @override
  State<TutorEndGroup> createState() => _TutorEndGroupState();
}

class _TutorEndGroupState extends State<TutorEndGroup> {
  final _page = GlobalKey<AttendancePageState<Map<String, dynamic>>>();
  final Map<int, bool> _charge = {};
  bool _busy = false;

  String get _base => '/api/GroupFee/tutor/groups/${widget.groupId}';

  Future<void> _end(List<Map<String, dynamic>> disputed) async {
    if (_busy) return;
    if (disputed.any((d) => !_charge.containsKey(d['attendanceId']))) {
      showAttendanceMessage(context, 'Choose Charge or Waive for every rejected record.',
          error: true);
      return;
    }
    if (!await confirmAcademic(context, 'End group',
            'Fees are created and attendance can no longer be changed. This cannot be undone.') ||
        !mounted) {
      return;
    }
    setState(() => _busy = true);
    await academicAction(
      context,
      () => AcademicService.post('$_base/end', {
        'decisions': [
          for (final d in disputed)
            {'attendanceId': d['attendanceId'], 'charge': _charge[d['attendanceId']]},
        ],
      }),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => AttendancePage<Map<String, dynamic>>(
        key: _page,
        title: 'Group Fees',
        load: () async => Map<String, dynamic>.from(
            await AcademicService.get('$_base/preview') as Map),
        builder: (context, data) {
          final students = rows(data['students']);
          final disputed = rows(data['disputed']);
          final ended = data['ended'] == true;
          return [
            AttendanceCard(children: [
              AttendanceTitle('${data['groupName']}'),
              AttendanceNote(ended
                  ? 'This group has ended.'
                  : 'Not billed yet: Rs. ${num2(data['total'])}'),
              const AttendanceNote(
                  'A class costs your hourly rate times its length, shared by the students who attended.'),
            ]),
            if (students.isNotEmpty) const AttendanceSection('Not billed yet'),
            for (final s in students)
              AttendanceCard(children: [
                AttendanceTitle('${s['studentName']}'),
                AttendanceNote('${s['sessions']} class(es) · Rs. ${num2(s['amount'])}'),
              ]),
            if (students.isEmpty && !ended)
              const AttendanceEmpty('No classes to bill.'),
            if (disputed.isNotEmpty)
              const AttendanceSection('Rejected by the student'),
            for (final d in disputed)
              AttendanceCard(children: [
                AttendanceTitle('${d['studentName']}'),
                AttendanceNote(
                    '${niceDate('${d['classDate']}')}, ${niceTime('${d['startTime']}')} · Rs. ${num2(d['amount'])}'),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  emptySelectionAllowed: true,
                  segments: const [
                    ButtonSegment(value: true, label: Text('Charge')),
                    ButtonSegment(value: false, label: Text('Waive')),
                  ],
                  selected: {?_charge[d['attendanceId']]},
                  onSelectionChanged: (value) => setState(() => value.isEmpty
                      ? _charge.remove(d['attendanceId'])
                      : _charge[d['attendanceId'] as int] = value.first),
                ),
              ]),
            if (!ended)
              AttendanceButton(
                title: 'End Group & Create Fees',
                danger: true,
                busy: _busy,
                onPressed: () => _end(disputed),
              ),
          ];
        },
      );
}
