import 'package:flutter/material.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

// ====================================================================
// STUDENT: SCHEDULED CLASSES OF A STUDY GROUP (visible to every member)
// ====================================================================

class GroupClassList extends StatefulWidget {
  const GroupClassList({
    super.key,
    required this.studyGroupId,
    required this.groupName,
  });

  final int studyGroupId;
  final String groupName;

  @override
  State<GroupClassList> createState() => _GroupClassListState();
}

class _GroupClassListState extends State<GroupClassList> {
  static const _tabs = ['Upcoming', 'Past'];

  String _tab = _tabs.first;

  @override
  Widget build(BuildContext context) {
    return AttendancePage<List<ScheduledGroupClass>>(
      title: widget.groupName,
      load: () => AttendanceService.memberClasses(widget.studyGroupId),
      builder: (context, classes) {
        final today = toApiDate(DateTime.now());
        bool isPast(ScheduledGroupClass item) =>
            item.attendanceStatus != null ||
            item.classDate.compareTo(today) < 0;

        // The backend sends the oldest class first.
        final shown = _tab == 'Upcoming'
            ? classes.where((item) => !isPast(item)).toList()
            : classes.where(isPast).toList().reversed.toList();

        return [
          AttendanceTabs(
            options: _tabs,
            value: _tab,
            onChanged: (tab) => setState(() => _tab = tab),
          ),
          if (shown.isEmpty)
            AttendanceEmpty('No ${_tab.toLowerCase()} classes.'),
          for (final item in shown)
            AttendanceCard(
              children: [
                AttendanceTitle(
                  niceDate(item.classDate),
                  status: item.attendanceStatus,
                ),
                AttendanceNote(niceTimeRange(item.startTime, item.endTime)),
              ],
            ),
        ];
      },
    );
  }
}
