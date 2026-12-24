import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicDashboard.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/MakeupClassList.dart';
import 'package:house_of_tutor/ParentChildCourses.dart';
import 'package:house_of_tutor/ParentChildFee.dart';
import 'package:house_of_tutor/ParentChildProfile.dart';
import 'package:house_of_tutor/ParentChildReplacement.dart';
import 'package:house_of_tutor/ParentChildTutor.dart';
import 'package:house_of_tutor/StudentAttendance.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

class ParentChildDetail extends StatefulWidget {
  final Map<String, dynamic> child;

  const ParentChildDetail({
    Key? key,
    required this.child,
  }) : super(key: key);

  @override
  State<ParentChildDetail> createState() => _ParentChildDetailState();
}

class _ParentChildDetailState extends State<ParentChildDetail> {
  // ============================================================
  // COLORS
  // ============================================================

  static const Color primaryColor = Color(0xFF00897B);
  static const Color darkPrimaryColor = Color(0xFF00695C);
  static const Color lightPrimaryColor = Color(0xFFE0F2F1);

  // ============================================================
  // VARIABLES
  // ============================================================

  List<dynamic> scheduleList = [];

  bool isLoading = true;

  int _currentIndex = 0;

  // ============================================================
  // DAYS
  // ============================================================

  final List<String> daysOfWeek = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  // ============================================================
  // TIME SLOTS
  // ============================================================

  final List<String> timeSlots = [
    '8:00-9:00 am',
    '9:00-10:00 am',
    '10:00-11:00 am',
    '11:00-12:00 pm',
    '12:00-1:00 pm',
    '1:00-2:00 pm',
    '2:00-3:00 pm',
    '3:00-4:00 pm',
    '4:00-5:00 pm',
    '5:00-6:00 pm',
    '6:00-7:00 pm',
    '7:00-8:00 pm',
    '8:00-9:00 pm',
    '9:00-10:00 pm',
  ];

  // ============================================================
  // INIT
  // ============================================================

  @override
  void initState() {
    super.initState();
    fetchChildSchedule();
  }

  // ============================================================
  // ATTENDANCE / MAKE-UP CLASSES BUTTON
  // ============================================================

  Widget _attendanceButton(
    IconData icon,
    String label,
    Widget Function(int studentId) page,
  ) {
    final int? studentId = _getStudentId();

    return Expanded(
      child: OutlinedButton.icon(
        onPressed: studentId == null
            ? null
            : () => openAttendancePage(context, page(studentId)),
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryColor,
          backgroundColor: Colors.white,
          side: const BorderSide(color: primaryColor),
          padding: const EdgeInsets.symmetric(horizontal: 6),
        ),
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  // ============================================================
  // GET STUDENT ID
  // ============================================================

  int? _getStudentId() {
    final possibleIds = [
      widget.child['studentId'],
      widget.child['student_id'],
      widget.child['id'],
      widget.child['Id'],
      widget.child['StudentId'],
      widget.child['StudentID'],
    ];

    for (final value in possibleIds) {
      if (value == null) continue;

      if (value is int && value > 0) {
        return value;
      }

      final parsed = int.tryParse(value.toString());

      if (parsed != null && parsed > 0) {
        return parsed;
      }
    }

    return null;
  }

  // ============================================================
  // NORMALIZE DAY
  // ============================================================

  String _normalizeDay(dynamic value) {
    if (value == null) return '';

    return value
        .toString()
        .trim()
        .toLowerCase()
        .replaceAll('.', '')
        .replaceAll(' ', '');
  }

  // ============================================================
  // NORMALIZE TIME
  // ============================================================

  String _normalizeTime(dynamic value) {
    if (value == null) return '';

    String result = value.toString().trim().toLowerCase();

    result = result.replaceAll(RegExp(r'\s+'), '');

    result = result
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .replaceAll('−', '-');

    return result;
  }

  // ============================================================
  // FETCH CHILD SCHEDULE
  // ============================================================

  Future<void> fetchChildSchedule() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
    });

    try {
      final int? studentId = _getStudentId();

      debugPrint('========================================');
      debugPrint('PARENT CHILD SCHEDULE');
      debugPrint('Child Map: ${widget.child}');
      debugPrint('Student ID: $studentId');
      debugPrint('========================================');

      if (studentId == null || studentId <= 0) {
        if (!mounted) return;

        setState(() {
          scheduleList = [];
          isLoading = false;
        });

        _showSnackBar(
          'Unable to find student ID for this child.',
        );

        return;
      }

      final response = await ApiClient.get(
        '/api/Parent/child-schedule/$studentId',
      );

      debugPrint(
        'Schedule API Status: ${response.statusCode}',
      );

      debugPrint(
        'Schedule API Response: ${response.body}',
      );

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);

        List<dynamic> schedules = [];

        // API directly returns: [ {...}, {...} ]
        if (decoded is List) {
          schedules = decoded;
        }

        // API returns: { "data": [...] }
        else if (decoded is Map<String, dynamic>) {
          final possibleData = [
            decoded['data'],
            decoded['schedule'],
            decoded['schedules'],
          ];

          for (final value in possibleData) {
            if (value is List) {
              schedules = value;
              break;
            }
          }
        }

        debugPrint(
          'Schedules received: ${schedules.length}',
        );

        for (final item in schedules) {
          if (item is Map) {
            debugPrint(
              'Schedule => day: ${item['day']}, time: ${item['time']}',
            );
          }
        }

        if (!mounted) return;

        setState(() {
          scheduleList = schedules;
          isLoading = false;
        });
      } else {
        String errorMessage = 'Failed to load schedule.';

        if (response.body.isNotEmpty) {
          try {
            final decoded = json.decode(response.body);

            if (decoded is Map<String, dynamic>) {
              errorMessage =
                  decoded['message']?.toString() ??
                  decoded['error']?.toString() ??
                  errorMessage;
            } else {
              errorMessage = response.body;
            }
          } catch (_) {
            errorMessage = response.body;
          }
        }

        if (!mounted) return;

        setState(() {
          scheduleList = [];
          isLoading = false;
        });

        _showSnackBar(errorMessage);
      }
    } catch (e, stackTrace) {
      debugPrint('Schedule Error: $e');
      debugPrint('$stackTrace');

      if (!mounted) return;

      setState(() {
        scheduleList = [];
        isLoading = false;
      });

      _showSnackBar(
        'An error occurred while loading schedule.',
      );
    }
  }

  // ============================================================
  // CHECK ACTIVE CLASS
  // ============================================================

  bool _isClassActive(
    String day,
    String time,
  ) {
    final String requiredDay = _normalizeDay(day);

    final String requiredTime = _normalizeTime(time);

    for (final item in scheduleList) {
      if (item is! Map) continue;

      final String itemDay = _normalizeDay(
        item['day'] ?? item['Day'],
      );

      final String itemTime = _normalizeTime(
        item['time'] ?? item['Time'],
      );

      if (itemDay == requiredDay &&
          itemTime == requiredTime) {
        return true;
      }
    }

    return false;
  }

  // ============================================================
  // TOTAL CLASSES
  // ============================================================

  int _getTotalClasses() {
    return scheduleList.length;
  }

  // ============================================================
  // GET DAYS WITH CLASSES
  // ============================================================

  int _getActiveDays() {
    final Set<String> activeDays = {};

    for (final item in scheduleList) {
      if (item is! Map) continue;

      final day = _normalizeDay(
        item['day'] ?? item['Day'],
      );

      if (day.isNotEmpty) {
        activeDays.add(day);
      }
    }

    return activeDays.length;
  }

  // ============================================================
  // SNACKBAR
  // ============================================================

  void _showSnackBar(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  // ============================================================
  // BOTTOM NAVIGATION
  // ============================================================

  void _onItemTapped(int index) {
    if (_currentIndex == index) return;

    setState(() {
      _currentIndex = index;
    });

    switch (index) {
      case 0:
        // Current screen
        break;

      case 1:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ParentChildProfile(
              child: widget.child,
            ),
          ),
        );
        break;

      case 2:
        final studentId = _getStudentId() ?? 0;

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ParentChildCourses(
              studentId: studentId,
            ),
          ),
        );
        break;

      case 3:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ParentChildTutor(
              child: widget.child,
            ),
          ),
        );
        break;

      case 4:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const ParentChildFee(),
          ),
        );
        break;
    }
  }

  // ============================================================
  // PROFILE INFO ITEM (compact)
  // ============================================================

  Widget _profileInfo(
    IconData icon,
    String value,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Colors.grey.shade200,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: lightPrimaryColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              size: 14,
              color: primaryColor,
            ),
          ),

          const SizedBox(width: 9),

          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // STAT CARD (compact)
  // ============================================================

  Widget _statCard(
    IconData icon,
    String title,
    String value,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: 8,
          horizontal: 6,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.grey.shade200,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: lightPrimaryColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                icon,
                color: primaryColor,
                size: 15,
              ),
            ),

            const SizedBox(width: 7),

            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: darkPrimaryColor,
                    ),
                  ),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // LEGEND ITEM
  // ============================================================

  Widget _legend(
    Color color,
    String title,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),

        const SizedBox(width: 5),

        Text(
          title,
          style: TextStyle(
            fontSize: 10,
            color: Colors.grey.shade700,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // TIMETABLE (fits the screen, no scrolling at all)
  // ============================================================

  Widget _buildTimetable() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const double timeWidth = 64;
        final double dayWidth =
            (constraints.maxWidth - timeWidth) / daysOfWeek.length;

        return Column(
          children: [
            // DAY HEADER
            SizedBox(
              height: 22,
              child: Row(
                children: [
                  SizedBox(
                    width: timeWidth,
                    child: Text(
                      'TIME',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
                  for (final day in daysOfWeek)
                    SizedBox(
                      width: dayWidth,
                      child: Center(
                        child: Text(
                          day,
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            Container(
              height: 1,
              color: Colors.grey.shade200,
            ),

            // TIME ROWS - each row shares the remaining height equally
            Expanded(
              child: Column(
                children: [
                  for (final timeSlot in timeSlots)
                    Expanded(
                      child: Row(
                        children: [
                          SizedBox(
                            width: timeWidth,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                timeSlot,
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 8.5,
                                  color: Colors.grey.shade700,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),

                          for (final day in daysOfWeek)
                            Builder(
                              builder: (context) {
                                final active = _isClassActive(
                                  day,
                                  timeSlot,
                                );

                                return SizedBox(
                                  width: dayWidth,
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.all(1.5),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: active
                                            ? primaryColor
                                            : const Color(
                                                0xFFF1F3F4,
                                              ),
                                        borderRadius:
                                            BorderRadius.circular(
                                          5,
                                        ),
                                      ),
                                      child: active
                                          ? const FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Icon(
                                                Icons.check_rounded,
                                                color: Colors.white,
                                                size: 14,
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // TIMETABLE CARD
  // ============================================================

  Widget _buildTimetableCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // HEADER
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: lightPrimaryColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.calendar_month_rounded,
                  color: primaryColor,
                  size: 18,
                ),
              ),

              const SizedBox(width: 9),

              const Expanded(
                child: Text(
                  'Weekly Timetable',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: lightPrimaryColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: primaryColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'Active',
                      style: TextStyle(
                        color: darkPrimaryColor,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // BODY
          Expanded(
            child: isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: primaryColor,
                    ),
                  )
                : scheduleList.isEmpty
                    ? _buildEmptySchedule()
                    : _buildTimetable(),
          ),

          if (!isLoading && scheduleList.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _legend(primaryColor, 'Scheduled Class'),
                const SizedBox(width: 20),
                _legend(Colors.grey.shade300, 'Available'),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // EMPTY SCHEDULE
  // ============================================================

  Widget _buildEmptySchedule() {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.event_busy_outlined,
                size: 32,
                color: Colors.grey.shade500,
              ),
            ),

            const SizedBox(height: 12),

            const Text(
              'No Schedule Found',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),

            const SizedBox(height: 5),

            Text(
              'No classes are currently scheduled for this student.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade600,
              ),
            ),

            const SizedBox(height: 14),

            OutlinedButton.icon(
              onPressed: fetchChildSchedule,
              icon: const Icon(
                Icons.refresh,
                size: 17,
              ),
              label: const Text('Refresh Schedule'),
              style: OutlinedButton.styleFrom(
                foregroundColor: primaryColor,
                side: const BorderSide(
                  color: primaryColor,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    // ==========================================================
    // STUDENT DATA
    // ==========================================================

    final studentName =
        widget.child['fullName'] ??
        widget.child['full_name'] ??
        widget.child['name'] ??
        'Unknown Student';

    final studentEmail =
        widget.child['email'] ??
        'Email not available';

    final studentPhone =
        widget.child['phone'] ??
        widget.child['phoneNumber'] ??
        'Phone not available';

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F8),

      // ========================================================
      // APP BAR
      // ========================================================

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,

        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new,
            color: Colors.black87,
            size: 20,
          ),
          onPressed: () {
            Navigator.of(context).pop();
          },
        ),

        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/images/logo.png',
              height: 38,
              width: 38,
              fit: BoxFit.contain,
              errorBuilder: (
                context,
                error,
                stackTrace,
              ) {
                return Container(
                  height: 38,
                  width: 38,
                  decoration: BoxDecoration(
                    color: lightPrimaryColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.school,
                    color: primaryColor,
                    size: 22,
                  ),
                );
              },
            ),

            const SizedBox(width: 9),

            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'House of Tutor',
                  style: TextStyle(
                    color: Colors.black87,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                SizedBox(height: 1),

                Text(
                  'Child Details',
                  style: TextStyle(
                    color: primaryColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),

        centerTitle: true,

        actions: [
          IconButton(
            tooltip: 'Refresh Schedule',
            icon: const Icon(
              Icons.refresh_rounded,
              color: primaryColor,
            ),
            onPressed: isLoading ? null : fetchChildSchedule,
          ),
        ],
      ),

      // ========================================================
      // BODY - NO SCROLLING
      // ========================================================

      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            children: [
              // ==================================================
              // CHILD PROFILE CARD (no logo circle)
              // ==================================================

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.grey.shade200,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            studentName.toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ),

                        const SizedBox(width: 8),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: lightPrimaryColor,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'Student',
                            style: TextStyle(
                              color: darkPrimaryColor,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 10),

                    _profileInfo(
                      Icons.email_outlined,
                      studentEmail.toString(),
                    ),

                    const SizedBox(height: 6),

                    _profileInfo(
                      Icons.phone_outlined,
                      studentPhone.toString(),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // ==================================================
              // SCHEDULE SUMMARY
              // ==================================================

              Row(
                children: [
                  _statCard(
                    Icons.event_available,
                    'Classes',
                    isLoading ? '-' : _getTotalClasses().toString(),
                  ),

                  const SizedBox(width: 8),

                  _statCard(
                    Icons.calendar_month,
                    'Active Days',
                    isLoading ? '-' : _getActiveDays().toString(),
                  ),

                  const SizedBox(width: 8),

                  _statCard(
                    Icons.access_time,
                    'Time Slots',
                    isLoading ? '-' : scheduleList.length.toString(),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // ==================================================
              // ATTENDANCE AND MAKE-UP CLASSES
              // ==================================================

              Row(
                children: [
                  _attendanceButton(
                    Icons.fact_check_outlined,
                    'Attendance',
                    (id) => StudentAttendance(childId: id),
                  ),

                  const SizedBox(width: 8),

                  _attendanceButton(
                    Icons.event_repeat,
                    'Make-Up Classes',
                    (id) => MakeupClassList(
                      role: AttendanceRole.parent,
                      studentId: id,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              Row(
                children: [
                  _attendanceButton(
                    Icons.insights,
                    'Academic Performance & Monthly Reports',
                    (id) => AcademicDashboard(
                      path: '/api/academics/parent/children/$id',
                      title: 'Child Progress',
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              // ==================================================
              // TUTOR REPLACEMENT (linked child)
              // ==================================================

              Row(
                children: [
                  _attendanceButton(
                    Icons.swap_horiz_rounded,
                    'Tutor Replacement',
                    (id) => ParentChildReplacementScreen(
                      child: widget.child,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // ==================================================
              // WEEKLY TIMETABLE (takes all remaining height)
              // ==================================================

              Expanded(
                child: _buildTimetableCard(),
              ),
            ],
          ),
        ),
      ),

      // ==========================================================
      // BOTTOM NAVIGATION
      // ==========================================================

      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: _onItemTapped,
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        elevation: 12,
        selectedItemColor: primaryColor,
        unselectedItemColor: Colors.grey.shade500,
        selectedFontSize: 10,
        unselectedFontSize: 10,
        selectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.bold,
        ),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_today_outlined),
            activeIcon: Icon(Icons.calendar_today),
            label: 'Schedule',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            activeIcon: Icon(Icons.person),
            label: 'Profile',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.menu_book_outlined),
            activeIcon: Icon(Icons.menu_book),
            label: 'Courses',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.school_outlined),
            activeIcon: Icon(Icons.school),
            label: 'Tutors',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.payment_outlined),
            activeIcon: Icon(Icons.payment),
            label: 'Fee',
          ),
        ],
      ),
    );
  }
}









































// import 'dart:convert';

// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/ParentChildCourses.dart';
// import 'package:house_of_tutor/ParentChildFee.dart';
// import 'package:house_of_tutor/ParentChildProfile.dart';
// import 'package:house_of_tutor/ParentChildTutor.dart';
// import 'package:house_of_tutor/services/api_client.dart';

// class ParentChildDetail extends StatefulWidget {
//   final Map<String, dynamic> child;

//   const ParentChildDetail({
//     Key? key,
//     required this.child,
//   }) : super(key: key);

//   @override
//   State<ParentChildDetail> createState() => _ParentChildDetailState();
// }

// class _ParentChildDetailState extends State<ParentChildDetail> {
//   // ============================================================
//   // COLORS
//   // ============================================================

//   static const Color primaryColor = Color(0xFF00897B);
//   static const Color darkPrimaryColor = Color(0xFF00695C);
//   static const Color lightPrimaryColor = Color(0xFFE0F2F1);

//   // ============================================================
//   // VARIABLES
//   // ============================================================

//   List<dynamic> scheduleList = [];

//   bool isLoading = true;

//   int _currentIndex = 0;

//   // ============================================================
//   // DAYS
//   // ============================================================

//   final List<String> daysOfWeek = [
//     'Mon',
//     'Tue',
//     'Wed',
//     'Thu',
//     'Fri',
//     'Sat',
//     'Sun',
//   ];

//   // ============================================================
//   // TIME SLOTS
//   // ============================================================

//   final List<String> timeSlots = [
//     '8:00-9:00 am',
//     '9:00-10:00 am',
//     '10:00-11:00 am',
//     '11:00-12:00 pm',
//     '12:00-1:00 pm',
//     '1:00-2:00 pm',
//     '2:00-3:00 pm',
//     '3:00-4:00 pm',
//     '4:00-5:00 pm',
//     '5:00-6:00 pm',
//     '6:00-7:00 pm',
//     '7:00-8:00 pm',
//     '8:00-9:00 pm',
//     '9:00-10:00 pm',
//   ];

//   // ============================================================
//   // INIT
//   // ============================================================

//   @override
//   void initState() {
//     super.initState();
//     fetchChildSchedule();
//   }

//   // ============================================================
//   // GET STUDENT ID
//   // ============================================================

//   int? _getStudentId() {
//     final possibleIds = [
//       widget.child['studentId'],
//       widget.child['student_id'],
//       widget.child['id'],
//       widget.child['Id'],
//       widget.child['StudentId'],
//       widget.child['StudentID'],
//     ];

//     for (final value in possibleIds) {
//       if (value == null) continue;

//       if (value is int && value > 0) {
//         return value;
//       }

//       final parsed = int.tryParse(value.toString());

//       if (parsed != null && parsed > 0) {
//         return parsed;
//       }
//     }

//     return null;
//   }

//   // ============================================================
//   // NORMALIZE DAY
//   // ============================================================

//   String _normalizeDay(dynamic value) {
//     if (value == null) return '';

//     return value
//         .toString()
//         .trim()
//         .toLowerCase()
//         .replaceAll('.', '')
//         .replaceAll(' ', '');
//   }

//   // ============================================================
//   // NORMALIZE TIME
//   // ============================================================

//   String _normalizeTime(dynamic value) {
//     if (value == null) return '';

//     String result = value.toString().trim().toLowerCase();

//     result = result.replaceAll(RegExp(r'\s+'), '');

//     result = result
//         .replaceAll('–', '-')
//         .replaceAll('—', '-')
//         .replaceAll('−', '-');

//     return result;
//   }

//   // ============================================================
//   // FETCH CHILD SCHEDULE
//   // ============================================================

//   Future<void> fetchChildSchedule() async {
//     if (!mounted) return;

//     setState(() {
//       isLoading = true;
//     });

//     try {
//       final int? studentId = _getStudentId();

//       debugPrint('========================================');
//       debugPrint('PARENT CHILD SCHEDULE');
//       debugPrint('Child Map: ${widget.child}');
//       debugPrint('Student ID: $studentId');
//       debugPrint('========================================');

//       if (studentId == null || studentId <= 0) {
//         if (!mounted) return;

//         setState(() {
//           scheduleList = [];
//           isLoading = false;
//         });

//         _showSnackBar(
//           'Unable to find student ID for this child.',
//         );

//         return;
//       }

//       final response = await ApiClient.get(
//         '/api/Parent/child-schedule/$studentId',
//       );

//       debugPrint(
//         'Schedule API Status: ${response.statusCode}',
//       );

//       debugPrint(
//         'Schedule API Response: ${response.body}',
//       );

//       if (response.statusCode == 200) {
//         final decoded = json.decode(response.body);

//         List<dynamic> schedules = [];

//         // API directly returns: [ {...}, {...} ]
//         if (decoded is List) {
//           schedules = decoded;
//         }

//         // API returns: { "data": [...] }
//         else if (decoded is Map<String, dynamic>) {
//           final possibleData = [
//             decoded['data'],
//             decoded['schedule'],
//             decoded['schedules'],
//           ];

//           for (final value in possibleData) {
//             if (value is List) {
//               schedules = value;
//               break;
//             }
//           }
//         }

//         debugPrint(
//           'Schedules received: ${schedules.length}',
//         );

//         for (final item in schedules) {
//           if (item is Map) {
//             debugPrint(
//               'Schedule => day: ${item['day']}, time: ${item['time']}',
//             );
//           }
//         }

//         if (!mounted) return;

//         setState(() {
//           scheduleList = schedules;
//           isLoading = false;
//         });
//       } else {
//         String errorMessage = 'Failed to load schedule.';

//         if (response.body.isNotEmpty) {
//           try {
//             final decoded = json.decode(response.body);

//             if (decoded is Map<String, dynamic>) {
//               errorMessage =
//                   decoded['message']?.toString() ??
//                   decoded['error']?.toString() ??
//                   errorMessage;
//             } else {
//               errorMessage = response.body;
//             }
//           } catch (_) {
//             errorMessage = response.body;
//           }
//         }

//         if (!mounted) return;

//         setState(() {
//           scheduleList = [];
//           isLoading = false;
//         });

//         _showSnackBar(errorMessage);
//       }
//     } catch (e, stackTrace) {
//       debugPrint('Schedule Error: $e');
//       debugPrint('$stackTrace');

//       if (!mounted) return;

//       setState(() {
//         scheduleList = [];
//         isLoading = false;
//       });

//       _showSnackBar(
//         'An error occurred while loading schedule.',
//       );
//     }
//   }

//   // ============================================================
//   // CHECK ACTIVE CLASS
//   // ============================================================

//   bool _isClassActive(
//     String day,
//     String time,
//   ) {
//     final String requiredDay = _normalizeDay(day);

//     final String requiredTime = _normalizeTime(time);

//     for (final item in scheduleList) {
//       if (item is! Map) continue;

//       final String itemDay = _normalizeDay(
//         item['day'] ?? item['Day'],
//       );

//       final String itemTime = _normalizeTime(
//         item['time'] ?? item['Time'],
//       );

//       if (itemDay == requiredDay &&
//           itemTime == requiredTime) {
//         return true;
//       }
//     }

//     return false;
//   }

//   // ============================================================
//   // TOTAL CLASSES
//   // ============================================================

//   int _getTotalClasses() {
//     return scheduleList.length;
//   }

//   // ============================================================
//   // GET DAYS WITH CLASSES
//   // ============================================================

//   int _getActiveDays() {
//     final Set<String> activeDays = {};

//     for (final item in scheduleList) {
//       if (item is! Map) continue;

//       final day = _normalizeDay(
//         item['day'] ?? item['Day'],
//       );

//       if (day.isNotEmpty) {
//         activeDays.add(day);
//       }
//     }

//     return activeDays.length;
//   }

//   // ============================================================
//   // SNACKBAR
//   // ============================================================

//   void _showSnackBar(String message) {
//     if (!mounted) return;

//     ScaffoldMessenger.of(context).showSnackBar(
//       SnackBar(
//         content: Text(message),
//         behavior: SnackBarBehavior.floating,
//         shape: RoundedRectangleBorder(
//           borderRadius: BorderRadius.circular(12),
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // BOTTOM NAVIGATION
//   // ============================================================

//   void _onItemTapped(int index) {
//     if (_currentIndex == index) return;

//     setState(() {
//       _currentIndex = index;
//     });

//     switch (index) {
//       case 0:
//         // Current screen
//         break;

//       case 1:
//         Navigator.push(
//           context,
//           MaterialPageRoute(
//             builder: (context) => ParentChildProfile(
//               child: widget.child,
//             ),
//           ),
//         );
//         break;

//       case 2:
//         final studentId = _getStudentId() ?? 0;

//         Navigator.push(
//           context,
//           MaterialPageRoute(
//             builder: (context) => ParentChildCourses(
//               studentId: studentId,
//             ),
//           ),
//         );
//         break;

//       case 3:
//         Navigator.push(
//           context,
//           MaterialPageRoute(
//             builder: (context) => ParentChildTutor(
//               child: widget.child,
//             ),
//           ),
//         );
//         break;

//       case 4:
//         Navigator.push(
//           context,
//           MaterialPageRoute(
//             builder: (context) => const ParentChildFee(),
//           ),
//         );
//         break;
//     }
//   }

//   // ============================================================
//   // PROFILE INFO ITEM (compact)
//   // ============================================================

//   Widget _profileInfo(
//     IconData icon,
//     String value,
//   ) {
//     return Container(
//       width: double.infinity,
//       padding: const EdgeInsets.symmetric(
//         horizontal: 10,
//         vertical: 6,
//       ),
//       decoration: BoxDecoration(
//         color: Colors.grey.shade50,
//         borderRadius: BorderRadius.circular(10),
//         border: Border.all(
//           color: Colors.grey.shade200,
//         ),
//       ),
//       child: Row(
//         children: [
//           Container(
//             width: 26,
//             height: 26,
//             decoration: BoxDecoration(
//               color: lightPrimaryColor,
//               borderRadius: BorderRadius.circular(8),
//             ),
//             child: Icon(
//               icon,
//               size: 14,
//               color: primaryColor,
//             ),
//           ),

//           const SizedBox(width: 9),

//           Expanded(
//             child: Text(
//               value,
//               maxLines: 1,
//               overflow: TextOverflow.ellipsis,
//               style: const TextStyle(
//                 fontSize: 12,
//                 fontWeight: FontWeight.w500,
//                 color: Colors.black87,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // STAT CARD (compact)
//   // ============================================================

//   Widget _statCard(
//     IconData icon,
//     String title,
//     String value,
//   ) {
//     return Expanded(
//       child: Container(
//         padding: const EdgeInsets.symmetric(
//           vertical: 8,
//           horizontal: 6,
//         ),
//         decoration: BoxDecoration(
//           color: Colors.white,
//           borderRadius: BorderRadius.circular(12),
//           border: Border.all(
//             color: Colors.grey.shade200,
//           ),
//         ),
//         child: Row(
//           mainAxisAlignment: MainAxisAlignment.center,
//           children: [
//             Container(
//               width: 28,
//               height: 28,
//               decoration: BoxDecoration(
//                 color: lightPrimaryColor,
//                 borderRadius: BorderRadius.circular(8),
//               ),
//               child: Icon(
//                 icon,
//                 color: primaryColor,
//                 size: 15,
//               ),
//             ),

//             const SizedBox(width: 7),

//             Flexible(
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 mainAxisSize: MainAxisSize.min,
//                 children: [
//                   Text(
//                     value,
//                     style: const TextStyle(
//                       fontSize: 15,
//                       fontWeight: FontWeight.bold,
//                       color: darkPrimaryColor,
//                     ),
//                   ),
//                   Text(
//                     title,
//                     maxLines: 1,
//                     overflow: TextOverflow.ellipsis,
//                     style: TextStyle(
//                       fontSize: 9,
//                       color: Colors.grey.shade600,
//                       fontWeight: FontWeight.w500,
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // LEGEND ITEM
//   // ============================================================

//   Widget _legend(
//     Color color,
//     String title,
//   ) {
//     return Row(
//       mainAxisSize: MainAxisSize.min,
//       children: [
//         Container(
//           width: 12,
//           height: 12,
//           decoration: BoxDecoration(
//             color: color,
//             borderRadius: BorderRadius.circular(3),
//           ),
//         ),

//         const SizedBox(width: 5),

//         Text(
//           title,
//           style: TextStyle(
//             fontSize: 10,
//             color: Colors.grey.shade700,
//             fontWeight: FontWeight.w500,
//           ),
//         ),
//       ],
//     );
//   }

//   // ============================================================
//   // TIMETABLE (fits the screen, no scrolling at all)
//   // ============================================================

//   Widget _buildTimetable() {
//     return LayoutBuilder(
//       builder: (context, constraints) {
//         const double timeWidth = 64;
//         final double dayWidth =
//             (constraints.maxWidth - timeWidth) / daysOfWeek.length;

//         return Column(
//           children: [
//             // DAY HEADER
//             SizedBox(
//               height: 22,
//               child: Row(
//                 children: [
//                   SizedBox(
//                     width: timeWidth,
//                     child: Text(
//                       'TIME',
//                       style: TextStyle(
//                         fontSize: 9,
//                         fontWeight: FontWeight.bold,
//                         color: Colors.grey.shade600,
//                       ),
//                     ),
//                   ),
//                   for (final day in daysOfWeek)
//                     SizedBox(
//                       width: dayWidth,
//                       child: Center(
//                         child: Text(
//                           day,
//                           maxLines: 1,
//                           style: const TextStyle(
//                             fontSize: 10,
//                             fontWeight: FontWeight.bold,
//                             color: Colors.black87,
//                           ),
//                         ),
//                       ),
//                     ),
//                 ],
//               ),
//             ),

//             Container(
//               height: 1,
//               color: Colors.grey.shade200,
//             ),

//             // TIME ROWS - each row shares the remaining height equally
//             Expanded(
//               child: Column(
//                 children: [
//                   for (final timeSlot in timeSlots)
//                     Expanded(
//                       child: Row(
//                         children: [
//                           SizedBox(
//                             width: timeWidth,
//                             child: FittedBox(
//                               fit: BoxFit.scaleDown,
//                               alignment: Alignment.centerLeft,
//                               child: Text(
//                                 timeSlot,
//                                 maxLines: 1,
//                                 style: TextStyle(
//                                   fontSize: 8.5,
//                                   color: Colors.grey.shade700,
//                                   fontWeight: FontWeight.w600,
//                                 ),
//                               ),
//                             ),
//                           ),

//                           for (final day in daysOfWeek)
//                             Builder(
//                               builder: (context) {
//                                 final active = _isClassActive(
//                                   day,
//                                   timeSlot,
//                                 );

//                                 return SizedBox(
//                                   width: dayWidth,
//                                   child: Padding(
//                                     padding:
//                                         const EdgeInsets.all(1.5),
//                                     child: Container(
//                                       decoration: BoxDecoration(
//                                         color: active
//                                             ? primaryColor
//                                             : const Color(
//                                                 0xFFF1F3F4,
//                                               ),
//                                         borderRadius:
//                                             BorderRadius.circular(
//                                           5,
//                                         ),
//                                       ),
//                                       child: active
//                                           ? const FittedBox(
//                                               fit: BoxFit.scaleDown,
//                                               child: Icon(
//                                                 Icons.check_rounded,
//                                                 color: Colors.white,
//                                                 size: 14,
//                                               ),
//                                             )
//                                           : null,
//                                     ),
//                                   ),
//                                 );
//                               },
//                             ),
//                         ],
//                       ),
//                     ),
//                 ],
//               ),
//             ),
//           ],
//         );
//       },
//     );
//   }

//   // ============================================================
//   // TIMETABLE CARD
//   // ============================================================

//   Widget _buildTimetableCard() {
//     return Container(
//       width: double.infinity,
//       padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(16),
//         border: Border.all(
//           color: Colors.grey.shade200,
//         ),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.04),
//             blurRadius: 12,
//             offset: const Offset(0, 5),
//           ),
//         ],
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           // HEADER
//           Row(
//             children: [
//               Container(
//                 width: 32,
//                 height: 32,
//                 decoration: BoxDecoration(
//                   color: lightPrimaryColor,
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//                 child: const Icon(
//                   Icons.calendar_month_rounded,
//                   color: primaryColor,
//                   size: 18,
//                 ),
//               ),

//               const SizedBox(width: 9),

//               const Expanded(
//                 child: Text(
//                   'Weekly Timetable',
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                   style: TextStyle(
//                     fontSize: 14,
//                     fontWeight: FontWeight.bold,
//                     color: Colors.black87,
//                   ),
//                 ),
//               ),

//               Container(
//                 padding: const EdgeInsets.symmetric(
//                   horizontal: 8,
//                   vertical: 4,
//                 ),
//                 decoration: BoxDecoration(
//                   color: lightPrimaryColor,
//                   borderRadius: BorderRadius.circular(20),
//                 ),
//                 child: Row(
//                   mainAxisSize: MainAxisSize.min,
//                   children: [
//                     Container(
//                       width: 6,
//                       height: 6,
//                       decoration: const BoxDecoration(
//                         color: primaryColor,
//                         shape: BoxShape.circle,
//                       ),
//                     ),
//                     const SizedBox(width: 4),
//                     const Text(
//                       'Active',
//                       style: TextStyle(
//                         color: darkPrimaryColor,
//                         fontSize: 9,
//                         fontWeight: FontWeight.bold,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ],
//           ),

//           const SizedBox(height: 8),

//           // BODY
//           Expanded(
//             child: isLoading
//                 ? const Center(
//                     child: CircularProgressIndicator(
//                       color: primaryColor,
//                     ),
//                   )
//                 : scheduleList.isEmpty
//                     ? _buildEmptySchedule()
//                     : _buildTimetable(),
//           ),

//           if (!isLoading && scheduleList.isNotEmpty) ...[
//             const SizedBox(height: 6),
//             Row(
//               mainAxisAlignment: MainAxisAlignment.center,
//               children: [
//                 _legend(primaryColor, 'Scheduled Class'),
//                 const SizedBox(width: 20),
//                 _legend(Colors.grey.shade300, 'Available'),
//               ],
//             ),
//           ],
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // EMPTY SCHEDULE
//   // ============================================================

//   Widget _buildEmptySchedule() {
//     return Center(
//       child: FittedBox(
//         fit: BoxFit.scaleDown,
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             Container(
//               width: 64,
//               height: 64,
//               decoration: BoxDecoration(
//                 color: Colors.grey.shade100,
//                 shape: BoxShape.circle,
//               ),
//               child: Icon(
//                 Icons.event_busy_outlined,
//                 size: 32,
//                 color: Colors.grey.shade500,
//               ),
//             ),

//             const SizedBox(height: 12),

//             const Text(
//               'No Schedule Found',
//               style: TextStyle(
//                 fontSize: 16,
//                 fontWeight: FontWeight.bold,
//                 color: Colors.black87,
//               ),
//             ),

//             const SizedBox(height: 5),

//             Text(
//               'No classes are currently scheduled for this student.',
//               textAlign: TextAlign.center,
//               style: TextStyle(
//                 fontSize: 12,
//                 color: Colors.grey.shade600,
//               ),
//             ),

//             const SizedBox(height: 14),

//             OutlinedButton.icon(
//               onPressed: fetchChildSchedule,
//               icon: const Icon(
//                 Icons.refresh,
//                 size: 17,
//               ),
//               label: const Text('Refresh Schedule'),
//               style: OutlinedButton.styleFrom(
//                 foregroundColor: primaryColor,
//                 side: const BorderSide(
//                   color: primaryColor,
//                 ),
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // BUILD
//   // ============================================================

//   @override
//   Widget build(BuildContext context) {
//     // ==========================================================
//     // STUDENT DATA
//     // ==========================================================

//     final studentName =
//         widget.child['fullName'] ??
//         widget.child['full_name'] ??
//         widget.child['name'] ??
//         'Unknown Student';

//     final studentEmail =
//         widget.child['email'] ??
//         'Email not available';

//     final studentPhone =
//         widget.child['phone'] ??
//         widget.child['phoneNumber'] ??
//         'Phone not available';

//     return Scaffold(
//       backgroundColor: const Color(0xFFF5F7F8),

//       // ========================================================
//       // APP BAR
//       // ========================================================

//       appBar: AppBar(
//         backgroundColor: Colors.white,
//         elevation: 0,
//         scrolledUnderElevation: 0,

//         leading: IconButton(
//           icon: const Icon(
//             Icons.arrow_back_ios_new,
//             color: Colors.black87,
//             size: 20,
//           ),
//           onPressed: () {
//             Navigator.of(context).pop();
//           },
//         ),

//         title: Row(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             Image.asset(
//               'assets/images/logo.png',
//               height: 38,
//               width: 38,
//               fit: BoxFit.contain,
//               errorBuilder: (
//                 context,
//                 error,
//                 stackTrace,
//               ) {
//                 return Container(
//                   height: 38,
//                   width: 38,
//                   decoration: BoxDecoration(
//                     color: lightPrimaryColor,
//                     borderRadius: BorderRadius.circular(10),
//                   ),
//                   child: const Icon(
//                     Icons.school,
//                     color: primaryColor,
//                     size: 22,
//                   ),
//                 );
//               },
//             ),

//             const SizedBox(width: 9),

//             const Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               mainAxisSize: MainAxisSize.min,
//               children: [
//                 Text(
//                   'House of Tutor',
//                   style: TextStyle(
//                     color: Colors.black87,
//                     fontSize: 15,
//                     fontWeight: FontWeight.bold,
//                   ),
//                 ),

//                 SizedBox(height: 1),

//                 Text(
//                   'Child Details',
//                   style: TextStyle(
//                     color: primaryColor,
//                     fontSize: 10,
//                     fontWeight: FontWeight.w600,
//                   ),
//                 ),
//               ],
//             ),
//           ],
//         ),

//         centerTitle: true,

//         actions: [
//           IconButton(
//             tooltip: 'Refresh Schedule',
//             icon: const Icon(
//               Icons.refresh_rounded,
//               color: primaryColor,
//             ),
//             onPressed: isLoading ? null : fetchChildSchedule,
//           ),
//         ],
//       ),

//       // ========================================================
//       // BODY - NO SCROLLING
//       // ========================================================

//       body: SafeArea(
//         child: Padding(
//           padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
//           child: Column(
//             children: [
//               // ==================================================
//               // CHILD PROFILE CARD (no logo circle)
//               // ==================================================

//               Container(
//                 width: double.infinity,
//                 padding: const EdgeInsets.all(12),
//                 decoration: BoxDecoration(
//                   color: Colors.white,
//                   borderRadius: BorderRadius.circular(16),
//                   border: Border.all(
//                     color: Colors.grey.shade200,
//                   ),
//                   boxShadow: [
//                     BoxShadow(
//                       color: Colors.black.withOpacity(0.04),
//                       blurRadius: 12,
//                       offset: const Offset(0, 5),
//                     ),
//                   ],
//                 ),
//                 child: Column(
//                   children: [
//                     Row(
//                       mainAxisAlignment: MainAxisAlignment.center,
//                       children: [
//                         Flexible(
//                           child: Text(
//                             studentName.toString(),
//                             maxLines: 1,
//                             overflow: TextOverflow.ellipsis,
//                             textAlign: TextAlign.center,
//                             style: const TextStyle(
//                               fontSize: 18,
//                               fontWeight: FontWeight.bold,
//                               color: Colors.black87,
//                             ),
//                           ),
//                         ),

//                         const SizedBox(width: 8),

//                         Container(
//                           padding: const EdgeInsets.symmetric(
//                             horizontal: 10,
//                             vertical: 4,
//                           ),
//                           decoration: BoxDecoration(
//                             color: lightPrimaryColor,
//                             borderRadius: BorderRadius.circular(20),
//                           ),
//                           child: const Text(
//                             'Student',
//                             style: TextStyle(
//                               color: darkPrimaryColor,
//                               fontSize: 10,
//                               fontWeight: FontWeight.bold,
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),

//                     const SizedBox(height: 10),

//                     _profileInfo(
//                       Icons.email_outlined,
//                       studentEmail.toString(),
//                     ),

//                     const SizedBox(height: 6),

//                     _profileInfo(
//                       Icons.phone_outlined,
//                       studentPhone.toString(),
//                     ),
//                   ],
//                 ),
//               ),

//               const SizedBox(height: 10),

//               // ==================================================
//               // SCHEDULE SUMMARY
//               // ==================================================

//               Row(
//                 children: [
//                   _statCard(
//                     Icons.event_available,
//                     'Classes',
//                     isLoading ? '-' : _getTotalClasses().toString(),
//                   ),

//                   const SizedBox(width: 8),

//                   _statCard(
//                     Icons.calendar_month,
//                     'Active Days',
//                     isLoading ? '-' : _getActiveDays().toString(),
//                   ),

//                   const SizedBox(width: 8),

//                   _statCard(
//                     Icons.access_time,
//                     'Time Slots',
//                     isLoading ? '-' : scheduleList.length.toString(),
//                   ),
//                 ],
//               ),

//               const SizedBox(height: 10),

//               // ==================================================
//               // WEEKLY TIMETABLE (takes all remaining height)
//               // ==================================================

//               Expanded(
//                 child: _buildTimetableCard(),
//               ),
//             ],
//           ),
//         ),
//       ),

//       // ==========================================================
//       // BOTTOM NAVIGATION
//       // ==========================================================

//       bottomNavigationBar: BottomNavigationBar(
//         currentIndex: _currentIndex,
//         onTap: _onItemTapped,
//         type: BottomNavigationBarType.fixed,
//         backgroundColor: Colors.white,
//         elevation: 12,
//         selectedItemColor: primaryColor,
//         unselectedItemColor: Colors.grey.shade500,
//         selectedFontSize: 10,
//         unselectedFontSize: 10,
//         selectedLabelStyle: const TextStyle(
//           fontWeight: FontWeight.bold,
//         ),
//         items: const [
//           BottomNavigationBarItem(
//             icon: Icon(Icons.calendar_today_outlined),
//             activeIcon: Icon(Icons.calendar_today),
//             label: 'Schedule',
//           ),
//           BottomNavigationBarItem(
//             icon: Icon(Icons.person_outline),
//             activeIcon: Icon(Icons.person),
//             label: 'Profile',
//           ),
//           BottomNavigationBarItem(
//             icon: Icon(Icons.menu_book_outlined),
//             activeIcon: Icon(Icons.menu_book),
//             label: 'Courses',
//           ),
//           BottomNavigationBarItem(
//             icon: Icon(Icons.school_outlined),
//             activeIcon: Icon(Icons.school),
//             label: 'Tutors',
//           ),
//           BottomNavigationBarItem(
//             icon: Icon(Icons.payment_outlined),
//             activeIcon: Icon(Icons.payment),
//             label: 'Fee',
//           ),
//         ],
//       ),
//     );
//   }
// }
