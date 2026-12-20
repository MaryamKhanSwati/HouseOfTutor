
import 'dart:convert';

import 'package:flutter/material.dart';
import 'services/api_client.dart';

class StudentTodayClasses extends StatefulWidget {
  const StudentTodayClasses({super.key});

  @override
  State<StudentTodayClasses> createState() => _StudentTodayClassesState();
}

class _StudentTodayClassesState extends State<StudentTodayClasses> {
  // =========================================================
  // COLORS
  // =========================================================

  static const Color primaryColor = Color(0xFF1E8E7E);
  static const Color darkColor = Color(0xFF173B38);
  static const Color backgroundColor = Color(0xFFF4F7F9);
  static const Color textColor = Color(0xFF253238);
  static const Color mutedColor = Color(0xFF78868B);
  static const Color borderColor = Color(0xFFE7EDEF);

  // =========================================================
  // STATE VARIABLES
  // =========================================================

  bool loading = false;

  // Stores today's classes received from backend.
  List<TodayClass> classes = [];

  @override
  void initState() {
    super.initState();

    // Automatically fetch today's classes when screen opens.
    fetchTodayClasses();
  }

  // =========================================================
  // GET TODAY CLASSES API
  // GET /api/Student/today-classes
  // =========================================================

  Future<void> fetchTodayClasses() async {
    try {
      if (mounted) {
        setState(() {
          loading = true;
        });
      }

      // GET API CALL
      final response = await ApiClient.get(
        "/api/Student/today-classes",
      );

      debugPrint("TODAY CLASSES STATUS: ${response.statusCode}");
      debugPrint("TODAY CLASSES RESPONSE: ${response.body}");

      if (response.statusCode == 200) {
        final decoded = jsonDecode(
          utf8.decode(response.bodyBytes),
        );

        final List list = decoded["data"] ?? [];

        final List<TodayClass> result = list
            .map((e) => TodayClass.fromJson(e))
            .toList();

        if (mounted) {
          setState(() {
            classes = result;
          });
        }
      } else {
        if (mounted) {
          _showMessage(
            ApiClient.messageFromBody(response.body) ??
                "Unable to load classes.",
            isError: true,
          );
        }
      }
    } catch (e) {
      debugPrint("FETCH TODAY CLASSES ERROR: $e");

      if (mounted) {
        _showMessage("Error loading classes: $e", isError: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  // =========================================================
  // RESCHEDULE DIALOG
  // =========================================================

  Future<void> openRescheduleDialog(TodayClass item) async {
    await _openScheduleDialog(
      item: item,
      title: "Re-Schedule Class",
      subtitle: "Choose a new date and time for your class.",
      buttonText: "Send Request",
      isReschedule: true,
      accentColor: const Color(0xFFD97706),
    );
  }

  // =========================================================
  // PRE-SCHEDULE DIALOG
  // =========================================================

  Future<void> openPreScheduleDialog(TodayClass item) async {
    await _openScheduleDialog(
      item: item,
      title: "Pre-Schedule Class",
      subtitle: "Request to attend this class earlier.",
      buttonText: "Send Request",
      isReschedule: false,
      accentColor: primaryColor,
    );
  }

  // =========================================================
  // COMMON SCHEDULE DIALOG
  // Used by both Reschedule and Pre-Schedule.
  // =========================================================

  Future<void> _openScheduleDialog({
    required TodayClass item,
    required String title,
    required String subtitle,
    required String buttonText,
    required bool isReschedule,
    required Color accentColor,
  }) async {
    DateTime? selectedDate;

    final dayController = TextEditingController();
    final timeController = TextEditingController();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              backgroundColor: Colors.white,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 24,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // DIALOG HEADER
                      Row(
                        children: [
                          Container(
                            height: 48,
                            width: 48,
                            decoration: BoxDecoration(
                              color: accentColor.withOpacity(0.10),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              Icons.event_repeat_rounded,
                              color: accentColor,
                              size: 25,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: textColor,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  subtitle,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: mutedColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 20),

                      // SELECTED COURSE INFORMATION
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: backgroundColor,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.courseName,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              "Tutor: ${item.tutorName}",
                              style: const TextStyle(
                                fontSize: 12,
                                color: mutedColor,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      const Text(
                        "SELECT NEW DATE",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: mutedColor,
                        ),
                      ),

                      const SizedBox(height: 9),

                      // SELECT DATE BUTTON
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final DateTime now = DateTime.now();

                            final DateTime? picked = await showDatePicker(
                              context: dialogContext,
                              initialDate: selectedDate ?? now,
                              firstDate: now,
                              lastDate: DateTime(2035),
                              builder: (context, child) {
                                return Theme(
                                  data: Theme.of(context).copyWith(
                                    colorScheme: const ColorScheme.light(
                                      primary: primaryColor,
                                      onPrimary: Colors.white,
                                      surface: Colors.white,
                                      onSurface: textColor,
                                    ),
                                  ),
                                  child: child!,
                                );
                              },
                            );

                            if (picked != null) {
                              selectedDate = picked;

                              dayController.text = _dayName(picked.weekday);

                              setDialogState(() {});
                            }
                          },
                          icon: const Icon(
                            Icons.calendar_month_rounded,
                            size: 19,
                          ),
                          label: Text(
                            selectedDate == null
                                ? "Choose Date"
                                : _formatDate(selectedDate!),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: primaryColor,
                            side: const BorderSide(
                              color: borderColor,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      const Text(
                        "SELECT NEW TIME",
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: mutedColor,
                        ),
                      ),

                      const SizedBox(height: 9),

                      // SELECT TIME BUTTON
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final TimeOfDay? pickedTime =
                                await showTimePicker(
                              context: dialogContext,
                              initialTime: TimeOfDay.now(),
                            );

                            if (pickedTime != null) {
                              timeController.text =
                                  pickedTime.format(context);

                              setDialogState(() {});
                            }
                          },
                          icon: const Icon(
                            Icons.access_time_rounded,
                            size: 19,
                          ),
                          label: Text(
                            timeController.text.isEmpty
                                ? "Choose Time"
                                : timeController.text,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: primaryColor,
                            side: const BorderSide(
                              color: borderColor,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // SELECTED DATE AND DAY
                      if (selectedDate != null)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F5F2),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.check_circle_rounded,
                                color: primaryColor,
                                size: 19,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  "${_formatDate(selectedDate!)}  •  ${dayController.text}",
                                  style: const TextStyle(
                                    color: darkColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      const SizedBox(height: 22),

                      // DIALOG ACTION BUTTONS
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                Navigator.pop(dialogContext);
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: mutedColor,
                                minimumSize: const Size(0, 48),
                                side: const BorderSide(
                                  color: borderColor,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text("Cancel"),
                            ),
                          ),

                          const SizedBox(width: 12),

                          Expanded(
                            flex: 2,
                            child: ElevatedButton(
                              onPressed: () async {
                                // Validate date and time.
                                if (selectedDate == null ||
                                    timeController.text.isEmpty) {
                                  _showMessage(
                                    "Please select date and time.",
                                    isError: true,
                                  );
                                  return;
                                }

                                // Close dialog only after API call finishes.
                                bool success = false;

                                if (isReschedule) {
                                  success = await createReschedule(
                                    parentRequestId: item.requestId,
                                    newDate: selectedDate!,
                                    day: dayController.text,
                                    time: timeController.text,
                                  );
                                } else {
                                  success = await createPreSchedule(
                                    parentRequestId: item.requestId,
                                    newDate: selectedDate!,
                                    day: dayController.text,
                                    time: timeController.text,
                                  );
                                }

                                if (success && mounted) {
                                  Navigator.pop(dialogContext);
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: accentColor,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(
                                buttonText,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    // Dispose controllers after dialog is closed.
    dayController.dispose();
    timeController.dispose();
  }

  // =========================================================
  // CREATE RESCHEDULE API
  // POST /api/Student/create-reschedule
  // =========================================================

  Future<bool> createReschedule({
    required int parentRequestId,
    required DateTime newDate,
    required String day,
    required String time,
  }) async {
    try {
      // POST API CALL
      final response = await ApiClient.post(
        "/api/Student/create-reschedule",
        {
          "parentRequestId": parentRequestId,
          "newClassDate": newDate.toIso8601String(),
          "day": day,
          "time": time,
        },
      );

      debugPrint("RESCHEDULE STATUS: ${response.statusCode}");
      debugPrint("RESCHEDULE RESPONSE: ${response.body}");

      if (response.statusCode == 200) {
        if (mounted) {
          _showMessage(
            "Reschedule request sent successfully.",
            isError: false,
          );

          // Refresh today's classes.
          await fetchTodayClasses();
        }

        return true;
      } else {
        if (mounted) {
          _showMessage(
            ApiClient.messageFromBody(response.body) ??
                "Failed to send reschedule request.",
            isError: true,
          );
        }

        return false;
      }
    } catch (e) {
      debugPrint("RESCHEDULE ERROR: $e");

      if (mounted) {
        _showMessage("$e", isError: true);
      }

      return false;
    }
  }

  // =========================================================
  // CREATE PRE-SCHEDULE API
  // POST /api/Student/create-preschedule
  // =========================================================

  Future<bool> createPreSchedule({
    required int parentRequestId,
    required DateTime newDate,
    required String day,
    required String time,
  }) async {
    try {
      // POST API CALL
      final response = await ApiClient.post(
        "/api/Student/create-preschedule",
        {
          "parentRequestId": parentRequestId,
          "newClassDate": newDate.toIso8601String(),
          "day": day,
          "time": time,
        },
      );

      debugPrint("PRE-SCHEDULE STATUS: ${response.statusCode}");
      debugPrint("PRE-SCHEDULE RESPONSE: ${response.body}");

      if (response.statusCode == 200) {
        if (mounted) {
          _showMessage(
            "Pre-schedule request sent successfully.",
            isError: false,
          );

          // Refresh today's classes.
          await fetchTodayClasses();
        }

        return true;
      } else {
        if (mounted) {
          _showMessage(
            ApiClient.messageFromBody(response.body) ??
                "Failed to send pre-schedule request.",
            isError: true,
          );
        }

        return false;
      }
    } catch (e) {
      debugPrint("PRE-SCHEDULE ERROR: $e");

      if (mounted) {
        _showMessage("$e", isError: true);
      }

      return false;
    }
  }

  // =========================================================
  // DAY NAME
  // =========================================================

  String _dayName(int weekday) {
    switch (weekday) {
      case 1:
        return "Monday";
      case 2:
        return "Tuesday";
      case 3:
        return "Wednesday";
      case 4:
        return "Thursday";
      case 5:
        return "Friday";
      case 6:
        return "Saturday";
      default:
        return "Sunday";
    }
  }

  // =========================================================
  // DATE FORMAT
  // =========================================================

  String _formatDate(DateTime date) {
    return "${date.day.toString().padLeft(2, '0')}/"
        "${date.month.toString().padLeft(2, '0')}/"
        "${date.year}";
  }

  // =========================================================
  // SNACKBAR MESSAGE
  // =========================================================

  void _showMessage(
    String message, {
    required bool isError,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
              isError ? const Color(0xFFD94B4B) : primaryColor,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(14),
        ),
      );
  }

  // =========================================================
  // INFORMATION ROW
  // =========================================================

  Widget _infoRow({
    required IconData icon,
    required String label,
    required String value,
    Color iconColor = primaryColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        children: [
          Container(
            height: 35,
            width: 35,
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.09),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon,
              color: iconColor,
              size: 18,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: mutedColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value.isEmpty ? "Not available" : value,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // CLASS CARD
  // =========================================================

  Widget _buildClassCard(TodayClass item) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: borderColor),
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
          // CARD HEADER
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Color(0xFFF0F8F6),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(19),
              ),
            ),
            child: Row(
              children: [
                Container(
                  height: 45,
                  width: 45,
                  decoration: BoxDecoration(
                    color: primaryColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.menu_book_rounded,
                    color: primaryColor,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.courseName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: darkColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Today's scheduled class",
                        style: TextStyle(
                          fontSize: 11,
                          color: mutedColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _buildStatusBadge(item.status),
              ],
            ),
          ),

          // CARD DETAILS
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 17, 16, 5),
            child: Column(
              children: [
                _infoRow(
                  icon: Icons.person_outline_rounded,
                  label: "TUTOR",
                  value: item.tutorName,
                ),
                _infoRow(
                  icon: Icons.calendar_month_rounded,
                  label: "CLASS DATE",
                  value: item.classDate,
                  iconColor: const Color(0xFF3B82F6),
                ),
                _infoRow(
                  icon: Icons.today_rounded,
                  label: "DAY",
                  value: item.day,
                  iconColor: const Color(0xFFD97706),
                ),
                _infoRow(
                  icon: Icons.access_time_rounded,
                  label: "CLASS TIME",
                  value: item.time,
                  iconColor: const Color(0xFF7C3AED),
                ),
              ],
            ),
          ),

          // DIVIDER
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Divider(
              height: 1,
              color: borderColor,
            ),
          ),

          // ACTION BUTTONS
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 45,
                    child: ElevatedButton.icon(
                      // Button calls openRescheduleDialog().
                      onPressed: () => openRescheduleDialog(item),
                      icon: const Icon(
                        Icons.edit_calendar_rounded,
                        size: 17,
                      ),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text("Re-Schedule"),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFF4E5),
                        foregroundColor: const Color(0xFFB96B0C),
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 45,
                    child: ElevatedButton.icon(
                      // Button calls openPreScheduleDialog().
                      onPressed: () => openPreScheduleDialog(item),
                      icon: const Icon(
                        Icons.event_available_rounded,
                        size: 17,
                      ),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text("Pre-Schedule"),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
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

  // =========================================================
  // STATUS BADGE
  // =========================================================

  Widget _buildStatusBadge(String status) {
    final String cleanStatus =
        status.isEmpty ? "Scheduled" : status;

    final bool isAccepted =
        cleanStatus.toLowerCase().contains("accept") ||
        cleanStatus.toLowerCase().contains("confirm");

    final Color color = isAccepted
        ? primaryColor
        : const Color(0xFFD97706);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isAccepted
                ? Icons.check_circle_rounded
                : Icons.schedule_rounded,
            color: color,
            size: 12,
          ),
          const SizedBox(width: 4),
          Text(
            cleanStatus,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // EMPTY STATE
  // =========================================================

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 95,
              width: 95,
              decoration: BoxDecoration(
                color: primaryColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Icon(
                Icons.event_busy_rounded,
                size: 45,
                color: primaryColor,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              "No Classes Today",
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: textColor,
              ),
            ),
            const SizedBox(height: 7),
            const Text(
              "You don't have any scheduled classes for today.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                color: mutedColor,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: fetchTodayClasses,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text("Refresh"),
              style: OutlinedButton.styleFrom(
                foregroundColor: primaryColor,
                side: const BorderSide(color: primaryColor),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================
  // BUILD SCREEN
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,

      // =====================================================
      // APP BAR WITH BACK ARROW
      // Three-line drawer icon is removed.
      // =====================================================

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.white,
        centerTitle: true,

        // BACK ARROW BUTTON
        leading: IconButton(
          tooltip: "Go Back",
          icon: Container(
            height: 38,
            width: 38,
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: textColor,
              size: 17,
            ),
          ),
          onPressed: () {
            // Return to previous screen.
            Navigator.maybePop(context);
          },
        ),

        title: const Text(
          "Today's Classes",
          style: TextStyle(
            color: darkColor,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),

        actions: [
          // REFRESH BUTTON
          IconButton(
            tooltip: "Refresh Classes",
            onPressed: loading ? null : fetchTodayClasses,
            icon: const Icon(
              Icons.refresh_rounded,
              color: primaryColor,
            ),
          ),
          const SizedBox(width: 5),
        ],
      ),

      // =====================================================
      // BODY
      // =====================================================

      body: SafeArea(
        child: loading
            ? const Center(
                child: CircularProgressIndicator(
                  color: primaryColor,
                ),
              )
            : RefreshIndicator(
                color: primaryColor,

                // Pull down to refresh today's classes.
                onRefresh: fetchTodayClasses,

                child: classes.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(
                            height:
                                MediaQuery.of(context).size.height * 0.72,
                            child: _buildEmptyState(),
                          ),
                        ],
                      )
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(
                          16,
                          20,
                          16,
                          25,
                        ),
                        children: [
                          // PAGE HEADING
                          const Text(
                            "Your Schedule",
                            style: TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                              color: textColor,
                            ),
                          ),

                          const SizedBox(height: 5),

                          const Text(
                            "Manage your classes and update their schedule.",
                            style: TextStyle(
                              fontSize: 12.5,
                              color: mutedColor,
                            ),
                          ),

                          const SizedBox(height: 18),

                          // SUMMARY CARD
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xFF173D45),
                                  Color(0xFF1E8E7E),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(17),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  height: 45,
                                  width: 45,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  child: const Icon(
                                    Icons.calendar_month_rounded,
                                    color: Colors.white,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 13),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        "Today's Schedule",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        "${classes.length} ${classes.length == 1 ? 'class' : 'classes'} scheduled",
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.8),
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  "${classes.length}",
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 27,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 22),

                          // SECTION HEADING
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  "Scheduled Classes",
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: textColor,
                                  ),
                                ),
                              ),
                              Text(
                                "${classes.length} found",
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: mutedColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 14),

                          // DISPLAY ALL CLASS CARDS
                          ...classes.map(_buildClassCard),
                        ],
                      ),
              ),
      ),
    );
  }
}

// =============================================================
// TODAY CLASS MODEL
// Converts backend JSON into Dart object.
// =============================================================

class TodayClass {
  final int requestId;
  final int tutorId;
  final String tutorName;
  final int courseId;
  final String courseName;
  final String classDate;
  final String day;
  final String time;
  final String requestType;
  final String status;
  final String requestDate;

  TodayClass({
    required this.requestId,
    required this.tutorId,
    required this.tutorName,
    required this.courseId,
    required this.courseName,
    required this.classDate,
    required this.day,
    required this.time,
    required this.requestType,
    required this.status,
    required this.requestDate,
  });

  factory TodayClass.fromJson(Map<String, dynamic> json) {
    return TodayClass(
      requestId: json["request_id"] ?? 0,
      tutorId: json["tutor_id"] ?? 0,
      tutorName: json["tutor_name"] ?? "",
      courseId: json["course_id"] ?? 0,
      courseName: json["course_name"] ?? "",
      classDate: json["class_date"]?.toString() ?? "",
      day: json["day"] ?? "",
      time: json["time"] ?? "",
      requestType: json["request_type"] ?? "",
      status: json["status"] ?? "",
      requestDate: json["request_date"]?.toString() ?? "",
    );
  }
}



























// import 'dart:convert';
// import 'package:flutter/material.dart';
// //import 'package:house_of_tutor/StudentDrawer.dart'; 
// import 'services/api_client.dart';

// class StudentTodayClasses extends StatefulWidget {
//   const StudentTodayClasses({super.key});

//   @override
//   State<StudentTodayClasses> createState() => _StudentTodayClassesState();
// }

// class _StudentTodayClassesState extends State<StudentTodayClasses> {
//   bool loading = false;
//   List<TodayClass> classes = [];

//   @override
//   void initState() {
//     super.initState();
//     fetchTodayClasses();
//   }

//   Future<void> fetchTodayClasses() async {
//     try {
//       if (mounted) {
//         setState(() {
//           loading = true;
//         });
//       }

//       final response = await ApiClient.get(
//         "/api/Student/today-classes",
//       );

//       if (response.statusCode == 200) {
//         final json = jsonDecode(utf8.decode(response.bodyBytes));
//         List list = json["data"] ?? [];

//         classes = list.map((e) => TodayClass.fromJson(e)).toList();

//         if (mounted) {
//           setState(() {});
//         }
//       } else {
//         if (mounted) {
//           ScaffoldMessenger.of(context).showSnackBar(
//             SnackBar(
//               content: Text(
//                 ApiClient.messageFromBody(response.body) ?? "Unable to load classes",
//               ),
//             ),
//           );
//         }
//       }
//     } catch (e) {
//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(
//             content: Text("Error : $e"),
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

//   //--------------------------------------------------------
//   // RESCHEDULE DIALOG
//   //--------------------------------------------------------
//   Future<void> openRescheduleDialog(TodayClass item) async {
//     DateTime? selectedDate;
//     final dayController = TextEditingController();
//     final timeController = TextEditingController();

//     await showDialog(
//       context: context,
//       builder: (dialogContext) {
//         return StatefulBuilder(
//           builder: (context, setDialogState) {
//             return AlertDialog(
//               title: const Text("Re-Schedule Class"),
//               content: SingleChildScrollView(
//                 child: Column(
//                   mainAxisSize: MainAxisSize.min,
//                   children: [
//                     Row(
//                       children: [
//                         Expanded(
//                           child: ElevatedButton.icon(
//                             icon: const Icon(Icons.calendar_month),
//                             onPressed: () async {
//                               DateTime? picked = await showDatePicker(
//                                 context: context,
//                                 initialDate: DateTime.now(),
//                                 firstDate: DateTime.now(),
//                                 lastDate: DateTime(2035),
//                               );

//                               if (picked != null) {
//                                 selectedDate = picked;
//                                 dayController.text = _dayName(picked.weekday);
//                                 setDialogState(() {});
//                               }
//                             },
//                             label: const Text("Select Date"),
//                           ),
//                         ),
//                         const SizedBox(width: 10),
//                         Expanded(
//                           child: ElevatedButton.icon(
//                             icon: const Icon(Icons.access_time),
//                             onPressed: () async {
//                               TimeOfDay? pickedTime = await showTimePicker(
//                                 context: context,
//                                 initialTime: TimeOfDay.now(),
//                               );

//                               if (pickedTime != null) {
//                                 if (mounted) {
//                                   timeController.text = pickedTime.format(context);
//                                 }
//                                 setDialogState(() {});
//                               }
//                             },
//                             label: const Text("Select Time"),
//                           ),
//                         ),
//                       ],
//                     ),
//                     if (selectedDate != null)
//                       Padding(
//                         padding: const EdgeInsets.only(top: 12, bottom: 12),
//                         child: Text(
//                           "Selected Date: ${selectedDate!.toString().split(" ")[0]}",
//                           style: const TextStyle(fontWeight: FontWeight.bold),
//                         ),
//                       ),
//                     const SizedBox(height: 10),
//                     TextField(
//                       controller: dayController,
//                       readOnly: true,
//                       decoration: const InputDecoration(
//                         labelText: "Day",
//                         border: OutlineInputBorder(),
//                       ),
//                     ),
//                     const SizedBox(height: 15),
//                     TextField(
//                       controller: timeController,
//                       readOnly: true,
//                       decoration: const InputDecoration(
//                         labelText: "Time",
//                         hintText: "Click 'Select Time' above",
//                         border: OutlineInputBorder(),
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//               actions: [
//                 TextButton(
//                   onPressed: () => Navigator.pop(dialogContext),
//                   child: const Text("Cancel"),
//                 ),
//                 ElevatedButton(
//                   onPressed: () async {
//                     if (selectedDate == null || timeController.text.isEmpty) {
//                       ScaffoldMessenger.of(context).showSnackBar(
//                         const SnackBar(content: Text("Fill all fields")),
//                       );
//                       return;
//                     }

//                     await createReschedule(
//                       parentRequestId: item.requestId,
//                       newDate: selectedDate!,
//                       day: dayController.text,
//                       time: timeController.text,
//                     );

//                     if (mounted) {
//                       Navigator.pop(dialogContext);
//                     }
//                   },
//                   child: const Text("Send"),
//                 ),
//               ],
//             );
//           },
//         );
//       },
//     );
//   }

//   //--------------------------------------------------------
//   // PRE SCHEDULE DIALOG
//   //--------------------------------------------------------
//   Future<void> openPreScheduleDialog(TodayClass item) async {
//     DateTime? selectedDate;
//     final dayController = TextEditingController();
//     final timeController = TextEditingController();

//     await showDialog(
//       context: context,
//       builder: (dialogContext) {
//         return StatefulBuilder(
//           builder: (context, setDialogState) {
//             return AlertDialog(
//               title: const Text("Pre-Schedule Class"),
//               content: SingleChildScrollView(
//                 child: Column(
//                   mainAxisSize: MainAxisSize.min,
//                   children: [
//                     Row(
//                       children: [
//                         Expanded(
//                           child: ElevatedButton.icon(
//                             icon: const Icon(Icons.calendar_month),
//                             onPressed: () async {
//                               DateTime? picked = await showDatePicker(
//                                 context: context,
//                                 initialDate: DateTime.now(),
//                                 firstDate: DateTime.now(),
//                                 lastDate: DateTime(2035),
//                               );

//                               if (picked != null) {
//                                 selectedDate = picked;
//                                 dayController.text = _dayName(picked.weekday);
//                                 setDialogState(() {});
//                               }
//                             },
//                             label: const Text("Select Date"),
//                           ),
//                         ),
//                         const SizedBox(width: 10),
//                         Expanded(
//                           child: ElevatedButton.icon(
//                             icon: const Icon(Icons.access_time),
//                             onPressed: () async {
//                               TimeOfDay? pickedTime = await showTimePicker(
//                                 context: context,
//                                 initialTime: TimeOfDay.now(),
//                               );

//                               if (pickedTime != null) {
//                                 if (mounted) {
//                                   timeController.text = pickedTime.format(context);
//                                 }
//                                 setDialogState(() {});
//                               }
//                             },
//                             label: const Text("Select Time"),
//                           ),
//                         ),
//                       ],
//                     ),
//                     if (selectedDate != null)
//                       Padding(
//                         padding: const EdgeInsets.only(top: 12, bottom: 12),
//                         child: Text(
//                           "Selected Date: ${selectedDate!.toString().split(" ")[0]}",
//                           style: const TextStyle(fontWeight: FontWeight.bold),
//                         ),
//                       ),
//                     const SizedBox(height: 10),
//                     TextField(
//                       controller: dayController,
//                       readOnly: true,
//                       decoration: const InputDecoration(
//                         labelText: "Day",
//                         border: OutlineInputBorder(),
//                       ),
//                     ),
//                     const SizedBox(height: 15),
//                     TextField(
//                       controller: timeController,
//                       readOnly: true,
//                       decoration: const InputDecoration(
//                         labelText: "Time",
//                         hintText: "Click 'Select Time' above",
//                         border: OutlineInputBorder(),
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//               actions: [
//                 TextButton(
//                   onPressed: () => Navigator.pop(dialogContext),
//                   child: const Text("Cancel"),
//                 ),
//                 ElevatedButton(
//                   onPressed: () async {
//                     if (selectedDate == null || timeController.text.isEmpty) {
//                       ScaffoldMessenger.of(context).showSnackBar(
//                         const SnackBar(content: Text("Fill all fields")),
//                       );
//                       return;
//                     }

//                     await createPreSchedule(
//                       parentRequestId: item.requestId,
//                       newDate: selectedDate!,
//                       day: dayController.text,
//                       time: timeController.text,
//                     );

//                     if (mounted) {
//                       Navigator.pop(dialogContext);
//                     }
//                   },
//                   child: const Text("Send"),
//                 ),
//               ],
//             );
//           },
//         );
//       },
//     );
//   }

//   Future<void> createReschedule({
//     required int parentRequestId,
//     required DateTime newDate,
//     required String day,
//     required String time,
//   }) async {
//     try {
//       final response = await ApiClient.post(
//         "/api/Student/create-reschedule",
//         {
//           "parentRequestId": parentRequestId,
//           "newClassDate": newDate.toIso8601String(),
//           "day": day,
//           "time": time,
//         },
//       );

//       if (response.statusCode == 200) {
//         if (mounted) {
//           ScaffoldMessenger.of(context).showSnackBar(
//             const SnackBar(content: Text("Reschedule request sent successfully")),
//           );
//           fetchTodayClasses();
//         }
//       } else {
//         if (mounted) {
//           ScaffoldMessenger.of(context).showSnackBar(
//             SnackBar(
//               content: Text(ApiClient.messageFromBody(response.body) ?? "Failed"),
//             ),
//           );
//         }
//       }
//     } catch (e) {
//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(content: Text("$e")),
//         );
//       }
//     }
//   }

//   Future<void> createPreSchedule({
//     required int parentRequestId,
//     required DateTime newDate,
//     required String day,
//     required String time,
//   }) async {
//     try {
//       final response = await ApiClient.post(
//         "/api/Student/create-preschedule",
//         {
//           "parentRequestId": parentRequestId,
//           "newClassDate": newDate.toIso8601String(),
//           "day": day,
//           "time": time,
//         },
//       );

//       if (response.statusCode == 200) {
//         if (mounted) {
//           ScaffoldMessenger.of(context).showSnackBar(
//             const SnackBar(content: Text("Pre-schedule request sent successfully")),
//           );
//           fetchTodayClasses();
//         }
//       } else {
//         if (mounted) {
//           ScaffoldMessenger.of(context).showSnackBar(
//             SnackBar(
//               content: Text(ApiClient.messageFromBody(response.body) ?? "Failed"),
//             ),
//           );
//         }
//       }
//     } catch (e) {
//       if (mounted) {
//         ScaffoldMessenger.of(context).showSnackBar(
//           SnackBar(content: Text("$e")),
//         );
//       }
//     }
//   }

//   String _dayName(int weekday) {
//     switch (weekday) {
//       case 1: return "Monday";
//       case 2: return "Tuesday";
//       case 3: return "Wednesday";
//       case 4: return "Thursday";
//       case 5: return "Friday";
//       case 6: return "Saturday";
//       default: return "Sunday";
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       appBar: AppBar(
//         title: const Text("Today's Classes"),
//         centerTitle: true,
//         backgroundColor: Colors.teal,
//         // --- FIXED: ADDED WORKABLE BACK ARROW BUTTON ---
//         leading: IconButton(
//           icon: const Icon(Icons.arrow_back, color: Colors.white),
//           onPressed: () {
//             Navigator.pop(context); // This safely takes the user back
//           },
//         ),
//       ),
//       //drawer: const StudentDrawer(), 
//       body: loading
//           ? const Center(child: CircularProgressIndicator())
//           : classes.isEmpty
//               ? const Center(child: Text("No classes today"))
//               : RefreshIndicator(
//                   onRefresh: fetchTodayClasses,
//                   child: ListView.builder(
//                     padding: const EdgeInsets.all(15),
//                     itemCount: classes.length,
//                     itemBuilder: (context, index) {
//                       final item = classes[index];
//                       return Card(
//                         margin: const EdgeInsets.only(bottom: 15),
//                         elevation: 4,
//                         shape: RoundedRectangleBorder(
//                           borderRadius: BorderRadius.circular(15),
//                         ),
//                         child: Padding(
//                           padding: const EdgeInsets.all(15),
//                           child: Column(
//                             crossAxisAlignment: CrossAxisAlignment.start,
//                             children: [
//                               Text(
//                                 item.courseName,
//                                 style: const TextStyle(
//                                   fontSize: 18,
//                                   fontWeight: FontWeight.bold,
//                                 ),
//                               ),
//                               const SizedBox(height: 10),
//                               Row(
//                                 children: [
//                                   const Icon(Icons.person, size: 18, color: Colors.teal),
//                                   const SizedBox(width: 8),
//                                   Expanded(child: Text(item.tutorName)),
//                                 ],
//                               ),
//                               const SizedBox(height: 8),
//                               Row(
//                                 children: [
//                                   const Icon(Icons.calendar_month, size: 18, color: Colors.blue),
//                                   const SizedBox(width: 8),
//                                   Text(item.classDate),
//                                 ],
//                               ),
//                               const SizedBox(height: 8),
//                               Row(
//                                 children: [
//                                   const Icon(Icons.today, size: 18, color: Colors.orange),
//                                   const SizedBox(width: 8),
//                                   Text(item.day),
//                                 ],
//                               ),
//                               const SizedBox(height: 8),
//                               Row(
//                                 children: [
//                                   const Icon(Icons.access_time, size: 18, color: Colors.red),
//                                   const SizedBox(width: 8),
//                                   Text(item.time),
//                                 ],
//                               ),
//                               const SizedBox(height: 8),
//                               Row(
//                                 children: [
//                                   const Icon(Icons.info, size: 18, color: Colors.grey),
//                                   const SizedBox(width: 8),
//                                   Text(item.status),
//                                 ],
//                               ),
//                               const SizedBox(height: 20),
//                               Row(
//                                 children: [
//                                   Expanded(
//                                     child: ElevatedButton(
//                                       style: ElevatedButton.styleFrom(
//                                         backgroundColor: Colors.orange,
//                                         foregroundColor: Colors.white,
//                                       ),
//                                       onPressed: () => openRescheduleDialog(item),
//                                       child: const Text("Re-Schedule"),
//                                     ),
//                                   ),
//                                   const SizedBox(width: 10),
//                                   Expanded(
//                                     child: ElevatedButton(
//                                       style: ElevatedButton.styleFrom(
//                                         backgroundColor: Colors.green,
//                                         foregroundColor: Colors.white,
//                                       ),
//                                       onPressed: () => openPreScheduleDialog(item),
//                                       child: const Text("Pre-Schedule"),
//                                     ),
//                                   ),
//                                 ],
//                               ),
//                             ],
//                           ),
//                         ),
//                       );
//                     },
//                   ),
//                 ),
//     );
//   }
// }

// class TodayClass {
//   final int requestId;
//   final int tutorId;
//   final String tutorName;
//   final int courseId;
//   final String courseName;
//   final String classDate;
//   final String day;
//   final String time;
//   final String requestType;
//   final String status;
//   final String requestDate;

//   TodayClass({
//     required this.requestId,
//     required this.tutorId,
//     required this.tutorName,
//     required this.courseId,
//     required this.courseName,
//     required this.classDate,
//     required this.day,
//     required this.time,
//     required this.requestType,
//     required this.status,
//     required this.requestDate,
//   });

//   factory TodayClass.fromJson(Map<String, dynamic> json) {
//     return TodayClass(
//       requestId: json["request_id"] ?? 0,
//       tutorId: json["tutor_id"] ?? 0,
//       tutorName: json["tutor_name"] ?? "",
//       courseId: json["course_id"] ?? 0,
//       courseName: json["course_name"] ?? "",
//       classDate: json["class_date"]?.toString() ?? "",
//       day: json["day"] ?? "",
//       time: json["time"] ?? "",
//       requestType: json["request_type"] ?? "",
//       status: json["status"] ?? "",
//       requestDate: json["request_date"]?.toString() ?? "",
//     );
//   }
// }