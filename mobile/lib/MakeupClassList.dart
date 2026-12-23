import 'package:flutter/material.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/MakeupClassCreate.dart';
import 'package:house_of_tutor/MakeupClassDetail.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

// ====================================================================
// MAKE-UP CLASSES (tutor, student and parent)
// ====================================================================

class MakeupClassList extends StatefulWidget {
  const MakeupClassList({super.key, required this.role, this.studentId});

  final AttendanceRole role;

  /// Required for parents: the selected child.
  final int? studentId;

  @override
  State<MakeupClassList> createState() => _MakeupClassListState();
}

class _MakeupClassListState extends State<MakeupClassList> {
  final _page = GlobalKey<AttendancePageState<List<MakeupClassItem>>>();

  bool get _isTutor => widget.role == AttendanceRole.tutor;

  Future<void> _open(Widget page) async {
    await openAttendancePage(context, page);
    _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return AttendancePage<List<MakeupClassItem>>(
      key: _page,
      title: 'Make-Up Classes',
      load: () => AttendanceService.makeupClasses(
        role: widget.role,
        studentId: widget.studentId,
      ),
      builder: (context, items) => [
        if (_isTutor) ...[
          AttendanceButton(
            title: 'Schedule Make-Up Class',
            onPressed: () => _open(const MakeupClassCreate()),
          ),
          const SizedBox(height: 14),
        ],
        if (items.isEmpty) const AttendanceEmpty('No make-up classes.'),
        ...items.map(_card),
      ],
    );
  }

  Widget _card(MakeupClassItem item) => AttendanceCard(
        onTap: () => _open(
          MakeupClassDetail(
            makeupClassId: item.makeupClassId,
            role: widget.role,
          ),
        ),
        children: [
          AttendanceTitle(item.courseTitle, status: item.status),
          AttendanceNote(
            '${niceDate(item.classDate)}, '
            '${niceTimeRange(item.startTime, item.endTime)}',
          ),
          AttendanceNote(
            [item.groupName, if (item.roomName != null) item.roomName]
                .join(' · '),
          ),
          AttendanceNote('Topics: ${TopicItem.names(item.topics)}'),
          if (_isTutor) AttendanceNote('${item.students.length} student(s)'),
        ],
      );
}
