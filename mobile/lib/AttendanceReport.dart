import 'package:flutter/material.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/MakeupClassDetail.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

// ====================================================================
// ATTENDANCE DETAILS OF ONE STUDENT IN ONE GROUP
// Used by the tutor, the student and the parent.
// ====================================================================

class AttendanceReport extends StatefulWidget {
  const AttendanceReport({
    super.key,
    required this.role,
    required this.studyGroupId,
    this.studentId,
  });

  final AttendanceRole role;
  final int studyGroupId;

  /// Required for tutors and parents. A student always sees their own report.
  final int? studentId;

  @override
  State<AttendanceReport> createState() => _AttendanceReportState();
}

class _AttendanceReportState extends State<AttendanceReport> {
  static const _tabs = ['Classes', 'Absent Dates', 'Missed Topics'];

  String _tab = _tabs.first;

  @override
  Widget build(BuildContext context) {
    return AttendancePage<StudentAttendanceReport>(
      title: 'Attendance Details',
      load: () => AttendanceService.report(
        role: widget.role,
        groupId: widget.studyGroupId,
        studentId: widget.studentId,
      ),
      builder: (context, report) => [
        AttendanceCard(
          children: [
            AttendanceTitle(report.studentName),
            AttendanceNote(
              '${report.courseTitle} · ${report.groupName} · '
              '${report.tutorName}',
            ),
            AttendanceStats(report.figures),
          ],
        ),
        const SizedBox(height: 4),
        AttendanceTabs(
          options: _tabs,
          value: _tab,
          onChanged: (tab) => setState(() => _tab = tab),
        ),
        ...switch (_tab) {
          'Classes' => _classes(report),
          'Absent Dates' => _absentDates(report),
          _ => _missedTopics(report),
        },
      ],
    );
  }

  List<Widget> _classes(StudentAttendanceReport report) => [
        if (report.classes.isEmpty)
          const AttendanceEmpty('No classes conducted yet.'),
        for (final item in report.classes)
          AttendanceCard(
            children: [
              AttendanceTitle(
                niceDate(item.classDate),
                status: item.attendanceStatus,
              ),
              AttendanceNote(niceTimeRange(item.startTime, item.endTime)),
              AttendanceNote('Topics covered: ${TopicItem.names(item.topics)}'),
            ],
          ),
      ];

  List<Widget> _absentDates(StudentAttendanceReport report) => [
        if (report.absentDates.isEmpty) const AttendanceEmpty('No absences.'),
        for (final item in report.absentDates)
          AttendanceCard(
            children: [
              AttendanceTitle(
                niceDate(item.classDate),
                status: item.attendanceStatus,
              ),
            ],
          ),
      ];

  List<Widget> _missedTopics(StudentAttendanceReport report) => [
        const AttendanceSection('Topics missed due to absence'),
        if (report.missedTopics.isEmpty)
          const AttendanceEmpty('No missed topics.'),
        for (final topic in report.missedTopics)
          AttendanceCard(
            onTap: _openMakeup(topic),
            children: [
              AttendanceTitle(topic.topicName),
              AttendanceNote(
                'Missed on ${topic.missedOn.map(niceDate).join(', ')}',
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: AttendanceBadge(
                  status: topic.state,
                  label: topic.stateLabel,
                ),
              ),
            ],
          ),
      ];

  /// Students and parents can open the make-up class covering the topic.
  VoidCallback? _openMakeup(MissedTopicItem topic) {
    final id = topic.makeupClassId;
    if (id == null || widget.role == AttendanceRole.tutor) return null;
    return () => openAttendancePage(
          context,
          MakeupClassDetail(makeupClassId: id, role: widget.role),
        );
  }
}
