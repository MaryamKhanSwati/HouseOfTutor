import 'package:flutter/material.dart';
import 'package:house_of_tutor/ChangePasswordScreen.dart';
import 'package:house_of_tutor/Announcements.dart';
import 'package:house_of_tutor/TutorLeaveRequests.dart';
import 'package:house_of_tutor/TutorIndividualAttendance.dart';
import 'package:house_of_tutor/TutorAssessments.dart';

import 'package:house_of_tutor/ComplaintUserScreen.dart';
import 'package:house_of_tutor/LoginScreen.dart';
import 'package:house_of_tutor/MakeupClassList.dart';
import 'package:house_of_tutor/RemindersScreen.dart';
import 'package:house_of_tutor/StudentPerformanceScreen.dart';
import 'package:house_of_tutor/TutorAllClasses.dart';
import 'package:house_of_tutor/ClassCancellationRequestsScreen.dart';
import 'package:house_of_tutor/TutorCancelledClasses.dart';
import 'package:house_of_tutor/TutorCourseMarkAsDone.dart';
import 'package:house_of_tutor/TutorDashboard.dart';
import 'package:house_of_tutor/TutorGroupAttendance.dart';
import 'package:house_of_tutor/TutorHistory.dart';
import 'package:house_of_tutor/TutorMyStudents.dart';
import 'package:house_of_tutor/TutorEarningsDashboard.dart';
import 'package:house_of_tutor/TutorPayment.dart';
import 'package:house_of_tutor/TutorMyProfile.dart';
// Services
import 'package:house_of_tutor/services/attendance_service.dart';
import 'package:house_of_tutor/services/auth_store.dart';
import 'package:house_of_tutor/TutorReplacementAssignments.dart';
// import 'package:house_of_tutor/TutorUnblockRequest.dart'; // enable with the drawer item below

class TutorDrawer extends StatelessWidget {
  const TutorDrawer({
    super.key,
  });

  static const Color _teal = Colors.teal;
  static const Color _drawerBackground = Color(0xffF5F5F5);

  // =====================================================
  // NAVIGATION (replace current screen)
  // =====================================================
  //
  // The Navigator is captured BEFORE the drawer is closed, because the
  // drawer's BuildContext is dead after Navigator.pop().
  void navigateToPage(
    BuildContext context,
    Widget page,
  ) {
    final NavigatorState navigator = Navigator.of(context);

    navigator.pop(); // close the drawer

    Future<void>.delayed(
      const Duration(milliseconds: 250),
      () {
        if (!navigator.mounted) return;

        navigator.pushReplacement(
          MaterialPageRoute(
            builder: (_) => page,
          ),
        );
      },
    );
  }

  // =====================================================
  // NAVIGATION (keep current screen, so Back works)
  // =====================================================
  //
  // Used for screens that have a back arrow and must return to the
  // previous screen (e.g. Cancellation Requests).
  void pushPage(
    BuildContext context,
    Widget page,
  ) {
    final NavigatorState navigator = Navigator.of(context);

    navigator.pop(); // close the drawer

    Future<void>.delayed(
      const Duration(milliseconds: 250),
      () {
        if (!navigator.mounted) return;

        navigator.push(
          MaterialPageRoute(
            builder: (_) => page,
          ),
        );
      },
    );
  }

  // =====================================================
  // LOGOUT
  // =====================================================

  Future<void> logout(
    BuildContext context,
  ) async {
    final NavigatorState navigator = Navigator.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    navigator.pop(); // close the drawer first

    try {
      // CLEAR STORAGE (the server keeps no session, so nothing to call)
      await AuthStore.instance.clear();

      // GO LOGIN
      if (!navigator.mounted) return;

      navigator.pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => const LoginScreen(),
        ),
        (route) => false,
      );
    } catch (e) {
      if (!messenger.mounted) return;

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            "Logout Error : $e",
          ),
        ),
      );
    }
  }

  // =====================================================
  // DRAWER ITEM
  // =====================================================

  Widget drawerItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color color = _teal,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 5,
          ),
        ],
      ),
      child: ListTile(
        leading: Icon(
          icon,
          color: color,
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          size: 16,
          color: Colors.grey,
        ),
        onTap: onTap,
      ),
    );
  }

  // =====================================================
  // UI
  // =====================================================

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: _drawerBackground,
      child: Column(
        children: [
          // HEADER
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(
              top: 60,
              bottom: 30,
            ),
            decoration: const BoxDecoration(
              color: _teal,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(25),
                bottomRight: Radius.circular(25),
              ),
            ),
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 45,
                  backgroundColor: Colors.white,
                  child: Image(
                    image: AssetImage(
                      "assets/images/logo.png",
                    ),
                    height: 60,
                  ),
                ),
                const SizedBox(height: 15),
                const Text(
                  "Tutor Panel",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  "House of Tutor",
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // MENU ITEMS
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                // PROFILE
                drawerItem(
                  icon: Icons.person,
                  title: "Profile",
                  onTap: () {
                    navigateToPage(
                      context,
                      const TutorMyProfile(),
                    );
                  },
                ),

                // HISTORY
                drawerItem(
                  icon: Icons.history,
                  title: "History",
                  onTap: () {
                    navigateToPage(
                      context,
                      const TutorHistory(),
                    );
                  },
                ),

                // EARNINGS
                drawerItem(
                  icon: Icons.account_balance_wallet,
                  title: "Earnings",
                  onTap: () {
                    pushPage(
                      context,
                      const TutorEarningsDashboard(),
                    );
                  },
                ),

                // PAYMENT
                drawerItem(
                  icon: Icons.payment,
                  title: "Payment",
                  onTap: () {
                    navigateToPage(
                      context,
                      const TutorPayment(),
                    );
                  },
                ),

                // DASHBOARD
                drawerItem(
                  icon: Icons.dashboard,
                  title: "Dashboard",
                  onTap: () {
                    navigateToPage(
                      context,
                      const TutorDashboard(),
                    );
                  },
                ),

                // CANCELLATION REQUESTS
                // FIX: uses pushPage (not pushReplacement) so the previous
                // screen stays in the stack and the back arrow works.
                drawerItem(
                  icon: Icons.event_busy_outlined,
                  title: "Cancellation Requests",
                  onTap: () {
                    pushPage(
                      context,
                      const ClassCancellationRequestsScreen(isTutor: true),
                    );
                  },
                ),

                // TUTOR REPLACEMENT ASSIGNMENTS
                drawerItem(
                  icon: Icons.swap_horiz_rounded,
                  title: "Replacement Requests",
                  onTap: () {
                    pushPage(
                      context,
                      const TutorReplacementAssignmentsScreen(),
                    );
                  },
                ),

                // CANCELLED CLASSES
                drawerItem(
                  icon: Icons.cancel_schedule_send,
                  title: "Cancelled Classes",
                  onTap: () {
                    navigateToPage(
                      context,
                      const TutorCancelledClasses(),
                    );
                  },
                ),

                // MY COURSES  (screen not part of the app yet)
                // drawerItem(
                //   icon: Icons.menu_book,
                //   title: "My Courses",
                //   onTap: () {
                //     navigateToPage(
                //       context,
                //       const TutorMyCourses(),
                //     );
                //   },
                // ),

                // ALL CLASSES
                drawerItem(
                  icon: Icons.menu_book,
                  title: "All Classes",
                  onTap: () {
                    navigateToPage(
                      context,
                      const TutorAllClasses(),
                    );
                  },
                ),

                // MY STUDENTS
                drawerItem(
                  icon: Icons.groups,
                  title: "My Students",
                  onTap: () {
                    navigateToPage(
                      context,
                      const TutorMyStudents(),
                    );
                  },
                ),

                // STUDENT PERFORMANCE
                drawerItem(
                  icon: Icons.insights,
                  title: "Student Performance",
                  onTap: () {
                    pushPage(
                      context,
                      const StudentPerformanceScreen(tutorMode: true),
                    );
                  },
                ),

                // ASSESSMENTS
                drawerItem(
                  icon: Icons.quiz_outlined,
                  title: "Assessments",
                  onTap: () {
                    pushPage(context, const TutorAssessments());
                  },
                ),

                // MID-TERM AND FINAL EXAMS
                drawerItem(
                  icon: Icons.school_outlined,
                  title: "Mid-Term & Final Exams",
                  onTap: () {
                    pushPage(context, const TutorAssessments(examsOnly: true));
                  },
                ),

                // GROUP ATTENDANCE
                drawerItem(
                  icon: Icons.fact_check_outlined,
                  title: "Group Attendance",
                  onTap: () {
                    pushPage(
                      context,
                      const TutorGroupAttendance(),
                    );
                  },
                ),

                drawerItem(
                  icon: Icons.how_to_reg_outlined,
                  title: "One-to-One Attendance",
                  onTap: () {
                    pushPage(context, const TutorIndividualAttendance());
                  },
                ),

                drawerItem(
                  icon: Icons.event_busy_outlined,
                  title: "Class Leave Requests",
                  onTap: () {
                    pushPage(context, const TutorLeaveRequests());
                  },
                ),


                // MAKE-UP CLASSES
                drawerItem(
                  icon: Icons.event_repeat,
                  title: "Make-Up Classes",
                  onTap: () {
                    pushPage(
                      context,
                      const MakeupClassList(role: AttendanceRole.tutor),
                    );
                  },
                ),

                drawerItem(
                  icon: Icons.campaign_outlined,
                  title: "Announcements",
                  onTap: () {
                    pushPage(context, const AnnouncementsScreen());
                  },
                ),

                drawerItem(
                  icon: Icons.lock_outline,
                  title: "Change Password",
                  onTap: () {
                    pushPage(context, const ChangePasswordScreen());
                  },
                ),


                // COMPLAINT
                drawerItem(
                  icon: Icons.pages,
                  title: "Complaint",
                  onTap: () {
                    navigateToPage(
                      context,
                      const ComplaintUserScreen(),
                    );
                  },
                ),

                // CLASS REMINDERS
                drawerItem(
                  icon: Icons.alarm,
                  title: "Class Reminders",
                  onTap: () {
                    navigateToPage(
                      context,
                      const RemindersScreen(),
                    );
                  },
                ),

                // MARK AS DONE
                drawerItem(
                  icon: Icons.feedback,
                  title: "Mark As Done",
                  onTap: () {
                    navigateToPage(
                      context,
                      const TutorCourseMarkAsDone(),
                    );
                  },
                ),

                // TUTOR UNBLOCK REQUEST
                // Enable this item after TutorUnblockRequest.dart is added
                // and its import at the top of this file is uncommented.
                // drawerItem(
                //   icon: Icons.lock_open,
                //   title: "Unblock Request",
                //   color: _teal,
                //   onTap: () {
                //     navigateToPage(
                //       context,
                //       const TutorUnblockRequest(),
                //     );
                //   },
                // ),
              ],
            ),
          ),

          // LOGOUT BUTTON
          Padding(
            padding: const EdgeInsets.all(15),
            child: SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                onPressed: () async {
                  await logout(context);
                },
                icon: const Icon(
                  Icons.logout,
                  color: Colors.white,
                ),
                label: const Text(
                  "Logout",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),
        ],
      ),
    );
  }
}
































// import 'package:flutter/material.dart';

// import 'package:house_of_tutor/ComplaintUserScreen.dart';
// import 'package:house_of_tutor/LoginScreen.dart';
// import 'package:house_of_tutor/RemindersScreen.dart';
// import 'package:house_of_tutor/TutorAllClasses.dart';
// import 'package:house_of_tutor/ClassCancellationRequestsScreen.dart';
// import 'package:house_of_tutor/TutorCancelledClasses.dart';
// import 'package:house_of_tutor/TutorCourseMarkAsDone.dart';
// import 'package:house_of_tutor/TutorDashboard.dart';
// import 'package:house_of_tutor/TutorHistory.dart';
// import 'package:house_of_tutor/TutorMyStudents.dart';
// import 'package:house_of_tutor/TutorPayment.dart';
// import 'package:house_of_tutor/TutorProfile.dart';
// // Services
// import 'package:house_of_tutor/services/api_client.dart';
// import 'package:house_of_tutor/services/auth_store.dart';
// // import 'package:house_of_tutor/TutorUnblockRequest.dart'; // enable with the drawer item below

// class TutorDrawer extends StatelessWidget {
//   const TutorDrawer({
//     super.key,
//   });

//   static const Color _teal = Colors.teal;
//   static const Color _drawerBackground = Color(0xffF5F5F5);

//   // =====================================================
//   // NAVIGATION (replace current screen)
//   // =====================================================
//   //
//   // The Navigator is captured BEFORE the drawer is closed, because the
//   // drawer's BuildContext is dead after Navigator.pop().
//   void navigateToPage(
//     BuildContext context,
//     Widget page,
//   ) {
//     final NavigatorState navigator = Navigator.of(context);

//     navigator.pop(); // close the drawer

//     Future<void>.delayed(
//       const Duration(milliseconds: 250),
//       () {
//         if (!navigator.mounted) return;

//         navigator.pushReplacement(
//           MaterialPageRoute(
//             builder: (_) => page,
//           ),
//         );
//       },
//     );
//   }

//   // =====================================================
//   // NAVIGATION (keep current screen, so Back works)
//   // =====================================================
//   //
//   // Used for screens that have a back arrow and must return to the
//   // previous screen (e.g. Cancellation Requests).
//   void pushPage(
//     BuildContext context,
//     Widget page,
//   ) {
//     final NavigatorState navigator = Navigator.of(context);

//     navigator.pop(); // close the drawer

//     Future<void>.delayed(
//       const Duration(milliseconds: 250),
//       () {
//         if (!navigator.mounted) return;

//         navigator.push(
//           MaterialPageRoute(
//             builder: (_) => page,
//           ),
//         );
//       },
//     );
//   }

//   // =====================================================
//   // LOGOUT
//   // =====================================================

//   Future<void> logout(
//     BuildContext context,
//   ) async {
//     final NavigatorState navigator = Navigator.of(context);
//     final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

//     navigator.pop(); // close the drawer first

//     try {
//       // BACKEND LOGOUT
//       try {
//         await ApiClient.post(
//           '/api/Auth/logout',
//           {},
//         );
//       } catch (e) {
//         debugPrint(
//           "LOGOUT API ERROR : $e",
//         );
//       }

//       // CLEAR STORAGE
//       await AuthStore.instance.clear();

//       // GO LOGIN
//       if (!navigator.mounted) return;

//       navigator.pushAndRemoveUntil(
//         MaterialPageRoute(
//           builder: (_) => const LoginScreen(),
//         ),
//         (route) => false,
//       );
//     } catch (e) {
//       if (!messenger.mounted) return;

//       messenger.showSnackBar(
//         SnackBar(
//           content: Text(
//             "Logout Error : $e",
//           ),
//         ),
//       );
//     }
//   }

//   // =====================================================
//   // DRAWER ITEM
//   // =====================================================

//   Widget drawerItem({
//     required IconData icon,
//     required String title,
//     required VoidCallback onTap,
//     Color color = _teal,
//   }) {
//     return Container(
//       margin: const EdgeInsets.symmetric(
//         horizontal: 12,
//         vertical: 5,
//       ),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(15),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.05),
//             blurRadius: 5,
//           ),
//         ],
//       ),
//       child: ListTile(
//         leading: Icon(
//           icon,
//           color: color,
//         ),
//         title: Text(
//           title,
//           style: const TextStyle(
//             fontSize: 16,
//             fontWeight: FontWeight.w600,
//           ),
//         ),
//         trailing: const Icon(
//           Icons.arrow_forward_ios,
//           size: 16,
//           color: Colors.grey,
//         ),
//         onTap: onTap,
//       ),
//     );
//   }

//   // =====================================================
//   // UI
//   // =====================================================

//   @override
//   Widget build(BuildContext context) {
//     return Drawer(
//       backgroundColor: _drawerBackground,
//       child: Column(
//         children: [
//           // HEADER
//           Container(
//             width: double.infinity,
//             padding: const EdgeInsets.only(
//               top: 60,
//               bottom: 30,
//             ),
//             decoration: const BoxDecoration(
//               color: _teal,
//               borderRadius: BorderRadius.only(
//                 bottomLeft: Radius.circular(25),
//                 bottomRight: Radius.circular(25),
//               ),
//             ),
//             child: Column(
//               children: [
//                 const CircleAvatar(
//                   radius: 45,
//                   backgroundColor: Colors.white,
//                   child: Image(
//                     image: AssetImage(
//                       "assets/images/logo.png",
//                     ),
//                     height: 60,
//                   ),
//                 ),
//                 const SizedBox(height: 15),
//                 const Text(
//                   "Tutor Panel",
//                   style: TextStyle(
//                     color: Colors.white,
//                     fontSize: 24,
//                     fontWeight: FontWeight.bold,
//                   ),
//                 ),
//                 const SizedBox(height: 5),
//                 const Text(
//                   "House of Tutor",
//                   style: TextStyle(
//                     color: Colors.white70,
//                     fontSize: 15,
//                   ),
//                 ),
//               ],
//             ),
//           ),

//           const SizedBox(height: 20),

//           // MENU ITEMS
//           Expanded(
//             child: ListView(
//               padding: EdgeInsets.zero,
//               children: [
//                 // PROFILE
//                 drawerItem(
//                   icon: Icons.person,
//                   title: "Profile",
//                   onTap: () {
//                     navigateToPage(
//                       context,
//                       const TutorProfile(tutorId: 1),
//                     );
//                   },
//                 ),

//                 // HISTORY
//                 drawerItem(
//                   icon: Icons.history,
//                   title: "History",
//                   onTap: () {
//                     navigateToPage(
//                       context,
//                       const TutorHistory(),
//                     );
//                   },
//                 ),

//                 // PAYMENT
//                 drawerItem(
//                   icon: Icons.payment,
//                   title: "Payment",
//                   onTap: () {
//                     navigateToPage(
//                       context,
//                       const TutorPayment(),
//                     );
//                   },
//                 ),

//                 // DASHBOARD
//                 drawerItem(
//                   icon: Icons.dashboard,
//                   title: "Dashboard",
//                   onTap: () {
//                     navigateToPage(
//                       context,
//                       const TutorDashboard(),
//                     );
//                   },
//                 ),

//                 // CANCELLATION REQUESTS
//                 // FIX: uses pushPage (not pushReplacement) so the previous
//                 // screen stays in the stack and the back arrow works.
//                 drawerItem(
//                   icon: Icons.event_busy_outlined,
//                   title: "Cancellation Requests",
//                   onTap: () {
//                     pushPage(
//                       context,
//                       const ClassCancellationRequestsScreen(isTutor: true),
//                     );
//                   },
//                 ),

//                 // CANCELLED CLASSES
//                 drawerItem(
//                   icon: Icons.cancel_schedule_send,
//                   title: "Cancelled Classes",
//                   onTap: () {
//                     navigateToPage(
//                       context,
//                       const TutorCancelledClasses(),
//                     );
//                   },
//                 ),

//                 // MY COURSES  (screen not part of the app yet)
//                 // drawerItem(
//                 //   icon: Icons.menu_book,
//                 //   title: "My Courses",
//                 //   onTap: () {
//                 //     navigateToPage(
//                 //       context,
//                 //       const TutorMyCourses(),
//                 //     );
//                 //   },
//                 // ),

//                 // ALL CLASSES
//                 drawerItem(
//                   icon: Icons.menu_book,
//                   title: "All Classes",
//                   onTap: () {
//                     navigateToPage(
//                       context,
//                       const TutorAllClasses(),
//                     );
//                   },
//                 ),

//                 // MY STUDENTS
//                 drawerItem(
//                   icon: Icons.groups,
//                   title: "My Students",
//                   onTap: () {
//                     navigateToPage(
//                       context,
//                       const TutorMyStudents(),
//                     );
//                   },
//                 ),

//                 // COMPLAINT
//                 drawerItem(
//                   icon: Icons.pages,
//                   title: "Complaint",
//                   onTap: () {
//                     navigateToPage(
//                       context,
//                       const ComplaintUserScreen(),
//                     );
//                   },
//                 ),

//                 // CLASS REMINDERS
//                 drawerItem(
//                   icon: Icons.alarm,
//                   title: "Class Reminders",
//                   onTap: () {
//                     navigateToPage(
//                       context,
//                       const RemindersScreen(),
//                     );
//                   },
//                 ),

//                 // MARK AS DONE
//                 drawerItem(
//                   icon: Icons.feedback,
//                   title: "Mark As Done",
//                   onTap: () {
//                     navigateToPage(
//                       context,
//                       const TutorCourseMarkAsDone(),
//                     );
//                   },
//                 ),

//                 // TUTOR UNBLOCK REQUEST
//                 // Enable this item after TutorUnblockRequest.dart is added
//                 // and its import at the top of this file is uncommented.
//                 // drawerItem(
//                 //   icon: Icons.lock_open,
//                 //   title: "Unblock Request",
//                 //   color: _teal,
//                 //   onTap: () {
//                 //     navigateToPage(
//                 //       context,
//                 //       const TutorUnblockRequest(),
//                 //     );
//                 //   },
//                 // ),
//               ],
//             ),
//           ),

//           // LOGOUT BUTTON
//           Padding(
//             padding: const EdgeInsets.all(15),
//             child: SizedBox(
//               width: double.infinity,
//               height: 55,
//               child: ElevatedButton.icon(
//                 style: ElevatedButton.styleFrom(
//                   backgroundColor: Colors.red,
//                   shape: RoundedRectangleBorder(
//                     borderRadius: BorderRadius.circular(15),
//                   ),
//                 ),
//                 onPressed: () async {
//                   await logout(context);
//                 },
//                 icon: const Icon(
//                   Icons.logout,
//                   color: Colors.white,
//                 ),
//                 label: const Text(
//                   "Logout",
//                   style: TextStyle(
//                     color: Colors.white,
//                     fontSize: 18,
//                     fontWeight: FontWeight.bold,
//                   ),
//                 ),
//               ),
//             ),
//           ),

//           const SizedBox(height: 10),
//         ],
//       ),
//     );
//   }
// }