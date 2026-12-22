import 'package:flutter/material.dart';

import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/MakeupClassDetail.dart';
import 'package:house_of_tutor/services/attendance_api.dart';

// =====================================================
// MAKE-UP CLASS NOTIFICATIONS
//
// The stored notifications of a student or parent
// (make-up class scheduled / cancelled), and a small
// banner with the unread count for existing screens.
// =====================================================

class AttendanceUpdates extends StatelessWidget {
  const AttendanceUpdates({super.key, required this.role});

  final AttendanceRole role;

  Future<void> _open(
    BuildContext context,
    Map<String, dynamic> notification,
    Future<void> Function() reload,
  ) async {
    if (notification['isRead'] != true) {
      try {
        await AttendanceApi.put(
          '/api/Notification/${notification['notificationId']}/read',
        );
        AttendanceApi.refreshNotifications();
      } catch (e) {
        if (context.mounted) {
          showAttendanceMessage(context, attendanceMessageOf(e), error: true);
        }
      }
    }

    final makeupClassId = attIntOrNull(notification['referenceId']);
    if (makeupClassId != null && context.mounted) {
      await openAttendancePage(
        context,
        MakeupClassDetail(makeupClassId: makeupClassId, role: role),
      );
    }
    await reload();
  }

  Future<void> _readAll(
    BuildContext context,
    Future<void> Function() reload,
  ) async {
    try {
      await AttendanceApi.put('/api/Notification/read-all');
      AttendanceApi.refreshNotifications();
      await reload();
    } catch (e) {
      if (context.mounted) {
        showAttendanceMessage(context, attendanceMessageOf(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kAttBackground,
      appBar: attendanceAppBar('Make-Up Notifications'),
      body: LoadView<Map<String, dynamic>>(
        load: () async => Map<String, dynamic>.from(
          await AttendanceApi.get('/api/Notification') as Map,
        ),
        builder: (context, data, reload) {
          final notifications = jsonList(data['notifications']);

          return [
            if ((data['unreadCount'] as num? ?? 0) > 0) ...[
              SecondaryButton(
                label: 'Mark all as read',
                onPressed: () => _readAll(context, reload),
              ),
              const SizedBox(height: 10),
            ],
            if (notifications.isEmpty) const EmptyText('No notifications.'),
            for (final item in notifications)
              AttendanceCard(
                onTap: () => _open(context, item, reload),
                children: [
                  CardTitle(
                    '${item['title']}',
                    badge: item['isRead'] == true
                        ? null
                        : const Icon(Icons.circle, size: 10, color: kAttDanger),
                  ),
                  CardText('${item['message']}'),
                  CardText(niceDateTime(item['createdDate'])),
                ],
              ),
          ];
        },
      ),
    );
  }
}

class AttendanceUpdatesBanner extends StatefulWidget {
  const AttendanceUpdatesBanner({super.key, required this.role});

  final AttendanceRole role;

  @override
  State<AttendanceUpdatesBanner> createState() =>
      _AttendanceUpdatesBannerState();
}

class _AttendanceUpdatesBannerState extends State<AttendanceUpdatesBanner> {
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    AttendanceApi.notificationRevision.addListener(_loadCount);
    _loadCount();
  }

  @override
  void dispose() {
    AttendanceApi.notificationRevision.removeListener(_loadCount);
    super.dispose();
  }

  Future<void> _loadCount() async {
    try {
      final data = await AttendanceApi.get('/api/Notification/unread-count');
      if (!mounted || data is! Map) return;
      setState(() => _unread = (data['count'] as num?)?.toInt() ?? 0);
    } catch (_) {
      // The banner still opens the list, which shows any error.
    }
  }

  @override
  Widget build(BuildContext context) {
    return AttendanceCard(
      onTap: () async {
        await openAttendancePage(context, AttendanceUpdates(role: widget.role));
        await _loadCount();
      },
      children: [
        Row(
          children: [
            const Icon(
              Icons.notifications_active_outlined,
              size: 20,
              color: kAttPrimary,
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Make-up class notifications',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: kAttText,
                ),
              ),
            ),
            if (_unread > 0) StatusBadge('Pending', label: '$_unread new'),
            const Icon(Icons.chevron_right, color: kAttMuted),
          ],
        ),
      ],
    );
  }
}



































// import 'package:flutter/material.dart';

// import 'package:house_of_tutor/AttendanceWidgets.dart';
// import 'package:house_of_tutor/MakeupClassDetail.dart';
// import 'package:house_of_tutor/services/attendance_api.dart';

// // =====================================================
// // MAKE-UP CLASS NOTIFICATIONS
// //
// // The stored notifications of a student or parent
// // (make-up class scheduled / cancelled), and a small
// // banner with the unread count for existing screens.
// // =====================================================

// class AttendanceUpdates extends StatelessWidget {
//   const AttendanceUpdates({super.key, required this.role});

//   final AttendanceRole role;

//   Future<void> _open(
//     BuildContext context,
//     Map<String, dynamic> notification,
//     Future<void> Function() reload,
//   ) async {
//     if (notification['isRead'] != true) {
//       try {
//         await AttendanceApi.put(
//           '/api/Notification/${notification['notificationId']}/read',
//         );
//       } catch (e) {
//         if (context.mounted) {
//           showAttendanceMessage(context, e.toString(), error: true);
//         }
//       }
//     }

//     final makeupClassId = notification['referenceId'];
//     if (makeupClassId != null && context.mounted) {
//       await openAttendancePage(
//         context,
//         MakeupClassDetail(makeupClassId: makeupClassId as int, role: role),
//       );
//     }
//     await reload();
//   }

//   Future<void> _readAll(
//     BuildContext context,
//     Future<void> Function() reload,
//   ) async {
//     try {
//       await AttendanceApi.put('/api/Notification/read-all');
//       await reload();
//     } catch (e) {
//       if (context.mounted) {
//         showAttendanceMessage(context, e.toString(), error: true);
//       }
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: kAttBackground,
//       appBar: attendanceAppBar('Make-Up Notifications'),
//       body: LoadView<Map<String, dynamic>>(
//         load: () async => Map<String, dynamic>.from(
//           await AttendanceApi.get('/api/Notification') as Map,
//         ),
//         builder: (context, data, reload) {
//           final notifications = jsonList(data['notifications']);

//           return [
//             if ((data['unreadCount'] as num? ?? 0) > 0) ...[
//               SecondaryButton(
//                 label: 'Mark all as read',
//                 onPressed: () => _readAll(context, reload),
//               ),
//               const SizedBox(height: 10),
//             ],
//             if (notifications.isEmpty) const EmptyText('No notifications.'),
//             for (final item in notifications)
//               AttendanceCard(
//                 onTap: () => _open(context, item, reload),
//                 children: [
//                   CardTitle(
//                     '${item['title']}',
//                     badge: item['isRead'] == true
//                         ? null
//                         : const Icon(
//                             Icons.circle,
//                             size: 10,
//                             color: kAttDanger,
//                           ),
//                   ),
//                   CardText('${item['message']}'),
//                   CardText(niceDate(item['createdDate'])),
//                 ],
//               ),
//           ];
//         },
//       ),
//     );
//   }
// }

// class AttendanceUpdatesBanner extends StatefulWidget {
//   const AttendanceUpdatesBanner({super.key, required this.role});

//   final AttendanceRole role;

//   @override
//   State<AttendanceUpdatesBanner> createState() =>
//       _AttendanceUpdatesBannerState();
// }

// class _AttendanceUpdatesBannerState extends State<AttendanceUpdatesBanner> {
//   int _unread = 0;

//   @override
//   void initState() {
//     super.initState();
//     _loadCount();
//   }

//   Future<void> _loadCount() async {
//     try {
//       final data = await AttendanceApi.get('/api/Notification/unread-count');
//       if (!mounted || data is! Map) return;
//       setState(() => _unread = (data['count'] as num?)?.toInt() ?? 0);
//     } catch (_) {
//       // The banner still opens the list, which shows any error.
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return AttendanceCard(
//       onTap: () async {
//         await openAttendancePage(
//           context,
//           AttendanceUpdates(role: widget.role),
//         );
//         await _loadCount();
//       },
//       children: [
//         Row(
//           children: [
//             const Icon(
//               Icons.notifications_active_outlined,
//               size: 20,
//               color: kAttPrimary,
//             ),
//             const SizedBox(width: 10),
//             const Expanded(
//               child: Text(
//                 'Make-up class notifications',
//                 style: TextStyle(
//                   fontSize: 13.5,
//                   fontWeight: FontWeight.w700,
//                   color: kAttText,
//                 ),
//               ),
//             ),
//             if (_unread > 0) StatusBadge('Pending', label: '$_unread new'),
//             const Icon(Icons.chevron_right, color: kAttMuted),
//           ],
//         ),
//       ],
//     );
//   }
// }
