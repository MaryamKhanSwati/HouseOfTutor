import 'package:flutter/material.dart';

import 'package:house_of_tutor/ComplaintUserScreen.dart';
import 'package:house_of_tutor/LoginScreen.dart';
import 'package:house_of_tutor/RemindersScreen.dart';
import 'package:house_of_tutor/TutorAllClasses.dart';
import 'package:house_of_tutor/TutorCancelledClasses.dart';
import 'package:house_of_tutor/TutorCourseMarkAsDone.dart';
import 'package:house_of_tutor/TutorDashboard.dart';
import 'package:house_of_tutor/TutorHistory.dart';
import 'package:house_of_tutor/TutorMyStudents.dart';
import 'package:house_of_tutor/TutorPayment.dart';
import 'package:house_of_tutor/TutorProfile.dart';
// Services
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/auth_store.dart';
// import 'package:house_of_tutor/TutorUnblockRequest.dart'; // enable with the drawer item below

class TutorDrawer extends StatelessWidget {
  const TutorDrawer({
    super.key,
  });

  static const Color _teal = Colors.teal;
  static const Color _drawerBackground = Color(0xffF5F5F5);

  // =====================================================
  // NAVIGATION
  // =====================================================
  //
  // FIX 1 (crash): the previous code did
  //
  //     Navigator.pop(context);
  //     Future.delayed(..., () => Navigator.pushReplacement(context, ...));
  //
  // Navigator.pop() closes the drawer, which removes the Drawer (and this
  // widget) from the tree. 250 ms later the Drawer's BuildContext was
  // already deactivated, so looking up the Navigator from it threw
  // "Looking up a deactivated widget's ancestor is unsafe" (debug) or the
  // tap simply did nothing (release).
  //
  // The Navigator is now captured BEFORE the drawer is closed and the
  // navigation is done through that captured NavigatorState.
  void navigateToPage(
    BuildContext context,
    Widget page,
  ) {
    final NavigatorState navigator = Navigator.of(context);

    navigator.pop(); // close the drawer

    Future<void>.delayed(
      const Duration(milliseconds: 250),
      () {
        // The page the drawer belonged to may have been disposed meanwhile.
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
  // LOGOUT
  // =====================================================
  //
  // Same fix as navigateToPage: Navigator + ScaffoldMessenger are captured
  // before the drawer is closed, because the drawer context is dead once
  // the logout request finishes.
  Future<void> logout(
    BuildContext context,
  ) async {
    final NavigatorState navigator = Navigator.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    navigator.pop(); // close the drawer first

    try {
      // =========================================
      // BACKEND LOGOUT
      // =========================================

      try {
        await ApiClient.post(
          '/api/Auth/logout',
          {},
        );
      } catch (e) {
        debugPrint(
          "LOGOUT API ERROR : $e",
        );
      }

      // =========================================
      // CLEAR STORAGE
      // =========================================

      await AuthStore.instance.clear();

      // =========================================
      // GO LOGIN
      // =========================================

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
          // =================================================
          // HEADER
          // =================================================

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
                const SizedBox(
                  height: 15,
                ),
                const Text(
                  "Tutor Panel",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(
                  height: 5,
                ),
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

          // =================================================
          // MENU ITEMS
          // =================================================

          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                // =================================================
                // PROFILE
                // =================================================

                drawerItem(
                  icon: Icons.person,
                  title: "Profile",
                  onTap: () {
                    navigateToPage(
                      context,
                      const TutorProfile(tutorId: 1,),
                    );
                  },
                ),

                // =================================================
                // HISTORY
                // =================================================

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

                // =================================================
                // PAYMENT
                // =================================================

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

                // =================================================
                // DASHBOARD
                // =================================================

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

                // =================================================
                // CANCELLED CLASSES
                // =================================================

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

                // =================================================
                // MY COURSES  (screen not part of the app yet)
                // =================================================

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

                // =================================================
                // ALL CLASSES
                // =================================================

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

                // =================================================
                // MY STUDENTS
                // =================================================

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

                // =================================================
                // COMPLAINT
                // =================================================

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

                // =================================================
                // CLASS REMINDERS
                // =================================================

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

                // =================================================
                // MARK AS DONE
                // =================================================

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

                // =================================================
                // TUTOR UNBLOCK REQUEST
                // Enable this item after TutorUnblockRequest.dart is added
                // and its import at the top of this file is uncommented.
                // =================================================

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

                // =================================================
                // ADD MORE DRAWER ITEMS HERE
                // =================================================
              ],
            ),
          ),

          // =================================================
          // LOGOUT BUTTON
          // =================================================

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
// import 'package:house_of_tutor/RemindersScreen.dart';
// import 'package:house_of_tutor/TutorCancelledClasses.dart';
// import 'package:house_of_tutor/LoginScreen.dart';
// import 'package:house_of_tutor/TutorAllClasses.dart';
// import 'package:house_of_tutor/TutorMyStudents.dart';
// import 'package:house_of_tutor/TutorPayment.dart';
// import 'package:house_of_tutor/TutorProfile.dart';
// import 'package:house_of_tutor/TutorHistory.dart';
// import 'package:house_of_tutor/TutorDashboard.dart';
// import 'package:house_of_tutor/TutorCourseMarkAsDone.dart';
// //import 'package:house_of_tutor/TutorUnblockRequest.dart';
// // Services
// import 'package:house_of_tutor/services/auth_store.dart';
// import 'package:house_of_tutor/services/api_client.dart';

// class TutorDrawer extends StatelessWidget {
//   const TutorDrawer({
//     super.key,
//   });

//   // =====================================================
//   // NAVIGATION
//   // =====================================================

//   void navigateToPage(
//     BuildContext context,
//     Widget page,
//   ) {
//     Navigator.pop(context);

//     Future.delayed(
//       const Duration(
//         milliseconds: 250,
//       ),
//       () {
//         Navigator.pushReplacement(
//           context,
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
//     try {
//       Navigator.pop(context);

//       // =========================================
//       // BACKEND LOGOUT
//       // =========================================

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

//       // =========================================
//       // CLEAR STORAGE
//       // =========================================

//       await AuthStore.instance.clear();

//       // =========================================
//       // GO LOGIN
//       // =========================================

//       Navigator.pushAndRemoveUntil(
//         context,
//         MaterialPageRoute(
//           builder: (_) => const LoginScreen(),
//         ),
//         (route) => false,
//       );
//     } catch (e) {
//       ScaffoldMessenger.of(context).showSnackBar(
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
//     Color color = Colors.teal,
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
//       backgroundColor: const Color(0xffF5F5F5),
//       child: Column(
//         children: [

//           // =================================================
//           // HEADER
//           // =================================================

//           Container(
//             width: double.infinity,
//             padding: const EdgeInsets.only(
//               top: 60,
//               bottom: 30,
//             ),
//             decoration: const BoxDecoration(
//               color: Colors.teal,
//               borderRadius: BorderRadius.only(
//                 bottomLeft: Radius.circular(25),
//                 bottomRight: Radius.circular(25),
//               ),
//             ),
//             child: Column(
//               children: [
//                 CircleAvatar(
//                   radius: 45,
//                   backgroundColor: Colors.white,
//                   child: Image.asset(
//                     "assets/images/logo.png",
//                     height: 60,
//                   ),
//                 ),
//                 const SizedBox(
//                   height: 15,
//                 ),
//                 const Text(
//                   "Tutor Panel",
//                   style: TextStyle(
//                     color: Colors.white,
//                     fontSize: 24,
//                     fontWeight: FontWeight.bold,
//                   ),
//                 ),
//                 const SizedBox(
//                   height: 5,
//                 ),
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

//           // =================================================
//           // MENU ITEMS
//           // =================================================

//           Expanded(
//             child: ListView(
//               padding: EdgeInsets.zero,
//               children: [

//                 // =================================================
//                 // PROFILE
//                 // =================================================

//                 drawerItem(
//                   icon: Icons.person,
//                   title: "Profile",
//                   onTap: () {
//                     navigateToPage(
//                       context,
//                       const TutorProfile(),
//                     );
//                   },
//                 ),

//                 // =================================================
//                 // HISTORY
//                 // =================================================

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

//                 // =================================================
//                 // PAYMENT
//                 // =================================================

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

//                 // =================================================
//                 // DASHBOARD
//                 // =================================================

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

//                 // =================================================
//                 // CANCELLED CLASSES
//                 // =================================================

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

//                 // =================================================
//                 // MY COURSES
//                 // =================================================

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

//                 // =================================================
//                 // ALL CLASSES
//                 // =================================================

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

//                 // =================================================
//                 // MY STUDENTS
//                 // =================================================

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

//                 // =================================================
//                 // Complaint
//                 // =================================================

//                 drawerItem(
//                   icon: Icons.pages,
//                   title: "Complaint ",
//                   onTap: () {
//                     navigateToPage(
//                       context,
//                       const ComplaintUserScreen(),
//                     );
//                   },
//                 ),
//                 //class reminders
              
//                   // =================================================
//                 // CLASS REMINDERS
//                 // =================================================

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
//                 // =================================================
//                 // MARK AS DONE
//                 // =================================================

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

//                 // =================================================
//                 // TUTOR UNBLOCK REQUEST
//                 // =================================================
//                 // NEW DRAWER ITEM
//                 //
//                 // You can move this complete section anywhere
//                 // inside the MENU ITEMS list.
//                 // =================================================

//                 // drawerItem(
//                 //   icon: Icons.lock_open,
//                 //   title: "Unblock Request",
//                 //   color: Colors.teal,
//                 //   onTap: () {
//                 //     // STEP 1: CLOSE DRAWER
//                 //     Navigator.pop(context);

//                 //     // STEP 2: OPEN TUTOR UNBLOCK REQUEST SCREEN
//                 //     Navigator.push(
//                 //       context,
//                 //       MaterialPageRoute(
//                 //         builder: (_) => const TutorUnblockRequest(),
//                 //       ),
//                 //     );
//                 //   },
//                 // ),

//                 // =================================================
//                 // ADD MORE DRAWER ITEMS HERE
//                 // =================================================

//               ],
//             ),
//           ),

//           // =================================================
//           // LOGOUT BUTTON
//           // =================================================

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


























// // import 'package:flutter/material.dart';
// // import 'package:house_of_tutor/TutorCancelledClasses.dart';
// // import 'package:house_of_tutor/LoginScreen.dart';
// // import 'package:house_of_tutor/TutorAllClasses.dart';
// // import 'package:house_of_tutor/TutorMyStudents.dart';
// // import 'package:house_of_tutor/TutorPayment.dart';
// // import 'package:house_of_tutor/TutorProfile.dart';
// // import 'package:house_of_tutor/TutorHistory.dart';
// // import 'package:house_of_tutor/TutorDashboard.dart';
// // import 'package:house_of_tutor/TutorCourseMarkAsDone.dart';
// // //import 'package:house_of_tutor/TutorUploadTranscript.dart';

// // import 'package:house_of_tutor/services/auth_store.dart';
// // import 'package:house_of_tutor/services/api_client.dart';

// // class TutorDrawer extends StatelessWidget {
// //   const TutorDrawer({
// //     super.key,
// //   });

// //   // =====================================================
// //   // NAVIGATION
// //   // =====================================================

// //   void navigateToPage(
// //     BuildContext context,
// //     Widget page,
// //   ) {
// //     Navigator.pop(context);

// //     Future.delayed(
// //       const Duration(
// //         milliseconds: 250,
// //       ),
// //       () {
// //         Navigator.pushReplacement(
// //           context,
// //           MaterialPageRoute(
// //             builder: (_) => page,
// //           ),
// //         );
// //       },
// //     );
// //   }

// //   // =====================================================
// //   // LOGOUT
// //   // =====================================================

// //   Future<void> logout(
// //     BuildContext context,
// //   ) async {
// //     try {
// //       Navigator.pop(context);

// //       // =========================================
// //       // BACKEND LOGOUT
// //       // =========================================

// //       try {
// //         await ApiClient.post(
// //           '/api/Auth/logout',
// //           {},
// //         );
// //       } catch (e) {
// //         debugPrint(
// //           "LOGOUT API ERROR : $e",
// //         );
// //       }

// //       // =========================================
// //       // CLEAR STORAGE
// //       // =========================================

// //       await AuthStore.instance.clear();

// //       // =========================================
// //       // GO LOGIN
// //       // =========================================

// //       Navigator.pushAndRemoveUntil(
// //         context,
// //         MaterialPageRoute(
// //           builder: (_) => const LoginScreen(),
// //         ),
// //         (route) => false,
// //       );
// //     } catch (e) {
// //       ScaffoldMessenger.of(context).showSnackBar(
// //         SnackBar(
// //           content: Text(
// //             "Logout Error : $e",
// //           ),
// //         ),
// //       );
// //     }
// //   }

// //   // =====================================================
// //   // DRAWER ITEM
// //   // =====================================================

// //   Widget drawerItem({
// //     required IconData icon,
// //     required String title,
// //     required VoidCallback onTap,
// //     Color color = Colors.teal,
// //   }) {
// //     return Container(
// //       margin: const EdgeInsets.symmetric(
// //         horizontal: 12,
// //         vertical: 5,
// //       ),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(15),
// //         boxShadow: [
// //           BoxShadow(
// //             color: Colors.black.withOpacity(0.05),
// //             blurRadius: 5,
// //           ),
// //         ],
// //       ),
// //       child: ListTile(
// //         leading: Icon(
// //           icon,
// //           color: color,
// //         ),
// //         title: Text(
// //           title,
// //           style: const TextStyle(
// //             fontSize: 16,
// //             fontWeight: FontWeight.w600,
// //           ),
// //         ),
// //         trailing: const Icon(
// //           Icons.arrow_forward_ios,
// //           size: 16,
// //           color: Colors.grey,
// //         ),
// //         onTap: onTap,
// //       ),
// //     );
// //   }

// //   // =====================================================
// //   // UI
// //   // =====================================================

// //   @override
// //   Widget build(BuildContext context) {
// //     return Drawer(
// //       backgroundColor: const Color(0xffF5F5F5),
// //       child: Column(
// //         children: [
// //           // =================================================
// //           // HEADER
// //           // =================================================

// //           Container(
// //             width: double.infinity,
// //             padding: const EdgeInsets.only(
// //               top: 60,
// //               bottom: 30,
// //             ),
// //             decoration: const BoxDecoration(
// //               color: Colors.teal,
// //               borderRadius: BorderRadius.only(
// //                 bottomLeft: Radius.circular(25),
// //                 bottomRight: Radius.circular(25),
// //               ),
// //             ),
// //             child: Column(
// //               children: [
// //                 CircleAvatar(
// //                   radius: 45,
// //                   backgroundColor: Colors.white,
// //                   child: Image.asset(
// //                     "assets/images/logo.png",
// //                     height: 60,
// //                   ),
// //                 ),
// //                 const SizedBox(
// //                   height: 15,
// //                 ),
// //                 const Text(
// //                   "Tutor Panel",
// //                   style: TextStyle(
// //                     color: Colors.white,
// //                     fontSize: 24,
// //                     fontWeight: FontWeight.bold,
// //                   ),
// //                 ),
// //                 const SizedBox(
// //                   height: 5,
// //                 ),
// //                 const Text(
// //                   "House of Tutor",
// //                   style: TextStyle(
// //                     color: Colors.white70,
// //                     fontSize: 15,
// //                   ),
// //                 ),
// //               ],
// //             ),
// //           ),

// //           const SizedBox(height: 20),

// //           // =================================================
// //           // MENU ITEMS
// //           // =================================================

// //           Expanded(
// //             child: ListView(
// //               padding: EdgeInsets.zero,
// //               children: [
// //                 // Profile
// //                 drawerItem(
// //                   icon: Icons.person,
// //                   title: "Profile",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorProfile(),
// //                     );
// //                   },
// //                 ),

// //                 // History
// //                 drawerItem(
// //                   icon: Icons.history,
// //                   title: "History",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorHistory(),
// //                     );
// //                   },
// //                 ),

// //                 drawerItem(
// //                   icon: Icons.payment,
// //                   title: "Payment",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorPayment(),
// //                     );
// //                   },
// //                 ),

// //                 // Dashboard
// //                 drawerItem(
// //                   icon: Icons.dashboard,
// //                   title: "Dashboard",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorDashboard(),
// //                     );
// //                   },
// //                 ),

// //                 // Cancelled Classes
// //                 drawerItem(
// //                   icon: Icons.cancel_schedule_send,
// //                   title: "Cancelled Classes",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorCancelledClasses(),
// //                     );
// //                   },
// //                 ),

// //                 // My Courses
// //                 // drawerItem(
// //                 //   icon: Icons.menu_book,
// //                 //   title: "My Courses",
// //                 //   onTap: () {
// //                 //     navigateToPage(
// //                 //       context,
// //                 //       const TutorMyCourses(),
// //                 //     );
// //                 //   },
// //                 // ),

// //                 // All Classes
// //                 drawerItem(
// //                   icon: Icons.menu_book,
// //                   title: "All Classes",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorAllClasses(),
// //                     );
// //                   },
// //                 ),

// //                 // My Students
// //                 drawerItem(
// //                   icon: Icons.groups,
// //                   title: "My Students",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorMyStudents(),
// //                     );
// //                   },
// //                 ),

// //                 // Transcript
// //                 // drawerItem(
// //                 //   icon: Icons.pages,
// //                 //   title: "Transcript",
// //                 //   onTap: () {
// //                 //     navigateToPage(
// //                 //       context,
// //                 //       const TutorUploadTranscript(),
// //                 //     );
// //                 //   },
// //                 // ),

// //                 // Mark As Done
// //                 drawerItem(
// //                   icon: Icons.feedback,
// //                   title: "Mark As Done",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorCourseMarkAsDone(),
// //                     );
// //                   },
// //                 ),
// //               ],
// //             ),
// //           ),

// //           // =================================================
// //           // LOGOUT BUTTON
// //           // =================================================

// //           Padding(
// //             padding: const EdgeInsets.all(15),
// //             child: SizedBox(
// //               width: double.infinity,
// //               height: 55,
// //               child: ElevatedButton.icon(
// //                 style: ElevatedButton.styleFrom(
// //                   backgroundColor: Colors.red,
// //                   shape: RoundedRectangleBorder(
// //                     borderRadius: BorderRadius.circular(15),
// //                   ),
// //                 ),
// //                 onPressed: () async {
// //                   await logout(
// //                     context,
// //                   );
// //                 },
// //                 icon: const Icon(
// //                   Icons.logout,
// //                   color: Colors.white,
// //                 ),
// //                 label: const Text(
// //                   "Logout",
// //                   style: TextStyle(
// //                     color: Colors.white,
// //                     fontSize: 18,
// //                     fontWeight: FontWeight.bold,
// //                   ),
// //                 ),
// //               ),
// //             ),
// //           ),

// //           const SizedBox(height: 10),
// //         ],
// //       ),
// //     );
// //   }
// // }



































// // import 'package:flutter/material.dart';
// // import 'package:house_of_tutor/ComplaintUserScreen.dart';
// // import 'package:house_of_tutor/RemindersScreen.dart';
// // import 'package:house_of_tutor/TutorCancelledClasses.dart';
// // import 'package:house_of_tutor/LoginScreen.dart';
// // import 'package:house_of_tutor/TutorAllClasses.dart';
// // import 'package:house_of_tutor/TutorMyStudents.dart';
// // import 'package:house_of_tutor/TutorPayment.dart';
// // import 'package:house_of_tutor/TutorProfile.dart';
// // import 'package:house_of_tutor/TutorHistory.dart';
// // import 'package:house_of_tutor/TutorDashboard.dart';
// // import 'package:house_of_tutor/TutorCourseMarkAsDone.dart';
// // //import 'package:house_of_tutor/TutorUnblockRequest.dart';
// // // Services
// // import 'package:house_of_tutor/services/auth_store.dart';
// // import 'package:house_of_tutor/services/api_client.dart';

// // class TutorDrawer extends StatelessWidget {
// //   const TutorDrawer({
// //     super.key,
// //   });

// //   // =====================================================
// //   // NAVIGATION
// //   // =====================================================

// //   void navigateToPage(
// //     BuildContext context,
// //     Widget page,
// //   ) {
// //     Navigator.pop(context);

// //     Future.delayed(
// //       const Duration(
// //         milliseconds: 250,
// //       ),
// //       () {
// //         Navigator.pushReplacement(
// //           context,
// //           MaterialPageRoute(
// //             builder: (_) => page,
// //           ),
// //         );
// //       },
// //     );
// //   }

// //   // =====================================================
// //   // LOGOUT
// //   // =====================================================

// //   Future<void> logout(
// //     BuildContext context,
// //   ) async {
// //     try {
// //       Navigator.pop(context);

// //       // =========================================
// //       // BACKEND LOGOUT
// //       // =========================================

// //       try {
// //         await ApiClient.post(
// //           '/api/Auth/logout',
// //           {},
// //         );
// //       } catch (e) {
// //         debugPrint(
// //           "LOGOUT API ERROR : $e",
// //         );
// //       }

// //       // =========================================
// //       // CLEAR STORAGE
// //       // =========================================

// //       await AuthStore.instance.clear();

// //       // =========================================
// //       // GO LOGIN
// //       // =========================================

// //       Navigator.pushAndRemoveUntil(
// //         context,
// //         MaterialPageRoute(
// //           builder: (_) => const LoginScreen(),
// //         ),
// //         (route) => false,
// //       );
// //     } catch (e) {
// //       ScaffoldMessenger.of(context).showSnackBar(
// //         SnackBar(
// //           content: Text(
// //             "Logout Error : $e",
// //           ),
// //         ),
// //       );
// //     }
// //   }

// //   // =====================================================
// //   // DRAWER ITEM
// //   // =====================================================

// //   Widget drawerItem({
// //     required IconData icon,
// //     required String title,
// //     required VoidCallback onTap,
// //     Color color = Colors.teal,
// //   }) {
// //     return Container(
// //       margin: const EdgeInsets.symmetric(
// //         horizontal: 12,
// //         vertical: 5,
// //       ),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(15),
// //         boxShadow: [
// //           BoxShadow(
// //             color: Colors.black.withOpacity(0.05),
// //             blurRadius: 5,
// //           ),
// //         ],
// //       ),
// //       child: ListTile(
// //         leading: Icon(
// //           icon,
// //           color: color,
// //         ),
// //         title: Text(
// //           title,
// //           style: const TextStyle(
// //             fontSize: 16,
// //             fontWeight: FontWeight.w600,
// //           ),
// //         ),
// //         trailing: const Icon(
// //           Icons.arrow_forward_ios,
// //           size: 16,
// //           color: Colors.grey,
// //         ),
// //         onTap: onTap,
// //       ),
// //     );
// //   }

// //   // =====================================================
// //   // UI
// //   // =====================================================

// //   @override
// //   Widget build(BuildContext context) {
// //     return Drawer(
// //       backgroundColor: const Color(0xffF5F5F5),
// //       child: Column(
// //         children: [

// //           // =================================================
// //           // HEADER
// //           // =================================================

// //           Container(
// //             width: double.infinity,
// //             padding: const EdgeInsets.only(
// //               top: 60,
// //               bottom: 30,
// //             ),
// //             decoration: const BoxDecoration(
// //               color: Colors.teal,
// //               borderRadius: BorderRadius.only(
// //                 bottomLeft: Radius.circular(25),
// //                 bottomRight: Radius.circular(25),
// //               ),
// //             ),
// //             child: Column(
// //               children: [
// //                 CircleAvatar(
// //                   radius: 45,
// //                   backgroundColor: Colors.white,
// //                   child: Image.asset(
// //                     "assets/images/logo.png",
// //                     height: 60,
// //                   ),
// //                 ),
// //                 const SizedBox(
// //                   height: 15,
// //                 ),
// //                 const Text(
// //                   "Tutor Panel",
// //                   style: TextStyle(
// //                     color: Colors.white,
// //                     fontSize: 24,
// //                     fontWeight: FontWeight.bold,
// //                   ),
// //                 ),
// //                 const SizedBox(
// //                   height: 5,
// //                 ),
// //                 const Text(
// //                   "House of Tutor",
// //                   style: TextStyle(
// //                     color: Colors.white70,
// //                     fontSize: 15,
// //                   ),
// //                 ),
// //               ],
// //             ),
// //           ),

// //           const SizedBox(height: 20),

// //           // =================================================
// //           // MENU ITEMS
// //           // =================================================

// //           Expanded(
// //             child: ListView(
// //               padding: EdgeInsets.zero,
// //               children: [

// //                 // =================================================
// //                 // PROFILE
// //                 // =================================================

// //                 drawerItem(
// //                   icon: Icons.person,
// //                   title: "Profile",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorProfile(),
// //                     );
// //                   },
// //                 ),

// //                 // =================================================
// //                 // HISTORY
// //                 // =================================================

// //                 drawerItem(
// //                   icon: Icons.history,
// //                   title: "History",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorHistory(),
// //                     );
// //                   },
// //                 ),

// //                 // =================================================
// //                 // PAYMENT
// //                 // =================================================

// //                 drawerItem(
// //                   icon: Icons.payment,
// //                   title: "Payment",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorPayment(),
// //                     );
// //                   },
// //                 ),

// //                 // =================================================
// //                 // DASHBOARD
// //                 // =================================================

// //                 drawerItem(
// //                   icon: Icons.dashboard,
// //                   title: "Dashboard",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorDashboard(),
// //                     );
// //                   },
// //                 ),

// //                 // =================================================
// //                 // CANCELLED CLASSES
// //                 // =================================================

// //                 drawerItem(
// //                   icon: Icons.cancel_schedule_send,
// //                   title: "Cancelled Classes",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorCancelledClasses(),
// //                     );
// //                   },
// //                 ),

// //                 // =================================================
// //                 // MY COURSES
// //                 // =================================================

// //                 // drawerItem(
// //                 //   icon: Icons.menu_book,
// //                 //   title: "My Courses",
// //                 //   onTap: () {
// //                 //     navigateToPage(
// //                 //       context,
// //                 //       const TutorMyCourses(),
// //                 //     );
// //                 //   },
// //                 // ),

// //                 // =================================================
// //                 // ALL CLASSES
// //                 // =================================================

// //                 drawerItem(
// //                   icon: Icons.menu_book,
// //                   title: "All Classes",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorAllClasses(),
// //                     );
// //                   },
// //                 ),

// //                 // =================================================
// //                 // MY STUDENTS
// //                 // =================================================

// //                 drawerItem(
// //                   icon: Icons.groups,
// //                   title: "My Students",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorMyStudents(),
// //                     );
// //                   },
// //                 ),

// //                 // =================================================
// //                 // Complaint
// //                 // =================================================

// //                 drawerItem(
// //                   icon: Icons.pages,
// //                   title: "Complaint ",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const ComplaintUserScreen(),
// //                     );
// //                   },
// //                 ),
// //                 //class reminders
              
// //                   // =================================================
// //                 // CLASS REMINDERS
// //                 // =================================================

// //                 drawerItem(
// //                   icon: Icons.alarm,
// //                   title: "Class Reminders",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const RemindersScreen(),
// //                     );
// //                   },
// //                 ),
// //                 // =================================================
// //                 // MARK AS DONE
// //                 // =================================================

// //                 drawerItem(
// //                   icon: Icons.feedback,
// //                   title: "Mark As Done",
// //                   onTap: () {
// //                     navigateToPage(
// //                       context,
// //                       const TutorCourseMarkAsDone(),
// //                     );
// //                   },
// //                 ),

// //                 // =================================================
// //                 // TUTOR UNBLOCK REQUEST
// //                 // =================================================
// //                 // NEW DRAWER ITEM
// //                 //
// //                 // You can move this complete section anywhere
// //                 // inside the MENU ITEMS list.
// //                 // =================================================

// //                 // drawerItem(
// //                 //   icon: Icons.lock_open,
// //                 //   title: "Unblock Request",
// //                 //   color: Colors.teal,
// //                 //   onTap: () {
// //                 //     // STEP 1: CLOSE DRAWER
// //                 //     Navigator.pop(context);

// //                 //     // STEP 2: OPEN TUTOR UNBLOCK REQUEST SCREEN
// //                 //     Navigator.push(
// //                 //       context,
// //                 //       MaterialPageRoute(
// //                 //         builder: (_) => const TutorUnblockRequest(),
// //                 //       ),
// //                 //     );
// //                 //   },
// //                 // ),

// //                 // =================================================
// //                 // ADD MORE DRAWER ITEMS HERE
// //                 // =================================================

// //               ],
// //             ),
// //           ),

// //           // =================================================
// //           // LOGOUT BUTTON
// //           // =================================================

// //           Padding(
// //             padding: const EdgeInsets.all(15),
// //             child: SizedBox(
// //               width: double.infinity,
// //               height: 55,
// //               child: ElevatedButton.icon(
// //                 style: ElevatedButton.styleFrom(
// //                   backgroundColor: Colors.red,
// //                   shape: RoundedRectangleBorder(
// //                     borderRadius: BorderRadius.circular(15),
// //                   ),
// //                 ),
// //                 onPressed: () async {
// //                   await logout(context);
// //                 },
// //                 icon: const Icon(
// //                   Icons.logout,
// //                   color: Colors.white,
// //                 ),
// //                 label: const Text(
// //                   "Logout",
// //                   style: TextStyle(
// //                     color: Colors.white,
// //                     fontSize: 18,
// //                     fontWeight: FontWeight.bold,
// //                   ),
// //                 ),
// //               ),
// //             ),
// //           ),

// //           const SizedBox(height: 10),
// //         ],
// //       ),
// //     );
// //   }
// // }


























// // // import 'package:flutter/material.dart';
// // // import 'package:house_of_tutor/TutorCancelledClasses.dart';
// // // import 'package:house_of_tutor/LoginScreen.dart';
// // // import 'package:house_of_tutor/TutorAllClasses.dart';
// // // import 'package:house_of_tutor/TutorMyStudents.dart';
// // // import 'package:house_of_tutor/TutorPayment.dart';
// // // import 'package:house_of_tutor/TutorProfile.dart';
// // // import 'package:house_of_tutor/TutorHistory.dart';
// // // import 'package:house_of_tutor/TutorDashboard.dart';
// // // import 'package:house_of_tutor/TutorCourseMarkAsDone.dart';
// // // //import 'package:house_of_tutor/TutorUploadTranscript.dart';

// // // import 'package:house_of_tutor/services/auth_store.dart';
// // // import 'package:house_of_tutor/services/api_client.dart';

// // // class TutorDrawer extends StatelessWidget {
// // //   const TutorDrawer({
// // //     super.key,
// // //   });

// // //   // =====================================================
// // //   // NAVIGATION
// // //   // =====================================================

// // //   void navigateToPage(
// // //     BuildContext context,
// // //     Widget page,
// // //   ) {
// // //     Navigator.pop(context);

// // //     Future.delayed(
// // //       const Duration(
// // //         milliseconds: 250,
// // //       ),
// // //       () {
// // //         Navigator.pushReplacement(
// // //           context,
// // //           MaterialPageRoute(
// // //             builder: (_) => page,
// // //           ),
// // //         );
// // //       },
// // //     );
// // //   }

// // //   // =====================================================
// // //   // LOGOUT
// // //   // =====================================================

// // //   Future<void> logout(
// // //     BuildContext context,
// // //   ) async {
// // //     try {
// // //       Navigator.pop(context);

// // //       // =========================================
// // //       // BACKEND LOGOUT
// // //       // =========================================

// // //       try {
// // //         await ApiClient.post(
// // //           '/api/Auth/logout',
// // //           {},
// // //         );
// // //       } catch (e) {
// // //         debugPrint(
// // //           "LOGOUT API ERROR : $e",
// // //         );
// // //       }

// // //       // =========================================
// // //       // CLEAR STORAGE
// // //       // =========================================

// // //       await AuthStore.instance.clear();

// // //       // =========================================
// // //       // GO LOGIN
// // //       // =========================================

// // //       Navigator.pushAndRemoveUntil(
// // //         context,
// // //         MaterialPageRoute(
// // //           builder: (_) => const LoginScreen(),
// // //         ),
// // //         (route) => false,
// // //       );
// // //     } catch (e) {
// // //       ScaffoldMessenger.of(context).showSnackBar(
// // //         SnackBar(
// // //           content: Text(
// // //             "Logout Error : $e",
// // //           ),
// // //         ),
// // //       );
// // //     }
// // //   }

// // //   // =====================================================
// // //   // DRAWER ITEM
// // //   // =====================================================

// // //   Widget drawerItem({
// // //     required IconData icon,
// // //     required String title,
// // //     required VoidCallback onTap,
// // //     Color color = Colors.teal,
// // //   }) {
// // //     return Container(
// // //       margin: const EdgeInsets.symmetric(
// // //         horizontal: 12,
// // //         vertical: 5,
// // //       ),
// // //       decoration: BoxDecoration(
// // //         color: Colors.white,
// // //         borderRadius: BorderRadius.circular(15),
// // //         boxShadow: [
// // //           BoxShadow(
// // //             color: Colors.black.withOpacity(0.05),
// // //             blurRadius: 5,
// // //           ),
// // //         ],
// // //       ),
// // //       child: ListTile(
// // //         leading: Icon(
// // //           icon,
// // //           color: color,
// // //         ),
// // //         title: Text(
// // //           title,
// // //           style: const TextStyle(
// // //             fontSize: 16,
// // //             fontWeight: FontWeight.w600,
// // //           ),
// // //         ),
// // //         trailing: const Icon(
// // //           Icons.arrow_forward_ios,
// // //           size: 16,
// // //           color: Colors.grey,
// // //         ),
// // //         onTap: onTap,
// // //       ),
// // //     );
// // //   }

// // //   // =====================================================
// // //   // UI
// // //   // =====================================================

// // //   @override
// // //   Widget build(BuildContext context) {
// // //     return Drawer(
// // //       backgroundColor: const Color(0xffF5F5F5),
// // //       child: Column(
// // //         children: [
// // //           // =================================================
// // //           // HEADER
// // //           // =================================================

// // //           Container(
// // //             width: double.infinity,
// // //             padding: const EdgeInsets.only(
// // //               top: 60,
// // //               bottom: 30,
// // //             ),
// // //             decoration: const BoxDecoration(
// // //               color: Colors.teal,
// // //               borderRadius: BorderRadius.only(
// // //                 bottomLeft: Radius.circular(25),
// // //                 bottomRight: Radius.circular(25),
// // //               ),
// // //             ),
// // //             child: Column(
// // //               children: [
// // //                 CircleAvatar(
// // //                   radius: 45,
// // //                   backgroundColor: Colors.white,
// // //                   child: Image.asset(
// // //                     "assets/images/logo.png",
// // //                     height: 60,
// // //                   ),
// // //                 ),
// // //                 const SizedBox(
// // //                   height: 15,
// // //                 ),
// // //                 const Text(
// // //                   "Tutor Panel",
// // //                   style: TextStyle(
// // //                     color: Colors.white,
// // //                     fontSize: 24,
// // //                     fontWeight: FontWeight.bold,
// // //                   ),
// // //                 ),
// // //                 const SizedBox(
// // //                   height: 5,
// // //                 ),
// // //                 const Text(
// // //                   "House of Tutor",
// // //                   style: TextStyle(
// // //                     color: Colors.white70,
// // //                     fontSize: 15,
// // //                   ),
// // //                 ),
// // //               ],
// // //             ),
// // //           ),

// // //           const SizedBox(height: 20),

// // //           // =================================================
// // //           // MENU ITEMS
// // //           // =================================================

// // //           Expanded(
// // //             child: ListView(
// // //               padding: EdgeInsets.zero,
// // //               children: [
// // //                 // Profile
// // //                 drawerItem(
// // //                   icon: Icons.person,
// // //                   title: "Profile",
// // //                   onTap: () {
// // //                     navigateToPage(
// // //                       context,
// // //                       const TutorProfile(),
// // //                     );
// // //                   },
// // //                 ),

// // //                 // History
// // //                 drawerItem(
// // //                   icon: Icons.history,
// // //                   title: "History",
// // //                   onTap: () {
// // //                     navigateToPage(
// // //                       context,
// // //                       const TutorHistory(),
// // //                     );
// // //                   },
// // //                 ),

// // //                 drawerItem(
// // //                   icon: Icons.payment,
// // //                   title: "Payment",
// // //                   onTap: () {
// // //                     navigateToPage(
// // //                       context,
// // //                       const TutorPayment(),
// // //                     );
// // //                   },
// // //                 ),

// // //                 // Dashboard
// // //                 drawerItem(
// // //                   icon: Icons.dashboard,
// // //                   title: "Dashboard",
// // //                   onTap: () {
// // //                     navigateToPage(
// // //                       context,
// // //                       const TutorDashboard(),
// // //                     );
// // //                   },
// // //                 ),

// // //                 // Cancelled Classes
// // //                 drawerItem(
// // //                   icon: Icons.cancel_schedule_send,
// // //                   title: "Cancelled Classes",
// // //                   onTap: () {
// // //                     navigateToPage(
// // //                       context,
// // //                       const TutorCancelledClasses(),
// // //                     );
// // //                   },
// // //                 ),

// // //                 // My Courses
// // //                 // drawerItem(
// // //                 //   icon: Icons.menu_book,
// // //                 //   title: "My Courses",
// // //                 //   onTap: () {
// // //                 //     navigateToPage(
// // //                 //       context,
// // //                 //       const TutorMyCourses(),
// // //                 //     );
// // //                 //   },
// // //                 // ),

// // //                 // All Classes
// // //                 drawerItem(
// // //                   icon: Icons.menu_book,
// // //                   title: "All Classes",
// // //                   onTap: () {
// // //                     navigateToPage(
// // //                       context,
// // //                       const TutorAllClasses(),
// // //                     );
// // //                   },
// // //                 ),

// // //                 // My Students
// // //                 drawerItem(
// // //                   icon: Icons.groups,
// // //                   title: "My Students",
// // //                   onTap: () {
// // //                     navigateToPage(
// // //                       context,
// // //                       const TutorMyStudents(),
// // //                     );
// // //                   },
// // //                 ),

// // //                 // Transcript
// // //                 // drawerItem(
// // //                 //   icon: Icons.pages,
// // //                 //   title: "Transcript",
// // //                 //   onTap: () {
// // //                 //     navigateToPage(
// // //                 //       context,
// // //                 //       const TutorUploadTranscript(),
// // //                 //     );
// // //                 //   },
// // //                 // ),

// // //                 // Mark As Done
// // //                 drawerItem(
// // //                   icon: Icons.feedback,
// // //                   title: "Mark As Done",
// // //                   onTap: () {
// // //                     navigateToPage(
// // //                       context,
// // //                       const TutorCourseMarkAsDone(),
// // //                     );
// // //                   },
// // //                 ),
// // //               ],
// // //             ),
// // //           ),

// // //           // =================================================
// // //           // LOGOUT BUTTON
// // //           // =================================================

// // //           Padding(
// // //             padding: const EdgeInsets.all(15),
// // //             child: SizedBox(
// // //               width: double.infinity,
// // //               height: 55,
// // //               child: ElevatedButton.icon(
// // //                 style: ElevatedButton.styleFrom(
// // //                   backgroundColor: Colors.red,
// // //                   shape: RoundedRectangleBorder(
// // //                     borderRadius: BorderRadius.circular(15),
// // //                   ),
// // //                 ),
// // //                 onPressed: () async {
// // //                   await logout(
// // //                     context,
// // //                   );
// // //                 },
// // //                 icon: const Icon(
// // //                   Icons.logout,
// // //                   color: Colors.white,
// // //                 ),
// // //                 label: const Text(
// // //                   "Logout",
// // //                   style: TextStyle(
// // //                     color: Colors.white,
// // //                     fontSize: 18,
// // //                     fontWeight: FontWeight.bold,
// // //                   ),
// // //                 ),
// // //               ),
// // //             ),
// // //           ),

// // //           const SizedBox(height: 10),
// // //         ],
// // //       ),
// // //     );
// // //   }
// // // }