import 'package:flutter/material.dart';

import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/MakeupClassDetail.dart';
import 'package:house_of_tutor/ScheduleMakeupClass.dart';
import 'package:house_of_tutor/services/attendance_api.dart';

// =====================================================
// MAKE-UP CLASSES LIST
// Equivalent of RN `MakeupScreens.js -> MakeupList`.
// Tutor: their classes and scheduling.
// Student / parent: classes where they (or their child) were invited.
// =====================================================

class MakeupClasses extends StatelessWidget {
  const MakeupClasses({super.key, required this.role, this.studentId});

  final AttendanceRole role;

  /// Required for `AttendanceRole.parent`.
  final int? studentId;

  String get _path {
    switch (role) {
      case AttendanceRole.tutor:
        return 'MakeupClass/tutor';
      case AttendanceRole.student:
        return 'MakeupClass/student';
      case AttendanceRole.parent:
        if (studentId == null || studentId! <= 0) {
          throw const AttendanceException('Child student ID is required.');
        }
        return 'MakeupClass/parent/children/$studentId';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kAttBackground,
      appBar: attendanceAppBar('Make-Up Classes'),
      body: LoadView<List<Map<String, dynamic>>>(
        load: () async {
          final items = jsonList(await AttendanceApi.get(_path))
            ..sort((a, b) => compareClassItems(b, a));
          return items;
        },
        builder: (context, classes, reload) => [
          if (role == AttendanceRole.tutor) ...[
            PrimaryButton(
              label: 'Schedule Make-Up Class',
              icon: Icons.event_available_outlined,
              onPressed: () async {
                await openAttendancePage(context, const ScheduleMakeupClass());
                await reload();
              },
            ),
            const SizedBox(height: 12),
          ],
          if (classes.isEmpty) const EmptyText('No make-up classes.'),
          for (final item in classes)
            AttendanceCard(
              onTap: () async {
                await openAttendancePage(
                  context,
                  MakeupClassDetail(
                    makeupClassId: attInt(item['makeupClassId']),
                    role: role,
                  ),
                );
                await reload();
              },
              children: _cardChildren(item),
            ),
        ],
      ),
    );
  }

  List<Widget> _cardChildren(Map<String, dynamic> item) {
    final rows = jsonList(item['students']);
    final isViewerView = role != AttendanceRole.tutor;
    final allReleased =
        isViewerView &&
        rows.isNotEmpty &&
        rows.every((s) => s['isRequired'] != true);

    String? viewerStatus;
    if (isViewerView) {
      for (final row in rows) {
        final s = attStr(row['attendanceStatus']);
        if (s.isNotEmpty) {
          viewerStatus = s;
          break;
        }
      }
    }

    final releaseNote = rows.isNotEmpty ? attStr(rows.first['remarks']) : '';

    return [
      CardTitle(
        attStr(item['courseTitle'], 'Make-up class'),
        badge: StatusBadge(attStr(item['status'])),
      ),
      CardText('${niceDate(item['classDate'])}, ${timeRange(item)}'),
      CardText(
        attStr(item['roomName']).isEmpty
            ? attStr(item['groupName'])
            : '${attStr(item['groupName'])} • ${item['roomName']}',
      ),
      CardText('Topics: ${topicNames(item['topics'])}'),
      if (role == AttendanceRole.tutor) CardText('${rows.length} student(s)'),
      if (allReleased) ...[
        const SizedBox(height: 8),
        const StatusBadge('Released', label: 'No longer required'),
        if (releaseNote.isNotEmpty) CardText(releaseNote),
      ] else if (viewerStatus != null) ...[
        const SizedBox(height: 8),
        StatusBadge(viewerStatus, label: 'Attendance: $viewerStatus'),
      ],
    ];
  }
}
































































// import 'package:flutter/material.dart';

// import 'package:house_of_tutor/AttendanceWidgets.dart';
// import 'package:house_of_tutor/MakeupClassDetail.dart';
// import 'package:house_of_tutor/ScheduleMakeupClass.dart';
// import 'package:house_of_tutor/services/attendance_api.dart';

// // =====================================================
// // MAKE-UP CLASSES
// //
// // Tutor: their make-up classes and scheduling.
// // Student / parent: the ones they are invited to.
// // =====================================================

// class MakeupClasses extends StatelessWidget {
//   const MakeupClasses({super.key, required this.role, this.studentId});

//   final AttendanceRole role;

//   /// The child's id when opened by a parent.
//   final int? studentId;

//   String get _path => switch (role) {
//         AttendanceRole.tutor => '/api/MakeupClass/tutor',
//         AttendanceRole.student => '/api/MakeupClass/student',
//         AttendanceRole.parent =>
//           '/api/MakeupClass/parent/children/$studentId',
//       };

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: kAttBackground,
//       appBar: attendanceAppBar('Make-Up Classes'),
//       body: LoadView<List<Map<String, dynamic>>>(
//         load: () async => jsonList(await AttendanceApi.get(_path)),
//         builder: (context, classes, reload) => [
//           if (role == AttendanceRole.tutor) ...[
//             PrimaryButton(
//               label: 'Schedule Make-Up Class',
//               icon: Icons.event_available_outlined,
//               onPressed: () async {
//                 await openAttendancePage(context, const ScheduleMakeupClass());
//                 await reload();
//               },
//             ),
//             const SizedBox(height: 12),
//           ],
//           if (classes.isEmpty) const EmptyText('No make-up classes.'),
//           for (final item in classes)
//             AttendanceCard(
//               onTap: () async {
//                 await openAttendancePage(
//                   context,
//                   MakeupClassDetail(
//                     makeupClassId: item['makeupClassId'] as int,
//                     role: role,
//                   ),
//                 );
//                 await reload();
//               },
//               children: [
//                 CardTitle(
//                   '${item['courseTitle']}',
//                   badge: StatusBadge('${item['status']}'),
//                 ),
//                 CardText(
//                   '${niceDate(item['classDate'])}, ${timeRange(item)}',
//                 ),
//                 CardText(
//                   item['roomName'] == null
//                       ? '${item['groupName']}'
//                       : '${item['groupName']} · ${item['roomName']}',
//                 ),
//                 CardText('Topics: ${topicNames(item['topics'])}'),
//                 if (role == AttendanceRole.tutor)
//                   CardText('${jsonList(item['students']).length} student(s)'),
//               ],
//             ),
//         ],
//       ),
//     );
//   }
// }
