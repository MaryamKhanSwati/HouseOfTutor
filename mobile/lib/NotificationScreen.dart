import 'package:flutter/material.dart';
import 'package:house_of_tutor/StudyGroupFees.dart';
import 'package:house_of_tutor/StudentAttendanceVerify.dart';
import 'package:house_of_tutor/TutorIndividualAttendance.dart';
import 'package:house_of_tutor/TutorGroupAttendance.dart';
import 'package:house_of_tutor/TutorLeaveRequests.dart';
import 'package:house_of_tutor/TutorAssessmentDetail.dart';
import 'package:house_of_tutor/StudentAssessments.dart';
import 'package:house_of_tutor/AcademicDashboard.dart';
import 'package:house_of_tutor/MakeupClassDetail.dart';
import 'package:house_of_tutor/ParentChildFee.dart';
import 'package:house_of_tutor/StudentAllClasses.dart';
import 'package:house_of_tutor/StudentMyFee.dart';
import 'package:house_of_tutor/TutorAllClasses.dart';
import 'package:house_of_tutor/TutorEarningsDashboard.dart';
import 'package:house_of_tutor/TutorPayment.dart';
import 'package:house_of_tutor/TutorStudentRequest.dart';
import 'package:house_of_tutor/AdminTutorReplacement.dart';
import 'package:house_of_tutor/ParentChildReplacement.dart';
import 'package:house_of_tutor/StudentTutorReplacement.dart';
import 'package:house_of_tutor/TutorReplacementAssignments.dart';
import 'package:house_of_tutor/services/attendance_service.dart';
import 'package:house_of_tutor/services/auth_store.dart';
import 'package:house_of_tutor/services/in_app_notification_service.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen>
    with WidgetsBindingObserver {
  static const Color _primary = Color(0xFF1E8E7E);

  List<InAppNotification> _items = [];
  bool _loading = true;
  bool _refreshing = false;
  bool _markingAll = false;
  int? _busyId;
  String? _error;
  String _role = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  Future<void> _initialize() async {
    await AuthStore.instance.hydrate();
    if (!mounted) return;
    setState(() => _role = AuthStore.instance.role ?? '');
    await _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load(pullRefresh: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load({bool pullRefresh = false}) async {
    if (!mounted) return;
    setState(() {
      if (pullRefresh) {
        _refreshing = true;
      } else {
        _loading = true;
      }
      _error = null;
    });
    try {
      final items = await InAppNotificationService.fetchMine();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
        _refreshing = false;
      });
      await NotificationCountStore.refresh();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _markAllRead() async {
    if (_markingAll || !_items.any((item) => !item.isRead)) return;
    setState(() => _markingAll = true);
    try {
      await InAppNotificationService.markAllRead();
      final now = DateTime.now();
      if (!mounted) return;
      setState(() {
        _items = _items.map((item) => item.copyWith(isRead: true, readAt: now)).toList();
        _markingAll = false;
      });
      NotificationCountStore.clear();
      _message('All notifications marked as read.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _markingAll = false);
      _message(error.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _openItem(InAppNotification item) async {
    if (_busyId != null) return;
    setState(() => _busyId = item.notificationId);
    try {
      if (!item.isRead) {
        await InAppNotificationService.markRead(item.notificationId);
        if (!mounted) return;
        setState(() {
          _items = _items
              .map((row) => row.notificationId == item.notificationId
                  ? row.copyWith(isRead: true, readAt: DateTime.now())
                  : row)
              .toList();
        });
        await NotificationCountStore.refresh();
      }

      final Widget? destination = _destinationFor(item);
      if (destination != null && mounted) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => destination),
        );
        await NotificationCountStore.refresh();
      }
    } catch (error) {
      if (mounted) {
        _message(error.toString().replaceFirst('Exception: ', ''), error: true);
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Widget? _destinationFor(InAppNotification item) {
    final role = _role.toLowerCase();
    final route = (item.actionRoute ?? '').toLowerCase();
    final type = item.notificationType.toLowerCase();

    if (route == 'tutorstudentrequest' && role == 'tutor') {
      return const TutorStudentRequest();
    }
    if (route == 'studentallclasses' && role == 'student') {
      return const StudentAllClasses();
    }
    if (route == 'tutorallclasses' && role == 'tutor') {
      return const TutorAllClasses();
    }
    if (route == 'tutorearnings' && role == 'tutor') {
      return const TutorEarningsDashboard();
    }
    if ((route == 'paymentScreen'.toLowerCase() || route == 'tutorpayment') &&
        role == 'tutor') {
      return const TutorPayment();
    }
    if (route == 'studentfee' && role == 'student') {
      return const StudentMyFee();
    }
    if (route == 'parentchildfee' && role == 'parent') {
      return const ParentChildFee();
    }

    // Smart Tutor Replacement notifications (actionRoute
    // "/tutor-replacement"). Each role lands on its own screen; parents
    // receive the linked child's studentId as actionId.
    if (route == '/tutor-replacement' || route == 'tutorreplacement') {
      if (role == 'student') {
        return const StudentTutorReplacementScreen();
      }
      if (role == 'tutor') {
        return const TutorReplacementAssignmentsScreen();
      }
      if (role == 'admin') {
        return const AdminTutorReplacementScreen();
      }
      if (role == 'parent' && item.actionId != null) {
        return ParentChildReplacementScreen(
          child: {'studentId': item.actionId},
        );
      }
      return null;
    }

    // Assessments, results and progress reports.
    final academicId = item.actionId;
    if (academicId != null) {
      if (route == 'studentassessment' && role == 'student') {
        return StudentAssessmentDetail(assessmentId: academicId);
      }
      if (route == 'tutorassessment' && role == 'tutor') {
        return TutorAssessmentDetail(assessmentId: academicId);
      }
      if (route == 'parentacademic' && role == 'parent') {
        return AcademicDashboard(
          path: '/api/academics/parent/children/$academicId',
          title: 'Child Progress',
        );
      }
    }

    // Make-up class scheduled / cancelled.
    final makeupClassId = item.actionId;
    if (route == 'makeupdetail' && makeupClassId != null) {
      for (final viewer in AttendanceRole.values) {
        if (viewer.name == role) {
          return MakeupClassDetail(makeupClassId: makeupClassId, role: viewer);
        }
      }
    }

    if (route == 'tutorleaverequests' && role == 'tutor') return const TutorLeaveRequests();
    if (route == 'tutorgroupattendance' && role == 'tutor') return const TutorGroupAttendance();
    if (route == 'tutorattendancehistory' && role == 'tutor') {
      return const TutorIndividualAttendance(showReplies: true);
    }
    if (route == 'studentattendanceverify' && role == 'student') {
      return const StudentAttendanceVerify();
    }
    if (route == 'studentgroupfees' && role == 'student') return const StudyGroupFees();
    if (route == 'parentgroupfees' && role == 'parent') {
      return const StudyGroupFees(isParent: true);
    }

    // Fallback routing for older notification rows without an ActionRoute.
    if (type == 'newtutorrequest' && role == 'tutor') {
      return const TutorStudentRequest();
    }
    if ((type == 'requestaccepted' || type == 'requestrejected' ||
            type == 'classrescheduled') &&
        role == 'student') {
      return const StudentAllClasses();
    }
    if (type == 'classrescheduled' && role == 'tutor') {
      return const TutorAllClasses();
    }
    if (type.startsWith('payment') && role == 'tutor') {
      return const TutorPayment();
    }
    if (type.startsWith('payment') && role == 'student') {
      return const StudentMyFee();
    }
    if (type.startsWith('payment') && role == 'parent') {
      return const ParentChildFee();
    }
    return null;
  }

  void _message(String text, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: error ? const Color(0xFFB91C1C) : _primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  String _category(String type) {
    switch (type.toLowerCase()) {
      case 'newtutorrequest':
        return 'Tutor request';
      case 'requestaccepted':
      case 'requestrejected':
        return 'Class request';
      case 'upcomingclassreminder':
      case 'classrescheduled':
        return 'Class update';
      case 'paymentrecorded':
      case 'paymentconfirmed':
      case 'paymentrejected':
        return 'Payment';
      case 'makeupscheduled':
      case 'makeupcancelled':
        return 'Make-up class';
      case 'assessmentcreated':
      case 'assignmentpublished':
      case 'assignmentdeadline':
      case 'assignmentsubmitted':
      case 'assignmentreviewed':
        return 'Assessment';
      case 'resultpublished':
      case 'assessmentfailed':
      case 'markscorrected':
        return 'Result';
      case 'performancebelowthreshold':
      case 'monthlyreportavailable':
        return 'Progress';
      default:
        return 'Notification';
    }
  }

  IconData _icon(String type) {
    switch (type.toLowerCase()) {
      case 'newtutorrequest':
        return Icons.school_outlined;
      case 'requestaccepted':
      case 'paymentconfirmed':
        return Icons.check_circle_outline_rounded;
      case 'requestrejected':
      case 'paymentrejected':
        return Icons.highlight_off_rounded;
      case 'classrescheduled':
        return Icons.update_rounded;
      case 'paymentrecorded':
        return Icons.payments_outlined;
      case 'upcomingclassreminder':
        return Icons.event_outlined;
      case 'makeupscheduled':
        return Icons.event_repeat;
      case 'makeupcancelled':
        return Icons.event_busy_outlined;
      case 'assessmentcreated':
      case 'assignmentpublished':
      case 'assignmentsubmitted':
      case 'assignmentreviewed':
        return Icons.assignment_outlined;
      case 'assignmentdeadline':
        return Icons.schedule;
      case 'resultpublished':
      case 'assessmentfailed':
      case 'markscorrected':
        return Icons.grading_outlined;
      case 'performancebelowthreshold':
      case 'monthlyreportavailable':
        return Icons.insights;
      default:
        return Icons.notifications_none_rounded;
    }
  }

  String _date(DateTime? value) {
    if (value == null) return '';
    final local = value.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = _items.any((item) => !item.isRead);
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Notifications',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            Text('Updates for your House of Tutor account',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400)),
          ],
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF172033),
        elevation: 0,
        actions: [
          TextButton(
            onPressed: hasUnread && !_markingAll ? _markAllRead : null,
            child: _markingAll
                ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Mark all read'),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: _primary,
        onRefresh: () => _load(pullRefresh: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(14),
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 42),
                child: Center(child: CircularProgressIndicator(color: _primary)),
              )
            else if (_error != null && _items.isEmpty)
              _stateCard(
                icon: Icons.cloud_off_outlined,
                title: 'Could not load notifications',
                message: _error!,
                action: TextButton.icon(
                  onPressed: () => _load(),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
              )
            else if (_items.isEmpty)
              _stateCard(
                icon: Icons.notifications_none_rounded,
                title: 'You’re all caught up',
                message: 'New requests, class updates and payments will appear here.',
              )
            else ..._items.map(_notificationCard),
          ],
        ),
      ),
    );
  }

  Widget _stateCard({
    required IconData icon,
    required String title,
    required String message,
    Widget? action,
  }) => Container(
        margin: const EdgeInsets.only(top: 42),
        padding: const EdgeInsets.all(25),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            Icon(icon, size: 46, color: const Color(0xFF94A3B8)),
            const SizedBox(height: 13),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Color(0xFF243044),
                    fontSize: 17,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 7),
            Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Color(0xFF64748B), fontSize: 12, height: 1.5)),
            if (action != null) ...[const SizedBox(height: 10), action],
          ],
        ),
      );

  Widget _notificationCard(InAppNotification item) {
    final unread = !item.isRead;
    final busy = _busyId == item.notificationId;
    final date = _date(item.createdAt);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: busy ? null : () => _openItem(item),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: unread ? const Color(0xFFFCFFFE) : Colors.white,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
                color: unread ? const Color(0xFFBFE7DE) : const Color(0xFFE9EEF4)),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x080F172A), blurRadius: 6, offset: Offset(0, 2)),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: unread
                      ? const Color(0xFFE2F5F0)
                      : const Color(0xFFF0F4F7),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(_icon(item.notificationType),
                    size: 21, color: _primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Color(0xFF1F2937),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14)),
                        ),
                        if (unread)
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(left: 7),
                            decoration: const BoxDecoration(
                                color: _primary, shape: BoxShape.circle),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(item.message,
                        style: const TextStyle(
                            color: Color(0xFF526071), fontSize: 12, height: 1.5)),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Text(_category(item.notificationType),
                            style: const TextStyle(
                                color: _primary,
                                fontWeight: FontWeight.w700,
                                fontSize: 10)),
                        const Spacer(),
                        if (date.isNotEmpty)
                          Flexible(
                            child: Text(date,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                    color: Color(0xFF8792A1), fontSize: 10)),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              busy
                  ? const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: Icon(Icons.chevron_right_rounded,
                          size: 20, color: Color(0xFF94A3B8)),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}































































// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/TutorAssessmentDetail.dart';
// import 'package:house_of_tutor/StudentAssessments.dart';
// import 'package:house_of_tutor/AcademicDashboard.dart';
// import 'package:house_of_tutor/MakeupClassDetail.dart';
// import 'package:house_of_tutor/ParentChildFee.dart';
// import 'package:house_of_tutor/StudentAllClasses.dart';
// import 'package:house_of_tutor/StudentMyFee.dart';
// import 'package:house_of_tutor/TutorAllClasses.dart';
// import 'package:house_of_tutor/TutorEarningsDashboard.dart';
// import 'package:house_of_tutor/TutorPayment.dart';
// import 'package:house_of_tutor/TutorStudentRequest.dart';
// import 'package:house_of_tutor/services/attendance_service.dart';
// import 'package:house_of_tutor/services/auth_store.dart';
// import 'package:house_of_tutor/services/in_app_notification_service.dart';

// class NotificationScreen extends StatefulWidget {
//   const NotificationScreen({super.key});

//   @override
//   State<NotificationScreen> createState() => _NotificationScreenState();
// }

// class _NotificationScreenState extends State<NotificationScreen>
//     with WidgetsBindingObserver {
//   static const Color _primary = Color(0xFF1E8E7E);

//   List<InAppNotification> _items = [];
//   bool _loading = true;
//   bool _refreshing = false;
//   bool _markingAll = false;
//   int? _busyId;
//   String? _error;
//   String _role = '';

//   @override
//   void initState() {
//     super.initState();
//     WidgetsBinding.instance.addObserver(this);
//     _initialize();
//   }

//   Future<void> _initialize() async {
//     await AuthStore.instance.hydrate();
//     if (!mounted) return;
//     setState(() => _role = AuthStore.instance.role ?? '');
//     await _load();
//   }

//   @override
//   void didChangeAppLifecycleState(AppLifecycleState state) {
//     if (state == AppLifecycleState.resumed) _load(pullRefresh: true);
//   }

//   @override
//   void dispose() {
//     WidgetsBinding.instance.removeObserver(this);
//     super.dispose();
//   }

//   Future<void> _load({bool pullRefresh = false}) async {
//     if (!mounted) return;
//     setState(() {
//       if (pullRefresh) {
//         _refreshing = true;
//       } else {
//         _loading = true;
//       }
//       _error = null;
//     });
//     try {
//       final items = await InAppNotificationService.fetchMine();
//       if (!mounted) return;
//       setState(() {
//         _items = items;
//         _loading = false;
//         _refreshing = false;
//       });
//       await NotificationCountStore.refresh();
//     } catch (error) {
//       if (!mounted) return;
//       setState(() {
//         _loading = false;
//         _refreshing = false;
//         _error = error.toString().replaceFirst('Exception: ', '');
//       });
//     }
//   }

//   Future<void> _markAllRead() async {
//     if (_markingAll || !_items.any((item) => !item.isRead)) return;
//     setState(() => _markingAll = true);
//     try {
//       await InAppNotificationService.markAllRead();
//       final now = DateTime.now();
//       if (!mounted) return;
//       setState(() {
//         _items = _items.map((item) => item.copyWith(isRead: true, readAt: now)).toList();
//         _markingAll = false;
//       });
//       NotificationCountStore.clear();
//       _message('All notifications marked as read.');
//     } catch (error) {
//       if (!mounted) return;
//       setState(() => _markingAll = false);
//       _message(error.toString().replaceFirst('Exception: ', ''), error: true);
//     }
//   }

//   Future<void> _openItem(InAppNotification item) async {
//     if (_busyId != null) return;
//     setState(() => _busyId = item.notificationId);
//     try {
//       if (!item.isRead) {
//         await InAppNotificationService.markRead(item.notificationId);
//         if (!mounted) return;
//         setState(() {
//           _items = _items
//               .map((row) => row.notificationId == item.notificationId
//                   ? row.copyWith(isRead: true, readAt: DateTime.now())
//                   : row)
//               .toList();
//         });
//         await NotificationCountStore.refresh();
//       }

//       final Widget? destination = _destinationFor(item);
//       if (destination != null && mounted) {
//         await Navigator.of(context).push<void>(
//           MaterialPageRoute(builder: (_) => destination),
//         );
//         await NotificationCountStore.refresh();
//       }
//     } catch (error) {
//       if (mounted) {
//         _message(error.toString().replaceFirst('Exception: ', ''), error: true);
//       }
//     } finally {
//       if (mounted) setState(() => _busyId = null);
//     }
//   }

//   Widget? _destinationFor(InAppNotification item) {
//     final role = _role.toLowerCase();
//     final route = (item.actionRoute ?? '').toLowerCase();
//     final type = item.notificationType.toLowerCase();

//     if (route == 'tutorstudentrequest' && role == 'tutor') {
//       return const TutorStudentRequest();
//     }
//     if (route == 'studentallclasses' && role == 'student') {
//       return const StudentAllClasses();
//     }
//     if (route == 'tutorallclasses' && role == 'tutor') {
//       return const TutorAllClasses();
//     }
//     if (route == 'tutorearnings' && role == 'tutor') {
//       return const TutorEarningsDashboard();
//     }
//     if ((route == 'paymentScreen'.toLowerCase() || route == 'tutorpayment') &&
//         role == 'tutor') {
//       return const TutorPayment();
//     }
//     if (route == 'studentfee' && role == 'student') {
//       return const StudentMyFee();
//     }
//     if (route == 'parentchildfee' && role == 'parent') {
//       return const ParentChildFee();
//     }

//     // Assessments, results and progress reports.
//     final academicId = item.actionId;
//     if (academicId != null) {
//       if (route == 'studentassessment' && role == 'student') {
//         return StudentAssessmentDetail(assessmentId: academicId);
//       }
//       if (route == 'tutorassessment' && role == 'tutor') {
//         return TutorAssessmentDetail(assessmentId: academicId);
//       }
//       if (route == 'parentacademic' && role == 'parent') {
//         return AcademicDashboard(
//           path: '/api/academics/parent/children/$academicId',
//           title: 'Child Progress',
//         );
//       }
//     }

//     // Make-up class scheduled / cancelled.
//     final makeupClassId = item.actionId;
//     if (route == 'makeupdetail' && makeupClassId != null) {
//       for (final viewer in AttendanceRole.values) {
//         if (viewer.name == role) {
//           return MakeupClassDetail(makeupClassId: makeupClassId, role: viewer);
//         }
//       }
//     }

//     // Fallback routing for older notification rows without an ActionRoute.
//     if (type == 'newtutorrequest' && role == 'tutor') {
//       return const TutorStudentRequest();
//     }
//     if ((type == 'requestaccepted' || type == 'requestrejected' ||
//             type == 'classrescheduled') &&
//         role == 'student') {
//       return const StudentAllClasses();
//     }
//     if (type == 'classrescheduled' && role == 'tutor') {
//       return const TutorAllClasses();
//     }
//     if (type.startsWith('payment') && role == 'tutor') {
//       return const TutorPayment();
//     }
//     if (type.startsWith('payment') && role == 'student') {
//       return const StudentMyFee();
//     }
//     if (type.startsWith('payment') && role == 'parent') {
//       return const ParentChildFee();
//     }
//     return null;
//   }

//   void _message(String text, {bool error = false}) {
//     ScaffoldMessenger.of(context)
//       ..hideCurrentSnackBar()
//       ..showSnackBar(
//         SnackBar(
//           content: Text(text),
//           backgroundColor: error ? const Color(0xFFB91C1C) : _primary,
//           behavior: SnackBarBehavior.floating,
//         ),
//       );
//   }

//   String _category(String type) {
//     switch (type.toLowerCase()) {
//       case 'newtutorrequest':
//         return 'Tutor request';
//       case 'requestaccepted':
//       case 'requestrejected':
//         return 'Class request';
//       case 'upcomingclassreminder':
//       case 'classrescheduled':
//         return 'Class update';
//       case 'paymentrecorded':
//       case 'paymentconfirmed':
//       case 'paymentrejected':
//         return 'Payment';
//       case 'makeupscheduled':
//       case 'makeupcancelled':
//         return 'Make-up class';
//       case 'assessmentcreated':
//       case 'assignmentpublished':
//       case 'assignmentdeadline':
//       case 'assignmentsubmitted':
//       case 'assignmentreviewed':
//         return 'Assessment';
//       case 'resultpublished':
//       case 'assessmentfailed':
//       case 'markscorrected':
//         return 'Result';
//       case 'performancebelowthreshold':
//       case 'monthlyreportavailable':
//         return 'Progress';
//       default:
//         return 'Notification';
//     }
//   }

//   IconData _icon(String type) {
//     switch (type.toLowerCase()) {
//       case 'newtutorrequest':
//         return Icons.school_outlined;
//       case 'requestaccepted':
//       case 'paymentconfirmed':
//         return Icons.check_circle_outline_rounded;
//       case 'requestrejected':
//       case 'paymentrejected':
//         return Icons.highlight_off_rounded;
//       case 'classrescheduled':
//         return Icons.update_rounded;
//       case 'paymentrecorded':
//         return Icons.payments_outlined;
//       case 'upcomingclassreminder':
//         return Icons.event_outlined;
//       case 'makeupscheduled':
//         return Icons.event_repeat;
//       case 'makeupcancelled':
//         return Icons.event_busy_outlined;
//       case 'assessmentcreated':
//       case 'assignmentpublished':
//       case 'assignmentsubmitted':
//       case 'assignmentreviewed':
//         return Icons.assignment_outlined;
//       case 'assignmentdeadline':
//         return Icons.schedule;
//       case 'resultpublished':
//       case 'assessmentfailed':
//       case 'markscorrected':
//         return Icons.grading_outlined;
//       case 'performancebelowthreshold':
//       case 'monthlyreportavailable':
//         return Icons.insights;
//       default:
//         return Icons.notifications_none_rounded;
//     }
//   }

//   String _date(DateTime? value) {
//     if (value == null) return '';
//     final local = value.toLocal();
//     return '${local.day.toString().padLeft(2, '0')}/'
//         '${local.month.toString().padLeft(2, '0')}/${local.year} '
//         '${local.hour.toString().padLeft(2, '0')}:'
//         '${local.minute.toString().padLeft(2, '0')}';
//   }

//   @override
//   Widget build(BuildContext context) {
//     final hasUnread = _items.any((item) => !item.isRead);
//     return Scaffold(
//       backgroundColor: const Color(0xFFF7F9FC),
//       appBar: AppBar(
//         title: const Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Text('Notifications',
//                 style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
//             Text('Updates for your House of Tutor account',
//                 style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400)),
//           ],
//         ),
//         backgroundColor: Colors.white,
//         foregroundColor: const Color(0xFF172033),
//         elevation: 0,
//         actions: [
//           TextButton(
//             onPressed: hasUnread && !_markingAll ? _markAllRead : null,
//             child: _markingAll
//                 ? const SizedBox(
//                     width: 17,
//                     height: 17,
//                     child: CircularProgressIndicator(strokeWidth: 2),
//                   )
//                 : const Text('Mark all read'),
//           ),
//         ],
//       ),
//       body: RefreshIndicator(
//         color: _primary,
//         onRefresh: () => _load(pullRefresh: true),
//         child: ListView(
//           physics: const AlwaysScrollableScrollPhysics(),
//           padding: const EdgeInsets.all(14),
//           children: [
//             if (_loading)
//               const Padding(
//                 padding: EdgeInsets.symmetric(vertical: 42),
//                 child: Center(child: CircularProgressIndicator(color: _primary)),
//               )
//             else if (_error != null && _items.isEmpty)
//               _stateCard(
//                 icon: Icons.cloud_off_outlined,
//                 title: 'Could not load notifications',
//                 message: _error!,
//                 action: TextButton.icon(
//                   onPressed: () => _load(),
//                   icon: const Icon(Icons.refresh),
//                   label: const Text('Try again'),
//                 ),
//               )
//             else if (_items.isEmpty)
//               _stateCard(
//                 icon: Icons.notifications_none_rounded,
//                 title: 'You’re all caught up',
//                 message: 'New requests, class updates and payments will appear here.',
//               )
//             else ..._items.map(_notificationCard),
//           ],
//         ),
//       ),
//     );
//   }

//   Widget _stateCard({
//     required IconData icon,
//     required String title,
//     required String message,
//     Widget? action,
//   }) => Container(
//         margin: const EdgeInsets.only(top: 42),
//         padding: const EdgeInsets.all(25),
//         decoration: BoxDecoration(
//           color: Colors.white,
//           borderRadius: BorderRadius.circular(16),
//           border: Border.all(color: const Color(0xFFE2E8F0)),
//         ),
//         child: Column(
//           children: [
//             Icon(icon, size: 46, color: const Color(0xFF94A3B8)),
//             const SizedBox(height: 13),
//             Text(title,
//                 textAlign: TextAlign.center,
//                 style: const TextStyle(
//                     color: Color(0xFF243044),
//                     fontSize: 17,
//                     fontWeight: FontWeight.w800)),
//             const SizedBox(height: 7),
//             Text(message,
//                 textAlign: TextAlign.center,
//                 style: const TextStyle(
//                     color: Color(0xFF64748B), fontSize: 12, height: 1.5)),
//             if (action != null) ...[const SizedBox(height: 10), action],
//           ],
//         ),
//       );

//   Widget _notificationCard(InAppNotification item) {
//     final unread = !item.isRead;
//     final busy = _busyId == item.notificationId;
//     final date = _date(item.createdAt);
//     return Material(
//       color: Colors.transparent,
//       child: InkWell(
//         borderRadius: BorderRadius.circular(15),
//         onTap: busy ? null : () => _openItem(item),
//         child: Container(
//           margin: const EdgeInsets.only(bottom: 10),
//           padding: const EdgeInsets.all(14),
//           decoration: BoxDecoration(
//             color: unread ? const Color(0xFFFCFFFE) : Colors.white,
//             borderRadius: BorderRadius.circular(15),
//             border: Border.all(
//                 color: unread ? const Color(0xFFBFE7DE) : const Color(0xFFE9EEF4)),
//             boxShadow: const [
//               BoxShadow(
//                   color: Color(0x080F172A), blurRadius: 6, offset: Offset(0, 2)),
//             ],
//           ),
//           child: Row(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               Container(
//                 width: 42,
//                 height: 42,
//                 decoration: BoxDecoration(
//                   color: unread
//                       ? const Color(0xFFE2F5F0)
//                       : const Color(0xFFF0F4F7),
//                   borderRadius: BorderRadius.circular(13),
//                 ),
//                 child: Icon(_icon(item.notificationType),
//                     size: 21, color: _primary),
//               ),
//               const SizedBox(width: 12),
//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Row(
//                       children: [
//                         Expanded(
//                           child: Text(item.title,
//                               maxLines: 2,
//                               overflow: TextOverflow.ellipsis,
//                               style: const TextStyle(
//                                   color: Color(0xFF1F2937),
//                                   fontWeight: FontWeight.w700,
//                                   fontSize: 14)),
//                         ),
//                         if (unread)
//                           Container(
//                             width: 8,
//                             height: 8,
//                             margin: const EdgeInsets.only(left: 7),
//                             decoration: const BoxDecoration(
//                                 color: _primary, shape: BoxShape.circle),
//                           ),
//                       ],
//                     ),
//                     const SizedBox(height: 4),
//                     Text(item.message,
//                         style: const TextStyle(
//                             color: Color(0xFF526071), fontSize: 12, height: 1.5)),
//                     const SizedBox(height: 9),
//                     Row(
//                       children: [
//                         Text(_category(item.notificationType),
//                             style: const TextStyle(
//                                 color: _primary,
//                                 fontWeight: FontWeight.w700,
//                                 fontSize: 10)),
//                         const Spacer(),
//                         if (date.isNotEmpty)
//                           Flexible(
//                             child: Text(date,
//                                 maxLines: 1,
//                                 overflow: TextOverflow.ellipsis,
//                                 textAlign: TextAlign.right,
//                                 style: const TextStyle(
//                                     color: Color(0xFF8792A1), fontSize: 10)),
//                           ),
//                       ],
//                     ),
//                   ],
//                 ),
//               ),
//               const SizedBox(width: 4),
//               busy
//                   ? const Padding(
//                       padding: EdgeInsets.only(top: 10),
//                       child: SizedBox(
//                           width: 18,
//                           height: 18,
//                           child: CircularProgressIndicator(strokeWidth: 2)),
//                     )
//                   : const Padding(
//                       padding: EdgeInsets.only(top: 10),
//                       child: Icon(Icons.chevron_right_rounded,
//                           size: 20, color: Color(0xFF94A3B8)),
//                     ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }
// }































































// // import 'package:flutter/material.dart';
// // import 'package:house_of_tutor/ParentChildFee.dart';
// // import 'package:house_of_tutor/StudentAllClasses.dart';
// // import 'package:house_of_tutor/StudentMyFee.dart';
// // import 'package:house_of_tutor/TutorAllClasses.dart';
// // import 'package:house_of_tutor/TutorPayment.dart';
// // import 'package:house_of_tutor/TutorStudentRequest.dart';
// // import 'package:house_of_tutor/services/auth_store.dart';
// // import 'package:house_of_tutor/services/in_app_notification_service.dart';

// // class NotificationScreen extends StatefulWidget {
// //   const NotificationScreen({super.key});

// //   @override
// //   State<NotificationScreen> createState() => _NotificationScreenState();
// // }

// // class _NotificationScreenState extends State<NotificationScreen>
// //     with WidgetsBindingObserver {
// //   static const Color _primary = Color(0xFF1E8E7E);

// //   List<InAppNotification> _items = [];
// //   bool _loading = true;
// //   bool _refreshing = false;
// //   bool _markingAll = false;
// //   int? _busyId;
// //   String? _error;
// //   String _role = '';

// //   @override
// //   void initState() {
// //     super.initState();
// //     WidgetsBinding.instance.addObserver(this);
// //     _initialize();
// //   }

// //   Future<void> _initialize() async {
// //     await AuthStore.instance.hydrate();
// //     if (!mounted) return;
// //     setState(() => _role = AuthStore.instance.role ?? '');
// //     await _load();
// //   }

// //   @override
// //   void didChangeAppLifecycleState(AppLifecycleState state) {
// //     if (state == AppLifecycleState.resumed) _load(pullRefresh: true);
// //   }

// //   @override
// //   void dispose() {
// //     WidgetsBinding.instance.removeObserver(this);
// //     super.dispose();
// //   }

// //   Future<void> _load({bool pullRefresh = false}) async {
// //     if (!mounted) return;
// //     setState(() {
// //       if (pullRefresh) {
// //         _refreshing = true;
// //       } else {
// //         _loading = true;
// //       }
// //       _error = null;
// //     });
// //     try {
// //       final items = await InAppNotificationService.fetchMine();
// //       if (!mounted) return;
// //       setState(() {
// //         _items = items;
// //         _loading = false;
// //         _refreshing = false;
// //       });
// //       await NotificationCountStore.refresh();
// //     } catch (error) {
// //       if (!mounted) return;
// //       setState(() {
// //         _loading = false;
// //         _refreshing = false;
// //         _error = error.toString().replaceFirst('Exception: ', '');
// //       });
// //     }
// //   }

// //   Future<void> _markAllRead() async {
// //     if (_markingAll || !_items.any((item) => !item.isRead)) return;
// //     setState(() => _markingAll = true);
// //     try {
// //       await InAppNotificationService.markAllRead();
// //       final now = DateTime.now();
// //       if (!mounted) return;
// //       setState(() {
// //         _items = _items.map((item) => item.copyWith(isRead: true, readAt: now)).toList();
// //         _markingAll = false;
// //       });
// //       NotificationCountStore.clear();
// //       _message('All notifications marked as read.');
// //     } catch (error) {
// //       if (!mounted) return;
// //       setState(() => _markingAll = false);
// //       _message(error.toString().replaceFirst('Exception: ', ''), error: true);
// //     }
// //   }

// //   Future<void> _openItem(InAppNotification item) async {
// //     if (_busyId != null) return;
// //     setState(() => _busyId = item.notificationId);
// //     try {
// //       if (!item.isRead) {
// //         await InAppNotificationService.markRead(item.notificationId);
// //         if (!mounted) return;
// //         setState(() {
// //           _items = _items
// //               .map((row) => row.notificationId == item.notificationId
// //                   ? row.copyWith(isRead: true, readAt: DateTime.now())
// //                   : row)
// //               .toList();
// //         });
// //         await NotificationCountStore.refresh();
// //       }

// //       final Widget? destination = _destinationFor(item);
// //       if (destination != null && mounted) {
// //         await Navigator.of(context).push<void>(
// //           MaterialPageRoute(builder: (_) => destination),
// //         );
// //         await NotificationCountStore.refresh();
// //       }
// //     } catch (error) {
// //       if (mounted) {
// //         _message(error.toString().replaceFirst('Exception: ', ''), error: true);
// //       }
// //     } finally {
// //       if (mounted) setState(() => _busyId = null);
// //     }
// //   }

// //   Widget? _destinationFor(InAppNotification item) {
// //     final role = _role.toLowerCase();
// //     final route = (item.actionRoute ?? '').toLowerCase();
// //     final type = item.notificationType.toLowerCase();

// //     if (route == 'tutorstudentrequest' && role == 'tutor') {
// //       return const TutorStudentRequest();
// //     }
// //     if (route == 'studentallclasses' && role == 'student') {
// //       return const StudentAllClasses();
// //     }
// //     if (route == 'tutorallclasses' && role == 'tutor') {
// //       return const TutorAllClasses();
// //     }
// //     if ((route == 'paymentScreen'.toLowerCase() || route == 'tutorpayment') &&
// //         role == 'tutor') {
// //       return const TutorPayment();
// //     }
// //     if (route == 'studentfee' && role == 'student') {
// //       return const StudentMyFee();
// //     }
// //     if (route == 'parentchildfee' && role == 'parent') {
// //       return const ParentChildFee();
// //     }

// //     // Fallback routing for older notification rows without an ActionRoute.
// //     if (type == 'newtutorrequest' && role == 'tutor') {
// //       return const TutorStudentRequest();
// //     }
// //     if ((type == 'requestaccepted' || type == 'requestrejected' ||
// //             type == 'classrescheduled') &&
// //         role == 'student') {
// //       return const StudentAllClasses();
// //     }
// //     if (type == 'classrescheduled' && role == 'tutor') {
// //       return const TutorAllClasses();
// //     }
// //     if (type.startsWith('payment') && role == 'tutor') {
// //       return const TutorPayment();
// //     }
// //     if (type.startsWith('payment') && role == 'student') {
// //       return const StudentMyFee();
// //     }
// //     if (type.startsWith('payment') && role == 'parent') {
// //       return const ParentChildFee();
// //     }
// //     return null;
// //   }

// //   void _message(String text, {bool error = false}) {
// //     ScaffoldMessenger.of(context)
// //       ..hideCurrentSnackBar()
// //       ..showSnackBar(
// //         SnackBar(
// //           content: Text(text),
// //           backgroundColor: error ? const Color(0xFFB91C1C) : _primary,
// //           behavior: SnackBarBehavior.floating,
// //         ),
// //       );
// //   }

// //   String _category(String type) {
// //     switch (type.toLowerCase()) {
// //       case 'newtutorrequest':
// //         return 'Tutor request';
// //       case 'requestaccepted':
// //       case 'requestrejected':
// //         return 'Class request';
// //       case 'upcomingclassreminder':
// //       case 'classrescheduled':
// //         return 'Class update';
// //       case 'paymentrecorded':
// //       case 'paymentconfirmed':
// //       case 'paymentrejected':
// //         return 'Payment';
// //       default:
// //         return 'Notification';
// //     }
// //   }

// //   IconData _icon(String type) {
// //     switch (type.toLowerCase()) {
// //       case 'newtutorrequest':
// //         return Icons.school_outlined;
// //       case 'requestaccepted':
// //       case 'paymentconfirmed':
// //         return Icons.check_circle_outline_rounded;
// //       case 'requestrejected':
// //       case 'paymentrejected':
// //         return Icons.highlight_off_rounded;
// //       case 'classrescheduled':
// //         return Icons.update_rounded;
// //       case 'paymentrecorded':
// //         return Icons.payments_outlined;
// //       case 'upcomingclassreminder':
// //         return Icons.event_outlined;
// //       default:
// //         return Icons.notifications_none_rounded;
// //     }
// //   }

// //   String _date(DateTime? value) {
// //     if (value == null) return '';
// //     final local = value.toLocal();
// //     return '${local.day.toString().padLeft(2, '0')}/'
// //         '${local.month.toString().padLeft(2, '0')}/${local.year} '
// //         '${local.hour.toString().padLeft(2, '0')}:'
// //         '${local.minute.toString().padLeft(2, '0')}';
// //   }

// //   @override
// //   Widget build(BuildContext context) {
// //     final hasUnread = _items.any((item) => !item.isRead);
// //     return Scaffold(
// //       backgroundColor: const Color(0xFFF7F9FC),
// //       appBar: AppBar(
// //         title: const Column(
// //           crossAxisAlignment: CrossAxisAlignment.start,
// //           children: [
// //             Text('Notifications',
// //                 style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
// //             Text('Updates for your House of Tutor account',
// //                 style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400)),
// //           ],
// //         ),
// //         backgroundColor: Colors.white,
// //         foregroundColor: const Color(0xFF172033),
// //         elevation: 0,
// //         actions: [
// //           TextButton(
// //             onPressed: hasUnread && !_markingAll ? _markAllRead : null,
// //             child: _markingAll
// //                 ? const SizedBox(
// //                     width: 17,
// //                     height: 17,
// //                     child: CircularProgressIndicator(strokeWidth: 2),
// //                   )
// //                 : const Text('Mark all read'),
// //           ),
// //         ],
// //       ),
// //       body: RefreshIndicator(
// //         color: _primary,
// //         onRefresh: () => _load(pullRefresh: true),
// //         child: ListView(
// //           physics: const AlwaysScrollableScrollPhysics(),
// //           padding: const EdgeInsets.all(14),
// //           children: [
// //             if (_loading)
// //               const Padding(
// //                 padding: EdgeInsets.symmetric(vertical: 42),
// //                 child: Center(child: CircularProgressIndicator(color: _primary)),
// //               )
// //             else if (_error != null && _items.isEmpty)
// //               _stateCard(
// //                 icon: Icons.cloud_off_outlined,
// //                 title: 'Could not load notifications',
// //                 message: _error!,
// //                 action: TextButton.icon(
// //                   onPressed: () => _load(),
// //                   icon: const Icon(Icons.refresh),
// //                   label: const Text('Try again'),
// //                 ),
// //               )
// //             else if (_items.isEmpty)
// //               _stateCard(
// //                 icon: Icons.notifications_none_rounded,
// //                 title: 'You’re all caught up',
// //                 message: 'New requests, class updates and payments will appear here.',
// //               )
// //             else ..._items.map(_notificationCard),
// //           ],
// //         ),
// //       ),
// //     );
// //   }

// //   Widget _stateCard({
// //     required IconData icon,
// //     required String title,
// //     required String message,
// //     Widget? action,
// //   }) => Container(
// //         margin: const EdgeInsets.only(top: 42),
// //         padding: const EdgeInsets.all(25),
// //         decoration: BoxDecoration(
// //           color: Colors.white,
// //           borderRadius: BorderRadius.circular(16),
// //           border: Border.all(color: const Color(0xFFE2E8F0)),
// //         ),
// //         child: Column(
// //           children: [
// //             Icon(icon, size: 46, color: const Color(0xFF94A3B8)),
// //             const SizedBox(height: 13),
// //             Text(title,
// //                 textAlign: TextAlign.center,
// //                 style: const TextStyle(
// //                     color: Color(0xFF243044),
// //                     fontSize: 17,
// //                     fontWeight: FontWeight.w800)),
// //             const SizedBox(height: 7),
// //             Text(message,
// //                 textAlign: TextAlign.center,
// //                 style: const TextStyle(
// //                     color: Color(0xFF64748B), fontSize: 12, height: 1.5)),
// //             if (action != null) ...[const SizedBox(height: 10), action],
// //           ],
// //         ),
// //       );

// //   Widget _notificationCard(InAppNotification item) {
// //     final unread = !item.isRead;
// //     final busy = _busyId == item.notificationId;
// //     final date = _date(item.createdAt);
// //     return Material(
// //       color: Colors.transparent,
// //       child: InkWell(
// //         borderRadius: BorderRadius.circular(15),
// //         onTap: busy ? null : () => _openItem(item),
// //         child: Container(
// //           margin: const EdgeInsets.only(bottom: 10),
// //           padding: const EdgeInsets.all(14),
// //           decoration: BoxDecoration(
// //             color: unread ? const Color(0xFFFCFFFE) : Colors.white,
// //             borderRadius: BorderRadius.circular(15),
// //             border: Border.all(
// //                 color: unread ? const Color(0xFFBFE7DE) : const Color(0xFFE9EEF4)),
// //             boxShadow: const [
// //               BoxShadow(
// //                   color: Color(0x080F172A), blurRadius: 6, offset: Offset(0, 2)),
// //             ],
// //           ),
// //           child: Row(
// //             crossAxisAlignment: CrossAxisAlignment.start,
// //             children: [
// //               Container(
// //                 width: 42,
// //                 height: 42,
// //                 decoration: BoxDecoration(
// //                   color: unread
// //                       ? const Color(0xFFE2F5F0)
// //                       : const Color(0xFFF0F4F7),
// //                   borderRadius: BorderRadius.circular(13),
// //                 ),
// //                 child: Icon(_icon(item.notificationType),
// //                     size: 21, color: _primary),
// //               ),
// //               const SizedBox(width: 12),
// //               Expanded(
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Row(
// //                       children: [
// //                         Expanded(
// //                           child: Text(item.title,
// //                               maxLines: 2,
// //                               overflow: TextOverflow.ellipsis,
// //                               style: const TextStyle(
// //                                   color: Color(0xFF1F2937),
// //                                   fontWeight: FontWeight.w700,
// //                                   fontSize: 14)),
// //                         ),
// //                         if (unread)
// //                           Container(
// //                             width: 8,
// //                             height: 8,
// //                             margin: const EdgeInsets.only(left: 7),
// //                             decoration: const BoxDecoration(
// //                                 color: _primary, shape: BoxShape.circle),
// //                           ),
// //                       ],
// //                     ),
// //                     const SizedBox(height: 4),
// //                     Text(item.message,
// //                         style: const TextStyle(
// //                             color: Color(0xFF526071), fontSize: 12, height: 1.5)),
// //                     const SizedBox(height: 9),
// //                     Row(
// //                       children: [
// //                         Text(_category(item.notificationType),
// //                             style: const TextStyle(
// //                                 color: _primary,
// //                                 fontWeight: FontWeight.w700,
// //                                 fontSize: 10)),
// //                         const Spacer(),
// //                         if (date.isNotEmpty)
// //                           Flexible(
// //                             child: Text(date,
// //                                 maxLines: 1,
// //                                 overflow: TextOverflow.ellipsis,
// //                                 textAlign: TextAlign.right,
// //                                 style: const TextStyle(
// //                                     color: Color(0xFF8792A1), fontSize: 10)),
// //                           ),
// //                       ],
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //               const SizedBox(width: 4),
// //               busy
// //                   ? const Padding(
// //                       padding: EdgeInsets.only(top: 10),
// //                       child: SizedBox(
// //                           width: 18,
// //                           height: 18,
// //                           child: CircularProgressIndicator(strokeWidth: 2)),
// //                     )
// //                   : const Padding(
// //                       padding: EdgeInsets.only(top: 10),
// //                       child: Icon(Icons.chevron_right_rounded,
// //                           size: 20, color: Color(0xFF94A3B8)),
// //                     ),
// //             ],
// //           ),
// //         ),
// //       ),
// //     );
// //   }
// // }

































// // import 'package:flutter/material.dart';
// // import 'package:house_of_tutor/MakeupClassDetail.dart';
// // import 'package:house_of_tutor/ParentChildFee.dart';
// // import 'package:house_of_tutor/StudentAllClasses.dart';
// // import 'package:house_of_tutor/StudentMyFee.dart';
// // import 'package:house_of_tutor/TutorAllClasses.dart';
// // import 'package:house_of_tutor/TutorEarningsDashboard.dart';
// // import 'package:house_of_tutor/TutorPayment.dart';
// // import 'package:house_of_tutor/TutorStudentRequest.dart';
// // import 'package:house_of_tutor/services/attendance_service.dart';
// // import 'package:house_of_tutor/services/auth_store.dart';
// // import 'package:house_of_tutor/services/in_app_notification_service.dart';

// // class NotificationScreen extends StatefulWidget {
// //   const NotificationScreen({super.key});

// //   @override
// //   State<NotificationScreen> createState() => _NotificationScreenState();
// // }

// // class _NotificationScreenState extends State<NotificationScreen>
// //     with WidgetsBindingObserver {
// //   static const Color _primary = Color(0xFF1E8E7E);

// //   List<InAppNotification> _items = [];
// //   bool _loading = true;
// //   bool _refreshing = false;
// //   bool _markingAll = false;
// //   int? _busyId;
// //   String? _error;
// //   String _role = '';

// //   @override
// //   void initState() {
// //     super.initState();
// //     WidgetsBinding.instance.addObserver(this);
// //     _initialize();
// //   }

// //   Future<void> _initialize() async {
// //     await AuthStore.instance.hydrate();
// //     if (!mounted) return;
// //     setState(() => _role = AuthStore.instance.role ?? '');
// //     await _load();
// //   }

// //   @override
// //   void didChangeAppLifecycleState(AppLifecycleState state) {
// //     if (state == AppLifecycleState.resumed) _load(pullRefresh: true);
// //   }

// //   @override
// //   void dispose() {
// //     WidgetsBinding.instance.removeObserver(this);
// //     super.dispose();
// //   }

// //   Future<void> _load({bool pullRefresh = false}) async {
// //     if (!mounted) return;
// //     setState(() {
// //       if (pullRefresh) {
// //         _refreshing = true;
// //       } else {
// //         _loading = true;
// //       }
// //       _error = null;
// //     });
// //     try {
// //       final items = await InAppNotificationService.fetchMine();
// //       if (!mounted) return;
// //       setState(() {
// //         _items = items;
// //         _loading = false;
// //         _refreshing = false;
// //       });
// //       await NotificationCountStore.refresh();
// //     } catch (error) {
// //       if (!mounted) return;
// //       setState(() {
// //         _loading = false;
// //         _refreshing = false;
// //         _error = error.toString().replaceFirst('Exception: ', '');
// //       });
// //     }
// //   }

// //   Future<void> _markAllRead() async {
// //     if (_markingAll || !_items.any((item) => !item.isRead)) return;
// //     setState(() => _markingAll = true);
// //     try {
// //       await InAppNotificationService.markAllRead();
// //       final now = DateTime.now();
// //       if (!mounted) return;
// //       setState(() {
// //         _items = _items.map((item) => item.copyWith(isRead: true, readAt: now)).toList();
// //         _markingAll = false;
// //       });
// //       NotificationCountStore.clear();
// //       _message('All notifications marked as read.');
// //     } catch (error) {
// //       if (!mounted) return;
// //       setState(() => _markingAll = false);
// //       _message(error.toString().replaceFirst('Exception: ', ''), error: true);
// //     }
// //   }

// //   Future<void> _openItem(InAppNotification item) async {
// //     if (_busyId != null) return;
// //     setState(() => _busyId = item.notificationId);
// //     try {
// //       if (!item.isRead) {
// //         await InAppNotificationService.markRead(item.notificationId);
// //         if (!mounted) return;
// //         setState(() {
// //           _items = _items
// //               .map((row) => row.notificationId == item.notificationId
// //                   ? row.copyWith(isRead: true, readAt: DateTime.now())
// //                   : row)
// //               .toList();
// //         });
// //         await NotificationCountStore.refresh();
// //       }

// //       final Widget? destination = _destinationFor(item);
// //       if (destination != null && mounted) {
// //         await Navigator.of(context).push<void>(
// //           MaterialPageRoute(builder: (_) => destination),
// //         );
// //         await NotificationCountStore.refresh();
// //       }
// //     } catch (error) {
// //       if (mounted) {
// //         _message(error.toString().replaceFirst('Exception: ', ''), error: true);
// //       }
// //     } finally {
// //       if (mounted) setState(() => _busyId = null);
// //     }
// //   }

// //   Widget? _destinationFor(InAppNotification item) {
// //     final role = _role.toLowerCase();
// //     final route = (item.actionRoute ?? '').toLowerCase();
// //     final type = item.notificationType.toLowerCase();

// //     if (route == 'tutorstudentrequest' && role == 'tutor') {
// //       return const TutorStudentRequest();
// //     }
// //     if (route == 'studentallclasses' && role == 'student') {
// //       return const StudentAllClasses();
// //     }
// //     if (route == 'tutorallclasses' && role == 'tutor') {
// //       return const TutorAllClasses();
// //     }
// //     if (route == 'tutorearnings' && role == 'tutor') {
// //       return const TutorEarningsDashboard();
// //     }
// //     if ((route == 'paymentScreen'.toLowerCase() || route == 'tutorpayment') &&
// //         role == 'tutor') {
// //       return const TutorPayment();
// //     }
// //     if (route == 'studentfee' && role == 'student') {
// //       return const StudentMyFee();
// //     }
// //     if (route == 'parentchildfee' && role == 'parent') {
// //       return const ParentChildFee();
// //     }

// //     // Make-up class scheduled / cancelled.
// //     final makeupClassId = item.actionId;
// //     if (route == 'makeupdetail' && makeupClassId != null) {
// //       for (final viewer in AttendanceRole.values) {
// //         if (viewer.name == role) {
// //           return MakeupClassDetail(makeupClassId: makeupClassId, role: viewer);
// //         }
// //       }
// //     }

// //     // Fallback routing for older notification rows without an ActionRoute.
// //     if (type == 'newtutorrequest' && role == 'tutor') {
// //       return const TutorStudentRequest();
// //     }
// //     if ((type == 'requestaccepted' || type == 'requestrejected' ||
// //             type == 'classrescheduled') &&
// //         role == 'student') {
// //       return const StudentAllClasses();
// //     }
// //     if (type == 'classrescheduled' && role == 'tutor') {
// //       return const TutorAllClasses();
// //     }
// //     if (type.startsWith('payment') && role == 'tutor') {
// //       return const TutorPayment();
// //     }
// //     if (type.startsWith('payment') && role == 'student') {
// //       return const StudentMyFee();
// //     }
// //     if (type.startsWith('payment') && role == 'parent') {
// //       return const ParentChildFee();
// //     }
// //     return null;
// //   }

// //   void _message(String text, {bool error = false}) {
// //     ScaffoldMessenger.of(context)
// //       ..hideCurrentSnackBar()
// //       ..showSnackBar(
// //         SnackBar(
// //           content: Text(text),
// //           backgroundColor: error ? const Color(0xFFB91C1C) : _primary,
// //           behavior: SnackBarBehavior.floating,
// //         ),
// //       );
// //   }

// //   String _category(String type) {
// //     switch (type.toLowerCase()) {
// //       case 'newtutorrequest':
// //         return 'Tutor request';
// //       case 'requestaccepted':
// //       case 'requestrejected':
// //         return 'Class request';
// //       case 'upcomingclassreminder':
// //       case 'classrescheduled':
// //         return 'Class update';
// //       case 'paymentrecorded':
// //       case 'paymentconfirmed':
// //       case 'paymentrejected':
// //         return 'Payment';
// //       case 'makeupscheduled':
// //       case 'makeupcancelled':
// //         return 'Make-up class';
// //       default:
// //         return 'Notification';
// //     }
// //   }

// //   IconData _icon(String type) {
// //     switch (type.toLowerCase()) {
// //       case 'newtutorrequest':
// //         return Icons.school_outlined;
// //       case 'requestaccepted':
// //       case 'paymentconfirmed':
// //         return Icons.check_circle_outline_rounded;
// //       case 'requestrejected':
// //       case 'paymentrejected':
// //         return Icons.highlight_off_rounded;
// //       case 'classrescheduled':
// //         return Icons.update_rounded;
// //       case 'paymentrecorded':
// //         return Icons.payments_outlined;
// //       case 'upcomingclassreminder':
// //         return Icons.event_outlined;
// //       case 'makeupscheduled':
// //         return Icons.event_repeat;
// //       case 'makeupcancelled':
// //         return Icons.event_busy_outlined;
// //       default:
// //         return Icons.notifications_none_rounded;
// //     }
// //   }

// //   String _date(DateTime? value) {
// //     if (value == null) return '';
// //     final local = value.toLocal();
// //     return '${local.day.toString().padLeft(2, '0')}/'
// //         '${local.month.toString().padLeft(2, '0')}/${local.year} '
// //         '${local.hour.toString().padLeft(2, '0')}:'
// //         '${local.minute.toString().padLeft(2, '0')}';
// //   }

// //   @override
// //   Widget build(BuildContext context) {
// //     final hasUnread = _items.any((item) => !item.isRead);
// //     return Scaffold(
// //       backgroundColor: const Color(0xFFF7F9FC),
// //       appBar: AppBar(
// //         title: const Column(
// //           crossAxisAlignment: CrossAxisAlignment.start,
// //           children: [
// //             Text('Notifications',
// //                 style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
// //             Text('Updates for your House of Tutor account',
// //                 style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400)),
// //           ],
// //         ),
// //         backgroundColor: Colors.white,
// //         foregroundColor: const Color(0xFF172033),
// //         elevation: 0,
// //         actions: [
// //           TextButton(
// //             onPressed: hasUnread && !_markingAll ? _markAllRead : null,
// //             child: _markingAll
// //                 ? const SizedBox(
// //                     width: 17,
// //                     height: 17,
// //                     child: CircularProgressIndicator(strokeWidth: 2),
// //                   )
// //                 : const Text('Mark all read'),
// //           ),
// //         ],
// //       ),
// //       body: RefreshIndicator(
// //         color: _primary,
// //         onRefresh: () => _load(pullRefresh: true),
// //         child: ListView(
// //           physics: const AlwaysScrollableScrollPhysics(),
// //           padding: const EdgeInsets.all(14),
// //           children: [
// //             if (_loading)
// //               const Padding(
// //                 padding: EdgeInsets.symmetric(vertical: 42),
// //                 child: Center(child: CircularProgressIndicator(color: _primary)),
// //               )
// //             else if (_error != null && _items.isEmpty)
// //               _stateCard(
// //                 icon: Icons.cloud_off_outlined,
// //                 title: 'Could not load notifications',
// //                 message: _error!,
// //                 action: TextButton.icon(
// //                   onPressed: () => _load(),
// //                   icon: const Icon(Icons.refresh),
// //                   label: const Text('Try again'),
// //                 ),
// //               )
// //             else if (_items.isEmpty)
// //               _stateCard(
// //                 icon: Icons.notifications_none_rounded,
// //                 title: 'You’re all caught up',
// //                 message: 'New requests, class updates and payments will appear here.',
// //               )
// //             else ..._items.map(_notificationCard),
// //           ],
// //         ),
// //       ),
// //     );
// //   }

// //   Widget _stateCard({
// //     required IconData icon,
// //     required String title,
// //     required String message,
// //     Widget? action,
// //   }) => Container(
// //         margin: const EdgeInsets.only(top: 42),
// //         padding: const EdgeInsets.all(25),
// //         decoration: BoxDecoration(
// //           color: Colors.white,
// //           borderRadius: BorderRadius.circular(16),
// //           border: Border.all(color: const Color(0xFFE2E8F0)),
// //         ),
// //         child: Column(
// //           children: [
// //             Icon(icon, size: 46, color: const Color(0xFF94A3B8)),
// //             const SizedBox(height: 13),
// //             Text(title,
// //                 textAlign: TextAlign.center,
// //                 style: const TextStyle(
// //                     color: Color(0xFF243044),
// //                     fontSize: 17,
// //                     fontWeight: FontWeight.w800)),
// //             const SizedBox(height: 7),
// //             Text(message,
// //                 textAlign: TextAlign.center,
// //                 style: const TextStyle(
// //                     color: Color(0xFF64748B), fontSize: 12, height: 1.5)),
// //             if (action != null) ...[const SizedBox(height: 10), action],
// //           ],
// //         ),
// //       );

// //   Widget _notificationCard(InAppNotification item) {
// //     final unread = !item.isRead;
// //     final busy = _busyId == item.notificationId;
// //     final date = _date(item.createdAt);
// //     return Material(
// //       color: Colors.transparent,
// //       child: InkWell(
// //         borderRadius: BorderRadius.circular(15),
// //         onTap: busy ? null : () => _openItem(item),
// //         child: Container(
// //           margin: const EdgeInsets.only(bottom: 10),
// //           padding: const EdgeInsets.all(14),
// //           decoration: BoxDecoration(
// //             color: unread ? const Color(0xFFFCFFFE) : Colors.white,
// //             borderRadius: BorderRadius.circular(15),
// //             border: Border.all(
// //                 color: unread ? const Color(0xFFBFE7DE) : const Color(0xFFE9EEF4)),
// //             boxShadow: const [
// //               BoxShadow(
// //                   color: Color(0x080F172A), blurRadius: 6, offset: Offset(0, 2)),
// //             ],
// //           ),
// //           child: Row(
// //             crossAxisAlignment: CrossAxisAlignment.start,
// //             children: [
// //               Container(
// //                 width: 42,
// //                 height: 42,
// //                 decoration: BoxDecoration(
// //                   color: unread
// //                       ? const Color(0xFFE2F5F0)
// //                       : const Color(0xFFF0F4F7),
// //                   borderRadius: BorderRadius.circular(13),
// //                 ),
// //                 child: Icon(_icon(item.notificationType),
// //                     size: 21, color: _primary),
// //               ),
// //               const SizedBox(width: 12),
// //               Expanded(
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Row(
// //                       children: [
// //                         Expanded(
// //                           child: Text(item.title,
// //                               maxLines: 2,
// //                               overflow: TextOverflow.ellipsis,
// //                               style: const TextStyle(
// //                                   color: Color(0xFF1F2937),
// //                                   fontWeight: FontWeight.w700,
// //                                   fontSize: 14)),
// //                         ),
// //                         if (unread)
// //                           Container(
// //                             width: 8,
// //                             height: 8,
// //                             margin: const EdgeInsets.only(left: 7),
// //                             decoration: const BoxDecoration(
// //                                 color: _primary, shape: BoxShape.circle),
// //                           ),
// //                       ],
// //                     ),
// //                     const SizedBox(height: 4),
// //                     Text(item.message,
// //                         style: const TextStyle(
// //                             color: Color(0xFF526071), fontSize: 12, height: 1.5)),
// //                     const SizedBox(height: 9),
// //                     Row(
// //                       children: [
// //                         Text(_category(item.notificationType),
// //                             style: const TextStyle(
// //                                 color: _primary,
// //                                 fontWeight: FontWeight.w700,
// //                                 fontSize: 10)),
// //                         const Spacer(),
// //                         if (date.isNotEmpty)
// //                           Flexible(
// //                             child: Text(date,
// //                                 maxLines: 1,
// //                                 overflow: TextOverflow.ellipsis,
// //                                 textAlign: TextAlign.right,
// //                                 style: const TextStyle(
// //                                     color: Color(0xFF8792A1), fontSize: 10)),
// //                           ),
// //                       ],
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //               const SizedBox(width: 4),
// //               busy
// //                   ? const Padding(
// //                       padding: EdgeInsets.only(top: 10),
// //                       child: SizedBox(
// //                           width: 18,
// //                           height: 18,
// //                           child: CircularProgressIndicator(strokeWidth: 2)),
// //                     )
// //                   : const Padding(
// //                       padding: EdgeInsets.only(top: 10),
// //                       child: Icon(Icons.chevron_right_rounded,
// //                           size: 20, color: Color(0xFF94A3B8)),
// //                     ),
// //             ],
// //           ),
// //         ),
// //       ),
// //     );
// //   }
// // }































































// // // import 'package:flutter/material.dart';
// // // import 'package:house_of_tutor/ParentChildFee.dart';
// // // import 'package:house_of_tutor/StudentAllClasses.dart';
// // // import 'package:house_of_tutor/StudentMyFee.dart';
// // // import 'package:house_of_tutor/TutorAllClasses.dart';
// // // import 'package:house_of_tutor/TutorPayment.dart';
// // // import 'package:house_of_tutor/TutorStudentRequest.dart';
// // // import 'package:house_of_tutor/services/auth_store.dart';
// // // import 'package:house_of_tutor/services/in_app_notification_service.dart';

// // // class NotificationScreen extends StatefulWidget {
// // //   const NotificationScreen({super.key});

// // //   @override
// // //   State<NotificationScreen> createState() => _NotificationScreenState();
// // // }

// // // class _NotificationScreenState extends State<NotificationScreen>
// // //     with WidgetsBindingObserver {
// // //   static const Color _primary = Color(0xFF1E8E7E);

// // //   List<InAppNotification> _items = [];
// // //   bool _loading = true;
// // //   bool _refreshing = false;
// // //   bool _markingAll = false;
// // //   int? _busyId;
// // //   String? _error;
// // //   String _role = '';

// // //   @override
// // //   void initState() {
// // //     super.initState();
// // //     WidgetsBinding.instance.addObserver(this);
// // //     _initialize();
// // //   }

// // //   Future<void> _initialize() async {
// // //     await AuthStore.instance.hydrate();
// // //     if (!mounted) return;
// // //     setState(() => _role = AuthStore.instance.role ?? '');
// // //     await _load();
// // //   }

// // //   @override
// // //   void didChangeAppLifecycleState(AppLifecycleState state) {
// // //     if (state == AppLifecycleState.resumed) _load(pullRefresh: true);
// // //   }

// // //   @override
// // //   void dispose() {
// // //     WidgetsBinding.instance.removeObserver(this);
// // //     super.dispose();
// // //   }

// // //   Future<void> _load({bool pullRefresh = false}) async {
// // //     if (!mounted) return;
// // //     setState(() {
// // //       if (pullRefresh) {
// // //         _refreshing = true;
// // //       } else {
// // //         _loading = true;
// // //       }
// // //       _error = null;
// // //     });
// // //     try {
// // //       final items = await InAppNotificationService.fetchMine();
// // //       if (!mounted) return;
// // //       setState(() {
// // //         _items = items;
// // //         _loading = false;
// // //         _refreshing = false;
// // //       });
// // //       await NotificationCountStore.refresh();
// // //     } catch (error) {
// // //       if (!mounted) return;
// // //       setState(() {
// // //         _loading = false;
// // //         _refreshing = false;
// // //         _error = error.toString().replaceFirst('Exception: ', '');
// // //       });
// // //     }
// // //   }

// // //   Future<void> _markAllRead() async {
// // //     if (_markingAll || !_items.any((item) => !item.isRead)) return;
// // //     setState(() => _markingAll = true);
// // //     try {
// // //       await InAppNotificationService.markAllRead();
// // //       final now = DateTime.now();
// // //       if (!mounted) return;
// // //       setState(() {
// // //         _items = _items.map((item) => item.copyWith(isRead: true, readAt: now)).toList();
// // //         _markingAll = false;
// // //       });
// // //       NotificationCountStore.clear();
// // //       _message('All notifications marked as read.');
// // //     } catch (error) {
// // //       if (!mounted) return;
// // //       setState(() => _markingAll = false);
// // //       _message(error.toString().replaceFirst('Exception: ', ''), error: true);
// // //     }
// // //   }

// // //   Future<void> _openItem(InAppNotification item) async {
// // //     if (_busyId != null) return;
// // //     setState(() => _busyId = item.notificationId);
// // //     try {
// // //       if (!item.isRead) {
// // //         await InAppNotificationService.markRead(item.notificationId);
// // //         if (!mounted) return;
// // //         setState(() {
// // //           _items = _items
// // //               .map((row) => row.notificationId == item.notificationId
// // //                   ? row.copyWith(isRead: true, readAt: DateTime.now())
// // //                   : row)
// // //               .toList();
// // //         });
// // //         await NotificationCountStore.refresh();
// // //       }

// // //       final Widget? destination = _destinationFor(item);
// // //       if (destination != null && mounted) {
// // //         await Navigator.of(context).push<void>(
// // //           MaterialPageRoute(builder: (_) => destination),
// // //         );
// // //         await NotificationCountStore.refresh();
// // //       }
// // //     } catch (error) {
// // //       if (mounted) {
// // //         _message(error.toString().replaceFirst('Exception: ', ''), error: true);
// // //       }
// // //     } finally {
// // //       if (mounted) setState(() => _busyId = null);
// // //     }
// // //   }

// // //   Widget? _destinationFor(InAppNotification item) {
// // //     final role = _role.toLowerCase();
// // //     final route = (item.actionRoute ?? '').toLowerCase();
// // //     final type = item.notificationType.toLowerCase();

// // //     if (route == 'tutorstudentrequest' && role == 'tutor') {
// // //       return const TutorStudentRequest();
// // //     }
// // //     if (route == 'studentallclasses' && role == 'student') {
// // //       return const StudentAllClasses();
// // //     }
// // //     if (route == 'tutorallclasses' && role == 'tutor') {
// // //       return const TutorAllClasses();
// // //     }
// // //     if ((route == 'paymentScreen'.toLowerCase() || route == 'tutorpayment') &&
// // //         role == 'tutor') {
// // //       return const TutorPayment();
// // //     }
// // //     if (route == 'studentfee' && role == 'student') {
// // //       return const StudentMyFee();
// // //     }
// // //     if (route == 'parentchildfee' && role == 'parent') {
// // //       return const ParentChildFee();
// // //     }

// // //     // Fallback routing for older notification rows without an ActionRoute.
// // //     if (type == 'newtutorrequest' && role == 'tutor') {
// // //       return const TutorStudentRequest();
// // //     }
// // //     if ((type == 'requestaccepted' || type == 'requestrejected' ||
// // //             type == 'classrescheduled') &&
// // //         role == 'student') {
// // //       return const StudentAllClasses();
// // //     }
// // //     if (type == 'classrescheduled' && role == 'tutor') {
// // //       return const TutorAllClasses();
// // //     }
// // //     if (type.startsWith('payment') && role == 'tutor') {
// // //       return const TutorPayment();
// // //     }
// // //     if (type.startsWith('payment') && role == 'student') {
// // //       return const StudentMyFee();
// // //     }
// // //     if (type.startsWith('payment') && role == 'parent') {
// // //       return const ParentChildFee();
// // //     }
// // //     return null;
// // //   }

// // //   void _message(String text, {bool error = false}) {
// // //     ScaffoldMessenger.of(context)
// // //       ..hideCurrentSnackBar()
// // //       ..showSnackBar(
// // //         SnackBar(
// // //           content: Text(text),
// // //           backgroundColor: error ? const Color(0xFFB91C1C) : _primary,
// // //           behavior: SnackBarBehavior.floating,
// // //         ),
// // //       );
// // //   }

// // //   String _category(String type) {
// // //     switch (type.toLowerCase()) {
// // //       case 'newtutorrequest':
// // //         return 'Tutor request';
// // //       case 'requestaccepted':
// // //       case 'requestrejected':
// // //         return 'Class request';
// // //       case 'upcomingclassreminder':
// // //       case 'classrescheduled':
// // //         return 'Class update';
// // //       case 'paymentrecorded':
// // //       case 'paymentconfirmed':
// // //       case 'paymentrejected':
// // //         return 'Payment';
// // //       default:
// // //         return 'Notification';
// // //     }
// // //   }

// // //   IconData _icon(String type) {
// // //     switch (type.toLowerCase()) {
// // //       case 'newtutorrequest':
// // //         return Icons.school_outlined;
// // //       case 'requestaccepted':
// // //       case 'paymentconfirmed':
// // //         return Icons.check_circle_outline_rounded;
// // //       case 'requestrejected':
// // //       case 'paymentrejected':
// // //         return Icons.highlight_off_rounded;
// // //       case 'classrescheduled':
// // //         return Icons.update_rounded;
// // //       case 'paymentrecorded':
// // //         return Icons.payments_outlined;
// // //       case 'upcomingclassreminder':
// // //         return Icons.event_outlined;
// // //       default:
// // //         return Icons.notifications_none_rounded;
// // //     }
// // //   }

// // //   String _date(DateTime? value) {
// // //     if (value == null) return '';
// // //     final local = value.toLocal();
// // //     return '${local.day.toString().padLeft(2, '0')}/'
// // //         '${local.month.toString().padLeft(2, '0')}/${local.year} '
// // //         '${local.hour.toString().padLeft(2, '0')}:'
// // //         '${local.minute.toString().padLeft(2, '0')}';
// // //   }

// // //   @override
// // //   Widget build(BuildContext context) {
// // //     final hasUnread = _items.any((item) => !item.isRead);
// // //     return Scaffold(
// // //       backgroundColor: const Color(0xFFF7F9FC),
// // //       appBar: AppBar(
// // //         title: const Column(
// // //           crossAxisAlignment: CrossAxisAlignment.start,
// // //           children: [
// // //             Text('Notifications',
// // //                 style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
// // //             Text('Updates for your House of Tutor account',
// // //                 style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400)),
// // //           ],
// // //         ),
// // //         backgroundColor: Colors.white,
// // //         foregroundColor: const Color(0xFF172033),
// // //         elevation: 0,
// // //         actions: [
// // //           TextButton(
// // //             onPressed: hasUnread && !_markingAll ? _markAllRead : null,
// // //             child: _markingAll
// // //                 ? const SizedBox(
// // //                     width: 17,
// // //                     height: 17,
// // //                     child: CircularProgressIndicator(strokeWidth: 2),
// // //                   )
// // //                 : const Text('Mark all read'),
// // //           ),
// // //         ],
// // //       ),
// // //       body: RefreshIndicator(
// // //         color: _primary,
// // //         onRefresh: () => _load(pullRefresh: true),
// // //         child: ListView(
// // //           physics: const AlwaysScrollableScrollPhysics(),
// // //           padding: const EdgeInsets.all(14),
// // //           children: [
// // //             if (_loading)
// // //               const Padding(
// // //                 padding: EdgeInsets.symmetric(vertical: 42),
// // //                 child: Center(child: CircularProgressIndicator(color: _primary)),
// // //               )
// // //             else if (_error != null && _items.isEmpty)
// // //               _stateCard(
// // //                 icon: Icons.cloud_off_outlined,
// // //                 title: 'Could not load notifications',
// // //                 message: _error!,
// // //                 action: TextButton.icon(
// // //                   onPressed: () => _load(),
// // //                   icon: const Icon(Icons.refresh),
// // //                   label: const Text('Try again'),
// // //                 ),
// // //               )
// // //             else if (_items.isEmpty)
// // //               _stateCard(
// // //                 icon: Icons.notifications_none_rounded,
// // //                 title: 'You’re all caught up',
// // //                 message: 'New requests, class updates and payments will appear here.',
// // //               )
// // //             else ..._items.map(_notificationCard),
// // //           ],
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   Widget _stateCard({
// // //     required IconData icon,
// // //     required String title,
// // //     required String message,
// // //     Widget? action,
// // //   }) => Container(
// // //         margin: const EdgeInsets.only(top: 42),
// // //         padding: const EdgeInsets.all(25),
// // //         decoration: BoxDecoration(
// // //           color: Colors.white,
// // //           borderRadius: BorderRadius.circular(16),
// // //           border: Border.all(color: const Color(0xFFE2E8F0)),
// // //         ),
// // //         child: Column(
// // //           children: [
// // //             Icon(icon, size: 46, color: const Color(0xFF94A3B8)),
// // //             const SizedBox(height: 13),
// // //             Text(title,
// // //                 textAlign: TextAlign.center,
// // //                 style: const TextStyle(
// // //                     color: Color(0xFF243044),
// // //                     fontSize: 17,
// // //                     fontWeight: FontWeight.w800)),
// // //             const SizedBox(height: 7),
// // //             Text(message,
// // //                 textAlign: TextAlign.center,
// // //                 style: const TextStyle(
// // //                     color: Color(0xFF64748B), fontSize: 12, height: 1.5)),
// // //             if (action != null) ...[const SizedBox(height: 10), action],
// // //           ],
// // //         ),
// // //       );

// // //   Widget _notificationCard(InAppNotification item) {
// // //     final unread = !item.isRead;
// // //     final busy = _busyId == item.notificationId;
// // //     final date = _date(item.createdAt);
// // //     return Material(
// // //       color: Colors.transparent,
// // //       child: InkWell(
// // //         borderRadius: BorderRadius.circular(15),
// // //         onTap: busy ? null : () => _openItem(item),
// // //         child: Container(
// // //           margin: const EdgeInsets.only(bottom: 10),
// // //           padding: const EdgeInsets.all(14),
// // //           decoration: BoxDecoration(
// // //             color: unread ? const Color(0xFFFCFFFE) : Colors.white,
// // //             borderRadius: BorderRadius.circular(15),
// // //             border: Border.all(
// // //                 color: unread ? const Color(0xFFBFE7DE) : const Color(0xFFE9EEF4)),
// // //             boxShadow: const [
// // //               BoxShadow(
// // //                   color: Color(0x080F172A), blurRadius: 6, offset: Offset(0, 2)),
// // //             ],
// // //           ),
// // //           child: Row(
// // //             crossAxisAlignment: CrossAxisAlignment.start,
// // //             children: [
// // //               Container(
// // //                 width: 42,
// // //                 height: 42,
// // //                 decoration: BoxDecoration(
// // //                   color: unread
// // //                       ? const Color(0xFFE2F5F0)
// // //                       : const Color(0xFFF0F4F7),
// // //                   borderRadius: BorderRadius.circular(13),
// // //                 ),
// // //                 child: Icon(_icon(item.notificationType),
// // //                     size: 21, color: _primary),
// // //               ),
// // //               const SizedBox(width: 12),
// // //               Expanded(
// // //                 child: Column(
// // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // //                   children: [
// // //                     Row(
// // //                       children: [
// // //                         Expanded(
// // //                           child: Text(item.title,
// // //                               maxLines: 2,
// // //                               overflow: TextOverflow.ellipsis,
// // //                               style: const TextStyle(
// // //                                   color: Color(0xFF1F2937),
// // //                                   fontWeight: FontWeight.w700,
// // //                                   fontSize: 14)),
// // //                         ),
// // //                         if (unread)
// // //                           Container(
// // //                             width: 8,
// // //                             height: 8,
// // //                             margin: const EdgeInsets.only(left: 7),
// // //                             decoration: const BoxDecoration(
// // //                                 color: _primary, shape: BoxShape.circle),
// // //                           ),
// // //                       ],
// // //                     ),
// // //                     const SizedBox(height: 4),
// // //                     Text(item.message,
// // //                         style: const TextStyle(
// // //                             color: Color(0xFF526071), fontSize: 12, height: 1.5)),
// // //                     const SizedBox(height: 9),
// // //                     Row(
// // //                       children: [
// // //                         Text(_category(item.notificationType),
// // //                             style: const TextStyle(
// // //                                 color: _primary,
// // //                                 fontWeight: FontWeight.w700,
// // //                                 fontSize: 10)),
// // //                         const Spacer(),
// // //                         if (date.isNotEmpty)
// // //                           Flexible(
// // //                             child: Text(date,
// // //                                 maxLines: 1,
// // //                                 overflow: TextOverflow.ellipsis,
// // //                                 textAlign: TextAlign.right,
// // //                                 style: const TextStyle(
// // //                                     color: Color(0xFF8792A1), fontSize: 10)),
// // //                           ),
// // //                       ],
// // //                     ),
// // //                   ],
// // //                 ),
// // //               ),
// // //               const SizedBox(width: 4),
// // //               busy
// // //                   ? const Padding(
// // //                       padding: EdgeInsets.only(top: 10),
// // //                       child: SizedBox(
// // //                           width: 18,
// // //                           height: 18,
// // //                           child: CircularProgressIndicator(strokeWidth: 2)),
// // //                     )
// // //                   : const Padding(
// // //                       padding: EdgeInsets.only(top: 10),
// // //                       child: Icon(Icons.chevron_right_rounded,
// // //                           size: 20, color: Color(0xFF94A3B8)),
// // //                     ),
// // //             ],
// // //           ),
// // //         ),
// // //       ),
// // //     );
// // //   }
// // // }





































// // // import 'package:flutter/material.dart';
// // // import 'package:house_of_tutor/MakeupClassDetail.dart';
// // // import 'package:house_of_tutor/ParentChildFee.dart';
// // // import 'package:house_of_tutor/StudentAllClasses.dart';
// // // import 'package:house_of_tutor/StudentMyFee.dart';
// // // import 'package:house_of_tutor/TutorAllClasses.dart';
// // // import 'package:house_of_tutor/TutorPayment.dart';
// // // import 'package:house_of_tutor/TutorStudentRequest.dart';
// // // import 'package:house_of_tutor/services/attendance_service.dart';
// // // import 'package:house_of_tutor/services/auth_store.dart';
// // // import 'package:house_of_tutor/services/in_app_notification_service.dart';

// // // class NotificationScreen extends StatefulWidget {
// // //   const NotificationScreen({super.key});

// // //   @override
// // //   State<NotificationScreen> createState() => _NotificationScreenState();
// // // }

// // // class _NotificationScreenState extends State<NotificationScreen>
// // //     with WidgetsBindingObserver {
// // //   static const Color _primary = Color(0xFF1E8E7E);

// // //   List<InAppNotification> _items = [];
// // //   bool _loading = true;
// // //   bool _refreshing = false;
// // //   bool _markingAll = false;
// // //   int? _busyId;
// // //   String? _error;
// // //   String _role = '';

// // //   @override
// // //   void initState() {
// // //     super.initState();
// // //     WidgetsBinding.instance.addObserver(this);
// // //     _initialize();
// // //   }

// // //   Future<void> _initialize() async {
// // //     await AuthStore.instance.hydrate();
// // //     if (!mounted) return;
// // //     setState(() => _role = AuthStore.instance.role ?? '');
// // //     await _load();
// // //   }

// // //   @override
// // //   void didChangeAppLifecycleState(AppLifecycleState state) {
// // //     if (state == AppLifecycleState.resumed) _load(pullRefresh: true);
// // //   }

// // //   @override
// // //   void dispose() {
// // //     WidgetsBinding.instance.removeObserver(this);
// // //     super.dispose();
// // //   }

// // //   Future<void> _load({bool pullRefresh = false}) async {
// // //     if (!mounted) return;
// // //     setState(() {
// // //       if (pullRefresh) {
// // //         _refreshing = true;
// // //       } else {
// // //         _loading = true;
// // //       }
// // //       _error = null;
// // //     });
// // //     try {
// // //       final items = await InAppNotificationService.fetchMine();
// // //       if (!mounted) return;
// // //       setState(() {
// // //         _items = items;
// // //         _loading = false;
// // //         _refreshing = false;
// // //       });
// // //       await NotificationCountStore.refresh();
// // //     } catch (error) {
// // //       if (!mounted) return;
// // //       setState(() {
// // //         _loading = false;
// // //         _refreshing = false;
// // //         _error = error.toString().replaceFirst('Exception: ', '');
// // //       });
// // //     }
// // //   }

// // //   Future<void> _markAllRead() async {
// // //     if (_markingAll || !_items.any((item) => !item.isRead)) return;
// // //     setState(() => _markingAll = true);
// // //     try {
// // //       await InAppNotificationService.markAllRead();
// // //       final now = DateTime.now();
// // //       if (!mounted) return;
// // //       setState(() {
// // //         _items = _items.map((item) => item.copyWith(isRead: true, readAt: now)).toList();
// // //         _markingAll = false;
// // //       });
// // //       NotificationCountStore.clear();
// // //       _message('All notifications marked as read.');
// // //     } catch (error) {
// // //       if (!mounted) return;
// // //       setState(() => _markingAll = false);
// // //       _message(error.toString().replaceFirst('Exception: ', ''), error: true);
// // //     }
// // //   }

// // //   Future<void> _openItem(InAppNotification item) async {
// // //     if (_busyId != null) return;
// // //     setState(() => _busyId = item.notificationId);
// // //     try {
// // //       if (!item.isRead) {
// // //         await InAppNotificationService.markRead(item.notificationId);
// // //         if (!mounted) return;
// // //         setState(() {
// // //           _items = _items
// // //               .map((row) => row.notificationId == item.notificationId
// // //                   ? row.copyWith(isRead: true, readAt: DateTime.now())
// // //                   : row)
// // //               .toList();
// // //         });
// // //         await NotificationCountStore.refresh();
// // //       }

// // //       final Widget? destination = _destinationFor(item);
// // //       if (destination != null && mounted) {
// // //         await Navigator.of(context).push<void>(
// // //           MaterialPageRoute(builder: (_) => destination),
// // //         );
// // //         await NotificationCountStore.refresh();
// // //       }
// // //     } catch (error) {
// // //       if (mounted) {
// // //         _message(error.toString().replaceFirst('Exception: ', ''), error: true);
// // //       }
// // //     } finally {
// // //       if (mounted) setState(() => _busyId = null);
// // //     }
// // //   }

// // //   Widget? _destinationFor(InAppNotification item) {
// // //     final role = _role.toLowerCase();
// // //     final route = (item.actionRoute ?? '').toLowerCase();
// // //     final type = item.notificationType.toLowerCase();

// // //     if (route == 'tutorstudentrequest' && role == 'tutor') {
// // //       return const TutorStudentRequest();
// // //     }
// // //     if (route == 'studentallclasses' && role == 'student') {
// // //       return const StudentAllClasses();
// // //     }
// // //     if (route == 'tutorallclasses' && role == 'tutor') {
// // //       return const TutorAllClasses();
// // //     }
// // //     if ((route == 'paymentScreen'.toLowerCase() || route == 'tutorpayment') &&
// // //         role == 'tutor') {
// // //       return const TutorPayment();
// // //     }
// // //     if (route == 'studentfee' && role == 'student') {
// // //       return const StudentMyFee();
// // //     }
// // //     if (route == 'parentchildfee' && role == 'parent') {
// // //       return const ParentChildFee();
// // //     }

// // //     // Make-up class scheduled / cancelled.
// // //     final makeupClassId = item.actionId;
// // //     if (route == 'makeupdetail' && makeupClassId != null) {
// // //       for (final viewer in AttendanceRole.values) {
// // //         if (viewer.name == role) {
// // //           return MakeupClassDetail(makeupClassId: makeupClassId, role: viewer);
// // //         }
// // //       }
// // //     }

// // //     // Fallback routing for older notification rows without an ActionRoute.
// // //     if (type == 'newtutorrequest' && role == 'tutor') {
// // //       return const TutorStudentRequest();
// // //     }
// // //     if ((type == 'requestaccepted' || type == 'requestrejected' ||
// // //             type == 'classrescheduled') &&
// // //         role == 'student') {
// // //       return const StudentAllClasses();
// // //     }
// // //     if (type == 'classrescheduled' && role == 'tutor') {
// // //       return const TutorAllClasses();
// // //     }
// // //     if (type.startsWith('payment') && role == 'tutor') {
// // //       return const TutorPayment();
// // //     }
// // //     if (type.startsWith('payment') && role == 'student') {
// // //       return const StudentMyFee();
// // //     }
// // //     if (type.startsWith('payment') && role == 'parent') {
// // //       return const ParentChildFee();
// // //     }
// // //     return null;
// // //   }

// // //   void _message(String text, {bool error = false}) {
// // //     ScaffoldMessenger.of(context)
// // //       ..hideCurrentSnackBar()
// // //       ..showSnackBar(
// // //         SnackBar(
// // //           content: Text(text),
// // //           backgroundColor: error ? const Color(0xFFB91C1C) : _primary,
// // //           behavior: SnackBarBehavior.floating,
// // //         ),
// // //       );
// // //   }

// // //   String _category(String type) {
// // //     switch (type.toLowerCase()) {
// // //       case 'newtutorrequest':
// // //         return 'Tutor request';
// // //       case 'requestaccepted':
// // //       case 'requestrejected':
// // //         return 'Class request';
// // //       case 'upcomingclassreminder':
// // //       case 'classrescheduled':
// // //         return 'Class update';
// // //       case 'paymentrecorded':
// // //       case 'paymentconfirmed':
// // //       case 'paymentrejected':
// // //         return 'Payment';
// // //       case 'makeupscheduled':
// // //       case 'makeupcancelled':
// // //         return 'Make-up class';
// // //       default:
// // //         return 'Notification';
// // //     }
// // //   }

// // //   IconData _icon(String type) {
// // //     switch (type.toLowerCase()) {
// // //       case 'newtutorrequest':
// // //         return Icons.school_outlined;
// // //       case 'requestaccepted':
// // //       case 'paymentconfirmed':
// // //         return Icons.check_circle_outline_rounded;
// // //       case 'requestrejected':
// // //       case 'paymentrejected':
// // //         return Icons.highlight_off_rounded;
// // //       case 'classrescheduled':
// // //         return Icons.update_rounded;
// // //       case 'paymentrecorded':
// // //         return Icons.payments_outlined;
// // //       case 'upcomingclassreminder':
// // //         return Icons.event_outlined;
// // //       case 'makeupscheduled':
// // //         return Icons.event_repeat;
// // //       case 'makeupcancelled':
// // //         return Icons.event_busy_outlined;
// // //       default:
// // //         return Icons.notifications_none_rounded;
// // //     }
// // //   }

// // //   String _date(DateTime? value) {
// // //     if (value == null) return '';
// // //     final local = value.toLocal();
// // //     return '${local.day.toString().padLeft(2, '0')}/'
// // //         '${local.month.toString().padLeft(2, '0')}/${local.year} '
// // //         '${local.hour.toString().padLeft(2, '0')}:'
// // //         '${local.minute.toString().padLeft(2, '0')}';
// // //   }

// // //   @override
// // //   Widget build(BuildContext context) {
// // //     final hasUnread = _items.any((item) => !item.isRead);
// // //     return Scaffold(
// // //       backgroundColor: const Color(0xFFF7F9FC),
// // //       appBar: AppBar(
// // //         title: const Column(
// // //           crossAxisAlignment: CrossAxisAlignment.start,
// // //           children: [
// // //             Text('Notifications',
// // //                 style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
// // //             Text('Updates for your House of Tutor account',
// // //                 style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400)),
// // //           ],
// // //         ),
// // //         backgroundColor: Colors.white,
// // //         foregroundColor: const Color(0xFF172033),
// // //         elevation: 0,
// // //         actions: [
// // //           TextButton(
// // //             onPressed: hasUnread && !_markingAll ? _markAllRead : null,
// // //             child: _markingAll
// // //                 ? const SizedBox(
// // //                     width: 17,
// // //                     height: 17,
// // //                     child: CircularProgressIndicator(strokeWidth: 2),
// // //                   )
// // //                 : const Text('Mark all read'),
// // //           ),
// // //         ],
// // //       ),
// // //       body: RefreshIndicator(
// // //         color: _primary,
// // //         onRefresh: () => _load(pullRefresh: true),
// // //         child: ListView(
// // //           physics: const AlwaysScrollableScrollPhysics(),
// // //           padding: const EdgeInsets.all(14),
// // //           children: [
// // //             if (_loading)
// // //               const Padding(
// // //                 padding: EdgeInsets.symmetric(vertical: 42),
// // //                 child: Center(child: CircularProgressIndicator(color: _primary)),
// // //               )
// // //             else if (_error != null && _items.isEmpty)
// // //               _stateCard(
// // //                 icon: Icons.cloud_off_outlined,
// // //                 title: 'Could not load notifications',
// // //                 message: _error!,
// // //                 action: TextButton.icon(
// // //                   onPressed: () => _load(),
// // //                   icon: const Icon(Icons.refresh),
// // //                   label: const Text('Try again'),
// // //                 ),
// // //               )
// // //             else if (_items.isEmpty)
// // //               _stateCard(
// // //                 icon: Icons.notifications_none_rounded,
// // //                 title: 'You’re all caught up',
// // //                 message: 'New requests, class updates and payments will appear here.',
// // //               )
// // //             else ..._items.map(_notificationCard),
// // //           ],
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   Widget _stateCard({
// // //     required IconData icon,
// // //     required String title,
// // //     required String message,
// // //     Widget? action,
// // //   }) => Container(
// // //         margin: const EdgeInsets.only(top: 42),
// // //         padding: const EdgeInsets.all(25),
// // //         decoration: BoxDecoration(
// // //           color: Colors.white,
// // //           borderRadius: BorderRadius.circular(16),
// // //           border: Border.all(color: const Color(0xFFE2E8F0)),
// // //         ),
// // //         child: Column(
// // //           children: [
// // //             Icon(icon, size: 46, color: const Color(0xFF94A3B8)),
// // //             const SizedBox(height: 13),
// // //             Text(title,
// // //                 textAlign: TextAlign.center,
// // //                 style: const TextStyle(
// // //                     color: Color(0xFF243044),
// // //                     fontSize: 17,
// // //                     fontWeight: FontWeight.w800)),
// // //             const SizedBox(height: 7),
// // //             Text(message,
// // //                 textAlign: TextAlign.center,
// // //                 style: const TextStyle(
// // //                     color: Color(0xFF64748B), fontSize: 12, height: 1.5)),
// // //             if (action != null) ...[const SizedBox(height: 10), action],
// // //           ],
// // //         ),
// // //       );

// // //   Widget _notificationCard(InAppNotification item) {
// // //     final unread = !item.isRead;
// // //     final busy = _busyId == item.notificationId;
// // //     final date = _date(item.createdAt);
// // //     return Material(
// // //       color: Colors.transparent,
// // //       child: InkWell(
// // //         borderRadius: BorderRadius.circular(15),
// // //         onTap: busy ? null : () => _openItem(item),
// // //         child: Container(
// // //           margin: const EdgeInsets.only(bottom: 10),
// // //           padding: const EdgeInsets.all(14),
// // //           decoration: BoxDecoration(
// // //             color: unread ? const Color(0xFFFCFFFE) : Colors.white,
// // //             borderRadius: BorderRadius.circular(15),
// // //             border: Border.all(
// // //                 color: unread ? const Color(0xFFBFE7DE) : const Color(0xFFE9EEF4)),
// // //             boxShadow: const [
// // //               BoxShadow(
// // //                   color: Color(0x080F172A), blurRadius: 6, offset: Offset(0, 2)),
// // //             ],
// // //           ),
// // //           child: Row(
// // //             crossAxisAlignment: CrossAxisAlignment.start,
// // //             children: [
// // //               Container(
// // //                 width: 42,
// // //                 height: 42,
// // //                 decoration: BoxDecoration(
// // //                   color: unread
// // //                       ? const Color(0xFFE2F5F0)
// // //                       : const Color(0xFFF0F4F7),
// // //                   borderRadius: BorderRadius.circular(13),
// // //                 ),
// // //                 child: Icon(_icon(item.notificationType),
// // //                     size: 21, color: _primary),
// // //               ),
// // //               const SizedBox(width: 12),
// // //               Expanded(
// // //                 child: Column(
// // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // //                   children: [
// // //                     Row(
// // //                       children: [
// // //                         Expanded(
// // //                           child: Text(item.title,
// // //                               maxLines: 2,
// // //                               overflow: TextOverflow.ellipsis,
// // //                               style: const TextStyle(
// // //                                   color: Color(0xFF1F2937),
// // //                                   fontWeight: FontWeight.w700,
// // //                                   fontSize: 14)),
// // //                         ),
// // //                         if (unread)
// // //                           Container(
// // //                             width: 8,
// // //                             height: 8,
// // //                             margin: const EdgeInsets.only(left: 7),
// // //                             decoration: const BoxDecoration(
// // //                                 color: _primary, shape: BoxShape.circle),
// // //                           ),
// // //                       ],
// // //                     ),
// // //                     const SizedBox(height: 4),
// // //                     Text(item.message,
// // //                         style: const TextStyle(
// // //                             color: Color(0xFF526071), fontSize: 12, height: 1.5)),
// // //                     const SizedBox(height: 9),
// // //                     Row(
// // //                       children: [
// // //                         Text(_category(item.notificationType),
// // //                             style: const TextStyle(
// // //                                 color: _primary,
// // //                                 fontWeight: FontWeight.w700,
// // //                                 fontSize: 10)),
// // //                         const Spacer(),
// // //                         if (date.isNotEmpty)
// // //                           Flexible(
// // //                             child: Text(date,
// // //                                 maxLines: 1,
// // //                                 overflow: TextOverflow.ellipsis,
// // //                                 textAlign: TextAlign.right,
// // //                                 style: const TextStyle(
// // //                                     color: Color(0xFF8792A1), fontSize: 10)),
// // //                           ),
// // //                       ],
// // //                     ),
// // //                   ],
// // //                 ),
// // //               ),
// // //               const SizedBox(width: 4),
// // //               busy
// // //                   ? const Padding(
// // //                       padding: EdgeInsets.only(top: 10),
// // //                       child: SizedBox(
// // //                           width: 18,
// // //                           height: 18,
// // //                           child: CircularProgressIndicator(strokeWidth: 2)),
// // //                     )
// // //                   : const Padding(
// // //                       padding: EdgeInsets.only(top: 10),
// // //                       child: Icon(Icons.chevron_right_rounded,
// // //                           size: 20, color: Color(0xFF94A3B8)),
// // //                     ),
// // //             ],
// // //           ),
// // //         ),
// // //       ),
// // //     );
// // //   }
// // // }































































// // // // import 'package:flutter/material.dart';
// // // // import 'package:house_of_tutor/ParentChildFee.dart';
// // // // import 'package:house_of_tutor/StudentAllClasses.dart';
// // // // import 'package:house_of_tutor/StudentMyFee.dart';
// // // // import 'package:house_of_tutor/TutorAllClasses.dart';
// // // // import 'package:house_of_tutor/TutorPayment.dart';
// // // // import 'package:house_of_tutor/TutorStudentRequest.dart';
// // // // import 'package:house_of_tutor/services/auth_store.dart';
// // // // import 'package:house_of_tutor/services/in_app_notification_service.dart';

// // // // class NotificationScreen extends StatefulWidget {
// // // //   const NotificationScreen({super.key});

// // // //   @override
// // // //   State<NotificationScreen> createState() => _NotificationScreenState();
// // // // }

// // // // class _NotificationScreenState extends State<NotificationScreen>
// // // //     with WidgetsBindingObserver {
// // // //   static const Color _primary = Color(0xFF1E8E7E);

// // // //   List<InAppNotification> _items = [];
// // // //   bool _loading = true;
// // // //   bool _refreshing = false;
// // // //   bool _markingAll = false;
// // // //   int? _busyId;
// // // //   String? _error;
// // // //   String _role = '';

// // // //   @override
// // // //   void initState() {
// // // //     super.initState();
// // // //     WidgetsBinding.instance.addObserver(this);
// // // //     _initialize();
// // // //   }

// // // //   Future<void> _initialize() async {
// // // //     await AuthStore.instance.hydrate();
// // // //     if (!mounted) return;
// // // //     setState(() => _role = AuthStore.instance.role ?? '');
// // // //     await _load();
// // // //   }

// // // //   @override
// // // //   void didChangeAppLifecycleState(AppLifecycleState state) {
// // // //     if (state == AppLifecycleState.resumed) _load(pullRefresh: true);
// // // //   }

// // // //   @override
// // // //   void dispose() {
// // // //     WidgetsBinding.instance.removeObserver(this);
// // // //     super.dispose();
// // // //   }

// // // //   Future<void> _load({bool pullRefresh = false}) async {
// // // //     if (!mounted) return;
// // // //     setState(() {
// // // //       if (pullRefresh) {
// // // //         _refreshing = true;
// // // //       } else {
// // // //         _loading = true;
// // // //       }
// // // //       _error = null;
// // // //     });
// // // //     try {
// // // //       final items = await InAppNotificationService.fetchMine();
// // // //       if (!mounted) return;
// // // //       setState(() {
// // // //         _items = items;
// // // //         _loading = false;
// // // //         _refreshing = false;
// // // //       });
// // // //       await NotificationCountStore.refresh();
// // // //     } catch (error) {
// // // //       if (!mounted) return;
// // // //       setState(() {
// // // //         _loading = false;
// // // //         _refreshing = false;
// // // //         _error = error.toString().replaceFirst('Exception: ', '');
// // // //       });
// // // //     }
// // // //   }

// // // //   Future<void> _markAllRead() async {
// // // //     if (_markingAll || !_items.any((item) => !item.isRead)) return;
// // // //     setState(() => _markingAll = true);
// // // //     try {
// // // //       await InAppNotificationService.markAllRead();
// // // //       final now = DateTime.now();
// // // //       if (!mounted) return;
// // // //       setState(() {
// // // //         _items = _items.map((item) => item.copyWith(isRead: true, readAt: now)).toList();
// // // //         _markingAll = false;
// // // //       });
// // // //       NotificationCountStore.clear();
// // // //       _message('All notifications marked as read.');
// // // //     } catch (error) {
// // // //       if (!mounted) return;
// // // //       setState(() => _markingAll = false);
// // // //       _message(error.toString().replaceFirst('Exception: ', ''), error: true);
// // // //     }
// // // //   }

// // // //   Future<void> _openItem(InAppNotification item) async {
// // // //     if (_busyId != null) return;
// // // //     setState(() => _busyId = item.notificationId);
// // // //     try {
// // // //       if (!item.isRead) {
// // // //         await InAppNotificationService.markRead(item.notificationId);
// // // //         if (!mounted) return;
// // // //         setState(() {
// // // //           _items = _items
// // // //               .map((row) => row.notificationId == item.notificationId
// // // //                   ? row.copyWith(isRead: true, readAt: DateTime.now())
// // // //                   : row)
// // // //               .toList();
// // // //         });
// // // //         await NotificationCountStore.refresh();
// // // //       }

// // // //       final Widget? destination = _destinationFor(item);
// // // //       if (destination != null && mounted) {
// // // //         await Navigator.of(context).push<void>(
// // // //           MaterialPageRoute(builder: (_) => destination),
// // // //         );
// // // //         await NotificationCountStore.refresh();
// // // //       }
// // // //     } catch (error) {
// // // //       if (mounted) {
// // // //         _message(error.toString().replaceFirst('Exception: ', ''), error: true);
// // // //       }
// // // //     } finally {
// // // //       if (mounted) setState(() => _busyId = null);
// // // //     }
// // // //   }

// // // //   Widget? _destinationFor(InAppNotification item) {
// // // //     final role = _role.toLowerCase();
// // // //     final route = (item.actionRoute ?? '').toLowerCase();
// // // //     final type = item.notificationType.toLowerCase();

// // // //     if (route == 'tutorstudentrequest' && role == 'tutor') {
// // // //       return const TutorStudentRequest();
// // // //     }
// // // //     if (route == 'studentallclasses' && role == 'student') {
// // // //       return const StudentAllClasses();
// // // //     }
// // // //     if (route == 'tutorallclasses' && role == 'tutor') {
// // // //       return const TutorAllClasses();
// // // //     }
// // // //     if ((route == 'paymentScreen'.toLowerCase() || route == 'tutorpayment') &&
// // // //         role == 'tutor') {
// // // //       return const TutorPayment();
// // // //     }
// // // //     if (route == 'studentfee' && role == 'student') {
// // // //       return const StudentMyFee();
// // // //     }
// // // //     if (route == 'parentchildfee' && role == 'parent') {
// // // //       return const ParentChildFee();
// // // //     }

// // // //     // Fallback routing for older notification rows without an ActionRoute.
// // // //     if (type == 'newtutorrequest' && role == 'tutor') {
// // // //       return const TutorStudentRequest();
// // // //     }
// // // //     if ((type == 'requestaccepted' || type == 'requestrejected' ||
// // // //             type == 'classrescheduled') &&
// // // //         role == 'student') {
// // // //       return const StudentAllClasses();
// // // //     }
// // // //     if (type == 'classrescheduled' && role == 'tutor') {
// // // //       return const TutorAllClasses();
// // // //     }
// // // //     if (type.startsWith('payment') && role == 'tutor') {
// // // //       return const TutorPayment();
// // // //     }
// // // //     if (type.startsWith('payment') && role == 'student') {
// // // //       return const StudentMyFee();
// // // //     }
// // // //     if (type.startsWith('payment') && role == 'parent') {
// // // //       return const ParentChildFee();
// // // //     }
// // // //     return null;
// // // //   }

// // // //   void _message(String text, {bool error = false}) {
// // // //     ScaffoldMessenger.of(context)
// // // //       ..hideCurrentSnackBar()
// // // //       ..showSnackBar(
// // // //         SnackBar(
// // // //           content: Text(text),
// // // //           backgroundColor: error ? const Color(0xFFB91C1C) : _primary,
// // // //           behavior: SnackBarBehavior.floating,
// // // //         ),
// // // //       );
// // // //   }

// // // //   String _category(String type) {
// // // //     switch (type.toLowerCase()) {
// // // //       case 'newtutorrequest':
// // // //         return 'Tutor request';
// // // //       case 'requestaccepted':
// // // //       case 'requestrejected':
// // // //         return 'Class request';
// // // //       case 'upcomingclassreminder':
// // // //       case 'classrescheduled':
// // // //         return 'Class update';
// // // //       case 'paymentrecorded':
// // // //       case 'paymentconfirmed':
// // // //       case 'paymentrejected':
// // // //         return 'Payment';
// // // //       default:
// // // //         return 'Notification';
// // // //     }
// // // //   }

// // // //   IconData _icon(String type) {
// // // //     switch (type.toLowerCase()) {
// // // //       case 'newtutorrequest':
// // // //         return Icons.school_outlined;
// // // //       case 'requestaccepted':
// // // //       case 'paymentconfirmed':
// // // //         return Icons.check_circle_outline_rounded;
// // // //       case 'requestrejected':
// // // //       case 'paymentrejected':
// // // //         return Icons.highlight_off_rounded;
// // // //       case 'classrescheduled':
// // // //         return Icons.update_rounded;
// // // //       case 'paymentrecorded':
// // // //         return Icons.payments_outlined;
// // // //       case 'upcomingclassreminder':
// // // //         return Icons.event_outlined;
// // // //       default:
// // // //         return Icons.notifications_none_rounded;
// // // //     }
// // // //   }

// // // //   String _date(DateTime? value) {
// // // //     if (value == null) return '';
// // // //     final local = value.toLocal();
// // // //     return '${local.day.toString().padLeft(2, '0')}/'
// // // //         '${local.month.toString().padLeft(2, '0')}/${local.year} '
// // // //         '${local.hour.toString().padLeft(2, '0')}:'
// // // //         '${local.minute.toString().padLeft(2, '0')}';
// // // //   }

// // // //   @override
// // // //   Widget build(BuildContext context) {
// // // //     final hasUnread = _items.any((item) => !item.isRead);
// // // //     return Scaffold(
// // // //       backgroundColor: const Color(0xFFF7F9FC),
// // // //       appBar: AppBar(
// // // //         title: const Column(
// // // //           crossAxisAlignment: CrossAxisAlignment.start,
// // // //           children: [
// // // //             Text('Notifications',
// // // //                 style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
// // // //             Text('Updates for your House of Tutor account',
// // // //                 style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400)),
// // // //           ],
// // // //         ),
// // // //         backgroundColor: Colors.white,
// // // //         foregroundColor: const Color(0xFF172033),
// // // //         elevation: 0,
// // // //         actions: [
// // // //           TextButton(
// // // //             onPressed: hasUnread && !_markingAll ? _markAllRead : null,
// // // //             child: _markingAll
// // // //                 ? const SizedBox(
// // // //                     width: 17,
// // // //                     height: 17,
// // // //                     child: CircularProgressIndicator(strokeWidth: 2),
// // // //                   )
// // // //                 : const Text('Mark all read'),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //       body: RefreshIndicator(
// // // //         color: _primary,
// // // //         onRefresh: () => _load(pullRefresh: true),
// // // //         child: ListView(
// // // //           physics: const AlwaysScrollableScrollPhysics(),
// // // //           padding: const EdgeInsets.all(14),
// // // //           children: [
// // // //             if (_loading)
// // // //               const Padding(
// // // //                 padding: EdgeInsets.symmetric(vertical: 42),
// // // //                 child: Center(child: CircularProgressIndicator(color: _primary)),
// // // //               )
// // // //             else if (_error != null && _items.isEmpty)
// // // //               _stateCard(
// // // //                 icon: Icons.cloud_off_outlined,
// // // //                 title: 'Could not load notifications',
// // // //                 message: _error!,
// // // //                 action: TextButton.icon(
// // // //                   onPressed: () => _load(),
// // // //                   icon: const Icon(Icons.refresh),
// // // //                   label: const Text('Try again'),
// // // //                 ),
// // // //               )
// // // //             else if (_items.isEmpty)
// // // //               _stateCard(
// // // //                 icon: Icons.notifications_none_rounded,
// // // //                 title: 'You’re all caught up',
// // // //                 message: 'New requests, class updates and payments will appear here.',
// // // //               )
// // // //             else ..._items.map(_notificationCard),
// // // //           ],
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget _stateCard({
// // // //     required IconData icon,
// // // //     required String title,
// // // //     required String message,
// // // //     Widget? action,
// // // //   }) => Container(
// // // //         margin: const EdgeInsets.only(top: 42),
// // // //         padding: const EdgeInsets.all(25),
// // // //         decoration: BoxDecoration(
// // // //           color: Colors.white,
// // // //           borderRadius: BorderRadius.circular(16),
// // // //           border: Border.all(color: const Color(0xFFE2E8F0)),
// // // //         ),
// // // //         child: Column(
// // // //           children: [
// // // //             Icon(icon, size: 46, color: const Color(0xFF94A3B8)),
// // // //             const SizedBox(height: 13),
// // // //             Text(title,
// // // //                 textAlign: TextAlign.center,
// // // //                 style: const TextStyle(
// // // //                     color: Color(0xFF243044),
// // // //                     fontSize: 17,
// // // //                     fontWeight: FontWeight.w800)),
// // // //             const SizedBox(height: 7),
// // // //             Text(message,
// // // //                 textAlign: TextAlign.center,
// // // //                 style: const TextStyle(
// // // //                     color: Color(0xFF64748B), fontSize: 12, height: 1.5)),
// // // //             if (action != null) ...[const SizedBox(height: 10), action],
// // // //           ],
// // // //         ),
// // // //       );

// // // //   Widget _notificationCard(InAppNotification item) {
// // // //     final unread = !item.isRead;
// // // //     final busy = _busyId == item.notificationId;
// // // //     final date = _date(item.createdAt);
// // // //     return Material(
// // // //       color: Colors.transparent,
// // // //       child: InkWell(
// // // //         borderRadius: BorderRadius.circular(15),
// // // //         onTap: busy ? null : () => _openItem(item),
// // // //         child: Container(
// // // //           margin: const EdgeInsets.only(bottom: 10),
// // // //           padding: const EdgeInsets.all(14),
// // // //           decoration: BoxDecoration(
// // // //             color: unread ? const Color(0xFFFCFFFE) : Colors.white,
// // // //             borderRadius: BorderRadius.circular(15),
// // // //             border: Border.all(
// // // //                 color: unread ? const Color(0xFFBFE7DE) : const Color(0xFFE9EEF4)),
// // // //             boxShadow: const [
// // // //               BoxShadow(
// // // //                   color: Color(0x080F172A), blurRadius: 6, offset: Offset(0, 2)),
// // // //             ],
// // // //           ),
// // // //           child: Row(
// // // //             crossAxisAlignment: CrossAxisAlignment.start,
// // // //             children: [
// // // //               Container(
// // // //                 width: 42,
// // // //                 height: 42,
// // // //                 decoration: BoxDecoration(
// // // //                   color: unread
// // // //                       ? const Color(0xFFE2F5F0)
// // // //                       : const Color(0xFFF0F4F7),
// // // //                   borderRadius: BorderRadius.circular(13),
// // // //                 ),
// // // //                 child: Icon(_icon(item.notificationType),
// // // //                     size: 21, color: _primary),
// // // //               ),
// // // //               const SizedBox(width: 12),
// // // //               Expanded(
// // // //                 child: Column(
// // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // //                   children: [
// // // //                     Row(
// // // //                       children: [
// // // //                         Expanded(
// // // //                           child: Text(item.title,
// // // //                               maxLines: 2,
// // // //                               overflow: TextOverflow.ellipsis,
// // // //                               style: const TextStyle(
// // // //                                   color: Color(0xFF1F2937),
// // // //                                   fontWeight: FontWeight.w700,
// // // //                                   fontSize: 14)),
// // // //                         ),
// // // //                         if (unread)
// // // //                           Container(
// // // //                             width: 8,
// // // //                             height: 8,
// // // //                             margin: const EdgeInsets.only(left: 7),
// // // //                             decoration: const BoxDecoration(
// // // //                                 color: _primary, shape: BoxShape.circle),
// // // //                           ),
// // // //                       ],
// // // //                     ),
// // // //                     const SizedBox(height: 4),
// // // //                     Text(item.message,
// // // //                         style: const TextStyle(
// // // //                             color: Color(0xFF526071), fontSize: 12, height: 1.5)),
// // // //                     const SizedBox(height: 9),
// // // //                     Row(
// // // //                       children: [
// // // //                         Text(_category(item.notificationType),
// // // //                             style: const TextStyle(
// // // //                                 color: _primary,
// // // //                                 fontWeight: FontWeight.w700,
// // // //                                 fontSize: 10)),
// // // //                         const Spacer(),
// // // //                         if (date.isNotEmpty)
// // // //                           Flexible(
// // // //                             child: Text(date,
// // // //                                 maxLines: 1,
// // // //                                 overflow: TextOverflow.ellipsis,
// // // //                                 textAlign: TextAlign.right,
// // // //                                 style: const TextStyle(
// // // //                                     color: Color(0xFF8792A1), fontSize: 10)),
// // // //                           ),
// // // //                       ],
// // // //                     ),
// // // //                   ],
// // // //                 ),
// // // //               ),
// // // //               const SizedBox(width: 4),
// // // //               busy
// // // //                   ? const Padding(
// // // //                       padding: EdgeInsets.only(top: 10),
// // // //                       child: SizedBox(
// // // //                           width: 18,
// // // //                           height: 18,
// // // //                           child: CircularProgressIndicator(strokeWidth: 2)),
// // // //                     )
// // // //                   : const Padding(
// // // //                       padding: EdgeInsets.only(top: 10),
// // // //                       child: Icon(Icons.chevron_right_rounded,
// // // //                           size: 20, color: Color(0xFF94A3B8)),
// // // //                     ),
// // // //             ],
// // // //           ),
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }
// // // // }