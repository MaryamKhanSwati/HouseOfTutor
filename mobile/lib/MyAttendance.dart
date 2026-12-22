import 'package:flutter/material.dart';

import 'package:house_of_tutor/AttendanceReport.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/attendance_api.dart';

// =====================================================
// STUDENT (OR ONE CHILD'S) SUMMARY, GROUP BY GROUP
// Equivalent of RN `AttendanceViews.js -> MyAttendance`.
// =====================================================

class MyAttendance extends StatelessWidget {
  const MyAttendance({super.key, this.studentId});

  /// Child's `studentId` when opened by a parent; null for the logged-in student.
  /// Never pass `AuthStore.userId` (which is the login User ID, not Student ID).
  final int? studentId;

  @override
  Widget build(BuildContext context) {
    final isParentView = studentId != null;
    final path = isParentView
        ? 'Attendance/parent/children/$studentId/summary'
        : 'Attendance/student/summary';

    return Scaffold(
      backgroundColor: kAttBackground,
      appBar: attendanceAppBar('Attendance'),
      body: LoadView<List<Map<String, dynamic>>>(
        load: () async => jsonList(await AttendanceApi.get(path)),
        builder: (context, groups, reload) => [
          if (groups.isEmpty)
            EmptyText(
              isParentView
                  ? 'This child is not enrolled in any LT study group yet.'
                  : 'Not enrolled in any LT study group yet.',
            ),
          for (final group in groups)
            if (attInt(group['studyGroupId']) > 0)
              AttendanceCard(
                onTap: () async {
                  await openAttendancePage(
                    context,
                    AttendanceReport(
                      role: isParentView
                          ? AttendanceRole.parent
                          : AttendanceRole.student,
                      studyGroupId: attInt(group['studyGroupId']),
                      studentId: studentId,
                    ),
                  );
                  await reload();
                },
                children: [
                  CardTitle(attStr(group['courseTitle'], 'Study group')),
                  CardText(
                    '${attStr(group['groupName'], 'Group')} • '
                    '${attStr(group['tutorName'], 'Tutor')}',
                  ),
                  AttendanceStats(group),
                  if (attInt(group['outstandingTopics']) > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: StatusBadge(
                        'MakeupScheduled',
                        label:
                            '${attInt(group['outstandingTopics'])} '
                            'missed topic(s) outstanding',
                      ),
                    ),
                  const CardText('Tap to view classes and missed topics'),
                ],
              ),
        ],
      ),
    );
  }
}

































// import 'package:flutter/material.dart';

// import 'package:house_of_tutor/AttendanceReport.dart';
// import 'package:house_of_tutor/AttendanceWidgets.dart';
// import 'package:house_of_tutor/services/attendance_api.dart';

// // =====================================================
// // ATTENDANCE OF A STUDENT, GROUP BY GROUP
// //
// // The student sees their own groups. A parent passes
// // the child's id.
// // =====================================================

// class MyAttendance extends StatelessWidget {
//   const MyAttendance({super.key, this.studentId});

//   /// The child's id when opened by a parent, otherwise null.
//   final int? studentId;

//   @override
//   Widget build(BuildContext context) {
//     final path = studentId == null
//         ? '/api/Attendance/student/summary'
//         : '/api/Attendance/parent/children/$studentId/summary';

//     return Scaffold(
//       backgroundColor: kAttBackground,
//       appBar: attendanceAppBar('Attendance'),
//       body: LoadView<List<Map<String, dynamic>>>(
//         load: () async => jsonList(await AttendanceApi.get(path)),
//         builder: (context, groups, reload) => [
//           if (groups.isEmpty)
//             const EmptyText('Not enrolled in any LT study group yet.'),
//           for (final group in groups)
//             AttendanceCard(
//               onTap: () async {
//                 await openAttendancePage(
//                   context,
//                   AttendanceReport(
//                     role: studentId == null
//                         ? AttendanceRole.student
//                         : AttendanceRole.parent,
//                     studyGroupId: group['studyGroupId'] as int,
//                     studentId: studentId,
//                   ),
//                 );
//                 await reload();
//               },
//               children: [
//                 CardTitle('${group['courseTitle']}'),
//                 CardText('${group['groupName']} · ${group['tutorName']}'),
//                 AttendanceStats(group),
//                 if ((group['outstandingTopics'] as num? ?? 0) > 0)
//                   CardText(
//                     '${group['outstandingTopics']} missed topic(s) '
//                     'outstanding',
//                   ),
//               ],
//             ),
//         ],
//       ),
//     );
//   }
// }
