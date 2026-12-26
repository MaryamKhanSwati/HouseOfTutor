import 'package:flutter/material.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

// ====================================================================
// ONE MAKE-UP CLASS
// The tutor marks attendance or cancels it here; students and parents
// see the details. Also opened from a notification.
// ====================================================================

class MakeupClassDetail extends StatefulWidget {
  const MakeupClassDetail({
    super.key,
    required this.makeupClassId,
    required this.role,
  });

  final int makeupClassId;
  final AttendanceRole role;

  @override
  State<MakeupClassDetail> createState() => _MakeupClassDetailState();
}

class _MakeupClassDetailState extends State<MakeupClassDetail> {
  final _page = GlobalKey<AttendancePageState<MakeupClassItem>>();

  /// studentId -> status chosen by the tutor but not saved yet
  final Map<int, String> _marks = {};
  bool _busy = false;

  bool get _isTutor => widget.role == AttendanceRole.tutor;

  String? _statusOf(StudentMark student) =>
      _marks[student.studentId] ?? student.attendanceStatus;

  Future<void> _run(Future<String> Function() action) async {
    setState(() => _busy = true);
    try {
      final message = await action();
      if (!mounted) return;
      showAttendanceMessage(context, message);
      await _page.currentState?.reload();
    } catch (error) {
      if (!mounted) return;
      showAttendanceMessage(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save(List<StudentMark> students) => _run(
        () => AttendanceService.saveMakeupAttendance(widget.makeupClassId, [
          for (final student in students)
            StudentMark(
              studentId: student.studentId,
              studentName: student.studentName,
              attendanceStatus: _statusOf(student),
            ),
        ]),
      );

  Future<void> _cancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel Class'),
        content: const Text(
          'Cancel this make-up class? Students will be notified.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: attendanceDanger),
            child: const Text('Cancel Class'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() => AttendanceService.cancelMakeupClass(widget.makeupClassId));
  }

  Future<void> _changeRoom(MakeupClassItem item) async {
    const noRoom = LtRoomOption(ltRoomId: 0, roomName: 'No room');
    setState(() => _busy = true);
    final List<LtRoomOption> rooms;
    try {
      rooms = await AttendanceService.freeRooms(
          item.classDate, item.startTime, item.endTime);
    } catch (error) {
      if (mounted) {
        showAttendanceMessage(context, error.toString(), error: true);
      }
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;

    final options = [
      for (final room in rooms)
        if (room.roomName != item.roomName) room,
      if (item.roomName != null) noRoom,
    ];
    if (options.isEmpty) {
      return showAttendanceMessage(
          context, 'No other LT room is free at this time.',
          error: true);
    }
    final picked = await showDialog<LtRoomOption>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Change Room'),
        children: [
          for (final room in options)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, room),
              child: Text(room.roomName),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    await _run(() => AttendanceService.changeMakeupRoom(
        widget.makeupClassId, picked == noRoom ? null : picked.ltRoomId));
  }

  @override
  Widget build(BuildContext context) {
    return AttendancePage<MakeupClassItem>(
      key: _page,
      title: 'Make-Up Class',
      load: () => AttendanceService.makeupClass(widget.makeupClassId),
      builder: (context, item) {
        final students =
            item.students.where((student) => student.isRequired).toList();
        final canMark = _isTutor && item.status != 'Cancelled';

        return [
          AttendanceCard(
            children: [
              AttendanceTitle(item.courseTitle, status: item.status),
              AttendanceNote(item.isOneToOne ? 'One-to-one class' : 'Group: ${item.groupName}'),
              AttendanceNote('Tutor: ${item.tutorName}'),
              AttendanceNote('Date: ${niceDate(item.classDate)}'),
              AttendanceNote(
                'Time: ${niceTimeRange(item.startTime, item.endTime)}',
              ),
              AttendanceNote('Room: ${item.roomName ?? 'To be announced'}'),
              if (item.remarks != null)
                AttendanceNote('Note: ${item.remarks}'),
            ],
          ),
          const AttendanceSection('Topics'),
          AttendanceCard(
            children: [
              for (final topic in item.topics)
                AttendanceNote('• ${topic.topicName}'),
            ],
          ),
          AttendanceSection(_isTutor ? 'Students' : 'Attendance'),
          if (students.isEmpty)
            const AttendanceEmpty('No students are required to attend.'),
          for (final student in students)
            if (canMark)
              StudentStatusCard(
                studentName: student.studentName,
                status: _statusOf(student),
                onChanged: (status) =>
                    setState(() => _marks[student.studentId] = status),
              )
            else
              AttendanceCard(
                children: [
                  AttendanceTitle(
                    student.studentName,
                    status: student.attendanceStatus,
                  ),
                  if (student.attendanceStatus == null)
                    const AttendanceNote('Not marked yet'),
                ],
              ),
          if (canMark) ...[
            AttendanceButton(
              title: 'Save Make-Up Attendance',
              busy: _busy,
              onPressed: students.isEmpty ||
                      students.any((student) => _statusOf(student) == null)
                  ? null
                  : () => _save(students),
            ),
            const AttendanceNote(
              'Attendance can be saved on or after the class date.',
            ),
          ],
          if (_isTutor && item.status == 'Scheduled' && item.canBookRoom)
            AttendanceButton(
              title: item.roomName == null ? 'Choose Room' : 'Change Room',
              outlined: true,
              onPressed: _busy ? null : () => _changeRoom(item),
            ),
          if (_isTutor && item.status == 'Scheduled')
            AttendanceButton(
              title: 'Cancel Class',
              outlined: true,
              danger: true,
              onPressed: _busy ? null : _cancel,
            ),
        ];
      },
    );
  }
}
