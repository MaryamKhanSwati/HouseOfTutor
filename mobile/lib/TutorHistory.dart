
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/TutorHome.dart';
import 'package:house_of_tutor/services/api_client.dart';

// =====================================================
// TUTOR CLASS HISTORY SCREEN
// =====================================================

class TutorHistory extends StatefulWidget {
  const TutorHistory({super.key});

  @override
  State<TutorHistory> createState() => _TutorHistoryState();
}

class _TutorHistoryState extends State<TutorHistory> {

  // =====================================================
  // VARIABLES
  // =====================================================

  bool loading = true;

  // Stores history records received from backend.
  List<dynamic> history = [];

  // App colors.
  final Color primaryColor = const Color(0xFF1E8E7E);
  final Color darkColor = const Color(0xFF176E64);
  final Color backgroundColor = const Color(0xFFF5F8F8);
  final Color headingColor = const Color(0xFF263238);
  final Color secondaryColor = const Color(0xFF849196);
  final Color successColor = const Color(0xFF269B69);

  // =====================================================
  // INIT STATE
  // Automatically calls API when screen opens.
  // =====================================================

  @override
  void initState() {
    super.initState();

    // Fetch history from backend.
    fetchHistory();
  }

  // =====================================================
  // BACK NAVIGATION
  // =====================================================

  void _goBack() {

    // If previous screen exists, return to it.
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }

    // Otherwise open TutorHome.
    else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const TutorHome(),
        ),
      );
    }
  }

  // =====================================================
  // FETCH HISTORY API
  // GET /api/Tutor/tutor-class-history
  // =====================================================

  Future<void> fetchHistory() async {
    try {

      // Show loading indicator.
      if (mounted) {
        setState(() {
          loading = true;
        });
      }

      // Call backend API.
      final response = await ApiClient.get(
        '/api/Tutor/tutor-class-history',
      );

      debugPrint('HISTORY STATUS: ${response.statusCode}');
      debugPrint('HISTORY BODY: ${response.body}');

      if (!mounted) return;

      if (response.statusCode == 200) {

        // Convert API response into JSON.
        final decoded = jsonDecode(
          utf8.decode(response.bodyBytes),
        );

        if (decoded['success'] == true) {

          // Save received history in variable.
          setState(() {
            history = decoded['data'] ?? [];
          });
        } else {
          setState(() {
            history = [];
          });
        }
      } else {

        // Show API error.
        showMessage(
          ApiClient.messageFromBody(response.body) ??
              'Failed to load class history.',
        );
      }
    } catch (e) {

      debugPrint('HISTORY ERROR: $e');

      if (mounted) {
        showMessage('Something went wrong: $e');
      }
    } finally {

      // Stop loading indicator.
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  // =====================================================
  // SHOW MESSAGE
  // =====================================================

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: headingColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        margin: const EdgeInsets.all(15),
      ),
    );
  }

  // =====================================================
  // DATE FORMAT
  // Converts API date into readable format.
  // =====================================================

  String formatDate(String value) {
    if (value.isEmpty) return 'Date not available';

    try {
      final date = DateTime.parse(value).toLocal();

      const months = [
        'Jan', 'Feb', 'Mar', 'Apr',
        'May', 'Jun', 'Jul', 'Aug',
        'Sep', 'Oct', 'Nov', 'Dec',
      ];

      return '${date.day} ${months[date.month - 1]} ${date.year}';
    } catch (_) {
      return value;
    }
  }

  // =====================================================
  // STUDENT INITIALS
  // Example: Ali Khan = AK
  // =====================================================

  String getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));

    if (name.trim().isEmpty) return 'S';

    if (parts.length == 1) {
      return parts.first[0].toUpperCase();
    }

    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  // =====================================================
  // HISTORY CARD
  // Creates one card for each completed class.
  // =====================================================

  Widget historyCard(dynamic data) {

    // Read data from API response.
    final String studentName =
        data['student_name']?.toString() ?? 'Student';

    final String courseName =
        data['course_name']?.toString() ?? 'Course';

    final String classDate =
        data['class_date']?.toString() ?? '';

    final String time =
        data['time']?.toString() ?? 'Time not available';

    final String type =
        data['request_type']?.toString() ?? 'Normal';

    return Container(
      margin: const EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: 14,
      ),

      // Card styling.
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFE8EEEE),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),

      child: Column(
        children: [

          // =============================================
          // STUDENT INFORMATION
          // =============================================

          Padding(
            padding: const EdgeInsets.all(15),
            child: Row(
              children: [

                // Student avatar.
                Container(
                  height: 48,
                  width: 48,
                  decoration: BoxDecoration(
                    color: primaryColor.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Text(
                      getInitials(studentName),
                      style: TextStyle(
                        color: primaryColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                // Student name and course.
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        studentName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: headingColor,
                        ),
                      ),

                      const SizedBox(height: 5),

                      Row(
                        children: [
                          Icon(
                            Icons.menu_book_rounded,
                            size: 14,
                            color: primaryColor,
                          ),

                          const SizedBox(width: 5),

                          Expanded(
                            child: Text(
                              courseName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: secondaryColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 8),

                // Completed status.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: successColor.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 13,
                        color: successColor,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Completed',
                        style: TextStyle(
                          color: successColor,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Divider.
          const Divider(
            height: 1,
            color: Color(0xFFEDF0F1),
          ),

          // =============================================
          // CLASS DETAILS
          // =============================================

          Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              children: [

                // Date and time.
                Row(
                  children: [
                    Expanded(
                      child: detailItem(
                        icon: Icons.calendar_month_rounded,
                        title: 'CLASS DATE',
                        value: formatDate(classDate),
                      ),
                    ),

                    const SizedBox(width: 12),

                    Expanded(
                      child: detailItem(
                        icon: Icons.access_time_rounded,
                        title: 'CLASS TIME',
                        value: time,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 13),

                // Class type.
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: backgroundColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.swap_horiz_rounded,
                        size: 18,
                        color: primaryColor,
                      ),

                      const SizedBox(width: 9),

                      Text(
                        'Request Type',
                        style: TextStyle(
                          color: secondaryColor,
                          fontSize: 12,
                        ),
                      ),

                      const Spacer(),

                      Text(
                        type,
                        style: TextStyle(
                          color: headingColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // REUSABLE DETAIL ITEM
  // Used for date and time.
  // =====================================================

  Widget detailItem({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [

          Row(
            children: [
              Icon(
                icon,
                color: primaryColor,
                size: 15,
              ),

              const SizedBox(width: 6),

              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: secondaryColor,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 9),

          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: headingColor,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // HEADER
  // =====================================================

  Widget buildHeader() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 22),
      padding: const EdgeInsets.all(21),

      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            primaryColor,
            darkColor,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withOpacity(0.18),
            blurRadius: 15,
            offset: const Offset(0, 6),
          ),
        ],
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [

          Row(
            children: [
              const Expanded(
                child: Text(
                  'Class History',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.history_rounded,
                  color: Colors.white,
                  size: 25,
                ),
              ),
            ],
          ),

          const SizedBox(height: 9),

          const Text(
            'View all your previously completed classes.',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12,
              height: 1.5,
            ),
          ),

          const SizedBox(height: 20),

          // Total classes summary.
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.13),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.school_rounded,
                  color: Colors.white,
                  size: 19,
                ),

                const SizedBox(width: 10),

                const Text(
                  'Total Completed Classes',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                  ),
                ),

                const Spacer(),

                Text(
                  '${history.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // EMPTY HISTORY SCREEN
  // =====================================================

  Widget emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 30,
          vertical: 50,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [

            Container(
              height: 100,
              width: 100,
              decoration: BoxDecoration(
                color: primaryColor.withOpacity(0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.history_rounded,
                size: 47,
                color: primaryColor,
              ),
            ),

            const SizedBox(height: 20),

            Text(
              'No History Found',
              style: TextStyle(
                color: headingColor,
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 9),

            Text(
              'Your completed classes will appear here '
              'once you finish your teaching sessions.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: secondaryColor,
                fontSize: 13,
                height: 1.6,
              ),
            ),

            const SizedBox(height: 20),

            // Refresh button calls fetchHistory().
            OutlinedButton.icon(
              onPressed: fetchHistory,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Refresh'),
              style: OutlinedButton.styleFrom(
                foregroundColor: primaryColor,
                side: BorderSide(color: primaryColor),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =====================================================
  // MAIN UI
  // =====================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,

      // =================================================
      // APP BAR
      // =================================================

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,

        // Back button calls _goBack().
        leading: IconButton(
          onPressed: _goBack,
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: headingColor,
            size: 19,
          ),
        ),

        title: Text(
          'Class History',
          style: TextStyle(
            color: headingColor,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),

        centerTitle: true,

        actions: [

          // Refresh button calls fetchHistory().
          IconButton(
            onPressed: loading ? null : fetchHistory,
            icon: Icon(
              Icons.refresh_rounded,
              color: primaryColor,
            ),
            tooltip: 'Refresh History',
          ),

          const SizedBox(width: 5),
        ],
      ),

      // =================================================
      // BODY
      // =================================================

      body: loading

          // Loading indicator.
          ? Center(
              child: CircularProgressIndicator(
                color: primaryColor,
                strokeWidth: 3,
              ),
            )

          : RefreshIndicator(
              color: primaryColor,

              // Pull down to fetch history again.
              onRefresh: fetchHistory,

              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),

                slivers: [

                  // Header section.
                  SliverToBoxAdapter(
                    child: buildHeader(),
                  ),

                  // Section heading.
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        18,
                        0,
                        18,
                        14,
                      ),
                      child: Row(
                        children: [
                          Text(
                            'Previous Classes',
                            style: TextStyle(
                              color: headingColor,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          const Spacer(),

                          Text(
                            '${history.length} Records',
                            style: TextStyle(
                              color: secondaryColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Show empty state or history cards.
                  if (history.isEmpty)

                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: emptyState(),
                    )

                  else

                    SliverPadding(
                      padding: const EdgeInsets.only(
                        bottom: 20,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {

                            // Create one card for every history record.
                            return historyCard(history[index]);
                          },
                          childCount: history.length,
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
























// import 'dart:convert';

// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/TutorHome.dart';
// import 'package:house_of_tutor/services/api_client.dart';

// class TutorHistory extends StatefulWidget {
//   const TutorHistory({super.key});

//   @override
//   State<TutorHistory> createState() => _TutorHistoryState();
// }

// class _TutorHistoryState extends State<TutorHistory> {
//   bool loading = true;
//   List<dynamic> history = [];

//   @override
//   void initState() {
//     super.initState();
//     fetchHistory();
//   }

//   void _goBack() {
//     if (Navigator.canPop(context)) {
//       Navigator.pop(context);
//     } else {
//       Navigator.pushReplacement(
//         context,
//         MaterialPageRoute(builder: (_) => TutorHome()),
//       );
//     }
//   }

//   // =====================================================
//   // FETCH HISTORY
//   // =====================================================

//   Future<void> fetchHistory() async {
//     try {
//       if (mounted) setState(() => loading = true);

//       final response =
//           await ApiClient.get('/api/Tutor/tutor-class-history');

//       debugPrint("HISTORY STATUS : ${response.statusCode}");
//       debugPrint("HISTORY BODY : ${response.body}");

//       if (!mounted) return;

//       if (response.statusCode == 200) {
//         final decoded = jsonDecode(utf8.decode(response.bodyBytes));
//         if (decoded["success"] == true) {
//           history = decoded["data"] ?? [];
//         }
//       } else {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text(
//               ApiClient.messageFromBody(response.body) ??
//                   "Failed : ${response.statusCode}",
//             ),
//           ),
//         );
//       }
//     } catch (e) {
//       debugPrint("HISTORY ERROR : $e");
//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(content: Text("Error : $e")),
//         );
//       }
//     } finally {
//       if (mounted) setState(() => loading = false);
//     }
//   }

//   // =====================================================
//   // HISTORY CARD
//   // =====================================================

//   Widget historyCard(dynamic data) {
//     final String studentName =
//         data["student_name"]?.toString() ?? "Student";
//     final String courseName =
//         data["course_name"]?.toString() ?? "Course";
//     final String classDate =
//         data["class_date"]?.toString() ?? "";
//     final String time = data["time"]?.toString() ?? "";
//     final String type =
//         data["request_type"]?.toString() ?? "Normal";

//     return Container(
//       margin: const EdgeInsets.only(bottom: 25),
//       padding: const EdgeInsets.all(25),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(30),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.1),
//             blurRadius: 10,
//           ),
//         ],
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             mainAxisAlignment: MainAxisAlignment.spaceBetween,
//             children: [
//               Expanded(
//                 child: Text(
//                   studentName,
//                   style: const TextStyle(
//                     fontSize: 24,
//                     fontWeight: FontWeight.bold,
//                   ),
//                 ),
//               ),
//               Container(
//                 padding: const EdgeInsets.symmetric(
//                   horizontal: 20,
//                   vertical: 10,
//                 ),
//                 decoration: BoxDecoration(
//                   color: Colors.green,
//                   borderRadius: BorderRadius.circular(30),
//                 ),
//                 child: const Text(
//                   "Complete",
//                   style: TextStyle(
//                     color: Colors.white,
//                     fontWeight: FontWeight.bold,
//                     fontSize: 18,
//                   ),
//                 ),
//               ),
//             ],
//           ),

//           const SizedBox(height: 25),

//           Row(
//             children: [
//               const Icon(Icons.menu_book, size: 30),
//               const SizedBox(width: 15),
//               Expanded(
//                 child: Text(
//                   courseName,
//                   style: const TextStyle(fontSize: 20),
//                 ),
//               ),
//             ],
//           ),

//           const SizedBox(height: 20),

//           Row(
//             children: [
//               const Icon(Icons.calendar_month, size: 30),
//               const SizedBox(width: 15),
//               Text(classDate, style: const TextStyle(fontSize: 20)),
//             ],
//           ),

//           const SizedBox(height: 20),

//           Row(
//             children: [
//               const Icon(Icons.access_time, size: 30),
//               const SizedBox(width: 15),
//               Text(time, style: const TextStyle(fontSize: 20)),
//             ],
//           ),

//           const SizedBox(height: 20),

//           Row(
//             children: [
//               const Icon(Icons.compare_arrows, size: 30),
//               const SizedBox(width: 15),
//               Text(type, style: const TextStyle(fontSize: 20)),
//             ],
//           ),
//         ],
//       ),
//     );
//   }

//   // =====================================================
//   // UI
//   // =====================================================

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: const Color(0xfff5eff7),
//       body: SafeArea(
//         child: Padding(
//           padding: const EdgeInsets.all(20),
//           child: Column(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [

//               // ================================
//               // TOP BAR — sirf back arrow
//               // ================================
//               Row(
//                 children: [
//                   // ✅ SIRF BACK BUTTON
//                   IconButton(
//                     onPressed: _goBack,
//                     icon: const Icon(
//                       Icons.arrow_back,
//                       size: 32,
//                       color: Colors.teal,
//                     ),
//                   ),
//                 ],
//               ),

//               const SizedBox(height: 10),

//               const Text(
//                 "Class History",
//                 style: TextStyle(
//                   fontSize: 40,
//                   fontWeight: FontWeight.bold,
//                 ),
//               ),

//               const SizedBox(height: 20),

//               // ================================
//               // BODY
//               // ================================
//               Expanded(
//                 child: loading
//                     ? const Center(child: CircularProgressIndicator())
//                     : history.isEmpty
//                         ? const Center(
//                             child: Text(
//                               "No History Found",
//                               style: TextStyle(
//                                 fontSize: 20,
//                                 fontWeight: FontWeight.bold,
//                               ),
//                             ),
//                           )
//                         : RefreshIndicator(
//                             onRefresh: fetchHistory,
//                             child: ListView.builder(
//                               itemCount: history.length,
//                               itemBuilder: (context, index) {
//                                 return historyCard(history[index]);
//                               },
//                             ),
//                           ),
//               ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }
// }






























































// // import 'dart:convert';
// // import 'package:flutter/material.dart';
// // //import 'package:house_of_tutor/TutorDrawer.dart';
// // import 'package:house_of_tutor/services/api_client.dart';

// // class TutorHistory extends StatefulWidget {
// //   const TutorHistory({super.key});

// //   @override
// //   State<TutorHistory> createState() => _TutorHistoryState();
// // }

// // class _TutorHistoryState extends State<TutorHistory> {
// //   final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey<ScaffoldState>();

// //   // STATES
// //   bool loading = true;
// //   List<dynamic> history = [];

// //   // INIT
// //   @override
// //   void initState() {
// //     super.initState();
// //     fetchHistory();
// //   }

// //   // FETCH HISTORY
// //   Future<void> fetchHistory() async {
// //     try {
// //       if (mounted) {
// //         setState(() {
// //           loading = true;
// //         });
// //       }

// //       final response = await ApiClient.get('/api/Tutor/tutor-class-history');

// //       debugPrint("HISTORY STATUS : ${response.statusCode}");
// //       debugPrint("HISTORY BODY : ${response.body}");

// //       // CRITICAL FIX: Ensure widget is still mounted after network request finishes
// //       if (!mounted) return;

// //       if (response.statusCode == 200) {
// //         final body = utf8.decode(response.bodyBytes);
// //         final decoded = jsonDecode(body);

// //         if (decoded["success"] == true) {
// //           history = decoded["data"] ?? [];
// //         }
// //       } else {
// //         ScaffoldMessenger.of(context).showSnackBar(
// //           SnackBar(
// //             content: Text("Failed : ${response.statusCode}"),
// //           ),
// //         );
// //       }
// //     } catch (e) {
// //       debugPrint("HISTORY ERROR : $e");
      
// //       if (mounted) {
// //         ScaffoldMessenger.of(context).showSnackBar(
// //           SnackBar(
// //             content: Text("Error : $e"),
// //           ),
// //         );
// //       }
// //     } finally {
// //       if (mounted) {
// //         setState(() {
// //           loading = false;
// //         });
// //       }
// //     }
// //   }

// //   // HISTORY CARD
// //   Widget historyCard(dynamic data) {
// //     final studentName = data["student_name"]?.toString() ?? "Student";
// //     final courseName = data["course_name"]?.toString() ?? "Course";
// //     final classDate = data["class_date"]?.toString() ?? "";
// //     final time = data["time"]?.toString() ?? "";
// //     final type = data["request_type"]?.toString() ?? "Normal";

// //     return Container(
// //       margin: const EdgeInsets.only(bottom: 25),
// //       padding: const EdgeInsets.all(25),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(30),
// //         boxShadow: [
// //           BoxShadow(
// //             color: Colors.black.withOpacity(0.1),
// //             blurRadius: 10,
// //           ),
// //         ],
// //       ),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           // =================================================
// //           // TOP ROW
// //           // =================================================
// //           Row(
// //             mainAxisAlignment: MainAxisAlignment.spaceBetween,
// //             children: [
// //               Expanded(
// //                 child: Text(
// //                   studentName,
// //                   style: const TextStyle(
// //                     fontSize: 24,
// //                     fontWeight: FontWeight.bold,
// //                   ),
// //                 ),
// //               ),
// //               Container(
// //                 padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
// //                 decoration: BoxDecoration(
// //                   color: Colors.green,
// //                   borderRadius: BorderRadius.circular(30),
// //                 ),
// //                 child: const Text(
// //                   "Complete",
// //                   style: TextStyle(
// //                     color: Colors.white,
// //                     fontWeight: FontWeight.bold,
// //                     fontSize: 18,
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           ),
// //           const SizedBox(height: 25),

// //           // =================================================
// //           // SUBJECT
// //           // =================================================
// //           Row(
// //             children: [
// //               const Icon(Icons.menu_book, size: 30),
// //               const SizedBox(width: 15),
// //               Expanded(
// //                 child: Text(
// //                   courseName,
// //                   style: const TextStyle(fontSize: 20),
// //                 ),
// //               ),
// //             ],
// //           ),
// //           const SizedBox(height: 20),

// //           // =================================================
// //           // DATE
// //           // =================================================
// //           Row(
// //             children: [
// //               const Icon(Icons.calendar_month, size: 30),
// //               const SizedBox(width: 15),
// //               Text(
// //                 classDate,
// //                 style: const TextStyle(fontSize: 20),
// //               ),
// //             ],
// //           ),
// //           const SizedBox(height: 20),

// //           // =================================================
// //           // TIME
// //           // =================================================
// //           Row(
// //             children: [
// //               const Icon(Icons.access_time, size: 30),
// //               const SizedBox(width: 15),
// //               Text(
// //                 time,
// //                 style: const TextStyle(fontSize: 20),
// //               ),
// //             ],
// //           ),
// //           const SizedBox(height: 20),

// //           // =================================================
// //           // TYPE
// //           // =================================================
// //           Row(
// //             children: [
// //               const Icon(Icons.compare_arrows, size: 30),
// //               const SizedBox(width: 15),
// //               Text(
// //                 type,
// //                 style: const TextStyle(fontSize: 20),
// //               ),
// //             ],
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   // UI
// //   @override
// //   Widget build(BuildContext context) {
// //     return Scaffold(
// //       key: scaffoldKey,
// //       backgroundColor: const Color(0xfff5eff7),
// //       //drawer: const TutorDrawer(),
// //       body: SafeArea(
// //         child: Padding(
// //           padding: const EdgeInsets.all(20),
// //           child: Column(
// //             crossAxisAlignment: CrossAxisAlignment.start,
// //             children: [
           
// //               // TOP BAR
             
// //               Row(
// //                 children: [
// //                   IconButton(
// //                     onPressed: () {
// //                       scaffoldKey.currentState?.openDrawer();
// //                     },
// //                     icon: const Icon(Icons.menu, size: 32),
// //                   ),
// //                   IconButton(
// //                     onPressed: () {
// //                       if (Navigator.canPop(context)) {
// //                         Navigator.pop(context);
// //                       }
// //                     },
// //                     icon: const Icon(Icons.arrow_back, size: 32),
// //                   ),
// //                   const Spacer(),
// //                 ],
// //               ),
// //               const SizedBox(height: 10),

// //               // =================================================
// //               // TITLE
// //               // =================================================
// //               const Text(
// //                 "Class History",
// //                 style: TextStyle(
// //                   fontSize: 40,
// //                   fontWeight: FontWeight.bold,
// //                 ),
// //               ),
// //               const SizedBox(height: 20),

// //               // =================================================
// //               // BODY
// //               // =================================================
// //               Expanded(
// //                 child: loading
// //                     ? const Center(
// //                         child: CircularProgressIndicator(),
// //                       )
// //                     : history.isEmpty
// //                         ? const Center(
// //                             child: Text(
// //                               "No History Found",
// //                               style: TextStyle(
// //                                 fontSize: 20,
// //                                 fontWeight: FontWeight.bold,
// //                               ),
// //                             ),
// //                           )
// //                         : RefreshIndicator(
// //                             onRefresh: fetchHistory,
// //                             child: ListView.builder(
// //                               itemCount: history.length,
// //                               itemBuilder: (context, index) {
// //                                 return historyCard(history[index]);
// //                               },
// //                             ),
// //                           ),
// //               ),
// //             ],
// //           ),
// //         ),
// //       ),
// //     );
// //   }
// // }




































// // import 'dart:convert';

// // import 'package:flutter/material.dart';

// // import 'package:house_of_tutor/TutorDrawer.dart';
// // import 'package:house_of_tutor/services/api_client.dart';

// // class TutorHistory extends StatefulWidget {

// //   const TutorHistory({
// //     super.key,
// //   });

// //   @override
// //   State<TutorHistory> createState() =>
// //       _TutorHistoryState();
// // }

// // class _TutorHistoryState
// //     extends State<TutorHistory> {

// //   final GlobalKey<ScaffoldState>
// //       scaffoldKey =
// //       GlobalKey<ScaffoldState>();

// //   // =====================================================
// //   // STATES
// //   // =====================================================

// //   bool loading = true;

// //   List<dynamic> history = [];

// //   // =====================================================
// //   // INIT
// //   // =====================================================

// //   @override
// //   void initState() {
// //     super.initState();

// //     fetchHistory();
// //   }

// //   // =====================================================
// //   // FETCH HISTORY
// //   // =====================================================

// //   Future<void> fetchHistory() async {

// //     try {

// //       setState(() {
// //         loading = true;
// //       });

// //       final response =
// //           await ApiClient.get(
// //         '/api/Tutor/tutor-class-history',
// //       );

// //       debugPrint(
// //         "HISTORY STATUS : ${response.statusCode}",
// //       );

// //       debugPrint(
// //         "HISTORY BODY : ${response.body}",
// //       );

// //       if (response.statusCode == 200) {

// //         final body = utf8.decode(
// //           response.bodyBytes,
// //         );

// //         final decoded =
// //             jsonDecode(body);

// //         if (decoded["success"] ==
// //             true) {

// //           history =
// //               decoded["data"] ?? [];
// //         }

// //       } else {

// //         ScaffoldMessenger.of(context)
// //             .showSnackBar(
// //           SnackBar(
// //             content: Text(
// //               "Failed : ${response.statusCode}",
// //             ),
// //           ),
// //         );
// //       }

// //     } catch (e) {

// //       debugPrint(
// //         "HISTORY ERROR : $e",
// //       );

// //       ScaffoldMessenger.of(context)
// //           .showSnackBar(
// //         SnackBar(
// //           content: Text(
// //             "Error : $e",
// //           ),
// //         ),
// //       );
// //     }

// //     if (mounted) {

// //       setState(() {
// //         loading = false;
// //       });
// //     }
// //   }

// //   // =====================================================
// //   // HISTORY CARD
// //   // =====================================================

// //   Widget historyCard(
// //     dynamic data,
// //   ) {

// //     final studentName =
// //         data["student_name"]
// //                 ?.toString() ??
// //             "Student";

// //     final courseName =
// //         data["course_name"]
// //                 ?.toString() ??
// //             "Course";

// //     final classDate =
// //         data["class_date"]
// //                 ?.toString() ??
// //             "";

// //     final time =
// //         data["time"]
// //                 ?.toString() ??
// //             "";

// //     final type =
// //         data["request_type"]
// //                 ?.toString() ??
// //             "Normal";

// //     return Container(

// //       margin:
// //           const EdgeInsets.only(
// //         bottom: 25,
// //       ),

// //       padding:
// //           const EdgeInsets.all(25),

// //       decoration: BoxDecoration(

// //         color: Colors.white,

// //         borderRadius:
// //             BorderRadius.circular(30),

// //         boxShadow: [

// //           BoxShadow(
// //             color: Colors.black
// //                 .withOpacity(0.1),

// //             blurRadius: 10,
// //           ),
// //         ],
// //       ),

// //       child: Column(

// //         crossAxisAlignment:
// //             CrossAxisAlignment.start,

// //         children: [

// //           // =================================================
// //           // TOP ROW
// //           // =================================================

// //           Row(

// //             mainAxisAlignment:
// //                 MainAxisAlignment
// //                     .spaceBetween,

// //             children: [

// //               Expanded(

// //                 child: Text(

// //                   studentName,

// //                   style:
// //                       const TextStyle(

// //                     fontSize: 24,

// //                     fontWeight:
// //                         FontWeight.bold,
// //                   ),
// //                 ),
// //               ),

// //               Container(

// //                 padding:
// //                     const EdgeInsets
// //                         .symmetric(

// //                   horizontal: 20,

// //                   vertical: 10,
// //                 ),

// //                 decoration:
// //                     BoxDecoration(

// //                   color: Colors.green,

// //                   borderRadius:
// //                       BorderRadius.circular(
// //                           30),
// //                 ),

// //                 child: const Text(

// //                   "Complete",

// //                   style: TextStyle(

// //                     color:
// //                         Colors.white,

// //                     fontWeight:
// //                         FontWeight.bold,

// //                     fontSize: 18,
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           ),

// //           const SizedBox(height: 25),

// //           // =================================================
// //           // SUBJECT
// //           // =================================================

// //           Row(
// //             children: [

// //               const Icon(
// //                 Icons.menu_book,
// //                 size: 30,
// //               ),

// //               const SizedBox(width: 15),

// //               Expanded(
// //                 child: Text(

// //                   courseName,

// //                   style:
// //                       const TextStyle(
// //                     fontSize: 20,
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           ),

// //           const SizedBox(height: 20),

// //           // =================================================
// //           // DATE
// //           // =================================================

// //           Row(
// //             children: [

// //               const Icon(
// //                 Icons.calendar_month,
// //                 size: 30,
// //               ),

// //               const SizedBox(width: 15),

// //               Text(

// //                 classDate,

// //                 style:
// //                     const TextStyle(
// //                   fontSize: 20,
// //                 ),
// //               ),
// //             ],
// //           ),

// //           const SizedBox(height: 20),

// //           // =================================================
// //           // TIME
// //           // =================================================

// //           Row(
// //             children: [

// //               const Icon(
// //                 Icons.access_time,
// //                 size: 30,
// //               ),

// //               const SizedBox(width: 15),

// //               Text(

// //                 time,

// //                 style:
// //                     const TextStyle(
// //                   fontSize: 20,
// //                 ),
// //               ),
// //             ],
// //           ),

// //           const SizedBox(height: 20),

// //           // =================================================
// //           // TYPE
// //           // =================================================

// //           Row(
// //             children: [

// //               const Icon(
// //                 Icons.compare_arrows,
// //                 size: 30,
// //               ),

// //               const SizedBox(width: 15),

// //               Text(

// //                 type,

// //                 style:
// //                     const TextStyle(
// //                   fontSize: 20,
// //                 ),
// //               ),
// //             ],
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   // =====================================================
// //   // UI
// //   // =====================================================

// //   @override
// //   Widget build(BuildContext context) {

// //     return Scaffold(

// //       key: scaffoldKey,

// //       backgroundColor:
// //           const Color(0xfff5eff7),

// //       drawer: const TutorDrawer(),

// //       body: SafeArea(

// //         child: Padding(

// //           padding:
// //               const EdgeInsets.all(
// //             20,
// //           ),

// //           child: Column(

// //             crossAxisAlignment:
// //                 CrossAxisAlignment
// //                     .start,

// //             children: [

// //               // =================================================
// //               // TOP BAR
// //               // =================================================

// //               Row(

// //                 children: [

// //                   // MENU

// //                   IconButton(

// //                     onPressed: () {

// //                       scaffoldKey
// //                           .currentState
// //                           ?.openDrawer();
// //                     },

// //                     icon: const Icon(
// //                       Icons.menu,
// //                       size: 32,
// //                     ),
// //                   ),

// //                   // BACK

// //                   IconButton(

// //                     onPressed: () {

// //                       if (Navigator.canPop(
// //                           context)) {

// //                         Navigator.pop(
// //                             context);
// //                       }
// //                     },

// //                     icon: const Icon(
// //                       Icons.arrow_back,
// //                       size: 32,
// //                     ),
// //                   ),

// //                   const Spacer(),
// //                 ],
// //               ),

// //               const SizedBox(
// //                   height: 10),

// //               // =================================================
// //               // TITLE
// //               // =================================================

// //               const Text(

// //                 "Class History",

// //                 style: TextStyle(

// //                   fontSize: 40,

// //                   fontWeight:
// //                       FontWeight.bold,
// //                 ),
// //               ),

// //               const SizedBox(
// //                   height: 20),

// //               // =================================================
// //               // BODY
// //               // =================================================

// //               Expanded(

// //                 child: loading

// //                     ? const Center(
// //                         child:
// //                             CircularProgressIndicator(),
// //                       )

// //                     : history.isEmpty

// //                         ? const Center(
// //                             child: Text(

// //                               "No History Found",

// //                               style: TextStyle(

// //                                 fontSize: 20,

// //                                 fontWeight:
// //                                     FontWeight.bold,
// //                               ),
// //                             ),
// //                           )

// //                         : RefreshIndicator(

// //                             onRefresh:
// //                                 fetchHistory,

// //                             child:
// //                                 ListView.builder(

// //                               itemCount:
// //                                   history.length,

// //                               itemBuilder:
// //                                   (context,
// //                                       index) {

// //                                 return historyCard(
// //                                   history[index],
// //                                 );
// //                               },
// //                             ),
// //                           ),
// //               ),
// //             ],
// //           ),
// //         ),
// //       ),
// //     );
// //   }
// // }