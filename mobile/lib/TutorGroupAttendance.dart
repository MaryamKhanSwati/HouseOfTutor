import 'package:flutter/material.dart';
import 'package:house_of_tutor/TutorEndGroup.dart';
import 'package:house_of_tutor/AttendanceReport.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/TutorMarkAttendance.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

// ====================================================================
// TUTOR: GROUP ATTENDANCE (list of the tutor's study groups)
// ====================================================================

class TutorGroupAttendance extends StatefulWidget {
  const TutorGroupAttendance({super.key});

  @override
  State<TutorGroupAttendance> createState() => _TutorGroupAttendanceState();
}

class _TutorGroupAttendanceState extends State<TutorGroupAttendance> {
  final _page = GlobalKey<AttendancePageState<List<TutorAttendanceGroup>>>();

  Future<void> _open(TutorAttendanceGroup group) async {
    await openAttendancePage(context, TutorGroupAttendanceDetail(group: group));
    _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return AttendancePage<List<TutorAttendanceGroup>>(
      key: _page,
      title: 'Group Attendance',
      load: AttendanceService.tutorGroups,
      builder: (context, groups) => [
        if (groups.isEmpty)
          const AttendanceEmpty('You have no study groups yet.'),
        for (final group in groups)
          AttendanceCard(
            onTap: () => _open(group),
            children: [
              AttendanceTitle(group.groupName),
              AttendanceNote(group.courseTitle),
              AttendanceNote(
                '${group.memberCount} students · '
                '${group.classCount} classes conducted',
              ),
            ],
          ),
      ],
    );
  }
}

// ====================================================================
// TUTOR: ONE GROUP (saved classes and student figures)
// ====================================================================

class TutorGroupAttendanceDetail extends StatefulWidget {
  const TutorGroupAttendanceDetail({super.key, required this.group});

  final TutorAttendanceGroup group;

  @override
  State<TutorGroupAttendanceDetail> createState() =>
      _TutorGroupAttendanceDetailState();
}

typedef _GroupData = ({
  List<GroupClassRecord> classes,
  List<GroupStudentAttendance> students,
});

class _TutorGroupAttendanceDetailState
    extends State<TutorGroupAttendanceDetail> {
  static const _tabs = ['Classes', 'Students'];

  final _page = GlobalKey<AttendancePageState<_GroupData>>();
  String _tab = _tabs.first;

  int get _groupId => widget.group.studyGroupId;

  Future<_GroupData> _load() async {
    final classes = AttendanceService.groupClassHistory(_groupId);
    final students = AttendanceService.groupStudents(_groupId);
    await Future.wait([classes, students]);
    return (classes: await classes, students: await students);
  }

  Future<void> _open(Widget page) async {
    await openAttendancePage(context, page);
    _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return AttendancePage<_GroupData>(
      key: _page,
      title: widget.group.groupName,
      load: _load,
      builder: (context, data) => [
        AttendanceButton(
          title: 'Mark Attendance',
          onPressed: () => _open(TutorMarkAttendance(studyGroupId: _groupId)),
        ),
        AttendanceButton(
          title: 'Group Fees & End Group',
          outlined: true,
          onPressed: () => _open(TutorEndGroup(groupId: _groupId)),
        ),
        const SizedBox(height: 14),
        AttendanceTabs(
          options: _tabs,
          value: _tab,
          onChanged: (tab) => setState(() => _tab = tab),
        ),
        if (_tab == 'Classes') ...[
          if (data.classes.isEmpty)
            const AttendanceEmpty('No classes recorded yet.'),
          ...data.classes.map(_classCard),
        ] else ...[
          if (data.students.isEmpty)
            const AttendanceEmpty('No students in this group.'),
          ...data.students.map(_studentCard),
        ],
      ],
    );
  }

  Widget _classCard(GroupClassRecord item) => AttendanceCard(
        onTap: () => _open(
          TutorMarkAttendance(studyGroupId: _groupId, existing: item),
        ),
        children: [
          AttendanceTitle(niceDate(item.classDate)),
          AttendanceNote(niceTimeRange(item.startTime, item.endTime)),
          AttendanceNote('Topics: ${TopicItem.names(item.topics)}'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final mark in item.attendance)
                AttendanceBadge(
                  status: mark.attendanceStatus ?? '',
                  label: '${mark.studentName}: ${mark.attendanceStatus}',
                ),
            ],
          ),
          const SizedBox(height: 4),
          const AttendanceNote('Tap to edit'),
        ],
      );

  Widget _studentCard(GroupStudentAttendance student) => AttendanceCard(
        onTap: () => _open(
          AttendanceReport(
            role: AttendanceRole.tutor,
            studyGroupId: _groupId,
            studentId: student.studentId,
          ),
        ),
        children: [
          AttendanceTitle(student.studentName),
          AttendanceStats(student.figures),
          if (student.outstandingTopics > 0)
            AttendanceNote(
              '${student.outstandingTopics} missed topic(s) need a make-up',
            ),
        ],
      );
}
