import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/TutorAddSubject.dart';
import 'package:house_of_tutor/TutorDrawer.dart';
import 'package:house_of_tutor/TutorHome.dart';
import 'package:house_of_tutor/TutorStudentRequest.dart';
import 'package:house_of_tutor/services/api_client.dart';

// =====================================================
// AVAILABLE SLOT MODEL
// This class stores one available slot received from API.
// =====================================================

class AvailableSlot {
  final String day;
  final String time;
  final DateTime classDate;

  AvailableSlot({
    required this.day,
    required this.time,
    required this.classDate,
  });

  // Convert API JSON response into AvailableSlot object.
  factory AvailableSlot.fromJson(Map<String, dynamic> json) {
    return AvailableSlot(
      day: json['day']?.toString() ?? '',
      time: json['time']?.toString() ?? '',
      classDate: DateTime.parse(json['classDate'].toString()),
    );
  }
}

// =====================================================
// TUTOR TODAY CLASSES SCREEN
// =====================================================

class TutorTodayClasses extends StatefulWidget {
  const TutorTodayClasses({super.key});

  @override
  State<TutorTodayClasses> createState() => _TutorTodayClassesState();
}

class _TutorTodayClassesState extends State<TutorTodayClasses> {

  // =====================================================
  // VARIABLES
  // =====================================================

  // Bottom navigation selected index.
  // 0 = Schedule, 1 = Request, 2 = Today, 3 = Add.
  int currentIndex = 2;

  // True while today's classes are loading.
  bool loading = true;

  // Stores classes received from backend API.
  List<dynamic> classes = [];

  // Stores IDs of classes currently being processed.
  // Example: when Complete button is clicked.
  final Set<int> processingIds = {};

  // =====================================================
  // APP COLORS
  // Change colors here to update the screen theme.
  // =====================================================

  final Color mainColor = const Color(0xFF1E8E7E);
  final Color darkColor = const Color(0xFF176E64);
  final Color backgroundColor = const Color(0xFFF4F7F8);
  final Color textColor = const Color(0xFF263238);
  final Color secondaryTextColor = const Color(0xFF87949A);

  final Color successColor = const Color(0xFF269B69);
  final Color cancelColor = const Color(0xFFE05252);
  final Color rescheduleColor = const Color(0xFF3979D6);

  // =====================================================
  // INIT STATE
  // This function runs automatically when screen opens.
  // =====================================================

  @override
  void initState() {
    super.initState();

    // API function called when screen first opens.
    fetchTodayClasses();
  }

  // =====================================================
  // DATE AND TIME FUNCTIONS
  // =====================================================

  // Convert date into readable format.
  String formatDate(DateTime date) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  // Get weekday name from date.
  String getDayName(DateTime date) {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];

    return days[date.weekday - 1];
  }

  // Get class date from API response.
  DateTime? getClassDate(dynamic data) {
    final possibleKeys = [
      'class_date',
      'schedule_date',
      'date',
      'original_class_date',
      'request_date',
      'start_date',
    ];

    for (final key in possibleKeys) {
      final value = data[key];

      if (value != null && value.toString().trim().isNotEmpty) {
        try {
          return DateTime.parse(value.toString()).toLocal();
        } catch (_) {}
      }
    }

    return null;
  }

  // Get class day.
  String getClassDay(dynamic data) {
    final date = getClassDate(data);

    if (date != null) {
      return getDayName(date);
    }

    final possibleKeys = ['day', 'class_day', 'schedule_day'];

    for (final key in possibleKeys) {
      final value = data[key];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }

    return 'Day not available';
  }

  // Get formatted class date.
  String getClassDateText(dynamic data) {
    final date = getClassDate(data);

    return date != null ? formatDate(date) : 'Date not available';
  }

  // Get class time.
  String getClassTime(dynamic data) {
    return data['time']?.toString() ??
        data['class_time']?.toString() ??
        'Time not available';
  }

  // Get student initials for profile avatar.
  // Example: Ali Khan = AK.
  String getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));

    if (parts.isEmpty || name.trim().isEmpty) {
      return 'S';
    }

    if (parts.length == 1) {
      return parts.first[0].toUpperCase();
    }

    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  // =====================================================
  // MESSAGE FUNCTION
  // Shows success or error message.
  // =====================================================

  String getErrorMessage(dynamic body, String fallback) {
    return ApiClient.messageFromBody(body.toString()) ?? fallback;
  }

  void showMessage(
    String message, {
    bool success = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? successColor : cancelColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        margin: const EdgeInsets.all(15),
      ),
    );
  }

  // =====================================================
  // FETCH TODAY CLASSES API
  // GET /api/Tutor/today-classes
  //
  // Called from:
  // 1. initState()
  // 2. Refresh button
  // 3. Pull-to-refresh
  // 4. After completing/cancelling a class
  // 5. After sending a reschedule request
  // =====================================================

  Future<void> fetchTodayClasses() async {
    if (mounted) {
      setState(() {
        loading = true;
      });
    }

    try {
      final response = await ApiClient.get(
        '/api/Tutor/today-classes',
      );

      debugPrint('TODAY STATUS: ${response.statusCode}');
      debugPrint('TODAY BODY: ${response.body}');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(
          utf8.decode(response.bodyBytes),
        );

        List<dynamic> result = [];

        if (decoded is Map && decoded['data'] is List) {
          result = List<dynamic>.from(decoded['data']);
        } else if (decoded is List) {
          result = List<dynamic>.from(decoded);
        }

        if (mounted) {
          setState(() {
            classes = result;
          });
        }
      } else {
        showMessage(
          getErrorMessage(
            response.body,
            'Failed to load classes.',
          ),
        );
      }
    } catch (e) {
      debugPrint('TODAY ERROR: $e');
      showMessage('Error loading classes: $e');
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  // =====================================================
  // PROCESSING STATE
  // Prevents multiple clicks on the same class button.
  // =====================================================

  void setProcessing(int requestId, bool value) {
    if (!mounted) return;

    setState(() {
      if (value) {
        processingIds.add(requestId);
      } else {
        processingIds.remove(requestId);
      }
    });
  }

  // =====================================================
  // COMPLETE CLASS API
  // PUT /api/Tutor/complete-class/{requestId}
  //
  // Called when tutor clicks Complete button.
  // =====================================================

  Future<void> completeClass(int requestId) async {
    setProcessing(requestId, true);

    try {
      final response = await ApiClient.put(
        '/api/Tutor/complete-class/$requestId',
        {},
      );

      debugPrint('COMPLETE STATUS: ${response.statusCode}');
      debugPrint('COMPLETE BODY: ${response.body}');

      if (!mounted) return;

      if (response.statusCode == 200) {
        showMessage(
          'Class marked as completed successfully.',
          success: true,
        );

        // Refresh classes after successful completion.
        await fetchTodayClasses();
      } else {
        showMessage(
          getErrorMessage(
            response.body,
            'Failed to complete class.',
          ),
        );
      }
    } catch (e) {
      debugPrint('COMPLETE ERROR: $e');
      showMessage(e.toString());
    } finally {
      setProcessing(requestId, false);
    }
  }

  // =====================================================
  // CANCEL CLASS API
  // PUT /api/Tutor/cancel-class/{requestId}
  //
  // Called when tutor clicks Cancel button.
  // First asks for confirmation.
  // =====================================================

  Future<void> cancelClass(int requestId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Cancel Class?',
            style: TextStyle(
              fontWeight: FontWeight.bold,
            ),
          ),
          content: const Text(
            'Are you sure you want to cancel this class?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('No, Keep It'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: cancelColor,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Yes, Cancel'),
            ),
          ],
        );
      },
    );

    // Stop if tutor selects No.
    if (confirm != true) return;

    setProcessing(requestId, true);

    try {
      final response = await ApiClient.put(
        '/api/Tutor/cancel-class/$requestId',
        {},
      );

      debugPrint('CANCEL STATUS: ${response.statusCode}');
      debugPrint('CANCEL BODY: ${response.body}');

      if (!mounted) return;

      if (response.statusCode == 200) {
        showMessage(
          'Class cancelled successfully.',
          success: true,
        );

        // Reload today's classes.
        await fetchTodayClasses();
      } else {
        showMessage(
          getErrorMessage(
            response.body,
            'Failed to cancel class.',
          ),
        );
      }
    } catch (e) {
      debugPrint('CANCEL ERROR: $e');
      showMessage(e.toString());
    } finally {
      setProcessing(requestId, false);
    }
  }

  // =====================================================
  // GET AVAILABLE RESCHEDULE SLOTS
  // GET /api/Tutor/available-slots/{requestId}/Reschedule
  //
  // Called when tutor clicks Re-Schedule button.
  // =====================================================

  Future<List<AvailableSlot>> fetchAvailableSlots({
    required int requestId,
  }) async {
    const requestType = 'Reschedule';

    final endpoint =
        '/api/Tutor/available-slots/$requestId/$requestType';

    debugPrint('AVAILABLE SLOTS URL: $endpoint');

    final response = await ApiClient.get(endpoint);

    debugPrint('AVAILABLE SLOTS STATUS: ${response.statusCode}');
    debugPrint('AVAILABLE SLOTS BODY: ${response.body}');

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes),
    );

    if (response.statusCode != 200) {
      String message = 'Unable to load available slots.';

      if (decoded is Map && decoded['message'] != null) {
        message = decoded['message'].toString();
      } else {
        message = ApiClient.messageFromBody(response.body) ?? message;
      }

      throw Exception(message);
    }

    if (decoded is! Map) {
      throw Exception('Invalid available slots response.');
    }

    final slotsData = decoded['availableSlots'];

    if (slotsData is! List) {
      return [];
    }

    return slotsData
        .whereType<Map>()
        .map(
          (item) => AvailableSlot.fromJson(
            Map<String, dynamic>.from(item),
          ),
        )
        .toList();
  }

  // =====================================================
  // CREATE RESCHEDULE REQUEST API
  // POST /api/Tutor/create-reschedule
  //
  // Called after tutor selects an available slot
  // and clicks Send Re-Schedule Request.
  // =====================================================

  Future<bool> createScheduleRequest({
    required int requestId,
    required AvailableSlot slot,
  }) async {
    const endpoint = '/api/Tutor/create-reschedule';

    final date = slot.classDate;

    // Format date without timezone conversion.
    final String formattedDate =
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}T00:00:00';

    final body = {
      'parentRequestId': requestId,
      'newClassDate': formattedDate,
      'day': slot.day,
      'time': slot.time,
    };

    debugPrint('CREATE RESCHEDULE ENDPOINT: $endpoint');
    debugPrint('CREATE RESCHEDULE BODY: $body');

    final response = await ApiClient.post(
      endpoint,
      body,
    );

    debugPrint('CREATE RESCHEDULE STATUS: ${response.statusCode}');
    debugPrint('CREATE RESCHEDULE RESPONSE: ${response.body}');

    if (response.statusCode == 200) {
      return true;
    }

    String message = 'Unable to create re-schedule request.';

    try {
      final decoded = jsonDecode(
        utf8.decode(response.bodyBytes),
      );

      if (decoded is Map && decoded['message'] != null) {
        message = decoded['message'].toString();
      } else {
        message = ApiClient.messageFromBody(response.body) ?? message;
      }
    } catch (_) {
      message = ApiClient.messageFromBody(response.body) ?? message;
    }

    throw Exception(message);
  }

  // =====================================================
  // OPEN RESCHEDULE BOTTOM SHEET
  //
  // This function:
  // 1. Fetches available slots.
  // 2. Opens AvailableSlotsSheet.
  // 3. Sends selected slot to backend.
  // 4. Refreshes today's classes after success.
  // =====================================================

  Future<void> openAvailableSlots({
    required int requestId,
  }) async {
    if (requestId <= 0) {
      showMessage('Invalid class request ID.');
      return;
    }

    if (processingIds.contains(requestId)) return;

    setProcessing(requestId, true);

    try {
      final slotsFuture = fetchAvailableSlots(
        requestId: requestId,
      );

      if (!mounted) return;

      final result = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) {
          return AvailableSlotsSheet(
            slotsFuture: slotsFuture,
            mainColor: mainColor,
            textColor: textColor,
            backgroundColor: backgroundColor,
            formatDate: formatDate,

            // This function is called when tutor submits a slot.
            onSubmit: (slot) async {
              try {
                final success = await createScheduleRequest(
                  requestId: requestId,
                  slot: slot,
                );

                if (success && mounted) {
                  Navigator.pop(sheetContext, true);
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        e.toString().replaceFirst('Exception: ', ''),
                      ),
                      backgroundColor: cancelColor,
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
          );
        },
      );

      if (!mounted) return;

      if (result == true) {
        showMessage(
          'Re-Schedule request sent successfully.',
          success: true,
        );

        await fetchTodayClasses();
      }
    } catch (e) {
      debugPrint('AVAILABLE SLOT ERROR: $e');

      if (mounted) {
        showMessage(
          e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      setProcessing(requestId, false);
    }
  }

  // =====================================================
  // BOTTOM NAVIGATION
  //
  // This function controls screen navigation.
  //
  // 0 = TutorHome
  // 1 = TutorStudentRequest
  // 2 = TutorTodayClasses (current screen)
  // 3 = TutorAddSubject
  // =====================================================

  void navigateScreen(int value) {

    // Schedule screen.
    if (value == 0) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const TutorHome(),
        ),
      );
    }

    // Student requests screen.
    else if (value == 1) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const TutorStudentRequest(),
        ),
      );
    }

    // Today screen is already open.
    else if (value == 2) {
      return;
    }

    // Add subject screen.
    else if (value == 3) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => const TutorAddSubject(),
        ),
      );
    }
  }

  // =====================================================
  // REUSABLE SCHEDULE INFORMATION TILE
  //
  // Used inside each class card for:
  // Date, Day and Time.
  // =====================================================

  Widget scheduleInfo({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 9,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: const Color(0xFFEDF1F2),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: mainColor,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: secondaryTextColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =====================================================
  // REUSABLE ACTION BUTTON
  //
  // Used for Complete, Cancel and Re-Schedule.
  //
  // onTap receives the function that should run
  // when the button is clicked.
  // =====================================================

  Widget actionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    bool isLoading = false,
  }) {
    return Expanded(
      child: ElevatedButton(
        // Calls the supplied function when clicked.
        // Disabled while the API request is running.
        onPressed: isLoading ? null : onTap,

        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          disabledBackgroundColor: color.withOpacity(.45),
          elevation: 0,
          padding: const EdgeInsets.symmetric(
            horizontal: 3,
            vertical: 13,
          ),
          minimumSize: const Size(0, 45),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),

        child: isLoading
            ? const SizedBox(
                height: 17,
                width: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 15),
                    const SizedBox(width: 5),
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  // =====================================================
  // CLASS CARD
  //
  // This function creates one card for each class.
  // Data comes from the classes list.
  // =====================================================

  Widget classCard(dynamic data) {

    // Read class details from API response.
    final int requestId =
        (data['request_id'] as num?)?.toInt() ?? 0;

    final String student =
        data['student_name']?.toString() ?? 'Student';

    final String subject =
        data['course_name']?.toString() ?? 'Course';

    final String time = getClassTime(data);
    final String date = getClassDateText(data);
    final String day = getClassDay(data);

    // Check whether this class is processing.
    final bool isProcessing =
        processingIds.contains(requestId);

    return Container(
      margin: const EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: 17,
      ),

      // CARD STYLING.
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFE8EEEE),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF263238).withOpacity(.045),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [

          // =================================================
          // STUDENT INFORMATION SECTION
          // =================================================

          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [

                // Student initials avatar.
                Container(
                  height: 50,
                  width: 50,
                  decoration: BoxDecoration(
                    color: mainColor.withOpacity(.10),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Center(
                    child: Text(
                      getInitials(student),
                      style: TextStyle(
                        fontSize: 17,
                        color: mainColor,
                        fontWeight: FontWeight.bold,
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
                        student,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 5),

                      Row(
                        children: [
                          Icon(
                            Icons.menu_book_rounded,
                            size: 14,
                            color: mainColor,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              subject,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: secondaryTextColor,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 5),

                // Scheduled status.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5F1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.circle,
                        size: 7,
                        color: Color(0xFF269B69),
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Scheduled',
                        style: TextStyle(
                          color: Color(0xFF269B69),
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

          // Divider between student and schedule details.
          const Divider(
            height: 1,
            color: Color(0xFFEDF0F1),
          ),

          // =================================================
          // CLASS SCHEDULE SECTION
          // =================================================

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [

                const Text(
                  'CLASS SCHEDULE',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF8A969C),
                  ),
                ),

                const SizedBox(height: 12),

                // Date, Day and Time information.
                Row(
                  children: [
                    scheduleInfo(
                      icon: Icons.calendar_month_rounded,
                      label: 'DATE',
                      value: date,
                    ),

                    const SizedBox(width: 8),

                    scheduleInfo(
                      icon: Icons.today_rounded,
                      label: 'DAY',
                      value: day,
                    ),

                    const SizedBox(width: 8),

                    scheduleInfo(
                      icon: Icons.access_time_rounded,
                      label: 'TIME',
                      value: time,
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                const Text(
                  'MANAGE CLASS',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF8A969C),
                  ),
                ),

                const SizedBox(height: 12),

                // =================================================
                // COMPLETE AND CANCEL BUTTONS
                // =================================================

                Row(
                  children: [

                    // COMPLETE BUTTON.
                    actionButton(
                      label: 'Complete',
                      icon: Icons.check_circle_outline,
                      color: successColor,
                      isLoading: isProcessing,

                      // When clicked, completeClass() runs.
                      onTap: () {
                        completeClass(requestId);
                      },
                    ),

                    const SizedBox(width: 9),

                    // CANCEL BUTTON.
                    actionButton(
                      label: 'Cancel',
                      icon: Icons.close_rounded,
                      color: cancelColor,
                      isLoading: isProcessing,

                      // When clicked, cancelClass() runs.
                      onTap: () {
                        cancelClass(requestId);
                      },
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // =================================================
                // RE-SCHEDULE BUTTON
                // =================================================

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    // Opens available slots bottom sheet.
                    onPressed: isProcessing
                        ? null
                        : () {
                            openAvailableSlots(
                              requestId: requestId,
                            );
                          },

                    icon: const Icon(
                      Icons.event_repeat_rounded,
                      size: 18,
                    ),

                    label: const Text(
                      'Re-Schedule Class',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),

                    style: ElevatedButton.styleFrom(
                      backgroundColor: rescheduleColor,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor:
                          rescheduleColor.withOpacity(.45),
                      elevation: 0,
                      minimumSize: const Size(double.infinity, 45),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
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
  // EMPTY STATE
  //
  // Shown when tutor has no classes today.
  // =====================================================

  Widget emptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 30,
          vertical: 65,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [

            Container(
              height: 105,
              width: 105,
              decoration: BoxDecoration(
                color: mainColor.withOpacity(.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.calendar_month_rounded,
                color: mainColor,
                size: 48,
              ),
            ),

            const SizedBox(height: 22),

            Text(
              'No Classes Today',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),

            const SizedBox(height: 9),

            Text(
              'You do not have any scheduled classes today. '
              'Your upcoming classes will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: secondaryTextColor,
                fontSize: 13,
                height: 1.6,
              ),
            ),

            const SizedBox(height: 22),

            // Refresh button calls fetchTodayClasses().
            OutlinedButton.icon(
              onPressed: fetchTodayClasses,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Refresh'),
              style: OutlinedButton.styleFrom(
                foregroundColor: mainColor,
                side: BorderSide(color: mainColor),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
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
  // APP BAR
  // =====================================================

  PreferredSizeWidget buildAppBar() {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      centerTitle: true,

      // Drawer menu icon color.
      iconTheme: IconThemeData(color: mainColor),

      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/images/logo.png',
            height: 30,
            errorBuilder: (context, error, stackTrace) {
              return Icon(
                Icons.school_rounded,
                color: mainColor,
                size: 28,
              );
            },
          ),

          const SizedBox(width: 9),

          Text(
            'House of Tutor',
            style: TextStyle(
              color: mainColor,
              fontWeight: FontWeight.bold,
              fontSize: 19,
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // HEADER SECTION
  //
  // Shows today's date and total classes.
  // =====================================================

  Widget buildHeader() {
    final now = DateTime.now();

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 22),
      padding: const EdgeInsets.all(21),

      // Gradient background styling.
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            mainColor,
            darkColor,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: mainColor.withOpacity(.20),
            blurRadius: 15,
            offset: const Offset(0, 7),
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
                  "Today's Classes",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 23,
                  ),
                ),
              ),

              // Total classes count.
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(.17),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.school_rounded,
                      size: 15,
                      color: Colors.white,
                    ),

                    const SizedBox(width: 6),

                    Text(
                      '${classes.length} Classes',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          const Text(
            'Manage your daily teaching schedule.',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 13,
            ),
          ),

          const SizedBox(height: 20),

          // Today's date container.
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 13,
            ),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.13),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 17,
                  color: Colors.white,
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: Text(
                    '${getDayName(now)}, ${formatDate(now)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),

                const Icon(
                  Icons.access_time_rounded,
                  size: 16,
                  color: Colors.white70,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // BUILD METHOD
  //
  // Main UI of the screen.
  // Flutter automatically calls this method.
  // =====================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,

      // Drawer navigation.
      drawer: const TutorDrawer(),

      // AppBar function is called here.
      appBar: buildAppBar(),

      // =================================================
      // BODY
      // =================================================

      body: loading

          // Show loading indicator while API is running.
          ? Center(
              child: CircularProgressIndicator(
                color: mainColor,
              ),
            )

          // RefreshIndicator allows pull-to-refresh.
          : RefreshIndicator(
              color: mainColor,

              // Calls API again when user pulls down.
              onRefresh: fetchTodayClasses,

              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(
                  top: 12,
                  bottom: 25,
                ),
                children: [

                  // Header function called here.
                  buildHeader(),

                  // Section title.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      18,
                      0,
                      18,
                      14,
                    ),
                    child: Row(
                      children: [
                        Text(
                          'Your Classes',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),

                        const Spacer(),

                        Text(
                          '${classes.length} sessions',
                          style: TextStyle(
                            fontSize: 12,
                            color: secondaryTextColor,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // If no classes, show empty state.
                  if (classes.isEmpty)

                    emptyState()

                  // Otherwise create a card for every class.
                  else

                    ...classes.map(
                      (item) => classCard(item),
                    ),
                ],
              ),
            ),

      // =================================================
      // BOTTOM NAVIGATION BAR
      // =================================================

      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(.05),
              blurRadius: 12,
              offset: const Offset(0, -3),
            ),
          ],
        ),

        child: BottomNavigationBar(

          // This variable decides which tab is selected.
          currentIndex: currentIndex,

          selectedItemColor: mainColor,
          unselectedItemColor: const Color(0xFF9AA5AA),
          backgroundColor: Colors.white,
          elevation: 0,
          type: BottomNavigationBarType.fixed,

          selectedFontSize: 11,
          unselectedFontSize: 11,

          // =================================================
          // BOTTOM NAVIGATION BUTTON CLICK
          // =================================================

          onTap: (value) {

            // Update selected tab index.
            setState(() {
              currentIndex = value;
            });

            // Navigate to selected screen.
            navigateScreen(value);
          },

          items: const [

            // TAB 0: Schedule.
            BottomNavigationBarItem(
              icon: Icon(Icons.calendar_month_outlined),
              activeIcon: Icon(Icons.calendar_month_rounded),
              label: 'Schedule',
            ),

            // TAB 1: Student Requests.
            BottomNavigationBarItem(
              icon: Icon(Icons.people_outline_rounded),
              activeIcon: Icon(Icons.people_rounded),
              label: 'Request',
            ),

            // TAB 2: Today.
            BottomNavigationBarItem(
              icon: Icon(Icons.school_outlined),
              activeIcon: Icon(Icons.school_rounded),
              label: 'Today',
            ),

            // TAB 3: Add Subject.
            BottomNavigationBarItem(
              icon: Icon(Icons.add_circle_outline_rounded),
              activeIcon: Icon(Icons.add_circle_rounded),
              label: 'Add',
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================
// AVAILABLE RESCHEDULE SLOTS BOTTOM SHEET
//
// This screen opens when tutor clicks Re-Schedule.
// It displays available slots and lets tutor select one.
// =====================================================

class AvailableSlotsSheet extends StatefulWidget {

  // Future containing available slots from API.
  final Future<List<AvailableSlot>> slotsFuture;

  // Colors received from main screen.
  final Color mainColor;
  final Color textColor;
  final Color backgroundColor;

  // Date formatting function received from main screen.
  final String Function(DateTime) formatDate;

  // Function called when tutor submits selected slot.
  final Future<void> Function(AvailableSlot slot) onSubmit;

  const AvailableSlotsSheet({
    super.key,
    required this.slotsFuture,
    required this.mainColor,
    required this.textColor,
    required this.backgroundColor,
    required this.formatDate,
    required this.onSubmit,
  });

  @override
  State<AvailableSlotsSheet> createState() =>
      _AvailableSlotsSheetState();
}

class _AvailableSlotsSheetState extends State<AvailableSlotsSheet> {

  // Stores the slot selected by tutor.
  AvailableSlot? selectedSlot;

  // Prevents multiple submit clicks.
  bool submitting = false;

  final Color accentColor = const Color(0xFF3979D6);

  // =====================================================
  // BUILD BOTTOM SHEET
  // =====================================================

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * .85,
      ),

      decoration: const BoxDecoration(
        color: Color(0xFFF4F7F8),
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(26),
        ),
      ),

      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [

          const SizedBox(height: 12),

          // Small drag indicator.
          Container(
            height: 5,
            width: 45,
            decoration: BoxDecoration(
              color: const Color(0xFFD5DDDF),
              borderRadius: BorderRadius.circular(10),
            ),
          ),

          // =================================================
          // BOTTOM SHEET HEADER
          // =================================================

          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 15),
            child: Row(
              children: [
                Container(
                  height: 48,
                  width: 48,
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(.12),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(
                    Icons.event_repeat_rounded,
                    color: accentColor,
                    size: 25,
                  ),
                ),

                const SizedBox(width: 13),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Re-Schedule Class',
                        style: TextStyle(
                          color: widget.textColor,
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 4),

                      const Text(
                        'Select one of the available slots',
                        style: TextStyle(
                          color: Color(0xFF87949A),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),

                // Close bottom sheet button.
                IconButton(
                  onPressed: submitting
                      ? null
                      : () => Navigator.pop(context, false),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // =================================================
          // AVAILABLE SLOTS FROM API
          // =================================================

          Flexible(
            child: FutureBuilder<List<AvailableSlot>>(

              // Future received from main screen.
              future: widget.slotsFuture,

              builder: (context, snapshot) {

                // Loading state.
                if (snapshot.connectionState ==
                    ConnectionState.waiting) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(45),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(
                            color: widget.mainColor,
                          ),

                          const SizedBox(height: 16),

                          const Text(
                            'Finding available slots...',
                            style: TextStyle(
                              color: Color(0xFF87949A),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                // Error state.
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(25),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: Color(0xFFE05252),
                            size: 45,
                          ),

                          const SizedBox(height: 12),

                          const Text(
                            'Unable to Load Slots',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),

                          const SizedBox(height: 8),

                          Text(
                            snapshot.error
                                .toString()
                                .replaceFirst('Exception: ', ''),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFF87949A),
                              fontSize: 12,
                            ),
                          ),

                          const SizedBox(height: 15),

                          OutlinedButton.icon(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close_rounded),
                            label: const Text('Close'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                // Get slots from API response.
                final slots = snapshot.data ?? [];

                // Empty slots state.
                if (slots.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            height: 85,
                            width: 85,
                            decoration: BoxDecoration(
                              color: accentColor.withOpacity(.10),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.event_busy_rounded,
                              size: 40,
                              color: accentColor,
                            ),
                          ),

                          const SizedBox(height: 17),

                          const Text(
                            'No Available Slots',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF263238),
                            ),
                          ),

                          const SizedBox(height: 8),

                          const Text(
                            'No suitable future slots were found for this class.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.5,
                              color: Color(0xFF87949A),
                            ),
                          ),

                          const SizedBox(height: 20),

                          OutlinedButton(
                            onPressed: () {
                              Navigator.pop(context, false);
                            },
                            child: const Text('Close'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                // =================================================
                // DISPLAY AVAILABLE SLOT LIST
                // =================================================

                return ListView(
                  padding: const EdgeInsets.fromLTRB(
                    18,
                    17,
                    18,
                    15,
                  ),
                  children: [

                    // Information message.
                    Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: accentColor.withOpacity(.08),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: accentColor.withOpacity(.15),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            color: accentColor,
                            size: 20,
                          ),

                          const SizedBox(width: 10),

                          const Expanded(
                            child: Text(
                              'Choose a future date for this class.',
                              style: TextStyle(
                                color: Color(0xFF263238),
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ),

                          Text(
                            '${slots.length} slots',
                            style: TextStyle(
                              color: accentColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    const Text(
                      'AVAILABLE SLOTS',
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 1,
                        color: Color(0xFF87949A),
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 10),

                    // Create a selectable card for every slot.
                    ...slots.map((slot) {

                      // Check whether this slot is selected.
                      final bool isSelected =
                          selectedSlot == slot;

                      return InkWell(
                        onTap: submitting
                            ? null
                            : () {
                                // Save selected slot in variable.
                                setState(() {
                                  selectedSlot = slot;
                                });
                              },

                        borderRadius: BorderRadius.circular(16),

                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(15),

                          decoration: BoxDecoration(
                            color: isSelected
                                ? accentColor.withOpacity(.08)
                                : Colors.white,

                            borderRadius: BorderRadius.circular(16),

                            border: Border.all(
                              color: isSelected
                                  ? accentColor
                                  : const Color(0xFFE5EBED),
                              width: isSelected ? 1.6 : 1,
                            ),

                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(.025),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),

                          child: Row(
                            children: [

                              // Calendar icon.
                              Container(
                                height: 45,
                                width: 45,
                                decoration: BoxDecoration(
                                  color: accentColor.withOpacity(.10),
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: Icon(
                                  Icons.calendar_month_rounded,
                                  color: accentColor,
                                  size: 22,
                                ),
                              ),

                              const SizedBox(width: 12),

                              // Slot date, day and time.
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      slot.day,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: widget.textColor,
                                      ),
                                    ),

                                    const SizedBox(height: 4),

                                    Text(
                                      widget.formatDate(slot.classDate),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF87949A),
                                      ),
                                    ),

                                    const SizedBox(height: 5),

                                    Row(
                                      children: [
                                        Icon(
                                          Icons.access_time_rounded,
                                          size: 14,
                                          color: accentColor,
                                        ),

                                        const SizedBox(width: 4),

                                        Text(
                                          slot.time,
                                          style: TextStyle(
                                            color: accentColor,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),

                              // Selection indicator.
                              Icon(
                                isSelected
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_off_rounded,
                                color: isSelected
                                    ? accentColor
                                    : const Color(0xFFB7C1C5),
                                size: 23,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                );
              },
            ),
          ),

          // =================================================
          // SUBMIT BUTTON SECTION
          // =================================================

          Container(
            padding: EdgeInsets.fromLTRB(
              18,
              14,
              18,
              MediaQuery.of(context).viewInsets.bottom + 18,
            ),

            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(.04),
                  blurRadius: 12,
                  offset: const Offset(0, -3),
                ),
              ],
            ),

            child: SafeArea(
              top: false,
              child: SizedBox(
                width: double.infinity,
                height: 50,

                child: ElevatedButton(

                  // Button is disabled if no slot is selected.
                  onPressed: selectedSlot == null || submitting
                      ? null
                      : () async {

                          // Start loading.
                          setState(() {
                            submitting = true;
                          });

                          // Call submit function from main screen.
                          await widget.onSubmit(selectedSlot!);

                          if (mounted) {
                            setState(() {
                              submitting = false;
                            });
                          }
                        },

                  style: ElevatedButton.styleFrom(
                    backgroundColor: accentColor,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        accentColor.withOpacity(.35),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),

                  child: submitting
                      ? const SizedBox(
                          height: 21,
                          width: 21,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.send_rounded,
                              size: 18,
                            ),

                            SizedBox(width: 9),

                            Text(
                              'Send Re-Schedule Request',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
























// import 'dart:convert';

// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/TutorAddSubject.dart';
// import 'package:house_of_tutor/TutorDrawer.dart';
// import 'package:house_of_tutor/TutorHome.dart';
// import 'package:house_of_tutor/TutorStudentRequest.dart';
// import 'package:house_of_tutor/services/api_client.dart';

// // =====================================================
// // AVAILABLE SLOT MODEL
// // =====================================================

// class AvailableSlot {
//   final String day;
//   final String time;
//   final DateTime classDate;

//   AvailableSlot({
//     required this.day,
//     required this.time,
//     required this.classDate,
//   });

//   factory AvailableSlot.fromJson(Map<String, dynamic> json) {
//     return AvailableSlot(
//       day: json['day']?.toString() ?? '',
//       time: json['time']?.toString() ?? '',
//       classDate: DateTime.parse(json['classDate'].toString()),
//     );
//   }
// }

// // =====================================================
// // TUTOR TODAY CLASSES
// // =====================================================

// class TutorTodayClasses extends StatefulWidget {
//   const TutorTodayClasses({super.key});

//   @override
//   State<TutorTodayClasses> createState() => _TutorTodayClassesState();
// }

// class _TutorTodayClassesState extends State<TutorTodayClasses> {
//   int currentIndex = 2;

//   bool loading = true;
//   List<dynamic> classes = [];

//   final Color mainColor = const Color(0xFF1E8E7E);
//   final Color backgroundColor = const Color(0xFFF4F7F8);
//   final Color textColor = const Color(0xFF263238);

//   final Set<int> processingIds = {};

//   @override
//   void initState() {
//     super.initState();
//     fetchTodayClasses();
//   }

//   // =====================================================
//   // DATE AND TIME HELPERS
//   // =====================================================

//   String formatDate(DateTime date) {
//     const months = [
//       'January',
//       'February',
//       'March',
//       'April',
//       'May',
//       'June',
//       'July',
//       'August',
//       'September',
//       'October',
//       'November',
//       'December',
//     ];

//     return '${date.day} ${months[date.month - 1]} ${date.year}';
//   }

//   String getDayName(DateTime date) {
//     const days = [
//       'Monday',
//       'Tuesday',
//       'Wednesday',
//       'Thursday',
//       'Friday',
//       'Saturday',
//       'Sunday',
//     ];

//     return days[date.weekday - 1];
//   }

//   DateTime? getClassDate(dynamic data) {
//     final possibleKeys = [
//       'class_date',
//       'schedule_date',
//       'date',
//       'original_class_date',
//       'request_date',
//       'start_date',
//     ];

//     for (final key in possibleKeys) {
//       final value = data[key];

//       if (value != null && value.toString().trim().isNotEmpty) {
//         try {
//           return DateTime.parse(value.toString()).toLocal();
//         } catch (_) {}
//       }
//     }

//     return null;
//   }

//   String getClassDay(dynamic data) {
//     final date = getClassDate(data);

//     if (date != null) {
//       return getDayName(date);
//     }

//     final possibleKeys = ['day', 'class_day', 'schedule_day'];

//     for (final key in possibleKeys) {
//       final value = data[key];

//       if (value != null && value.toString().trim().isNotEmpty) {
//         return value.toString();
//       }
//     }

//     return 'Day not available';
//   }

//   String getClassDateText(dynamic data) {
//     final date = getClassDate(data);

//     return date != null ? formatDate(date) : 'Date not available';
//   }

//   String getClassTime(dynamic data) {
//     return data['time']?.toString() ??
//         data['class_time']?.toString() ??
//         'Time not available';
//   }

//   String getInitials(String name) {
//     final parts = name.trim().split(RegExp(r'\s+'));

//     if (parts.isEmpty || name.trim().isEmpty) {
//       return 'S';
//     }

//     if (parts.length == 1) {
//       return parts.first[0].toUpperCase();
//     }

//     return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
//   }

//   String getErrorMessage(dynamic body, String fallback) {
//     return ApiClient.messageFromBody(body.toString()) ?? fallback;
//   }

//   void showMessage(
//     String message, {
//     bool success = false,
//   }) {
//     if (!mounted) return;

//     ScaffoldMessenger.of(context).showSnackBar(
//       SnackBar(
//         content: Text(message),
//         backgroundColor: success
//             ? const Color(0xFF269B69)
//             : const Color(0xFFE05252),
//         behavior: SnackBarBehavior.floating,
//         shape: RoundedRectangleBorder(
//           borderRadius: BorderRadius.circular(12),
//         ),
//       ),
//     );
//   }

//   // =====================================================
//   // FETCH TODAY CLASSES
//   // =====================================================

//   Future<void> fetchTodayClasses() async {
//     if (mounted) {
//       setState(() => loading = true);
//     }

//     try {
//       final response = await ApiClient.get('/api/Tutor/today-classes');

//       debugPrint('TODAY STATUS: ${response.statusCode}');
//       debugPrint('TODAY BODY: ${response.body}');

//       if (response.statusCode == 200) {
//         final decoded = jsonDecode(
//           utf8.decode(response.bodyBytes),
//         );

//         List<dynamic> result = [];

//         if (decoded is Map && decoded['data'] is List) {
//           result = List<dynamic>.from(decoded['data']);
//         } else if (decoded is List) {
//           result = List<dynamic>.from(decoded);
//         }

//         if (mounted) {
//           setState(() {
//             classes = result;
//           });
//         }
//       } else {
//         showMessage(
//           getErrorMessage(
//             response.body,
//             'Failed to load classes.',
//           ),
//         );
//       }
//     } catch (e) {
//       debugPrint('TODAY ERROR: $e');
//       showMessage('Error loading classes: $e');
//     } finally {
//       if (mounted) {
//         setState(() => loading = false);
//       }
//     }
//   }

//   // =====================================================
//   // PROCESSING STATE
//   // =====================================================

//   void setProcessing(int requestId, bool value) {
//     if (!mounted) return;

//     setState(() {
//       if (value) {
//         processingIds.add(requestId);
//       } else {
//         processingIds.remove(requestId);
//       }
//     });
//   }

//   // =====================================================
//   // COMPLETE CLASS
//   // =====================================================

//   Future<void> completeClass(int requestId) async {
//     setProcessing(requestId, true);

//     try {
//       final response = await ApiClient.put(
//         '/api/Tutor/complete-class/$requestId',
//         {},
//       );

//       debugPrint('COMPLETE STATUS: ${response.statusCode}');
//       debugPrint('COMPLETE BODY: ${response.body}');

//       if (!mounted) return;

//       if (response.statusCode == 200) {
//         showMessage(
//           'Class marked as completed successfully.',
//           success: true,
//         );

//         await fetchTodayClasses();
//       } else {
//         showMessage(
//           getErrorMessage(
//             response.body,
//             'Failed to complete class.',
//           ),
//         );
//       }
//     } catch (e) {
//       debugPrint('COMPLETE ERROR: $e');
//       showMessage(e.toString());
//     } finally {
//       setProcessing(requestId, false);
//     }
//   }

//   // =====================================================
//   // CANCEL CLASS
//   // =====================================================

//   Future<void> cancelClass(int requestId) async {
//     final confirm = await showDialog<bool>(
//       context: context,
//       builder: (dialogContext) {
//         return AlertDialog(
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(20),
//           ),
//           title: const Text(
//             'Cancel Class?',
//             style: TextStyle(fontWeight: FontWeight.bold),
//           ),
//           content: const Text(
//             'Are you sure you want to cancel this class?',
//           ),
//           actions: [
//             TextButton(
//               onPressed: () => Navigator.pop(dialogContext, false),
//               child: const Text('No, Keep It'),
//             ),
//             ElevatedButton(
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: const Color(0xFFE05252),
//                 foregroundColor: Colors.white,
//               ),
//               onPressed: () => Navigator.pop(dialogContext, true),
//               child: const Text('Yes, Cancel'),
//             ),
//           ],
//         );
//       },
//     );

//     if (confirm != true) return;

//     setProcessing(requestId, true);

//     try {
//       final response = await ApiClient.put(
//         '/api/Tutor/cancel-class/$requestId',
//         {},
//       );

//       debugPrint('CANCEL STATUS: ${response.statusCode}');
//       debugPrint('CANCEL BODY: ${response.body}');

//       if (!mounted) return;

//       if (response.statusCode == 200) {
//         showMessage(
//           'Class cancelled successfully.',
//           success: true,
//         );

//         await fetchTodayClasses();
//       } else {
//         showMessage(
//           getErrorMessage(
//             response.body,
//             'Failed to cancel class.',
//           ),
//         );
//       }
//     } catch (e) {
//       debugPrint('CANCEL ERROR: $e');
//       showMessage(e.toString());
//     } finally {
//       setProcessing(requestId, false);
//     }
//   }

//   // =====================================================
//   // GET AVAILABLE RESCHEDULE SLOTS FROM BACKEND
//   // =====================================================

//   Future<List<AvailableSlot>> fetchAvailableSlots({
//     required int requestId,
//   }) async {
//     const requestType = 'Reschedule';

//     final endpoint =
//         '/api/Tutor/available-slots/$requestId/$requestType';

//     debugPrint('AVAILABLE SLOTS URL: $endpoint');

//     final response = await ApiClient.get(endpoint);

//     debugPrint('AVAILABLE SLOTS STATUS: ${response.statusCode}');
//     debugPrint('AVAILABLE SLOTS BODY: ${response.body}');

//     final decoded = jsonDecode(
//       utf8.decode(response.bodyBytes),
//     );

//     if (response.statusCode != 200) {
//       String message = 'Unable to load available slots.';

//       if (decoded is Map && decoded['message'] != null) {
//         message = decoded['message'].toString();
//       } else {
//         message = ApiClient.messageFromBody(response.body) ?? message;
//       }

//       throw Exception(message);
//     }

//     if (decoded is! Map) {
//       throw Exception('Invalid available slots response.');
//     }

//     final slotsData = decoded['availableSlots'];

//     if (slotsData is! List) {
//       return [];
//     }

//     return slotsData
//         .whereType<Map>()
//         .map(
//           (item) => AvailableSlot.fromJson(
//             Map<String, dynamic>.from(item),
//           ),
//         )
//         .toList();
//   }

//   // =====================================================
//   // CREATE RESCHEDULE REQUEST
//   // =====================================================

//   Future<bool> createScheduleRequest({
//     required int requestId,
//     required AvailableSlot slot,
//   }) async {
//     const endpoint = '/api/Tutor/create-reschedule';

//     // Send date at midnight without timezone conversion.
//     final date = slot.classDate;

//     final String formattedDate =
//         '${date.year.toString().padLeft(4, '0')}-'
//         '${date.month.toString().padLeft(2, '0')}-'
//         '${date.day.toString().padLeft(2, '0')}T00:00:00';

//     final body = {
//       'parentRequestId': requestId,
//       'newClassDate': formattedDate,
//       'day': slot.day,
//       'time': slot.time,
//     };

//     debugPrint('CREATE RESCHEDULE ENDPOINT: $endpoint');
//     debugPrint('CREATE RESCHEDULE BODY: $body');

//     final response = await ApiClient.post(
//       endpoint,
//       body,
//     );

//     debugPrint('CREATE RESCHEDULE STATUS: ${response.statusCode}');
//     debugPrint('CREATE RESCHEDULE RESPONSE: ${response.body}');

//     if (response.statusCode == 200) {
//       return true;
//     }

//     String message = 'Unable to create re-schedule request.';

//     try {
//       final decoded = jsonDecode(
//         utf8.decode(response.bodyBytes),
//       );

//       if (decoded is Map && decoded['message'] != null) {
//         message = decoded['message'].toString();
//       } else {
//         message = ApiClient.messageFromBody(response.body) ?? message;
//       }
//     } catch (_) {
//       message = ApiClient.messageFromBody(response.body) ?? message;
//     }

//     throw Exception(message);
//   }

//   // =====================================================
//   // OPEN AVAILABLE RESCHEDULE SLOTS BOTTOM SHEET
//   // =====================================================

//   Future<void> openAvailableSlots({
//     required int requestId,
//   }) async {
//     if (requestId <= 0) {
//       showMessage('Invalid class request ID.');
//       return;
//     }

//     if (processingIds.contains(requestId)) return;

//     setProcessing(requestId, true);

//     try {
//       final slotsFuture = fetchAvailableSlots(
//         requestId: requestId,
//       );

//       if (!mounted) return;

//       final result = await showModalBottomSheet<bool>(
//         context: context,
//         isScrollControlled: true,
//         backgroundColor: Colors.transparent,
//         builder: (sheetContext) {
//           return AvailableSlotsSheet(
//             slotsFuture: slotsFuture,
//             mainColor: mainColor,
//             textColor: textColor,
//             backgroundColor: backgroundColor,
//             formatDate: formatDate,
//             onSubmit: (slot) async {
//               try {
//                 final success = await createScheduleRequest(
//                   requestId: requestId,
//                   slot: slot,
//                 );

//                 if (success && mounted) {
//                   Navigator.pop(sheetContext, true);
//                 }
//               } catch (e) {
//                 if (mounted) {
//                   ScaffoldMessenger.of(context).showSnackBar(
//                     SnackBar(
//                       content: Text(
//                         e.toString().replaceFirst('Exception: ', ''),
//                       ),
//                       backgroundColor: const Color(0xFFE05252),
//                       behavior: SnackBarBehavior.floating,
//                     ),
//                   );
//                 }
//               }
//             },
//           );
//         },
//       );

//       if (!mounted) return;

//       if (result == true) {
//         showMessage(
//           'Re-Schedule request sent successfully.',
//           success: true,
//         );

//         await fetchTodayClasses();
//       }
//     } catch (e) {
//       debugPrint('AVAILABLE SLOT ERROR: $e');

//       if (mounted) {
//         showMessage(
//           e.toString().replaceFirst('Exception: ', ''),
//         );
//       }
//     } finally {
//       setProcessing(requestId, false);
//     }
//   }

//   // =====================================================
//   // NAVIGATION
//   // =====================================================

//   void navigateScreen(int value) {
//     if (value == 0) {
//       Navigator.pushReplacement(
//         context,
//         MaterialPageRoute(
//           builder: (_) => const TutorHome(),
//         ),
//       );
//     } else if (value == 1) {
//       Navigator.pushReplacement(
//         context,
//         MaterialPageRoute(
//           builder: (_) => const TutorStudentRequest(),
//         ),
//       );
//     } else if (value == 2) {
//       return;
//     } else if (value == 3) {
//       Navigator.pushReplacement(
//         context,
//         MaterialPageRoute(
//           builder: (_) => const TutorAddSubject(),
//         ),
//       );
//     }
//   }

//   // =====================================================
//   // DATE / TIME INFORMATION TILE
//   // =====================================================

//   Widget scheduleInfo({
//     required IconData icon,
//     required String label,
//     required String value,
//   }) {
//     return Expanded(
//       child: Container(
//         padding: const EdgeInsets.symmetric(
//           horizontal: 9,
//           vertical: 12,
//         ),
//         decoration: BoxDecoration(
//           color: backgroundColor,
//           borderRadius: BorderRadius.circular(12),
//         ),
//         child: Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Row(
//               children: [
//                 Icon(icon, size: 15, color: mainColor),
//                 const SizedBox(width: 5),
//                 Expanded(
//                   child: Text(
//                     label,
//                     maxLines: 1,
//                     style: const TextStyle(
//                       fontSize: 10,
//                       fontWeight: FontWeight.w600,
//                       color: Color(0xFF87949A),
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//             const SizedBox(height: 8),
//             Text(
//               value,
//               maxLines: 2,
//               overflow: TextOverflow.ellipsis,
//               style: TextStyle(
//                 color: textColor,
//                 fontWeight: FontWeight.bold,
//                 fontSize: 11,
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // =====================================================
//   // ACTION BUTTON
//   // =====================================================

//   Widget actionButton({
//     required String label,
//     required IconData icon,
//     required Color color,
//     required VoidCallback onTap,
//     bool isLoading = false,
//   }) {
//     return Expanded(
//       child: ElevatedButton(
//         onPressed: isLoading ? null : onTap,
//         style: ElevatedButton.styleFrom(
//           backgroundColor: color,
//           foregroundColor: Colors.white,
//           disabledBackgroundColor: color.withOpacity(.45),
//           elevation: 0,
//           padding: const EdgeInsets.symmetric(
//             horizontal: 3,
//             vertical: 12,
//           ),
//           minimumSize: const Size(0, 43),
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(11),
//           ),
//         ),
//         child: isLoading
//             ? const SizedBox(
//                 height: 16,
//                 width: 16,
//                 child: CircularProgressIndicator(
//                   strokeWidth: 2,
//                   color: Colors.white,
//                 ),
//               )
//             : FittedBox(
//                 fit: BoxFit.scaleDown,
//                 child: Row(
//                   mainAxisSize: MainAxisSize.min,
//                   children: [
//                     Icon(icon, size: 15),
//                     const SizedBox(width: 4),
//                     Text(
//                       label,
//                       style: const TextStyle(
//                         fontSize: 11,
//                         fontWeight: FontWeight.bold,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//       ),
//     );
//   }

//   // =====================================================
//   // CLASS CARD
//   // =====================================================

//   Widget classCard(dynamic data) {
//     final int requestId =
//         (data['request_id'] as num?)?.toInt() ?? 0;

//     final String student =
//         data['student_name']?.toString() ?? 'Student';

//     final String subject =
//         data['course_name']?.toString() ?? 'Course';

//     final String time = getClassTime(data);
//     final String date = getClassDateText(data);
//     final String day = getClassDay(data);

//     final bool isProcessing =
//         processingIds.contains(requestId);

//     return Container(
//       margin: const EdgeInsets.only(
//         left: 16,
//         right: 16,
//         bottom: 16,
//       ),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(20),
//         border: Border.all(
//           color: const Color(0xFFE8EEEE),
//         ),
//         boxShadow: [
//           BoxShadow(
//             color: const Color(0xFF263238).withOpacity(.045),
//             blurRadius: 16,
//             offset: const Offset(0, 5),
//           ),
//         ],
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Padding(
//             padding: const EdgeInsets.all(16),
//             child: Row(
//               children: [
//                 Container(
//                   height: 48,
//                   width: 48,
//                   decoration: BoxDecoration(
//                     color: mainColor.withOpacity(.10),
//                     borderRadius: BorderRadius.circular(15),
//                   ),
//                   child: Center(
//                     child: Text(
//                       getInitials(student),
//                       style: TextStyle(
//                         fontSize: 17,
//                         color: mainColor,
//                         fontWeight: FontWeight.bold,
//                       ),
//                     ),
//                   ),
//                 ),
//                 const SizedBox(width: 12),
//                 Expanded(
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Text(
//                         student,
//                         maxLines: 1,
//                         overflow: TextOverflow.ellipsis,
//                         style: TextStyle(
//                           color: textColor,
//                           fontSize: 16,
//                           fontWeight: FontWeight.bold,
//                         ),
//                       ),
//                       const SizedBox(height: 5),
//                       Row(
//                         children: [
//                           Icon(
//                             Icons.menu_book_rounded,
//                             size: 14,
//                             color: mainColor,
//                           ),
//                           const SizedBox(width: 5),
//                           Expanded(
//                             child: Text(
//                               subject,
//                               maxLines: 1,
//                               overflow: TextOverflow.ellipsis,
//                               style: const TextStyle(
//                                 color: Color(0xFF7A878E),
//                                 fontSize: 12,
//                               ),
//                             ),
//                           ),
//                         ],
//                       ),
//                     ],
//                   ),
//                 ),
//                 Container(
//                   padding: const EdgeInsets.symmetric(
//                     horizontal: 9,
//                     vertical: 6,
//                   ),
//                   decoration: BoxDecoration(
//                     color: const Color(0xFFE8F5F1),
//                     borderRadius: BorderRadius.circular(20),
//                   ),
//                   child: const Row(
//                     mainAxisSize: MainAxisSize.min,
//                     children: [
//                       Icon(
//                         Icons.circle,
//                         size: 7,
//                         color: Color(0xFF269B69),
//                       ),
//                       SizedBox(width: 5),
//                       Text(
//                         'Scheduled',
//                         style: TextStyle(
//                           color: Color(0xFF269B69),
//                           fontSize: 10,
//                           fontWeight: FontWeight.bold,
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//               ],
//             ),
//           ),
//           const Divider(
//             height: 1,
//             color: Color(0xFFEDF0F1),
//           ),
//           Padding(
//             padding: const EdgeInsets.all(16),
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 const Text(
//                   'CLASS SCHEDULE',
//                   style: TextStyle(
//                     fontSize: 11,
//                     letterSpacing: 1,
//                     fontWeight: FontWeight.bold,
//                     color: Color(0xFF8A969C),
//                   ),
//                 ),
//                 const SizedBox(height: 12),
//                 Row(
//                   children: [
//                     scheduleInfo(
//                       icon: Icons.calendar_month_rounded,
//                       label: 'DATE',
//                       value: date,
//                     ),
//                     const SizedBox(width: 8),
//                     scheduleInfo(
//                       icon: Icons.today_rounded,
//                       label: 'DAY',
//                       value: day,
//                     ),
//                     const SizedBox(width: 8),
//                     scheduleInfo(
//                       icon: Icons.access_time_rounded,
//                       label: 'TIME',
//                       value: time,
//                     ),
//                   ],
//                 ),
//                 const SizedBox(height: 17),
//                 const Text(
//                   'MANAGE CLASS',
//                   style: TextStyle(
//                     fontSize: 11,
//                     letterSpacing: 1,
//                     fontWeight: FontWeight.bold,
//                     color: Color(0xFF8A969C),
//                   ),
//                 ),
//                 const SizedBox(height: 11),

//                 // COMPLETE + CANCEL
//                 Row(
//                   children: [
//                     actionButton(
//                       label: 'Complete',
//                       icon: Icons.check_circle_outline,
//                       color: const Color(0xFF269B69),
//                       isLoading: isProcessing,
//                       onTap: () => completeClass(requestId),
//                     ),
//                     const SizedBox(width: 8),
//                     actionButton(
//                       label: 'Cancel',
//                       icon: Icons.close_rounded,
//                       color: const Color(0xFFE05252),
//                       isLoading: isProcessing,
//                       onTap: () => cancelClass(requestId),
//                     ),
//                   ],
//                 ),

//                 const SizedBox(height: 9),

//                 // RE-SCHEDULE ONLY
//                 Row(
//                   children: [
//                     actionButton(
//                       label: 'Re-Schedule',
//                       icon: Icons.event_repeat_rounded,
//                       color: const Color(0xFF3979D6),
//                       isLoading: isProcessing,
//                       onTap: () => openAvailableSlots(
//                         requestId: requestId,
//                       ),
//                     ),
//                   ],
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // =====================================================
//   // EMPTY STATE
//   // =====================================================

//   Widget emptyState() {
//     return Center(
//       child: Padding(
//         padding: const EdgeInsets.symmetric(
//           horizontal: 30,
//           vertical: 65,
//         ),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             Container(
//               height: 105,
//               width: 105,
//               decoration: BoxDecoration(
//                 color: mainColor.withOpacity(.08),
//                 shape: BoxShape.circle,
//               ),
//               child: Icon(
//                 Icons.calendar_month_rounded,
//                 color: mainColor,
//                 size: 48,
//               ),
//             ),
//             const SizedBox(height: 22),
//             Text(
//               'No Classes Today',
//               style: TextStyle(
//                 fontSize: 21,
//                 fontWeight: FontWeight.bold,
//                 color: textColor,
//               ),
//             ),
//             const SizedBox(height: 9),
//             const Text(
//               'You do not have any scheduled classes today. '
//               'Your upcoming classes will appear here.',
//               textAlign: TextAlign.center,
//               style: TextStyle(
//                 color: Color(0xFF87949A),
//                 fontSize: 13,
//                 height: 1.6,
//               ),
//             ),
//             const SizedBox(height: 22),
//             OutlinedButton.icon(
//               onPressed: fetchTodayClasses,
//               icon: const Icon(Icons.refresh_rounded),
//               label: const Text('Refresh'),
//               style: OutlinedButton.styleFrom(
//                 foregroundColor: mainColor,
//                 side: BorderSide(color: mainColor),
//                 padding: const EdgeInsets.symmetric(
//                   horizontal: 22,
//                   vertical: 12,
//                 ),
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(12),
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // =====================================================
//   // APP BAR
//   // =====================================================

//   PreferredSizeWidget buildAppBar() {
//     return AppBar(
//       backgroundColor: Colors.white,
//       elevation: 0,
//       centerTitle: true,
//       iconTheme: IconThemeData(color: mainColor),
//       title: Row(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Image.asset(
//             'assets/images/logo.png',
//             height: 30,
//             errorBuilder: (context, error, stackTrace) {
//               return Icon(
//                 Icons.school_rounded,
//                 color: mainColor,
//                 size: 28,
//               );
//             },
//           ),
//           const SizedBox(width: 9),
//           Text(
//             'House of Tutor',
//             style: TextStyle(
//               color: mainColor,
//               fontWeight: FontWeight.bold,
//               fontSize: 19,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // =====================================================
//   // HEADER
//   // =====================================================

//   Widget buildHeader() {
//     final now = DateTime.now();

//     return Container(
//       margin: const EdgeInsets.fromLTRB(16, 10, 16, 22),
//       padding: const EdgeInsets.all(20),
//       decoration: BoxDecoration(
//         gradient: const LinearGradient(
//           colors: [
//             Color(0xFF1E8E7E),
//             Color(0xFF176E64),
//           ],
//           begin: Alignment.topLeft,
//           end: Alignment.bottomRight,
//         ),
//         borderRadius: BorderRadius.circular(22),
//         boxShadow: [
//           BoxShadow(
//             color: mainColor.withOpacity(.20),
//             blurRadius: 15,
//             offset: const Offset(0, 7),
//           ),
//         ],
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               const Expanded(
//                 child: Text(
//                   "Today's Classes",
//                   style: TextStyle(
//                     color: Colors.white,
//                     fontWeight: FontWeight.bold,
//                     fontSize: 23,
//                   ),
//                 ),
//               ),
//               Container(
//                 padding: const EdgeInsets.symmetric(
//                   horizontal: 13,
//                   vertical: 8,
//                 ),
//                 decoration: BoxDecoration(
//                   color: Colors.white.withOpacity(.17),
//                   borderRadius: BorderRadius.circular(30),
//                 ),
//                 child: Row(
//                   children: [
//                     const Icon(
//                       Icons.school_rounded,
//                       size: 15,
//                       color: Colors.white,
//                     ),
//                     const SizedBox(width: 6),
//                     Text(
//                       '${classes.length} Classes',
//                       style: const TextStyle(
//                         color: Colors.white,
//                         fontSize: 12,
//                         fontWeight: FontWeight.bold,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ],
//           ),
//           const SizedBox(height: 12),
//           const Text(
//             'Manage your daily teaching schedule.',
//             style: TextStyle(
//               color: Colors.white70,
//               fontSize: 13,
//             ),
//           ),
//           const SizedBox(height: 20),
//           Container(
//             padding: const EdgeInsets.symmetric(
//               horizontal: 13,
//               vertical: 12,
//             ),
//             decoration: BoxDecoration(
//               color: Colors.white.withOpacity(.13),
//               borderRadius: BorderRadius.circular(13),
//             ),
//             child: Row(
//               children: [
//                 const Icon(
//                   Icons.calendar_today_rounded,
//                   size: 17,
//                   color: Colors.white,
//                 ),
//                 const SizedBox(width: 10),
//                 Expanded(
//                   child: Text(
//                     '${getDayName(now)}, ${formatDate(now)}',
//                     style: const TextStyle(
//                       color: Colors.white,
//                       fontWeight: FontWeight.w600,
//                       fontSize: 13,
//                     ),
//                   ),
//                 ),
//                 const Icon(
//                   Icons.access_time_rounded,
//                   size: 16,
//                   color: Colors.white70,
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // =====================================================
//   // BUILD
//   // =====================================================

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: backgroundColor,
//       drawer: const TutorDrawer(),
//       appBar: buildAppBar(),
//       body: loading
//           ? Center(
//               child: CircularProgressIndicator(
//                 color: mainColor,
//               ),
//             )
//           : RefreshIndicator(
//               color: mainColor,
//               onRefresh: fetchTodayClasses,
//               child: ListView(
//                 physics: const AlwaysScrollableScrollPhysics(),
//                 padding: const EdgeInsets.only(
//                   top: 12,
//                   bottom: 25,
//                 ),
//                 children: [
//                   buildHeader(),
//                   Padding(
//                     padding: const EdgeInsets.fromLTRB(
//                       18,
//                       0,
//                       18,
//                       14,
//                     ),
//                     child: Row(
//                       children: [
//                         Text(
//                           'Your Classes',
//                           style: TextStyle(
//                             fontSize: 18,
//                             fontWeight: FontWeight.bold,
//                             color: textColor,
//                           ),
//                         ),
//                         const Spacer(),
//                         Text(
//                           '${classes.length} sessions',
//                           style: const TextStyle(
//                             fontSize: 12,
//                             color: Color(0xFF87949A),
//                           ),
//                         ),
//                       ],
//                     ),
//                   ),
//                   if (classes.isEmpty)
//                     emptyState()
//                   else
//                     ...classes.map((item) => classCard(item)),
//                 ],
//               ),
//             ),
//       bottomNavigationBar: Container(
//         decoration: BoxDecoration(
//           color: Colors.white,
//           boxShadow: [
//             BoxShadow(
//               color: Colors.black.withOpacity(.05),
//               blurRadius: 12,
//               offset: const Offset(0, -3),
//             ),
//           ],
//         ),
//         child: BottomNavigationBar(
//           currentIndex: currentIndex,
//           selectedItemColor: mainColor,
//           unselectedItemColor: const Color(0xFF9AA5AA),
//           backgroundColor: Colors.white,
//           elevation: 0,
//           type: BottomNavigationBarType.fixed,
//           selectedFontSize: 11,
//           unselectedFontSize: 11,
//           onTap: (value) {
//             setState(() => currentIndex = value);
//             navigateScreen(value);
//           },
//           items: const [
//             BottomNavigationBarItem(
//               icon: Icon(Icons.calendar_month_outlined),
//               activeIcon: Icon(Icons.calendar_month_rounded),
//               label: 'Schedule',
//             ),
//             BottomNavigationBarItem(
//               icon: Icon(Icons.people_outline_rounded),
//               activeIcon: Icon(Icons.people_rounded),
//               label: 'Request',
//             ),
//             BottomNavigationBarItem(
//               icon: Icon(Icons.school_outlined),
//               activeIcon: Icon(Icons.school_rounded),
//               label: 'Today',
//             ),
//             BottomNavigationBarItem(
//               icon: Icon(Icons.add_circle_outline_rounded),
//               activeIcon: Icon(Icons.add_circle_rounded),
//               label: 'Add',
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }

// // =====================================================
// // AVAILABLE RESCHEDULE SLOTS BOTTOM SHEET
// // =====================================================

// class AvailableSlotsSheet extends StatefulWidget {
//   final Future<List<AvailableSlot>> slotsFuture;

//   final Color mainColor;
//   final Color textColor;
//   final Color backgroundColor;

//   final String Function(DateTime) formatDate;

//   final Future<void> Function(AvailableSlot slot) onSubmit;

//   const AvailableSlotsSheet({
//     super.key,
//     required this.slotsFuture,
//     required this.mainColor,
//     required this.textColor,
//     required this.backgroundColor,
//     required this.formatDate,
//     required this.onSubmit,
//   });

//   @override
//   State<AvailableSlotsSheet> createState() =>
//       _AvailableSlotsSheetState();
// }

// class _AvailableSlotsSheetState extends State<AvailableSlotsSheet> {
//   AvailableSlot? selectedSlot;
//   bool submitting = false;

//   final Color accentColor = const Color(0xFF3979D6);

//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       constraints: BoxConstraints(
//         maxHeight: MediaQuery.of(context).size.height * .85,
//       ),
//       decoration: const BoxDecoration(
//         color: Color(0xFFF4F7F8),
//         borderRadius: BorderRadius.vertical(
//           top: Radius.circular(26),
//         ),
//       ),
//       child: Column(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           const SizedBox(height: 12),
//           Container(
//             height: 5,
//             width: 45,
//             decoration: BoxDecoration(
//               color: const Color(0xFFD5DDDF),
//               borderRadius: BorderRadius.circular(10),
//             ),
//           ),
//           Padding(
//             padding: const EdgeInsets.fromLTRB(20, 22, 20, 15),
//             child: Row(
//               children: [
//                 Container(
//                   height: 48,
//                   width: 48,
//                   decoration: BoxDecoration(
//                     color: accentColor.withOpacity(.12),
//                     borderRadius: BorderRadius.circular(15),
//                   ),
//                   child: Icon(
//                     Icons.event_repeat_rounded,
//                     color: accentColor,
//                     size: 25,
//                   ),
//                 ),
//                 const SizedBox(width: 13),
//                 Expanded(
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Text(
//                         'Re-Schedule Class',
//                         style: TextStyle(
//                           color: widget.textColor,
//                           fontSize: 19,
//                           fontWeight: FontWeight.bold,
//                         ),
//                       ),
//                       const SizedBox(height: 4),
//                       const Text(
//                         'Select one of the available slots',
//                         style: TextStyle(
//                           color: Color(0xFF87949A),
//                           fontSize: 12,
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//                 IconButton(
//                   onPressed: submitting
//                       ? null
//                       : () => Navigator.pop(context, false),
//                   icon: const Icon(Icons.close_rounded),
//                 ),
//               ],
//             ),
//           ),
//           const Divider(height: 1),
//           Flexible(
//             child: FutureBuilder<List<AvailableSlot>>(
//               future: widget.slotsFuture,
//               builder: (context, snapshot) {
//                 if (snapshot.connectionState == ConnectionState.waiting) {
//                   return Center(
//                     child: Padding(
//                       padding: const EdgeInsets.all(45),
//                       child: Column(
//                         mainAxisSize: MainAxisSize.min,
//                         children: [
//                           CircularProgressIndicator(
//                             color: widget.mainColor,
//                           ),
//                           const SizedBox(height: 16),
//                           const Text(
//                             'Finding available slots...',
//                             style: TextStyle(
//                               color: Color(0xFF87949A),
//                               fontSize: 13,
//                             ),
//                           ),
//                         ],
//                       ),
//                     ),
//                   );
//                 }

//                 if (snapshot.hasError) {
//                   return Center(
//                     child: Padding(
//                       padding: const EdgeInsets.all(25),
//                       child: Column(
//                         mainAxisSize: MainAxisSize.min,
//                         children: [
//                           const Icon(
//                             Icons.error_outline_rounded,
//                             color: Color(0xFFE05252),
//                             size: 45,
//                           ),
//                           const SizedBox(height: 12),
//                           const Text(
//                             'Unable to Load Slots',
//                             style: TextStyle(
//                               fontWeight: FontWeight.bold,
//                               fontSize: 16,
//                             ),
//                           ),
//                           const SizedBox(height: 8),
//                           Text(
//                             snapshot.error
//                                 .toString()
//                                 .replaceFirst('Exception: ', ''),
//                             textAlign: TextAlign.center,
//                             style: const TextStyle(
//                               color: Color(0xFF87949A),
//                               fontSize: 12,
//                             ),
//                           ),
//                           const SizedBox(height: 15),
//                           OutlinedButton.icon(
//                             onPressed: () => Navigator.pop(context),
//                             icon: const Icon(Icons.close_rounded),
//                             label: const Text('Close'),
//                           ),
//                         ],
//                       ),
//                     ),
//                   );
//                 }

//                 final slots = snapshot.data ?? [];

//                 if (slots.isEmpty) {
//                   return Center(
//                     child: Padding(
//                       padding: const EdgeInsets.all(28),
//                       child: Column(
//                         mainAxisSize: MainAxisSize.min,
//                         children: [
//                           Container(
//                             height: 85,
//                             width: 85,
//                             decoration: BoxDecoration(
//                               color: accentColor.withOpacity(.10),
//                               shape: BoxShape.circle,
//                             ),
//                             child: Icon(
//                               Icons.event_busy_rounded,
//                               size: 40,
//                               color: accentColor,
//                             ),
//                           ),
//                           const SizedBox(height: 17),
//                           const Text(
//                             'No Available Slots',
//                             style: TextStyle(
//                               fontSize: 18,
//                               fontWeight: FontWeight.bold,
//                               color: Color(0xFF263238),
//                             ),
//                           ),
//                           const SizedBox(height: 8),
//                           const Text(
//                             'No suitable future slots were found for this class.',
//                             textAlign: TextAlign.center,
//                             style: TextStyle(
//                               fontSize: 13,
//                               height: 1.5,
//                               color: Color(0xFF87949A),
//                             ),
//                           ),
//                           const SizedBox(height: 20),
//                           OutlinedButton(
//                             onPressed: () =>
//                                 Navigator.pop(context, false),
//                             child: const Text('Close'),
//                           ),
//                         ],
//                       ),
//                     ),
//                   );
//                 }

//                 return ListView(
//                   padding: const EdgeInsets.fromLTRB(18, 17, 18, 15),
//                   children: [
//                     Container(
//                       padding: const EdgeInsets.all(13),
//                       decoration: BoxDecoration(
//                         color: accentColor.withOpacity(.08),
//                         borderRadius: BorderRadius.circular(13),
//                         border: Border.all(
//                           color: accentColor.withOpacity(.15),
//                         ),
//                       ),
//                       child: Row(
//                         children: [
//                           Icon(
//                             Icons.info_outline_rounded,
//                             color: accentColor,
//                             size: 20,
//                           ),
//                           const SizedBox(width: 10),
//                           const Expanded(
//                             child: Text(
//                               'Choose a future date for this class.',
//                               style: TextStyle(
//                                 color: Color(0xFF263238),
//                                 fontSize: 12,
//                                 height: 1.4,
//                               ),
//                             ),
//                           ),
//                           Text(
//                             '${slots.length} slots',
//                             style: TextStyle(
//                               color: accentColor,
//                               fontWeight: FontWeight.bold,
//                               fontSize: 11,
//                             ),
//                           ),
//                         ],
//                       ),
//                     ),
//                     const SizedBox(height: 18),
//                     const Text(
//                       'AVAILABLE SLOTS',
//                       style: TextStyle(
//                         fontSize: 11,
//                         letterSpacing: 1,
//                         color: Color(0xFF87949A),
//                         fontWeight: FontWeight.bold,
//                       ),
//                     ),
//                     const SizedBox(height: 10),
//                     ...slots.map((slot) {
//                       final bool isSelected = selectedSlot == slot;

//                       return InkWell(
//                         onTap: submitting
//                             ? null
//                             : () {
//                                 setState(() {
//                                   selectedSlot = slot;
//                                 });
//                               },
//                         borderRadius: BorderRadius.circular(16),
//                         child: Container(
//                           margin: const EdgeInsets.only(bottom: 10),
//                           padding: const EdgeInsets.all(15),
//                           decoration: BoxDecoration(
//                             color: isSelected
//                                 ? accentColor.withOpacity(.08)
//                                 : Colors.white,
//                             borderRadius: BorderRadius.circular(16),
//                             border: Border.all(
//                               color: isSelected
//                                   ? accentColor
//                                   : const Color(0xFFE5EBED),
//                               width: isSelected ? 1.6 : 1,
//                             ),
//                             boxShadow: [
//                               BoxShadow(
//                                 color: Colors.black.withOpacity(.025),
//                                 blurRadius: 8,
//                                 offset: const Offset(0, 3),
//                               ),
//                             ],
//                           ),
//                           child: Row(
//                             children: [
//                               Container(
//                                 height: 45,
//                                 width: 45,
//                                 decoration: BoxDecoration(
//                                   color: accentColor.withOpacity(.10),
//                                   borderRadius: BorderRadius.circular(13),
//                                 ),
//                                 child: Icon(
//                                   Icons.calendar_month_rounded,
//                                   color: accentColor,
//                                   size: 22,
//                                 ),
//                               ),
//                               const SizedBox(width: 12),
//                               Expanded(
//                                 child: Column(
//                                   crossAxisAlignment:
//                                       CrossAxisAlignment.start,
//                                   children: [
//                                     Text(
//                                       slot.day,
//                                       style: TextStyle(
//                                         fontWeight: FontWeight.bold,
//                                         fontSize: 14,
//                                         color: widget.textColor,
//                                       ),
//                                     ),
//                                     const SizedBox(height: 4),
//                                     Text(
//                                       widget.formatDate(slot.classDate),
//                                       style: const TextStyle(
//                                         fontSize: 12,
//                                         color: Color(0xFF87949A),
//                                       ),
//                                     ),
//                                     const SizedBox(height: 5),
//                                     Row(
//                                       children: [
//                                         Icon(
//                                           Icons.access_time_rounded,
//                                           size: 14,
//                                           color: accentColor,
//                                         ),
//                                         const SizedBox(width: 4),
//                                         Text(
//                                           slot.time,
//                                           style: TextStyle(
//                                             color: accentColor,
//                                             fontWeight: FontWeight.w600,
//                                             fontSize: 12,
//                                           ),
//                                         ),
//                                       ],
//                                     ),
//                                   ],
//                                 ),
//                               ),
//                               Icon(
//                                 isSelected
//                                     ? Icons.radio_button_checked_rounded
//                                     : Icons.radio_button_off_rounded,
//                                 color: isSelected
//                                     ? accentColor
//                                     : const Color(0xFFB7C1C5),
//                                 size: 23,
//                               ),
//                             ],
//                           ),
//                         ),
//                       );
//                     }),
//                   ],
//                 );
//               },
//             ),
//           ),
//           Container(
//             padding: EdgeInsets.fromLTRB(
//               18,
//               14,
//               18,
//               MediaQuery.of(context).viewInsets.bottom + 18,
//             ),
//             decoration: BoxDecoration(
//               color: Colors.white,
//               boxShadow: [
//                 BoxShadow(
//                   color: Colors.black.withOpacity(.04),
//                   blurRadius: 12,
//                   offset: const Offset(0, -3),
//                 ),
//               ],
//             ),
//             child: SafeArea(
//               top: false,
//               child: SizedBox(
//                 width: double.infinity,
//                 height: 50,
//                 child: ElevatedButton(
//                   onPressed: selectedSlot == null || submitting
//                       ? null
//                       : () async {
//                           setState(() => submitting = true);

//                           await widget.onSubmit(selectedSlot!);

//                           if (mounted) {
//                             setState(() => submitting = false);
//                           }
//                         },
//                   style: ElevatedButton.styleFrom(
//                     backgroundColor: accentColor,
//                     foregroundColor: Colors.white,
//                     disabledBackgroundColor:
//                         accentColor.withOpacity(.35),
//                     elevation: 0,
//                     shape: RoundedRectangleBorder(
//                       borderRadius: BorderRadius.circular(14),
//                     ),
//                   ),
//                   child: submitting
//                       ? const SizedBox(
//                           height: 21,
//                           width: 21,
//                           child: CircularProgressIndicator(
//                             strokeWidth: 2,
//                             color: Colors.white,
//                           ),
//                         )
//                       : const Row(
//                           mainAxisAlignment: MainAxisAlignment.center,
//                           children: [
//                             Icon(
//                               Icons.send_rounded,
//                               size: 18,
//                             ),
//                             SizedBox(width: 9),
//                             Text(
//                               'Send Re-Schedule Request',
//                               style: TextStyle(
//                                 fontWeight: FontWeight.bold,
//                                 fontSize: 13,
//                               ),
//                             ),
//                           ],
//                         ),
//                 ),
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }

































// // import 'dart:convert';
// // import 'package:flutter/material.dart';
// // import 'package:house_of_tutor/TutorAddSubject.dart';
// // import 'package:house_of_tutor/TutorDrawer.dart';
// // import 'package:house_of_tutor/TutorHome.dart';
// // import 'package:house_of_tutor/TutorStudentRequest.dart';
// // import 'package:house_of_tutor/services/api_client.dart';

// // class TutorTodayClasses extends StatefulWidget {
// //   const TutorTodayClasses({super.key});

// //   @override
// //   State<TutorTodayClasses> createState() => _TutorTodayClassesState();
// // }

// // class _TutorTodayClassesState extends State<TutorTodayClasses> {
// //   int currentIndex = 2;
// //   bool loading = true;
// //   List<dynamic> classes = [];

// //   // 🎨 MAIN THEME COLOR
// //   final Color mainColor = Colors.teal;

// //   @override
// //   void initState() {
// //     super.initState();
// //     fetchTodayClasses();
// //   }

// //   // =====================================================
// //   // FETCH TODAY CLASSES
// //   // =====================================================

// //   Future<void> fetchTodayClasses() async {
// //     try {
// //       setState(() => loading = true);

// //       final response = await ApiClient.get('/api/Tutor/today-classes');

// //       debugPrint("TODAY STATUS : ${response.statusCode}");
// //       debugPrint("TODAY BODY : ${response.body}");

// //       classes = [];

// //       if (response.statusCode == 200) {
// //         final decoded = jsonDecode(utf8.decode(response.bodyBytes));

// //         if (decoded is Map &&
// //             decoded["data"] != null &&
// //             decoded["data"] is List) {
// //           classes = List<dynamic>.from(decoded["data"]);
// //         }
// //       } else {
// //         if (mounted) {
// //           ScaffoldMessenger.of(context).showSnackBar(
// //             SnackBar(
// //               content: Text(
// //                 ApiClient.messageFromBody(response.body) ??
// //                     "Failed to load classes",
// //               ),
// //             ),
// //           );
// //         }
// //       }
// //     } catch (e) {
// //       debugPrint("TODAY ERROR : $e");
// //       classes = [];
// //     }

// //     if (mounted) setState(() => loading = false);
// //   }

// //   // =====================================================
// //   // COMPLETE CLASS
// //   // =====================================================

// //   Future<void> completeClass(int requestId) async {
// //     try {
// //       final response = await ApiClient.put(
// //         '/api/Tutor/complete-class/$requestId',
// //         {},
// //       );

// //       debugPrint("COMPLETE STATUS : ${response.statusCode}");
// //       debugPrint("COMPLETE BODY : ${response.body}");

// //       if (!mounted) return;

// //       if (response.statusCode == 200) {
// //         ScaffoldMessenger.of(context).showSnackBar(
// //           const SnackBar(content: Text("Class marked as Complete")),
// //         );
// //         fetchTodayClasses();
// //       } else {
// //         ScaffoldMessenger.of(context).showSnackBar(
// //           SnackBar(
// //             content: Text(
// //               ApiClient.messageFromBody(response.body) ?? "Failed",
// //             ),
// //           ),
// //         );
// //       }
// //     } catch (e) {
// //       debugPrint("COMPLETE ERROR : $e");
// //     }
// //   }

// //   // =====================================================
// //   // CANCEL CLASS
// //   // =====================================================

// //   Future<void> cancelClass(int requestId) async {
// //     try {
// //       final response = await ApiClient.put(
// //         '/api/Tutor/cancel-class/$requestId',
// //         {},
// //       );

// //       debugPrint("CANCEL STATUS : ${response.statusCode}");
// //       debugPrint("CANCEL BODY : ${response.body}");

// //       if (!mounted) return;

// //       if (response.statusCode == 200) {
// //         ScaffoldMessenger.of(context).showSnackBar(
// //           const SnackBar(content: Text("Class Cancelled")),
// //         );
// //         fetchTodayClasses();
// //       } else {
// //         ScaffoldMessenger.of(context).showSnackBar(
// //           SnackBar(
// //             content: Text(
// //               ApiClient.messageFromBody(response.body) ?? "Failed",
// //             ),
// //           ),
// //         );
// //       }
// //     } catch (e) {
// //       debugPrint("CANCEL ERROR : $e");
// //     }
// //   }

// //   // =====================================================
// //   // AUTO SCHEDULE (Pre / Re)
// //   // =====================================================

// //   Future<void> autoSchedule({
// //     required int requestId,
// //     required String requestType,
// //   }) async {
// //     try {
// //       setState(() => loading = true);

// //       final endpoint = requestType == "Preschedule"
// //           ? '/api/Tutor/preschedule'
// //           : '/api/Tutor/reschedule';

// //       final response = await ApiClient.post(endpoint, {
// //         "requestId": requestId,
// //       });

// //       debugPrint("AUTO SCHEDULE STATUS : ${response.statusCode}");
// //       debugPrint("AUTO SCHEDULE BODY : ${response.body}");

// //       if (!mounted) return;

// //       if (response.statusCode == 200) {
// //         final json = jsonDecode(utf8.decode(response.bodyBytes));
// //         final bool autoScheduled = json["autoScheduled"] ?? false;
// //         final bool manualRequired = json["manualRequired"] ?? false;

// //         if (autoScheduled) {
// //           ScaffoldMessenger.of(context).showSnackBar(
// //             SnackBar(
// //               content: Text(
// //                 json["message"] ?? "$requestType successful",
// //               ),
// //             ),
// //           );
// //           fetchTodayClasses();
// //         } else if (manualRequired) {
// //           setState(() => loading = false);
// //           openManualDialog(requestId, requestType);
// //         }
// //       } else {
// //         setState(() => loading = false);
// //         ScaffoldMessenger.of(context).showSnackBar(
// //           SnackBar(
// //             content: Text(
// //               ApiClient.messageFromBody(response.body) ??
// //                   "Unable to $requestType",
// //             ),
// //           ),
// //         );
// //       }
// //     } catch (e) {
// //       debugPrint("AUTO SCHEDULE ERROR : $e");
// //       if (mounted) {
// //         setState(() => loading = false);
// //         ScaffoldMessenger.of(context).showSnackBar(
// //           SnackBar(content: Text(e.toString())),
// //         );
// //       }
// //     }
// //   }

// //   // =====================================================
// //   // MANUAL SCHEDULE DIALOG
// //   // =====================================================

// //   void openManualDialog(int requestId, String requestType) {
// //     final days = [
// //       "Monday", "Tuesday", "Wednesday",
// //       "Thursday", "Friday", "Saturday", "Sunday",
// //     ];

// //     String selectedDay = days.first;
// //     TimeOfDay selectedTime = TimeOfDay.now();
// //     DateTime selectedDate = DateTime.now().add(const Duration(days: 1));

// //     showDialog(
// //       context: context,
// //       barrierDismissible: false,
// //       builder: (context) {
// //         return StatefulBuilder(
// //           builder: (context, setDialogState) {
// //             return AlertDialog(
// //               shape: RoundedRectangleBorder(
// //                 borderRadius: BorderRadius.circular(20),
// //               ),
// //               title: Text(
// //                 "Manual $requestType",
// //                 style: TextStyle(
// //                   color: mainColor,
// //                   fontWeight: FontWeight.bold,
// //                 ),
// //               ),
// //               content: SingleChildScrollView(
// //                 child: Column(
// //                   mainAxisSize: MainAxisSize.min,
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     const Text(
// //                       "No common slot found. Please pick a day, date and time.",
// //                       style: TextStyle(fontSize: 13, color: Colors.grey),
// //                     ),
// //                     const SizedBox(height: 20),

// //                     // DAY
// //                     const Text("Day",
// //                         style: TextStyle(fontWeight: FontWeight.bold)),
// //                     const SizedBox(height: 6),
// //                     DropdownButtonFormField<String>(
// //                       value: selectedDay,
// //                       decoration: const InputDecoration(
// //                         border: OutlineInputBorder(),
// //                         contentPadding: EdgeInsets.symmetric(horizontal: 12),
// //                       ),
// //                       items: days
// //                           .map((d) =>
// //                               DropdownMenuItem(value: d, child: Text(d)))
// //                           .toList(),
// //                       onChanged: (val) {
// //                         setDialogState(() => selectedDay = val!);
// //                       },
// //                     ),

// //                     const SizedBox(height: 16),

// //                     // DATE
// //                     const Text("Date",
// //                         style: TextStyle(fontWeight: FontWeight.bold)),
// //                     const SizedBox(height: 6),
// //                     InkWell(
// //                       onTap: () async {
// //                         final picked = await showDatePicker(
// //                           context: context,
// //                           initialDate: selectedDate,
// //                           firstDate: DateTime.now(),
// //                           lastDate:
// //                               DateTime.now().add(const Duration(days: 365)),
// //                         );
// //                         if (picked != null) {
// //                           setDialogState(() => selectedDate = picked);
// //                         }
// //                       },
// //                       child: InputDecorator(
// //                         decoration: const InputDecoration(
// //                           border: OutlineInputBorder(),
// //                           contentPadding: EdgeInsets.symmetric(
// //                               horizontal: 12, vertical: 14),
// //                         ),
// //                         child: Text(
// //                           "${selectedDate.year}-"
// //                           "${selectedDate.month.toString().padLeft(2, '0')}-"
// //                           "${selectedDate.day.toString().padLeft(2, '0')}",
// //                         ),
// //                       ),
// //                     ),

// //                     const SizedBox(height: 16),

// //                     // TIME
// //                     const Text("Time",
// //                         style: TextStyle(fontWeight: FontWeight.bold)),
// //                     const SizedBox(height: 6),
// //                     InkWell(
// //                       onTap: () async {
// //                         final picked = await showTimePicker(
// //                           context: context,
// //                           initialTime: selectedTime,
// //                         );
// //                         if (picked != null) {
// //                           setDialogState(() => selectedTime = picked);
// //                         }
// //                       },
// //                       child: InputDecorator(
// //                         decoration: const InputDecoration(
// //                           border: OutlineInputBorder(),
// //                           contentPadding: EdgeInsets.symmetric(
// //                               horizontal: 12, vertical: 14),
// //                         ),
// //                         child: Text(selectedTime.format(context)),
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //               actions: [
// //                 TextButton(
// //                   onPressed: () => Navigator.pop(context),
// //                   child: const Text("Cancel"),
// //                 ),
// //                 ElevatedButton(
// //                   style: ElevatedButton.styleFrom(
// //                     backgroundColor: mainColor,
// //                   ),
// //                   onPressed: () async {
// //                     Navigator.pop(context);
// //                     await manualSchedule(
// //                       requestId: requestId,
// //                       requestType: requestType,
// //                       day: selectedDay,
// //                       time: selectedTime.format(context),
// //                       date: selectedDate,
// //                     );
// //                   },
// //                   child: const Text(
// //                     "Send Request",
// //                     style: TextStyle(color: Colors.white),
// //                   ),
// //                 ),
// //               ],
// //             );
// //           },
// //         );
// //       },
// //     );
// //   }

// //   // =====================================================
// //   // MANUAL SCHEDULE API
// //   // =====================================================

// //   Future<void> manualSchedule({
// //     required int requestId,
// //     required String requestType,
// //     required String day,
// //     required String time,
// //     required DateTime date,
// //   }) async {
// //     try {
// //       final response = await ApiClient.post(
// //         '/api/Tutor/manual-schedule',
// //         {
// //           "requestId": requestId,
// //           "requestType": requestType,
// //           "day": day,
// //           "time": time,
// //           "classDate": date.toIso8601String(),
// //         },
// //       );

// //       debugPrint("MANUAL STATUS : ${response.statusCode}");
// //       debugPrint("MANUAL BODY : ${response.body}");

// //       if (!mounted) return;

// //       if (response.statusCode == 200) {
// //         ScaffoldMessenger.of(context).showSnackBar(
// //           const SnackBar(
// //             content: Text("Schedule request sent to student."),
// //           ),
// //         );
// //         fetchTodayClasses();
// //       } else {
// //         ScaffoldMessenger.of(context).showSnackBar(
// //           SnackBar(
// //             content: Text(
// //               ApiClient.messageFromBody(response.body) ??
// //                   "Unable to send request",
// //             ),
// //           ),
// //         );
// //       }
// //     } catch (e) {
// //       debugPrint("MANUAL ERROR : $e");
// //       if (mounted) {
// //         ScaffoldMessenger.of(context).showSnackBar(
// //           SnackBar(content: Text(e.toString())),
// //         );
// //       }
// //     }
// //   }

// //   // =====================================================
// //   // NAVIGATION
// //   // =====================================================

// //   void navigateScreen(int value) {
// //     if (value == 0) {
// //       Navigator.pushReplacement(
// //         context,
// //         MaterialPageRoute(builder: (_) => const TutorHome()),
// //       );
// //     } else if (value == 1) {
// //       Navigator.pushReplacement(
// //         context,
// //         MaterialPageRoute(builder: (_) => const TutorStudentRequest()),
// //       );
// //     } else if (value == 2) {
// //       return;
// //     } else if (value == 3) {
// //       Navigator.pushReplacement(
// //         context,
// //         MaterialPageRoute(builder: (_) => const TutorAddSubject()),
// //       );
// //     }
// //   }

// //   // =====================================================
// //   // SINGLE-LINE ACTION BUTTON
// //   // =====================================================
// //   // FittedBox keeps Complete / Pre-Schedule / Re-Schedule /
// //   // Cancel from wrapping onto a second line on narrow screens.

// //   Widget actionButton({
// //     required String label,
// //     required IconData icon,
// //     required Color color,
// //     required VoidCallback onTap,
// //   }) {
// //     return ElevatedButton(
// //       onPressed: onTap,
// //       style: ElevatedButton.styleFrom(
// //         backgroundColor: color,
// //         foregroundColor: Colors.white,
// //         elevation: 0,
// //         padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
// //         minimumSize: const Size(0, 40),
// //         shape: RoundedRectangleBorder(
// //           borderRadius: BorderRadius.circular(10),
// //         ),
// //       ),
// //       child: FittedBox(
// //         fit: BoxFit.scaleDown,
// //         child: Row(
// //           mainAxisSize: MainAxisSize.min,
// //           children: [
// //             Icon(icon, size: 15),
// //             const SizedBox(width: 4),
// //             Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
// //           ],
// //         ),
// //       ),
// //     );
// //   }

// //   // =====================================================
// //   // CLASS CARD
// //   // =====================================================

// //   Widget classCard(dynamic data) {
// //     final int requestId = (data["request_id"] as num?)?.toInt() ?? 0;
// //     final String time = data["time"]?.toString() ?? "";
// //     final String student = data["student_name"]?.toString() ?? "";
// //     final String subject = data["course_name"]?.toString() ?? "";

// //     return Container(
// //       margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
// //       padding: const EdgeInsets.all(16),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(20),
// //         border: Border.all(color: const Color(0xffE7E9ED)),
// //         boxShadow: [
// //           BoxShadow(
// //             color: Colors.black.withOpacity(0.05),
// //             blurRadius: 8,
// //             offset: const Offset(0, 3),
// //           ),
// //         ],
// //       ),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           // TIME BADGE
// //           Container(
// //             padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
// //             decoration: BoxDecoration(
// //               color: mainColor.withOpacity(.10),
// //               borderRadius: BorderRadius.circular(20),
// //             ),
// //             child: Row(
// //               mainAxisSize: MainAxisSize.min,
// //               children: [
// //                 Icon(Icons.access_time, size: 15, color: mainColor),
// //                 const SizedBox(width: 6),
// //                 Text(
// //                   time,
// //                   style: TextStyle(
// //                     color: mainColor,
// //                     fontWeight: FontWeight.bold,
// //                     fontSize: 13,
// //                   ),
// //                 ),
// //               ],
// //             ),
// //           ),

// //           const SizedBox(height: 12),
// //           const Divider(height: 1, color: Color(0xffE7E9ED)),
// //           const SizedBox(height: 12),

// //           // STUDENT / SUBJECT ROW
// //           Row(
// //             children: [
// //               CircleAvatar(
// //                 radius: 24,
// //                 backgroundColor: mainColor,
// //                 child: const Icon(Icons.person, color: Colors.white, size: 24),
// //               ),
// //               const SizedBox(width: 12),
// //               Expanded(
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Text(
// //                       student,
// //                       maxLines: 1,
// //                       overflow: TextOverflow.ellipsis,
// //                       style: const TextStyle(
// //                         fontSize: 16,
// //                         fontWeight: FontWeight.bold,
// //                         color: Color(0xff101C33),
// //                       ),
// //                     ),
// //                     Text(
// //                       subject,
// //                       maxLines: 1,
// //                       overflow: TextOverflow.ellipsis,
// //                       style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //             ],
// //           ),

// //           const SizedBox(height: 16),

// //           // ACTION BUTTONS (4-in-a-row, single line each)
// //           Row(
// //             children: [
// //               Expanded(
// //                 child: actionButton(
// //                   label: "Complete",
// //                   icon: Icons.check_circle_outline,
// //                   color: const Color(0xff2DB55D),
// //                   onTap: () => completeClass(requestId),
// //                 ),
// //               ),
// //               // const SizedBox(width: 8),
// //               // Expanded(
// //               //   child: actionButton(
// //               //     label: "Pre-Sch.",
// //               //     icon: Icons.history_toggle_off,
// //               //     color: const Color(0xff9B51E0),
// //               //     onTap: () => autoSchedule(
// //               //       requestId: requestId,
// //               //       requestType: "Preschedule",
// //               //     ),
// //               //   ),
// //               // ),
// //               const SizedBox(width: 8),
// //               Expanded(
// //                 child: actionButton(
// //                   label: "Re-Sch.",
// //                   icon: Icons.event_repeat,
// //                   color: const Color(0xff2F80ED),
// //                   onTap: () => autoSchedule(
// //                     requestId: requestId,
// //                     requestType: "Reschedule",
// //                   ),
// //                 ),
// //               ),
// //               const SizedBox(width: 8),
// //               Expanded(
// //                 child: actionButton(
// //                   label: "Cancel",
// //                   icon: Icons.cancel_outlined,
// //                   color: Colors.redAccent,
// //                   onTap: () => cancelClass(requestId),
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
// //       backgroundColor: const Color(0xffF8F9FB),
// //       drawer: const TutorDrawer(),

// //       // =====================================================
// //       // APP BAR
// //       // =====================================================

// //       appBar: AppBar(
// //         backgroundColor: Colors.white,
// //         elevation: 0,
// //         centerTitle: true,
// //         title: Row(
// //           mainAxisSize: MainAxisSize.min,
// //           children: [
// //             Image.asset(
// //               "assets/images/logo.png",
// //               height: 26,
// //               errorBuilder: (context, error, stackTrace) {
// //                 return Icon(Icons.school, color: mainColor);
// //               },
// //             ),
// //             const SizedBox(width: 8),
// //             Text(
// //               "House of Tutor",
// //               style: TextStyle(
// //                 color: mainColor,
// //                 fontWeight: FontWeight.bold,
// //                 fontSize: 18,
// //               ),
// //             ),
// //           ],
// //         ),
// //       ),

// //       // =====================================================
// //       // BODY
// //       // =====================================================

// //       body: loading
// //           ? Center(child: CircularProgressIndicator(color: mainColor))
// //           : RefreshIndicator(
// //               onRefresh: fetchTodayClasses,
// //               child: ListView(
// //                 physics: const AlwaysScrollableScrollPhysics(),
// //                 padding: const EdgeInsets.symmetric(vertical: 20),
// //                 children: [
// //                   // HEADER
// //                   Padding(
// //                     padding: const EdgeInsets.symmetric(horizontal: 16),
// //                     child: Row(
// //                       mainAxisAlignment: MainAxisAlignment.spaceBetween,
// //                       children: [
// //                         const Text(
// //                           "Today's Classes",
// //                           style: TextStyle(
// //                             fontSize: 24,
// //                             fontWeight: FontWeight.bold,
// //                             color: Color(0xff101C33),
// //                           ),
// //                         ),
// //                         Container(
// //                           padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
// //                           decoration: BoxDecoration(
// //                             color: mainColor.withOpacity(.10),
// //                             borderRadius: BorderRadius.circular(20),
// //                           ),
// //                           child: Text(
// //                             "${classes.length} Sessions",
// //                             style: TextStyle(
// //                               color: mainColor,
// //                               fontWeight: FontWeight.bold,
// //                               fontSize: 13,
// //                             ),
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //                   ),

// //                   const Padding(
// //                     padding: EdgeInsets.fromLTRB(16, 4, 16, 20),
// //                     child: Text(
// //                       "Manage your active teaching schedule for today.",
// //                       style: TextStyle(fontSize: 13, color: Colors.grey),
// //                     ),
// //                   ),

// //                   // LIST
// //                   if (classes.isEmpty)
// //                     Padding(
// //                       padding: const EdgeInsets.only(top: 80),
// //                       child: Center(
// //                         child: Text(
// //                           "No classes today",
// //                           style: TextStyle(color: Colors.grey.shade600),
// //                         ),
// //                       ),
// //                     )
// //                   else
// //                     ...classes.map((c) => classCard(c)),
// //                 ],
// //               ),
// //             ),

// //       // =====================================================
// //       // BOTTOM NAVIGATION
// //       // =====================================================

// //       bottomNavigationBar: BottomNavigationBar(
// //         currentIndex: currentIndex,
// //         selectedItemColor: mainColor,
// //         unselectedItemColor: Colors.grey,
// //         type: BottomNavigationBarType.fixed,
// //         onTap: (value) {
// //           setState(() => currentIndex = value);
// //           navigateScreen(value);
// //         },
// //         items: const [
// //           BottomNavigationBarItem(
// //             icon: Icon(Icons.calendar_today),
// //             label: "Schedule",
// //           ),
// //           BottomNavigationBarItem(
// //             icon: Icon(Icons.people_outline),
// //             label: "Request",
// //           ),
// //           BottomNavigationBarItem(
// //             icon: Icon(Icons.school_outlined),
// //             label: "Today",
// //           ),
// //           BottomNavigationBarItem(
// //             icon: Icon(Icons.add_circle_outline),
// //             label: "Add",
// //           ),
// //         ],
// //       ),
// //     );
// //   }
// // }
