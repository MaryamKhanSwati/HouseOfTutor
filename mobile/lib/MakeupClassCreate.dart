import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/academic_service.dart';
import 'package:house_of_tutor/AcademicWidgets.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

// ====================================================================
// TUTOR: SCHEDULE A MAKE-UP CLASS
// Subject -> group -> missed topics -> students who missed them -> schedule
// ====================================================================

typedef _FormData = ({
  List<MakeupCourseOption> courses,
  List<LtRoomOption> rooms,
  List<Map<String, dynamic>> students,
  bool canUseGroups,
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

  // One-to-one make-up: the chosen student with the course, and the topics left.
  bool _single = false;
  Map<String, dynamic>? _pair;
  List<Map<String, dynamic>>? _left;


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

  // Suggested times, null while loading. Typing another time is still allowed.
  List<MakeupSlot>? _slots;

  // Rooms free at the chosen time, null until a time is chosen.
  List<LtRoomOption>? _freeRooms;

  bool _hasRooms = false;
  bool _saving = false;
  String? _stepError;

  // Answers for an earlier group / topic selection are ignored.
  int _topicRequest = 0;
  int _studentRequest = 0;
  int _slotRequest = 0;
  int _roomRequest = 0;

  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  // ==================================================================
  // DATA
  // ==================================================================

  Future<_FormData> _load() async {
    final own = await AcademicService.get('/api/MakeupClass/tutor/students') as Map;
    // Study groups and LT rooms belong to Non-Visiting tutors only.
    final canUseGroups = own['canBookRoom'] == true;
    if (!canUseGroups) _single = true;
    final courses =
        canUseGroups ? AttendanceService.makeupCourses() : Future.value(<MakeupCourseOption>[]);
    final rooms = canUseGroups ? AttendanceService.rooms() : Future.value(<LtRoomOption>[]);
    await Future.wait([courses, rooms]);
    _hasRooms = (await rooms).isNotEmpty;
    return (
      courses: await courses,
      rooms: await rooms,
      students: rows(own['students']),
      canUseGroups: canUseGroups,
    );
  }

  void _switchMode(bool single) {
    if (single == _single) return;
    setState(() {
      _single = single;
      _course = null;
      _pair = null;
      _left = null;
    });
    _chooseGroup(null);
  }

  Future<void> _choosePair(Map<String, dynamic> pair) async {
    setState(() => _pair = pair);
    _loadSlots();
    await _loadLeft();
  }

  Future<void> _loadLeft() async {
    final request = ++_topicRequest;
    final pair = _pair!;
    setState(() {
      _left = null;
      _topicIds = [];
      _stepError = null;
    });
    try {
      final left = rows(await AcademicService.get(
          '/api/MakeupClass/tutor/students/${pair['studentId']}/courses/${pair['courseId']}/left-topics'));
      if (!mounted || request != _topicRequest) return;
      setState(() => _left = left);
    } catch (error) {
      if (!mounted || request != _topicRequest) return;
      setState(() => _stepError = error.toString());
    }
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
      _loadSlots();
    } catch (error) {
      if (!mounted || request != _studentRequest) return;
      setState(() => _stepError = error.toString());
    }
  }

  Future<void> _loadSlots() async {
    final request = ++_slotRequest;
    final ids = _single
        ? [if (_pair != null) _pair!['studentId'] as int]
        : _studentIds.toList();
    setState(() => _slots = null);
    if (ids.isEmpty) return;

    List<MakeupSlot> slots;
    try {
      slots = await AttendanceService.makeupSlots(ids);
    } catch (_) {
      slots = const []; // only a help: the time can still be typed in
    }
    if (!mounted || request != _slotRequest) return;
    setState(() => _slots = slots);
  }

  Future<void> _loadRooms() async {
    final request = ++_roomRequest;
    final date = _date;
    final start = _start;
    final end = _end;
    setState(() => _freeRooms = null);
    // Visiting tutors have no LT rooms.
    if (!_hasRooms || date == null || start == null || end == null) return;
    if (!start.isBefore(end)) return;

    try {
      final rooms = await AttendanceService.freeRooms(
        toApiDate(date),
        toApiTime(start.hour, start.minute),
        toApiTime(end.hour, end.minute),
      );
      if (!mounted || request != _roomRequest) return;
      setState(() {
        _freeRooms = rooms;
        if (rooms.every((room) => room.ltRoomId != _roomId)) _roomId = null;
      });
    } catch (_) {
      // The full list stays; the server checks the room again when saving.
    }
  }

  // ==================================================================
  // DATE AND TIME
  // ==================================================================

  void _useSlot(MakeupSlot slot) {
    TimeOfDay time(String value) {
      final parts = value.split(':');
      return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
    }

    setState(() {
      _date = DateTime.parse(slot.classDate);
      _start = time(slot.startTime);
      _end = time(slot.endTime);
    });
    _loadRooms();
  }

  bool _isChosen(MakeupSlot slot) =>
      _date != null &&
      _start != null &&
      _end != null &&
      slot.classDate == toApiDate(_date!) &&
      slot.startTime.startsWith(
          toApiTime(_start!.hour, _start!.minute).substring(0, 5)) &&
      slot.endTime
          .startsWith(toApiTime(_end!.hour, _end!.minute).substring(0, 5));

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: today,
      lastDate: DateTime(today.year + 1, today.month, today.day),
    );
    if (picked == null || !mounted) return;
    setState(() => _date = picked);
    _loadRooms();
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: (start ? _start : _end ?? _start) ?? TimeOfDay.now(),
    );
    if (picked == null || !mounted) return;
    setState(() => start ? _start = picked : _end = picked);
    _loadRooms();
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
        groupId: _single ? null : _groupId,
        studentId: _single ? _pair!['studentId'] as int : null,
        courseId: _single ? _pair!['courseId'] as int : null,
        classDate: toApiDate(date!),
        startTime: toApiTime(start!.hour, start.minute),
        endTime: toApiTime(end!.hour, end.minute),
        ltRoomId: _roomId,
        remarks: remarks.isEmpty ? null : remarks,
        topicIds: _topicIds,
        studentIds: _single ? const [] : _studentIds.toList(),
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
        if (data.canUseGroups)
          AttendanceTabs(
            options: const ['Study group', 'Single student'],
            value: _single ? 'Single student' : 'Study group',
            onChanged: (tab) => _switchMode(tab == 'Single student'),
          ),
        if (_single)
          ..._singleSteps(data.students)
        else ...[
          ..._courseStep(data.courses),
          ..._topicStep(),
          ..._studentStep(),
        ],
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
                onPressed: _single
                    ? _loadLeft
                    : _topics == null
                        ? _loadTopics
                        : _loadStudents,
              ),
            ],
          ),
        if (_topicIds.isNotEmpty && (_single || _studentIds.isNotEmpty))
          ..._scheduleStep(data.rooms),
      ],
    );
  }

  List<Widget> _singleSteps(List<Map<String, dynamic>> students) {
    final left = _left;
    final open = left?.where((t) => t['state'] != 'MakeupScheduled').toList();
    return [
      if (students.isEmpty)
        const AttendanceEmpty('You have no one-to-one students yet.')
      else
        AttendanceDropdown<Map<String, dynamic>>(
          label: '1. Student',
          placeholder: 'Select student',
          selected: [?_pair],
          onChanged: (picked) => _choosePair(picked.first),
          options: [
            for (final s in students)
              AttendanceOption(s, '${s['studentName']}', note: '${s['courseTitle']}'),
          ],
        ),
      if (_pair != null && open == null && _stepError == null) const AttendanceLoader(),
      if (open != null && open.isEmpty)
        const AttendanceEmpty('No topics are left for this student.'),
      if (open != null && open.isNotEmpty)
        AttendanceDropdown<int>(
          label: '2. Topics left',
          placeholder: 'Select one or more',
          multiple: true,
          selected: _topicIds,
          onChanged: (ids) => setState(() => _topicIds = ids),
          options: [
            for (final t in open)
              AttendanceOption(
                t['topicId'] as int,
                '${t['topicName']}',
                note: t['state'] == 'Missed'
                    ? 'Missed on ${(t['missedOn'] as List).map((d) => niceDate('$d')).join(', ')}'
                    : 'Not taught yet',
              ),
          ],
        ),
    ];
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
              onTap: () {
                setState(() {
                  if (!_studentIds.remove(student.studentId)) {
                    _studentIds.add(student.studentId);
                  }
                });
                _loadSlots();
              },
            ),
        ],
      ),
    ];
  }

  List<Widget> _scheduleStep(List<LtRoomOption> rooms) => [
        AttendanceSection(_single ? '3. Schedule' : '4. Schedule'),
        const SizedBox(height: 6),
        ..._suggestedTimes(),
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
        if (rooms.isNotEmpty && _freeRooms != null && _freeRooms!.isEmpty)
          const AttendanceNote('No LT room is free at this time.')
        else if (rooms.isNotEmpty)
          AttendanceDropdown<int?>(
          label: 'LT room (optional)',
          placeholder: 'No room',
          selected: [_roomId],
          onChanged: (ids) => setState(() => _roomId = ids.first),
          options: [
            const AttendanceOption(null, 'No room'),
            for (final room in _freeRooms ?? rooms)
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

  List<Widget> _suggestedTimes() {
    final slots = _slots;
    if (slots == null) return const [AttendanceLoader()];
    if (slots.isEmpty) {
      return const [
        AttendanceNote('No common free time found in the next 30 days. '
            'Choose the date and time yourself.'),
        SizedBox(height: 8),
      ];
    }
    return [
      const AttendanceNote('Times when everyone is free'),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final slot in slots)
            ChoiceChip(
              label: Text(slot.label, style: const TextStyle(fontSize: 12)),
              selected: _isChosen(slot),
              onSelected: (_) => _useSlot(slot),
            ),
        ],
      ),
      const SizedBox(height: 10),
    ];
  }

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
