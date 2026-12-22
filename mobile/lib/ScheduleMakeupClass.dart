import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/attendance_api.dart';

// =====================================================
// TUTOR: SCHEDULE A MAKE-UP CLASS
// Equivalent of RN `MakeupScreens.js -> MakeupCreate`.
//
// Subject -> Group -> Missed topics -> Students -> Date, time & room.
// =====================================================

/// A student can be added to a batch make-up safely when none of the currently
/// selected topics already has a scheduled make-up for that student.
///
/// The backend (`MakeupClassController.Create`) rejects any class where a
/// selected student already has one of the selected topics booked, because a
/// class applies its topics to all non-rejected students in it.
bool isMakeupStudentSelectable(Map<String, dynamic> student) {
  final id = attIntOrNull(student['studentId']);
  return id != null && id > 0 && jsonList(student['alreadyScheduled']).isEmpty;
}

List<int> pruneMakeupStudentIds(
  Iterable<int> selectedIds,
  List<Map<String, dynamic>> students,
) {
  final byId = <int, Map<String, dynamic>>{
    for (final student in students)
      if (attInt(student['studentId']) > 0)
        attInt(student['studentId']): student,
  };
  final result = <int>[];
  for (final id in selectedIds) {
    final student = byId[id];
    if (student != null &&
        isMakeupStudentSelectable(student) &&
        !result.contains(id)) {
      result.add(id);
    }
  }
  return result;
}

/// Names of selected topics that none of [selectedStudents] currently has in
/// their pending `missedTopics`. Backend rejects create unless every selected
/// topic is covered.
List<String> uncoveredMakeupTopicNames({
  required Set<int> selectedTopicIds,
  required List<Map<String, dynamic>> allTopics,
  required List<Map<String, dynamic>> selectedStudents,
}) {
  final coveredTopicIds = <int>{};
  for (final student in selectedStudents) {
    for (final topic in jsonList(student['missedTopics'])) {
      coveredTopicIds.add(attInt(topic['topicId']));
    }
  }

  final names = <String>[];
  final knownIds = <int>{};
  for (final topic in allTopics) {
    final id = attInt(topic['topicId']);
    knownIds.add(id);
    if (selectedTopicIds.contains(id) && !coveredTopicIds.contains(id)) {
      names.add(attStr(topic['topicName'], 'Topic $id'));
    }
  }
  for (final id in selectedTopicIds) {
    if (!knownIds.contains(id) && !coveredTopicIds.contains(id)) {
      names.add('Topic $id');
    }
  }
  return names;
}

class ScheduleMakeupClass extends StatefulWidget {
  const ScheduleMakeupClass({
    super.key,
    this.initialStudyGroupId,
    this.initialCourseId,
    this.initialDate,
    this.initialStartTime,
    this.initialEndTime,
  });

  /// Optional prefill, e.g. opened from a student's Missed Topics report.
  final int? initialStudyGroupId;
  final int? initialCourseId;

  /// Optional schedule prefill (mainly for reuse and tests).
  final DateTime? initialDate;
  final TimeOfDay? initialStartTime;
  final TimeOfDay? initialEndTime;

  @override
  State<ScheduleMakeupClass> createState() => _ScheduleMakeupClassState();
}

class _ScheduleMakeupClassState extends State<ScheduleMakeupClass> {
  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _rooms = [];
  bool _loadingOptions = true;
  String? _optionsError;
  bool _initialApplied = false;

  int? _courseId;
  int? _groupId;

  List<Map<String, dynamic>>? _topics;
  String? _topicsError;
  final Set<int> _topicIds = {};
  int _topicsRequest = 0;

  List<Map<String, dynamic>>? _students;
  String? _studentsError;
  final Set<int> _studentIds = {};
  int _studentsRequest = 0;

  DateTime? _date;
  TimeOfDay? _start;
  TimeOfDay? _end;
  int? _roomId;
  final TextEditingController _remarks = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _courseId = widget.initialCourseId;
    _groupId = widget.initialStudyGroupId;
    _date = widget.initialDate;
    _start = widget.initialStartTime;
    _end = widget.initialEndTime;
    _loadOptions();
  }

  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    setState(() {
      _loadingOptions = true;
      _optionsError = null;
    });

    try {
      final results = await Future.wait([
        AttendanceApi.get('MakeupClass/tutor/courses'),
        AttendanceApi.get('MakeupClass/tutor/rooms'),
      ]);
      if (!mounted) return;

      final courses = jsonList(results[0]);
      final rooms = jsonList(results[1]);

      setState(() {
        _courses = courses;
        _rooms = rooms;
        if (!_initialApplied) {
          _initialApplied = true;
          _applyInitialCourseAndGroup(courses);
        }
      });

      if (_groupId != null && _topics == null) {
        await _loadTopics();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingOptions = false;
        _optionsError = attendanceMessageOf(e);
      });
    }
  }

  void _applyInitialCourseAndGroup(List<Map<String, dynamic>> courses) {
    if (widget.initialStudyGroupId != null) {
      for (final course in courses) {
        final groups = jsonList(course['groups']);
        for (final group in groups) {
          if (attInt(group['studyGroupId']) == widget.initialStudyGroupId) {
            _courseId = attInt(course['courseId']);
            _groupId = attInt(group['studyGroupId']);
            return;
          }
        }
      }
    }

    if (_courseId != null) {
      for (final course in courses) {
        if (attInt(course['courseId']) == _courseId) {
          final groups = jsonList(course['groups']);
          if (_groupId == null && groups.length == 1) {
            _groupId = attInt(groups.first['studyGroupId']);
          }
          return;
        }
      }
    }
  }

  void _chooseCourse(int? courseId) {
    int? autoGroupId;
    if (courseId != null) {
      for (final course in _courses) {
        if (attInt(course['courseId']) == courseId) {
          final groups = jsonList(course['groups']);
          if (groups.length == 1) {
            autoGroupId = attInt(groups.first['studyGroupId']);
          }
          break;
        }
      }
    }
    _chooseGroup(courseId: courseId, groupId: autoGroupId);
  }

  void _chooseGroup({required int? courseId, required int? groupId}) {
    setState(() {
      _courseId = courseId;
      _groupId = groupId;
      _topicIds.clear();
      _studentIds.clear();
      _topics = null;
      _topicsError = null;
      _students = null;
      _studentsError = null;
    });

    // Invalidate every pending topic/student request for the old group.
    _topicsRequest++;
    _studentsRequest++;

    if (groupId != null) _loadTopics();
  }

  Future<void> _loadTopics() async {
    final groupId = _groupId;
    if (groupId == null) return;
    final request = ++_topicsRequest;

    setState(() {
      _topics = null;
      _topicsError = null;
    });

    try {
      final data = await AttendanceApi.get(
        'MakeupClass/tutor/groups/$groupId/missed-topics',
      );
      if (!mounted || request != _topicsRequest || groupId != _groupId) {
        return;
      }
      setState(() {
        _topics = jsonList(data);
      });
    } catch (e) {
      if (!mounted || request != _topicsRequest) return;
      setState(() => _topicsError = attendanceMessageOf(e));
    }
  }

  void _toggleTopic(int topicId, bool selected) {
    setState(() {
      if (selected) {
        _topicIds.add(topicId);
      } else {
        _topicIds.remove(topicId);
      }
      _students = null;
      _studentsError = null;
      if (_topicIds.isEmpty) _studentIds.clear();
    });

    _studentsRequest++;
    if (_topicIds.isNotEmpty) _loadStudents();
  }

  Future<void> _loadStudents() async {
    final groupId = _groupId;
    final selectedTopics = _topicIds.toSet();
    if (groupId == null || selectedTopics.isEmpty) return;
    final request = ++_studentsRequest;

    final query = Uri(
      queryParameters: {'topicIds': selectedTopics.map((id) => '$id').toList()},
    ).query;

    try {
      final data = await AttendanceApi.get(
        'MakeupClass/tutor/groups/$groupId/missed-students?$query',
      );
      if (!mounted ||
          request != _studentsRequest ||
          groupId != _groupId ||
          !setEquals(selectedTopics, _topicIds)) {
        return;
      }

      final students = jsonList(data);
      final keptIds = pruneMakeupStudentIds(_studentIds, students);
      setState(() {
        _students = students;
        _studentsError = null;
        _studentIds
          ..clear()
          ..addAll(keptIds);
      });
    } catch (e) {
      if (!mounted || request != _studentsRequest) return;
      setState(() => _studentsError = attendanceMessageOf(e));
    }
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    var initial = _date ?? today;
    if (initial.isBefore(today)) initial = today;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _pickTime({required bool isStart}) async {
    final initial = (isStart ? _start : _end ?? _start) ?? TimeOfDay.now();
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    setState(() => isStart ? _start = picked : _end = picked);
  }

  Future<void> _create() async {
    final groupId = _groupId;
    final topics = jsonList(
      _topics,
    ).where((t) => _topicIds.contains(attInt(t['topicId']))).toList();
    final students = jsonList(
      _students,
    ).where((s) => _studentIds.contains(attInt(s['studentId']))).toList();

    if (groupId == null || _topicIds.isEmpty || students.isEmpty) {
      showAttendanceMessage(
        context,
        'Select a group, at least one topic and at least one student.',
        error: true,
      );
      return;
    }

    if (students.any((s) => !isMakeupStudentSelectable(s))) {
      showAttendanceMessage(
        context,
        'A selected student already has one of these topics scheduled. '
        'Change the selected students or topics.',
        error: true,
      );
      return;
    }

    final uncovered = uncoveredMakeupTopicNames(
      selectedTopicIds: _topicIds,
      allTopics: topics,
      selectedStudents: students,
    );
    if (uncovered.isNotEmpty) {
      showAttendanceMessage(
        context,
        'Every selected topic must have at least one student who missed it. '
        'Not covered yet: ${uncovered.join(', ')}.',
        error: true,
      );
      return;
    }

    final date = _date;
    final start = _start;
    final end = _end;
    if (date == null || start == null || end == null) {
      showAttendanceMessage(context, 'Select the date and time.', error: true);
      return;
    }

    final startDateTime = DateTime(
      date.year,
      date.month,
      date.day,
      start.hour,
      start.minute,
    );
    final endDateTime = DateTime(
      date.year,
      date.month,
      date.day,
      end.hour,
      end.minute,
    );

    if (!endDateTime.isAfter(startDateTime)) {
      showAttendanceMessage(
        context,
        'End time must be after start time.',
        error: true,
      );
      return;
    }
    if (!startDateTime.isAfter(DateTime.now())) {
      showAttendanceMessage(
        context,
        'The make-up class must start in the future. Pick a later date or time.',
        error: true,
      );
      return;
    }

    setState(() => _saving = true);
    final note = _remarks.text.trim();

    try {
      final result = await AttendanceApi.post('MakeupClass/tutor', {
        'studyGroupId': groupId,
        'classDate': apiDate(date),
        'startTime': apiTime(start),
        'endTime': apiTime(end),
        'ltRoomId': _roomId,
        'remarks': note.isEmpty ? null : note,
        'topicIds': _topicIds.toList(),
        'studentIds': _studentIds.toList(),
      });
      if (!mounted) return;

      AttendanceApi.refreshNotifications();
      final message = result is Map ? attStr(result['message']) : '';
      showAttendanceMessage(
        context,
        message.isEmpty
            ? 'Make-up class scheduled and students notified.'
            : message,
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAttendanceMessage(context, attendanceMessageOf(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kAttBackground,
      appBar: attendanceAppBar('Schedule Make-Up'),
      body: RefreshIndicator(
        color: kAttPrimary,
        onRefresh: _loadOptions,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
          children: [
            if (_optionsError != null) ...[
              AttendanceCard(
                children: [
                  Text(
                    _optionsError!,
                    style: const TextStyle(color: kAttDanger),
                  ),
                  const SizedBox(height: 10),
                  SecondaryButton(label: 'Try again', onPressed: _loadOptions),
                ],
              ),
            ] else if (_loadingOptions && _courses.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(
                  child: CircularProgressIndicator(color: kAttPrimary),
                ),
              )
            else
              ..._wizardSections(),
          ],
        ),
      ),
    );
  }

  List<Widget> _wizardSections() {
    final course = _courses
        .where((c) => attInt(c['courseId']) == _courseId)
        .toList();
    final groups = course.isEmpty
        ? <Map<String, dynamic>>[]
        : jsonList(course.first['groups']);

    return [
      if (_courses.isEmpty)
        const EmptyText('You have no study groups yet.')
      else ...[
        LabeledDropdown<int>(
          label: '1. Subject',
          hint: 'Select subject',
          value: course.isEmpty ? null : _courseId,
          items: {
            for (final c in _courses)
              attInt(c['courseId']): attStr(c['courseTitle'], 'Course'),
          },
          onChanged: _chooseCourse,
        ),
        if (groups.length > 1)
          LabeledDropdown<int>(
            label: 'Group',
            hint: 'Select group',
            value: groups.any((g) => attInt(g['studyGroupId']) == _groupId)
                ? _groupId
                : null,
            items: {
              for (final g in groups)
                attInt(g['studyGroupId']): attStr(g['groupName'], 'Group'),
            },
            onChanged: (id) => _chooseGroup(courseId: _courseId, groupId: id),
          ),
        if (course.isNotEmpty && groups.isEmpty)
          const EmptyText('You have no study group for this subject.'),
      ],
      if (_groupId != null) ..._topicSection(),
      if (_groupId != null && _topicIds.isNotEmpty) ..._studentSection(),
      if (_groupId != null &&
          _topicIds.isNotEmpty &&
          _students != null &&
          _studentIds.isNotEmpty)
        ..._scheduleSection(),
    ];
  }

  List<Widget> _topicSection() {
    if (_topicsError != null) {
      return [_errorCard(_topicsError!, _loadTopics)];
    }

    final topics = _topics;
    if (topics == null) {
      return const [_LoadingCard(label: 'Loading missed topics...')];
    }

    if (topics.isEmpty) {
      return const [EmptyText('No missed topics need a make-up class.')];
    }

    return [
      const SectionTitle('2. Missed topics'),
      AttendanceCard(
        children: [
          for (final topic in topics)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: kAttPrimary,
              title: Text(attStr(topic['topicName'], 'Topic')),
              subtitle: Text(
                '${attInt(topic['studentCount'])} student(s) need a make-up',
              ),
              value: _topicIds.contains(attInt(topic['topicId'])),
              onChanged: (checked) =>
                  _toggleTopic(attInt(topic['topicId']), checked ?? false),
            ),
        ],
      ),
    ];
  }

  List<Widget> _studentSection() {
    if (_studentsError != null) {
      return [_errorCard(_studentsError!, _loadStudents)];
    }

    final students = _students;
    if (students == null) {
      return const [_LoadingCard(label: 'Loading students...')];
    }

    return [
      const SectionTitle('3. Students who missed these topics'),
      if (students.isNotEmpty) ...[
        Row(
          children: [
            Expanded(
              child: SecondaryButton(
                label: 'Select available',
                onPressed: () => setState(() {
                  _studentIds
                    ..clear()
                    ..addAll([
                      for (final s in students)
                        if (isMakeupStudentSelectable(s))
                          attInt(s['studentId']),
                    ]);
                }),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SecondaryButton(
                label: 'Clear',
                onPressed: () => setState(_studentIds.clear),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
      AttendanceCard(
        children: [
          if (students.isEmpty) const EmptyText('No students to invite.'),
          for (final student in students) _studentTile(student),
        ],
      ),
    ];
  }

  Widget _studentTile(Map<String, dynamic> student) {
    final id = attInt(student['studentId']);
    final selectable = isMakeupStudentSelectable(student);
    final already = topicNames(student['alreadyScheduled']);

    String subtitle =
        'Missed: ${topicNames(student['missedTopics']).isEmpty ? 'Selected topic(s)' : topicNames(student['missedTopics'])}';
    if (!selectable) {
      subtitle +=
          '\nAlready scheduled for selected topic(s): '
          '${already.isEmpty ? 'another make-up' : already}.';
    }

    return CheckboxListTile(
      key: ValueKey('makeup_student_$id'),
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      activeColor: kAttPrimary,
      title: Text(attStr(student['studentName'], 'Student')),
      subtitle: Text(subtitle),
      value: _studentIds.contains(id),
      onChanged: selectable
          ? (checked) => setState(() {
              if (checked == true) {
                _studentIds.add(id);
              } else {
                _studentIds.remove(id);
              }
            })
          : null,
    );
  }

  List<Widget> _scheduleSection() {
    return [
      const SectionTitle('4. Schedule'),
      PickerField(
        label: 'Date',
        value: _date == null ? '' : niceDate(apiDate(_date!)),
        icon: Icons.calendar_today_outlined,
        onTap: _pickDate,
      ),
      Row(
        children: [
          Expanded(
            child: PickerField(
              label: 'Start time',
              value: _start == null ? '' : niceTime(apiTime(_start!)),
              icon: Icons.access_time,
              onTap: () => _pickTime(isStart: true),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: PickerField(
              label: 'End time',
              value: _end == null ? '' : niceTime(apiTime(_end!)),
              icon: Icons.access_time,
              onTap: () => _pickTime(isStart: false),
            ),
          ),
        ],
      ),
      LabeledDropdown<int?>(
        label: 'LT room (optional)',
        hint: 'No room',
        value: _roomId,
        items: {
          null: 'No room',
          for (final room in _rooms)
            attInt(room['ltRoomId']): attStr(room['roomName'], 'Room'),
        },
        onChanged: (id) => setState(() => _roomId = id),
      ),
      TextField(
        controller: _remarks,
        maxLength: 500,
        enabled: !_saving,
        decoration: attendanceInput('Note for students (optional)'),
      ),
      const SizedBox(height: 12),
      PrimaryButton(
        label: 'Create & Notify Students',
        icon: Icons.send_outlined,
        busy: _saving,
        onPressed: _create,
      ),
    ];
  }

  Widget _errorCard(String message, VoidCallback onRetry) {
    return AttendanceCard(
      children: [
        Text(message, style: const TextStyle(color: kAttDanger)),
        const SizedBox(height: 10),
        SecondaryButton(label: 'Try again', onPressed: onRetry),
      ],
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return AttendanceCard(
      children: [
        Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                color: kAttPrimary,
                strokeWidth: 2.2,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(label)),
          ],
        ),
      ],
    );
  }
}



































































// import 'package:flutter/material.dart';

// import 'package:house_of_tutor/AttendanceWidgets.dart';
// import 'package:house_of_tutor/services/attendance_api.dart';

// // =====================================================
// // TUTOR: SCHEDULE A MAKE-UP CLASS
// //
// // Subject -> group -> missed topics -> students who
// // missed them -> date, time and room.
// // =====================================================

// typedef _Options = ({
//   List<Map<String, dynamic>> courses,
//   List<Map<String, dynamic>> rooms,
// });

// class ScheduleMakeupClass extends StatefulWidget {
//   const ScheduleMakeupClass({super.key});

//   @override
//   State<ScheduleMakeupClass> createState() => _ScheduleMakeupClassState();
// }

// class _ScheduleMakeupClassState extends State<ScheduleMakeupClass> {
//   int? _courseId;
//   int? _groupId;

//   List<Map<String, dynamic>>? _topics;
//   String? _topicsError;
//   final Set<int> _topicIds = {};

//   List<Map<String, dynamic>>? _students;
//   String? _studentsError;
//   final Set<int> _studentIds = {};
//   int _studentsRequest = 0;

//   DateTime? _date;
//   TimeOfDay? _start;
//   TimeOfDay? _end;
//   int? _roomId;
//   final _remarks = TextEditingController();
//   bool _saving = false;

//   @override
//   void dispose() {
//     _remarks.dispose();
//     super.dispose();
//   }

//   Future<_Options> _loadOptions() async {
//     final results = await Future.wait([
//       AttendanceApi.get('/api/MakeupClass/tutor/courses'),
//       AttendanceApi.get('/api/MakeupClass/tutor/rooms'),
//     ]);
//     return (courses: jsonList(results[0]), rooms: jsonList(results[1]));
//   }

//   void _chooseGroup(int? groupId) {
//     setState(() {
//       _groupId = groupId;
//       _topics = null;
//       _topicIds.clear();
//       _students = null;
//       _studentIds.clear();
//     });
//     if (groupId != null) _loadTopics();
//   }

//   Future<void> _loadTopics() async {
//     final groupId = _groupId;
//     setState(() => _topicsError = null);

//     try {
//       final data = await AttendanceApi.get(
//         '/api/MakeupClass/tutor/groups/$groupId/missed-topics',
//       );
//       if (!mounted || groupId != _groupId) return;
//       setState(() => _topics = jsonList(data));
//     } catch (e) {
//       if (!mounted || groupId != _groupId) return;
//       setState(() => _topicsError = e.toString());
//     }
//   }

//   void _toggleTopic(int topicId, bool selected) {
//     setState(() {
//       selected ? _topicIds.add(topicId) : _topicIds.remove(topicId);
//       _students = null;
//     });
//     if (_topicIds.isNotEmpty) _loadStudents();
//   }

//   Future<void> _loadStudents() async {
//     // Only the answer to the latest topic selection counts.
//     final request = ++_studentsRequest;
//     final query = _topicIds.map((id) => 'topicIds=$id').join('&');
//     setState(() => _studentsError = null);

//     try {
//       final data = await AttendanceApi.get(
//         '/api/MakeupClass/tutor/groups/$_groupId/missed-students?$query',
//       );
//       if (!mounted || request != _studentsRequest) return;
//       setState(() {
//         final students = jsonList(data);
//         _students = students;
//         _studentIds.retainAll(students.map((s) => s['studentId'] as int));
//       });
//     } catch (e) {
//       if (!mounted || request != _studentsRequest) return;
//       setState(() => _studentsError = e.toString());
//     }
//   }

//   Future<void> _pickDate() async {
//     final today = DateUtils.dateOnly(DateTime.now());
//     final picked = await showDatePicker(
//       context: context,
//       initialDate: _date ?? today,
//       firstDate: today,
//       lastDate: today.add(const Duration(days: 365)),
//     );
//     if (picked != null && mounted) setState(() => _date = picked);
//   }

//   Future<void> _pickTime({required bool isStart}) async {
//     final picked = await showTimePicker(
//       context: context,
//       initialTime: (isStart ? _start : _end ?? _start) ?? TimeOfDay.now(),
//     );
//     if (picked == null || !mounted) return;
//     setState(() => isStart ? _start = picked : _end = picked);
//   }

//   Future<void> _create() async {
//     final date = _date;
//     final start = _start;
//     final end = _end;

//     if (date == null || start == null || end == null) {
//       showAttendanceMessage(context, 'Select the date and time.', error: true);
//       return;
//     }

//     setState(() => _saving = true);
//     final remarks = _remarks.text.trim();

//     try {
//       final result = await AttendanceApi.post('/api/MakeupClass/tutor', {
//         'studyGroupId': _groupId,
//         'classDate': apiDate(date),
//         'startTime': apiTime(start),
//         'endTime': apiTime(end),
//         'ltRoomId': _roomId,
//         'remarks': remarks.isEmpty ? null : remarks,
//         'topicIds': _topicIds.toList(),
//         'studentIds': _studentIds.toList(),
//       });
//       if (!mounted) return;

//       final message = result is Map ? result['message'] : null;
//       showAttendanceMessage(
//         context,
//         '${message ?? 'Make-up class scheduled and students notified.'}',
//       );
//       Navigator.pop(context);
//     } catch (e) {
//       if (!mounted) return;
//       setState(() => _saving = false);
//       showAttendanceMessage(context, e.toString(), error: true);
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: kAttBackground,
//       appBar: attendanceAppBar('Schedule Make-Up'),
//       body: LoadView<_Options>(
//         load: _loadOptions,
//         builder: (context, options, reload) => [
//           ..._subjectSection(options.courses),
//           ..._topicSection(),
//           ..._studentSection(),
//           if (_studentIds.isNotEmpty && _topicIds.isNotEmpty)
//             ..._scheduleSection(options.rooms),
//         ],
//       ),
//     );
//   }

//   List<Widget> _subjectSection(List<Map<String, dynamic>> courses) {
//     final course = courses.where((c) => c['courseId'] == _courseId);
//     final groups =
//         course.isEmpty ? null : jsonList(course.first['groups']);

//     return [
//       if (courses.isEmpty) const EmptyText('You have no study groups yet.'),
//       LabeledDropdown<int>(
//         label: '1. Subject',
//         hint: 'Select subject',
//         value: course.isEmpty ? null : _courseId,
//         items: {
//           for (final c in courses) c['courseId'] as int: '${c['courseTitle']}',
//         },
//         onChanged: (id) {
//           _courseId = id;
//           final chosen = jsonList(
//             courses.firstWhere((c) => c['courseId'] == id)['groups'],
//           );
//           // With only one group there is nothing to choose.
//           _chooseGroup(
//             chosen.length == 1 ? chosen.first['studyGroupId'] as int : null,
//           );
//         },
//       ),
//       if (groups != null && groups.length > 1)
//         LabeledDropdown<int>(
//           label: 'Group',
//           hint: 'Select group',
//           value: _groupId,
//           items: {
//             for (final g in groups)
//               g['studyGroupId'] as int: '${g['groupName']}',
//           },
//           onChanged: _chooseGroup,
//         ),
//     ];
//   }

//   List<Widget> _topicSection() {
//     if (_groupId == null) return const [];

//     if (_topicsError != null) return [_retry(_topicsError!, _loadTopics)];

//     final topics = _topics;
//     if (topics == null) return const [_Spinner()];

//     if (topics.isEmpty) {
//       return const [EmptyText('No missed topics need a make-up class.')];
//     }

//     return [
//       const SectionTitle('2. Missed topics'),
//       AttendanceCard(
//         children: [
//           for (final topic in topics)
//             _checkTile(
//               title: '${topic['topicName']}',
//               subtitle: 'Missed by ${topic['studentCount']} student(s)',
//               value: _topicIds.contains(topic['topicId']),
//               onChanged: (v) => _toggleTopic(topic['topicId'] as int, v),
//             ),
//         ],
//       ),
//     ];
//   }

//   List<Widget> _studentSection() {
//     if (_topicIds.isEmpty) return const [];

//     if (_studentsError != null) {
//       return [_retry(_studentsError!, _loadStudents)];
//     }

//     final students = _students;
//     if (students == null) return const [_Spinner()];

//     return [
//       const SectionTitle('3. Students who missed these topics'),
//       AttendanceCard(
//         children: [
//           if (students.isEmpty) const EmptyText('No students to invite.'),
//           for (final student in students)
//             _checkTile(
//               title: '${student['studentName']}',
//               subtitle: _missedNote(student),
//               value: _studentIds.contains(student['studentId']),
//               onChanged: (v) => setState(() {
//                 final id = student['studentId'] as int;
//                 v ? _studentIds.add(id) : _studentIds.remove(id);
//               }),
//             ),
//         ],
//       ),
//     ];
//   }

//   String _missedNote(Map<String, dynamic> student) {
//     final note = 'Missed: ${topicNames(student['missedTopics'])}';
//     final scheduled = topicNames(student['alreadyScheduled']);
//     return scheduled.isEmpty ? note : '$note\nAlready scheduled: $scheduled';
//   }

//   List<Widget> _scheduleSection(List<Map<String, dynamic>> rooms) {
//     return [
//       const SectionTitle('4. Schedule'),
//       PickerField(
//         label: 'Date',
//         value: _date == null ? '' : niceDate(apiDate(_date!)),
//         icon: Icons.calendar_today_outlined,
//         onTap: _pickDate,
//       ),
//       Row(
//         children: [
//           Expanded(
//             child: PickerField(
//               label: 'Start time',
//               value: _start == null ? '' : niceTime(apiTime(_start!)),
//               icon: Icons.access_time,
//               onTap: () => _pickTime(isStart: true),
//             ),
//           ),
//           const SizedBox(width: 10),
//           Expanded(
//             child: PickerField(
//               label: 'End time',
//               value: _end == null ? '' : niceTime(apiTime(_end!)),
//               icon: Icons.access_time,
//               onTap: () => _pickTime(isStart: false),
//             ),
//           ),
//         ],
//       ),
//       LabeledDropdown<int?>(
//         label: 'LT room (optional)',
//         hint: 'No room',
//         value: _roomId,
//         items: {
//           null: 'No room',
//           for (final room in rooms)
//             room['ltRoomId'] as int: '${room['roomName']}',
//         },
//         onChanged: (id) => setState(() => _roomId = id),
//       ),
//       TextField(
//         controller: _remarks,
//         maxLength: 500,
//         decoration: attendanceInput('Note for students (optional)'),
//       ),
//       const SizedBox(height: 12),
//       PrimaryButton(
//         label: 'Create & Notify Students',
//         busy: _saving,
//         onPressed: _create,
//       ),
//     ];
//   }

//   Widget _checkTile({
//     required String title,
//     required String subtitle,
//     required bool value,
//     required ValueChanged<bool> onChanged,
//   }) {
//     return CheckboxListTile(
//       dense: true,
//       contentPadding: EdgeInsets.zero,
//       controlAffinity: ListTileControlAffinity.leading,
//       activeColor: kAttPrimary,
//       title: Text(title),
//       subtitle: Text(subtitle),
//       value: value,
//       onChanged: (checked) => onChanged(checked ?? false),
//     );
//   }

//   Widget _retry(String message, VoidCallback onRetry) {
//     return AttendanceCard(
//       children: [
//         Text(message, style: const TextStyle(color: kAttDanger)),
//         const SizedBox(height: 10),
//         SecondaryButton(label: 'Try again', onPressed: onRetry),
//       ],
//     );
//   }
// }

// class _Spinner extends StatelessWidget {
//   const _Spinner();

//   @override
//   Widget build(BuildContext context) {
//     return const Padding(
//       padding: EdgeInsets.all(20),
//       child: Center(child: CircularProgressIndicator(color: kAttPrimary)),
//     );
//   }
// }
