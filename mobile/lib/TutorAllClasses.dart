
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/TutorDrawer.dart';
import 'package:house_of_tutor/TutorHome.dart';
import 'package:house_of_tutor/services/api_client.dart';

// ============================================================
// CLASS MODEL
// ============================================================

class TutorClassModel {
  final int requestId;
  final int requestGroupId;
  final int studentId;
  final String studentName;
  final int courseId;
  final String courseName;
  final String? classDate;
  final String day;
  final String time;
  final String requestType;
  final String status;
  final String? requestDate;

  TutorClassModel({
    required this.requestId,
    required this.requestGroupId,
    required this.studentId,
    required this.studentName,
    required this.courseId,
    required this.courseName,
    required this.classDate,
    required this.day,
    required this.time,
    required this.requestType,
    required this.status,
    required this.requestDate,
  });

  factory TutorClassModel.fromJson(Map<String, dynamic> json) {
    return TutorClassModel(
      requestId: int.tryParse(
            (json['request_id'] ?? json['requestId'] ?? 0).toString(),
          ) ??
          0,

      // NEW: Required by POST /api/Tutor/leave-course
      requestGroupId: int.tryParse(
            (json['request_group_id'] ??
                    json['requestGroupId'] ??
                    json['request_group'] ??
                    0)
                .toString(),
          ) ??
          0,

      studentId: int.tryParse(
            (json['student_id'] ?? json['studentId'] ?? 0).toString(),
          ) ??
          0,

      studentName:
          (json['student_name'] ?? json['studentName'] ?? 'Student')
              .toString(),

      courseId: int.tryParse(
            (json['course_id'] ?? json['courseId'] ?? 0).toString(),
          ) ??
          0,

      courseName:
          (json['course_name'] ?? json['courseName'] ?? 'Course').toString(),

      classDate:
          json['class_date']?.toString() ?? json['classDate']?.toString(),

      day: (json['day'] ?? '').toString(),
      time: (json['time'] ?? '').toString(),

      requestType:
          (json['request_type'] ?? json['requestType'] ?? '').toString(),

      status: (json['status'] ?? '').toString(),

      requestDate:
          json['request_date']?.toString() ?? json['requestDate']?.toString(),
    );
  }
}

// ============================================================
// AVAILABLE SLOT MODEL
// ============================================================

class AvailableTutorSlot {
  final String day;
  final String time;
  final DateTime classDate;

  AvailableTutorSlot({
    required this.day,
    required this.time,
    required this.classDate,
  });

  factory AvailableTutorSlot.fromJson(Map<String, dynamic> json) {
    final rawDate = json['classDate'] ?? json['class_date'];

    final dateText = rawDate.toString();
    final dateOnly =
        dateText.length >= 10 ? dateText.substring(0, 10) : dateText;

    return AvailableTutorSlot(
      day: (json['day'] ?? '').toString(),
      time: (json['time'] ?? '').toString(),
      classDate: DateTime.parse(dateOnly),
    );
  }
}

// ============================================================
// LEAVE COURSE RESULT MODEL
// ============================================================

class LeaveCourseResult {
  final bool success;
  final bool alreadyProcessed;
  final String message;
  final int requestGroupId;
  final int studentId;
  final int tutorId;
  final int courseId;
  final int completedClasses;
  final double completedHours;
  final double hourlyRate;
  final double payableAmount;
  final int cancelledFutureClasses;

  LeaveCourseResult({
    required this.success,
    required this.alreadyProcessed,
    required this.message,
    required this.requestGroupId,
    required this.studentId,
    required this.tutorId,
    required this.courseId,
    required this.completedClasses,
    required this.completedHours,
    required this.hourlyRate,
    required this.payableAmount,
    required this.cancelledFutureClasses,
  });

  factory LeaveCourseResult.fromJson(Map<String, dynamic> json) {
    double toDouble(dynamic value) {
      return double.tryParse(value?.toString() ?? '') ?? 0;
    }

    int toInt(dynamic value) {
      return int.tryParse(value?.toString() ?? '') ?? 0;
    }

    return LeaveCourseResult(
      success: json['success'] == true ||
          json['Success'] == true,

      alreadyProcessed: json['already_processed'] == true ||
          json['alreadyProcessed'] == true,

      message: (json['message'] ?? json['Message'] ??
              'Course leave request processed.')
          .toString(),

      requestGroupId: toInt(
        json['request_group_id'] ?? json['requestGroupId'],
      ),

      studentId: toInt(json['student_id'] ?? json['studentId']),
      tutorId: toInt(json['tutor_id'] ?? json['tutorId']),
      courseId: toInt(json['course_id'] ?? json['courseId']),

      completedClasses: toInt(
        json['completed_classes'] ?? json['completedClasses'],
      ),

      completedHours: toDouble(
        json['completed_hours'] ?? json['completedHours'],
      ),

      hourlyRate: toDouble(
        json['hourly_rate'] ?? json['hourlyRate'],
      ),

      payableAmount: toDouble(
        json['payable_amount'] ?? json['payableAmount'],
      ),

      cancelledFutureClasses: toInt(
        json['cancelled_future_classes'] ??
            json['cancelledFutureClasses'],
      ),
    );
  }
}

// ============================================================
// TUTOR ALL CLASSES SCREEN
// ============================================================

class TutorAllClasses extends StatefulWidget {
  const TutorAllClasses({super.key});

  @override
  State<TutorAllClasses> createState() => _TutorAllClassesState();
}

class _TutorAllClassesState extends State<TutorAllClasses> {
  // ============================================================
  // COLORS
  // ============================================================

  final Color primaryColor = const Color(0xFF1E8E7E);
  final Color darkPrimary = const Color(0xFF176B61);
  final Color backgroundColor = const Color(0xFFF4F7F8);
  final Color textColor = const Color(0xFF263238);
  final Color secondaryText = const Color(0xFF849198);

  final Color dangerColor = const Color(0xFFE05252);
  final Color blueColor = const Color(0xFF3979D6);
  final Color purpleColor = const Color(0xFF8956C9);

  final GlobalKey<ScaffoldState> scaffoldKey =
      GlobalKey<ScaffoldState>();

  // ============================================================
  // STATE
  // ============================================================

  bool loading = true;

  List<TutorClassModel> classes = [];

  final Set<int> processingIds = {};

  // Prevent duplicate leave-course requests for the same group.
  final Set<int> leavingCourseIds = {};

  @override
  void initState() {
    super.initState();
    fetchClasses();
  }

  // ============================================================
  // DRAWER
  // ============================================================

  void openDrawer() {
    scaffoldKey.currentState?.openDrawer();
  }

  // ============================================================
  // BACK NAVIGATION
  // ============================================================

  void goBack() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => TutorHome(),
        ),
      );
    }
  }

  // ============================================================
  // DATE HELPERS
  // ============================================================

  DateTime? parseClassDate(String? value) {
    if (value == null || value.isEmpty || value == 'null') {
      return null;
    }

    try {
      final dateText =
          value.length >= 10 ? value.substring(0, 10) : value;

      return DateTime.parse(dateText);
    } catch (_) {
      return null;
    }
  }

  String formatDate(String? value) {
    final date = parseClassDate(value);

    if (date == null) {
      return 'Date not available';
    }

    return formatDateTime(date);
  }

  String formatDateTime(DateTime date) {
    const months = [
      'January', 'February', 'March', 'April',
      'May', 'June', 'July', 'August',
      'September', 'October', 'November', 'December',
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  String getDayName(TutorClassModel item) {
    final date = parseClassDate(item.classDate);

    if (date != null) {
      return _dayName(date);
    }

    return item.day.isNotEmpty ? item.day : 'Day not available';
  }

  String _dayName(DateTime date) {
    const days = [
      'Monday', 'Tuesday', 'Wednesday',
      'Thursday', 'Friday', 'Saturday', 'Sunday',
    ];

    return days[date.weekday - 1];
  }

  String getInitials(String name) {
    if (name.trim().isEmpty) return 'S';

    final parts = name.trim().split(RegExp(r'\s+'));

    if (parts.length == 1) {
      return parts.first[0].toUpperCase();
    }

    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  // ============================================================
  // RESPONSE HELPERS
  // ============================================================

  dynamic decodeResponse(String body) {
    if (body.trim().isEmpty) return {};

    try {
      return jsonDecode(body);
    } catch (_) {
      return body;
    }
  }

  String responseMessage(dynamic decoded, String fallback) {
    if (decoded is Map) {
      final message = decoded['message'] ??
          decoded['Message'] ??
          decoded['error'];

      if (message != null && message.toString().trim().isNotEmpty) {
        return message.toString();
      }
    }

    return fallback;
  }

  Map<String, dynamic> responseMap(dynamic decoded) {
    if (decoded is Map) {
      final data = decoded['data'];

      if (data is Map) {
        return Map<String, dynamic>.from(data);
      }

      return Map<String, dynamic>.from(decoded);
    }

    return {};
  }

  // ============================================================
  // FETCH ALL CLASSES API
  //
  // GET /api/Tutor/all-classes
  // ============================================================

  Future<void> fetchClasses() async {
    if (!mounted) return;

    setState(() {
      loading = true;
    });

    try {
      final response = await ApiClient.get('/api/Tutor/all-classes');

      debugPrint('ALL CLASSES STATUS: ${response.statusCode}');
      debugPrint('ALL CLASSES BODY: ${response.body}');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));

        List data = [];

        if (decoded is Map && decoded['data'] is List) {
          data = decoded['data'];
        } else if (decoded is List) {
          data = decoded;
        }

        final result = data
            .map(
              (e) => TutorClassModel.fromJson(
                Map<String, dynamic>.from(e),
              ),
            )
            .toList();

        if (mounted) {
          setState(() {
            classes = result;
          });
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ApiClient.messageFromBody(response.body) ??
                    'Unable to load classes',
              ),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('ALL CLASSES ERROR: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading classes: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  // ============================================================
  // PROCESSING STATE
  // ============================================================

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

  // ============================================================
  // CANCEL CLASS API
  //
  // PUT /api/Tutor/cancel-class/{requestId}
  // ============================================================

  Future<void> cancelClass(TutorClassModel item) async {
    if (processingIds.contains(item.requestId)) return;

    setProcessing(item.requestId, true);

    try {
      final response = await ApiClient.put(
        '/api/Tutor/cancel-class/${item.requestId}',
        {},
      );

      debugPrint('CANCEL CLASS: ${response.body}');

      if (!mounted) return;

      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Class cancelled successfully'),
            backgroundColor: Color(0xFFE05252),
          ),
        );

        await fetchClasses();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ApiClient.messageFromBody(response.body) ??
                  'Unable to cancel class',
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('CANCEL CLASS ERROR: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      setProcessing(item.requestId, false);
    }
  }

  // ============================================================
  // CONFIRM CANCEL CLASS
  // ============================================================

  void confirmCancel(TutorClassModel item) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Cancel Class?',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: const Text(
            'Are you sure you want to cancel this class?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Keep Class'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: dangerColor,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext);
                cancelClass(item);
              },
              child: const Text('Yes, Cancel'),
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // LEAVE COURSE API INTEGRATION
  //
  // POST /api/Tutor/leave-course
  //
  // BODY:
  // {
  //   "requestGroupId": 1001
  // }
  //
  // IMPORTANT:
  // This API uses RequestGroupId, NOT RequestId.
  // ============================================================

  Future<void> leaveCourse(TutorClassModel item) async {
    final groupId = item.requestGroupId;

    if (groupId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Request Group ID is missing. Please check your all-classes API.',
          ),
          backgroundColor: Color(0xFFE05252),
        ),
      );
      return;
    }

    if (leavingCourseIds.contains(groupId)) return;

    setState(() {
      leavingCourseIds.add(groupId);
    });

    try {
      // API CALL: Tutor leaves the complete course.
      final response = await ApiClient.post(
        '/api/Tutor/leave-course',
        {
          'requestGroupId': groupId,
        },
      );

      debugPrint('LEAVE COURSE GROUP ID: $groupId');
      debugPrint('LEAVE COURSE STATUS: ${response.statusCode}');
      debugPrint('LEAVE COURSE RESPONSE: ${response.body}');

      final decoded = decodeResponse(
        utf8.decode(response.bodyBytes),
      );

      final result = responseMap(decoded);

      if (!mounted) return;

      if (response.statusCode == 200) {
        final leaveResult = LeaveCourseResult.fromJson(result);

        // The API can return HTTP 200 even when success is false.
        if (leaveResult.success || leaveResult.alreadyProcessed) {
          // Refresh the classes after successful processing.
          await fetchClasses();

          if (!mounted) return;

          showLeaveCourseResult(leaveResult);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                leaveResult.message.isNotEmpty
                    ? leaveResult.message
                    : 'Unable to leave this course.',
              ),
              backgroundColor: dangerColor,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              responseMessage(
                decoded,
                'Unable to leave the course.',
              ),
            ),
            backgroundColor: dangerColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('LEAVE COURSE ERROR: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error leaving course: $e'),
            backgroundColor: dangerColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          leavingCourseIds.remove(groupId);
        });
      }
    }
  }

  // ============================================================
  // CONFIRM LEAVE COURSE DIALOG
  //
  // BUTTON CALL:
  // onPressed -> leaveCourse(item)
  // ============================================================

  void confirmLeaveCourse(TutorClassModel item) {
    if (item.requestGroupId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Request Group ID is missing. Check your backend response.',
          ),
          backgroundColor: Color(0xFFE05252),
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: dangerColor.withOpacity(.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.exit_to_app_rounded,
                  color: dangerColor,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Leave Course?',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Are you sure you want to leave ${item.courseName}?',
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 15),

              // WARNING INFORMATION
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF5E9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFF3D9B5),
                  ),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xFFCF8B27),
                      size: 20,
                    ),
                    SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        'Leaving this course will stop your remaining '
                        'future classes. Your payable amount will be '
                        'calculated according to the completed classes '
                        'and the course hourly rate.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: Color(0xFF765522),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'This action cannot be undone.',
                style: TextStyle(
                  color: dangerColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(
                'Keep Course',
                style: TextStyle(color: secondaryText),
              ),
            ),

            // LEAVE COURSE BUTTON
            ElevatedButton.icon(
              onPressed: leavingCourseIds.contains(item.requestGroupId)
                  ? null
                  : () {
                      Navigator.pop(dialogContext);
                      leaveCourse(item);
                    },
              icon: const Icon(Icons.exit_to_app_rounded, size: 17),
              label: const Text('Yes, Leave Course'),
              style: ElevatedButton.styleFrom(
                backgroundColor: dangerColor,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // LEAVE COURSE RESULT DIALOG
  //
  // Displays the values returned by backend.
  // ============================================================

  void showLeaveCourseResult(LeaveCourseResult result) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(23),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(21),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 65,
                  width: 65,
                  decoration: BoxDecoration(
                    color: result.alreadyProcessed
                        ? const Color(0xFFFFF3E0)
                        : primaryColor.withOpacity(.10),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    result.alreadyProcessed
                        ? Icons.info_outline_rounded
                        : Icons.check_circle_rounded,
                    color: result.alreadyProcessed
                        ? const Color(0xFFE69A32)
                        : primaryColor,
                    size: 36,
                  ),
                ),

                const SizedBox(height: 15),

                Text(
                  result.alreadyProcessed
                      ? 'Course Already Processed'
                      : 'Course Left Successfully',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  result.message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: secondaryText,
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),

                const SizedBox(height: 20),

                // FINANCIAL SUMMARY
                Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: backgroundColor,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Column(
                    children: [
                      resultRow(
                        'Completed Classes',
                        '${result.completedClasses}',
                        Icons.school_outlined,
                      ),
                      resultRow(
                        'Completed Hours',
                        '${result.completedHours.toStringAsFixed(2)} hrs',
                        Icons.access_time_rounded,
                      ),
                      resultRow(
                        'Hourly Rate',
                        'PKR ${result.hourlyRate.toStringAsFixed(2)}',
                        Icons.payments_outlined,
                      ),
                      resultRow(
                        'Future Classes Cancelled',
                        '${result.cancelledFutureClasses}',
                        Icons.event_busy_outlined,
                      ),

                      const Divider(height: 22),

                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Total Payable',
                              style: TextStyle(
                                color: textColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Flexible(
                            child: Text(
                              'PKR ${result.payableAmount.toStringAsFixed(2)}',
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                color: primaryColor,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // CLOSE RESULT DIALOG BUTTON
                SizedBox(
                  width: double.infinity,
                  height: 47,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Done',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // RESULT ROW
  // ============================================================

  Widget resultRow(String title, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Icon(icon, color: primaryColor, size: 17),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: secondaryText,
                fontSize: 12,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: textColor,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // RESCHEDULE
  // ============================================================

  Future<void> rescheduleClass(TutorClassModel item) async {
    await openAvailableSlots(
      item: item,
      requestType: 'Reschedule',
    );
  }

  // ============================================================
  // PRE-SCHEDULE
  // ============================================================

  Future<void> prescheduleClass(TutorClassModel item) async {
    await openAvailableSlots(
      item: item,
      requestType: 'Preschedule',
    );
  }

  // ============================================================
  // GET AVAILABLE SLOTS API
  //
  // GET /api/Tutor/available-slots/{requestId}/{requestType}
  // ============================================================

  Future<List<AvailableTutorSlot>> fetchAvailableSlots({
    required int requestId,
    required String requestType,
  }) async {
    final endpoint =
        '/api/Tutor/available-slots/$requestId/$requestType';

    debugPrint('AVAILABLE SLOTS URL: $endpoint');

    final response = await ApiClient.get(endpoint);

    debugPrint('AVAILABLE SLOTS STATUS: ${response.statusCode}');
    debugPrint('AVAILABLE SLOTS BODY: ${response.body}');

    final decoded = decodeResponse(
      utf8.decode(response.bodyBytes),
    );

    if (response.statusCode != 200) {
      throw Exception(
        responseMessage(decoded, 'Unable to get available slots.'),
      );
    }

    if (decoded is! Map) {
      throw Exception('Invalid available slots response.');
    }

    final slotsData =
        decoded['availableSlots'] ?? decoded['available_slots'];

    if (slotsData is! List) return [];

    return slotsData
        .map(
          (e) => AvailableTutorSlot.fromJson(
            Map<String, dynamic>.from(e),
          ),
        )
        .toList();
  }

  // ============================================================
  // AVAILABLE SLOT BOTTOM SHEET
  //
  // Shows available slots and allows tutor to select one.
  // ============================================================

  Future<void> openAvailableSlots({
    required TutorClassModel item,
    required String requestType,
  }) async {
    if (processingIds.contains(item.requestId)) return;

    setProcessing(item.requestId, true);

    try {
      final future = fetchAvailableSlots(
        requestId: item.requestId,
        requestType: requestType,
      );

      if (!mounted) return;

      AvailableTutorSlot? selectedSlot;
      bool submitting = false;

      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (sheetContext, setSheetState) {
              return FutureBuilder<List<AvailableTutorSlot>>(
                future: future,
                builder: (context, snapshot) {
                  final isReschedule =
                      requestType.toLowerCase() == 'reschedule';

                  final Color actionColor =
                      isReschedule ? blueColor : purpleColor;

                  return Container(
                    height: MediaQuery.of(context).size.height * .78,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(26),
                      ),
                    ),
                    child: Column(
                      children: [
                        const SizedBox(height: 12),

                        // BOTTOM SHEET DRAG HANDLE
                        Container(
                          height: 5,
                          width: 45,
                          decoration: BoxDecoration(
                            color: const Color(0xFFDDE4E5),
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),

                        // BOTTOM SHEET HEADER
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            22, 20, 18, 17,
                          ),
                          child: Row(
                            children: [
                              Container(
                                height: 48,
                                width: 48,
                                decoration: BoxDecoration(
                                  color: actionColor.withOpacity(.10),
                                  borderRadius: BorderRadius.circular(15),
                                ),
                                child: Icon(
                                  isReschedule
                                      ? Icons.event_repeat_rounded
                                      : Icons.schedule_rounded,
                                  color: actionColor,
                                  size: 25,
                                ),
                              ),
                              const SizedBox(width: 13),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isReschedule
                                          ? 'Re-Schedule Class'
                                          : 'Pre-Schedule Class',
                                      style: TextStyle(
                                        color: textColor,
                                        fontSize: 19,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      'Select an available date and time',
                                      style: TextStyle(
                                        color: secondaryText,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () {
                                  Navigator.pop(sheetContext);
                                },
                                icon: const Icon(Icons.close_rounded),
                                color: secondaryText,
                              ),
                            ],
                          ),
                        ),

                        const Divider(
                          height: 1,
                          color: Color(0xFFEDF0F1),
                        ),

                        // ORIGINAL CLASS DETAILS
                        Padding(
                          padding: const EdgeInsets.all(18),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(15),
                            decoration: BoxDecoration(
                              color: backgroundColor,
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                color: const Color(0xFFE8EEEE),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'ORIGINAL CLASS',
                                  style: TextStyle(
                                    color: secondaryText,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1,
                                  ),
                                ),
                                const SizedBox(height: 11),
                                Text(
                                  item.courseName,
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.calendar_month_rounded,
                                      size: 15,
                                      color: Color(0xFF849198),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        formatDate(item.classDate),
                                        style: TextStyle(
                                          color: secondaryText,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    const Icon(
                                      Icons.access_time_rounded,
                                      size: 15,
                                      color: Color(0xFF849198),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      item.time,
                                      style: TextStyle(
                                        color: textColor,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),

                        // AVAILABLE SLOTS HEADER
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 22,
                          ),
                          child: Row(
                            children: [
                              Text(
                                'AVAILABLE SLOTS',
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1,
                                ),
                              ),
                              const Spacer(),
                              if (snapshot.hasData)
                                Text(
                                  '${snapshot.data!.length} slots found',
                                  style: TextStyle(
                                    color: secondaryText,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        // AVAILABLE SLOT LIST
                        Expanded(
                          child: Builder(
                            builder: (context) {
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CircularProgressIndicator(
                                        color: primaryColor,
                                      ),
                                      const SizedBox(height: 14),
                                      Text(
                                        'Finding available slots...',
                                        style: TextStyle(
                                          color: secondaryText,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }

                              if (snapshot.hasError) {
                                return _slotEmptyState(
                                  icon: Icons.error_outline_rounded,
                                  title: 'Unable to load slots',
                                  message: snapshot.error
                                      .toString()
                                      .replaceFirst('Exception: ', ''),
                                );
                              }

                              final slots = snapshot.data ?? [];

                              if (slots.isEmpty) {
                                return _slotEmptyState(
                                  icon: Icons.event_busy_rounded,
                                  title: 'No Available Slots',
                                  message: isReschedule
                                      ? 'No future common slots are available for this class.'
                                      : 'No previous common slots are available for this class.',
                                );
                              }

                              return ListView.separated(
                                padding: const EdgeInsets.fromLTRB(
                                  18, 0, 18, 15,
                                ),
                                itemCount: slots.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, index) {
                                  final slot = slots[index];

                                  final isSelected =
                                      selectedSlot != null &&
                                      selectedSlot!.classDate.year ==
                                          slot.classDate.year &&
                                      selectedSlot!.classDate.month ==
                                          slot.classDate.month &&
                                      selectedSlot!.classDate.day ==
                                          slot.classDate.day &&
                                      selectedSlot!.time == slot.time;

                                  return Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(16),
                                      onTap: submitting
                                          ? null
                                          : () {
                                              setSheetState(() {
                                                selectedSlot = slot;
                                              });
                                            },
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        padding: const EdgeInsets.all(15),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? actionColor.withOpacity(.07)
                                              : Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                            color: isSelected
                                                ? actionColor
                                                : const Color(0xFFE5EBEC),
                                            width: isSelected ? 1.6 : 1,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              height: 46,
                                              width: 46,
                                              decoration: BoxDecoration(
                                                color: isSelected
                                                    ? actionColor
                                                        .withOpacity(.13)
                                                    : backgroundColor,
                                                borderRadius:
                                                    BorderRadius.circular(13),
                                              ),
                                              child: Icon(
                                                Icons.calendar_month_rounded,
                                                color: actionColor,
                                                size: 23,
                                              ),
                                            ),
                                            const SizedBox(width: 13),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    slot.day,
                                                    style: TextStyle(
                                                      color: textColor,
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 5),
                                                  Text(
                                                    formatDateTime(
                                                      slot.classDate,
                                                    ),
                                                    style: TextStyle(
                                                      color: secondaryText,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 5),
                                                  Row(
                                                    children: [
                                                      Icon(
                                                        Icons.access_time_rounded,
                                                        color: actionColor,
                                                        size: 14,
                                                      ),
                                                      const SizedBox(width: 5),
                                                      Text(
                                                        slot.time,
                                                        style: TextStyle(
                                                          color: textColor,
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Icon(
                                              isSelected
                                                  ? Icons.check_circle_rounded
                                                  : Icons.radio_button_unchecked,
                                              color: isSelected
                                                  ? actionColor
                                                  : const Color(0xFFCBD3D5),
                                              size: 23,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),

                        // BOTTOM SUBMIT BUTTON
                        Container(
                          padding: EdgeInsets.fromLTRB(
                            20,
                            14,
                            20,
                            MediaQuery.of(context).viewInsets.bottom + 20,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(.05),
                                blurRadius: 15,
                                offset: const Offset(0, -4),
                              ),
                            ],
                          ),
                          child: SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton(
                              // BUTTON CALL: submitAvailableSlot()
                              onPressed: selectedSlot == null ||
                                      submitting ||
                                      !snapshot.hasData
                                  ? null
                                  : () async {
                                      final slotToSubmit = selectedSlot!;

                                      setSheetState(() {
                                        submitting = true;
                                      });

                                      final success =
                                          await submitAvailableSlot(
                                        item: item,
                                        requestType: requestType,
                                        slot: slotToSubmit,
                                        sheetContext: sheetContext,
                                      );

                                      if (!success && sheetContext.mounted) {
                                        setSheetState(() {
                                          submitting = false;
                                        });
                                      }
                                    },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: actionColor,
                                disabledBackgroundColor:
                                    actionColor.withOpacity(.35),
                                foregroundColor: Colors.white,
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
                                        strokeWidth: 2.3,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(
                                          Icons.send_rounded,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 9),
                                        Text(
                                          isReschedule
                                              ? 'Send Re-Schedule Request'
                                              : 'Send Pre-Schedule Request',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          );
        },
      );
    } catch (e) {
      debugPrint('OPEN AVAILABLE SLOTS ERROR: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Unable to open available slots: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setProcessing(item.requestId, false);
      }
    }
  }

  // ============================================================
  // SLOT EMPTY / ERROR STATE
  // ============================================================

  Widget _slotEmptyState({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 35,
          vertical: 25,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 75,
              width: 75,
              decoration: BoxDecoration(
                color: primaryColor.withOpacity(.09),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: primaryColor,
                size: 34,
              ),
            ),
            const SizedBox(height: 17),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: textColor,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: secondaryText,
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // SUBMIT SELECTED SLOT API
  //
  // RESCHEDULE:
  // POST /api/Tutor/create-reschedule
  //
  // PRESCHEDULE:
  // POST /api/Tutor/create-preschedule
  // ============================================================

  Future<bool> submitAvailableSlot({
    required TutorClassModel item,
    required String requestType,
    required AvailableTutorSlot slot,
    required BuildContext sheetContext,
  }) async {
    try {
      final isReschedule =
          requestType.toLowerCase() == 'reschedule';

      final endpoint = isReschedule
          ? '/api/Tutor/create-reschedule'
          : '/api/Tutor/create-preschedule';

      final dateString =
          '${slot.classDate.year.toString().padLeft(4, '0')}-'
          '${slot.classDate.month.toString().padLeft(2, '0')}-'
          '${slot.classDate.day.toString().padLeft(2, '0')}T00:00:00';

      final body = {
        'parentRequestId': item.requestId,
        'newClassDate': dateString,
        'day': slot.day,
        'time': slot.time,
      };

      debugPrint('SCHEDULE ENDPOINT: $endpoint');
      debugPrint('SCHEDULE REQUEST BODY: $body');

      final response = await ApiClient.post(endpoint, body);

      debugPrint('SCHEDULE STATUS: ${response.statusCode}');
      debugPrint('SCHEDULE RESPONSE: ${response.body}');

      final decoded = decodeResponse(
        utf8.decode(response.bodyBytes),
      );

      if (!mounted) return false;

      if (response.statusCode == 200) {
        final message = responseMessage(
          decoded,
          isReschedule
              ? 'Re-schedule request sent successfully.'
              : 'Pre-schedule request sent successfully.',
        );

        if (sheetContext.mounted) {
          Navigator.pop(sheetContext);
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: primaryColor,
            behavior: SnackBarBehavior.floating,
          ),
        );

        await fetchClasses();

        return true;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            responseMessage(decoded, 'Unable to submit schedule request.'),
          ),
          backgroundColor: dangerColor,
          behavior: SnackBarBehavior.floating,
        ),
      );

      return false;
    } catch (e) {
      debugPrint('SUBMIT SCHEDULE ERROR: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error submitting schedule request: $e'),
            backgroundColor: dangerColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }

      return false;
    }
  }

  // ============================================================
  // STATUS COLORS
  // ============================================================

  Color statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'accepted':
        return const Color(0xFF269B69);

      case 'complete':
      case 'completed':
        return const Color(0xFF3979D6);

      case 'cancelled':
        return dangerColor;

      case 'pending':
      case 'requestedbytutor':
      case 'requestedbystudent':
        return const Color(0xFFE69A32);

      default:
        return const Color(0xFF73818A);
    }
  }

  // ============================================================
  // STATUS BADGE
  // ============================================================

  Widget statusBadge(String status) {
    final color = statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 11,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(.10),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 7,
            width: 7,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            status.isEmpty ? 'Unknown' : status,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SCHEDULE INFORMATION
  // ============================================================

  Widget scheduleInfo({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 9,
          vertical: 13,
        ),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: primaryColor),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    style: TextStyle(
                      color: secondaryText,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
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
                color: textColor,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // ACTION BUTTON
  // ============================================================

  Widget actionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    bool isLoading = false,
  }) {
    return Expanded(
      child: SizedBox(
        height: 43,
        child: ElevatedButton(
          onPressed: isLoading ? null : onTap,
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            disabledBackgroundColor: color.withOpacity(.5),
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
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
                      const SizedBox(width: 4),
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
      ),
    );
  }

  // ============================================================
  // LEAVE COURSE BUTTON
  //
  // BUTTON CALL:
  // confirmLeaveCourse(item)
  //
  // STYLING:
  // Red outlined full-width button.
  // ============================================================

  Widget leaveCourseButton(TutorClassModel item) {
    final bool isLeaving =
        leavingCourseIds.contains(item.requestGroupId);

    final bool hasGroupId = item.requestGroupId > 0;

    return SizedBox(
      width: double.infinity,
      height: 46,
      child: OutlinedButton.icon(
        // BUTTON API CALL STARTS THROUGH CONFIRMATION DIALOG.
        onPressed: !hasGroupId || isLeaving
            ? null
            : () => confirmLeaveCourse(item),

        icon: isLeaving
            ? const SizedBox(
                height: 17,
                width: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFFE05252),
                ),
              )
            : const Icon(
                Icons.exit_to_app_rounded,
                size: 18,
              ),

        label: Text(
          isLeaving ? 'Processing...' : 'Leave Entire Course',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),

        style: OutlinedButton.styleFrom(
          foregroundColor: dangerColor,
          disabledForegroundColor: secondaryText,
          side: BorderSide(
            color: hasGroupId
                ? dangerColor.withOpacity(.65)
                : const Color(0xFFCBD3D5),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // CLASS CARD
  // ============================================================

  Widget classCard(TutorClassModel item) {
    final status = item.status.toLowerCase();

    final bool isLocked =
        status == 'complete' ||
        status == 'completed' ||
        status == 'cancelled';

    final bool isProcessing =
        processingIds.contains(item.requestId);

    final String dateText = formatDate(item.classDate);
    final String dayText = getDayName(item);

    final String timeText =
        item.time.isEmpty ? 'Time not available' : item.time;

    return Container(
      margin: const EdgeInsets.only(bottom: 17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(21),
        border: Border.all(
          color: const Color(0xFFE9EEEE),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF263238).withOpacity(.045),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // STUDENT INFORMATION
          Padding(
            padding: const EdgeInsets.all(17),
            child: Row(
              children: [
                Container(
                  height: 52,
                  width: 52,
                  decoration: BoxDecoration(
                    color: primaryColor.withOpacity(.10),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Center(
                    child: Text(
                      getInitials(item.studentName),
                      style: TextStyle(
                        color: primaryColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.studentName,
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
                            color: primaryColor,
                            size: 15,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              item.courseName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: secondaryText,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 7),
                statusBadge(item.status),
              ],
            ),
          ),

          const Divider(
            height: 1,
            color: Color(0xFFEDF0F1),
          ),

          // SCHEDULE DETAILS
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.calendar_month_rounded,
                      color: primaryColor,
                      size: 17,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      'CLASS SCHEDULE',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 13),

                Row(
                  children: [
                    scheduleInfo(
                      icon: Icons.event_rounded,
                      title: 'DATE',
                      value: dateText,
                    ),
                    const SizedBox(width: 8),
                    scheduleInfo(
                      icon: Icons.today_rounded,
                      title: 'DAY',
                      value: dayText,
                    ),
                    const SizedBox(width: 8),
                    scheduleInfo(
                      icon: Icons.access_time_rounded,
                      title: 'TIME',
                      value: timeText,
                    ),
                  ],
                ),

                const SizedBox(height: 15),

                // REQUEST TYPE
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: backgroundColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.event_note_rounded,
                        color: secondaryText,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Request Type',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF849198),
                        ),
                      ),
                      const Spacer(),
                      Flexible(
                        child: Text(
                          item.requestType.isEmpty
                              ? 'Not specified'
                              : item.requestType,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 11,
                            color: textColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // CLASS MANAGEMENT BUTTONS
                if (!isLocked) ...[
                  const SizedBox(height: 18),

                  Text(
                    'MANAGE CLASS',
                    style: TextStyle(
                      color: textColor,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1,
                    ),
                  ),

                  const SizedBox(height: 11),

                  Row(
                    children: [
                      actionButton(
                        label: 'Re-Schedule',
                        icon: Icons.event_repeat_rounded,
                        color: blueColor,
                        isLoading: isProcessing,
                        onTap: () => rescheduleClass(item),
                      ),
                      const SizedBox(width: 9),
                      actionButton(
                        label: 'Pre-Schedule',
                        icon: Icons.schedule_rounded,
                        color: purpleColor,
                        isLoading: isProcessing,
                        onTap: () => prescheduleClass(item),
                      ),
                      const SizedBox(width: 9),
                      actionButton(
                        label: 'Cancel',
                        icon: Icons.close_rounded,
                        color: dangerColor,
                        isLoading: isProcessing,
                        onTap: () => confirmCancel(item),
                      ),
                    ],
                  ),

                  // NEW LEAVE COURSE BUTTON
                  const SizedBox(height: 12),

                  leaveCourseButton(item),

                  // Helpful message if group ID is missing.
                  if (item.requestGroupId <= 0) ...[
                    const SizedBox(height: 6),
                    const Text(
                      'Leave Course is unavailable because the '
                      'Request Group ID was not returned by the API.',
                      style: TextStyle(
                        color: Color(0xFFE05252),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // HEADER
  // ============================================================

  Widget buildHeader() {
    final now = DateTime.now();

    const months = [
      'January', 'February', 'March', 'April',
      'May', 'June', 'July', 'August',
      'September', 'October', 'November', 'December',
    ];

    const days = [
      'Monday', 'Tuesday', 'Wednesday',
      'Thursday', 'Friday', 'Saturday', 'Sunday',
    ];

    final today =
        '${days[now.weekday - 1]}, ${now.day} ${months[now.month - 1]} ${now.year}';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 15, 16, 22),
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [primaryColor, darkPrimary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(23),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withOpacity(.20),
            blurRadius: 16,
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
                  'All Classes',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(.16),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.school_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${classes.length} Classes',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Manage your teaching sessions and schedules.',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 12,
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
                    today,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Icon(
                  Icons.event_available_rounded,
                  size: 18,
                  color: Colors.white70,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // EMPTY STATE
  // ============================================================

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
              height: 110,
              width: 110,
              decoration: BoxDecoration(
                color: primaryColor.withOpacity(.09),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.calendar_month_rounded,
                size: 50,
                color: primaryColor,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'No Classes Found',
              style: TextStyle(
                color: textColor,
                fontWeight: FontWeight.bold,
                fontSize: 21,
              ),
            ),
            const SizedBox(height: 9),
            const Text(
              "You don't have any classes available right now. "
              'Your scheduled classes will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF87949A),
                fontSize: 13,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 22),
            OutlinedButton.icon(
              onPressed: fetchClasses,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Refresh'),
              style: OutlinedButton.styleFrom(
                foregroundColor: primaryColor,
                side: BorderSide(color: primaryColor),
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

  // ============================================================
  // APP BAR
  // ============================================================

  Widget buildTopBar() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 9,
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: goBack,
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 20,
            ),
            color: textColor,
          ),
          const Expanded(
            child: Center(
              child: Text(
                'House of Tutor',
                style: TextStyle(
                  color: Color(0xFF1E8E7E),
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: openDrawer,
            icon: const Icon(
              Icons.menu_rounded,
              size: 25,
            ),
            color: textColor,
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: scaffoldKey,
      drawer: const TutorDrawer(),
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            buildTopBar(),
            Expanded(
              child: loading
                  ? Center(
                      child: CircularProgressIndicator(
                        color: primaryColor,
                      ),
                    )
                  : RefreshIndicator(
                      color: primaryColor,
                      onRefresh: fetchClasses,
                      child: classes.isEmpty
                          ? ListView(
                              physics:
                                  const AlwaysScrollableScrollPhysics(),
                              children: [
                                buildHeader(),
                                emptyState(),
                              ],
                            )
                          : ListView(
                              physics:
                                  const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.only(bottom: 25),
                              children: [
                                buildHeader(),
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    18, 0, 18, 14,
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                        'Your Classes',
                                        style: TextStyle(
                                          color: textColor,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 18,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        '${classes.length} sessions',
                                        style: TextStyle(
                                          color: secondaryText,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                ...classes.map(
                                  (item) => Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    child: classCard(item),
                                  ),
                                ),
                              ],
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
// import 'package:house_of_tutor/TutorDrawer.dart';
// import 'package:house_of_tutor/TutorHome.dart';
// import 'package:house_of_tutor/services/api_client.dart';

// // ============================================================
// // CLASS MODEL
// // ============================================================

// class TutorClassModel {
//   final int requestId;
//   final int studentId;
//   final String studentName;
//   final int courseId;
//   final String courseName;
//   final String? classDate;
//   final String day;
//   final String time;
//   final String requestType;
//   final String status;
//   final String? requestDate;

//   TutorClassModel({
//     required this.requestId,
//     required this.studentId,
//     required this.studentName,
//     required this.courseId,
//     required this.courseName,
//     required this.classDate,
//     required this.day,
//     required this.time,
//     required this.requestType,
//     required this.status,
//     required this.requestDate,
//   });

//   factory TutorClassModel.fromJson(Map<String, dynamic> json) {
//     return TutorClassModel(
//       requestId: int.tryParse(
//             (json["request_id"] ?? json["requestId"] ?? 0).toString(),
//           ) ??
//           0,
//       studentId: int.tryParse(
//             (json["student_id"] ?? json["studentId"] ?? 0).toString(),
//           ) ??
//           0,
//       studentName:
//           (json["student_name"] ?? json["studentName"] ?? "Student")
//               .toString(),
//       courseId: int.tryParse(
//             (json["course_id"] ?? json["courseId"] ?? 0).toString(),
//           ) ??
//           0,
//       courseName:
//           (json["course_name"] ?? json["courseName"] ?? "Course")
//               .toString(),
//       classDate:
//           json["class_date"]?.toString() ??
//           json["classDate"]?.toString(),
//       day: (json["day"] ?? "").toString(),
//       time: (json["time"] ?? "").toString(),
//       requestType:
//           (json["request_type"] ?? json["requestType"] ?? "").toString(),
//       status: (json["status"] ?? "").toString(),
//       requestDate:
//           json["request_date"]?.toString() ??
//           json["requestDate"]?.toString(),
//     );
//   }
// }

// // ============================================================
// // AVAILABLE SLOT MODEL
// // ============================================================

// class AvailableTutorSlot {
//   final String day;
//   final String time;
//   final DateTime classDate;

//   AvailableTutorSlot({
//     required this.day,
//     required this.time,
//     required this.classDate,
//   });

//   factory AvailableTutorSlot.fromJson(Map<String, dynamic> json) {
//     final rawDate =
//         json["classDate"] ?? json["class_date"];

//     final dateText = rawDate.toString();

//     // Extract the date portion to avoid timezone shifting.
//     final dateOnly = dateText.length >= 10
//         ? dateText.substring(0, 10)
//         : dateText;

//     return AvailableTutorSlot(
//       day: (json["day"] ?? "").toString(),
//       time: (json["time"] ?? "").toString(),
//       classDate: DateTime.parse(dateOnly),
//     );
//   }
// }

// // ============================================================
// // TUTOR ALL CLASSES SCREEN
// // ============================================================

// class TutorAllClasses extends StatefulWidget {
//   const TutorAllClasses({super.key});

//   @override
//   State<TutorAllClasses> createState() => _TutorAllClassesState();
// }

// class _TutorAllClassesState extends State<TutorAllClasses> {
//   // ============================================================
//   // COLORS
//   // ============================================================

//   final Color primaryColor = const Color(0xFF1E8E7E);
//   final Color darkPrimary = const Color(0xFF176B61);
//   final Color backgroundColor = const Color(0xFFF4F7F8);
//   final Color textColor = const Color(0xFF263238);
//   final Color secondaryText = const Color(0xFF849198);

//   final GlobalKey<ScaffoldState> scaffoldKey =
//       GlobalKey<ScaffoldState>();

//   // ============================================================
//   // STATE
//   // ============================================================

//   bool loading = true;

//   List<TutorClassModel> classes = [];

//   final Set<int> processingIds = {};

//   @override
//   void initState() {
//     super.initState();
//     fetchClasses();
//   }

//   // ============================================================
//   // DRAWER
//   // ============================================================

//   void openDrawer() {
//     scaffoldKey.currentState?.openDrawer();
//   }

//   // ============================================================
//   // BACK NAVIGATION
//   // ============================================================

//   void goBack() {
//     if (Navigator.canPop(context)) {
//       Navigator.pop(context);
//     } else {
//       Navigator.pushReplacement(
//         context,
//         MaterialPageRoute(
//           builder: (_) => TutorHome(),
//         ),
//       );
//     }
//   }

//   // ============================================================
//   // DATE HELPERS
//   // ============================================================

//   DateTime? parseClassDate(String? value) {
//     if (value == null || value.isEmpty || value == "null") {
//       return null;
//     }

//     try {
//       final dateText = value.length >= 10
//           ? value.substring(0, 10)
//           : value;

//       return DateTime.parse(dateText);
//     } catch (_) {
//       return null;
//     }
//   }

//   String formatDate(String? value) {
//     final date = parseClassDate(value);

//     if (date == null) {
//       return "Date not available";
//     }

//     return formatDateTime(date);
//   }

//   String formatDateTime(DateTime date) {
//     const months = [
//       "January",
//       "February",
//       "March",
//       "April",
//       "May",
//       "June",
//       "July",
//       "August",
//       "September",
//       "October",
//       "November",
//       "December",
//     ];

//     return "${date.day} ${months[date.month - 1]} ${date.year}";
//   }

//   String getDayName(TutorClassModel item) {
//     final date = parseClassDate(item.classDate);

//     if (date != null) {
//       return _dayName(date);
//     }

//     if (item.day.isNotEmpty) {
//       return item.day;
//     }

//     return "Day not available";
//   }

//   String _dayName(DateTime date) {
//     const days = [
//       "Monday",
//       "Tuesday",
//       "Wednesday",
//       "Thursday",
//       "Friday",
//       "Saturday",
//       "Sunday",
//     ];

//     return days[date.weekday - 1];
//   }

//   String getInitials(String name) {
//     if (name.trim().isEmpty) return "S";

//     final parts = name.trim().split(RegExp(r'\s+'));

//     if (parts.length == 1) {
//       return parts.first[0].toUpperCase();
//     }

//     return "${parts.first[0]}${parts.last[0]}".toUpperCase();
//   }

//   // ============================================================
//   // RESPONSE HELPER
//   // ============================================================

//   dynamic decodeResponse(String body) {
//     if (body.trim().isEmpty) return {};

//     try {
//       return jsonDecode(body);
//     } catch (_) {
//       return body;
//     }
//   }

//   String responseMessage(dynamic decoded, String fallback) {
//     if (decoded is Map) {
//       final message = decoded["message"] ??
//           decoded["Message"] ??
//           decoded["error"];

//       if (message != null && message.toString().trim().isNotEmpty) {
//         return message.toString();
//       }
//     }

//     return fallback;
//   }

//   // ============================================================
//   // FETCH ALL CLASSES
//   // ============================================================

//   Future<void> fetchClasses() async {
//     if (!mounted) return;

//     setState(() {
//       loading = true;
//     });

//     try {
//       final response =
//           await ApiClient.get("/api/Tutor/all-classes");

//       debugPrint("ALL CLASSES STATUS: ${response.statusCode}");
//       debugPrint("ALL CLASSES BODY: ${response.body}");

//       if (response.statusCode == 200) {
//         final decoded =
//             jsonDecode(utf8.decode(response.bodyBytes));

//         List data = [];

//         if (decoded is Map && decoded["data"] is List) {
//           data = decoded["data"];
//         } else if (decoded is List) {
//           data = decoded;
//         }

//         final result = data
//             .map(
//               (e) => TutorClassModel.fromJson(
//                 Map<String, dynamic>.from(e),
//               ),
//             )
//             .toList();

//         if (mounted) {
//           setState(() {
//             classes = result;
//           });
//         }
//       } else {
//         if (mounted) {
//           ScaffoldMessenger.of(context).showSnackBar(
//             SnackBar(
//               content: Text(
//                 ApiClient.messageFromBody(response.body) ??
//                     "Unable to load classes",
//               ),
//             ),
//           );
//         }
//       }
//     } catch (e) {
//       debugPrint("ALL CLASSES ERROR: $e");

//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text("Error loading classes: $e"),
//           ),
//         );
//       }
//     } finally {
//       if (mounted) {
//         setState(() {
//           loading = false;
//         });
//       }
//     }
//   }

//   // ============================================================
//   // PROCESSING STATE
//   // ============================================================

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

//   // ============================================================
//   // CANCEL CLASS
//   // ============================================================

//   Future<void> cancelClass(TutorClassModel item) async {
//     setProcessing(item.requestId, true);

//     try {
//       final response = await ApiClient.put(
//         "/api/Tutor/cancel-class/${item.requestId}",
//         {},
//       );

//       debugPrint("CANCEL CLASS: ${response.body}");

//       if (!mounted) return;

//       if (response.statusCode == 200) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           const SnackBar(
//             content: Text("Class cancelled successfully"),
//             backgroundColor: Color(0xFFE05252),
//           ),
//         );

//         await fetchClasses();
//       } else {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text(
//               ApiClient.messageFromBody(response.body) ??
//                   "Unable to cancel class",
//             ),
//           ),
//         );
//       }
//     } catch (e) {
//       debugPrint("CANCEL CLASS ERROR: $e");

//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(content: Text("Error: $e")),
//         );
//       }
//     } finally {
//       setProcessing(item.requestId, false);
//     }
//   }

//   // ============================================================
//   // CONFIRM CANCEL
//   // ============================================================

//   void confirmCancel(TutorClassModel item) {
//     showDialog(
//       context: context,
//       builder: (dialogContext) {
//         return AlertDialog(
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(20),
//           ),
//           title: const Text(
//             "Cancel Class?",
//             style: TextStyle(
//               fontWeight: FontWeight.bold,
//             ),
//           ),
//           content: const Text(
//             "Are you sure you want to cancel this class?",
//           ),
//           actions: [
//             TextButton(
//               onPressed: () {
//                 Navigator.pop(dialogContext);
//               },
//               child: const Text("Keep Class"),
//             ),
//             ElevatedButton(
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: const Color(0xFFE05252),
//                 foregroundColor: Colors.white,
//               ),
//               onPressed: () {
//                 Navigator.pop(dialogContext);
//                 cancelClass(item);
//               },
//               child: const Text("Yes, Cancel"),
//             ),
//           ],
//         );
//       },
//     );
//   }

//   // ============================================================
//   // RE-SCHEDULE
//   // ============================================================

//   Future<void> rescheduleClass(TutorClassModel item) async {
//     await openAvailableSlots(
//       item: item,
//       requestType: "Reschedule",
//     );
//   }

//   // ============================================================
//   // PRE-SCHEDULE
//   // ============================================================

//   Future<void> prescheduleClass(TutorClassModel item) async {
//     await openAvailableSlots(
//       item: item,
//       requestType: "Preschedule",
//     );
//   }

//   // ============================================================
//   // GET AVAILABLE SLOTS FROM BACKEND
//   // GET:
//   // /api/Tutor/available-slots/{requestId}/{requestType}
//   // ============================================================

//   Future<List<AvailableTutorSlot>> fetchAvailableSlots({
//     required int requestId,
//     required String requestType,
//   }) async {
//     final endpoint =
//         "/api/Tutor/available-slots/$requestId/$requestType";

//     debugPrint("AVAILABLE SLOTS URL: $endpoint");

//     final response = await ApiClient.get(endpoint);

//     debugPrint("AVAILABLE SLOTS STATUS: ${response.statusCode}");
//     debugPrint("AVAILABLE SLOTS BODY: ${response.body}");

//     final decoded = decodeResponse(
//       utf8.decode(response.bodyBytes),
//     );

//     if (response.statusCode != 200) {
//       throw Exception(
//         responseMessage(
//           decoded,
//           "Unable to get available slots.",
//         ),
//       );
//     }

//     if (decoded is! Map) {
//       throw Exception("Invalid available slots response.");
//     }

//     final slotsData = decoded["availableSlots"] ??
//         decoded["available_slots"];

//     if (slotsData is! List) {
//       return [];
//     }

//     return slotsData
//         .map(
//           (e) => AvailableTutorSlot.fromJson(
//             Map<String, dynamic>.from(e),
//           ),
//         )
//         .toList();
//   }

//   // ============================================================
//   // OPEN AVAILABLE SLOT BOTTOM SHEET
//   // ============================================================

  
//   // ============================================================
//   // OPEN AVAILABLE SLOT BOTTOM SHEET - FIXED
//   // ============================================================

//   Future<void> openAvailableSlots({
//     required TutorClassModel item,
//     required String requestType,
//   }) async {
//     if (processingIds.contains(item.requestId)) return;

//     setProcessing(item.requestId, true);

//     try {
//       final future = fetchAvailableSlots(
//         requestId: item.requestId,
//         requestType: requestType,
//       );

//       if (!mounted) return;

//       // IMPORTANT:
//       // Keep these variables OUTSIDE StatefulBuilder.
//       // Otherwise, they reset whenever the sheet rebuilds.

//       AvailableTutorSlot? selectedSlot;
//       bool submitting = false;

//       await showModalBottomSheet(
//         context: context,
//         isScrollControlled: true,
//         backgroundColor: Colors.transparent,
//         builder: (sheetContext) {
//           return StatefulBuilder(
//             builder: (sheetContext, setSheetState) {
//               return FutureBuilder<List<AvailableTutorSlot>>(
//                 future: future,
//                 builder: (context, snapshot) {
//                   final isReschedule =
//                       requestType.toLowerCase() == "reschedule";

//                   final Color actionColor = isReschedule
//                       ? const Color(0xFF3979D6)
//                       : const Color(0xFF8956C9);

//                   return Container(
//                     height: MediaQuery.of(context).size.height * .78,
//                     decoration: const BoxDecoration(
//                       color: Colors.white,
//                       borderRadius: BorderRadius.vertical(
//                         top: Radius.circular(28),
//                       ),
//                     ),
//                     child: Column(
//                       children: [
//                         const SizedBox(height: 12),

//                         // DRAG HANDLE

//                         Container(
//                           height: 5,
//                           width: 45,
//                           decoration: BoxDecoration(
//                             color: const Color(0xFFDDE4E5),
//                             borderRadius: BorderRadius.circular(20),
//                           ),
//                         ),

//                         // HEADER

//                         Padding(
//                           padding: const EdgeInsets.fromLTRB(
//                             22,
//                             22,
//                             18,
//                             18,
//                           ),
//                           child: Row(
//                             children: [
//                               Container(
//                                 height: 48,
//                                 width: 48,
//                                 decoration: BoxDecoration(
//                                   color: actionColor.withOpacity(.10),
//                                   borderRadius: BorderRadius.circular(15),
//                                 ),
//                                 child: Icon(
//                                   isReschedule
//                                       ? Icons.event_repeat_rounded
//                                       : Icons.schedule_rounded,
//                                   color: actionColor,
//                                   size: 25,
//                                 ),
//                               ),

//                               const SizedBox(width: 13),

//                               Expanded(
//                                 child: Column(
//                                   crossAxisAlignment:
//                                       CrossAxisAlignment.start,
//                                   children: [
//                                     Text(
//                                       isReschedule
//                                           ? "Re-Schedule Class"
//                                           : "Pre-Schedule Class",
//                                       style: TextStyle(
//                                         color: textColor,
//                                         fontSize: 19,
//                                         fontWeight: FontWeight.bold,
//                                       ),
//                                     ),
//                                     const SizedBox(height: 5),
//                                     Text(
//                                       "Select an available date and time",
//                                       style: TextStyle(
//                                         color: secondaryText,
//                                         fontSize: 12,
//                                       ),
//                                     ),
//                                   ],
//                                 ),
//                               ),

//                               IconButton(
//                                 onPressed: () {
//                                   Navigator.pop(sheetContext);
//                                 },
//                                 icon: const Icon(Icons.close_rounded),
//                                 color: secondaryText,
//                               ),
//                             ],
//                           ),
//                         ),

//                         const Divider(
//                           height: 1,
//                           color: Color(0xFFEDF0F1),
//                         ),

//                         // ORIGINAL CLASS INFORMATION

//                         Padding(
//                           padding: const EdgeInsets.all(18),
//                           child: Container(
//                             width: double.infinity,
//                             padding: const EdgeInsets.all(15),
//                             decoration: BoxDecoration(
//                               color: backgroundColor,
//                               borderRadius: BorderRadius.circular(15),
//                               border: Border.all(
//                                 color: const Color(0xFFE8EEEE),
//                               ),
//                             ),
//                             child: Column(
//                               crossAxisAlignment:
//                                   CrossAxisAlignment.start,
//                               children: [
//                                 Text(
//                                   "ORIGINAL CLASS",
//                                   style: TextStyle(
//                                     color: secondaryText,
//                                     fontSize: 10,
//                                     fontWeight: FontWeight.bold,
//                                     letterSpacing: 1,
//                                   ),
//                                 ),

//                                 const SizedBox(height: 11),

//                                 Text(
//                                   item.courseName,
//                                   style: TextStyle(
//                                     color: textColor,
//                                     fontSize: 14,
//                                     fontWeight: FontWeight.bold,
//                                   ),
//                                 ),

//                                 const SizedBox(height: 8),

//                                 Row(
//                                   children: [
//                                     const Icon(
//                                       Icons.calendar_month_rounded,
//                                       size: 15,
//                                       color: Color(0xFF849198),
//                                     ),
//                                     const SizedBox(width: 6),
//                                     Expanded(
//                                       child: Text(
//                                         formatDate(item.classDate),
//                                         style: TextStyle(
//                                           color: secondaryText,
//                                           fontSize: 12,
//                                         ),
//                                       ),
//                                     ),
//                                     const Icon(
//                                       Icons.access_time_rounded,
//                                       size: 15,
//                                       color: Color(0xFF849198),
//                                     ),
//                                     const SizedBox(width: 6),
//                                     Text(
//                                       item.time,
//                                       style: TextStyle(
//                                         color: textColor,
//                                         fontSize: 12,
//                                         fontWeight: FontWeight.w600,
//                                       ),
//                                     ),
//                                   ],
//                                 ),
//                               ],
//                             ),
//                           ),
//                         ),

//                         // AVAILABLE SLOTS TITLE

//                         Padding(
//                           padding: const EdgeInsets.symmetric(
//                             horizontal: 22,
//                           ),
//                           child: Row(
//                             children: [
//                               Text(
//                                 "AVAILABLE SLOTS",
//                                 style: TextStyle(
//                                   color: textColor,
//                                   fontSize: 11,
//                                   fontWeight: FontWeight.bold,
//                                   letterSpacing: 1,
//                                 ),
//                               ),

//                               const Spacer(),

//                               if (snapshot.hasData)
//                                 Text(
//                                   "${snapshot.data!.length} slots found",
//                                   style: TextStyle(
//                                     color: secondaryText,
//                                     fontSize: 11,
//                                   ),
//                                 ),
//                             ],
//                           ),
//                         ),

//                         const SizedBox(height: 12),

//                         // AVAILABLE SLOT LIST

//                         Expanded(
//                           child: Builder(
//                             builder: (context) {
//                               if (snapshot.connectionState ==
//                                   ConnectionState.waiting) {
//                                 return Center(
//                                   child: Column(
//                                     mainAxisSize: MainAxisSize.min,
//                                     children: [
//                                       CircularProgressIndicator(
//                                         color: primaryColor,
//                                       ),
//                                       const SizedBox(height: 14),
//                                       Text(
//                                         "Finding available slots...",
//                                         style: TextStyle(
//                                           color: secondaryText,
//                                           fontSize: 13,
//                                         ),
//                                       ),
//                                     ],
//                                   ),
//                                 );
//                               }

//                               if (snapshot.hasError) {
//                                 return _slotEmptyState(
//                                   icon: Icons.error_outline_rounded,
//                                   title: "Unable to load slots",
//                                   message: snapshot.error
//                                       .toString()
//                                       .replaceFirst(
//                                         "Exception: ",
//                                         "",
//                                       ),
//                                 );
//                               }

//                               final slots = snapshot.data ?? [];

//                               if (slots.isEmpty) {
//                                 return _slotEmptyState(
//                                   icon: Icons.event_busy_rounded,
//                                   title: "No Available Slots",
//                                   message: isReschedule
//                                       ? "No future common slots are available for this class."
//                                       : "No previous common slots are available for this class.",
//                                 );
//                               }

//                               return ListView.separated(
//                                 padding: const EdgeInsets.fromLTRB(
//                                   18,
//                                   0,
//                                   18,
//                                   15,
//                                 ),
//                                 itemCount: slots.length,
//                                 separatorBuilder: (_, __) =>
//                                     const SizedBox(height: 10),
//                                 itemBuilder: (context, index) {
//                                   final slot = slots[index];

//                                   // Compare selected slot using
//                                   // date + time.

//                                   final isSelected =
//                                       selectedSlot != null &&
//                                       selectedSlot!.classDate.year ==
//                                           slot.classDate.year &&
//                                       selectedSlot!.classDate.month ==
//                                           slot.classDate.month &&
//                                       selectedSlot!.classDate.day ==
//                                           slot.classDate.day &&
//                                       selectedSlot!.time ==
//                                           slot.time;

//                                   return Material(
//                                     color: Colors.transparent,
//                                     child: InkWell(
//                                       borderRadius:
//                                           BorderRadius.circular(16),

//                                       // SLOT SELECTION FIX

//                                       onTap: submitting
//                                           ? null
//                                           : () {
//                                               setSheetState(() {
//                                                 selectedSlot = slot;
//                                               });

//                                               debugPrint(
//                                                 "SELECTED SLOT: "
//                                                 "${slot.day} "
//                                                 "${slot.classDate} "
//                                                 "${slot.time}",
//                                               );
//                                             },

//                                       child: AnimatedContainer(
//                                         duration: const Duration(
//                                           milliseconds: 180,
//                                         ),
//                                         padding: const EdgeInsets.all(15),
//                                         decoration: BoxDecoration(
//                                           color: isSelected
//                                               ? actionColor.withOpacity(.07)
//                                               : Colors.white,
//                                           borderRadius:
//                                               BorderRadius.circular(16),
//                                           border: Border.all(
//                                             color: isSelected
//                                                 ? actionColor
//                                                 : const Color(0xFFE5EBEC),
//                                             width: isSelected ? 1.6 : 1,
//                                           ),
//                                         ),
//                                         child: Row(
//                                           children: [
//                                             Container(
//                                               height: 46,
//                                               width: 46,
//                                               decoration: BoxDecoration(
//                                                 color: isSelected
//                                                     ? actionColor
//                                                         .withOpacity(.13)
//                                                     : backgroundColor,
//                                                 borderRadius:
//                                                     BorderRadius.circular(13),
//                                               ),
//                                               child: Icon(
//                                                 Icons.calendar_month_rounded,
//                                                 color: actionColor,
//                                                 size: 23,
//                                               ),
//                                             ),

//                                             const SizedBox(width: 13),

//                                             Expanded(
//                                               child: Column(
//                                                 crossAxisAlignment:
//                                                     CrossAxisAlignment.start,
//                                                 children: [
//                                                   Text(
//                                                     slot.day,
//                                                     style: TextStyle(
//                                                       color: textColor,
//                                                       fontSize: 14,
//                                                       fontWeight:
//                                                           FontWeight.bold,
//                                                     ),
//                                                   ),

//                                                   const SizedBox(height: 5),

//                                                   Text(
//                                                     formatDateTime(
//                                                       slot.classDate,
//                                                     ),
//                                                     style: TextStyle(
//                                                       color: secondaryText,
//                                                       fontSize: 12,
//                                                     ),
//                                                   ),

//                                                   const SizedBox(height: 5),

//                                                   Row(
//                                                     children: [
//                                                       Icon(
//                                                         Icons.access_time_rounded,
//                                                         color: actionColor,
//                                                         size: 14,
//                                                       ),
//                                                       const SizedBox(width: 5),
//                                                       Text(
//                                                         slot.time,
//                                                         style: TextStyle(
//                                                           color: textColor,
//                                                           fontSize: 12,
//                                                           fontWeight:
//                                                               FontWeight.w600,
//                                                         ),
//                                                       ),
//                                                     ],
//                                                   ),
//                                                 ],
//                                               ),
//                                             ),

//                                             Icon(
//                                               isSelected
//                                                   ? Icons.check_circle_rounded
//                                                   : Icons.radio_button_unchecked,
//                                               color: isSelected
//                                                   ? actionColor
//                                                   : const Color(0xFFCBD3D5),
//                                               size: 23,
//                                             ),
//                                           ],
//                                         ),
//                                       ),
//                                     ),
//                                   );
//                                 },
//                               );
//                             },
//                           ),
//                         ),

//                         // SUBMIT BUTTON

//                         Container(
//                           padding: EdgeInsets.fromLTRB(
//                             20,
//                             14,
//                             20,
//                             MediaQuery.of(context).viewInsets.bottom + 20,
//                           ),
//                           decoration: BoxDecoration(
//                             color: Colors.white,
//                             boxShadow: [
//                               BoxShadow(
//                                 color: Colors.black.withOpacity(.05),
//                                 blurRadius: 15,
//                                 offset: const Offset(0, -4),
//                               ),
//                             ],
//                           ),
//                           child: SizedBox(
//                             width: double.infinity,
//                             height: 52,
//                             child: ElevatedButton(
//                               // Button becomes enabled only
//                               // after selecting a slot.

//                               onPressed: selectedSlot == null ||
//                                       submitting ||
//                                       !snapshot.hasData
//                                   ? null
//                                   : () async {
//                                       final slotToSubmit = selectedSlot!;

//                                       setSheetState(() {
//                                         submitting = true;
//                                       });

//                                       final success =
//                                           await submitAvailableSlot(
//                                         item: item,
//                                         requestType: requestType,
//                                         slot: slotToSubmit,
//                                         sheetContext: sheetContext,
//                                       );

//                                       if (!success &&
//                                           sheetContext.mounted) {
//                                         setSheetState(() {
//                                           submitting = false;
//                                         });
//                                       }
//                                     },

//                               style: ElevatedButton.styleFrom(
//                                 backgroundColor: actionColor,
//                                 disabledBackgroundColor:
//                                     actionColor.withOpacity(.35),
//                                 foregroundColor: Colors.white,
//                                 elevation: 0,
//                                 shape: RoundedRectangleBorder(
//                                   borderRadius: BorderRadius.circular(14),
//                                 ),
//                               ),

//                               child: submitting
//                                   ? const SizedBox(
//                                       height: 21,
//                                       width: 21,
//                                       child: CircularProgressIndicator(
//                                         strokeWidth: 2.3,
//                                         color: Colors.white,
//                                       ),
//                                     )
//                                   : Row(
//                                       mainAxisAlignment:
//                                           MainAxisAlignment.center,
//                                       children: [
//                                         const Icon(
//                                           Icons.send_rounded,
//                                           size: 18,
//                                         ),
//                                         const SizedBox(width: 9),
//                                         Text(
//                                           isReschedule
//                                               ? "Send Re-Schedule Request"
//                                               : "Send Pre-Schedule Request",
//                                           style: const TextStyle(
//                                             fontWeight: FontWeight.bold,
//                                             fontSize: 13,
//                                           ),
//                                         ),
//                                       ],
//                                     ),
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),
//                   );
//                 },
//               );
//             },
//           );
//         },
//       );
//     } catch (e) {
//       debugPrint("OPEN AVAILABLE SLOTS ERROR: $e");

//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text("Unable to open available slots: $e"),
//           ),
//         );
//       }
//     } finally {
//       if (mounted) {
//         setProcessing(item.requestId, false);
//       }
//     }
//   }


//   // ============================================================
//   // EMPTY / ERROR SLOT STATE
//   // ============================================================

//   Widget _slotEmptyState({
//     required IconData icon,
//     required String title,
//     required String message,
//   }) {
//     return Center(
//       child: Padding(
//         padding: const EdgeInsets.symmetric(
//           horizontal: 35,
//           vertical: 25,
//         ),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             Container(
//               height: 75,
//               width: 75,
//               decoration: BoxDecoration(
//                 color: primaryColor.withOpacity(.09),
//                 shape: BoxShape.circle,
//               ),
//               child: Icon(
//                 icon,
//                 color: primaryColor,
//                 size: 34,
//               ),
//             ),
//             const SizedBox(height: 17),
//             Text(
//               title,
//               textAlign: TextAlign.center,
//               style: TextStyle(
//                 color: textColor,
//                 fontSize: 17,
//                 fontWeight: FontWeight.bold,
//               ),
//             ),
//             const SizedBox(height: 8),
//             Text(
//               message,
//               textAlign: TextAlign.center,
//               style: TextStyle(
//                 color: secondaryText,
//                 fontSize: 12,
//                 height: 1.5,
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // POST SELECTED SLOT
//   //
//   // RESCHEDULE:
//   // /api/Tutor/create-reschedule
//   //
//   // PRESCHEDULE:
//   // /api/Tutor/create-preschedule
//   //
//   // BODY:
//   // {
//   //   parentRequestId,
//   //   newClassDate,
//   //   day,
//   //   time
//   // }
//   // ============================================================

//   Future<bool> submitAvailableSlot({
//     required TutorClassModel item,
//     required String requestType,
//     required AvailableTutorSlot slot,
//     required BuildContext sheetContext,
//   }) async {
//     try {
//       final isReschedule =
//           requestType.toLowerCase() == "reschedule";

//       final endpoint = isReschedule
//           ? "/api/Tutor/create-reschedule"
//           : "/api/Tutor/create-preschedule";

//       // Send date at midnight without converting it to UTC.
//       final dateString =
//           "${slot.classDate.year.toString().padLeft(4, '0')}-"
//           "${slot.classDate.month.toString().padLeft(2, '0')}-"
//           "${slot.classDate.day.toString().padLeft(2, '0')}T00:00:00";

//       final body = {
//         "parentRequestId": item.requestId,
//         "newClassDate": dateString,
//         "day": slot.day,
//         "time": slot.time,
//       };

//       debugPrint("SCHEDULE ENDPOINT: $endpoint");
//       debugPrint("SCHEDULE REQUEST BODY: $body");

//       final response = await ApiClient.post(
//         endpoint,
//         body,
//       );

//       debugPrint("SCHEDULE STATUS: ${response.statusCode}");
//       debugPrint("SCHEDULE RESPONSE: ${response.body}");

//       final decoded = decodeResponse(
//         utf8.decode(response.bodyBytes),
//       );

//       if (!mounted) return false;

//       if (response.statusCode == 200) {
//         final message = responseMessage(
//           decoded,
//           isReschedule
//               ? "Re-schedule request sent successfully."
//               : "Pre-schedule request sent successfully.",
//         );

//         // Close the slot selection sheet.
//         if (sheetContext.mounted) {
//           Navigator.pop(sheetContext);
//         }

//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text(message),
//             backgroundColor: primaryColor,
//             behavior: SnackBarBehavior.floating,
//           ),
//         );

//         await fetchClasses();

//         return true;
//       }

//       ScaffoldMessenger.of(context).showSnackBar(
//         SnackBar(
//           content: Text(
//             responseMessage(
//               decoded,
//               "Unable to submit schedule request.",
//             ),
//           ),
//           backgroundColor: const Color(0xFFE05252),
//           behavior: SnackBarBehavior.floating,
//         ),
//       );

//       return false;
//     } catch (e) {
//       debugPrint("SUBMIT SCHEDULE ERROR: $e");

//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text(
//               "Error submitting schedule request: $e",
//             ),
//             backgroundColor: const Color(0xFFE05252),
//             behavior: SnackBarBehavior.floating,
//           ),
//         );
//       }

//       return false;
//     }
//   }

//   // ============================================================
//   // STATUS COLORS
//   // ============================================================

//   Color statusColor(String status) {
//     switch (status.toLowerCase()) {
//       case "accepted":
//         return const Color(0xFF269B69);

//       case "complete":
//       case "completed":
//         return const Color(0xFF3979D6);

//       case "cancelled":
//         return const Color(0xFFE05252);

//       case "pending":
//       case "requestedbytutor":
//       case "requestedbystudent":
//         return const Color(0xFFE69A32);

//       default:
//         return const Color(0xFF73818A);
//     }
//   }

//   // ============================================================
//   // STATUS BADGE
//   // ============================================================

//   Widget statusBadge(String status) {
//     final color = statusColor(status);

//     return Container(
//       padding: const EdgeInsets.symmetric(
//         horizontal: 11,
//         vertical: 7,
//       ),
//       decoration: BoxDecoration(
//         color: color.withOpacity(.10),
//         borderRadius: BorderRadius.circular(30),
//       ),
//       child: Row(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Container(
//             height: 7,
//             width: 7,
//             decoration: BoxDecoration(
//               color: color,
//               shape: BoxShape.circle,
//             ),
//           ),
//           const SizedBox(width: 6),
//           Text(
//             status.isEmpty ? "Unknown" : status,
//             style: TextStyle(
//               color: color,
//               fontSize: 11,
//               fontWeight: FontWeight.bold,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // SCHEDULE INFORMATION
//   // ============================================================

//   Widget scheduleInfo({
//     required IconData icon,
//     required String title,
//     required String value,
//   }) {
//     return Expanded(
//       child: Container(
//         padding: const EdgeInsets.symmetric(
//           horizontal: 9,
//           vertical: 13,
//         ),
//         decoration: BoxDecoration(
//           color: backgroundColor,
//           borderRadius: BorderRadius.circular(13),
//         ),
//         child: Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Row(
//               children: [
//                 Icon(
//                   icon,
//                   size: 15,
//                   color: primaryColor,
//                 ),
//                 const SizedBox(width: 5),
//                 Expanded(
//                   child: Text(
//                     title,
//                     maxLines: 1,
//                     style: TextStyle(
//                       color: secondaryText,
//                       fontSize: 10,
//                       fontWeight: FontWeight.w600,
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//             const SizedBox(height: 9),
//             Text(
//               value,
//               maxLines: 2,
//               overflow: TextOverflow.ellipsis,
//               style: TextStyle(
//                 color: textColor,
//                 fontSize: 11,
//                 fontWeight: FontWeight.bold,
//                 height: 1.4,
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // ACTION BUTTON
//   // ============================================================

//   Widget actionButton({
//     required String label,
//     required IconData icon,
//     required Color color,
//     required VoidCallback onTap,
//     bool isLoading = false,
//   }) {
//     return Expanded(
//       child: SizedBox(
//         height: 43,
//         child: ElevatedButton(
//           onPressed: isLoading ? null : onTap,
//           style: ElevatedButton.styleFrom(
//             backgroundColor: color,
//             foregroundColor: Colors.white,
//             disabledBackgroundColor: color.withOpacity(.5),
//             elevation: 0,
//             padding: const EdgeInsets.symmetric(horizontal: 3),
//             shape: RoundedRectangleBorder(
//               borderRadius: BorderRadius.circular(11),
//             ),
//           ),
//           child: isLoading
//               ? const SizedBox(
//                   height: 17,
//                   width: 17,
//                   child: CircularProgressIndicator(
//                     strokeWidth: 2,
//                     color: Colors.white,
//                   ),
//                 )
//               : FittedBox(
//                   fit: BoxFit.scaleDown,
//                   child: Row(
//                     mainAxisSize: MainAxisSize.min,
//                     children: [
//                       Icon(icon, size: 15),
//                       const SizedBox(width: 4),
//                       Text(
//                         label,
//                         style: const TextStyle(
//                           fontSize: 11,
//                           fontWeight: FontWeight.bold,
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // CLASS CARD
//   // ============================================================

//   Widget classCard(TutorClassModel item) {
//     final status = item.status.toLowerCase();

//     final bool isLocked =
//         status == "complete" ||
//         status == "completed" ||
//         status == "cancelled";

//     final bool isProcessing =
//         processingIds.contains(item.requestId);

//     final String dateText = formatDate(item.classDate);
//     final String dayText = getDayName(item);

//     final String timeText =
//         item.time.isEmpty ? "Time not available" : item.time;

//     return Container(
//       margin: const EdgeInsets.only(bottom: 17),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(21),
//         border: Border.all(
//           color: const Color(0xFFE9EEEE),
//         ),
//         boxShadow: [
//           BoxShadow(
//             color: const Color(0xFF263238).withOpacity(.045),
//             blurRadius: 15,
//             offset: const Offset(0, 5),
//           ),
//         ],
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           // STUDENT INFORMATION

//           Padding(
//             padding: const EdgeInsets.all(17),
//             child: Row(
//               children: [
//                 Container(
//                   height: 52,
//                   width: 52,
//                   decoration: BoxDecoration(
//                     color: primaryColor.withOpacity(.10),
//                     borderRadius: BorderRadius.circular(16),
//                   ),
//                   child: Center(
//                     child: Text(
//                       getInitials(item.studentName),
//                       style: TextStyle(
//                         color: primaryColor,
//                         fontWeight: FontWeight.bold,
//                         fontSize: 18,
//                       ),
//                     ),
//                   ),
//                 ),

//                 const SizedBox(width: 13),

//                 Expanded(
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Text(
//                         item.studentName,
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
//                             color: primaryColor,
//                             size: 15,
//                           ),
//                           const SizedBox(width: 5),
//                           Expanded(
//                             child: Text(
//                               item.courseName,
//                               maxLines: 1,
//                               overflow: TextOverflow.ellipsis,
//                               style: TextStyle(
//                                 color: secondaryText,
//                                 fontSize: 12,
//                               ),
//                             ),
//                           ),
//                         ],
//                       ),
//                     ],
//                   ),
//                 ),

//                 const SizedBox(width: 7),

//                 statusBadge(item.status),
//               ],
//             ),
//           ),

//           const Divider(
//             height: 1,
//             color: Color(0xFFEDF0F1),
//           ),

//           // SCHEDULE DETAILS

//           Padding(
//             padding: const EdgeInsets.all(16),
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Row(
//                   children: [
//                     Icon(
//                       Icons.calendar_month_rounded,
//                       color: primaryColor,
//                       size: 17,
//                     ),
//                     const SizedBox(width: 7),
//                     Text(
//                       "CLASS SCHEDULE",
//                       style: TextStyle(
//                         color: textColor,
//                         fontSize: 11,
//                         fontWeight: FontWeight.bold,
//                         letterSpacing: 1,
//                       ),
//                     ),
//                   ],
//                 ),

//                 const SizedBox(height: 13),

//                 Row(
//                   children: [
//                     scheduleInfo(
//                       icon: Icons.event_rounded,
//                       title: "DATE",
//                       value: dateText,
//                     ),
//                     const SizedBox(width: 8),
//                     scheduleInfo(
//                       icon: Icons.today_rounded,
//                       title: "DAY",
//                       value: dayText,
//                     ),
//                     const SizedBox(width: 8),
//                     scheduleInfo(
//                       icon: Icons.access_time_rounded,
//                       title: "TIME",
//                       value: timeText,
//                     ),
//                   ],
//                 ),

//                 const SizedBox(height: 15),

//                 // REQUEST TYPE

//                 Container(
//                   padding: const EdgeInsets.symmetric(
//                     horizontal: 11,
//                     vertical: 9,
//                   ),
//                   decoration: BoxDecoration(
//                     color: const Color(0xFFF4F7F8),
//                     borderRadius: BorderRadius.circular(10),
//                   ),
//                   child: Row(
//                     children: [
//                       Icon(
//                         Icons.event_note_rounded,
//                         color: secondaryText,
//                         size: 16,
//                       ),
//                       const SizedBox(width: 8),
//                       const Text(
//                         "Request Type",
//                         style: TextStyle(
//                           fontSize: 11,
//                           color: Color(0xFF849198),
//                         ),
//                       ),
//                       const Spacer(),
//                       Text(
//                         item.requestType.isEmpty
//                             ? "Not specified"
//                             : item.requestType,
//                         style: TextStyle(
//                           fontSize: 11,
//                           color: textColor,
//                           fontWeight: FontWeight.bold,
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),

//                 // ACTION BUTTONS

//                 if (!isLocked) ...[
//                   const SizedBox(height: 18),

//                   Text(
//                     "MANAGE CLASS",
//                     style: TextStyle(
//                       color: textColor,
//                       fontSize: 11,
//                       fontWeight: FontWeight.bold,
//                       letterSpacing: 1,
//                     ),
//                   ),

//                   const SizedBox(height: 11),

//                   Row(
//                     children: [
//                       actionButton(
//                         label: "Re-Schedule",
//                         icon: Icons.event_repeat_rounded,
//                         color: const Color(0xFF3979D6),
//                         isLoading: isProcessing,
//                         onTap: () => rescheduleClass(item),
//                       ),

//                       const SizedBox(width: 9),

//                       actionButton(
//                         label: "Pre-Schedule",
//                         icon: Icons.schedule_rounded,
//                         color: const Color(0xFF8956C9),
//                         isLoading: isProcessing,
//                         onTap: () => prescheduleClass(item),
//                       ),

//                       const SizedBox(width: 9),

//                       actionButton(
//                         label: "Cancel",
//                         icon: Icons.close_rounded,
//                         color: const Color(0xFFE05252),
//                         isLoading: isProcessing,
//                         onTap: () => confirmCancel(item),
//                       ),
//                     ],
//                   ),
//                 ],
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // HEADER
//   // ============================================================

//   Widget buildHeader() {
//     final now = DateTime.now();

//     const months = [
//       "January",
//       "February",
//       "March",
//       "April",
//       "May",
//       "June",
//       "July",
//       "August",
//       "September",
//       "October",
//       "November",
//       "December",
//     ];

//     const days = [
//       "Monday",
//       "Tuesday",
//       "Wednesday",
//       "Thursday",
//       "Friday",
//       "Saturday",
//       "Sunday",
//     ];

//     final today =
//         "${days[now.weekday - 1]}, ${now.day} ${months[now.month - 1]} ${now.year}";

//     return Container(
//       margin: const EdgeInsets.fromLTRB(16, 15, 16, 22),
//       padding: const EdgeInsets.all(21),
//       decoration: BoxDecoration(
//         gradient: LinearGradient(
//           colors: [
//             primaryColor,
//             darkPrimary,
//           ],
//           begin: Alignment.topLeft,
//           end: Alignment.bottomRight,
//         ),
//         borderRadius: BorderRadius.circular(23),
//         boxShadow: [
//           BoxShadow(
//             color: primaryColor.withOpacity(.20),
//             blurRadius: 16,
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
//                   "All Classes",
//                   style: TextStyle(
//                     color: Colors.white,
//                     fontSize: 24,
//                     fontWeight: FontWeight.bold,
//                   ),
//                 ),
//               ),

//               Container(
//                 padding: const EdgeInsets.symmetric(
//                   horizontal: 12,
//                   vertical: 9,
//                 ),
//                 decoration: BoxDecoration(
//                   color: Colors.white.withOpacity(.16),
//                   borderRadius: BorderRadius.circular(30),
//                 ),
//                 child: Row(
//                   children: [
//                     const Icon(
//                       Icons.school_rounded,
//                       color: Colors.white,
//                       size: 16,
//                     ),
//                     const SizedBox(width: 6),
//                     Text(
//                       "${classes.length} Classes",
//                       style: const TextStyle(
//                         color: Colors.white,
//                         fontWeight: FontWeight.bold,
//                         fontSize: 12,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ],
//           ),

//           const SizedBox(height: 10),

//           const Text(
//             "Manage your teaching sessions and schedules.",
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
//                     today,
//                     style: const TextStyle(
//                       color: Colors.white,
//                       fontSize: 12,
//                       fontWeight: FontWeight.w600,
//                     ),
//                   ),
//                 ),
//                 const Icon(
//                   Icons.event_available_rounded,
//                   size: 18,
//                   color: Colors.white70,
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // EMPTY STATE
//   // ============================================================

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
//               height: 110,
//               width: 110,
//               decoration: BoxDecoration(
//                 color: primaryColor.withOpacity(.09),
//                 shape: BoxShape.circle,
//               ),
//               child: Icon(
//                 Icons.calendar_month_rounded,
//                 size: 50,
//                 color: primaryColor,
//               ),
//             ),

//             const SizedBox(height: 22),

//             Text(
//               "No Classes Found",
//               style: TextStyle(
//                 color: textColor,
//                 fontWeight: FontWeight.bold,
//                 fontSize: 21,
//               ),
//             ),

//             const SizedBox(height: 9),

//             const Text(
//               "You don't have any classes available right now. "
//               "Your scheduled classes will appear here.",
//               textAlign: TextAlign.center,
//               style: TextStyle(
//                 color: Color(0xFF87949A),
//                 fontSize: 13,
//                 height: 1.6,
//               ),
//             ),

//             const SizedBox(height: 22),

//             OutlinedButton.icon(
//               onPressed: fetchClasses,
//               icon: const Icon(Icons.refresh_rounded),
//               label: const Text("Refresh"),
//               style: OutlinedButton.styleFrom(
//                 foregroundColor: primaryColor,
//                 side: BorderSide(color: primaryColor),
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

//   // ============================================================
//   // APP BAR
//   // ============================================================

//   Widget buildTopBar() {
//     return Container(
//       color: Colors.white,
//       padding: const EdgeInsets.symmetric(
//         horizontal: 9,
//         vertical: 9,
//       ),
//       child: Row(
//         children: [
//           IconButton(
//             onPressed: goBack,
//             icon: const Icon(
//               Icons.arrow_back_ios_new_rounded,
//               size: 20,
//             ),
//             color: textColor,
//           ),

//           const Expanded(
//             child: Center(
//               child: Text(
//                 "House of Tutor",
//                 style: TextStyle(
//                   color: Color(0xFF1E8E7E),
//                   fontSize: 19,
//                   fontWeight: FontWeight.bold,
//                 ),
//               ),
//             ),
//           ),

//           IconButton(
//             onPressed: openDrawer,
//             icon: const Icon(
//               Icons.menu_rounded,
//               size: 25,
//             ),
//             color: textColor,
//           ),
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // BUILD
//   // ============================================================

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       key: scaffoldKey,
//       drawer: const TutorDrawer(),
//       backgroundColor: backgroundColor,
//       body: SafeArea(
//         child: Column(
//           children: [
//             buildTopBar(),

//             Expanded(
//               child: loading
//                   ? Center(
//                       child: CircularProgressIndicator(
//                         color: primaryColor,
//                       ),
//                     )
//                   : RefreshIndicator(
//                       color: primaryColor,
//                       onRefresh: fetchClasses,
//                       child: classes.isEmpty
//                           ? ListView(
//                               physics:
//                                   const AlwaysScrollableScrollPhysics(),
//                               children: [
//                                 buildHeader(),
//                                 emptyState(),
//                               ],
//                             )
//                           : ListView(
//                               physics:
//                                   const AlwaysScrollableScrollPhysics(),
//                               padding: const EdgeInsets.only(
//                                 bottom: 25,
//                               ),
//                               children: [
//                                 buildHeader(),

//                                 Padding(
//                                   padding: const EdgeInsets.fromLTRB(
//                                     18,
//                                     0,
//                                     18,
//                                     14,
//                                   ),
//                                   child: Row(
//                                     children: [
//                                       Text(
//                                         "Your Classes",
//                                         style: TextStyle(
//                                           color: textColor,
//                                           fontWeight: FontWeight.bold,
//                                           fontSize: 18,
//                                         ),
//                                       ),

//                                       const Spacer(),

//                                       Text(
//                                         "${classes.length} sessions",
//                                         style: TextStyle(
//                                           color: secondaryText,
//                                           fontSize: 12,
//                                         ),
//                                       ),
//                                     ],
//                                   ),
//                                 ),

//                                 ...classes.map(
//                                   (item) => Padding(
//                                     padding: const EdgeInsets.symmetric(
//                                       horizontal: 16,
//                                     ),
//                                     child: classCard(item),
//                                   ),
//                                 ),
//                               ],
//                             ),
//                     ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }