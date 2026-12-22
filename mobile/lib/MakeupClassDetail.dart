import 'package:flutter/material.dart';

import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/attendance_api.dart';

// =====================================================
// ONE MAKE-UP CLASS
// Equivalent of RN `MakeupScreens.js -> MakeupDetail`.
//
// Backend visibility:
// - Tutor: `students` contains non-rejected rows (`isRequired == true`).
// - Student / Parent: `students` contains ONLY the viewer's own child/student
//   rows (which may have `isRequired == false` if they were automatically
//   released after group attendance was corrected).
// =====================================================

class MakeupClassDetail extends StatefulWidget {
  const MakeupClassDetail({
    super.key,
    required this.makeupClassId,
    required this.role,
  });

  final int makeupClassId;
  final AttendanceRole role;

  @override
  State<MakeupClassDetail> createState() => _MakeupClassDetailState();
}

class _MakeupClassDetailState extends State<MakeupClassDetail> {
  final Map<int, String> _marks = {};
  bool _busy = false;

  bool get _isTutor => widget.role == AttendanceRole.tutor;

  Future<void> _update(
    String path,
    Object? body,
    Future<void> Function() reload,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);

    try {
      final result = await AttendanceApi.put(path, body);
      if (!mounted) return;
      AttendanceApi.refreshNotifications();
      final message = result is Map ? attStr(result['message']) : '';
      showAttendanceMessage(context, message.isEmpty ? 'Saved.' : message);
      await reload();
    } catch (e) {
      if (!mounted) return;
      showAttendanceMessage(context, attendanceMessageOf(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelClass(Future<void> Function() reload) async {
    final confirmed = await confirmAttendanceAction(
      context,
      title: 'Cancel Class',
      message:
          'Cancel this make-up class? Students and parents will be notified.',
      cancelLabel: 'Keep',
      confirmLabel: 'Cancel Class',
    );
    if (!confirmed || !mounted) return;

    await _update(
      'MakeupClass/tutor/${widget.makeupClassId}/cancel',
      null,
      reload,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kAttBackground,
      appBar: attendanceAppBar('Make-Up Class'),
      body: LoadView<Map<String, dynamic>>(
        load: () async {
          final data = jsonMap(
            await AttendanceApi.get('MakeupClass/${widget.makeupClassId}'),
          );
          // Saved server values are now authoritative (LoadView rebuilds).
          _marks.clear();
          return data;
        },
        builder: _content,
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    Map<String, dynamic> makeup,
    Future<void> Function() reload,
  ) {
    final allRows = jsonList(makeup['students']);
    final studentsToShow = _isTutor
        ? allRows.where((s) => s['isRequired'] != false).toList()
        : allRows;
    final requiredForTutor = studentsToShow;

    final canMark = _isTutor && makeup['status'] != 'Cancelled';
    final status = attStr(makeup['status']);
    final classDate = shortDate(makeup['classDate']);
    final today = apiDate(DateTime.now());
    final dateReached = classDate.isNotEmpty && classDate.compareTo(today) <= 0;
    final hasReleasedForViewer =
        !_isTutor && studentsToShow.any((s) => s['isRequired'] != true);

    String? statusOf(Map<String, dynamic> student) {
      final id = attInt(student['studentId']);
      final saved = attStr(student['attendanceStatus']);
      return _marks[id] ?? (saved.isEmpty ? null : saved);
    }

    final allMarked =
        requiredForTutor.isNotEmpty &&
        requiredForTutor.every(
          (s) => kAttendanceStatuses.contains(statusOf(s)),
        );

    return [
      AttendanceCard(
        children: [
          CardTitle(
            attStr(makeup['courseTitle'], 'Make-up class'),
            badge: StatusBadge(status),
          ),
          CardText('Group: ${attStr(makeup['groupName'], 'Group')}'),
          CardText('Tutor: ${attStr(makeup['tutorName'], 'Tutor')}'),
          CardText('Date: ${niceDate(makeup['classDate'])}'),
          CardText('Time: ${timeRange(makeup)}'),
          CardText('Room: ${_roomText(makeup, status)}'),
          if (attStr(makeup['remarks']).isNotEmpty)
            CardText('Note: ${makeup['remarks']}'),
        ],
      ),
      const SectionTitle('Topics'),
      AttendanceCard(
        children: [
          if (jsonList(makeup['topics']).isEmpty)
            const CardText('No topics listed.'),
          for (final topic in jsonList(makeup['topics']))
            CardText('• ${attStr(topic['topicName'], 'Topic')}'),
        ],
      ),
      if (hasReleasedForViewer)
        AttendanceCard(
          color: kAttPrimaryLight.withValues(alpha: 0.6),
          children: const [
            CardTitle('Make-up requirement updated'),
            CardText(
              'Some attendance records were marked No longer required because '
              'earlier attendance was corrected. The class itself may still be '
              'Scheduled for other students who need it.',
            ),
          ],
        ),
      SectionTitle(_isTutor ? 'Students' : 'Attendance'),
      if (studentsToShow.isEmpty)
        EmptyText(
          _isTutor
              ? 'No students are currently required for this class.'
              : 'No record for your account on this make-up class.',
        ),
      for (final student in studentsToShow)
        _studentCard(student, canMark, statusOf(student)),
      if (canMark) ...[
        if (!dateReached) ...[
          CardText(
            'Attendance can be marked on or after the class date '
            '(${niceDate(makeup['classDate'])}).',
            color: kAttWarning,
          ),
          const SizedBox(height: 6),
        ] else
          const CardText(
            'Attendance can be updated even after it was first saved.',
          ),
        const SizedBox(height: 8),
        PrimaryButton(
          label: status == 'Completed'
              ? 'Update Make-Up Attendance'
              : 'Save Make-Up Attendance',
          busy: _busy,
          onPressed: (!allMarked || !dateReached)
              ? null
              : () => _update(
                  'MakeupClass/tutor/${widget.makeupClassId}/attendance',
                  {
                    'attendance': [
                      for (final student in requiredForTutor)
                        {
                          'studentId': attInt(student['studentId']),
                          'status': statusOf(student),
                        },
                    ],
                  },
                  reload,
                ),
        ),
        const CardText(
          'Present and Late complete a missed topic. Absent or Excused keeps '
          'the topic open so it can be scheduled again.',
        ),
        const SizedBox(height: 10),
      ],
      if (_isTutor && status == 'Scheduled')
        SecondaryButton(
          label: 'Cancel Class',
          danger: true,
          onPressed: _busy ? null : () => _cancelClass(reload),
        ),
    ];
  }

  Widget _studentCard(
    Map<String, dynamic> student,
    bool canMark,
    String? currentStatus,
  ) {
    final required = student['isRequired'] == true;
    final note = attStr(student['remarks']);

    return AttendanceCard(
      children: [
        CardTitle(attStr(student['studentName'], 'Student')),
        const SizedBox(height: 8),
        if (canMark)
          StatusPicker(
            selected: currentStatus,
            enabled: !_busy,
            onSelected: (value) =>
                setState(() => _marks[attInt(student['studentId'])] = value),
          )
        else if (!_isTutor && !required) ...[
          const StatusBadge('Released', label: 'No longer required'),
          if (note.isNotEmpty) CardText(note),
        ] else if (currentStatus != null && currentStatus.isNotEmpty)
          StatusBadge(currentStatus)
        else
          const CardText('Not marked yet'),
      ],
    );
  }

  String _roomText(Map<String, dynamic> makeup, String status) {
    final room = attStr(makeup['roomName']);
    if (room.isNotEmpty) return room;
    if (status == 'Cancelled') return 'Released (class cancelled)';
    return 'To be announced';
  }
}











































// import 'package:flutter/material.dart';

// import 'package:house_of_tutor/AttendanceWidgets.dart';
// import 'package:house_of_tutor/services/attendance_api.dart';

// // =====================================================
// // ONE MAKE-UP CLASS
// //
// // Everyone sees the details. The tutor also marks
// // attendance and can cancel a scheduled class.
// // =====================================================

// class MakeupClassDetail extends StatefulWidget {
//   const MakeupClassDetail({
//     super.key,
//     required this.makeupClassId,
//     required this.role,
//   });

//   final int makeupClassId;
//   final AttendanceRole role;

//   @override
//   State<MakeupClassDetail> createState() => _MakeupClassDetailState();
// }

// class _MakeupClassDetailState extends State<MakeupClassDetail> {
//   /// The tutor's unsaved choices, studentId -> status.
//   final Map<int, String> _marks = {};
//   bool _busy = false;

//   bool get _isTutor => widget.role == AttendanceRole.tutor;

//   Future<void> _update(
//     String path,
//     Object? body,
//     Future<void> Function() reload,
//   ) async {
//     setState(() => _busy = true);

//     try {
//       final result = await AttendanceApi.put(path, body);
//       if (!mounted) return;

//       final message = result is Map ? result['message'] : null;
//       showAttendanceMessage(context, '${message ?? 'Saved.'}');
//       await reload();
//     } catch (e) {
//       if (!mounted) return;
//       showAttendanceMessage(context, e.toString(), error: true);
//     } finally {
//       if (mounted) setState(() => _busy = false);
//     }
//   }

//   Future<void> _cancelClass(Future<void> Function() reload) async {
//     final confirmed = await confirmAttendanceAction(
//       context,
//       title: 'Cancel Class',
//       message: 'Cancel this make-up class? Students will be notified.',
//       cancelLabel: 'Keep',
//       confirmLabel: 'Cancel Class',
//     );
//     if (!confirmed || !mounted) return;

//     await _update(
//       '/api/MakeupClass/tutor/${widget.makeupClassId}/cancel',
//       null,
//       reload,
//     );
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: kAttBackground,
//       appBar: attendanceAppBar('Make-Up Class'),
//       body: LoadView<Map<String, dynamic>>(
//         load: () async => Map<String, dynamic>.from(
//           await AttendanceApi.get(
//             '/api/MakeupClass/${widget.makeupClassId}',
//           ) as Map,
//         ),
//         builder: _content,
//       ),
//     );
//   }

//   List<Widget> _content(
//     BuildContext context,
//     Map<String, dynamic> makeup,
//     Future<void> Function() reload,
//   ) {
//     final required = jsonList(makeup['students'])
//         .where((s) => s['isRequired'] == true)
//         .toList();
//     final canMark = _isTutor && makeup['status'] != 'Cancelled';

//     String? statusOf(Map<String, dynamic> student) =>
//         _marks[student['studentId']] ?? student['attendanceStatus'] as String?;

//     return [
//       AttendanceCard(
//         children: [
//           CardTitle(
//             '${makeup['courseTitle']}',
//             badge: StatusBadge('${makeup['status']}'),
//           ),
//           CardText('Group: ${makeup['groupName']}'),
//           CardText('Tutor: ${makeup['tutorName']}'),
//           CardText('Date: ${niceDate(makeup['classDate'])}'),
//           CardText('Time: ${timeRange(makeup)}'),
//           CardText('Room: ${makeup['roomName'] ?? 'To be announced'}'),
//           if ('${makeup['remarks'] ?? ''}'.isNotEmpty)
//             CardText('Note: ${makeup['remarks']}'),
//         ],
//       ),
//       const SectionTitle('Topics'),
//       AttendanceCard(
//         children: [
//           for (final topic in jsonList(makeup['topics']))
//             CardText('• ${topic['topicName']}'),
//         ],
//       ),
//       SectionTitle(_isTutor ? 'Students' : 'Attendance'),
//       if (required.isEmpty)
//         const EmptyText('No students are required to attend.'),
//       for (final student in required)
//         AttendanceCard(
//           children: [
//             CardTitle('${student['studentName']}'),
//             const SizedBox(height: 8),
//             if (canMark)
//               StatusPicker(
//                 selected: statusOf(student),
//                 onSelected: (status) => setState(
//                   () => _marks[student['studentId'] as int] = status,
//                 ),
//               )
//             else if (student['attendanceStatus'] != null)
//               StatusBadge('${student['attendanceStatus']}')
//             else
//               const CardText('Not marked yet'),
//           ],
//         ),
//       if (canMark) ...[
//         PrimaryButton(
//           label: 'Save Make-Up Attendance',
//           busy: _busy,
//           onPressed:
//               required.isEmpty || required.any((s) => statusOf(s) == null)
//                   ? null
//                   : () => _update(
//                         '/api/MakeupClass/tutor/'
//                         '${widget.makeupClassId}/attendance',
//                         {
//                           'attendance': [
//                             for (final student in required)
//                               {
//                                 'studentId': student['studentId'],
//                                 'status': statusOf(student),
//                               },
//                           ],
//                         },
//                         reload,
//                       ),
//         ),
//         const CardText('Attendance can be saved on or after the class date.'),
//         const SizedBox(height: 10),
//       ],
//       if (_isTutor && makeup['status'] == 'Scheduled')
//         SecondaryButton(
//           label: 'Cancel Class',
//           danger: true,
//           onPressed: _busy ? null : () => _cancelClass(reload),
//         ),
//     ];
//   }
// }
