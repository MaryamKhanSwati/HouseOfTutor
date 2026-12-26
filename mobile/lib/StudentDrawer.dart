import 'package:flutter/material.dart';
import 'package:house_of_tutor/ChangePasswordScreen.dart';
import 'package:house_of_tutor/Announcements.dart';
import 'package:house_of_tutor/StudyGroupFees.dart';
import 'package:house_of_tutor/StudentAttendanceVerify.dart';
import 'package:house_of_tutor/StudentAssessments.dart';
import 'package:house_of_tutor/ComplaintUserScreen.dart';
import 'package:house_of_tutor/LoginScreen.dart';
import 'package:house_of_tutor/MakeupClassList.dart';
import 'package:house_of_tutor/RemindersScreen.dart';
import 'package:house_of_tutor/StudentAttendance.dart';
import 'package:house_of_tutor/StudentGroup.dart';
import 'package:house_of_tutor/StudentPerformanceScreen.dart';
import 'package:house_of_tutor/StudentProfile.dart';
import 'package:house_of_tutor/StudentTodayClasses.dart';
import 'package:house_of_tutor/StudentMyTutor.dart';
import 'package:house_of_tutor/StudentHistory.dart';
import 'package:house_of_tutor/StudentFavouriteTutors.dart';
import 'package:house_of_tutor/StudentFriendList.dart';
import 'package:house_of_tutor/StudentMyFee.dart';
import 'package:house_of_tutor/ClassCancellationRequestsScreen.dart';
import 'package:house_of_tutor/services/attendance_service.dart';
//import 'package:house_of_tutor/studentunblockrequest.dart';

class StudentDrawer extends StatelessWidget {
  const StudentDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: const Color(0xFFF8FAFC),

      child: SafeArea(
        child: Column(
          children: [

            // =========================================================
            // HEADER SECTION
            // =========================================================
            Container(
              padding: const EdgeInsets.fromLTRB(
                20,
                24,
                20,
                20,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF249688),
                    Color(0xFF00796B),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),

              child: Row(
                children: [

                  // ===================================================
                  // LOGO
                  // ===================================================
                  Container(
                    width: 54,
                    height: 54,

                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),

                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),

                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),

                      child: Image.asset(
                        'assets/images/logo.png',
                        fit: BoxFit.contain,

                        errorBuilder: (context, error, stackTrace) {
                          return const Icon(
                            Icons.school,
                            size: 28,
                            color: Color(0xFF249688),
                          );
                        },
                      ),
                    ),
                  ),

                  const SizedBox(width: 14),

                  // ===================================================
                  // TITLE
                  // ===================================================
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "House of Tutor",
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                            letterSpacing: -0.3,
                          ),
                        ),

                        SizedBox(height: 3),

                        Text(
                          "Student Portal",
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ===================================================
                  // CLOSE BUTTON
                  // ===================================================
                  InkWell(
                    onTap: () => Navigator.pop(context),

                    borderRadius: BorderRadius.circular(12),

                    child: Container(
                      width: 38,
                      height: 38,

                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),

                      child: const Icon(
                        Icons.close,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // =========================================================
            // NAVIGATION MENU LIST
            // =========================================================
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 20,
                ),

                children: [

                  // ===================================================
                  // MAIN MENU TITLE
                  // ===================================================
                  const Padding(
                    padding: EdgeInsets.only(
                      left: 8,
                      bottom: 12,
                    ),

                    child: Text(
                      "MAIN MENU",
                      style: TextStyle(
                        color: Color(0xFF8D9BAE),
                        letterSpacing: 1.2,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),

                  // ===================================================
                  // MY PROFILE
                  // ===================================================
                  _buildDrawerTile(
                    context,
                    icon: Icons.person_outline_rounded,
                    title: "My Profile",
                    subtitle: "View and edit your details",

                    onTap: () {
                      Navigator.pop(context);

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentProfile(),
                        ),
                      );
                    },
                  ),

                  // ===================================================
                  // MY TUTOR
                  // ===================================================
                  _buildDrawerTile(
                    context,
                    icon: Icons.school_outlined,
                    title: "My Tutor",
                    subtitle: "View your assigned tutor",

                    onTap: () {
                      Navigator.pop(context);

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentMyTutor(),
                        ),
                      );
                    },
                  ),

                  // ===================================================
                  // FAVOURITE TUTORS
                  // ===================================================
                  _buildDrawerTile(
                    context,
                    icon: Icons.favorite_border_rounded,
                    title: "Favourite Tutors",
                    subtitle: "Tutors you saved with the heart icon",

                    onTap: () {
                      Navigator.pop(context);

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentFavouriteTutors(),
                        ),
                      );
                    },
                  ),

                  // ===================================================
                  // CANCELLATION REQUESTS
                  // ===================================================
                  _buildDrawerTile(
                    context,
                    icon: Icons.event_busy_outlined,
                    title: "Cancellation Requests",
                    subtitle: "View decisions on class cancellations",
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(
                        builder: (_) => const ClassCancellationRequestsScreen(isTutor: false),
                      ));
                    },
                  ),

                  // ===================================================
                  // TODAY CLASSES
                  // ===================================================
                  _buildDrawerTile(
                    context,
                    icon: Icons.calendar_today_outlined,
                    title: "Today Classes",
                    subtitle: "Manage your active schedule",

                    onTap: () {
                      Navigator.pop(context);

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentTodayClasses(),
                        ),
                      );
                    },
                  ),

                  // ===================================================
                  // STUDENT GROUP
                  // ===================================================
                  _buildDrawerTile(
                    context,
                    icon: Icons.group,
                    title: "Student Group",
                    subtitle: "Student group",

                    onTap: () {
                      Navigator.pop(context);

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentGroup(),
                        ),
                      );
                    },
                  ),

                  // ===================================================
                  // MY PERFORMANCE
                  // ===================================================
                  _buildDrawerTile(
                    context,
                    icon: Icons.quiz_outlined,
                    title: "Assessments & Results",
                    subtitle: "Assignments, marks and progress",
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentAssessments(),
                        ),
                      );
                    },
                  ),

                  _buildDrawerTile(
                    context,
                    icon: Icons.insights,
                    title: "My Performance",
                    subtitle: "Attendance, marks and learning progress",

                    onTap: () {
                      Navigator.pop(context);

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentPerformanceScreen(),
                        ),
                      );
                    },
                  ),

                  // ===================================================
                  // MY ATTENDANCE
                  // ===================================================
                  _buildDrawerTile(
                    context,
                    icon: Icons.fact_check_outlined,
                    title: "My Attendance",
                    subtitle: "Attendance and missed topics",

                    onTap: () {
                      Navigator.pop(context);

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentAttendance(),
                        ),
                      );
                    },
                  ),

                  // ===================================================
                  // MAKE-UP CLASSES
                  // ===================================================
                  _buildDrawerTile(
                    context,
                    icon: Icons.event_repeat,
                    title: "Make-Up Classes",
                    subtitle: "Extra classes for missed topics",

                    onTap: () {
                      Navigator.pop(context);

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const MakeupClassList(role: AttendanceRole.student),
                        ),
                      );
                    },
                  ),

                  _buildDrawerTile(
                    context,
                    icon: Icons.how_to_reg_outlined,
                    title: "Confirm Attendance",
                    subtitle: "Accept or reject your attendance",
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const StudentAttendanceVerify()),
                      );
                    },
                  ),

                  _buildDrawerTile(
                    context,
                    icon: Icons.receipt_long_outlined,
                    title: "Study Group Fees",
                    subtitle: "Fees of your study groups",
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const StudyGroupFees()),
                      );
                    },
                  ),

                  _buildDrawerTile(
                    context,
                    icon: Icons.campaign_outlined,
                    title: "Announcements",
                    subtitle: "Notices from House of Tutor",
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const AnnouncementsScreen()),
                      );
                    },
                  ),

                  _buildDrawerTile(
                    context,
                    icon: Icons.lock_outline,
                    title: "Change Password",
                    subtitle: "Choose a new password",
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const ChangePasswordScreen()),
                      );
                    },
                  ),


                  // ===================================================
                  // SESSION HISTORY
                  // ===================================================
                  _buildDrawerTile(
                    context,
                    icon: Icons.history_rounded,
                    title: "Session History",
                    subtitle: "Past sessions and records",

                    onTap: () {
                      Navigator.pop(context);

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentHistory(),
                        ),
                      );
                    },
                  ),

             _buildDrawerTile(
                    context,
                    icon: Icons.history_rounded,
                    title: "Complaint",
                    subtitle: "Complaint System",

                    onTap: () {
                      Navigator.pop(context);

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ComplaintUserScreen(),
                        ),
                      );
                    },
                  ),
                  
                  //Reminder
                                    // ===================================================
                  // CLASS REMINDERS
                  // ===================================================
                  _buildDrawerTile(
                    context,
                    icon: Icons.alarm_outlined,
                    title: "Class Reminders",
                    subtitle: "Reminders 15 min before class",

                    onTap: () {
                      Navigator.pop(context);

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const RemindersScreen(),
                        ),
                      );
                    },
                  ),
                  // ===================================================
                  // FRIEND LIST
                  // ===================================================
                  _buildDrawerTile(
                    context,
                    icon: Icons.people_alt_outlined,
                    title: "Friend List",
                    subtitle: "View and manage your friends",

                    onTap: () {
                      // Close the drawer
                      Navigator.pop(context);

                      // Open Friend List screen
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentFriendList(),
                        ),
                      );
                    },
                  ),

                  // ===================================================
                  // MY FEE
                  // ===================================================
                  _buildDrawerTile(
                    context,
                    icon: Icons.payments_outlined,
                    title: "My Fee",
                    subtitle: "View and manage your fee",

                    onTap: () {
                      // Close drawer
                      Navigator.pop(context);

                      // Open My Fee screen
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const StudentMyFee(),
                        ),
                      );
                    },
                  ),

                  // ===================================================
                  // STUDENT UNBLOCK REQUEST
                  // ===================================================
                  // NEW DRAWER ITEM
                  // You can easily move this item to another position
                  // by moving this complete _buildDrawerTile section.
                  // ===================================================
                  // _buildDrawerTile(
                  //   context,
                  //   icon: Icons.lock_open,
                  //   title: "Unblock Request",
                  //   subtitle: "Request Admin to unblock your account",

                  //   onTap: () {
                  //     // STEP 1: CLOSE DRAWER
                  //     Navigator.pop(context);

                  //     // STEP 2: OPEN STUDENT UNBLOCK REQUEST SCREEN
                  //     Navigator.push(
                  //       context,
                  //       MaterialPageRoute(
                  //         builder: (_) => const StudentUnblockRequest(),
                  //       ),
                  //     );
                  //   },
                  // ),

                ],
              ),
            ),

            // =========================================================
            // LOGOUT BUTTON SECTION
            // =========================================================
            Padding(
              padding: const EdgeInsets.fromLTRB(
                16,
                0,
                16,
                24,
              ),

              child: SizedBox(
                width: double.infinity,
                height: 50,

                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFFE53935),

                    side: const BorderSide(
                      color: Color(0xFFFEE2E2),
                      width: 1.5,
                    ),

                    elevation: 0,

                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),

                  icon: const Icon(
                    Icons.logout_rounded,
                    size: 20,
                  ),

                  label: const Text(
                    "Log Out",
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),

                  // =================================================
                  // LOGOUT
                  // =================================================
                  onPressed: () {
                    showDialog(
                      context: context,

                      builder: (dialogContext) {
                        return AlertDialog(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),

                          title: const Text(
                            "Log Out",
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 18,
                            ),
                          ),

                          content: const Text(
                            "Are you sure you want to log out from your account?",
                            style: TextStyle(
                              color: Color(0xFF526174),
                              fontSize: 14,
                            ),
                          ),

                          actionsPadding: const EdgeInsets.fromLTRB(
                            20,
                            0,
                            20,
                            20,
                          ),

                          actions: [

                            // ========================================
                            // CANCEL BUTTON
                            // ========================================
                            TextButton(
                              onPressed: () {
                                Navigator.pop(dialogContext);
                              },

                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFF526174),
                              ),

                              child: const Text(
                                "Cancel",
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),

                            // ========================================
                            // LOGOUT CONFIRM BUTTON
                            // ========================================
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFE53935),
                                foregroundColor: Colors.white,
                                elevation: 0,

                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),

                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                              ),

                              onPressed: () {
                                // Close dialog
                                Navigator.pop(dialogContext);

                                // Go to Login Screen
                                // Remove all previous screens
                                Navigator.pushAndRemoveUntil(
                                  context,

                                  MaterialPageRoute(
                                    builder: (_) => const LoginScreen(),
                                  ),

                                  (route) => false,
                                );
                              },

                              child: const Text(
                                "Log Out",
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================
  // REUSABLE DRAWER TILE
  // =========================================================
  Widget _buildDrawerTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(
        bottom: 10,
      ),

      child: Material(
        color: Colors.white,
        elevation: 0,

        borderRadius: BorderRadius.circular(14),

        child: InkWell(
          borderRadius: BorderRadius.circular(14),

          onTap: onTap,

          child: Container(
            padding: const EdgeInsets.all(12),

            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),

              border: Border.all(
                color: const Color(0xFFE2E8F0),
                width: 1,
              ),
            ),

            child: Row(
              children: [

                // =================================================
                // MENU ICON
                // =================================================
                Container(
                  width: 44,
                  height: 44,

                  decoration: BoxDecoration(
                    color: const Color(0xFF249688).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),

                  child: Icon(
                    icon,
                    color: const Color(0xFF249688),
                    size: 22,
                  ),
                ),

                const SizedBox(width: 14),

                // =================================================
                // TITLE + SUBTITLE
                // =================================================
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      Text(
                        title,

                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF07152E),
                        ),
                      ),

                      const SizedBox(height: 2),

                      Text(
                        subtitle,

                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF68778A),
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),

                // =================================================
                // ARROW
                // =================================================
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF9AA8BA),
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


























// import 'package:flutter/material.dart';

// import 'package:house_of_tutor/LoginScreen.dart';
// import 'package:house_of_tutor/StudentGroup.dart';
// import 'package:house_of_tutor/StudentProfile.dart';
// import 'package:house_of_tutor/StudentTodayClasses.dart';
// import 'package:house_of_tutor/StudentMyTutor.dart';
// import 'package:house_of_tutor/StudentHistory.dart';
// import 'package:house_of_tutor/StudentFriendList.dart';
// import 'package:house_of_tutor/StudentMyFee.dart';

// class StudentDrawer extends StatelessWidget {
// const StudentDrawer({super.key});

// @override
// Widget build(BuildContext context) {
// return Drawer(
// backgroundColor: const Color(0xFFF8FAFC),

//   child: SafeArea(
//     child: Column(
//       children: [
//         // =========================================================
//         // HEADER SECTION
//         // =========================================================
//         Container(
//           padding: const EdgeInsets.fromLTRB(
//             20,
//             24,
//             20,
//             20,
//           ),
//           decoration: const BoxDecoration(
//             gradient: LinearGradient(
//               colors: [
//                 Color(0xFF249688),
//                 Color(0xFF00796B),
//               ],
//               begin: Alignment.topLeft,
//               end: Alignment.bottomRight,
//             ),
//           ),

//           child: Row(
//             children: [
//               // ===================================================
//               // LOGO
//               // ===================================================
//               Container(
//                 width: 54,
//                 height: 54,

//                 decoration: BoxDecoration(
//                   color: Colors.white,
//                   borderRadius:
//                       BorderRadius.circular(14),

//                   boxShadow: [
//                     BoxShadow(
//                       color: Colors.black
//                           .withOpacity(0.08),
//                       blurRadius: 8,
//                       offset: const Offset(0, 3),
//                     ),
//                   ],
//                 ),

//                 child: ClipRRect(
//                   borderRadius:
//                       BorderRadius.circular(14),

//                   child: Image.asset(
//                     'assets/images/logo.png',
//                     fit: BoxFit.contain,

//                     errorBuilder:
//                         (context, error, stackTrace) {
//                       return const Icon(
//                         Icons.school,
//                         size: 28,
//                         color: Color(0xFF249688),
//                       );
//                     },
//                   ),
//                 ),
//               ),

//               const SizedBox(width: 14),

//               // ===================================================
//               // TITLE
//               // ===================================================
//               const Expanded(
//                 child: Column(
//                   crossAxisAlignment:
//                       CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       "House of Tutor",
//                       style: TextStyle(
//                         color: Colors.white,
//                         fontWeight: FontWeight.w800,
//                         fontSize: 18,
//                         letterSpacing: -0.3,
//                       ),
//                     ),

//                     SizedBox(height: 3),

//                     Text(
//                       "Student Portal",
//                       style: TextStyle(
//                         color: Colors.white70,
//                         fontSize: 13,
//                         fontWeight: FontWeight.w500,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),

//               // ===================================================
//               // CLOSE BUTTON
//               // ===================================================
//               InkWell(
//                 onTap: () => Navigator.pop(context),

//                 borderRadius:
//                     BorderRadius.circular(12),

//                 child: Container(
//                   width: 38,
//                   height: 38,

//                   decoration: BoxDecoration(
//                     color:
//                         Colors.white.withOpacity(0.15),
//                     borderRadius:
//                         BorderRadius.circular(12),
//                   ),

//                   child: const Icon(
//                     Icons.close,
//                     color: Colors.white,
//                     size: 20,
//                   ),
//                 ),
//               ),
//             ],
//           ),
//         ),

//         // =========================================================
//         // NAVIGATION MENU LIST
//         // =========================================================
//         Expanded(
//           child: ListView(
//             padding: const EdgeInsets.symmetric(
//               horizontal: 16,
//               vertical: 20,
//             ),

//             children: [
//               // ===================================================
//               // MAIN MENU TITLE
//               // ===================================================
//               const Padding(
//                 padding: EdgeInsets.only(
//                   left: 8,
//                   bottom: 12,
//                 ),

//                 child: Text(
//                   "MAIN MENU",
//                   style: TextStyle(
//                     color: Color(0xFF8D9BAE),
//                     letterSpacing: 1.2,
//                     fontSize: 11,
//                     fontWeight: FontWeight.w700,
//                   ),
//                 ),
//               ),

//               // ===================================================
//               // MY PROFILE
//               // ===================================================
//               _buildDrawerTile(
//                 context,
//                 icon: Icons.person_outline_rounded,
//                 title: "My Profile",
//                 subtitle:
//                     "View and edit your details",

//                 onTap: () {
//                   Navigator.pop(context);

//                   Navigator.push(
//                     context,
//                     MaterialPageRoute(
//                       builder: (_) =>
//                           const StudentProfile(),
//                     ),
//                   );
//                 },
//               ),

//               // ===================================================
//               // MY TUTOR
//               // ===================================================
//               _buildDrawerTile(
//                 context,
//                 icon: Icons.school_outlined,
//                 title: "My Tutor",
//                 subtitle:
//                     "View your assigned tutor",

//                 onTap: () {
//                   Navigator.pop(context);

//                   Navigator.push(
//                     context,
//                     MaterialPageRoute(
//                       builder: (_) =>
//                           const StudentMyTutor(),
//                     ),
//                   );
//                 },
//               ),

//               // ===================================================
//               // TODAY CLASSES
//               // ===================================================
//               _buildDrawerTile(
//                 context,
//                 icon: Icons.calendar_today_outlined,
//                 title: "Today Classes",
//                 subtitle:
//                     "Manage your active schedule",

//                 onTap: () {
//                   Navigator.pop(context);

//                   Navigator.push(
//                     context,
//                     MaterialPageRoute(
//                       builder: (_) =>
//                           const StudentTodayClasses(),
//                     ),
//                   );
//                 },
//               ),
//               // student group
//               _buildDrawerTile(
//                 context,
//                 icon: Icons.group,
//                 title: "Student Group",
//                 subtitle:
//                     "Student group",

//                 onTap: () {
//                   Navigator.pop(context);

//                   Navigator.push(
//                     context,
//                     MaterialPageRoute(
//                       builder: (_) =>
//                           const StudentGroup(),
//                     ),
//                   );
//                 },
//               ),
//               // ===================================================
//               // SESSION HISTORY
//               // ===================================================
//               _buildDrawerTile(
//                 context,
//                 icon: Icons.history_rounded,
//                 title: "Session History",
//                 subtitle:
//                     "Past sessions and records",

//                 onTap: () {
//                   Navigator.pop(context);

//                   Navigator.push(
//                     context,
//                     MaterialPageRoute(
//                       builder: (_) =>
//                           const StudentHistory(),
//                     ),
//                   );
//                 },
//               ),

//               // ===================================================
//               // FRIEND LIST
//               // ===================================================
//               // When student clicks this item:
//               // 1. Drawer closes
//               // 2. StudentFriendList screen opens
//                _buildDrawerTile(
//                context,
//                 icon: Icons.people_alt_outlined,
//                 title: "Friend List",
//                 subtitle:
//                    "View and manage your friends",

//                 onTap: () {
//                   // Close the drawer
//                   Navigator.pop(context);

//                   // Open Friend List screen
//                   Navigator.push(
//                     context,
//                     MaterialPageRoute(
//                       builder: (_) =>
//                           const StudentFriendList(),
//                     ),
//                   );
//                 },
//               ),

//               // ===================================================
//               // MY FEE
//               // ===================================================
//               _buildDrawerTile(
//                 context,
//                 icon: Icons.payments_outlined,
//                 title: "My Fee",
//                 subtitle:
//                     "View and manage your fee",

//                 onTap: () {
//                   // Close drawer
//                   Navigator.pop(context);

//                   // Open My Fee screen
//                   Navigator.push(
//                     context,
//                     MaterialPageRoute(
//                       builder: (_) =>
//                           const StudentMyFee(),
//                     ),
//                   );
//                 },
//               ),
//             ],
//           ),
//         ),

//         // =========================================================
//         // LOGOUT BUTTON SECTION
//         // =========================================================
//         Padding(
//           padding: const EdgeInsets.fromLTRB(
//             16,
//             0,
//             16,
//             24,
//           ),

//           child: SizedBox(
//             width: double.infinity,
//             height: 50,

//             child: OutlinedButton.icon(
//               style: OutlinedButton.styleFrom(
//                 backgroundColor: Colors.white,
//                 foregroundColor:
//                     const Color(0xFFE53935),

//                 side: const BorderSide(
//                   color: Color(0xFFFEE2E2),
//                   width: 1.5,
//                 ),

//                 elevation: 0,

//                 shape:
//                     RoundedRectangleBorder(
//                   borderRadius:
//                       BorderRadius.circular(14),
//                 ),
//               ),

//               icon: const Icon(
//                 Icons.logout_rounded,
//                 size: 20,
//               ),

//               label: const Text(
//                 "Log Out",
//                 style: TextStyle(
//                   fontSize: 15,
//                   fontWeight: FontWeight.w600,
//                 ),
//               ),

//               // =================================================
//               // LOGOUT
//               // =================================================
//               onPressed: () {
//                 showDialog(
//                   context: context,

//                   builder: (dialogContext) {
//                     return AlertDialog(
//                       shape:
//                           RoundedRectangleBorder(
//                         borderRadius:
//                             BorderRadius.circular(20),
//                       ),

//                       title: const Text(
//                         "Log Out",
//                         style: TextStyle(
//                           fontWeight:
//                               FontWeight.w700,
//                           fontSize: 18,
//                         ),
//                       ),

//                       content: const Text(
//                         "Are you sure you want to log out from your account?",
//                         style: TextStyle(
//                           color:
//                               Color(0xFF526174),
//                           fontSize: 14,
//                         ),
//                       ),

//                       actionsPadding:
//                           const EdgeInsets.fromLTRB(
//                         20,
//                         0,
//                         20,
//                         20,
//                       ),

//                       actions: [
//                         // ========================================
//                         // CANCEL BUTTON
//                         // ========================================
//                         TextButton(
//                           onPressed: () {
//                             Navigator.pop(
//                               dialogContext,
//                             );
//                           },

//                           style:
//                               TextButton.styleFrom(
//                             foregroundColor:
//                                 const Color(
//                                     0xFF526174),
//                           ),

//                           child: const Text(
//                             "Cancel",
//                             style: TextStyle(
//                               fontWeight:
//                                   FontWeight.w600,
//                             ),
//                           ),
//                         ),

//                         // ========================================
//                         // LOGOUT CONFIRM BUTTON
//                         // ========================================
//                         ElevatedButton(
//                           style:
//                               ElevatedButton.styleFrom(
//                             backgroundColor:
//                                 const Color(
//                                     0xFFE53935),

//                             foregroundColor:
//                                 Colors.white,

//                             elevation: 0,

//                             shape:
//                                 RoundedRectangleBorder(
//                               borderRadius:
//                                   BorderRadius.circular(
//                                 10,
//                               ),
//                             ),

//                             padding:
//                                 const EdgeInsets
//                                     .symmetric(
//                               horizontal: 16,
//                               vertical: 10,
//                             ),
//                           ),

//                           onPressed: () {
//                             // Close dialog
//                             Navigator.pop(
//                               dialogContext,
//                             );

//                             // Go to Login Screen
//                             // Remove all previous screens
//                             Navigator
//                                 .pushAndRemoveUntil(
//                               context,

//                               MaterialPageRoute(
//                                 builder: (_) =>
//                                     const LoginScreen(),
//                               ),

//                               (route) => false,
//                             );
//                           },

//                           child: const Text(
//                             "Log Out",
//                             style: TextStyle(
//                               fontWeight:
//                                   FontWeight.w600,
//                             ),
//                           ),
//                         ),
//                       ],
//                     );
//                   },
//                 );
//               },
//             ),
//           ),
//         ),
//       ],
//     ),
//   ),
// );

// }

// // =========================================================
// // REUSABLE DRAWER TILE
// // =========================================================

// Widget _buildDrawerTile(
// BuildContext context, {
// required IconData icon,
// required String title,
// required String subtitle,
// required VoidCallback onTap,
// }) {
// return Padding(
// padding: const EdgeInsets.only(
// bottom: 10,
// ),


//   child: Material(
//     color: Colors.white,
//     elevation: 0,

//     borderRadius:
//         BorderRadius.circular(14),

//     child: InkWell(
//       borderRadius:
//           BorderRadius.circular(14),

//       onTap: onTap,

//       child: Container(
//         padding:
//             const EdgeInsets.all(12),

//         decoration: BoxDecoration(
//           borderRadius:
//               BorderRadius.circular(14),

//           border: Border.all(
//             color:
//                 const Color(0xFFE2E8F0),
//             width: 1,
//           ),
//         ),

//         child: Row(
//           children: [
//             // =================================================
//             // MENU ICON
//             // =================================================
//             Container(
//               width: 44,
//               height: 44,

//               decoration: BoxDecoration(
//                 color: const Color(
//                   0xFF249688,
//                 ).withOpacity(0.1),

//                 borderRadius:
//                     BorderRadius.circular(12),
//               ),

//               child: Icon(
//                 icon,
//                 color:
//                     const Color(0xFF249688),
//                 size: 22,
//               ),
//             ),

//             const SizedBox(width: 14),

//             // =================================================
//             // TITLE + SUBTITLE
//             // =================================================
//             Expanded(
//               child: Column(
//                 crossAxisAlignment:
//                     CrossAxisAlignment.start,

//                 children: [
//                   Text(
//                     title,

//                     style:
//                         const TextStyle(
//                       fontSize: 15,
//                       fontWeight:
//                           FontWeight.w700,
//                       color:
//                           Color(0xFF07152E),
//                     ),
//                   ),

//                   const SizedBox(height: 2),

//                   Text(
//                     subtitle,

//                     style:
//                         const TextStyle(
//                       fontSize: 12,
//                       color:
//                           Color(0xFF68778A),
//                       fontWeight:
//                           FontWeight.w400,
//                     ),
//                   ),
//                 ],
//               ),
//             ),

//             // =================================================
//             // ARROW
//             // =================================================
//             const Icon(
//               Icons.chevron_right_rounded,
//               color:
//                   Color(0xFF9AA8BA),
//               size: 20,
//             ),
//           ],
//         ),
//       ),
//     ),
//   ),
// );
// }
// }






















// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/ComplaintUserScreen.dart';
// import 'package:house_of_tutor/LoginScreen.dart';
// import 'package:house_of_tutor/RemindersScreen.dart';
// import 'package:house_of_tutor/StudentGroup.dart';
// import 'package:house_of_tutor/StudentProfile.dart';
// import 'package:house_of_tutor/StudentTodayClasses.dart';
// import 'package:house_of_tutor/StudentMyTutor.dart';
// import 'package:house_of_tutor/StudentHistory.dart';
// import 'package:house_of_tutor/StudentFriendList.dart';
// import 'package:house_of_tutor/StudentMyFee.dart';
// //import 'package:house_of_tutor/studentunblockrequest.dart';

// class StudentDrawer extends StatelessWidget {
//   const StudentDrawer({super.key});

//   @override
//   Widget build(BuildContext context) {
//     return Drawer(
//       backgroundColor: const Color(0xFFF8FAFC),

//       child: SafeArea(
//         child: Column(
//           children: [

//             // =========================================================
//             // HEADER SECTION
//             // =========================================================
//             Container(
//               padding: const EdgeInsets.fromLTRB(
//                 20,
//                 24,
//                 20,
//                 20,
//               ),
//               decoration: const BoxDecoration(
//                 gradient: LinearGradient(
//                   colors: [
//                     Color(0xFF249688),
//                     Color(0xFF00796B),
//                   ],
//                   begin: Alignment.topLeft,
//                   end: Alignment.bottomRight,
//                 ),
//               ),

//               child: Row(
//                 children: [

//                   // ===================================================
//                   // LOGO
//                   // ===================================================
//                   Container(
//                     width: 54,
//                     height: 54,

//                     decoration: BoxDecoration(
//                       color: Colors.white,
//                       borderRadius: BorderRadius.circular(14),

//                       boxShadow: [
//                         BoxShadow(
//                           color: Colors.black.withOpacity(0.08),
//                           blurRadius: 8,
//                           offset: const Offset(0, 3),
//                         ),
//                       ],
//                     ),

//                     child: ClipRRect(
//                       borderRadius: BorderRadius.circular(14),

//                       child: Image.asset(
//                         'assets/images/logo.png',
//                         fit: BoxFit.contain,

//                         errorBuilder: (context, error, stackTrace) {
//                           return const Icon(
//                             Icons.school,
//                             size: 28,
//                             color: Color(0xFF249688),
//                           );
//                         },
//                       ),
//                     ),
//                   ),

//                   const SizedBox(width: 14),

//                   // ===================================================
//                   // TITLE
//                   // ===================================================
//                   const Expanded(
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         Text(
//                           "House of Tutor",
//                           style: TextStyle(
//                             color: Colors.white,
//                             fontWeight: FontWeight.w800,
//                             fontSize: 18,
//                             letterSpacing: -0.3,
//                           ),
//                         ),

//                         SizedBox(height: 3),

//                         Text(
//                           "Student Portal",
//                           style: TextStyle(
//                             color: Colors.white70,
//                             fontSize: 13,
//                             fontWeight: FontWeight.w500,
//                           ),
//                         ),
//                       ],
//                     ),
//                   ),

//                   // ===================================================
//                   // CLOSE BUTTON
//                   // ===================================================
//                   InkWell(
//                     onTap: () => Navigator.pop(context),

//                     borderRadius: BorderRadius.circular(12),

//                     child: Container(
//                       width: 38,
//                       height: 38,

//                       decoration: BoxDecoration(
//                         color: Colors.white.withOpacity(0.15),
//                         borderRadius: BorderRadius.circular(12),
//                       ),

//                       child: const Icon(
//                         Icons.close,
//                         color: Colors.white,
//                         size: 20,
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//             ),

//             // =========================================================
//             // NAVIGATION MENU LIST
//             // =========================================================
//             Expanded(
//               child: ListView(
//                 padding: const EdgeInsets.symmetric(
//                   horizontal: 16,
//                   vertical: 20,
//                 ),

//                 children: [

//                   // ===================================================
//                   // MAIN MENU TITLE
//                   // ===================================================
//                   const Padding(
//                     padding: EdgeInsets.only(
//                       left: 8,
//                       bottom: 12,
//                     ),

//                     child: Text(
//                       "MAIN MENU",
//                       style: TextStyle(
//                         color: Color(0xFF8D9BAE),
//                         letterSpacing: 1.2,
//                         fontSize: 11,
//                         fontWeight: FontWeight.w700,
//                       ),
//                     ),
//                   ),

//                   // ===================================================
//                   // MY PROFILE
//                   // ===================================================
//                   _buildDrawerTile(
//                     context,
//                     icon: Icons.person_outline_rounded,
//                     title: "My Profile",
//                     subtitle: "View and edit your details",

//                     onTap: () {
//                       Navigator.pop(context);

//                       Navigator.push(
//                         context,
//                         MaterialPageRoute(
//                           builder: (_) => const StudentProfile(),
//                         ),
//                       );
//                     },
//                   ),

//                   // ===================================================
//                   // MY TUTOR
//                   // ===================================================
//                   _buildDrawerTile(
//                     context,
//                     icon: Icons.school_outlined,
//                     title: "My Tutor",
//                     subtitle: "View your assigned tutor",

//                     onTap: () {
//                       Navigator.pop(context);

//                       Navigator.push(
//                         context,
//                         MaterialPageRoute(
//                           builder: (_) => const StudentMyTutor(),
//                         ),
//                       );
//                     },
//                   ),

//                   // ===================================================
//                   // TODAY CLASSES
//                   // ===================================================
//                   _buildDrawerTile(
//                     context,
//                     icon: Icons.calendar_today_outlined,
//                     title: "Today Classes",
//                     subtitle: "Manage your active schedule",

//                     onTap: () {
//                       Navigator.pop(context);

//                       Navigator.push(
//                         context,
//                         MaterialPageRoute(
//                           builder: (_) => const StudentTodayClasses(),
//                         ),
//                       );
//                     },
//                   ),

//                   // ===================================================
//                   // STUDENT GROUP
//                   // ===================================================
//                   _buildDrawerTile(
//                     context,
//                     icon: Icons.group,
//                     title: "Student Group",
//                     subtitle: "Student group",

//                     onTap: () {
//                       Navigator.pop(context);

//                       Navigator.push(
//                         context,
//                         MaterialPageRoute(
//                           builder: (_) => const StudentGroup(),
//                         ),
//                       );
//                     },
//                   ),

//                   // ===================================================
//                   // SESSION HISTORY
//                   // ===================================================
//                   _buildDrawerTile(
//                     context,
//                     icon: Icons.history_rounded,
//                     title: "Session History",
//                     subtitle: "Past sessions and records",

//                     onTap: () {
//                       Navigator.pop(context);

//                       Navigator.push(
//                         context,
//                         MaterialPageRoute(
//                           builder: (_) => const StudentHistory(),
//                         ),
//                       );
//                     },
//                   ),

//              _buildDrawerTile(
//                     context,
//                     icon: Icons.history_rounded,
//                     title: "Complaint",
//                     subtitle: "Complaint System",

//                     onTap: () {
//                       Navigator.pop(context);

//                       Navigator.push(
//                         context,
//                         MaterialPageRoute(
//                           builder: (_) => const ComplaintUserScreen(),
//                         ),
//                       );
//                     },
//                   ),
                  
//                   //Reminder
//                                     // ===================================================
//                   // CLASS REMINDERS
//                   // ===================================================
//                   _buildDrawerTile(
//                     context,
//                     icon: Icons.alarm_outlined,
//                     title: "Class Reminders",
//                     subtitle: "Reminders 15 min before class",

//                     onTap: () {
//                       Navigator.pop(context);

//                       Navigator.push(
//                         context,
//                         MaterialPageRoute(
//                           builder: (_) => const RemindersScreen(),
//                         ),
//                       );
//                     },
//                   ),
//                   // ===================================================
//                   // FRIEND LIST
//                   // ===================================================
//                   _buildDrawerTile(
//                     context,
//                     icon: Icons.people_alt_outlined,
//                     title: "Friend List",
//                     subtitle: "View and manage your friends",

//                     onTap: () {
//                       // Close the drawer
//                       Navigator.pop(context);

//                       // Open Friend List screen
//                       Navigator.push(
//                         context,
//                         MaterialPageRoute(
//                           builder: (_) => const StudentFriendList(),
//                         ),
//                       );
//                     },
//                   ),

//                   // ===================================================
//                   // MY FEE
//                   // ===================================================
//                   _buildDrawerTile(
//                     context,
//                     icon: Icons.payments_outlined,
//                     title: "My Fee",
//                     subtitle: "View and manage your fee",

//                     onTap: () {
//                       // Close drawer
//                       Navigator.pop(context);

//                       // Open My Fee screen
//                       Navigator.push(
//                         context,
//                         MaterialPageRoute(
//                           builder: (_) => const StudentMyFee(),
//                         ),
//                       );
//                     },
//                   ),

//                   // ===================================================
//                   // STUDENT UNBLOCK REQUEST
//                   // ===================================================
//                   // NEW DRAWER ITEM
//                   // You can easily move this item to another position
//                   // by moving this complete _buildDrawerTile section.
//                   // ===================================================
//                   // _buildDrawerTile(
//                   //   context,
//                   //   icon: Icons.lock_open,
//                   //   title: "Unblock Request",
//                   //   subtitle: "Request Admin to unblock your account",

//                   //   onTap: () {
//                   //     // STEP 1: CLOSE DRAWER
//                   //     Navigator.pop(context);

//                   //     // STEP 2: OPEN STUDENT UNBLOCK REQUEST SCREEN
//                   //     Navigator.push(
//                   //       context,
//                   //       MaterialPageRoute(
//                   //         builder: (_) => const StudentUnblockRequest(),
//                   //       ),
//                   //     );
//                   //   },
//                   // ),

//                 ],
//               ),
//             ),

//             // =========================================================
//             // LOGOUT BUTTON SECTION
//             // =========================================================
//             Padding(
//               padding: const EdgeInsets.fromLTRB(
//                 16,
//                 0,
//                 16,
//                 24,
//               ),

//               child: SizedBox(
//                 width: double.infinity,
//                 height: 50,

//                 child: OutlinedButton.icon(
//                   style: OutlinedButton.styleFrom(
//                     backgroundColor: Colors.white,
//                     foregroundColor: const Color(0xFFE53935),

//                     side: const BorderSide(
//                       color: Color(0xFFFEE2E2),
//                       width: 1.5,
//                     ),

//                     elevation: 0,

//                     shape: RoundedRectangleBorder(
//                       borderRadius: BorderRadius.circular(14),
//                     ),
//                   ),

//                   icon: const Icon(
//                     Icons.logout_rounded,
//                     size: 20,
//                   ),

//                   label: const Text(
//                     "Log Out",
//                     style: TextStyle(
//                       fontSize: 15,
//                       fontWeight: FontWeight.w600,
//                     ),
//                   ),

//                   // =================================================
//                   // LOGOUT
//                   // =================================================
//                   onPressed: () {
//                     showDialog(
//                       context: context,

//                       builder: (dialogContext) {
//                         return AlertDialog(
//                           shape: RoundedRectangleBorder(
//                             borderRadius: BorderRadius.circular(20),
//                           ),

//                           title: const Text(
//                             "Log Out",
//                             style: TextStyle(
//                               fontWeight: FontWeight.w700,
//                               fontSize: 18,
//                             ),
//                           ),

//                           content: const Text(
//                             "Are you sure you want to log out from your account?",
//                             style: TextStyle(
//                               color: Color(0xFF526174),
//                               fontSize: 14,
//                             ),
//                           ),

//                           actionsPadding: const EdgeInsets.fromLTRB(
//                             20,
//                             0,
//                             20,
//                             20,
//                           ),

//                           actions: [

//                             // ========================================
//                             // CANCEL BUTTON
//                             // ========================================
//                             TextButton(
//                               onPressed: () {
//                                 Navigator.pop(dialogContext);
//                               },

//                               style: TextButton.styleFrom(
//                                 foregroundColor: const Color(0xFF526174),
//                               ),

//                               child: const Text(
//                                 "Cancel",
//                                 style: TextStyle(
//                                   fontWeight: FontWeight.w600,
//                                 ),
//                               ),
//                             ),

//                             // ========================================
//                             // LOGOUT CONFIRM BUTTON
//                             // ========================================
//                             ElevatedButton(
//                               style: ElevatedButton.styleFrom(
//                                 backgroundColor: const Color(0xFFE53935),
//                                 foregroundColor: Colors.white,
//                                 elevation: 0,

//                                 shape: RoundedRectangleBorder(
//                                   borderRadius: BorderRadius.circular(10),
//                                 ),

//                                 padding: const EdgeInsets.symmetric(
//                                   horizontal: 16,
//                                   vertical: 10,
//                                 ),
//                               ),

//                               onPressed: () {
//                                 // Close dialog
//                                 Navigator.pop(dialogContext);

//                                 // Go to Login Screen
//                                 // Remove all previous screens
//                                 Navigator.pushAndRemoveUntil(
//                                   context,

//                                   MaterialPageRoute(
//                                     builder: (_) => const LoginScreen(),
//                                   ),

//                                   (route) => false,
//                                 );
//                               },

//                               child: const Text(
//                                 "Log Out",
//                                 style: TextStyle(
//                                   fontWeight: FontWeight.w600,
//                                 ),
//                               ),
//                             ),
//                           ],
//                         );
//                       },
//                     );
//                   },
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // =========================================================
//   // REUSABLE DRAWER TILE
//   // =========================================================
//   Widget _buildDrawerTile(
//     BuildContext context, {
//     required IconData icon,
//     required String title,
//     required String subtitle,
//     required VoidCallback onTap,
//   }) {
//     return Padding(
//       padding: const EdgeInsets.only(
//         bottom: 10,
//       ),

//       child: Material(
//         color: Colors.white,
//         elevation: 0,

//         borderRadius: BorderRadius.circular(14),

//         child: InkWell(
//           borderRadius: BorderRadius.circular(14),

//           onTap: onTap,

//           child: Container(
//             padding: const EdgeInsets.all(12),

//             decoration: BoxDecoration(
//               borderRadius: BorderRadius.circular(14),

//               border: Border.all(
//                 color: const Color(0xFFE2E8F0),
//                 width: 1,
//               ),
//             ),

//             child: Row(
//               children: [

//                 // =================================================
//                 // MENU ICON
//                 // =================================================
//                 Container(
//                   width: 44,
//                   height: 44,

//                   decoration: BoxDecoration(
//                     color: const Color(0xFF249688).withOpacity(0.1),
//                     borderRadius: BorderRadius.circular(12),
//                   ),

//                   child: Icon(
//                     icon,
//                     color: const Color(0xFF249688),
//                     size: 22,
//                   ),
//                 ),

//                 const SizedBox(width: 14),

//                 // =================================================
//                 // TITLE + SUBTITLE
//                 // =================================================
//                 Expanded(
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,

//                     children: [
//                       Text(
//                         title,

//                         style: const TextStyle(
//                           fontSize: 15,
//                           fontWeight: FontWeight.w700,
//                           color: Color(0xFF07152E),
//                         ),
//                       ),

//                       const SizedBox(height: 2),

//                       Text(
//                         subtitle,

//                         style: const TextStyle(
//                           fontSize: 12,
//                           color: Color(0xFF68778A),
//                           fontWeight: FontWeight.w400,
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),

//                 // =================================================
//                 // ARROW
//                 // =================================================
//                 const Icon(
//                   Icons.chevron_right_rounded,
//                   color: Color(0xFF9AA8BA),
//                   size: 20,
//                 ),
//               ],
//             ),
//           ),
//         ),
//       ),
//     );
//   }
// }


























// // import 'package:flutter/material.dart';

// // import 'package:house_of_tutor/LoginScreen.dart';
// // import 'package:house_of_tutor/StudentGroup.dart';
// // import 'package:house_of_tutor/StudentProfile.dart';
// // import 'package:house_of_tutor/StudentTodayClasses.dart';
// // import 'package:house_of_tutor/StudentMyTutor.dart';
// // import 'package:house_of_tutor/StudentHistory.dart';
// // import 'package:house_of_tutor/StudentFriendList.dart';
// // import 'package:house_of_tutor/StudentMyFee.dart';

// // class StudentDrawer extends StatelessWidget {
// // const StudentDrawer({super.key});

// // @override
// // Widget build(BuildContext context) {
// // return Drawer(
// // backgroundColor: const Color(0xFFF8FAFC),

// //   child: SafeArea(
// //     child: Column(
// //       children: [
// //         // =========================================================
// //         // HEADER SECTION
// //         // =========================================================
// //         Container(
// //           padding: const EdgeInsets.fromLTRB(
// //             20,
// //             24,
// //             20,
// //             20,
// //           ),
// //           decoration: const BoxDecoration(
// //             gradient: LinearGradient(
// //               colors: [
// //                 Color(0xFF249688),
// //                 Color(0xFF00796B),
// //               ],
// //               begin: Alignment.topLeft,
// //               end: Alignment.bottomRight,
// //             ),
// //           ),

// //           child: Row(
// //             children: [
// //               // ===================================================
// //               // LOGO
// //               // ===================================================
// //               Container(
// //                 width: 54,
// //                 height: 54,

// //                 decoration: BoxDecoration(
// //                   color: Colors.white,
// //                   borderRadius:
// //                       BorderRadius.circular(14),

// //                   boxShadow: [
// //                     BoxShadow(
// //                       color: Colors.black
// //                           .withOpacity(0.08),
// //                       blurRadius: 8,
// //                       offset: const Offset(0, 3),
// //                     ),
// //                   ],
// //                 ),

// //                 child: ClipRRect(
// //                   borderRadius:
// //                       BorderRadius.circular(14),

// //                   child: Image.asset(
// //                     'assets/images/logo.png',
// //                     fit: BoxFit.contain,

// //                     errorBuilder:
// //                         (context, error, stackTrace) {
// //                       return const Icon(
// //                         Icons.school,
// //                         size: 28,
// //                         color: Color(0xFF249688),
// //                       );
// //                     },
// //                   ),
// //                 ),
// //               ),

// //               const SizedBox(width: 14),

// //               // ===================================================
// //               // TITLE
// //               // ===================================================
// //               const Expanded(
// //                 child: Column(
// //                   crossAxisAlignment:
// //                       CrossAxisAlignment.start,
// //                   children: [
// //                     Text(
// //                       "House of Tutor",
// //                       style: TextStyle(
// //                         color: Colors.white,
// //                         fontWeight: FontWeight.w800,
// //                         fontSize: 18,
// //                         letterSpacing: -0.3,
// //                       ),
// //                     ),

// //                     SizedBox(height: 3),

// //                     Text(
// //                       "Student Portal",
// //                       style: TextStyle(
// //                         color: Colors.white70,
// //                         fontSize: 13,
// //                         fontWeight: FontWeight.w500,
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),

// //               // ===================================================
// //               // CLOSE BUTTON
// //               // ===================================================
// //               InkWell(
// //                 onTap: () => Navigator.pop(context),

// //                 borderRadius:
// //                     BorderRadius.circular(12),

// //                 child: Container(
// //                   width: 38,
// //                   height: 38,

// //                   decoration: BoxDecoration(
// //                     color:
// //                         Colors.white.withOpacity(0.15),
// //                     borderRadius:
// //                         BorderRadius.circular(12),
// //                   ),

// //                   child: const Icon(
// //                     Icons.close,
// //                     color: Colors.white,
// //                     size: 20,
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           ),
// //         ),

// //         // =========================================================
// //         // NAVIGATION MENU LIST
// //         // =========================================================
// //         Expanded(
// //           child: ListView(
// //             padding: const EdgeInsets.symmetric(
// //               horizontal: 16,
// //               vertical: 20,
// //             ),

// //             children: [
// //               // ===================================================
// //               // MAIN MENU TITLE
// //               // ===================================================
// //               const Padding(
// //                 padding: EdgeInsets.only(
// //                   left: 8,
// //                   bottom: 12,
// //                 ),

// //                 child: Text(
// //                   "MAIN MENU",
// //                   style: TextStyle(
// //                     color: Color(0xFF8D9BAE),
// //                     letterSpacing: 1.2,
// //                     fontSize: 11,
// //                     fontWeight: FontWeight.w700,
// //                   ),
// //                 ),
// //               ),

// //               // ===================================================
// //               // MY PROFILE
// //               // ===================================================
// //               _buildDrawerTile(
// //                 context,
// //                 icon: Icons.person_outline_rounded,
// //                 title: "My Profile",
// //                 subtitle:
// //                     "View and edit your details",

// //                 onTap: () {
// //                   Navigator.pop(context);

// //                   Navigator.push(
// //                     context,
// //                     MaterialPageRoute(
// //                       builder: (_) =>
// //                           const StudentProfile(),
// //                     ),
// //                   );
// //                 },
// //               ),

// //               // ===================================================
// //               // MY TUTOR
// //               // ===================================================
// //               _buildDrawerTile(
// //                 context,
// //                 icon: Icons.school_outlined,
// //                 title: "My Tutor",
// //                 subtitle:
// //                     "View your assigned tutor",

// //                 onTap: () {
// //                   Navigator.pop(context);

// //                   Navigator.push(
// //                     context,
// //                     MaterialPageRoute(
// //                       builder: (_) =>
// //                           const StudentMyTutor(),
// //                     ),
// //                   );
// //                 },
// //               ),

// //               // ===================================================
// //               // TODAY CLASSES
// //               // ===================================================
// //               _buildDrawerTile(
// //                 context,
// //                 icon: Icons.calendar_today_outlined,
// //                 title: "Today Classes",
// //                 subtitle:
// //                     "Manage your active schedule",

// //                 onTap: () {
// //                   Navigator.pop(context);

// //                   Navigator.push(
// //                     context,
// //                     MaterialPageRoute(
// //                       builder: (_) =>
// //                           const StudentTodayClasses(),
// //                     ),
// //                   );
// //                 },
// //               ),
// //               // student group
// //               _buildDrawerTile(
// //                 context,
// //                 icon: Icons.group,
// //                 title: "Student Group",
// //                 subtitle:
// //                     "Student group",

// //                 onTap: () {
// //                   Navigator.pop(context);

// //                   Navigator.push(
// //                     context,
// //                     MaterialPageRoute(
// //                       builder: (_) =>
// //                           const StudentGroup(),
// //                     ),
// //                   );
// //                 },
// //               ),
// //               // ===================================================
// //               // SESSION HISTORY
// //               // ===================================================
// //               _buildDrawerTile(
// //                 context,
// //                 icon: Icons.history_rounded,
// //                 title: "Session History",
// //                 subtitle:
// //                     "Past sessions and records",

// //                 onTap: () {
// //                   Navigator.pop(context);

// //                   Navigator.push(
// //                     context,
// //                     MaterialPageRoute(
// //                       builder: (_) =>
// //                           const StudentHistory(),
// //                     ),
// //                   );
// //                 },
// //               ),

// //               // ===================================================
// //               // FRIEND LIST
// //               // ===================================================
// //               // When student clicks this item:
// //               // 1. Drawer closes
// //               // 2. StudentFriendList screen opens
// //                _buildDrawerTile(
// //                context,
// //                 icon: Icons.people_alt_outlined,
// //                 title: "Friend List",
// //                 subtitle:
// //                    "View and manage your friends",

// //                 onTap: () {
// //                   // Close the drawer
// //                   Navigator.pop(context);

// //                   // Open Friend List screen
// //                   Navigator.push(
// //                     context,
// //                     MaterialPageRoute(
// //                       builder: (_) =>
// //                           const StudentFriendList(),
// //                     ),
// //                   );
// //                 },
// //               ),

// //               // ===================================================
// //               // MY FEE
// //               // ===================================================
// //               _buildDrawerTile(
// //                 context,
// //                 icon: Icons.payments_outlined,
// //                 title: "My Fee",
// //                 subtitle:
// //                     "View and manage your fee",

// //                 onTap: () {
// //                   // Close drawer
// //                   Navigator.pop(context);

// //                   // Open My Fee screen
// //                   Navigator.push(
// //                     context,
// //                     MaterialPageRoute(
// //                       builder: (_) =>
// //                           const StudentMyFee(),
// //                     ),
// //                   );
// //                 },
// //               ),
// //             ],
// //           ),
// //         ),

// //         // =========================================================
// //         // LOGOUT BUTTON SECTION
// //         // =========================================================
// //         Padding(
// //           padding: const EdgeInsets.fromLTRB(
// //             16,
// //             0,
// //             16,
// //             24,
// //           ),

// //           child: SizedBox(
// //             width: double.infinity,
// //             height: 50,

// //             child: OutlinedButton.icon(
// //               style: OutlinedButton.styleFrom(
// //                 backgroundColor: Colors.white,
// //                 foregroundColor:
// //                     const Color(0xFFE53935),

// //                 side: const BorderSide(
// //                   color: Color(0xFFFEE2E2),
// //                   width: 1.5,
// //                 ),

// //                 elevation: 0,

// //                 shape:
// //                     RoundedRectangleBorder(
// //                   borderRadius:
// //                       BorderRadius.circular(14),
// //                 ),
// //               ),

// //               icon: const Icon(
// //                 Icons.logout_rounded,
// //                 size: 20,
// //               ),

// //               label: const Text(
// //                 "Log Out",
// //                 style: TextStyle(
// //                   fontSize: 15,
// //                   fontWeight: FontWeight.w600,
// //                 ),
// //               ),

// //               // =================================================
// //               // LOGOUT
// //               // =================================================
// //               onPressed: () {
// //                 showDialog(
// //                   context: context,

// //                   builder: (dialogContext) {
// //                     return AlertDialog(
// //                       shape:
// //                           RoundedRectangleBorder(
// //                         borderRadius:
// //                             BorderRadius.circular(20),
// //                       ),

// //                       title: const Text(
// //                         "Log Out",
// //                         style: TextStyle(
// //                           fontWeight:
// //                               FontWeight.w700,
// //                           fontSize: 18,
// //                         ),
// //                       ),

// //                       content: const Text(
// //                         "Are you sure you want to log out from your account?",
// //                         style: TextStyle(
// //                           color:
// //                               Color(0xFF526174),
// //                           fontSize: 14,
// //                         ),
// //                       ),

// //                       actionsPadding:
// //                           const EdgeInsets.fromLTRB(
// //                         20,
// //                         0,
// //                         20,
// //                         20,
// //                       ),

// //                       actions: [
// //                         // ========================================
// //                         // CANCEL BUTTON
// //                         // ========================================
// //                         TextButton(
// //                           onPressed: () {
// //                             Navigator.pop(
// //                               dialogContext,
// //                             );
// //                           },

// //                           style:
// //                               TextButton.styleFrom(
// //                             foregroundColor:
// //                                 const Color(
// //                                     0xFF526174),
// //                           ),

// //                           child: const Text(
// //                             "Cancel",
// //                             style: TextStyle(
// //                               fontWeight:
// //                                   FontWeight.w600,
// //                             ),
// //                           ),
// //                         ),

// //                         // ========================================
// //                         // LOGOUT CONFIRM BUTTON
// //                         // ========================================
// //                         ElevatedButton(
// //                           style:
// //                               ElevatedButton.styleFrom(
// //                             backgroundColor:
// //                                 const Color(
// //                                     0xFFE53935),

// //                             foregroundColor:
// //                                 Colors.white,

// //                             elevation: 0,

// //                             shape:
// //                                 RoundedRectangleBorder(
// //                               borderRadius:
// //                                   BorderRadius.circular(
// //                                 10,
// //                               ),
// //                             ),

// //                             padding:
// //                                 const EdgeInsets
// //                                     .symmetric(
// //                               horizontal: 16,
// //                               vertical: 10,
// //                             ),
// //                           ),

// //                           onPressed: () {
// //                             // Close dialog
// //                             Navigator.pop(
// //                               dialogContext,
// //                             );

// //                             // Go to Login Screen
// //                             // Remove all previous screens
// //                             Navigator
// //                                 .pushAndRemoveUntil(
// //                               context,

// //                               MaterialPageRoute(
// //                                 builder: (_) =>
// //                                     const LoginScreen(),
// //                               ),

// //                               (route) => false,
// //                             );
// //                           },

// //                           child: const Text(
// //                             "Log Out",
// //                             style: TextStyle(
// //                               fontWeight:
// //                                   FontWeight.w600,
// //                             ),
// //                           ),
// //                         ),
// //                       ],
// //                     );
// //                   },
// //                 );
// //               },
// //             ),
// //           ),
// //         ),
// //       ],
// //     ),
// //   ),
// // );

// // }

// // // =========================================================
// // // REUSABLE DRAWER TILE
// // // =========================================================

// // Widget _buildDrawerTile(
// // BuildContext context, {
// // required IconData icon,
// // required String title,
// // required String subtitle,
// // required VoidCallback onTap,
// // }) {
// // return Padding(
// // padding: const EdgeInsets.only(
// // bottom: 10,
// // ),


// //   child: Material(
// //     color: Colors.white,
// //     elevation: 0,

// //     borderRadius:
// //         BorderRadius.circular(14),

// //     child: InkWell(
// //       borderRadius:
// //           BorderRadius.circular(14),

// //       onTap: onTap,

// //       child: Container(
// //         padding:
// //             const EdgeInsets.all(12),

// //         decoration: BoxDecoration(
// //           borderRadius:
// //               BorderRadius.circular(14),

// //           border: Border.all(
// //             color:
// //                 const Color(0xFFE2E8F0),
// //             width: 1,
// //           ),
// //         ),

// //         child: Row(
// //           children: [
// //             // =================================================
// //             // MENU ICON
// //             // =================================================
// //             Container(
// //               width: 44,
// //               height: 44,

// //               decoration: BoxDecoration(
// //                 color: const Color(
// //                   0xFF249688,
// //                 ).withOpacity(0.1),

// //                 borderRadius:
// //                     BorderRadius.circular(12),
// //               ),

// //               child: Icon(
// //                 icon,
// //                 color:
// //                     const Color(0xFF249688),
// //                 size: 22,
// //               ),
// //             ),

// //             const SizedBox(width: 14),

// //             // =================================================
// //             // TITLE + SUBTITLE
// //             // =================================================
// //             Expanded(
// //               child: Column(
// //                 crossAxisAlignment:
// //                     CrossAxisAlignment.start,

// //                 children: [
// //                   Text(
// //                     title,

// //                     style:
// //                         const TextStyle(
// //                       fontSize: 15,
// //                       fontWeight:
// //                           FontWeight.w700,
// //                       color:
// //                           Color(0xFF07152E),
// //                     ),
// //                   ),

// //                   const SizedBox(height: 2),

// //                   Text(
// //                     subtitle,

// //                     style:
// //                         const TextStyle(
// //                       fontSize: 12,
// //                       color:
// //                           Color(0xFF68778A),
// //                       fontWeight:
// //                           FontWeight.w400,
// //                     ),
// //                   ),
// //                 ],
// //               ),
// //             ),

// //             // =================================================
// //             // ARROW
// //             // =================================================
// //             const Icon(
// //               Icons.chevron_right_rounded,
// //               color:
// //                   Color(0xFF9AA8BA),
// //               size: 20,
// //             ),
// //           ],
// //         ),
// //       ),
// //     ),
// //   ),
// // );
// // }
// // }