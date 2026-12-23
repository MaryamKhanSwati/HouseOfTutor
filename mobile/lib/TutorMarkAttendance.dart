import 'package:flutter/material.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

// ====================================================================
// TUTOR: MARK ATTENDANCE / EDIT ATTENDANCE
// ====================================================================
//
// New class   : pick one of the group's scheduled classes, the topics that
//               were covered and a status for every student.
// Saved class : pass [existing]. Its date, time and student list stay fixed.

class TutorMarkAttendance extends StatefulWidget {
  const TutorMarkAttendance({
    super.key,
    required this.studyGroupId,
    this.existing,
  });

  final int studyGroupId;
  final GroupClassRecord? existing;

  @override
  State<TutorMarkAttendance> createState() => _TutorMarkAttendanceState();
}

class _TutorMarkAttendanceState extends State<TutorMarkAttendance> {
  late final GroupClassRecord? _existing = widget.existing;
  late final TextEditingController _remarks =
      TextEditingController(text: _existing?.remarks ?? '');

  late List<int> _topicIds =
      _existing?.topics.map((topic) => topic.topicId).toList() ?? [];

  /// studentId -> status
  late final Map<int, String> _marks = {
    for (final mark in _existing?.attendance ?? const <StudentMark>[])
      if (mark.attendanceStatus != null) mark.studentId: mark.attendanceStatus!,
  };

  ScheduledGroupClass? _slot;
  bool _saving = false;

  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  // ==================================================================
  // DATA
  // ==================================================================

  /// Editing keeps the original student list of the class.
  List<StudentMark> _studentsOf(ClassFormData form) =>
      _existing?.attendance ?? form.students;

  /// Editing also keeps topics the admin has deactivated since.
  List<TopicItem> _topicsOf(ClassFormData form) {
    final ids = form.topics.map((topic) => topic.topicId).toSet();
    return [
      ...form.topics,
      ...?_existing?.topics.where((topic) => !ids.contains(topic.topicId)),
    ];
  }

  // ==================================================================
  // SAVE
  // ==================================================================

  Future<void> _save(List<StudentMark> students) async {
    final existing = _existing;
    final slot = _slot;

    if (existing == null && slot == null) {
      return showAttendanceMessage(context, 'Select a class.', error: true);
    }
    if (_topicIds.isEmpty) {
      return showAttendanceMessage(
        context,
        'Select at least one covered topic.',
        error: true,
      );
    }
    if (students.any((student) => _marks[student.studentId] == null)) {
      return showAttendanceMessage(
        context,
        'Mark every student.',
        error: true,
      );
    }

    final remarks = _remarks.text.trim();
    setState(() => _saving = true);

    try {
      final message = await AttendanceService.saveClassAttendance(
        groupId: widget.studyGroupId,
        groupClassId: existing?.groupClassId,
        classDate: existing?.classDate ?? slot!.classDate,
        startTime: existing?.startTime ?? slot!.startTime,
        endTime: existing?.endTime ?? slot!.endTime,
        remarks: remarks.isEmpty ? null : remarks,
        topicIds: _topicIds,
        attendance: [
          for (final student in students)
            StudentMark(
              studentId: student.studentId,
              studentName: student.studentName,
              attendanceStatus: _marks[student.studentId],
              remarks: student.remarks,
            ),
        ],
      );
      if (!mounted) return;
      showAttendanceMessage(context, message);
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAttendanceMessage(context, error.toString(), error: true);
    }
  }

  // ==================================================================
  // UI
  // ==================================================================

  @override
  Widget build(BuildContext context) {
    return AttendancePage<ClassFormData>(
      title: _existing == null ? 'Mark Attendance' : 'Edit Attendance',
      load: () => AttendanceService.classForm(widget.studyGroupId),
      builder: (context, form) {
        final students = _studentsOf(form);
        final topics = _topicsOf(form);

        return [
          ..._classPicker(form),
          AttendanceDropdown<int>(
            label: 'Topics covered',
            placeholder: 'Select topics',
            multiple: true,
            selected: _topicIds,
            onChanged: (ids) => setState(() => _topicIds = ids),
            options: [
              for (final topic in topics)
                AttendanceOption(
                  topic.topicId,
                  topic.topicName,
                  note: topic.alreadyCovered
                      ? 'Covered in an earlier class'
                      : null,
                ),
            ],
          ),
          if (topics.isEmpty)
            const AttendanceNote(
              'The admin has not added topics for this subject yet.',
            ),
          AttendanceSection('Students (${students.length})'),
          if (students.isEmpty)
            const AttendanceEmpty('This group has no students.')
          else ...[
            AttendanceButton(
              title: 'Mark all Present',
              outlined: true,
              onPressed: () => setState(() {
                for (final student in students) {
                  _marks[student.studentId] = 'Present';
                }
              }),
            ),
            const SizedBox(height: 10),
          ],
          for (final student in students)
            StudentStatusCard(
              studentName: student.studentName,
              status: _marks[student.studentId],
              onChanged: (status) =>
                  setState(() => _marks[student.studentId] = status),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _remarks,
            maxLength: 500,
            decoration: attendanceInput('Remarks (optional)'),
          ),
          AttendanceButton(
            title:
                _existing == null ? 'Save Attendance' : 'Update Attendance',
            busy: _saving,
            onPressed: students.isEmpty ? null : () => _save(students),
          ),
        ];
      },
    );
  }

  List<Widget> _classPicker(ClassFormData form) {
    final existing = _existing;
    if (existing != null) {
      return [
        AttendanceCard(
          children: [
            AttendanceTitle(niceDate(existing.classDate)),
            AttendanceNote(
              niceTimeRange(existing.startTime, existing.endTime),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ];
    }

    final open = form.scheduledClasses.where((item) => !item.marked).toList();
    final next = form.nextClassDate;
    return [
      const SizedBox(height: 6),
      AttendanceDropdown<int>(
        label: 'Class',
        placeholder: 'Select class',
        selected: [if (_slot != null) _slot!.requestId],
        onChanged: (ids) => setState(
          () => _slot = open.firstWhere((item) => item.requestId == ids.first),
        ),
        options: [
          for (final item in open) AttendanceOption(item.requestId, item.label),
        ],
      ),
      if (open.isEmpty) ...[
        AttendanceNote(
          'No class is waiting for attendance.'
          '${next == null ? '' : ' The next class is on ${niceDate(next)}.'}',
        ),
        const SizedBox(height: 14),
      ],
    ];
  }
}
