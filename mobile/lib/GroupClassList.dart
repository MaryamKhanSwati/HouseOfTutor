import 'package:flutter/material.dart';

import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/attendance_api.dart';

// =====================================================
// STUDENT: A STUDY GROUP'S SCHEDULED CLASSES
// Equivalent of RN `GroupClasses.js`.
// Only LT groups the logged-in student actively belongs to
// can be opened here (enforced by the backend too).
// =====================================================

class GroupClassList extends StatefulWidget {
  const GroupClassList({
    super.key,
    required this.studyGroupId,
    this.groupName = 'Group Classes',
  });

  final int studyGroupId;
  final String groupName;

  @override
  State<GroupClassList> createState() => _GroupClassListState();
}

class _GroupClassListState extends State<GroupClassList> {
  String _tab = 'Upcoming';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kAttBackground,
      appBar: attendanceAppBar(widget.groupName),
      body: LoadView<List<Map<String, dynamic>>>(
        load: () async => jsonList(
          await AttendanceApi.get(
            'Attendance/student/groups/${widget.studyGroupId}/classes',
          ),
        ),
        builder: (context, classes, reload) {
          final today = apiDate(DateTime.now());

          bool isUpcoming(Map<String, dynamic> item) {
            final date = shortDate(item['classDate']);
            return date.isNotEmpty &&
                date.compareTo(today) >= 0 &&
                attStr(item['attendanceStatus']).isEmpty;
          }

          final upcoming = classes.where(isUpcoming).toList()
            ..sort(compareClassItems);
          final past = classes.where((c) => !isUpcoming(c)).toList()
            ..sort((a, b) => compareClassItems(b, a));
          final shown = _tab == 'Upcoming' ? upcoming : past;

          return [
            SegmentTabs(
              tabs: const ['Upcoming', 'Past'],
              selected: _tab,
              onChanged: (tab) => setState(() => _tab = tab),
            ),
            if (shown.isEmpty) EmptyText('No ${_tab.toLowerCase()} classes.'),
            for (final item in shown)
              AttendanceCard(
                children: [
                  CardTitle(
                    niceDate(item['classDate']),
                    badge: attStr(item['attendanceStatus']).isNotEmpty
                        ? StatusBadge('${item['attendanceStatus']}')
                        : null,
                  ),
                  CardText(timeRange(item)),
                  if (item['attendanceStatus'] == null)
                    const CardText('Attendance has not been marked yet.'),
                ],
              ),
          ];
        },
      ),
    );
  }
}



































// import 'package:flutter/material.dart';

// import 'package:house_of_tutor/AttendanceWidgets.dart';
// import 'package:house_of_tutor/services/attendance_api.dart';

// // =====================================================
// // A STUDY GROUP'S SCHEDULED CLASSES
// //
// // Visible to every member of the group.
// // =====================================================

// class GroupClassList extends StatefulWidget {
//   const GroupClassList({
//     super.key,
//     required this.studyGroupId,
//     required this.groupName,
//   });

//   final int studyGroupId;
//   final String groupName;

//   @override
//   State<GroupClassList> createState() => _GroupClassListState();
// }

// class _GroupClassListState extends State<GroupClassList> {
//   String _tab = 'Upcoming';

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: kAttBackground,
//       appBar: attendanceAppBar(widget.groupName),
//       body: LoadView<List<Map<String, dynamic>>>(
//         load: () async => jsonList(
//           await AttendanceApi.get(
//             '/api/Attendance/student/groups/${widget.studyGroupId}/classes',
//           ),
//         ),
//         builder: (context, classes, reload) {
//           final today = apiDate(DateTime.now());

//           // Upcoming: today or later and not marked yet. Past: the rest,
//           // newest first.
//           bool isUpcoming(Map<String, dynamic> c) =>
//               '${c['classDate']}'.compareTo(today) >= 0 &&
//               c['attendanceStatus'] == null;

//           final shown = _tab == 'Upcoming'
//               ? classes.where(isUpcoming).toList()
//               : classes.where((c) => !isUpcoming(c)).toList().reversed.toList();

//           return [
//             SegmentTabs(
//               tabs: const ['Upcoming', 'Past'],
//               selected: _tab,
//               onChanged: (tab) => setState(() => _tab = tab),
//             ),
//             if (shown.isEmpty) EmptyText('No ${_tab.toLowerCase()} classes.'),
//             for (final item in shown)
//               AttendanceCard(
//                 children: [
//                   CardTitle(
//                     niceDate(item['classDate']),
//                     badge: item['attendanceStatus'] == null
//                         ? null
//                         : StatusBadge('${item['attendanceStatus']}'),
//                   ),
//                   CardText(timeRange(item)),
//                 ],
//               ),
//           ];
//         },
//       ),
//     );
//   }
// }
