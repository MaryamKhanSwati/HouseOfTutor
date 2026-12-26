import 'package:flutter/material.dart';
import 'package:house_of_tutor/AttendanceReport.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

// ====================================================================
// MY ATTENDANCE (student) / CHILD ATTENDANCE (parent)
// ====================================================================

typedef _AttendanceData = ({
  List<CourseAttendance> courses,
  List<StudentGroupSummary> groups,
});

class StudentAttendance extends StatelessWidget {
  const StudentAttendance({super.key, this.childId});

  /// Null: the logged-in student. Otherwise the parent's selected child.
  final int? childId;

  Future<_AttendanceData> _load() async {
    final courses = AttendanceService.courses(childId: childId);
    final groups = AttendanceService.summary(childId: childId);
    await Future.wait([courses, groups]);
    return (courses: await courses, groups: await groups);
  }

  @override
  Widget build(BuildContext context) {
    return AttendancePage<_AttendanceData>(
      title: childId == null ? 'My Attendance' : 'Attendance',
      load: _load,
      builder: (context, data) => [
        const AttendanceSection('Courses'),
        if (data.courses.isEmpty)
          const AttendanceEmpty('No attendance has been marked yet.'),
        for (final course in data.courses)
          AttendanceCard(
            children: [
              AttendanceTitle(course.courseTitle),
              AttendanceStats(course.figures),
              if (course.topicsTotal > 0)
                AttendanceNote(
                  '${course.topicsDone} of ${course.topicsTotal} topics covered',
                ),
              if (course.excusedClasses > 0)
                AttendanceNote(
                  '${course.excusedClasses} excused class(es) not counted',
                ),
              if (course.lowAttendance)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          size: 18, color: attendanceDanger),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Low attendance: below 75%',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: attendanceDanger,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        const AttendanceSection('Study groups'),
        if (data.groups.isEmpty)
          const AttendanceEmpty('Not enrolled in any LT study group yet.'),
        for (final group in data.groups)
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
