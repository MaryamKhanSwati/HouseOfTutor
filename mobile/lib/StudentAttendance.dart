import 'package:flutter/material.dart';
import 'package:house_of_tutor/AttendanceReport.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

// ====================================================================
// MY ATTENDANCE (student) / CHILD ATTENDANCE (parent)
// ====================================================================

class StudentAttendance extends StatelessWidget {
  const StudentAttendance({super.key, this.childId});

  /// Null: the logged-in student. Otherwise the parent's selected child.
  final int? childId;

  @override
  Widget build(BuildContext context) {
    return AttendancePage<List<StudentGroupSummary>>(
      title: childId == null ? 'My Attendance' : 'Attendance',
      load: () => AttendanceService.summary(childId: childId),
      builder: (context, groups) => [
        if (groups.isEmpty)
          const AttendanceEmpty('Not enrolled in any LT study group yet.'),
        for (final group in groups)
          AttendanceCard(
            onTap: () => openAttendancePage(
              context,
              AttendanceReport(
                role: childId == null
                    ? AttendanceRole.student
                    : AttendanceRole.parent,
                studyGroupId: group.studyGroupId,
                studentId: childId,
              ),
            ),
            children: [
              AttendanceTitle(group.courseTitle),
              AttendanceNote('${group.groupName} · ${group.tutorName}'),
              AttendanceStats(group.figures),
              if (group.outstandingTopics > 0)
                AttendanceNote(
                  '${group.outstandingTopics} missed topic(s) outstanding',
                ),
            ],
          ),
      ],
    );
  }
}
