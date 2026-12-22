import 'package:flutter/material.dart';

import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/MakeupClassDetail.dart';
import 'package:house_of_tutor/ScheduleMakeupClass.dart';
import 'package:house_of_tutor/services/attendance_api.dart';

// =====================================================
// ONE STUDENT'S DETAILS IN ONE STUDY GROUP
// Equivalent of RN `AttendanceViews.js -> AttendanceReport`.
// Used by tutor, student and parent.
// =====================================================

class AttendanceReport extends StatefulWidget {
  const AttendanceReport({
    super.key,
    required this.role,
    required this.studyGroupId,
    this.studentId,
  });

  final AttendanceRole role;
  final int studyGroupId;

  /// Required for tutor and parent; ignored for student (own record from JWT).
  final int? studentId;

  @override
  State<AttendanceReport> createState() => _AttendanceReportState();
}

class _AttendanceReportState extends State<AttendanceReport> {
  String _tab = 'Classes';

  String get _path {
    final group = widget.studyGroupId;
    final student = widget.studentId;

    switch (widget.role) {
      case AttendanceRole.tutor:
        if (student == null || student <= 0) {
          throw const AttendanceException('Student ID is required.');
        }
        return 'Attendance/tutor/groups/$group/students/$student';
      case AttendanceRole.student:
        return 'Attendance/student/groups/$group';
      case AttendanceRole.parent:
        if (student == null || student <= 0) {
          throw const AttendanceException('Child student ID is required.');
        }
        return 'Attendance/parent/children/$student/groups/$group';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kAttBackground,
      appBar: attendanceAppBar('Attendance Details'),
      body: LoadView<Map<String, dynamic>>(
        load: () async => jsonMap(await AttendanceApi.get(_path)),
        builder: (context, report, reload) {
          final missedTopics = jsonList(report['missedTopics']);
          final hasPendingTopic = missedTopics.any(
            (t) => t['state'] == 'Pending',
          );

          return [
            AttendanceCard(
              children: [
                CardTitle(attStr(report['studentName'], 'Student')),
                CardText(
                  '${attStr(report['courseTitle'], 'Course')} • '
                  '${attStr(report['groupName'], 'Group')}',
                ),
                CardText('Tutor: ${attStr(report['tutorName'], 'Tutor')}'),
                AttendanceStats(report),
              ],
            ),
            SegmentTabs(
              tabs: const ['Classes', 'Absent Dates', 'Missed Topics'],
              selected: _tab,
              onChanged: (tab) => setState(() => _tab = tab),
            ),
            if (_tab == 'Classes') ..._classes(jsonList(report['classes'])),
            if (_tab == 'Absent Dates')
              ..._absentDates(jsonList(report['absentDates'])),
            if (_tab == 'Missed Topics') ..._missedTopics(missedTopics, reload),
            if (_tab == 'Missed Topics' &&
                widget.role == AttendanceRole.tutor &&
                hasPendingTopic) ...[
              const SizedBox(height: 6),
              PrimaryButton(
                label: 'Schedule Make-Up for This Group',
                icon: Icons.event_available_outlined,
                onPressed: () async {
                  await openAttendancePage(
                    context,
                    ScheduleMakeupClass(
                      initialStudyGroupId: widget.studyGroupId,
                    ),
                  );
                  if (mounted) await reload();
                },
              ),
            ],
          ];
        },
      ),
    );
  }

  List<Widget> _classes(List<Map<String, dynamic>> classes) {
    if (classes.isEmpty) {
      return const [EmptyText('No classes conducted yet.')];
    }

    return [
      for (final item in classes)
        AttendanceCard(
          children: [
            CardTitle(
              niceDate(item['classDate']),
              badge: StatusBadge(attStr(item['attendanceStatus'])),
            ),
            CardText(timeRange(item)),
            CardText(
              'Topics covered: '
              '${topicNames(item['topics']).isEmpty ? '—' : topicNames(item['topics'])}',
            ),
          ],
        ),
    ];
  }

  List<Widget> _absentDates(List<Map<String, dynamic>> absences) {
    return [
      const CardText(
        'Present and Late count as attended. Absent and Excused are listed here.',
      ),
      if (absences.isEmpty) const EmptyText('No absences.'),
      for (final absence in absences)
        AttendanceCard(
          children: [
            CardTitle(
              niceDate(absence['classDate']),
              badge: StatusBadge(attStr(absence['attendanceStatus'])),
            ),
          ],
        ),
    ];
  }

  List<Widget> _missedTopics(
    List<Map<String, dynamic>> topics,
    Future<void> Function() reload,
  ) {
    return [
      const SectionTitle('Topics missed due to absence'),
      if (topics.isEmpty) const EmptyText('No missed topics.'),
      for (final topic in topics)
        AttendanceCard(
          onTap: attIntOrNull(topic['makeupClassId']) == null
              ? null
              : () async {
                  await openAttendancePage(
                    context,
                    MakeupClassDetail(
                      makeupClassId: attInt(topic['makeupClassId']),
                      role: widget.role,
                    ),
                  );
                  await reload();
                },
          children: [
            CardTitle(attStr(topic['topicName'], 'Topic')),
            CardText('Missed on ${_missedDates(topic['missedOn'])}'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusBadge(
                  attStr(topic['state']),
                  label:
                      kMissedTopicLabels[topic['state']] ??
                      attStr(topic['state'], 'Pending'),
                ),
                if (attIntOrNull(topic['makeupClassId']) != null)
                  const Text(
                    'View make-up class ›',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: kAttPrimary,
                    ),
                  ),
              ],
            ),
          ],
        ),
    ];
  }

  String _missedDates(dynamic raw) {
    final dates = [
      for (final value in attItems(raw))
        if (niceDate(value).isNotEmpty) niceDate(value),
    ];
    return dates.isEmpty ? '—' : dates.join(', ');
  }
}





























// import 'package:flutter/material.dart';

// import 'package:house_of_tutor/AttendanceWidgets.dart';
// import 'package:house_of_tutor/MakeupClassDetail.dart';
// import 'package:house_of_tutor/services/attendance_api.dart';

// // =====================================================
// // ATTENDANCE DETAILS
// //
// // One student in one study group: conducted classes,
// // absent dates and missed topics. Used by the tutor,
// // the student and the parent.
// // =====================================================

// class AttendanceReport extends StatefulWidget {
//   const AttendanceReport({
//     super.key,
//     required this.role,
//     required this.studyGroupId,
//     this.studentId,
//   });

//   final AttendanceRole role;
//   final int studyGroupId;

//   /// Required for the tutor and the parent; a student sees only their own.
//   final int? studentId;

//   @override
//   State<AttendanceReport> createState() => _AttendanceReportState();
// }

// class _AttendanceReportState extends State<AttendanceReport> {
//   String _tab = 'Classes';

//   String get _path {
//     final group = widget.studyGroupId;
//     final student = widget.studentId;

//     return switch (widget.role) {
//       AttendanceRole.tutor =>
//         '/api/Attendance/tutor/groups/$group/students/$student',
//       AttendanceRole.student => '/api/Attendance/student/groups/$group',
//       AttendanceRole.parent =>
//         '/api/Attendance/parent/children/$student/groups/$group',
//     };
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: kAttBackground,
//       appBar: attendanceAppBar('Attendance Details'),
//       body: LoadView<Map<String, dynamic>>(
//         load: () async => Map<String, dynamic>.from(
//           await AttendanceApi.get(_path) as Map,
//         ),
//         builder: (context, report, reload) => [
//           AttendanceCard(
//             children: [
//               CardTitle('${report['studentName']}'),
//               CardText(
//                 '${report['courseTitle']} · ${report['groupName']} · '
//                 '${report['tutorName']}',
//               ),
//               AttendanceStats(report),
//             ],
//           ),
//           SegmentTabs(
//             tabs: const ['Classes', 'Absent Dates', 'Missed Topics'],
//             selected: _tab,
//             onChanged: (tab) => setState(() => _tab = tab),
//           ),
//           if (_tab == 'Classes') ..._classes(jsonList(report['classes'])),
//           if (_tab == 'Absent Dates')
//             ..._absentDates(jsonList(report['absentDates'])),
//           if (_tab == 'Missed Topics')
//             ..._missedTopics(jsonList(report['missedTopics']), reload),
//         ],
//       ),
//     );
//   }

//   List<Widget> _classes(List<Map<String, dynamic>> classes) {
//     if (classes.isEmpty) {
//       return const [EmptyText('No classes conducted yet.')];
//     }

//     return [
//       for (final item in classes)
//         AttendanceCard(
//           children: [
//             CardTitle(
//               niceDate(item['classDate']),
//               badge: StatusBadge('${item['attendanceStatus']}'),
//             ),
//             CardText(timeRange(item)),
//             CardText('Topics covered: ${topicNames(item['topics'])}'),
//           ],
//         ),
//     ];
//   }

//   List<Widget> _absentDates(List<Map<String, dynamic>> absences) {
//     if (absences.isEmpty) return const [EmptyText('No absences.')];

//     return [
//       for (final absence in absences)
//         AttendanceCard(
//           children: [
//             CardTitle(
//               niceDate(absence['classDate']),
//               badge: StatusBadge('${absence['attendanceStatus']}'),
//             ),
//           ],
//         ),
//     ];
//   }

//   List<Widget> _missedTopics(
//     List<Map<String, dynamic>> topics,
//     Future<void> Function() reload,
//   ) {
//     return [
//       const SectionTitle('Topics missed due to absence'),
//       if (topics.isEmpty) const EmptyText('No missed topics.'),
//       for (final topic in topics)
//         AttendanceCard(
//           // Students and parents can open the make-up class of a topic.
//           onTap: topic['makeupClassId'] == null ||
//                   widget.role == AttendanceRole.tutor
//               ? null
//               : () async {
//                   await openAttendancePage(
//                     context,
//                     MakeupClassDetail(
//                       makeupClassId: topic['makeupClassId'] as int,
//                       role: widget.role,
//                     ),
//                   );
//                   await reload();
//                 },
//           children: [
//             CardTitle('${topic['topicName']}'),
//             CardText(
//               'Missed on '
//               '${(topic['missedOn'] as List).map(niceDate).join(', ')}',
//             ),
//             const SizedBox(height: 6),
//             StatusBadge(
//               '${topic['state']}',
//               label: kMissedTopicLabels[topic['state']],
//             ),
//           ],
//         ),
//     ];
//   }
// }
