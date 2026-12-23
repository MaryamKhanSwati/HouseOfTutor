import 'package:flutter/material.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

// ====================================================================
// TUTOR: SCHEDULE A MAKE-UP CLASS
// Subject -> group -> missed topics -> students who missed them -> schedule
// ====================================================================

typedef _FormData = ({
  List<MakeupCourseOption> courses,
  List<LtRoomOption> rooms,
});

class MakeupClassCreate extends StatefulWidget {
  const MakeupClassCreate({super.key});

  @override
  State<MakeupClassCreate> createState() => _MakeupClassCreateState();
}

class _MakeupClassCreateState extends State<MakeupClassCreate> {
  final TextEditingController _remarks = TextEditingController();

  MakeupCourseOption? _course;
  int? _groupId;

  // Null while loading.
  List<MissedTopicOption>? _topics;
  List<int> _topicIds = [];

  // Null while loading.
  List<MissedStudentOption>? _students;
  final Set<int> _studentIds = {};

  DateTime? _date;
  TimeOfDay? _start;
  TimeOfDay? _end;
  int? _roomId;

  bool _saving = false;
  String? _stepError;

  // Answers for an earlier group / topic selection are ignored.
  int _topicRequest = 0;
  int _studentRequest = 0;

  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  // ==================================================================
  // DATA
  // ==================================================================

  Future<_FormData> _load() async {
    final courses = AttendanceService.makeupCourses();
    final rooms = AttendanceService.rooms();
    await Future.wait([courses, rooms]);
    return (courses: await courses, rooms: await rooms);
  }

  void _chooseCourse(MakeupCourseOption course) {
    setState(() => _course = course);
    _chooseGroup(
      course.groups.length == 1 ? course.groups.first.studyGroupId : null,
    );
  }

  void _chooseGroup(int? groupId) {
    setState(() {
      _groupId = groupId;
      _studentIds.clear();
    });
    _chooseTopics([]);
    _loadTopics();
  }

  void _chooseTopics(List<int> topicIds) {
    setState(() => _topicIds = topicIds);
    _loadStudents();
  }

  Future<void> _loadTopics() async {
    final request = ++_topicRequest;
    final groupId = _groupId;
    setState(() {
      _topics = null;
      _stepError = null;
    });
    if (groupId == null) return;

    try {
      final topics = await AttendanceService.missedTopics(groupId);
      if (!mounted || request != _topicRequest) return;
      setState(() => _topics = topics);
    } catch (error) {
      if (!mounted || request != _topicRequest) return;
      setState(() => _stepError = error.toString());
    }
  }

  Future<void> _loadStudents() async {
    final request = ++_studentRequest;
    final groupId = _groupId;
    setState(() {
      _students = null;
      _stepError = null;
    });
    if (groupId == null || _topicIds.isEmpty) return;

    try {
      final students =
          await AttendanceService.missedStudents(groupId, _topicIds);
      if (!mounted || request != _studentRequest) return;
      setState(() {
        _students = students;
        final ids = students.map((student) => student.studentId).toSet();
        _studentIds.removeWhere((id) => !ids.contains(id));
      });
    } catch (error) {
      if (!mounted || request != _studentRequest) return;
      setState(() => _stepError = error.toString());
    }
  }

  // ==================================================================
  // DATE AND TIME
  // ==================================================================

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: today,
      lastDate: DateTime(today.year + 1, today.month, today.day),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: (start ? _start : _end ?? _start) ?? TimeOfDay.now(),
    );
    if (picked == null || !mounted) return;
    setState(() => start ? _start = picked : _end = picked);
  }

  // ==================================================================
  // SAVE
  // ==================================================================

  Future<void> _save() async {
    final date = _date;
    final start = _start;
    final end = _end;

    String? problem;
    if (date == null || start == null || end == null) {
      problem = 'Select the date and time.';
    } else if (!start.isBefore(end)) {
      problem = 'End time must be after start time.';
    }
    if (problem != null) {
      return showAttendanceMessage(context, problem, error: true);
    }

    final remarks = _remarks.text.trim();
    setState(() => _saving = true);

    try {
      final message = await AttendanceService.createMakeupClass(
        groupId: _groupId!,
        classDate: toApiDate(date!),
        startTime: toApiTime(start!.hour, start.minute),
        endTime: toApiTime(end!.hour, end.minute),
        ltRoomId: _roomId,
        remarks: remarks.isEmpty ? null : remarks,
        topicIds: _topicIds,
        studentIds: _studentIds.toList(),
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
    return AttendancePage<_FormData>(
      title: 'Schedule Make-Up',
      load: _load,
      builder: (context, data) => [
        const SizedBox(height: 6),
        ..._courseStep(data.courses),
        ..._topicStep(),
        ..._studentStep(),
        if (_stepError != null)
          AttendanceCard(
            children: [
              Text(
                _stepError!,
                style: const TextStyle(color: attendanceDanger),
              ),
              AttendanceButton(
                title: 'Try again',
                outlined: true,
                onPressed: _topics == null ? _loadTopics : _loadStudents,
              ),
            ],
          ),
        if (_topicIds.isNotEmpty && _studentIds.isNotEmpty)
          ..._scheduleStep(data.rooms),
      ],
    );
  }

  List<Widget> _courseStep(List<MakeupCourseOption> courses) {
    final course = _course;
    return [
      if (courses.isEmpty)
        const AttendanceEmpty('You have no study groups yet.'),
      AttendanceDropdown<int>(
        label: '1. Subject',
        placeholder: 'Select subject',
        selected: [?course?.courseId],
        onChanged: (ids) => _chooseCourse(
          courses.firstWhere((item) => item.courseId == ids.first),
        ),
        options: [
          for (final item in courses)
            AttendanceOption(item.courseId, item.courseTitle),
        ],
      ),
      if (course != null && course.groups.length > 1)
        AttendanceDropdown<int>(
          label: 'Group',
          placeholder: 'Select group',
          selected: [?_groupId],
          onChanged: (ids) => _chooseGroup(ids.first),
          options: [
            for (final group in course.groups)
              AttendanceOption(group.studyGroupId, group.groupName),
          ],
        ),
    ];
  }

  List<Widget> _topicStep() {
    final topics = _topics;
    if (_groupId == null) return const [];
    if (topics == null) {
      return [if (_stepError == null) const AttendanceLoader()];
    }
    if (topics.isEmpty) {
      return const [AttendanceEmpty('No missed topics need a make-up class.')];
    }
    return [
      AttendanceDropdown<int>(
        label: '2. Missed topics',
        placeholder: 'Select one or more',
        multiple: true,
        selected: _topicIds,
        onChanged: _chooseTopics,
        options: [
          for (final topic in topics)
            AttendanceOption(
              topic.topicId,
              topic.topicName,
              note: 'Missed by ${topic.studentCount} student(s)',
            ),
        ],
      ),
    ];
  }

  List<Widget> _studentStep() {
    final students = _students;
    if (_topicIds.isEmpty) return const [];
    if (students == null) {
      return [if (_stepError == null) const AttendanceLoader()];
    }
    return [
      const AttendanceSection('3. Students who missed these topics'),
      AttendanceCard(
        children: [
          if (students.isEmpty)
            const AttendanceEmpty('No students to invite.'),
          for (final student in students)
            AttendanceCheckRow(
              label: student.studentName,
              note: [
                'Missed: ${TopicItem.names(student.missedTopics)}',
                if (student.alreadyScheduled.isNotEmpty)
                  'Already scheduled: '
                      '${TopicItem.names(student.alreadyScheduled)}',
              ].join('\n'),
              checked: _studentIds.contains(student.studentId),
              onTap: () => setState(() {
                if (!_studentIds.remove(student.studentId)) {
                  _studentIds.add(student.studentId);
                }
              }),
            ),
        ],
      ),
    ];
  }

  List<Widget> _scheduleStep(List<LtRoomOption> rooms) => [
        const AttendanceSection('4. Schedule'),
        const SizedBox(height: 6),
        AttendanceField(
          label: 'Date',
          value: _date == null ? null : niceDate(toApiDate(_date!)),
          placeholder: 'Select',
          icon: Icons.calendar_today_outlined,
          onTap: _pickDate,
        ),
        Row(
          children: [
            Expanded(child: _timeField('Start time', _start, start: true)),
            const SizedBox(width: 10),
            Expanded(child: _timeField('End time', _end, start: false)),
          ],
        ),
        AttendanceDropdown<int?>(
          label: 'LT room (optional)',
          placeholder: 'No room',
          selected: [_roomId],
          onChanged: (ids) => setState(() => _roomId = ids.first),
          options: [
            const AttendanceOption(null, 'No room'),
            for (final room in rooms)
              AttendanceOption(room.ltRoomId, room.roomName),
          ],
        ),
        TextField(
          controller: _remarks,
          maxLength: 500,
          decoration: attendanceInput('Note for students (optional)'),
        ),
        AttendanceButton(
          title: 'Create & Notify Students',
          busy: _saving,
          onPressed: _save,
        ),
      ];

  Widget _timeField(String label, TimeOfDay? value, {required bool start}) =>
      AttendanceField(
        label: label,
        value: value == null
            ? null
            : niceTime(toApiTime(value.hour, value.minute)),
        placeholder: 'Select',
        icon: Icons.access_time,
        onTap: () => _pickTime(start: start),
      );
}
