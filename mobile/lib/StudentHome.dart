import 'package:house_of_tutor/StudentProgressSection.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:house_of_tutor/FavouriteTutorWidgets.dart';
import 'package:house_of_tutor/StudentAddCourses.dart';
import 'package:house_of_tutor/StudentAddFriend.dart';
import 'package:house_of_tutor/StudentAllClasses.dart';
import 'package:house_of_tutor/StudentCourses.dart';
import 'package:house_of_tutor/StudentDrawer.dart';
import 'package:house_of_tutor/NotificationBell.dart';
import 'package:house_of_tutor/ChatBadgeButton.dart';
import 'package:house_of_tutor/services/api_client.dart';

class StudentHome extends StatefulWidget {
  const StudentHome({super.key});

  @override
  State<StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<StudentHome> {
  // ============================================================
  // THEME COLORS
  // ============================================================

  static const Color _teal = Color(0xFF0F766E);
  static const Color _tealLight = Color(0xFF14998E);
  static const Color _tealSoft = Color(0xFFE6F4F1);
  static const Color _bg = Color(0xFFF4F7F6);
  static const Color _ink = Color(0xFF16302B);
  static const Color _muted = Color(0xFF6B7F7A);
  static const Color _line = Color(0xFFE3ECEA);

  static const Color _freeFill = Color(0xFFE8F5EE);
  static const Color _freeBorder = Color(0xFFBFE3CF);
  static const Color _classFill = Color(0xFFFDE8E8);
  static const Color _classBorder = Color(0xFFF6C4C4);
  static const Color _classIcon = Color(0xFFDC2626);
  static const Color _rescheduleFill = Color(0xFFFEF3D6);
  static const Color _rescheduleBorder = Color(0xFFF5DB9A);
  static const Color _rescheduleIcon = Color(0xFFB45309);

  // ============================================================
  // BASIC VARIABLES
  // ============================================================

  final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<StudentProgressSectionState> progressKey = GlobalKey<StudentProgressSectionState>();

  int selectedIndex = 0;

  bool loading = true;
  bool saving = false;

  // Blocked account status
  bool isBlocked = false;
  bool checkingBlockStatus = false;

  bool isSpecificTime = false;

  DateTime? startDate;
  DateTime? endDate;

  final List<String> days = [
    "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun",
  ];

  final List<String> times = [
    "8:00-9:00 am",
    "9:00-10:00 am",
    "10:00-11:00 am",
    "11:00-12:00 pm",
    "12:00-1:00 pm",
    "1:00-2:00 pm",
    "2:00-3:00 pm",
    "3:00-4:00 pm",
    "4:00-5:00 pm",
    "5:00-6:00 pm",
    "6:00-7:00 pm",
    "7:00-8:00 pm",
    "8:00-9:00 pm",
    "9:00-10:00 pm",
  ];

  static const List<String> _months = [
    "Jan", "Feb", "Mar", "Apr",
    "May", "Jun", "Jul", "Aug",
    "Sep", "Oct", "Nov", "Dec",
  ];

  final Map<String, String> slotStatuses = {};
  final Set<String> selectedSlots = {};

  // ============================================================
  // BLOCKED ACCOUNT HANDLING
  // ============================================================

  Future<bool> checkAccountBlockStatus({bool showPopup = false}) async {
    if (checkingBlockStatus) {
      return isBlocked;
    }

    checkingBlockStatus = true;

    try {
      final response = await ApiClient.get(
        "/api/Account/block-status",
      );

      dynamic decoded;

      try {
        decoded = await ApiClient.decodeJson(response);
      } catch (_) {
        decoded = null;
      }

      bool blocked = false;

      if (response.statusCode == 200 && decoded is Map) {
        blocked = decoded["blocked"] == true;
      } else if (response.statusCode == 403) {
        blocked = true;
      }

      if (!mounted) return blocked;

      setState(() {
        isBlocked = blocked;
      });

      if (blocked && showPopup) {
        showBlockedAccountDialog();
      }

      return blocked;
    } catch (e) {
      debugPrint("STUDENT BLOCK STATUS ERROR: $e");

      // If the status endpoint is unavailable, keep the
      // previously known status. Backend middleware remains
      // responsible for protecting restricted endpoints.
      return isBlocked;
    } finally {
      checkingBlockStatus = false;
    }
  }

  Future<bool> ensureStudentNotBlocked() async {
    final blocked = await checkAccountBlockStatus();

    if (blocked) {
      showBlockedAccountDialog();
      return false;
    }

    return true;
  }

  void showBlockedAccountDialog() {
    if (!mounted) return;

    // Prevent duplicate blocked dialogs.
    if (ModalRoute.of(context)?.isCurrent != true) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          icon: const Icon(
            Icons.block_rounded,
            color: Colors.red,
            size: 45,
          ),
          title: const Text(
            "Account Blocked",
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: const Text(
            "Your account is blocked by Admin. "
            "Please request the Admin to unblock your account.\n\n"
            "You can submit an unblock request from Edit Profile.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
            ),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext),
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                foregroundColor: Colors.white,
                minimumSize: const Size(130, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text("OK"),
            ),
          ],
        );
      },
    );
  }

  // Call this when an API returns HTTP 403.
  Future<bool> handleBlockedResponse(int statusCode) async {
    if (statusCode != 403) return false;

    if (mounted) {
      setState(() {
        isBlocked = true;
      });
    }

    showBlockedAccountDialog();
    return true;
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String normalizeDay(String day) {
    final value = day.trim().toLowerCase();

    if (value.startsWith("mon")) return "Mon";
    if (value.startsWith("tue")) return "Tue";
    if (value.startsWith("wed")) return "Wed";
    if (value.startsWith("thu")) return "Thu";
    if (value.startsWith("fri")) return "Fri";
    if (value.startsWith("sat")) return "Sat";
    if (value.startsWith("sun")) return "Sun";

    return day.trim();
  }

  String normalizeTime(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll("–", "-")
        .replaceAll("—", "-")
        .replaceAll(RegExp(r'\s+'), "");
  }

  String slotKey(String day, String time) {
    return "${normalizeDay(day)}_${normalizeTime(time)}";
  }

  String originalTimeLabel(String normalized) {
    for (final t in times) {
      if (normalizeTime(t) == normalized) return t;
    }
    return normalized;
  }

  String showDate(DateTime d) {
    return "${d.day.toString().padLeft(2, '0')} "
        "${_months[d.month - 1]} ${d.year}";
  }

  String apiDate(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return "${d.year}-$m-$day";
  }

  void showMessage(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          backgroundColor: error ? const Color(0xFFB91C1C) : _teal,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  bool isBookedSlot(String day, String time) {
    final status = slotStatuses[slotKey(day, time)] ?? "green";
    return status == "red" || status == "yellow";
  }

  bool isAvailableSlot(String day, String time) {
    return !isBookedSlot(day, time);
  }

  // ============================================================
  // COUNTS
  // ============================================================

  int get selectedCount => selectedSlots.length;

  int get freeCount {
    return slotStatuses.values.where((s) => s == "green").length;
  }

  int get bookedCount {
    return slotStatuses.values
        .where((s) => s == "red" || s == "yellow")
        .length;
  }

  // ============================================================
  // DAY / TIME SELECTION
  // ============================================================

  bool isDaySelected(String day) {
    final availableTimes = times.where(
      (time) => isAvailableSlot(day, time),
    );

    if (availableTimes.isEmpty) return false;

    return availableTimes.every(
      (time) => selectedSlots.contains(slotKey(day, time)),
    );
  }

  bool isTimeSelected(String time) {
    final availableDays = days.where(
      (day) => isAvailableSlot(day, time),
    );

    if (availableDays.isEmpty) return false;

    return availableDays.every(
      (day) => selectedSlots.contains(slotKey(day, time)),
    );
  }

  // ============================================================
  // INITIALIZE
  // ============================================================

  @override
  void initState() {
    super.initState();
    initializeStudentHome();
  }

  Future<void> initializeStudentHome() async {
    final blocked = await checkAccountBlockStatus();

    if (!mounted) return;

    if (blocked) {
      setState(() {
        loading = false;
        slotStatuses.clear();
        selectedSlots.clear();
      });
      return;
    }

    await fetchSchedule();
  }

  // ============================================================
  // FETCH STUDENT SCHEDULE
  // ============================================================

  Future<void> fetchSchedule({bool silent = false}) async {
    if (!mounted) return;

    // Keep dashboard visible, but don't call restricted API.
    if (isBlocked) {
      if (mounted && !silent) {
        setState(() => loading = false);
      }
      return;
    }

    if (!silent) {
      setState(() {
        loading = true;
      });
    }

    try {
      final response = await ApiClient.get(
        "/api/Student/get-student-schedules",
      );

      if (response.statusCode == 403) {
        await handleBlockedResponse(response.statusCode);

        if (mounted) {
          setState(() => loading = false);
        }
        return;
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));

        final Map<String, String> loadedStatuses = {};
        final Set<String> loadedSelected = {};

        bool loadedSpecific = false;
        DateTime? loadedStart;
        DateTime? loadedEnd;

        if (data is List) {
          for (var item in data) {
            if (item is! Map) continue;

            final day = normalizeDay(item["day"]?.toString() ?? "");
            final time = normalizeTime(item["time"]?.toString() ?? "");

            if (day.isEmpty || time.isEmpty) continue;

            final key = slotKey(day, time);

            String status =
                item["slot_status"]?.toString().toLowerCase() ?? "green";

            if (!["green", "red", "yellow"].contains(status)) {
              status = "green";
            }

            loadedStatuses[key] = status;

            if (status == "green") {
              loadedSelected.add(key);
            }

            final type = item["type"]?.toString().toLowerCase() ?? "";

            if (type.contains("specific")) {
              loadedSpecific = true;
            }

            if (item["startDate"] != null) {
              loadedStart = DateTime.tryParse(
                item["startDate"].toString(),
              );
            }

            if (item["endDate"] != null) {
              loadedEnd = DateTime.tryParse(
                item["endDate"].toString(),
              );
            }
          }
        }

        if (!mounted) return;

        setState(() {
          slotStatuses
            ..clear()
            ..addAll(loadedStatuses);

          selectedSlots
            ..clear()
            ..addAll(loadedSelected);

          isSpecificTime = loadedSpecific;
          startDate = loadedStart;
          endDate = loadedEnd;
          loading = false;
        });
      } else {
        showMessage(
          "Unable to load schedule (${response.statusCode})",
          error: true,
        );
      }
    } catch (e) {
      showMessage("Error: $e", error: true);
    } finally {
      if (mounted && !silent) {
        setState(() {
          loading = false;
        });
      }
    }
  }

  // ============================================================
  // SAVE STUDENT SCHEDULE
  // ============================================================

  Future<void> saveSchedule() async {
    if (!await ensureStudentNotBlocked()) return;

    if (saving) return;

    if (selectedSlots.isEmpty) {
      showMessage("Please select available schedule slots");
      return;
    }

    if (isSpecificTime) {
      if (startDate == null || endDate == null) {
        showMessage("Please select start and end date");
        return;
      }

      if (endDate!.isBefore(startDate!)) {
        showMessage("End date cannot be before start date");
        return;
      }
    }

    setState(() {
      saving = true;
    });

    try {
      final List<Map<String, dynamic>> slots = [];

      for (final key in selectedSlots) {
        final index = key.indexOf("_");

        if (index == -1) continue;

        slots.add({
          "day": key.substring(0, index),
          "time": originalTimeLabel(key.substring(index + 1)),
        });
      }

      final Map<String, dynamic> body = {
        "availabilityType": isSpecificTime ? "specific" : "full",
        "startDate": isSpecificTime && startDate != null
            ? apiDate(startDate!)
            : null,
        "endDate": isSpecificTime && endDate != null
            ? apiDate(endDate!)
            : null,
        "slots": slots,
      };

      final response = await ApiClient.post(
        "/api/Student/save-student-schedule",
        body,
      );

      if (response.statusCode == 403) {
        await handleBlockedResponse(response.statusCode);
        return;
      }

      if (response.statusCode == 200) {
        showMessage("Schedule saved successfully");
        await fetchSchedule(silent: true);
        await progressKey.currentState?.refresh();
      } else {
        String errorMessage = "Save failed";

        try {
          final data = jsonDecode(utf8.decode(response.bodyBytes));

          if (data is Map) {
            errorMessage = data["error"]?.toString() ??
                data["message"]?.toString() ??
                "Save failed";
          }
        } catch (_) {
          if (response.body.isNotEmpty) {
            errorMessage = response.body;
          }
        }

        showMessage(errorMessage, error: true);
      }
    } catch (e) {
      showMessage("Error: $e", error: true);
    } finally {
      if (mounted) {
        setState(() {
          saving = false;
        });
      }
    }
  }

  // ============================================================
  // DATE PICKER
  // ============================================================

  Future<void> pickDate(bool isStart) async {
    if (!await ensureStudentNotBlocked()) return;
    if (saving) return;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    DateTime first = isStart ? today : (startDate ?? today);
    final DateTime initial = (isStart ? startDate : endDate) ?? first;

    if (initial.isBefore(first)) {
      first = initial;
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: DateTime(2035),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _teal,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: _ink,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked == null || !mounted) return;

    setState(() {
      if (isStart) {
        startDate = picked;

        if (endDate != null && endDate!.isBefore(picked)) {
          endDate = null;
        }
      } else {
        endDate = picked;
      }
    });
  }

  // ============================================================
  // SELECTION ACTIONS
  // ============================================================

  Future<void> selectSlot(String day, String time) async {
    if (!await ensureStudentNotBlocked()) return;
    if (saving) return;

    if (!isAvailableSlot(day, time)) return;

    final key = slotKey(day, time);

    setState(() {
      if (selectedSlots.contains(key)) {
        selectedSlots.remove(key);
      } else {
        selectedSlots.add(key);
      }
    });
  }

  Future<void> selectDay(String day) async {
    if (!await ensureStudentNotBlocked()) return;
    if (saving) return;

    final availableTimes = times
        .where((time) => isAvailableSlot(day, time))
        .toList();

    if (availableTimes.isEmpty) return;

    final allSelected = availableTimes.every(
      (time) => selectedSlots.contains(slotKey(day, time)),
    );

    setState(() {
      for (final time in availableTimes) {
        final key = slotKey(day, time);

        if (allSelected) {
          selectedSlots.remove(key);
        } else {
          selectedSlots.add(key);
        }
      }
    });
  }

  Future<void> selectTime(String time) async {
    if (!await ensureStudentNotBlocked()) return;
    if (saving) return;

    final availableDays = days
        .where((day) => isAvailableSlot(day, time))
        .toList();

    if (availableDays.isEmpty) return;

    final allSelected = availableDays.every(
      (day) => selectedSlots.contains(slotKey(day, time)),
    );

    setState(() {
      for (final day in availableDays) {
        final key = slotKey(day, time);

        if (allSelected) {
          selectedSlots.remove(key);
        } else {
          selectedSlots.add(key);
        }
      }
    });
  }

  Future<void> clearAllSlots() async {
    if (!await ensureStudentNotBlocked()) return;
    if (saving) return;

    setState(() {
      selectedSlots.clear();
      startDate = null;
      endDate = null;
    });
  }

  Future<void> changeAvailabilityType(bool value) async {
    if (!await ensureStudentNotBlocked()) return;
    if (saving) return;

    setState(() {
      isSpecificTime = value;
    });
  }

  // ============================================================
  // NAVIGATION
  // ============================================================

  Future<void> openPage(int index, Widget page) async {
    if (!await ensureStudentNotBlocked()) return;

    if (!mounted) return;

    setState(() {
      selectedIndex = index;
    });

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => page),
    );

    if (mounted) {
      setState(() {
        selectedIndex = 0;
      });
    }
  }

  Future<void> onTapBottom(int index) async {
    if (index == 0) return;

    if (!await ensureStudentNotBlocked()) return;

    if (index == 1) {
      await openPage(1, const StudentAddCourses());
    } else if (index == 2) {
      await openPage(2, const StudentCourses());
    } else if (index == 3) {
      await openPage(3, const StudentAllClasses());
    }
  }

  Future<void> openAddFriend() async {
    if (!await ensureStudentNotBlocked()) return;

    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const StudentAddFriend(),
      ),
    );
  }

  // ============================================================
  // UI: SUMMARY CARD
  // ============================================================

  Widget buildSummaryCard() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [_teal, _tealLight],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -30,
              top: -30,
              child: Container(
                height: 110,
                width: 110,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0x14FFFFFF),
                ),
              ),
            ),
            Positioned(
              right: 40,
              bottom: -40,
              child: Container(
                height: 90,
                width: 90,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0x0FFFFFFF),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              "MY AVAILABILITY",
                              style: TextStyle(
                                color: Color(0xB3FFFFFF),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.2,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              "Manage your schedule",
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x2EFFFFFF),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isSpecificTime
                                  ? Icons.date_range_rounded
                                  : Icons.all_inclusive_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              isSpecificTime ? "Specific" : "Full Time",
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    "Choose the time slots you are free to learn.",
                    style: TextStyle(
                      color: Color(0xCCFFFFFF),
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0x26FFFFFF),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        buildStat(selectedCount, "Selected"),
                        buildStatDivider(),
                        buildStat(freeCount, "Free"),
                        buildStatDivider(),
                        buildStat(bookedCount, "Booked"),
                      ],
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

  Widget buildStat(int value, String label) {
    return Expanded(
      child: Column(
        children: [
          Text(
            "$value",
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xB3FFFFFF),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget buildStatDivider() {
    return Container(
      width: 1,
      height: 28,
      color: const Color(0x33FFFFFF),
    );
  }

  // ============================================================
  // UI: SECTION TITLE
  // ============================================================

  Widget buildSectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            color: _ink,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 12,
            color: _muted,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // UI: AVAILABILITY TYPE
  // ============================================================

  Widget buildTypeSelector() {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: const Color(0xFFE6EEEC),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          typeOption("Specific Time", Icons.date_range_rounded, true),
          typeOption("Full Time", Icons.all_inclusive_rounded, false),
        ],
      ),
    );
  }

  Widget typeOption(String label, IconData icon, bool value) {
    final bool selected = isSpecificTime == value;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: saving ? null : () => changeAvailabilityType(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ]
                : const [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? _teal : _muted,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: selected ? _teal : _muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // UI: DATE RANGE
  // ============================================================

  Widget buildDateRange() {
    int? totalDays;

    if (startDate != null && endDate != null) {
      totalDays = endDate!.difference(startDate!).inDays + 1;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: buildSectionTitle(
                  "Date range",
                  "Set the period for this availability.",
                ),
              ),
              if (totalDays != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _tealSoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    totalDays == 1 ? "1 day" : "$totalDays days",
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: _teal,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              dateTile("START DATE", startDate, true),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                  color: _muted,
                ),
              ),
              dateTile("END DATE", endDate, false),
            ],
          ),
        ],
      ),
    );
  }

  Widget dateTile(String label, DateTime? date, bool isStart) {
    final bool hasDate = date != null;

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => pickDate(isStart),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
          decoration: BoxDecoration(
            color: hasDate ? _tealSoft : const Color(0xFFF8FAF9),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasDate ? _teal : _line,
              width: hasDate ? 1.2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.calendar_month_rounded,
                size: 20,
                color: hasDate ? _teal : _muted,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: _muted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      hasDate ? showDate(date) : "Select date",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: hasDate ? _ink : _muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // UI: LEGEND
  // ============================================================

  Widget buildLegend(
    Color fill,
    Color border,
    String label, {
    bool check = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 16,
          width: 16,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: border, width: 1.2),
          ),
          child: check
              ? const Icon(Icons.check, color: Colors.white, size: 11)
              : null,
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: _ink,
          ),
        ),
      ],
    );
  }

  Widget buildLegendRow() {
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        buildLegend(_teal, _teal, "Selected", check: true),
        buildLegend(_freeFill, _freeBorder, "Available"),
        buildLegend(_classFill, _classBorder, "Class"),
        buildLegend(
          _rescheduleFill,
          _rescheduleBorder,
          "Re/Pre-schedule",
        ),
      ],
    );
  }

  // ============================================================
  // UI: GRID PIECES
  // ============================================================

  Widget buildDayHeader(String day) {
    final bool daySelected = isDaySelected(day);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => selectDay(day),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(2.5, 0, 2.5, 6),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: daySelected ? _teal : _tealSoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    day,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: daySelected ? Colors.white : _teal,
                    ),
                  ),
                  if (daySelected) ...[
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.check,
                      size: 10,
                      color: Colors.white,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget buildTimeCell(String time) {
    final bool timeSelected = isTimeSelected(time);

    final parts = time.split("-");
    final String start = parts.first.trim();
    final String end = parts.length > 1 ? parts[1].trim() : "";

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => selectTime(time),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 2.5, 4, 2.5),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 5),
          decoration: BoxDecoration(
            color: timeSelected ? _tealSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                start,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: timeSelected ? _teal : _ink,
                ),
              ),
              Text(
                end,
                style: const TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w600,
                  color: _muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildSlot(String day, String time) {
    final key = slotKey(day, time);
    final String status = slotStatuses[key] ?? "green";
    final bool booked = status == "red" || status == "yellow";
    final bool selected = selectedSlots.contains(key);

    Color fill;
    Color border;
    Widget? icon;

    if (status == "red") {
      fill = _classFill;
      border = _classBorder;
      icon = const Icon(
        Icons.lock_outline,
        color: _classIcon,
        size: 14,
      );
    } else if (status == "yellow") {
      fill = _rescheduleFill;
      border = _rescheduleBorder;
      icon = const Icon(
        Icons.event_repeat,
        color: _rescheduleIcon,
        size: 14,
      );
    } else if (selected) {
      fill = _teal;
      border = _teal;
      icon = const Icon(
        Icons.check,
        color: Colors.white,
        size: 16,
      );
    } else {
      fill = _freeFill;
      border = _freeBorder;
      icon = null;
    }

    return Padding(
      padding: const EdgeInsets.all(2.5),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: booked ? null : () => selectSlot(day, time),
        child: AspectRatio(
          aspectRatio: 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: border, width: 1.2),
            ),
            child: icon == null ? null : Center(child: icon),
          ),
        ),
      ),
    );
  }

  Widget buildScheduleCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(
              children: [
                const Text(
                  "Weekly schedule",
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    "Tap a day or time to select all",
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: _muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Table(
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            columnWidths: const {
              0: FixedColumnWidth(46),
              1: FlexColumnWidth(),
              2: FlexColumnWidth(),
              3: FlexColumnWidth(),
              4: FlexColumnWidth(),
              5: FlexColumnWidth(),
              6: FlexColumnWidth(),
              7: FlexColumnWidth(),
            },
            children: [
              TableRow(
                children: [
                  const SizedBox(),
                  ...days.map(buildDayHeader),
                ],
              ),
              ...times.map((time) {
                return TableRow(
                  children: [
                    buildTimeCell(time),
                    ...days.map((day) => buildSlot(day, time)),
                  ],
                );
              }),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // UI: BOTTOM ACTION BAR
  // ============================================================

  Widget buildActionBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: _ink,
                side: const BorderSide(color: Color(0xFFCFDAD7)),
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: saving ? null : clearAllSlots,
              child: const Text(
                "Clear all",
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                disabledBackgroundColor: _teal.withAlpha(150),
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: saving ? null : saveSchedule,
              child: saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.2,
                      ),
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.check_circle_outline,
                          color: Colors.white,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Text(
                          "Save schedule",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
            ),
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
      backgroundColor: _bg,

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.menu_rounded, color: _ink),
          onPressed: () {
            scaffoldKey.currentState?.openDrawer();
          },
        ),
        centerTitle: true,

        // FIX (overflow in the top bar):
        // The title (logo + "House of Tutor") plus 4 action buttons was
        // wider than the space AppBar gives the title on narrower phones,
        // so the Row overflowed by a few pixels. The text is now Flexible
        // (it shrinks / adds "..." instead of overflowing), the font and
        // logo are slightly smaller, and the extra trailing SizedBox is
        // removed so the title gets more room.
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              "assets/images/logo.png",
              height: 26,
              errorBuilder: (context, error, stackTrace) {
                return const Icon(
                  Icons.school_rounded,
                  color: _teal,
                  size: 26,
                );
              },
            ),
            const SizedBox(width: 6),
            const Flexible(
              child: Text(
                "House of Tutor",
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: "Add friend",
            icon: const Icon(
              Icons.person_add_alt_1_outlined,
              color: _ink,
            ),
            onPressed: openAddFriend,
          ),
          const ChatBadgeButton(color: _ink),
          NotificationBell(
            color: _ink,
            onBeforeOpen: ensureStudentNotBlocked,
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 1,
            color: _line,
          ),
        ),
      ),

      // Drawer remains accessible so the student can open
      // Edit Profile and submit an unblock request.
      drawer: const StudentDrawer(),

      body: loading
          ? const Center(
              child: CircularProgressIndicator(color: _teal),
            )
          : SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: RefreshIndicator(
                      color: _teal,
                      onRefresh: () async {
                        final blocked = await checkAccountBlockStatus();

                        if (!blocked) {
                          await fetchSchedule(silent: true);
                          await progressKey.currentState?.refresh();
                        }
                      },
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(
                          16, 16, 16, 20,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            buildSummaryCard(),
                            const SizedBox(height: 16),
                            StudentProgressSection(key: progressKey),

                            const SizedBox(height: 22),

                            // FAVOURITE TUTORS: the student's saved
                            // tutors + "See all" (Favourite Tutors
                            // screen). Updates live when a heart is
                            // tapped anywhere in the app.
                            const FavouriteTutorsSection(),

                            const SizedBox(height: 22),

                            buildSectionTitle(
                              "Availability type",
                              "Select your preferred learning schedule.",
                            ),

                            const SizedBox(height: 12),

                            buildTypeSelector(),

                            AnimatedSize(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOut,
                              alignment: Alignment.topCenter,
                              child: isSpecificTime
                                  ? Padding(
                                      padding: const EdgeInsets.only(top: 16),
                                      child: buildDateRange(),
                                    )
                                  : const SizedBox(
                                      width: double.infinity,
                                    ),
                            ),

                            const SizedBox(height: 22),

                            buildLegendRow(),

                            const SizedBox(height: 14),

                            buildScheduleCard(),
                          ],
                        ),
                      ),
                    ),
                  ),

                  buildActionBar(),
                ],
              ),
            ),

      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: _line)),
        ),
        child: BottomNavigationBar(
          currentIndex: selectedIndex,
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          elevation: 0,
          selectedItemColor: _teal,
          unselectedItemColor: const Color(0xFF93A5A1),
          selectedLabelStyle: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
          ),
          unselectedLabelStyle: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
          onTap: onTapBottom,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.calendar_today_outlined),
              activeIcon: Icon(Icons.calendar_today),
              label: "Schedule",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.add_box_outlined),
              activeIcon: Icon(Icons.add_box),
              label: "Add courses",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.menu_book_outlined),
              activeIcon: Icon(Icons.menu_book),
              label: "My courses",
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.class_outlined),
              activeIcon: Icon(Icons.class_),
              label: "Classes",
            ),
          ],
        ),
      ),
    );
  }
}


































// import 'package:house_of_tutor/StudentProgressSection.dart';
// import 'dart:convert';
// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/FavouriteTutorWidgets.dart';
// import 'package:house_of_tutor/StudentAddCourses.dart';
// import 'package:house_of_tutor/StudentAddFriend.dart';
// import 'package:house_of_tutor/StudentAllClasses.dart';
// import 'package:house_of_tutor/StudentCourses.dart';
// import 'package:house_of_tutor/StudentDrawer.dart';
// import 'package:house_of_tutor/NotificationBell.dart';
// import 'package:house_of_tutor/ChatBadgeButton.dart';
// import 'package:house_of_tutor/services/api_client.dart';

// class StudentHome extends StatefulWidget {
//   const StudentHome({super.key});

//   @override
//   State<StudentHome> createState() => _StudentHomeState();
// }

// class _StudentHomeState extends State<StudentHome> {
//   // ============================================================
//   // THEME COLORS
//   // ============================================================

//   static const Color _teal = Color(0xFF0F766E);
//   static const Color _tealLight = Color(0xFF14998E);
//   static const Color _tealSoft = Color(0xFFE6F4F1);
//   static const Color _bg = Color(0xFFF4F7F6);
//   static const Color _ink = Color(0xFF16302B);
//   static const Color _muted = Color(0xFF6B7F7A);
//   static const Color _line = Color(0xFFE3ECEA);

//   static const Color _freeFill = Color(0xFFE8F5EE);
//   static const Color _freeBorder = Color(0xFFBFE3CF);
//   static const Color _classFill = Color(0xFFFDE8E8);
//   static const Color _classBorder = Color(0xFFF6C4C4);
//   static const Color _classIcon = Color(0xFFDC2626);
//   static const Color _rescheduleFill = Color(0xFFFEF3D6);
//   static const Color _rescheduleBorder = Color(0xFFF5DB9A);
//   static const Color _rescheduleIcon = Color(0xFFB45309);

//   // ============================================================
//   // BASIC VARIABLES
//   // ============================================================

//   final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey<ScaffoldState>();
//   final GlobalKey<StudentProgressSectionState> progressKey = GlobalKey<StudentProgressSectionState>();

//   int selectedIndex = 0;

//   bool loading = true;
//   bool saving = false;

//   // Blocked account status
//   bool isBlocked = false;
//   bool checkingBlockStatus = false;

//   bool isSpecificTime = false;

//   DateTime? startDate;
//   DateTime? endDate;

//   final List<String> days = [
//     "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun",
//   ];

//   final List<String> times = [
//     "8:00-9:00 am",
//     "9:00-10:00 am",
//     "10:00-11:00 am",
//     "11:00-12:00 pm",
//     "12:00-1:00 pm",
//     "1:00-2:00 pm",
//     "2:00-3:00 pm",
//     "3:00-4:00 pm",
//     "4:00-5:00 pm",
//     "5:00-6:00 pm",
//     "6:00-7:00 pm",
//     "7:00-8:00 pm",
//     "8:00-9:00 pm",
//     "9:00-10:00 pm",
//   ];

//   static const List<String> _months = [
//     "Jan", "Feb", "Mar", "Apr",
//     "May", "Jun", "Jul", "Aug",
//     "Sep", "Oct", "Nov", "Dec",
//   ];

//   final Map<String, String> slotStatuses = {};
//   final Set<String> selectedSlots = {};

//   // ============================================================
//   // BLOCKED ACCOUNT HANDLING
//   // ============================================================

//   Future<bool> checkAccountBlockStatus({bool showPopup = false}) async {
//     if (checkingBlockStatus) {
//       return isBlocked;
//     }

//     checkingBlockStatus = true;

//     try {
//       final response = await ApiClient.get(
//         "/api/Account/block-status",
//       );

//       dynamic decoded;

//       try {
//         decoded = await ApiClient.decodeJson(response);
//       } catch (_) {
//         decoded = null;
//       }

//       bool blocked = false;

//       if (response.statusCode == 200 && decoded is Map) {
//         blocked = decoded["blocked"] == true;
//       } else if (response.statusCode == 403) {
//         blocked = true;
//       }

//       if (!mounted) return blocked;

//       setState(() {
//         isBlocked = blocked;
//       });

//       if (blocked && showPopup) {
//         showBlockedAccountDialog();
//       }

//       return blocked;
//     } catch (e) {
//       debugPrint("STUDENT BLOCK STATUS ERROR: $e");

//       // If the status endpoint is unavailable, keep the
//       // previously known status. Backend middleware remains
//       // responsible for protecting restricted endpoints.
//       return isBlocked;
//     } finally {
//       checkingBlockStatus = false;
//     }
//   }

//   Future<bool> ensureStudentNotBlocked() async {
//     final blocked = await checkAccountBlockStatus();

//     if (blocked) {
//       showBlockedAccountDialog();
//       return false;
//     }

//     return true;
//   }

//   void showBlockedAccountDialog() {
//     if (!mounted) return;

//     // Prevent duplicate blocked dialogs.
//     if (ModalRoute.of(context)?.isCurrent != true) return;

//     showDialog(
//       context: context,
//       barrierDismissible: false,
//       builder: (dialogContext) {
//         return AlertDialog(
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(18),
//           ),
//           icon: const Icon(
//             Icons.block_rounded,
//             color: Colors.red,
//             size: 45,
//           ),
//           title: const Text(
//             "Account Blocked",
//             textAlign: TextAlign.center,
//             style: TextStyle(fontWeight: FontWeight.bold),
//           ),
//           content: const Text(
//             "Your account is blocked by Admin. "
//             "Please request the Admin to unblock your account.\n\n"
//             "You can submit an unblock request from Edit Profile.",
//             textAlign: TextAlign.center,
//             style: TextStyle(
//               fontSize: 14,
//               height: 1.5,
//             ),
//           ),
//           actionsAlignment: MainAxisAlignment.center,
//           actions: [
//             ElevatedButton(
//               onPressed: () => Navigator.pop(dialogContext),
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: _teal,
//                 foregroundColor: Colors.white,
//                 minimumSize: const Size(130, 44),
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//               ),
//               child: const Text("OK"),
//             ),
//           ],
//         );
//       },
//     );
//   }

//   // Call this when an API returns HTTP 403.
//   Future<bool> handleBlockedResponse(int statusCode) async {
//     if (statusCode != 403) return false;

//     if (mounted) {
//       setState(() {
//         isBlocked = true;
//       });
//     }

//     showBlockedAccountDialog();
//     return true;
//   }

//   // ============================================================
//   // HELPERS
//   // ============================================================

//   String normalizeDay(String day) {
//     final value = day.trim().toLowerCase();

//     if (value.startsWith("mon")) return "Mon";
//     if (value.startsWith("tue")) return "Tue";
//     if (value.startsWith("wed")) return "Wed";
//     if (value.startsWith("thu")) return "Thu";
//     if (value.startsWith("fri")) return "Fri";
//     if (value.startsWith("sat")) return "Sat";
//     if (value.startsWith("sun")) return "Sun";

//     return day.trim();
//   }

//   String normalizeTime(String value) {
//     return value
//         .trim()
//         .toLowerCase()
//         .replaceAll("–", "-")
//         .replaceAll("—", "-")
//         .replaceAll(RegExp(r'\s+'), "");
//   }

//   String slotKey(String day, String time) {
//     return "${normalizeDay(day)}_${normalizeTime(time)}";
//   }

//   String originalTimeLabel(String normalized) {
//     for (final t in times) {
//       if (normalizeTime(t) == normalized) return t;
//     }
//     return normalized;
//   }

//   String showDate(DateTime d) {
//     return "${d.day.toString().padLeft(2, '0')} "
//         "${_months[d.month - 1]} ${d.year}";
//   }

//   String apiDate(DateTime d) {
//     final m = d.month.toString().padLeft(2, '0');
//     final day = d.day.toString().padLeft(2, '0');
//     return "${d.year}-$m-$day";
//   }

//   void showMessage(String message, {bool error = false}) {
//     if (!mounted) return;

//     ScaffoldMessenger.of(context)
//       ..hideCurrentSnackBar()
//       ..showSnackBar(
//         SnackBar(
//           content: Text(
//             message,
//             style: const TextStyle(fontWeight: FontWeight.w600),
//           ),
//           backgroundColor: error ? const Color(0xFFB91C1C) : _teal,
//           behavior: SnackBarBehavior.floating,
//           margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(12),
//           ),
//         ),
//       );
//   }

//   bool isBookedSlot(String day, String time) {
//     final status = slotStatuses[slotKey(day, time)] ?? "green";
//     return status == "red" || status == "yellow";
//   }

//   bool isAvailableSlot(String day, String time) {
//     return !isBookedSlot(day, time);
//   }

//   // ============================================================
//   // COUNTS
//   // ============================================================

//   int get selectedCount => selectedSlots.length;

//   int get freeCount {
//     return slotStatuses.values.where((s) => s == "green").length;
//   }

//   int get bookedCount {
//     return slotStatuses.values
//         .where((s) => s == "red" || s == "yellow")
//         .length;
//   }

//   // ============================================================
//   // DAY / TIME SELECTION
//   // ============================================================

//   bool isDaySelected(String day) {
//     final availableTimes = times.where(
//       (time) => isAvailableSlot(day, time),
//     );

//     if (availableTimes.isEmpty) return false;

//     return availableTimes.every(
//       (time) => selectedSlots.contains(slotKey(day, time)),
//     );
//   }

//   bool isTimeSelected(String time) {
//     final availableDays = days.where(
//       (day) => isAvailableSlot(day, time),
//     );

//     if (availableDays.isEmpty) return false;

//     return availableDays.every(
//       (day) => selectedSlots.contains(slotKey(day, time)),
//     );
//   }

//   // ============================================================
//   // INITIALIZE
//   // ============================================================

//   @override
//   void initState() {
//     super.initState();
//     initializeStudentHome();
//   }

//   Future<void> initializeStudentHome() async {
//     final blocked = await checkAccountBlockStatus();

//     if (!mounted) return;

//     if (blocked) {
//       setState(() {
//         loading = false;
//         slotStatuses.clear();
//         selectedSlots.clear();
//       });
//       return;
//     }

//     await fetchSchedule();
//   }

//   // ============================================================
//   // FETCH STUDENT SCHEDULE
//   // ============================================================

//   Future<void> fetchSchedule({bool silent = false}) async {
//     if (!mounted) return;

//     // Keep dashboard visible, but don't call restricted API.
//     if (isBlocked) {
//       if (mounted && !silent) {
//         setState(() => loading = false);
//       }
//       return;
//     }

//     if (!silent) {
//       setState(() {
//         loading = true;
//       });
//     }

//     try {
//       final response = await ApiClient.get(
//         "/api/Student/get-student-schedules",
//       );

//       if (response.statusCode == 403) {
//         await handleBlockedResponse(response.statusCode);

//         if (mounted) {
//           setState(() => loading = false);
//         }
//         return;
//       }

//       if (response.statusCode == 200) {
//         final data = jsonDecode(utf8.decode(response.bodyBytes));

//         final Map<String, String> loadedStatuses = {};
//         final Set<String> loadedSelected = {};

//         bool loadedSpecific = false;
//         DateTime? loadedStart;
//         DateTime? loadedEnd;

//         if (data is List) {
//           for (var item in data) {
//             if (item is! Map) continue;

//             final day = normalizeDay(item["day"]?.toString() ?? "");
//             final time = normalizeTime(item["time"]?.toString() ?? "");

//             if (day.isEmpty || time.isEmpty) continue;

//             final key = slotKey(day, time);

//             String status =
//                 item["slot_status"]?.toString().toLowerCase() ?? "green";

//             if (!["green", "red", "yellow"].contains(status)) {
//               status = "green";
//             }

//             loadedStatuses[key] = status;

//             if (status == "green") {
//               loadedSelected.add(key);
//             }

//             final type = item["type"]?.toString().toLowerCase() ?? "";

//             if (type.contains("specific")) {
//               loadedSpecific = true;
//             }

//             if (item["startDate"] != null) {
//               loadedStart = DateTime.tryParse(
//                 item["startDate"].toString(),
//               );
//             }

//             if (item["endDate"] != null) {
//               loadedEnd = DateTime.tryParse(
//                 item["endDate"].toString(),
//               );
//             }
//           }
//         }

//         if (!mounted) return;

//         setState(() {
//           slotStatuses
//             ..clear()
//             ..addAll(loadedStatuses);

//           selectedSlots
//             ..clear()
//             ..addAll(loadedSelected);

//           isSpecificTime = loadedSpecific;
//           startDate = loadedStart;
//           endDate = loadedEnd;
//           loading = false;
//         });
//       } else {
//         showMessage(
//           "Unable to load schedule (${response.statusCode})",
//           error: true,
//         );
//       }
//     } catch (e) {
//       showMessage("Error: $e", error: true);
//     } finally {
//       if (mounted && !silent) {
//         setState(() {
//           loading = false;
//         });
//       }
//     }
//   }

//   // ============================================================
//   // SAVE STUDENT SCHEDULE
//   // ============================================================

//   Future<void> saveSchedule() async {
//     if (!await ensureStudentNotBlocked()) return;

//     if (saving) return;

//     if (selectedSlots.isEmpty) {
//       showMessage("Please select available schedule slots");
//       return;
//     }

//     if (isSpecificTime) {
//       if (startDate == null || endDate == null) {
//         showMessage("Please select start and end date");
//         return;
//       }

//       if (endDate!.isBefore(startDate!)) {
//         showMessage("End date cannot be before start date");
//         return;
//       }
//     }

//     setState(() {
//       saving = true;
//     });

//     try {
//       final List<Map<String, dynamic>> slots = [];

//       for (final key in selectedSlots) {
//         final index = key.indexOf("_");

//         if (index == -1) continue;

//         slots.add({
//           "day": key.substring(0, index),
//           "time": originalTimeLabel(key.substring(index + 1)),
//         });
//       }

//       final Map<String, dynamic> body = {
//         "availabilityType": isSpecificTime ? "specific" : "full",
//         "startDate": isSpecificTime && startDate != null
//             ? apiDate(startDate!)
//             : null,
//         "endDate": isSpecificTime && endDate != null
//             ? apiDate(endDate!)
//             : null,
//         "slots": slots,
//       };

//       final response = await ApiClient.post(
//         "/api/Student/save-student-schedule",
//         body,
//       );

//       if (response.statusCode == 403) {
//         await handleBlockedResponse(response.statusCode);
//         return;
//       }

//       if (response.statusCode == 200) {
//         showMessage("Schedule saved successfully");
//         await fetchSchedule(silent: true);
//         await progressKey.currentState?.refresh();
//       } else {
//         String errorMessage = "Save failed";

//         try {
//           final data = jsonDecode(utf8.decode(response.bodyBytes));

//           if (data is Map) {
//             errorMessage = data["error"]?.toString() ??
//                 data["message"]?.toString() ??
//                 "Save failed";
//           }
//         } catch (_) {
//           if (response.body.isNotEmpty) {
//             errorMessage = response.body;
//           }
//         }

//         showMessage(errorMessage, error: true);
//       }
//     } catch (e) {
//       showMessage("Error: $e", error: true);
//     } finally {
//       if (mounted) {
//         setState(() {
//           saving = false;
//         });
//       }
//     }
//   }

//   // ============================================================
//   // DATE PICKER
//   // ============================================================

//   Future<void> pickDate(bool isStart) async {
//     if (!await ensureStudentNotBlocked()) return;
//     if (saving) return;

//     final now = DateTime.now();
//     final today = DateTime(now.year, now.month, now.day);

//     DateTime first = isStart ? today : (startDate ?? today);
//     final DateTime initial = (isStart ? startDate : endDate) ?? first;

//     if (initial.isBefore(first)) {
//       first = initial;
//     }

//     final picked = await showDatePicker(
//       context: context,
//       initialDate: initial,
//       firstDate: first,
//       lastDate: DateTime(2035),
//       builder: (context, child) {
//         return Theme(
//           data: Theme.of(context).copyWith(
//             colorScheme: const ColorScheme.light(
//               primary: _teal,
//               onPrimary: Colors.white,
//               surface: Colors.white,
//               onSurface: _ink,
//             ),
//           ),
//           child: child!,
//         );
//       },
//     );

//     if (picked == null || !mounted) return;

//     setState(() {
//       if (isStart) {
//         startDate = picked;

//         if (endDate != null && endDate!.isBefore(picked)) {
//           endDate = null;
//         }
//       } else {
//         endDate = picked;
//       }
//     });
//   }

//   // ============================================================
//   // SELECTION ACTIONS
//   // ============================================================

//   Future<void> selectSlot(String day, String time) async {
//     if (!await ensureStudentNotBlocked()) return;
//     if (saving) return;

//     if (!isAvailableSlot(day, time)) return;

//     final key = slotKey(day, time);

//     setState(() {
//       if (selectedSlots.contains(key)) {
//         selectedSlots.remove(key);
//       } else {
//         selectedSlots.add(key);
//       }
//     });
//   }

//   Future<void> selectDay(String day) async {
//     if (!await ensureStudentNotBlocked()) return;
//     if (saving) return;

//     final availableTimes = times
//         .where((time) => isAvailableSlot(day, time))
//         .toList();

//     if (availableTimes.isEmpty) return;

//     final allSelected = availableTimes.every(
//       (time) => selectedSlots.contains(slotKey(day, time)),
//     );

//     setState(() {
//       for (final time in availableTimes) {
//         final key = slotKey(day, time);

//         if (allSelected) {
//           selectedSlots.remove(key);
//         } else {
//           selectedSlots.add(key);
//         }
//       }
//     });
//   }

//   Future<void> selectTime(String time) async {
//     if (!await ensureStudentNotBlocked()) return;
//     if (saving) return;

//     final availableDays = days
//         .where((day) => isAvailableSlot(day, time))
//         .toList();

//     if (availableDays.isEmpty) return;

//     final allSelected = availableDays.every(
//       (day) => selectedSlots.contains(slotKey(day, time)),
//     );

//     setState(() {
//       for (final day in availableDays) {
//         final key = slotKey(day, time);

//         if (allSelected) {
//           selectedSlots.remove(key);
//         } else {
//           selectedSlots.add(key);
//         }
//       }
//     });
//   }

//   Future<void> clearAllSlots() async {
//     if (!await ensureStudentNotBlocked()) return;
//     if (saving) return;

//     setState(() {
//       selectedSlots.clear();
//       startDate = null;
//       endDate = null;
//     });
//   }

//   Future<void> changeAvailabilityType(bool value) async {
//     if (!await ensureStudentNotBlocked()) return;
//     if (saving) return;

//     setState(() {
//       isSpecificTime = value;
//     });
//   }

//   // ============================================================
//   // NAVIGATION
//   // ============================================================

//   Future<void> openPage(int index, Widget page) async {
//     if (!await ensureStudentNotBlocked()) return;

//     if (!mounted) return;

//     setState(() {
//       selectedIndex = index;
//     });

//     await Navigator.push(
//       context,
//       MaterialPageRoute(builder: (context) => page),
//     );

//     if (mounted) {
//       setState(() {
//         selectedIndex = 0;
//       });
//     }
//   }

//   Future<void> onTapBottom(int index) async {
//     if (index == 0) return;

//     if (!await ensureStudentNotBlocked()) return;

//     if (index == 1) {
//       await openPage(1, const StudentAddCourses());
//     } else if (index == 2) {
//       await openPage(2, const StudentCourses());
//     } else if (index == 3) {
//       await openPage(3, const StudentAllClasses());
//     }
//   }

//   Future<void> openAddFriend() async {
//     if (!await ensureStudentNotBlocked()) return;

//     if (!mounted) return;

//     Navigator.push(
//       context,
//       MaterialPageRoute(
//         builder: (context) => const StudentAddFriend(),
//       ),
//     );
//   }

//   // ============================================================
//   // UI: SUMMARY CARD
//   // ============================================================

//   Widget buildSummaryCard() {
//     return ClipRRect(
//       borderRadius: BorderRadius.circular(22),
//       child: Container(
//         width: double.infinity,
//         decoration: const BoxDecoration(
//           gradient: LinearGradient(
//             colors: [_teal, _tealLight],
//             begin: Alignment.topLeft,
//             end: Alignment.bottomRight,
//           ),
//         ),
//         child: Stack(
//           children: [
//             Positioned(
//               right: -30,
//               top: -30,
//               child: Container(
//                 height: 110,
//                 width: 110,
//                 decoration: const BoxDecoration(
//                   shape: BoxShape.circle,
//                   color: Color(0x14FFFFFF),
//                 ),
//               ),
//             ),
//             Positioned(
//               right: 40,
//               bottom: -40,
//               child: Container(
//                 height: 90,
//                 width: 90,
//                 decoration: const BoxDecoration(
//                   shape: BoxShape.circle,
//                   color: Color(0x0FFFFFFF),
//                 ),
//               ),
//             ),
//             Padding(
//               padding: const EdgeInsets.all(18),
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Row(
//                     children: [
//                       Expanded(
//                         child: Column(
//                           crossAxisAlignment: CrossAxisAlignment.start,
//                           children: const [
//                             Text(
//                               "MY AVAILABILITY",
//                               style: TextStyle(
//                                 color: Color(0xB3FFFFFF),
//                                 fontSize: 10.5,
//                                 fontWeight: FontWeight.w700,
//                                 letterSpacing: 1.2,
//                               ),
//                             ),
//                             SizedBox(height: 4),
//                             Text(
//                               "Manage your schedule",
//                               style: TextStyle(
//                                 color: Colors.white,
//                                 fontSize: 21,
//                                 fontWeight: FontWeight.w800,
//                                 letterSpacing: -0.3,
//                               ),
//                             ),
//                           ],
//                         ),
//                       ),
//                       Container(
//                         padding: const EdgeInsets.symmetric(
//                           horizontal: 10,
//                           vertical: 6,
//                         ),
//                         decoration: BoxDecoration(
//                           color: const Color(0x2EFFFFFF),
//                           borderRadius: BorderRadius.circular(20),
//                         ),
//                         child: Row(
//                           mainAxisSize: MainAxisSize.min,
//                           children: [
//                             Icon(
//                               isSpecificTime
//                                   ? Icons.date_range_rounded
//                                   : Icons.all_inclusive_rounded,
//                               color: Colors.white,
//                               size: 14,
//                             ),
//                             const SizedBox(width: 5),
//                             Text(
//                               isSpecificTime ? "Specific" : "Full Time",
//                               style: const TextStyle(
//                                 color: Colors.white,
//                                 fontSize: 11,
//                                 fontWeight: FontWeight.w700,
//                               ),
//                             ),
//                           ],
//                         ),
//                       ),
//                     ],
//                   ),
//                   const SizedBox(height: 6),
//                   const Text(
//                     "Choose the time slots you are free to learn.",
//                     style: TextStyle(
//                       color: Color(0xCCFFFFFF),
//                       fontSize: 12.5,
//                     ),
//                   ),
//                   const SizedBox(height: 16),
//                   Container(
//                     padding: const EdgeInsets.symmetric(vertical: 12),
//                     decoration: BoxDecoration(
//                       color: const Color(0x26FFFFFF),
//                       borderRadius: BorderRadius.circular(14),
//                     ),
//                     child: Row(
//                       children: [
//                         buildStat(selectedCount, "Selected"),
//                         buildStatDivider(),
//                         buildStat(freeCount, "Free"),
//                         buildStatDivider(),
//                         buildStat(bookedCount, "Booked"),
//                       ],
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

//   Widget buildStat(int value, String label) {
//     return Expanded(
//       child: Column(
//         children: [
//           Text(
//             "$value",
//             style: const TextStyle(
//               color: Colors.white,
//               fontSize: 20,
//               fontWeight: FontWeight.w800,
//             ),
//           ),
//           const SizedBox(height: 2),
//           Text(
//             label,
//             style: const TextStyle(
//               color: Color(0xB3FFFFFF),
//               fontSize: 11,
//               fontWeight: FontWeight.w600,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget buildStatDivider() {
//     return Container(
//       width: 1,
//       height: 28,
//       color: const Color(0x33FFFFFF),
//     );
//   }

//   // ============================================================
//   // UI: SECTION TITLE
//   // ============================================================

//   Widget buildSectionTitle(String title, String subtitle) {
//     return Column(
//       crossAxisAlignment: CrossAxisAlignment.start,
//       children: [
//         Text(
//           title,
//           style: const TextStyle(
//             fontSize: 15.5,
//             fontWeight: FontWeight.w800,
//             color: _ink,
//           ),
//         ),
//         const SizedBox(height: 3),
//         Text(
//           subtitle,
//           style: const TextStyle(
//             fontSize: 12,
//             color: _muted,
//           ),
//         ),
//       ],
//     );
//   }

//   // ============================================================
//   // UI: AVAILABILITY TYPE
//   // ============================================================

//   Widget buildTypeSelector() {
//     return Container(
//       padding: const EdgeInsets.all(5),
//       decoration: BoxDecoration(
//         color: const Color(0xFFE6EEEC),
//         borderRadius: BorderRadius.circular(16),
//       ),
//       child: Row(
//         children: [
//           typeOption("Specific Time", Icons.date_range_rounded, true),
//           typeOption("Full Time", Icons.all_inclusive_rounded, false),
//         ],
//       ),
//     );
//   }

//   Widget typeOption(String label, IconData icon, bool value) {
//     final bool selected = isSpecificTime == value;

//     return Expanded(
//       child: GestureDetector(
//         behavior: HitTestBehavior.opaque,
//         onTap: saving ? null : () => changeAvailabilityType(value),
//         child: AnimatedContainer(
//           duration: const Duration(milliseconds: 200),
//           padding: const EdgeInsets.symmetric(vertical: 13),
//           decoration: BoxDecoration(
//             color: selected ? Colors.white : Colors.transparent,
//             borderRadius: BorderRadius.circular(12),
//             boxShadow: selected
//                 ? const [
//                     BoxShadow(
//                       color: Color(0x14000000),
//                       blurRadius: 8,
//                       offset: Offset(0, 2),
//                     ),
//                   ]
//                 : const [],
//           ),
//           child: Row(
//             mainAxisAlignment: MainAxisAlignment.center,
//             children: [
//               Icon(
//                 icon,
//                 size: 18,
//                 color: selected ? _teal : _muted,
//               ),
//               const SizedBox(width: 7),
//               Flexible(
//                 child: Text(
//                   label,
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                   style: TextStyle(
//                     fontSize: 13,
//                     fontWeight: FontWeight.w800,
//                     color: selected ? _teal : _muted,
//                   ),
//                 ),
//               ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // UI: DATE RANGE
//   // ============================================================

//   Widget buildDateRange() {
//     int? totalDays;

//     if (startDate != null && endDate != null) {
//       totalDays = endDate!.difference(startDate!).inDays + 1;
//     }

//     return Container(
//       width: double.infinity,
//       padding: const EdgeInsets.all(14),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(18),
//         border: Border.all(color: _line),
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               Expanded(
//                 child: buildSectionTitle(
//                   "Date range",
//                   "Set the period for this availability.",
//                 ),
//               ),
//               if (totalDays != null)
//                 Container(
//                   padding: const EdgeInsets.symmetric(
//                     horizontal: 10,
//                     vertical: 5,
//                   ),
//                   decoration: BoxDecoration(
//                     color: _tealSoft,
//                     borderRadius: BorderRadius.circular(20),
//                   ),
//                   child: Text(
//                     totalDays == 1 ? "1 day" : "$totalDays days",
//                     style: const TextStyle(
//                       fontSize: 11.5,
//                       fontWeight: FontWeight.w800,
//                       color: _teal,
//                     ),
//                   ),
//                 ),
//             ],
//           ),
//           const SizedBox(height: 12),
//           Row(
//             children: [
//               dateTile("START DATE", startDate, true),
//               const Padding(
//                 padding: EdgeInsets.symmetric(horizontal: 8),
//                 child: Icon(
//                   Icons.arrow_forward_rounded,
//                   size: 18,
//                   color: _muted,
//                 ),
//               ),
//               dateTile("END DATE", endDate, false),
//             ],
//           ),
//         ],
//       ),
//     );
//   }

//   Widget dateTile(String label, DateTime? date, bool isStart) {
//     final bool hasDate = date != null;

//     return Expanded(
//       child: InkWell(
//         borderRadius: BorderRadius.circular(14),
//         onTap: () => pickDate(isStart),
//         child: Container(
//           padding: const EdgeInsets.symmetric(
//             horizontal: 12,
//             vertical: 12,
//           ),
//           decoration: BoxDecoration(
//             color: hasDate ? _tealSoft : const Color(0xFFF8FAF9),
//             borderRadius: BorderRadius.circular(14),
//             border: Border.all(
//               color: hasDate ? _teal : _line,
//               width: hasDate ? 1.2 : 1,
//             ),
//           ),
//           child: Row(
//             children: [
//               Icon(
//                 Icons.calendar_month_rounded,
//                 size: 20,
//                 color: hasDate ? _teal : _muted,
//               ),
//               const SizedBox(width: 9),
//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       label,
//                       style: const TextStyle(
//                         fontSize: 9.5,
//                         fontWeight: FontWeight.w700,
//                         letterSpacing: 0.6,
//                         color: _muted,
//                       ),
//                     ),
//                     const SizedBox(height: 3),
//                     Text(
//                       hasDate ? showDate(date) : "Select date",
//                       maxLines: 1,
//                       overflow: TextOverflow.ellipsis,
//                       style: TextStyle(
//                         fontSize: 13,
//                         fontWeight: FontWeight.w700,
//                         color: hasDate ? _ink : _muted,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }

//   // ============================================================
//   // UI: LEGEND
//   // ============================================================

//   Widget buildLegend(
//     Color fill,
//     Color border,
//     String label, {
//     bool check = false,
//   }) {
//     return Row(
//       mainAxisSize: MainAxisSize.min,
//       children: [
//         Container(
//           height: 16,
//           width: 16,
//           decoration: BoxDecoration(
//             color: fill,
//             borderRadius: BorderRadius.circular(5),
//             border: Border.all(color: border, width: 1.2),
//           ),
//           child: check
//               ? const Icon(Icons.check, color: Colors.white, size: 11)
//               : null,
//         ),
//         const SizedBox(width: 6),
//         Text(
//           label,
//           style: const TextStyle(
//             fontSize: 11.5,
//             fontWeight: FontWeight.w600,
//             color: _ink,
//           ),
//         ),
//       ],
//     );
//   }

//   Widget buildLegendRow() {
//     return Wrap(
//       spacing: 16,
//       runSpacing: 8,
//       children: [
//         buildLegend(_teal, _teal, "Selected", check: true),
//         buildLegend(_freeFill, _freeBorder, "Available"),
//         buildLegend(_classFill, _classBorder, "Class"),
//         buildLegend(
//           _rescheduleFill,
//           _rescheduleBorder,
//           "Re/Pre-schedule",
//         ),
//       ],
//     );
//   }

//   // ============================================================
//   // UI: GRID PIECES
//   // ============================================================

//   Widget buildDayHeader(String day) {
//     final bool daySelected = isDaySelected(day);

//     return GestureDetector(
//       behavior: HitTestBehavior.opaque,
//       onTap: () => selectDay(day),
//       child: Padding(
//         padding: const EdgeInsets.fromLTRB(2.5, 0, 2.5, 6),
//         child: AnimatedContainer(
//           duration: const Duration(milliseconds: 150),
//           padding: const EdgeInsets.symmetric(vertical: 9),
//           decoration: BoxDecoration(
//             color: daySelected ? _teal : _tealSoft,
//             borderRadius: BorderRadius.circular(10),
//           ),
//           child: Center(
//             child: FittedBox(
//               fit: BoxFit.scaleDown,
//               child: Row(
//                 mainAxisSize: MainAxisSize.min,
//                 children: [
//                   Text(
//                     day,
//                     style: TextStyle(
//                       fontSize: 11.5,
//                       fontWeight: FontWeight.w800,
//                       color: daySelected ? Colors.white : _teal,
//                     ),
//                   ),
//                   if (daySelected) ...[
//                     const SizedBox(width: 2),
//                     const Icon(
//                       Icons.check,
//                       size: 10,
//                       color: Colors.white,
//                     ),
//                   ],
//                 ],
//               ),
//             ),
//           ),
//         ),
//       ),
//     );
//   }

//   Widget buildTimeCell(String time) {
//     final bool timeSelected = isTimeSelected(time);

//     final parts = time.split("-");
//     final String start = parts.first.trim();
//     final String end = parts.length > 1 ? parts[1].trim() : "";

//     return GestureDetector(
//       behavior: HitTestBehavior.opaque,
//       onTap: () => selectTime(time),
//       child: Padding(
//         padding: const EdgeInsets.fromLTRB(0, 2.5, 4, 2.5),
//         child: AnimatedContainer(
//           duration: const Duration(milliseconds: 150),
//           padding: const EdgeInsets.symmetric(vertical: 5),
//           decoration: BoxDecoration(
//             color: timeSelected ? _tealSoft : Colors.transparent,
//             borderRadius: BorderRadius.circular(8),
//           ),
//           child: Column(
//             mainAxisSize: MainAxisSize.min,
//             children: [
//               Text(
//                 start,
//                 style: TextStyle(
//                   fontSize: 11,
//                   fontWeight: FontWeight.w800,
//                   color: timeSelected ? _teal : _ink,
//                 ),
//               ),
//               Text(
//                 end,
//                 style: const TextStyle(
//                   fontSize: 8.5,
//                   fontWeight: FontWeight.w600,
//                   color: _muted,
//                 ),
//               ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }

//   Widget buildSlot(String day, String time) {
//     final key = slotKey(day, time);
//     final String status = slotStatuses[key] ?? "green";
//     final bool booked = status == "red" || status == "yellow";
//     final bool selected = selectedSlots.contains(key);

//     Color fill;
//     Color border;
//     Widget? icon;

//     if (status == "red") {
//       fill = _classFill;
//       border = _classBorder;
//       icon = const Icon(
//         Icons.lock_outline,
//         color: _classIcon,
//         size: 14,
//       );
//     } else if (status == "yellow") {
//       fill = _rescheduleFill;
//       border = _rescheduleBorder;
//       icon = const Icon(
//         Icons.event_repeat,
//         color: _rescheduleIcon,
//         size: 14,
//       );
//     } else if (selected) {
//       fill = _teal;
//       border = _teal;
//       icon = const Icon(
//         Icons.check,
//         color: Colors.white,
//         size: 16,
//       );
//     } else {
//       fill = _freeFill;
//       border = _freeBorder;
//       icon = null;
//     }

//     return Padding(
//       padding: const EdgeInsets.all(2.5),
//       child: GestureDetector(
//         behavior: HitTestBehavior.opaque,
//         onTap: booked ? null : () => selectSlot(day, time),
//         child: AspectRatio(
//           aspectRatio: 1,
//           child: AnimatedContainer(
//             duration: const Duration(milliseconds: 150),
//             decoration: BoxDecoration(
//               color: fill,
//               borderRadius: BorderRadius.circular(9),
//               border: Border.all(color: border, width: 1.2),
//             ),
//             child: icon == null ? null : Center(child: icon),
//           ),
//         ),
//       ),
//     );
//   }

//   Widget buildScheduleCard() {
//     return Container(
//       padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(20),
//         border: Border.all(color: _line),
//         boxShadow: const [
//           BoxShadow(
//             color: Color(0x0A000000),
//             blurRadius: 12,
//             offset: Offset(0, 4),
//           ),
//         ],
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Padding(
//             padding: const EdgeInsets.symmetric(horizontal: 2),
//             child: Row(
//               children: [
//                 const Text(
//                   "Weekly schedule",
//                   style: TextStyle(
//                     fontSize: 15,
//                     fontWeight: FontWeight.w800,
//                     color: _ink,
//                   ),
//                 ),
//                 const SizedBox(width: 8),
//                 const Expanded(
//                   child: Text(
//                     "Tap a day or time to select all",
//                     textAlign: TextAlign.right,
//                     maxLines: 1,
//                     overflow: TextOverflow.ellipsis,
//                     style: TextStyle(
//                       fontSize: 10.5,
//                       color: _muted,
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ),
//           const SizedBox(height: 12),
//           Table(
//             defaultVerticalAlignment: TableCellVerticalAlignment.middle,
//             columnWidths: const {
//               0: FixedColumnWidth(46),
//               1: FlexColumnWidth(),
//               2: FlexColumnWidth(),
//               3: FlexColumnWidth(),
//               4: FlexColumnWidth(),
//               5: FlexColumnWidth(),
//               6: FlexColumnWidth(),
//               7: FlexColumnWidth(),
//             },
//             children: [
//               TableRow(
//                 children: [
//                   const SizedBox(),
//                   ...days.map(buildDayHeader),
//                 ],
//               ),
//               ...times.map((time) {
//                 return TableRow(
//                   children: [
//                     buildTimeCell(time),
//                     ...days.map((day) => buildSlot(day, time)),
//                   ],
//                 );
//               }),
//             ],
//           ),
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // UI: BOTTOM ACTION BAR
//   // ============================================================

//   Widget buildActionBar() {
//     return Container(
//       padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
//       decoration: const BoxDecoration(
//         color: Colors.white,
//         border: Border(top: BorderSide(color: _line)),
//       ),
//       child: Row(
//         children: [
//           Expanded(
//             child: OutlinedButton(
//               style: OutlinedButton.styleFrom(
//                 foregroundColor: _ink,
//                 side: const BorderSide(color: Color(0xFFCFDAD7)),
//                 padding: const EdgeInsets.symmetric(vertical: 15),
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(14),
//                 ),
//               ),
//               onPressed: saving ? null : clearAllSlots,
//               child: const Text(
//                 "Clear all",
//                 style: TextStyle(
//                   fontSize: 15,
//                   fontWeight: FontWeight.w700,
//                 ),
//               ),
//             ),
//           ),
//           const SizedBox(width: 12),
//           Expanded(
//             flex: 2,
//             child: ElevatedButton(
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: _teal,
//                 disabledBackgroundColor: _teal.withAlpha(150),
//                 elevation: 0,
//                 padding: const EdgeInsets.symmetric(vertical: 15),
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(14),
//                 ),
//               ),
//               onPressed: saving ? null : saveSchedule,
//               child: saving
//                   ? const SizedBox(
//                       height: 20,
//                       width: 20,
//                       child: CircularProgressIndicator(
//                         color: Colors.white,
//                         strokeWidth: 2.2,
//                       ),
//                     )
//                   : const Row(
//                       mainAxisAlignment: MainAxisAlignment.center,
//                       children: [
//                         Icon(
//                           Icons.check_circle_outline,
//                           color: Colors.white,
//                           size: 20,
//                         ),
//                         SizedBox(width: 8),
//                         Text(
//                           "Save schedule",
//                           style: TextStyle(
//                             color: Colors.white,
//                             fontSize: 15,
//                             fontWeight: FontWeight.w800,
//                           ),
//                         ),
//                       ],
//                     ),
//             ),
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
//       backgroundColor: _bg,

//       appBar: AppBar(
//         backgroundColor: Colors.white,
//         surfaceTintColor: Colors.transparent,
//         elevation: 0,
//         scrolledUnderElevation: 0,
//         leading: IconButton(
//           icon: const Icon(Icons.menu_rounded, color: _ink),
//           onPressed: () {
//             scaffoldKey.currentState?.openDrawer();
//           },
//         ),
//         centerTitle: true,

//         // FIX (overflow in the top bar):
//         // The title (logo + "House of Tutor") plus 4 action buttons was
//         // wider than the space AppBar gives the title on narrower phones,
//         // so the Row overflowed by a few pixels. The text is now Flexible
//         // (it shrinks / adds "..." instead of overflowing), the font and
//         // logo are slightly smaller, and the extra trailing SizedBox is
//         // removed so the title gets more room.
//         title: Row(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             Image.asset(
//               "assets/images/logo.png",
//               height: 26,
//               errorBuilder: (context, error, stackTrace) {
//                 return const Icon(
//                   Icons.school_rounded,
//                   color: _teal,
//                   size: 26,
//                 );
//               },
//             ),
//             const SizedBox(width: 6),
//             const Flexible(
//               child: Text(
//                 "House of Tutor",
//                 maxLines: 1,
//                 softWrap: false,
//                 overflow: TextOverflow.ellipsis,
//                 style: TextStyle(
//                   color: _ink,
//                   fontSize: 16,
//                   fontWeight: FontWeight.w800,
//                 ),
//               ),
//             ),
//           ],
//         ),
//         actions: [
//           IconButton(
//             tooltip: "Add friend",
//             icon: const Icon(
//               Icons.person_add_alt_1_outlined,
//               color: _ink,
//             ),
//             onPressed: openAddFriend,
//           ),
//           const ChatBadgeButton(color: _ink),
//           NotificationBell(
//             color: _ink,
//             onBeforeOpen: ensureStudentNotBlocked,
//           ),
//         ],
//         bottom: const PreferredSize(
//           preferredSize: Size.fromHeight(1),
//           child: Divider(
//             height: 1,
//             thickness: 1,
//             color: _line,
//           ),
//         ),
//       ),

//       // Drawer remains accessible so the student can open
//       // Edit Profile and submit an unblock request.
//       drawer: const StudentDrawer(),

//       body: loading
//           ? const Center(
//               child: CircularProgressIndicator(color: _teal),
//             )
//           : SafeArea(
//               child: Column(
//                 children: [
//                   Expanded(
//                     child: RefreshIndicator(
//                       color: _teal,
//                       onRefresh: () async {
//                         final blocked = await checkAccountBlockStatus();

//                         if (!blocked) {
//                           await fetchSchedule(silent: true);
//                         }
//                       },
//                       child: SingleChildScrollView(
//                         physics: const AlwaysScrollableScrollPhysics(),
//                         padding: const EdgeInsets.fromLTRB(
//                           16, 16, 16, 20,
//                         ),
//                         child: Column(
//                           crossAxisAlignment: CrossAxisAlignment.start,
//                           children: [
//                             buildSummaryCard(),
//                             const SizedBox(height: 16),
//                             StudentProgressSection(key: progressKey),

//                             const SizedBox(height: 22),

//                             // FAVOURITE TUTORS: the student's saved
//                             // tutors + "See all" (Favourite Tutors
//                             // screen). Updates live when a heart is
//                             // tapped anywhere in the app.
//                             const FavouriteTutorsSection(),

//                             const SizedBox(height: 22),

//                             buildSectionTitle(
//                               "Availability type",
//                               "Select your preferred learning schedule.",
//                             ),

//                             const SizedBox(height: 12),

//                             buildTypeSelector(),

//                             AnimatedSize(
//                               duration: const Duration(milliseconds: 220),
//                               curve: Curves.easeOut,
//                               alignment: Alignment.topCenter,
//                               child: isSpecificTime
//                                   ? Padding(
//                                       padding: const EdgeInsets.only(top: 16),
//                                       child: buildDateRange(),
//                                     )
//                                   : const SizedBox(
//                                       width: double.infinity,
//                                     ),
//                             ),

//                             const SizedBox(height: 22),

//                             buildLegendRow(),

//                             const SizedBox(height: 14),

//                             buildScheduleCard(),
//                           ],
//                         ),
//                       ),
//                     ),
//                   ),

//                   buildActionBar(),
//                 ],
//               ),
//             ),

//       bottomNavigationBar: Container(
//         decoration: const BoxDecoration(
//           border: Border(top: BorderSide(color: _line)),
//         ),
//         child: BottomNavigationBar(
//           currentIndex: selectedIndex,
//           type: BottomNavigationBarType.fixed,
//           backgroundColor: Colors.white,
//           elevation: 0,
//           selectedItemColor: _teal,
//           unselectedItemColor: const Color(0xFF93A5A1),
//           selectedLabelStyle: const TextStyle(
//             fontSize: 11.5,
//             fontWeight: FontWeight.w800,
//           ),
//           unselectedLabelStyle: const TextStyle(
//             fontSize: 11.5,
//             fontWeight: FontWeight.w600,
//           ),
//           onTap: onTapBottom,
//           items: const [
//             BottomNavigationBarItem(
//               icon: Icon(Icons.calendar_today_outlined),
//               activeIcon: Icon(Icons.calendar_today),
//               label: "Schedule",
//             ),
//             BottomNavigationBarItem(
//               icon: Icon(Icons.add_box_outlined),
//               activeIcon: Icon(Icons.add_box),
//               label: "Add courses",
//             ),
//             BottomNavigationBarItem(
//               icon: Icon(Icons.menu_book_outlined),
//               activeIcon: Icon(Icons.menu_book),
//               label: "My courses",
//             ),
//             BottomNavigationBarItem(
//               icon: Icon(Icons.class_outlined),
//               activeIcon: Icon(Icons.class_),
//               label: "Classes",
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }






































// // import 'package:house_of_tutor/StudentProgressSection.dart';
// // import 'dart:convert';
// // import 'package:flutter/material.dart';
// // import 'package:house_of_tutor/StudentAddCourses.dart';
// // import 'package:house_of_tutor/StudentAddFriend.dart';
// // import 'package:house_of_tutor/StudentAllClasses.dart';
// // import 'package:house_of_tutor/StudentCourses.dart';
// // import 'package:house_of_tutor/StudentDrawer.dart';
// // import 'package:house_of_tutor/NotificationBell.dart';
// // import 'package:house_of_tutor/ChatBadgeButton.dart';
// // import 'package:house_of_tutor/services/api_client.dart';

// // class StudentHome extends StatefulWidget {
// //   const StudentHome({super.key});

// //   @override
// //   State<StudentHome> createState() => _StudentHomeState();
// // }

// // class _StudentHomeState extends State<StudentHome> {
// //   // ============================================================
// //   // THEME COLORS
// //   // ============================================================

// //   static const Color _teal = Color(0xFF0F766E);
// //   static const Color _tealLight = Color(0xFF14998E);
// //   static const Color _tealSoft = Color(0xFFE6F4F1);
// //   static const Color _bg = Color(0xFFF4F7F6);
// //   static const Color _ink = Color(0xFF16302B);
// //   static const Color _muted = Color(0xFF6B7F7A);
// //   static const Color _line = Color(0xFFE3ECEA);

// //   static const Color _freeFill = Color(0xFFE8F5EE);
// //   static const Color _freeBorder = Color(0xFFBFE3CF);
// //   static const Color _classFill = Color(0xFFFDE8E8);
// //   static const Color _classBorder = Color(0xFFF6C4C4);
// //   static const Color _classIcon = Color(0xFFDC2626);
// //   static const Color _rescheduleFill = Color(0xFFFEF3D6);
// //   static const Color _rescheduleBorder = Color(0xFFF5DB9A);
// //   static const Color _rescheduleIcon = Color(0xFFB45309);

// //   // ============================================================
// //   // BASIC VARIABLES
// //   // ============================================================

// //   final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey<ScaffoldState>();
// //   final GlobalKey<StudentProgressSectionState> progressKey = GlobalKey<StudentProgressSectionState>();

// //   int selectedIndex = 0;

// //   bool loading = true;
// //   bool saving = false;

// //   // Blocked account status
// //   bool isBlocked = false;
// //   bool checkingBlockStatus = false;

// //   bool isSpecificTime = false;

// //   DateTime? startDate;
// //   DateTime? endDate;

// //   final List<String> days = [
// //     "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun",
// //   ];

// //   final List<String> times = [
// //     "8:00-9:00 am",
// //     "9:00-10:00 am",
// //     "10:00-11:00 am",
// //     "11:00-12:00 pm",
// //     "12:00-1:00 pm",
// //     "1:00-2:00 pm",
// //     "2:00-3:00 pm",
// //     "3:00-4:00 pm",
// //     "4:00-5:00 pm",
// //     "5:00-6:00 pm",
// //     "6:00-7:00 pm",
// //     "7:00-8:00 pm",
// //     "8:00-9:00 pm",
// //     "9:00-10:00 pm",
// //   ];

// //   static const List<String> _months = [
// //     "Jan", "Feb", "Mar", "Apr",
// //     "May", "Jun", "Jul", "Aug",
// //     "Sep", "Oct", "Nov", "Dec",
// //   ];

// //   final Map<String, String> slotStatuses = {};
// //   final Set<String> selectedSlots = {};

// //   // ============================================================
// //   // BLOCKED ACCOUNT HANDLING
// //   // ============================================================

// //   Future<bool> checkAccountBlockStatus({bool showPopup = false}) async {
// //     if (checkingBlockStatus) {
// //       return isBlocked;
// //     }

// //     checkingBlockStatus = true;

// //     try {
// //       final response = await ApiClient.get(
// //         "/api/Account/block-status",
// //       );

// //       dynamic decoded;

// //       try {
// //         decoded = await ApiClient.decodeJson(response);
// //       } catch (_) {
// //         decoded = null;
// //       }

// //       bool blocked = false;

// //       if (response.statusCode == 200 && decoded is Map) {
// //         blocked = decoded["blocked"] == true;
// //       } else if (response.statusCode == 403) {
// //         blocked = true;
// //       }

// //       if (!mounted) return blocked;

// //       setState(() {
// //         isBlocked = blocked;
// //       });

// //       if (blocked && showPopup) {
// //         showBlockedAccountDialog();
// //       }

// //       return blocked;
// //     } catch (e) {
// //       debugPrint("STUDENT BLOCK STATUS ERROR: $e");

// //       // If the status endpoint is unavailable, keep the
// //       // previously known status. Backend middleware remains
// //       // responsible for protecting restricted endpoints.
// //       return isBlocked;
// //     } finally {
// //       checkingBlockStatus = false;
// //     }
// //   }

// //   Future<bool> ensureStudentNotBlocked() async {
// //     final blocked = await checkAccountBlockStatus();

// //     if (blocked) {
// //       showBlockedAccountDialog();
// //       return false;
// //     }

// //     return true;
// //   }

// //   void showBlockedAccountDialog() {
// //     if (!mounted) return;

// //     // Prevent duplicate blocked dialogs.
// //     if (ModalRoute.of(context)?.isCurrent != true) return;

// //     showDialog(
// //       context: context,
// //       barrierDismissible: false,
// //       builder: (dialogContext) {
// //         return AlertDialog(
// //           shape: RoundedRectangleBorder(
// //             borderRadius: BorderRadius.circular(18),
// //           ),
// //           icon: const Icon(
// //             Icons.block_rounded,
// //             color: Colors.red,
// //             size: 45,
// //           ),
// //           title: const Text(
// //             "Account Blocked",
// //             textAlign: TextAlign.center,
// //             style: TextStyle(fontWeight: FontWeight.bold),
// //           ),
// //           content: const Text(
// //             "Your account is blocked by Admin. "
// //             "Please request the Admin to unblock your account.\n\n"
// //             "You can submit an unblock request from Edit Profile.",
// //             textAlign: TextAlign.center,
// //             style: TextStyle(
// //               fontSize: 14,
// //               height: 1.5,
// //             ),
// //           ),
// //           actionsAlignment: MainAxisAlignment.center,
// //           actions: [
// //             ElevatedButton(
// //               onPressed: () => Navigator.pop(dialogContext),
// //               style: ElevatedButton.styleFrom(
// //                 backgroundColor: _teal,
// //                 foregroundColor: Colors.white,
// //                 minimumSize: const Size(130, 44),
// //                 shape: RoundedRectangleBorder(
// //                   borderRadius: BorderRadius.circular(10),
// //                 ),
// //               ),
// //               child: const Text("OK"),
// //             ),
// //           ],
// //         );
// //       },
// //     );
// //   }

// //   // Call this when an API returns HTTP 403.
// //   Future<bool> handleBlockedResponse(int statusCode) async {
// //     if (statusCode != 403) return false;

// //     if (mounted) {
// //       setState(() {
// //         isBlocked = true;
// //       });
// //     }

// //     showBlockedAccountDialog();
// //     return true;
// //   }

// //   // ============================================================
// //   // HELPERS
// //   // ============================================================

// //   String normalizeDay(String day) {
// //     final value = day.trim().toLowerCase();

// //     if (value.startsWith("mon")) return "Mon";
// //     if (value.startsWith("tue")) return "Tue";
// //     if (value.startsWith("wed")) return "Wed";
// //     if (value.startsWith("thu")) return "Thu";
// //     if (value.startsWith("fri")) return "Fri";
// //     if (value.startsWith("sat")) return "Sat";
// //     if (value.startsWith("sun")) return "Sun";

// //     return day.trim();
// //   }

// //   String normalizeTime(String value) {
// //     return value
// //         .trim()
// //         .toLowerCase()
// //         .replaceAll("–", "-")
// //         .replaceAll("—", "-")
// //         .replaceAll(RegExp(r'\s+'), "");
// //   }

// //   String slotKey(String day, String time) {
// //     return "${normalizeDay(day)}_${normalizeTime(time)}";
// //   }

// //   String originalTimeLabel(String normalized) {
// //     for (final t in times) {
// //       if (normalizeTime(t) == normalized) return t;
// //     }
// //     return normalized;
// //   }

// //   String showDate(DateTime d) {
// //     return "${d.day.toString().padLeft(2, '0')} "
// //         "${_months[d.month - 1]} ${d.year}";
// //   }

// //   String apiDate(DateTime d) {
// //     final m = d.month.toString().padLeft(2, '0');
// //     final day = d.day.toString().padLeft(2, '0');
// //     return "${d.year}-$m-$day";
// //   }

// //   void showMessage(String message, {bool error = false}) {
// //     if (!mounted) return;

// //     ScaffoldMessenger.of(context)
// //       ..hideCurrentSnackBar()
// //       ..showSnackBar(
// //         SnackBar(
// //           content: Text(
// //             message,
// //             style: const TextStyle(fontWeight: FontWeight.w600),
// //           ),
// //           backgroundColor: error ? const Color(0xFFB91C1C) : _teal,
// //           behavior: SnackBarBehavior.floating,
// //           margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
// //           shape: RoundedRectangleBorder(
// //             borderRadius: BorderRadius.circular(12),
// //           ),
// //         ),
// //       );
// //   }

// //   bool isBookedSlot(String day, String time) {
// //     final status = slotStatuses[slotKey(day, time)] ?? "green";
// //     return status == "red" || status == "yellow";
// //   }

// //   bool isAvailableSlot(String day, String time) {
// //     return !isBookedSlot(day, time);
// //   }

// //   // ============================================================
// //   // COUNTS
// //   // ============================================================

// //   int get selectedCount => selectedSlots.length;

// //   int get freeCount {
// //     return slotStatuses.values.where((s) => s == "green").length;
// //   }

// //   int get bookedCount {
// //     return slotStatuses.values
// //         .where((s) => s == "red" || s == "yellow")
// //         .length;
// //   }

// //   // ============================================================
// //   // DAY / TIME SELECTION
// //   // ============================================================

// //   bool isDaySelected(String day) {
// //     final availableTimes = times.where(
// //       (time) => isAvailableSlot(day, time),
// //     );

// //     if (availableTimes.isEmpty) return false;

// //     return availableTimes.every(
// //       (time) => selectedSlots.contains(slotKey(day, time)),
// //     );
// //   }

// //   bool isTimeSelected(String time) {
// //     final availableDays = days.where(
// //       (day) => isAvailableSlot(day, time),
// //     );

// //     if (availableDays.isEmpty) return false;

// //     return availableDays.every(
// //       (day) => selectedSlots.contains(slotKey(day, time)),
// //     );
// //   }

// //   // ============================================================
// //   // INITIALIZE
// //   // ============================================================

// //   @override
// //   void initState() {
// //     super.initState();
// //     initializeStudentHome();
// //   }

// //   Future<void> initializeStudentHome() async {
// //     final blocked = await checkAccountBlockStatus();

// //     if (!mounted) return;

// //     if (blocked) {
// //       setState(() {
// //         loading = false;
// //         slotStatuses.clear();
// //         selectedSlots.clear();
// //       });
// //       return;
// //     }

// //     await fetchSchedule();
// //   }

// //   // ============================================================
// //   // FETCH STUDENT SCHEDULE
// //   // ============================================================

// //   Future<void> fetchSchedule({bool silent = false}) async {
// //     if (!mounted) return;

// //     // Keep dashboard visible, but don't call restricted API.
// //     if (isBlocked) {
// //       if (mounted && !silent) {
// //         setState(() => loading = false);
// //       }
// //       return;
// //     }

// //     if (!silent) {
// //       setState(() {
// //         loading = true;
// //       });
// //     }

// //     try {
// //       final response = await ApiClient.get(
// //         "/api/Student/get-student-schedules",
// //       );

// //       if (response.statusCode == 403) {
// //         await handleBlockedResponse(response.statusCode);

// //         if (mounted) {
// //           setState(() => loading = false);
// //         }
// //         return;
// //       }

// //       if (response.statusCode == 200) {
// //         final data = jsonDecode(utf8.decode(response.bodyBytes));

// //         final Map<String, String> loadedStatuses = {};
// //         final Set<String> loadedSelected = {};

// //         bool loadedSpecific = false;
// //         DateTime? loadedStart;
// //         DateTime? loadedEnd;

// //         if (data is List) {
// //           for (var item in data) {
// //             if (item is! Map) continue;

// //             final day = normalizeDay(item["day"]?.toString() ?? "");
// //             final time = normalizeTime(item["time"]?.toString() ?? "");

// //             if (day.isEmpty || time.isEmpty) continue;

// //             final key = slotKey(day, time);

// //             String status =
// //                 item["slot_status"]?.toString().toLowerCase() ?? "green";

// //             if (!["green", "red", "yellow"].contains(status)) {
// //               status = "green";
// //             }

// //             loadedStatuses[key] = status;

// //             if (status == "green") {
// //               loadedSelected.add(key);
// //             }

// //             final type = item["type"]?.toString().toLowerCase() ?? "";

// //             if (type.contains("specific")) {
// //               loadedSpecific = true;
// //             }

// //             if (item["startDate"] != null) {
// //               loadedStart = DateTime.tryParse(
// //                 item["startDate"].toString(),
// //               );
// //             }

// //             if (item["endDate"] != null) {
// //               loadedEnd = DateTime.tryParse(
// //                 item["endDate"].toString(),
// //               );
// //             }
// //           }
// //         }

// //         if (!mounted) return;

// //         setState(() {
// //           slotStatuses
// //             ..clear()
// //             ..addAll(loadedStatuses);

// //           selectedSlots
// //             ..clear()
// //             ..addAll(loadedSelected);

// //           isSpecificTime = loadedSpecific;
// //           startDate = loadedStart;
// //           endDate = loadedEnd;
// //           loading = false;
// //         });
// //       } else {
// //         showMessage(
// //           "Unable to load schedule (${response.statusCode})",
// //           error: true,
// //         );
// //       }
// //     } catch (e) {
// //       showMessage("Error: $e", error: true);
// //     } finally {
// //       if (mounted && !silent) {
// //         setState(() {
// //           loading = false;
// //         });
// //       }
// //     }
// //   }

// //   // ============================================================
// //   // SAVE STUDENT SCHEDULE
// //   // ============================================================

// //   Future<void> saveSchedule() async {
// //     if (!await ensureStudentNotBlocked()) return;

// //     if (saving) return;

// //     if (selectedSlots.isEmpty) {
// //       showMessage("Please select available schedule slots");
// //       return;
// //     }

// //     if (isSpecificTime) {
// //       if (startDate == null || endDate == null) {
// //         showMessage("Please select start and end date");
// //         return;
// //       }

// //       if (endDate!.isBefore(startDate!)) {
// //         showMessage("End date cannot be before start date");
// //         return;
// //       }
// //     }

// //     setState(() {
// //       saving = true;
// //     });

// //     try {
// //       final List<Map<String, dynamic>> slots = [];

// //       for (final key in selectedSlots) {
// //         final index = key.indexOf("_");

// //         if (index == -1) continue;

// //         slots.add({
// //           "day": key.substring(0, index),
// //           "time": originalTimeLabel(key.substring(index + 1)),
// //         });
// //       }

// //       final Map<String, dynamic> body = {
// //         "availabilityType": isSpecificTime ? "specific" : "full",
// //         "startDate": isSpecificTime && startDate != null
// //             ? apiDate(startDate!)
// //             : null,
// //         "endDate": isSpecificTime && endDate != null
// //             ? apiDate(endDate!)
// //             : null,
// //         "slots": slots,
// //       };

// //       final response = await ApiClient.post(
// //         "/api/Student/save-student-schedule",
// //         body,
// //       );

// //       if (response.statusCode == 403) {
// //         await handleBlockedResponse(response.statusCode);
// //         return;
// //       }

// //       if (response.statusCode == 200) {
// //         showMessage("Schedule saved successfully");
// //         await fetchSchedule(silent: true);
// //         await progressKey.currentState?.refresh();
// //       } else {
// //         String errorMessage = "Save failed";

// //         try {
// //           final data = jsonDecode(utf8.decode(response.bodyBytes));

// //           if (data is Map) {
// //             errorMessage = data["error"]?.toString() ??
// //                 data["message"]?.toString() ??
// //                 "Save failed";
// //           }
// //         } catch (_) {
// //           if (response.body.isNotEmpty) {
// //             errorMessage = response.body;
// //           }
// //         }

// //         showMessage(errorMessage, error: true);
// //       }
// //     } catch (e) {
// //       showMessage("Error: $e", error: true);
// //     } finally {
// //       if (mounted) {
// //         setState(() {
// //           saving = false;
// //         });
// //       }
// //     }
// //   }

// //   // ============================================================
// //   // DATE PICKER
// //   // ============================================================

// //   Future<void> pickDate(bool isStart) async {
// //     if (!await ensureStudentNotBlocked()) return;
// //     if (saving) return;

// //     final now = DateTime.now();
// //     final today = DateTime(now.year, now.month, now.day);

// //     DateTime first = isStart ? today : (startDate ?? today);
// //     final DateTime initial = (isStart ? startDate : endDate) ?? first;

// //     if (initial.isBefore(first)) {
// //       first = initial;
// //     }

// //     final picked = await showDatePicker(
// //       context: context,
// //       initialDate: initial,
// //       firstDate: first,
// //       lastDate: DateTime(2035),
// //       builder: (context, child) {
// //         return Theme(
// //           data: Theme.of(context).copyWith(
// //             colorScheme: const ColorScheme.light(
// //               primary: _teal,
// //               onPrimary: Colors.white,
// //               surface: Colors.white,
// //               onSurface: _ink,
// //             ),
// //           ),
// //           child: child!,
// //         );
// //       },
// //     );

// //     if (picked == null || !mounted) return;

// //     setState(() {
// //       if (isStart) {
// //         startDate = picked;

// //         if (endDate != null && endDate!.isBefore(picked)) {
// //           endDate = null;
// //         }
// //       } else {
// //         endDate = picked;
// //       }
// //     });
// //   }

// //   // ============================================================
// //   // SELECTION ACTIONS
// //   // ============================================================

// //   Future<void> selectSlot(String day, String time) async {
// //     if (!await ensureStudentNotBlocked()) return;
// //     if (saving) return;

// //     if (!isAvailableSlot(day, time)) return;

// //     final key = slotKey(day, time);

// //     setState(() {
// //       if (selectedSlots.contains(key)) {
// //         selectedSlots.remove(key);
// //       } else {
// //         selectedSlots.add(key);
// //       }
// //     });
// //   }

// //   Future<void> selectDay(String day) async {
// //     if (!await ensureStudentNotBlocked()) return;
// //     if (saving) return;

// //     final availableTimes = times
// //         .where((time) => isAvailableSlot(day, time))
// //         .toList();

// //     if (availableTimes.isEmpty) return;

// //     final allSelected = availableTimes.every(
// //       (time) => selectedSlots.contains(slotKey(day, time)),
// //     );

// //     setState(() {
// //       for (final time in availableTimes) {
// //         final key = slotKey(day, time);

// //         if (allSelected) {
// //           selectedSlots.remove(key);
// //         } else {
// //           selectedSlots.add(key);
// //         }
// //       }
// //     });
// //   }

// //   Future<void> selectTime(String time) async {
// //     if (!await ensureStudentNotBlocked()) return;
// //     if (saving) return;

// //     final availableDays = days
// //         .where((day) => isAvailableSlot(day, time))
// //         .toList();

// //     if (availableDays.isEmpty) return;

// //     final allSelected = availableDays.every(
// //       (day) => selectedSlots.contains(slotKey(day, time)),
// //     );

// //     setState(() {
// //       for (final day in availableDays) {
// //         final key = slotKey(day, time);

// //         if (allSelected) {
// //           selectedSlots.remove(key);
// //         } else {
// //           selectedSlots.add(key);
// //         }
// //       }
// //     });
// //   }

// //   Future<void> clearAllSlots() async {
// //     if (!await ensureStudentNotBlocked()) return;
// //     if (saving) return;

// //     setState(() {
// //       selectedSlots.clear();
// //       startDate = null;
// //       endDate = null;
// //     });
// //   }

// //   Future<void> changeAvailabilityType(bool value) async {
// //     if (!await ensureStudentNotBlocked()) return;
// //     if (saving) return;

// //     setState(() {
// //       isSpecificTime = value;
// //     });
// //   }

// //   // ============================================================
// //   // NAVIGATION
// //   // ============================================================

// //   Future<void> openPage(int index, Widget page) async {
// //     if (!await ensureStudentNotBlocked()) return;

// //     if (!mounted) return;

// //     setState(() {
// //       selectedIndex = index;
// //     });

// //     await Navigator.push(
// //       context,
// //       MaterialPageRoute(builder: (context) => page),
// //     );

// //     if (mounted) {
// //       setState(() {
// //         selectedIndex = 0;
// //       });
// //     }
// //   }

// //   Future<void> onTapBottom(int index) async {
// //     if (index == 0) return;

// //     if (!await ensureStudentNotBlocked()) return;

// //     if (index == 1) {
// //       await openPage(1, const StudentAddCourses());
// //     } else if (index == 2) {
// //       await openPage(2, const StudentCourses());
// //     } else if (index == 3) {
// //       await openPage(3, const StudentAllClasses());
// //     }
// //   }

// //   Future<void> openAddFriend() async {
// //     if (!await ensureStudentNotBlocked()) return;

// //     if (!mounted) return;

// //     Navigator.push(
// //       context,
// //       MaterialPageRoute(
// //         builder: (context) => const StudentAddFriend(),
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // UI: SUMMARY CARD
// //   // ============================================================

// //   Widget buildSummaryCard() {
// //     return ClipRRect(
// //       borderRadius: BorderRadius.circular(22),
// //       child: Container(
// //         width: double.infinity,
// //         decoration: const BoxDecoration(
// //           gradient: LinearGradient(
// //             colors: [_teal, _tealLight],
// //             begin: Alignment.topLeft,
// //             end: Alignment.bottomRight,
// //           ),
// //         ),
// //         child: Stack(
// //           children: [
// //             Positioned(
// //               right: -30,
// //               top: -30,
// //               child: Container(
// //                 height: 110,
// //                 width: 110,
// //                 decoration: const BoxDecoration(
// //                   shape: BoxShape.circle,
// //                   color: Color(0x14FFFFFF),
// //                 ),
// //               ),
// //             ),
// //             Positioned(
// //               right: 40,
// //               bottom: -40,
// //               child: Container(
// //                 height: 90,
// //                 width: 90,
// //                 decoration: const BoxDecoration(
// //                   shape: BoxShape.circle,
// //                   color: Color(0x0FFFFFFF),
// //                 ),
// //               ),
// //             ),
// //             Padding(
// //               padding: const EdgeInsets.all(18),
// //               child: Column(
// //                 crossAxisAlignment: CrossAxisAlignment.start,
// //                 children: [
// //                   Row(
// //                     children: [
// //                       Expanded(
// //                         child: Column(
// //                           crossAxisAlignment: CrossAxisAlignment.start,
// //                           children: const [
// //                             Text(
// //                               "MY AVAILABILITY",
// //                               style: TextStyle(
// //                                 color: Color(0xB3FFFFFF),
// //                                 fontSize: 10.5,
// //                                 fontWeight: FontWeight.w700,
// //                                 letterSpacing: 1.2,
// //                               ),
// //                             ),
// //                             SizedBox(height: 4),
// //                             Text(
// //                               "Manage your schedule",
// //                               style: TextStyle(
// //                                 color: Colors.white,
// //                                 fontSize: 21,
// //                                 fontWeight: FontWeight.w800,
// //                                 letterSpacing: -0.3,
// //                               ),
// //                             ),
// //                           ],
// //                         ),
// //                       ),
// //                       Container(
// //                         padding: const EdgeInsets.symmetric(
// //                           horizontal: 10,
// //                           vertical: 6,
// //                         ),
// //                         decoration: BoxDecoration(
// //                           color: const Color(0x2EFFFFFF),
// //                           borderRadius: BorderRadius.circular(20),
// //                         ),
// //                         child: Row(
// //                           mainAxisSize: MainAxisSize.min,
// //                           children: [
// //                             Icon(
// //                               isSpecificTime
// //                                   ? Icons.date_range_rounded
// //                                   : Icons.all_inclusive_rounded,
// //                               color: Colors.white,
// //                               size: 14,
// //                             ),
// //                             const SizedBox(width: 5),
// //                             Text(
// //                               isSpecificTime ? "Specific" : "Full Time",
// //                               style: const TextStyle(
// //                                 color: Colors.white,
// //                                 fontSize: 11,
// //                                 fontWeight: FontWeight.w700,
// //                               ),
// //                             ),
// //                           ],
// //                         ),
// //                       ),
// //                     ],
// //                   ),
// //                   const SizedBox(height: 6),
// //                   const Text(
// //                     "Choose the time slots you are free to learn.",
// //                     style: TextStyle(
// //                       color: Color(0xCCFFFFFF),
// //                       fontSize: 12.5,
// //                     ),
// //                   ),
// //                   const SizedBox(height: 16),
// //                   Container(
// //                     padding: const EdgeInsets.symmetric(vertical: 12),
// //                     decoration: BoxDecoration(
// //                       color: const Color(0x26FFFFFF),
// //                       borderRadius: BorderRadius.circular(14),
// //                     ),
// //                     child: Row(
// //                       children: [
// //                         buildStat(selectedCount, "Selected"),
// //                         buildStatDivider(),
// //                         buildStat(freeCount, "Free"),
// //                         buildStatDivider(),
// //                         buildStat(bookedCount, "Booked"),
// //                       ],
// //                     ),
// //                   ),
// //                 ],
// //               ),
// //             ),
// //           ],
// //         ),
// //       ),
// //     );
// //   }

// //   Widget buildStat(int value, String label) {
// //     return Expanded(
// //       child: Column(
// //         children: [
// //           Text(
// //             "$value",
// //             style: const TextStyle(
// //               color: Colors.white,
// //               fontSize: 20,
// //               fontWeight: FontWeight.w800,
// //             ),
// //           ),
// //           const SizedBox(height: 2),
// //           Text(
// //             label,
// //             style: const TextStyle(
// //               color: Color(0xB3FFFFFF),
// //               fontSize: 11,
// //               fontWeight: FontWeight.w600,
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget buildStatDivider() {
// //     return Container(
// //       width: 1,
// //       height: 28,
// //       color: const Color(0x33FFFFFF),
// //     );
// //   }

// //   // ============================================================
// //   // UI: SECTION TITLE
// //   // ============================================================

// //   Widget buildSectionTitle(String title, String subtitle) {
// //     return Column(
// //       crossAxisAlignment: CrossAxisAlignment.start,
// //       children: [
// //         Text(
// //           title,
// //           style: const TextStyle(
// //             fontSize: 15.5,
// //             fontWeight: FontWeight.w800,
// //             color: _ink,
// //           ),
// //         ),
// //         const SizedBox(height: 3),
// //         Text(
// //           subtitle,
// //           style: const TextStyle(
// //             fontSize: 12,
// //             color: _muted,
// //           ),
// //         ),
// //       ],
// //     );
// //   }

// //   // ============================================================
// //   // UI: AVAILABILITY TYPE
// //   // ============================================================

// //   Widget buildTypeSelector() {
// //     return Container(
// //       padding: const EdgeInsets.all(5),
// //       decoration: BoxDecoration(
// //         color: const Color(0xFFE6EEEC),
// //         borderRadius: BorderRadius.circular(16),
// //       ),
// //       child: Row(
// //         children: [
// //           typeOption("Specific Time", Icons.date_range_rounded, true),
// //           typeOption("Full Time", Icons.all_inclusive_rounded, false),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget typeOption(String label, IconData icon, bool value) {
// //     final bool selected = isSpecificTime == value;

// //     return Expanded(
// //       child: GestureDetector(
// //         behavior: HitTestBehavior.opaque,
// //         onTap: saving ? null : () => changeAvailabilityType(value),
// //         child: AnimatedContainer(
// //           duration: const Duration(milliseconds: 200),
// //           padding: const EdgeInsets.symmetric(vertical: 13),
// //           decoration: BoxDecoration(
// //             color: selected ? Colors.white : Colors.transparent,
// //             borderRadius: BorderRadius.circular(12),
// //             boxShadow: selected
// //                 ? const [
// //                     BoxShadow(
// //                       color: Color(0x14000000),
// //                       blurRadius: 8,
// //                       offset: Offset(0, 2),
// //                     ),
// //                   ]
// //                 : const [],
// //           ),
// //           child: Row(
// //             mainAxisAlignment: MainAxisAlignment.center,
// //             children: [
// //               Icon(
// //                 icon,
// //                 size: 18,
// //                 color: selected ? _teal : _muted,
// //               ),
// //               const SizedBox(width: 7),
// //               Flexible(
// //                 child: Text(
// //                   label,
// //                   maxLines: 1,
// //                   overflow: TextOverflow.ellipsis,
// //                   style: TextStyle(
// //                     fontSize: 13,
// //                     fontWeight: FontWeight.w800,
// //                     color: selected ? _teal : _muted,
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           ),
// //         ),
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // UI: DATE RANGE
// //   // ============================================================

// //   Widget buildDateRange() {
// //     int? totalDays;

// //     if (startDate != null && endDate != null) {
// //       totalDays = endDate!.difference(startDate!).inDays + 1;
// //     }

// //     return Container(
// //       width: double.infinity,
// //       padding: const EdgeInsets.all(14),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(18),
// //         border: Border.all(color: _line),
// //       ),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Row(
// //             children: [
// //               Expanded(
// //                 child: buildSectionTitle(
// //                   "Date range",
// //                   "Set the period for this availability.",
// //                 ),
// //               ),
// //               if (totalDays != null)
// //                 Container(
// //                   padding: const EdgeInsets.symmetric(
// //                     horizontal: 10,
// //                     vertical: 5,
// //                   ),
// //                   decoration: BoxDecoration(
// //                     color: _tealSoft,
// //                     borderRadius: BorderRadius.circular(20),
// //                   ),
// //                   child: Text(
// //                     totalDays == 1 ? "1 day" : "$totalDays days",
// //                     style: const TextStyle(
// //                       fontSize: 11.5,
// //                       fontWeight: FontWeight.w800,
// //                       color: _teal,
// //                     ),
// //                   ),
// //                 ),
// //             ],
// //           ),
// //           const SizedBox(height: 12),
// //           Row(
// //             children: [
// //               dateTile("START DATE", startDate, true),
// //               const Padding(
// //                 padding: EdgeInsets.symmetric(horizontal: 8),
// //                 child: Icon(
// //                   Icons.arrow_forward_rounded,
// //                   size: 18,
// //                   color: _muted,
// //                 ),
// //               ),
// //               dateTile("END DATE", endDate, false),
// //             ],
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   Widget dateTile(String label, DateTime? date, bool isStart) {
// //     final bool hasDate = date != null;

// //     return Expanded(
// //       child: InkWell(
// //         borderRadius: BorderRadius.circular(14),
// //         onTap: () => pickDate(isStart),
// //         child: Container(
// //           padding: const EdgeInsets.symmetric(
// //             horizontal: 12,
// //             vertical: 12,
// //           ),
// //           decoration: BoxDecoration(
// //             color: hasDate ? _tealSoft : const Color(0xFFF8FAF9),
// //             borderRadius: BorderRadius.circular(14),
// //             border: Border.all(
// //               color: hasDate ? _teal : _line,
// //               width: hasDate ? 1.2 : 1,
// //             ),
// //           ),
// //           child: Row(
// //             children: [
// //               Icon(
// //                 Icons.calendar_month_rounded,
// //                 size: 20,
// //                 color: hasDate ? _teal : _muted,
// //               ),
// //               const SizedBox(width: 9),
// //               Expanded(
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Text(
// //                       label,
// //                       style: const TextStyle(
// //                         fontSize: 9.5,
// //                         fontWeight: FontWeight.w700,
// //                         letterSpacing: 0.6,
// //                         color: _muted,
// //                       ),
// //                     ),
// //                     const SizedBox(height: 3),
// //                     Text(
// //                       hasDate ? showDate(date) : "Select date",
// //                       maxLines: 1,
// //                       overflow: TextOverflow.ellipsis,
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         fontWeight: FontWeight.w700,
// //                         color: hasDate ? _ink : _muted,
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //             ],
// //           ),
// //         ),
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // UI: LEGEND
// //   // ============================================================

// //   Widget buildLegend(
// //     Color fill,
// //     Color border,
// //     String label, {
// //     bool check = false,
// //   }) {
// //     return Row(
// //       mainAxisSize: MainAxisSize.min,
// //       children: [
// //         Container(
// //           height: 16,
// //           width: 16,
// //           decoration: BoxDecoration(
// //             color: fill,
// //             borderRadius: BorderRadius.circular(5),
// //             border: Border.all(color: border, width: 1.2),
// //           ),
// //           child: check
// //               ? const Icon(Icons.check, color: Colors.white, size: 11)
// //               : null,
// //         ),
// //         const SizedBox(width: 6),
// //         Text(
// //           label,
// //           style: const TextStyle(
// //             fontSize: 11.5,
// //             fontWeight: FontWeight.w600,
// //             color: _ink,
// //           ),
// //         ),
// //       ],
// //     );
// //   }

// //   Widget buildLegendRow() {
// //     return Wrap(
// //       spacing: 16,
// //       runSpacing: 8,
// //       children: [
// //         buildLegend(_teal, _teal, "Selected", check: true),
// //         buildLegend(_freeFill, _freeBorder, "Available"),
// //         buildLegend(_classFill, _classBorder, "Class"),
// //         buildLegend(
// //           _rescheduleFill,
// //           _rescheduleBorder,
// //           "Re/Pre-schedule",
// //         ),
// //       ],
// //     );
// //   }

// //   // ============================================================
// //   // UI: GRID PIECES
// //   // ============================================================

// //   Widget buildDayHeader(String day) {
// //     final bool daySelected = isDaySelected(day);

// //     return GestureDetector(
// //       behavior: HitTestBehavior.opaque,
// //       onTap: () => selectDay(day),
// //       child: Padding(
// //         padding: const EdgeInsets.fromLTRB(2.5, 0, 2.5, 6),
// //         child: AnimatedContainer(
// //           duration: const Duration(milliseconds: 150),
// //           padding: const EdgeInsets.symmetric(vertical: 9),
// //           decoration: BoxDecoration(
// //             color: daySelected ? _teal : _tealSoft,
// //             borderRadius: BorderRadius.circular(10),
// //           ),
// //           child: Center(
// //             child: FittedBox(
// //               fit: BoxFit.scaleDown,
// //               child: Row(
// //                 mainAxisSize: MainAxisSize.min,
// //                 children: [
// //                   Text(
// //                     day,
// //                     style: TextStyle(
// //                       fontSize: 11.5,
// //                       fontWeight: FontWeight.w800,
// //                       color: daySelected ? Colors.white : _teal,
// //                     ),
// //                   ),
// //                   if (daySelected) ...[
// //                     const SizedBox(width: 2),
// //                     const Icon(
// //                       Icons.check,
// //                       size: 10,
// //                       color: Colors.white,
// //                     ),
// //                   ],
// //                 ],
// //               ),
// //             ),
// //           ),
// //         ),
// //       ),
// //     );
// //   }

// //   Widget buildTimeCell(String time) {
// //     final bool timeSelected = isTimeSelected(time);

// //     final parts = time.split("-");
// //     final String start = parts.first.trim();
// //     final String end = parts.length > 1 ? parts[1].trim() : "";

// //     return GestureDetector(
// //       behavior: HitTestBehavior.opaque,
// //       onTap: () => selectTime(time),
// //       child: Padding(
// //         padding: const EdgeInsets.fromLTRB(0, 2.5, 4, 2.5),
// //         child: AnimatedContainer(
// //           duration: const Duration(milliseconds: 150),
// //           padding: const EdgeInsets.symmetric(vertical: 5),
// //           decoration: BoxDecoration(
// //             color: timeSelected ? _tealSoft : Colors.transparent,
// //             borderRadius: BorderRadius.circular(8),
// //           ),
// //           child: Column(
// //             mainAxisSize: MainAxisSize.min,
// //             children: [
// //               Text(
// //                 start,
// //                 style: TextStyle(
// //                   fontSize: 11,
// //                   fontWeight: FontWeight.w800,
// //                   color: timeSelected ? _teal : _ink,
// //                 ),
// //               ),
// //               Text(
// //                 end,
// //                 style: const TextStyle(
// //                   fontSize: 8.5,
// //                   fontWeight: FontWeight.w600,
// //                   color: _muted,
// //                 ),
// //               ),
// //             ],
// //           ),
// //         ),
// //       ),
// //     );
// //   }

// //   Widget buildSlot(String day, String time) {
// //     final key = slotKey(day, time);
// //     final String status = slotStatuses[key] ?? "green";
// //     final bool booked = status == "red" || status == "yellow";
// //     final bool selected = selectedSlots.contains(key);

// //     Color fill;
// //     Color border;
// //     Widget? icon;

// //     if (status == "red") {
// //       fill = _classFill;
// //       border = _classBorder;
// //       icon = const Icon(
// //         Icons.lock_outline,
// //         color: _classIcon,
// //         size: 14,
// //       );
// //     } else if (status == "yellow") {
// //       fill = _rescheduleFill;
// //       border = _rescheduleBorder;
// //       icon = const Icon(
// //         Icons.event_repeat,
// //         color: _rescheduleIcon,
// //         size: 14,
// //       );
// //     } else if (selected) {
// //       fill = _teal;
// //       border = _teal;
// //       icon = const Icon(
// //         Icons.check,
// //         color: Colors.white,
// //         size: 16,
// //       );
// //     } else {
// //       fill = _freeFill;
// //       border = _freeBorder;
// //       icon = null;
// //     }

// //     return Padding(
// //       padding: const EdgeInsets.all(2.5),
// //       child: GestureDetector(
// //         behavior: HitTestBehavior.opaque,
// //         onTap: booked ? null : () => selectSlot(day, time),
// //         child: AspectRatio(
// //           aspectRatio: 1,
// //           child: AnimatedContainer(
// //             duration: const Duration(milliseconds: 150),
// //             decoration: BoxDecoration(
// //               color: fill,
// //               borderRadius: BorderRadius.circular(9),
// //               border: Border.all(color: border, width: 1.2),
// //             ),
// //             child: icon == null ? null : Center(child: icon),
// //           ),
// //         ),
// //       ),
// //     );
// //   }

// //   Widget buildScheduleCard() {
// //     return Container(
// //       padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(20),
// //         border: Border.all(color: _line),
// //         boxShadow: const [
// //           BoxShadow(
// //             color: Color(0x0A000000),
// //             blurRadius: 12,
// //             offset: Offset(0, 4),
// //           ),
// //         ],
// //       ),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Padding(
// //             padding: const EdgeInsets.symmetric(horizontal: 2),
// //             child: Row(
// //               children: [
// //                 const Text(
// //                   "Weekly schedule",
// //                   style: TextStyle(
// //                     fontSize: 15,
// //                     fontWeight: FontWeight.w800,
// //                     color: _ink,
// //                   ),
// //                 ),
// //                 const SizedBox(width: 8),
// //                 const Expanded(
// //                   child: Text(
// //                     "Tap a day or time to select all",
// //                     textAlign: TextAlign.right,
// //                     maxLines: 1,
// //                     overflow: TextOverflow.ellipsis,
// //                     style: TextStyle(
// //                       fontSize: 10.5,
// //                       color: _muted,
// //                     ),
// //                   ),
// //                 ),
// //               ],
// //             ),
// //           ),
// //           const SizedBox(height: 12),
// //           Table(
// //             defaultVerticalAlignment: TableCellVerticalAlignment.middle,
// //             columnWidths: const {
// //               0: FixedColumnWidth(46),
// //               1: FlexColumnWidth(),
// //               2: FlexColumnWidth(),
// //               3: FlexColumnWidth(),
// //               4: FlexColumnWidth(),
// //               5: FlexColumnWidth(),
// //               6: FlexColumnWidth(),
// //               7: FlexColumnWidth(),
// //             },
// //             children: [
// //               TableRow(
// //                 children: [
// //                   const SizedBox(),
// //                   ...days.map(buildDayHeader),
// //                 ],
// //               ),
// //               ...times.map((time) {
// //                 return TableRow(
// //                   children: [
// //                     buildTimeCell(time),
// //                     ...days.map((day) => buildSlot(day, time)),
// //                   ],
// //                 );
// //               }),
// //             ],
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // UI: BOTTOM ACTION BAR
// //   // ============================================================

// //   Widget buildActionBar() {
// //     return Container(
// //       padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
// //       decoration: const BoxDecoration(
// //         color: Colors.white,
// //         border: Border(top: BorderSide(color: _line)),
// //       ),
// //       child: Row(
// //         children: [
// //           Expanded(
// //             child: OutlinedButton(
// //               style: OutlinedButton.styleFrom(
// //                 foregroundColor: _ink,
// //                 side: const BorderSide(color: Color(0xFFCFDAD7)),
// //                 padding: const EdgeInsets.symmetric(vertical: 15),
// //                 shape: RoundedRectangleBorder(
// //                   borderRadius: BorderRadius.circular(14),
// //                 ),
// //               ),
// //               onPressed: saving ? null : clearAllSlots,
// //               child: const Text(
// //                 "Clear all",
// //                 style: TextStyle(
// //                   fontSize: 15,
// //                   fontWeight: FontWeight.w700,
// //                 ),
// //               ),
// //             ),
// //           ),
// //           const SizedBox(width: 12),
// //           Expanded(
// //             flex: 2,
// //             child: ElevatedButton(
// //               style: ElevatedButton.styleFrom(
// //                 backgroundColor: _teal,
// //                 disabledBackgroundColor: _teal.withAlpha(150),
// //                 elevation: 0,
// //                 padding: const EdgeInsets.symmetric(vertical: 15),
// //                 shape: RoundedRectangleBorder(
// //                   borderRadius: BorderRadius.circular(14),
// //                 ),
// //               ),
// //               onPressed: saving ? null : saveSchedule,
// //               child: saving
// //                   ? const SizedBox(
// //                       height: 20,
// //                       width: 20,
// //                       child: CircularProgressIndicator(
// //                         color: Colors.white,
// //                         strokeWidth: 2.2,
// //                       ),
// //                     )
// //                   : const Row(
// //                       mainAxisAlignment: MainAxisAlignment.center,
// //                       children: [
// //                         Icon(
// //                           Icons.check_circle_outline,
// //                           color: Colors.white,
// //                           size: 20,
// //                         ),
// //                         SizedBox(width: 8),
// //                         Text(
// //                           "Save schedule",
// //                           style: TextStyle(
// //                             color: Colors.white,
// //                             fontSize: 15,
// //                             fontWeight: FontWeight.w800,
// //                           ),
// //                         ),
// //                       ],
// //                     ),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // BUILD
// //   // ============================================================

// //   @override
// //   Widget build(BuildContext context) {
// //     return Scaffold(
// //       key: scaffoldKey,
// //       backgroundColor: _bg,

// //       appBar: AppBar(
// //         backgroundColor: Colors.white,
// //         surfaceTintColor: Colors.transparent,
// //         elevation: 0,
// //         scrolledUnderElevation: 0,
// //         leading: IconButton(
// //           icon: const Icon(Icons.menu_rounded, color: _ink),
// //           onPressed: () {
// //             scaffoldKey.currentState?.openDrawer();
// //           },
// //         ),
// //         centerTitle: true,

// //         // FIX (overflow in the top bar):
// //         // The title (logo + "House of Tutor") plus 4 action buttons was
// //         // wider than the space AppBar gives the title on narrower phones,
// //         // so the Row overflowed by a few pixels. The text is now Flexible
// //         // (it shrinks / adds "..." instead of overflowing), the font and
// //         // logo are slightly smaller, and the extra trailing SizedBox is
// //         // removed so the title gets more room.
// //         title: Row(
// //           mainAxisSize: MainAxisSize.min,
// //           children: [
// //             Image.asset(
// //               "assets/images/logo.png",
// //               height: 26,
// //               errorBuilder: (context, error, stackTrace) {
// //                 return const Icon(
// //                   Icons.school_rounded,
// //                   color: _teal,
// //                   size: 26,
// //                 );
// //               },
// //             ),
// //             const SizedBox(width: 6),
// //             const Flexible(
// //               child: Text(
// //                 "House of Tutor",
// //                 maxLines: 1,
// //                 softWrap: false,
// //                 overflow: TextOverflow.ellipsis,
// //                 style: TextStyle(
// //                   color: _ink,
// //                   fontSize: 16,
// //                   fontWeight: FontWeight.w800,
// //                 ),
// //               ),
// //             ),
// //           ],
// //         ),
// //         actions: [
// //           IconButton(
// //             tooltip: "Add friend",
// //             icon: const Icon(
// //               Icons.person_add_alt_1_outlined,
// //               color: _ink,
// //             ),
// //             onPressed: openAddFriend,
// //           ),
// //           const ChatBadgeButton(color: _ink),
// //           NotificationBell(
// //             color: _ink,
// //             onBeforeOpen: ensureStudentNotBlocked,
// //           ),
// //         ],
// //         bottom: const PreferredSize(
// //           preferredSize: Size.fromHeight(1),
// //           child: Divider(
// //             height: 1,
// //             thickness: 1,
// //             color: _line,
// //           ),
// //         ),
// //       ),

// //       // Drawer remains accessible so the student can open
// //       // Edit Profile and submit an unblock request.
// //       drawer: const StudentDrawer(),

// //       body: loading
// //           ? const Center(
// //               child: CircularProgressIndicator(color: _teal),
// //             )
// //           : SafeArea(
// //               child: Column(
// //                 children: [
// //                   Expanded(
// //                     child: RefreshIndicator(
// //                       color: _teal,
// //                       onRefresh: () async {
// //                         final blocked = await checkAccountBlockStatus();

// //                         if (!blocked) {
// //                           await fetchSchedule(silent: true);
// //                         }
// //                       },
// //                       child: SingleChildScrollView(
// //                         physics: const AlwaysScrollableScrollPhysics(),
// //                         padding: const EdgeInsets.fromLTRB(
// //                           16, 16, 16, 20,
// //                         ),
// //                         child: Column(
// //                           crossAxisAlignment: CrossAxisAlignment.start,
// //                           children: [
// //                             buildSummaryCard(),
// //                             const SizedBox(height: 16),
// //                             StudentProgressSection(key: progressKey),

// //                             const SizedBox(height: 22),

// //                             buildSectionTitle(
// //                               "Availability type",
// //                               "Select your preferred learning schedule.",
// //                             ),

// //                             const SizedBox(height: 12),

// //                             buildTypeSelector(),

// //                             AnimatedSize(
// //                               duration: const Duration(milliseconds: 220),
// //                               curve: Curves.easeOut,
// //                               alignment: Alignment.topCenter,
// //                               child: isSpecificTime
// //                                   ? Padding(
// //                                       padding: const EdgeInsets.only(top: 16),
// //                                       child: buildDateRange(),
// //                                     )
// //                                   : const SizedBox(
// //                                       width: double.infinity,
// //                                     ),
// //                             ),

// //                             const SizedBox(height: 22),

// //                             buildLegendRow(),

// //                             const SizedBox(height: 14),

// //                             buildScheduleCard(),
// //                           ],
// //                         ),
// //                       ),
// //                     ),
// //                   ),

// //                   buildActionBar(),
// //                 ],
// //               ),
// //             ),

// //       bottomNavigationBar: Container(
// //         decoration: const BoxDecoration(
// //           border: Border(top: BorderSide(color: _line)),
// //         ),
// //         child: BottomNavigationBar(
// //           currentIndex: selectedIndex,
// //           type: BottomNavigationBarType.fixed,
// //           backgroundColor: Colors.white,
// //           elevation: 0,
// //           selectedItemColor: _teal,
// //           unselectedItemColor: const Color(0xFF93A5A1),
// //           selectedLabelStyle: const TextStyle(
// //             fontSize: 11.5,
// //             fontWeight: FontWeight.w800,
// //           ),
// //           unselectedLabelStyle: const TextStyle(
// //             fontSize: 11.5,
// //             fontWeight: FontWeight.w600,
// //           ),
// //           onTap: onTapBottom,
// //           items: const [
// //             BottomNavigationBarItem(
// //               icon: Icon(Icons.calendar_today_outlined),
// //               activeIcon: Icon(Icons.calendar_today),
// //               label: "Schedule",
// //             ),
// //             BottomNavigationBarItem(
// //               icon: Icon(Icons.add_box_outlined),
// //               activeIcon: Icon(Icons.add_box),
// //               label: "Add courses",
// //             ),
// //             BottomNavigationBarItem(
// //               icon: Icon(Icons.menu_book_outlined),
// //               activeIcon: Icon(Icons.menu_book),
// //               label: "My courses",
// //             ),
// //             BottomNavigationBarItem(
// //               icon: Icon(Icons.class_outlined),
// //               activeIcon: Icon(Icons.class_),
// //               label: "Classes",
// //             ),
// //           ],
// //         ),
// //       ),
// //     );
// //   }
// // }























































// // // import 'dart:convert';
// // // import 'package:flutter/material.dart';
// // // import 'package:house_of_tutor/StudentAddCourses.dart';
// // // import 'package:house_of_tutor/StudentAddFriend.dart';
// // // import 'package:house_of_tutor/StudentAllClasses.dart';
// // // import 'package:house_of_tutor/StudentCourses.dart';
// // // import 'package:house_of_tutor/StudentDrawer.dart';
// // // import 'package:house_of_tutor/NotificationBell.dart';
// // // import 'package:house_of_tutor/services/api_client.dart';

// // // class StudentHome extends StatefulWidget {
// // //   const StudentHome({super.key});

// // //   @override
// // //   State<StudentHome> createState() => _StudentHomeState();
// // // }

// // // class _StudentHomeState extends State<StudentHome> {
// // //   // ============================================================
// // //   // THEME COLORS
// // //   // ============================================================

// // //   static const Color _teal = Color(0xFF0F766E);
// // //   static const Color _tealLight = Color(0xFF14998E);
// // //   static const Color _tealSoft = Color(0xFFE6F4F1);
// // //   static const Color _bg = Color(0xFFF4F7F6);
// // //   static const Color _ink = Color(0xFF16302B);
// // //   static const Color _muted = Color(0xFF6B7F7A);
// // //   static const Color _line = Color(0xFFE3ECEA);

// // //   static const Color _freeFill = Color(0xFFE8F5EE);
// // //   static const Color _freeBorder = Color(0xFFBFE3CF);
// // //   static const Color _classFill = Color(0xFFFDE8E8);
// // //   static const Color _classBorder = Color(0xFFF6C4C4);
// // //   static const Color _classIcon = Color(0xFFDC2626);
// // //   static const Color _rescheduleFill = Color(0xFFFEF3D6);
// // //   static const Color _rescheduleBorder = Color(0xFFF5DB9A);
// // //   static const Color _rescheduleIcon = Color(0xFFB45309);

// // //   // ============================================================
// // //   // BASIC VARIABLES
// // //   // ============================================================

// // //   final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey<ScaffoldState>();

// // //   int selectedIndex = 0;

// // //   bool loading = true;
// // //   bool saving = false;

// // //   // Blocked account status
// // //   bool isBlocked = false;
// // //   bool checkingBlockStatus = false;

// // //   bool isSpecificTime = false;

// // //   DateTime? startDate;
// // //   DateTime? endDate;

// // //   final List<String> days = [
// // //     "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun",
// // //   ];

// // //   final List<String> times = [
// // //     "8:00-9:00 am",
// // //     "9:00-10:00 am",
// // //     "10:00-11:00 am",
// // //     "11:00-12:00 pm",
// // //     "12:00-1:00 pm",
// // //     "1:00-2:00 pm",
// // //     "2:00-3:00 pm",
// // //     "3:00-4:00 pm",
// // //     "4:00-5:00 pm",
// // //     "5:00-6:00 pm",
// // //     "6:00-7:00 pm",
// // //     "7:00-8:00 pm",
// // //     "8:00-9:00 pm",
// // //     "9:00-10:00 pm",
// // //   ];

// // //   static const List<String> _months = [
// // //     "Jan", "Feb", "Mar", "Apr",
// // //     "May", "Jun", "Jul", "Aug",
// // //     "Sep", "Oct", "Nov", "Dec",
// // //   ];

// // //   final Map<String, String> slotStatuses = {};
// // //   final Set<String> selectedSlots = {};

// // //   // ============================================================
// // //   // BLOCKED ACCOUNT HANDLING
// // //   // ============================================================

// // //   Future<bool> checkAccountBlockStatus({bool showPopup = false}) async {
// // //     if (checkingBlockStatus) {
// // //       return isBlocked;
// // //     }

// // //     checkingBlockStatus = true;

// // //     try {
// // //       final response = await ApiClient.get(
// // //         "/api/Account/block-status",
// // //       );

// // //       dynamic decoded;

// // //       try {
// // //         decoded = await ApiClient.decodeJson(response);
// // //       } catch (_) {
// // //         decoded = null;
// // //       }

// // //       bool blocked = false;

// // //       if (response.statusCode == 200 && decoded is Map) {
// // //         blocked = decoded["blocked"] == true;
// // //       } else if (response.statusCode == 403) {
// // //         blocked = true;
// // //       }

// // //       if (!mounted) return blocked;

// // //       setState(() {
// // //         isBlocked = blocked;
// // //       });

// // //       if (blocked && showPopup) {
// // //         showBlockedAccountDialog();
// // //       }

// // //       return blocked;
// // //     } catch (e) {
// // //       debugPrint("STUDENT BLOCK STATUS ERROR: $e");

// // //       // If the status endpoint is unavailable, keep the
// // //       // previously known status. Backend middleware remains
// // //       // responsible for protecting restricted endpoints.
// // //       return isBlocked;
// // //     } finally {
// // //       checkingBlockStatus = false;
// // //     }
// // //   }

// // //   Future<bool> ensureStudentNotBlocked() async {
// // //     final blocked = await checkAccountBlockStatus();

// // //     if (blocked) {
// // //       showBlockedAccountDialog();
// // //       return false;
// // //     }

// // //     return true;
// // //   }

// // //   void showBlockedAccountDialog() {
// // //     if (!mounted) return;

// // //     // Prevent duplicate blocked dialogs.
// // //     if (ModalRoute.of(context)?.isCurrent != true) return;

// // //     showDialog(
// // //       context: context,
// // //       barrierDismissible: false,
// // //       builder: (dialogContext) {
// // //         return AlertDialog(
// // //           shape: RoundedRectangleBorder(
// // //             borderRadius: BorderRadius.circular(18),
// // //           ),
// // //           icon: const Icon(
// // //             Icons.block_rounded,
// // //             color: Colors.red,
// // //             size: 45,
// // //           ),
// // //           title: const Text(
// // //             "Account Blocked",
// // //             textAlign: TextAlign.center,
// // //             style: TextStyle(fontWeight: FontWeight.bold),
// // //           ),
// // //           content: const Text(
// // //             "Your account is blocked by Admin. "
// // //             "Please request the Admin to unblock your account.\n\n"
// // //             "You can submit an unblock request from Edit Profile.",
// // //             textAlign: TextAlign.center,
// // //             style: TextStyle(
// // //               fontSize: 14,
// // //               height: 1.5,
// // //             ),
// // //           ),
// // //           actionsAlignment: MainAxisAlignment.center,
// // //           actions: [
// // //             ElevatedButton(
// // //               onPressed: () => Navigator.pop(dialogContext),
// // //               style: ElevatedButton.styleFrom(
// // //                 backgroundColor: _teal,
// // //                 foregroundColor: Colors.white,
// // //                 minimumSize: const Size(130, 44),
// // //                 shape: RoundedRectangleBorder(
// // //                   borderRadius: BorderRadius.circular(10),
// // //                 ),
// // //               ),
// // //               child: const Text("OK"),
// // //             ),
// // //           ],
// // //         );
// // //       },
// // //     );
// // //   }

// // //   // Call this when an API returns HTTP 403.
// // //   Future<bool> handleBlockedResponse(int statusCode) async {
// // //     if (statusCode != 403) return false;

// // //     if (mounted) {
// // //       setState(() {
// // //         isBlocked = true;
// // //       });
// // //     }

// // //     showBlockedAccountDialog();
// // //     return true;
// // //   }

// // //   // ============================================================
// // //   // HELPERS
// // //   // ============================================================

// // //   String normalizeDay(String day) {
// // //     final value = day.trim().toLowerCase();

// // //     if (value.startsWith("mon")) return "Mon";
// // //     if (value.startsWith("tue")) return "Tue";
// // //     if (value.startsWith("wed")) return "Wed";
// // //     if (value.startsWith("thu")) return "Thu";
// // //     if (value.startsWith("fri")) return "Fri";
// // //     if (value.startsWith("sat")) return "Sat";
// // //     if (value.startsWith("sun")) return "Sun";

// // //     return day.trim();
// // //   }

// // //   String normalizeTime(String value) {
// // //     return value
// // //         .trim()
// // //         .toLowerCase()
// // //         .replaceAll("–", "-")
// // //         .replaceAll("—", "-")
// // //         .replaceAll(RegExp(r'\s+'), "");
// // //   }

// // //   String slotKey(String day, String time) {
// // //     return "${normalizeDay(day)}_${normalizeTime(time)}";
// // //   }

// // //   String originalTimeLabel(String normalized) {
// // //     for (final t in times) {
// // //       if (normalizeTime(t) == normalized) return t;
// // //     }
// // //     return normalized;
// // //   }

// // //   String showDate(DateTime d) {
// // //     return "${d.day.toString().padLeft(2, '0')} "
// // //         "${_months[d.month - 1]} ${d.year}";
// // //   }

// // //   String apiDate(DateTime d) {
// // //     final m = d.month.toString().padLeft(2, '0');
// // //     final day = d.day.toString().padLeft(2, '0');
// // //     return "${d.year}-$m-$day";
// // //   }

// // //   void showMessage(String message, {bool error = false}) {
// // //     if (!mounted) return;

// // //     ScaffoldMessenger.of(context)
// // //       ..hideCurrentSnackBar()
// // //       ..showSnackBar(
// // //         SnackBar(
// // //           content: Text(
// // //             message,
// // //             style: const TextStyle(fontWeight: FontWeight.w600),
// // //           ),
// // //           backgroundColor: error ? const Color(0xFFB91C1C) : _teal,
// // //           behavior: SnackBarBehavior.floating,
// // //           margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
// // //           shape: RoundedRectangleBorder(
// // //             borderRadius: BorderRadius.circular(12),
// // //           ),
// // //         ),
// // //       );
// // //   }

// // //   bool isBookedSlot(String day, String time) {
// // //     final status = slotStatuses[slotKey(day, time)] ?? "green";
// // //     return status == "red" || status == "yellow";
// // //   }

// // //   bool isAvailableSlot(String day, String time) {
// // //     return !isBookedSlot(day, time);
// // //   }

// // //   // ============================================================
// // //   // COUNTS
// // //   // ============================================================

// // //   int get selectedCount => selectedSlots.length;

// // //   int get freeCount {
// // //     return slotStatuses.values.where((s) => s == "green").length;
// // //   }

// // //   int get bookedCount {
// // //     return slotStatuses.values
// // //         .where((s) => s == "red" || s == "yellow")
// // //         .length;
// // //   }

// // //   // ============================================================
// // //   // DAY / TIME SELECTION
// // //   // ============================================================

// // //   bool isDaySelected(String day) {
// // //     final availableTimes = times.where(
// // //       (time) => isAvailableSlot(day, time),
// // //     );

// // //     if (availableTimes.isEmpty) return false;

// // //     return availableTimes.every(
// // //       (time) => selectedSlots.contains(slotKey(day, time)),
// // //     );
// // //   }

// // //   bool isTimeSelected(String time) {
// // //     final availableDays = days.where(
// // //       (day) => isAvailableSlot(day, time),
// // //     );

// // //     if (availableDays.isEmpty) return false;

// // //     return availableDays.every(
// // //       (day) => selectedSlots.contains(slotKey(day, time)),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // INITIALIZE
// // //   // ============================================================

// // //   @override
// // //   void initState() {
// // //     super.initState();
// // //     initializeStudentHome();
// // //   }

// // //   Future<void> initializeStudentHome() async {
// // //     final blocked = await checkAccountBlockStatus();

// // //     if (!mounted) return;

// // //     if (blocked) {
// // //       setState(() {
// // //         loading = false;
// // //         slotStatuses.clear();
// // //         selectedSlots.clear();
// // //       });
// // //       return;
// // //     }

// // //     await fetchSchedule();
// // //   }

// // //   // ============================================================
// // //   // FETCH STUDENT SCHEDULE
// // //   // ============================================================

// // //   Future<void> fetchSchedule({bool silent = false}) async {
// // //     if (!mounted) return;

// // //     // Keep dashboard visible, but don't call restricted API.
// // //     if (isBlocked) {
// // //       if (mounted && !silent) {
// // //         setState(() => loading = false);
// // //       }
// // //       return;
// // //     }

// // //     if (!silent) {
// // //       setState(() {
// // //         loading = true;
// // //       });
// // //     }

// // //     try {
// // //       final response = await ApiClient.get(
// // //         "/api/Student/get-student-schedules",
// // //       );

// // //       if (response.statusCode == 403) {
// // //         await handleBlockedResponse(response.statusCode);

// // //         if (mounted) {
// // //           setState(() => loading = false);
// // //         }
// // //         return;
// // //       }

// // //       if (response.statusCode == 200) {
// // //         final data = jsonDecode(utf8.decode(response.bodyBytes));

// // //         final Map<String, String> loadedStatuses = {};
// // //         final Set<String> loadedSelected = {};

// // //         bool loadedSpecific = false;
// // //         DateTime? loadedStart;
// // //         DateTime? loadedEnd;

// // //         if (data is List) {
// // //           for (var item in data) {
// // //             if (item is! Map) continue;

// // //             final day = normalizeDay(item["day"]?.toString() ?? "");
// // //             final time = normalizeTime(item["time"]?.toString() ?? "");

// // //             if (day.isEmpty || time.isEmpty) continue;

// // //             final key = slotKey(day, time);

// // //             String status =
// // //                 item["slot_status"]?.toString().toLowerCase() ?? "green";

// // //             if (!["green", "red", "yellow"].contains(status)) {
// // //               status = "green";
// // //             }

// // //             loadedStatuses[key] = status;

// // //             if (status == "green") {
// // //               loadedSelected.add(key);
// // //             }

// // //             final type = item["type"]?.toString().toLowerCase() ?? "";

// // //             if (type.contains("specific")) {
// // //               loadedSpecific = true;
// // //             }

// // //             if (item["startDate"] != null) {
// // //               loadedStart = DateTime.tryParse(
// // //                 item["startDate"].toString(),
// // //               );
// // //             }

// // //             if (item["endDate"] != null) {
// // //               loadedEnd = DateTime.tryParse(
// // //                 item["endDate"].toString(),
// // //               );
// // //             }
// // //           }
// // //         }

// // //         if (!mounted) return;

// // //         setState(() {
// // //           slotStatuses
// // //             ..clear()
// // //             ..addAll(loadedStatuses);

// // //           selectedSlots
// // //             ..clear()
// // //             ..addAll(loadedSelected);

// // //           isSpecificTime = loadedSpecific;
// // //           startDate = loadedStart;
// // //           endDate = loadedEnd;
// // //           loading = false;
// // //         });
// // //       } else {
// // //         showMessage(
// // //           "Unable to load schedule (${response.statusCode})",
// // //           error: true,
// // //         );
// // //       }
// // //     } catch (e) {
// // //       showMessage("Error: $e", error: true);
// // //     } finally {
// // //       if (mounted && !silent) {
// // //         setState(() {
// // //           loading = false;
// // //         });
// // //       }
// // //     }
// // //   }

// // //   // ============================================================
// // //   // SAVE STUDENT SCHEDULE
// // //   // ============================================================

// // //   Future<void> saveSchedule() async {
// // //     if (!await ensureStudentNotBlocked()) return;

// // //     if (saving) return;

// // //     if (selectedSlots.isEmpty) {
// // //       showMessage("Please select available schedule slots");
// // //       return;
// // //     }

// // //     if (isSpecificTime) {
// // //       if (startDate == null || endDate == null) {
// // //         showMessage("Please select start and end date");
// // //         return;
// // //       }

// // //       if (endDate!.isBefore(startDate!)) {
// // //         showMessage("End date cannot be before start date");
// // //         return;
// // //       }
// // //     }

// // //     setState(() {
// // //       saving = true;
// // //     });

// // //     try {
// // //       final List<Map<String, dynamic>> slots = [];

// // //       for (final key in selectedSlots) {
// // //         final index = key.indexOf("_");

// // //         if (index == -1) continue;

// // //         slots.add({
// // //           "day": key.substring(0, index),
// // //           "time": originalTimeLabel(key.substring(index + 1)),
// // //         });
// // //       }

// // //       final Map<String, dynamic> body = {
// // //         "availabilityType": isSpecificTime ? "specific" : "full",
// // //         "startDate": isSpecificTime && startDate != null
// // //             ? apiDate(startDate!)
// // //             : null,
// // //         "endDate": isSpecificTime && endDate != null
// // //             ? apiDate(endDate!)
// // //             : null,
// // //         "slots": slots,
// // //       };

// // //       final response = await ApiClient.post(
// // //         "/api/Student/save-student-schedule",
// // //         body,
// // //       );

// // //       if (response.statusCode == 403) {
// // //         await handleBlockedResponse(response.statusCode);
// // //         return;
// // //       }

// // //       if (response.statusCode == 200) {
// // //         showMessage("Schedule saved successfully");
// // //         await fetchSchedule(silent: true);
// // //       } else {
// // //         String errorMessage = "Save failed";

// // //         try {
// // //           final data = jsonDecode(utf8.decode(response.bodyBytes));

// // //           if (data is Map) {
// // //             errorMessage = data["error"]?.toString() ??
// // //                 data["message"]?.toString() ??
// // //                 "Save failed";
// // //           }
// // //         } catch (_) {
// // //           if (response.body.isNotEmpty) {
// // //             errorMessage = response.body;
// // //           }
// // //         }

// // //         showMessage(errorMessage, error: true);
// // //       }
// // //     } catch (e) {
// // //       showMessage("Error: $e", error: true);
// // //     } finally {
// // //       if (mounted) {
// // //         setState(() {
// // //           saving = false;
// // //         });
// // //       }
// // //     }
// // //   }

// // //   // ============================================================
// // //   // DATE PICKER
// // //   // ============================================================

// // //   Future<void> pickDate(bool isStart) async {
// // //     if (!await ensureStudentNotBlocked()) return;
// // //     if (saving) return;

// // //     final now = DateTime.now();
// // //     final today = DateTime(now.year, now.month, now.day);

// // //     DateTime first = isStart ? today : (startDate ?? today);
// // //     final DateTime initial = (isStart ? startDate : endDate) ?? first;

// // //     if (initial.isBefore(first)) {
// // //       first = initial;
// // //     }

// // //     final picked = await showDatePicker(
// // //       context: context,
// // //       initialDate: initial,
// // //       firstDate: first,
// // //       lastDate: DateTime(2035),
// // //       builder: (context, child) {
// // //         return Theme(
// // //           data: Theme.of(context).copyWith(
// // //             colorScheme: const ColorScheme.light(
// // //               primary: _teal,
// // //               onPrimary: Colors.white,
// // //               surface: Colors.white,
// // //               onSurface: _ink,
// // //             ),
// // //           ),
// // //           child: child!,
// // //         );
// // //       },
// // //     );

// // //     if (picked == null || !mounted) return;

// // //     setState(() {
// // //       if (isStart) {
// // //         startDate = picked;

// // //         if (endDate != null && endDate!.isBefore(picked)) {
// // //           endDate = null;
// // //         }
// // //       } else {
// // //         endDate = picked;
// // //       }
// // //     });
// // //   }

// // //   // ============================================================
// // //   // SELECTION ACTIONS
// // //   // ============================================================

// // //   Future<void> selectSlot(String day, String time) async {
// // //     if (!await ensureStudentNotBlocked()) return;
// // //     if (saving) return;

// // //     if (!isAvailableSlot(day, time)) return;

// // //     final key = slotKey(day, time);

// // //     setState(() {
// // //       if (selectedSlots.contains(key)) {
// // //         selectedSlots.remove(key);
// // //       } else {
// // //         selectedSlots.add(key);
// // //       }
// // //     });
// // //   }

// // //   Future<void> selectDay(String day) async {
// // //     if (!await ensureStudentNotBlocked()) return;
// // //     if (saving) return;

// // //     final availableTimes = times
// // //         .where((time) => isAvailableSlot(day, time))
// // //         .toList();

// // //     if (availableTimes.isEmpty) return;

// // //     final allSelected = availableTimes.every(
// // //       (time) => selectedSlots.contains(slotKey(day, time)),
// // //     );

// // //     setState(() {
// // //       for (final time in availableTimes) {
// // //         final key = slotKey(day, time);

// // //         if (allSelected) {
// // //           selectedSlots.remove(key);
// // //         } else {
// // //           selectedSlots.add(key);
// // //         }
// // //       }
// // //     });
// // //   }

// // //   Future<void> selectTime(String time) async {
// // //     if (!await ensureStudentNotBlocked()) return;
// // //     if (saving) return;

// // //     final availableDays = days
// // //         .where((day) => isAvailableSlot(day, time))
// // //         .toList();

// // //     if (availableDays.isEmpty) return;

// // //     final allSelected = availableDays.every(
// // //       (day) => selectedSlots.contains(slotKey(day, time)),
// // //     );

// // //     setState(() {
// // //       for (final day in availableDays) {
// // //         final key = slotKey(day, time);

// // //         if (allSelected) {
// // //           selectedSlots.remove(key);
// // //         } else {
// // //           selectedSlots.add(key);
// // //         }
// // //       }
// // //     });
// // //   }

// // //   Future<void> clearAllSlots() async {
// // //     if (!await ensureStudentNotBlocked()) return;
// // //     if (saving) return;

// // //     setState(() {
// // //       selectedSlots.clear();
// // //       startDate = null;
// // //       endDate = null;
// // //     });
// // //   }

// // //   Future<void> changeAvailabilityType(bool value) async {
// // //     if (!await ensureStudentNotBlocked()) return;
// // //     if (saving) return;

// // //     setState(() {
// // //       isSpecificTime = value;
// // //     });
// // //   }

// // //   // ============================================================
// // //   // NAVIGATION
// // //   // ============================================================

// // //   Future<void> openPage(int index, Widget page) async {
// // //     if (!await ensureStudentNotBlocked()) return;

// // //     if (!mounted) return;

// // //     setState(() {
// // //       selectedIndex = index;
// // //     });

// // //     await Navigator.push(
// // //       context,
// // //       MaterialPageRoute(builder: (context) => page),
// // //     );

// // //     if (mounted) {
// // //       setState(() {
// // //         selectedIndex = 0;
// // //       });
// // //     }
// // //   }

// // //   Future<void> onTapBottom(int index) async {
// // //     if (index == 0) return;

// // //     if (!await ensureStudentNotBlocked()) return;

// // //     if (index == 1) {
// // //       await openPage(1, const StudentAddCourses());
// // //     } else if (index == 2) {
// // //       await openPage(2, const StudentCourses());
// // //     } else if (index == 3) {
// // //       await openPage(3, const StudentAllClasses());
// // //     }
// // //   }

// // //   Future<void> openAddFriend() async {
// // //     if (!await ensureStudentNotBlocked()) return;

// // //     if (!mounted) return;

// // //     Navigator.push(
// // //       context,
// // //       MaterialPageRoute(
// // //         builder: (context) => const StudentAddFriend(),
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // UI: SUMMARY CARD
// // //   // ============================================================

// // //   Widget buildSummaryCard() {
// // //     return ClipRRect(
// // //       borderRadius: BorderRadius.circular(22),
// // //       child: Container(
// // //         width: double.infinity,
// // //         decoration: const BoxDecoration(
// // //           gradient: LinearGradient(
// // //             colors: [_teal, _tealLight],
// // //             begin: Alignment.topLeft,
// // //             end: Alignment.bottomRight,
// // //           ),
// // //         ),
// // //         child: Stack(
// // //           children: [
// // //             Positioned(
// // //               right: -30,
// // //               top: -30,
// // //               child: Container(
// // //                 height: 110,
// // //                 width: 110,
// // //                 decoration: const BoxDecoration(
// // //                   shape: BoxShape.circle,
// // //                   color: Color(0x14FFFFFF),
// // //                 ),
// // //               ),
// // //             ),
// // //             Positioned(
// // //               right: 40,
// // //               bottom: -40,
// // //               child: Container(
// // //                 height: 90,
// // //                 width: 90,
// // //                 decoration: const BoxDecoration(
// // //                   shape: BoxShape.circle,
// // //                   color: Color(0x0FFFFFFF),
// // //                 ),
// // //               ),
// // //             ),
// // //             Padding(
// // //               padding: const EdgeInsets.all(18),
// // //               child: Column(
// // //                 crossAxisAlignment: CrossAxisAlignment.start,
// // //                 children: [
// // //                   Row(
// // //                     children: [
// // //                       Expanded(
// // //                         child: Column(
// // //                           crossAxisAlignment: CrossAxisAlignment.start,
// // //                           children: const [
// // //                             Text(
// // //                               "MY AVAILABILITY",
// // //                               style: TextStyle(
// // //                                 color: Color(0xB3FFFFFF),
// // //                                 fontSize: 10.5,
// // //                                 fontWeight: FontWeight.w700,
// // //                                 letterSpacing: 1.2,
// // //                               ),
// // //                             ),
// // //                             SizedBox(height: 4),
// // //                             Text(
// // //                               "Manage your schedule",
// // //                               style: TextStyle(
// // //                                 color: Colors.white,
// // //                                 fontSize: 21,
// // //                                 fontWeight: FontWeight.w800,
// // //                                 letterSpacing: -0.3,
// // //                               ),
// // //                             ),
// // //                           ],
// // //                         ),
// // //                       ),
// // //                       Container(
// // //                         padding: const EdgeInsets.symmetric(
// // //                           horizontal: 10,
// // //                           vertical: 6,
// // //                         ),
// // //                         decoration: BoxDecoration(
// // //                           color: const Color(0x2EFFFFFF),
// // //                           borderRadius: BorderRadius.circular(20),
// // //                         ),
// // //                         child: Row(
// // //                           mainAxisSize: MainAxisSize.min,
// // //                           children: [
// // //                             Icon(
// // //                               isSpecificTime
// // //                                   ? Icons.date_range_rounded
// // //                                   : Icons.all_inclusive_rounded,
// // //                               color: Colors.white,
// // //                               size: 14,
// // //                             ),
// // //                             const SizedBox(width: 5),
// // //                             Text(
// // //                               isSpecificTime ? "Specific" : "Full Time",
// // //                               style: const TextStyle(
// // //                                 color: Colors.white,
// // //                                 fontSize: 11,
// // //                                 fontWeight: FontWeight.w700,
// // //                               ),
// // //                             ),
// // //                           ],
// // //                         ),
// // //                       ),
// // //                     ],
// // //                   ),
// // //                   const SizedBox(height: 6),
// // //                   const Text(
// // //                     "Choose the time slots you are free to learn.",
// // //                     style: TextStyle(
// // //                       color: Color(0xCCFFFFFF),
// // //                       fontSize: 12.5,
// // //                     ),
// // //                   ),
// // //                   const SizedBox(height: 16),
// // //                   Container(
// // //                     padding: const EdgeInsets.symmetric(vertical: 12),
// // //                     decoration: BoxDecoration(
// // //                       color: const Color(0x26FFFFFF),
// // //                       borderRadius: BorderRadius.circular(14),
// // //                     ),
// // //                     child: Row(
// // //                       children: [
// // //                         buildStat(selectedCount, "Selected"),
// // //                         buildStatDivider(),
// // //                         buildStat(freeCount, "Free"),
// // //                         buildStatDivider(),
// // //                         buildStat(bookedCount, "Booked"),
// // //                       ],
// // //                     ),
// // //                   ),
// // //                 ],
// // //               ),
// // //             ),
// // //           ],
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   Widget buildStat(int value, String label) {
// // //     return Expanded(
// // //       child: Column(
// // //         children: [
// // //           Text(
// // //             "$value",
// // //             style: const TextStyle(
// // //               color: Colors.white,
// // //               fontSize: 20,
// // //               fontWeight: FontWeight.w800,
// // //             ),
// // //           ),
// // //           const SizedBox(height: 2),
// // //           Text(
// // //             label,
// // //             style: const TextStyle(
// // //               color: Color(0xB3FFFFFF),
// // //               fontSize: 11,
// // //               fontWeight: FontWeight.w600,
// // //             ),
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   Widget buildStatDivider() {
// // //     return Container(
// // //       width: 1,
// // //       height: 28,
// // //       color: const Color(0x33FFFFFF),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // UI: SECTION TITLE
// // //   // ============================================================

// // //   Widget buildSectionTitle(String title, String subtitle) {
// // //     return Column(
// // //       crossAxisAlignment: CrossAxisAlignment.start,
// // //       children: [
// // //         Text(
// // //           title,
// // //           style: const TextStyle(
// // //             fontSize: 15.5,
// // //             fontWeight: FontWeight.w800,
// // //             color: _ink,
// // //           ),
// // //         ),
// // //         const SizedBox(height: 3),
// // //         Text(
// // //           subtitle,
// // //           style: const TextStyle(
// // //             fontSize: 12,
// // //             color: _muted,
// // //           ),
// // //         ),
// // //       ],
// // //     );
// // //   }

// // //   // ============================================================
// // //   // UI: AVAILABILITY TYPE
// // //   // ============================================================

// // //   Widget buildTypeSelector() {
// // //     return Container(
// // //       padding: const EdgeInsets.all(5),
// // //       decoration: BoxDecoration(
// // //         color: const Color(0xFFE6EEEC),
// // //         borderRadius: BorderRadius.circular(16),
// // //       ),
// // //       child: Row(
// // //         children: [
// // //           typeOption("Specific Time", Icons.date_range_rounded, true),
// // //           typeOption("Full Time", Icons.all_inclusive_rounded, false),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   Widget typeOption(String label, IconData icon, bool value) {
// // //     final bool selected = isSpecificTime == value;

// // //     return Expanded(
// // //       child: GestureDetector(
// // //         behavior: HitTestBehavior.opaque,
// // //         onTap: saving ? null : () => changeAvailabilityType(value),
// // //         child: AnimatedContainer(
// // //           duration: const Duration(milliseconds: 200),
// // //           padding: const EdgeInsets.symmetric(vertical: 13),
// // //           decoration: BoxDecoration(
// // //             color: selected ? Colors.white : Colors.transparent,
// // //             borderRadius: BorderRadius.circular(12),
// // //             boxShadow: selected
// // //                 ? const [
// // //                     BoxShadow(
// // //                       color: Color(0x14000000),
// // //                       blurRadius: 8,
// // //                       offset: Offset(0, 2),
// // //                     ),
// // //                   ]
// // //                 : const [],
// // //           ),
// // //           child: Row(
// // //             mainAxisAlignment: MainAxisAlignment.center,
// // //             children: [
// // //               Icon(
// // //                 icon,
// // //                 size: 18,
// // //                 color: selected ? _teal : _muted,
// // //               ),
// // //               const SizedBox(width: 7),
// // //               Flexible(
// // //                 child: Text(
// // //                   label,
// // //                   maxLines: 1,
// // //                   overflow: TextOverflow.ellipsis,
// // //                   style: TextStyle(
// // //                     fontSize: 13,
// // //                     fontWeight: FontWeight.w800,
// // //                     color: selected ? _teal : _muted,
// // //                   ),
// // //                 ),
// // //               ),
// // //             ],
// // //           ),
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // UI: DATE RANGE
// // //   // ============================================================

// // //   Widget buildDateRange() {
// // //     int? totalDays;

// // //     if (startDate != null && endDate != null) {
// // //       totalDays = endDate!.difference(startDate!).inDays + 1;
// // //     }

// // //     return Container(
// // //       width: double.infinity,
// // //       padding: const EdgeInsets.all(14),
// // //       decoration: BoxDecoration(
// // //         color: Colors.white,
// // //         borderRadius: BorderRadius.circular(18),
// // //         border: Border.all(color: _line),
// // //       ),
// // //       child: Column(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           Row(
// // //             children: [
// // //               Expanded(
// // //                 child: buildSectionTitle(
// // //                   "Date range",
// // //                   "Set the period for this availability.",
// // //                 ),
// // //               ),
// // //               if (totalDays != null)
// // //                 Container(
// // //                   padding: const EdgeInsets.symmetric(
// // //                     horizontal: 10,
// // //                     vertical: 5,
// // //                   ),
// // //                   decoration: BoxDecoration(
// // //                     color: _tealSoft,
// // //                     borderRadius: BorderRadius.circular(20),
// // //                   ),
// // //                   child: Text(
// // //                     totalDays == 1 ? "1 day" : "$totalDays days",
// // //                     style: const TextStyle(
// // //                       fontSize: 11.5,
// // //                       fontWeight: FontWeight.w800,
// // //                       color: _teal,
// // //                     ),
// // //                   ),
// // //                 ),
// // //             ],
// // //           ),
// // //           const SizedBox(height: 12),
// // //           Row(
// // //             children: [
// // //               dateTile("START DATE", startDate, true),
// // //               const Padding(
// // //                 padding: EdgeInsets.symmetric(horizontal: 8),
// // //                 child: Icon(
// // //                   Icons.arrow_forward_rounded,
// // //                   size: 18,
// // //                   color: _muted,
// // //                 ),
// // //               ),
// // //               dateTile("END DATE", endDate, false),
// // //             ],
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   Widget dateTile(String label, DateTime? date, bool isStart) {
// // //     final bool hasDate = date != null;

// // //     return Expanded(
// // //       child: InkWell(
// // //         borderRadius: BorderRadius.circular(14),
// // //         onTap: () => pickDate(isStart),
// // //         child: Container(
// // //           padding: const EdgeInsets.symmetric(
// // //             horizontal: 12,
// // //             vertical: 12,
// // //           ),
// // //           decoration: BoxDecoration(
// // //             color: hasDate ? _tealSoft : const Color(0xFFF8FAF9),
// // //             borderRadius: BorderRadius.circular(14),
// // //             border: Border.all(
// // //               color: hasDate ? _teal : _line,
// // //               width: hasDate ? 1.2 : 1,
// // //             ),
// // //           ),
// // //           child: Row(
// // //             children: [
// // //               Icon(
// // //                 Icons.calendar_month_rounded,
// // //                 size: 20,
// // //                 color: hasDate ? _teal : _muted,
// // //               ),
// // //               const SizedBox(width: 9),
// // //               Expanded(
// // //                 child: Column(
// // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // //                   children: [
// // //                     Text(
// // //                       label,
// // //                       style: const TextStyle(
// // //                         fontSize: 9.5,
// // //                         fontWeight: FontWeight.w700,
// // //                         letterSpacing: 0.6,
// // //                         color: _muted,
// // //                       ),
// // //                     ),
// // //                     const SizedBox(height: 3),
// // //                     Text(
// // //                       hasDate ? showDate(date) : "Select date",
// // //                       maxLines: 1,
// // //                       overflow: TextOverflow.ellipsis,
// // //                       style: TextStyle(
// // //                         fontSize: 13,
// // //                         fontWeight: FontWeight.w700,
// // //                         color: hasDate ? _ink : _muted,
// // //                       ),
// // //                     ),
// // //                   ],
// // //                 ),
// // //               ),
// // //             ],
// // //           ),
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // UI: LEGEND
// // //   // ============================================================

// // //   Widget buildLegend(
// // //     Color fill,
// // //     Color border,
// // //     String label, {
// // //     bool check = false,
// // //   }) {
// // //     return Row(
// // //       mainAxisSize: MainAxisSize.min,
// // //       children: [
// // //         Container(
// // //           height: 16,
// // //           width: 16,
// // //           decoration: BoxDecoration(
// // //             color: fill,
// // //             borderRadius: BorderRadius.circular(5),
// // //             border: Border.all(color: border, width: 1.2),
// // //           ),
// // //           child: check
// // //               ? const Icon(Icons.check, color: Colors.white, size: 11)
// // //               : null,
// // //         ),
// // //         const SizedBox(width: 6),
// // //         Text(
// // //           label,
// // //           style: const TextStyle(
// // //             fontSize: 11.5,
// // //             fontWeight: FontWeight.w600,
// // //             color: _ink,
// // //           ),
// // //         ),
// // //       ],
// // //     );
// // //   }

// // //   Widget buildLegendRow() {
// // //     return Wrap(
// // //       spacing: 16,
// // //       runSpacing: 8,
// // //       children: [
// // //         buildLegend(_teal, _teal, "Selected", check: true),
// // //         buildLegend(_freeFill, _freeBorder, "Available"),
// // //         buildLegend(_classFill, _classBorder, "Class"),
// // //         buildLegend(
// // //           _rescheduleFill,
// // //           _rescheduleBorder,
// // //           "Re/Pre-schedule",
// // //         ),
// // //       ],
// // //     );
// // //   }

// // //   // ============================================================
// // //   // UI: GRID PIECES
// // //   // ============================================================

// // //   Widget buildDayHeader(String day) {
// // //     final bool daySelected = isDaySelected(day);

// // //     return GestureDetector(
// // //       behavior: HitTestBehavior.opaque,
// // //       onTap: () => selectDay(day),
// // //       child: Padding(
// // //         padding: const EdgeInsets.fromLTRB(2.5, 0, 2.5, 6),
// // //         child: AnimatedContainer(
// // //           duration: const Duration(milliseconds: 150),
// // //           padding: const EdgeInsets.symmetric(vertical: 9),
// // //           decoration: BoxDecoration(
// // //             color: daySelected ? _teal : _tealSoft,
// // //             borderRadius: BorderRadius.circular(10),
// // //           ),
// // //           child: Center(
// // //             child: FittedBox(
// // //               fit: BoxFit.scaleDown,
// // //               child: Row(
// // //                 mainAxisSize: MainAxisSize.min,
// // //                 children: [
// // //                   Text(
// // //                     day,
// // //                     style: TextStyle(
// // //                       fontSize: 11.5,
// // //                       fontWeight: FontWeight.w800,
// // //                       color: daySelected ? Colors.white : _teal,
// // //                     ),
// // //                   ),
// // //                   if (daySelected) ...[
// // //                     const SizedBox(width: 2),
// // //                     const Icon(
// // //                       Icons.check,
// // //                       size: 10,
// // //                       color: Colors.white,
// // //                     ),
// // //                   ],
// // //                 ],
// // //               ),
// // //             ),
// // //           ),
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   Widget buildTimeCell(String time) {
// // //     final bool timeSelected = isTimeSelected(time);

// // //     final parts = time.split("-");
// // //     final String start = parts.first.trim();
// // //     final String end = parts.length > 1 ? parts[1].trim() : "";

// // //     return GestureDetector(
// // //       behavior: HitTestBehavior.opaque,
// // //       onTap: () => selectTime(time),
// // //       child: Padding(
// // //         padding: const EdgeInsets.fromLTRB(0, 2.5, 4, 2.5),
// // //         child: AnimatedContainer(
// // //           duration: const Duration(milliseconds: 150),
// // //           padding: const EdgeInsets.symmetric(vertical: 5),
// // //           decoration: BoxDecoration(
// // //             color: timeSelected ? _tealSoft : Colors.transparent,
// // //             borderRadius: BorderRadius.circular(8),
// // //           ),
// // //           child: Column(
// // //             mainAxisSize: MainAxisSize.min,
// // //             children: [
// // //               Text(
// // //                 start,
// // //                 style: TextStyle(
// // //                   fontSize: 11,
// // //                   fontWeight: FontWeight.w800,
// // //                   color: timeSelected ? _teal : _ink,
// // //                 ),
// // //               ),
// // //               Text(
// // //                 end,
// // //                 style: const TextStyle(
// // //                   fontSize: 8.5,
// // //                   fontWeight: FontWeight.w600,
// // //                   color: _muted,
// // //                 ),
// // //               ),
// // //             ],
// // //           ),
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   Widget buildSlot(String day, String time) {
// // //     final key = slotKey(day, time);
// // //     final String status = slotStatuses[key] ?? "green";
// // //     final bool booked = status == "red" || status == "yellow";
// // //     final bool selected = selectedSlots.contains(key);

// // //     Color fill;
// // //     Color border;
// // //     Widget? icon;

// // //     if (status == "red") {
// // //       fill = _classFill;
// // //       border = _classBorder;
// // //       icon = const Icon(
// // //         Icons.lock_outline,
// // //         color: _classIcon,
// // //         size: 14,
// // //       );
// // //     } else if (status == "yellow") {
// // //       fill = _rescheduleFill;
// // //       border = _rescheduleBorder;
// // //       icon = const Icon(
// // //         Icons.event_repeat,
// // //         color: _rescheduleIcon,
// // //         size: 14,
// // //       );
// // //     } else if (selected) {
// // //       fill = _teal;
// // //       border = _teal;
// // //       icon = const Icon(
// // //         Icons.check,
// // //         color: Colors.white,
// // //         size: 16,
// // //       );
// // //     } else {
// // //       fill = _freeFill;
// // //       border = _freeBorder;
// // //       icon = null;
// // //     }

// // //     return Padding(
// // //       padding: const EdgeInsets.all(2.5),
// // //       child: GestureDetector(
// // //         behavior: HitTestBehavior.opaque,
// // //         onTap: booked ? null : () => selectSlot(day, time),
// // //         child: AspectRatio(
// // //           aspectRatio: 1,
// // //           child: AnimatedContainer(
// // //             duration: const Duration(milliseconds: 150),
// // //             decoration: BoxDecoration(
// // //               color: fill,
// // //               borderRadius: BorderRadius.circular(9),
// // //               border: Border.all(color: border, width: 1.2),
// // //             ),
// // //             child: icon == null ? null : Center(child: icon),
// // //           ),
// // //         ),
// // //       ),
// // //     );
// // //   }

// // //   Widget buildScheduleCard() {
// // //     return Container(
// // //       padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
// // //       decoration: BoxDecoration(
// // //         color: Colors.white,
// // //         borderRadius: BorderRadius.circular(20),
// // //         border: Border.all(color: _line),
// // //         boxShadow: const [
// // //           BoxShadow(
// // //             color: Color(0x0A000000),
// // //             blurRadius: 12,
// // //             offset: Offset(0, 4),
// // //           ),
// // //         ],
// // //       ),
// // //       child: Column(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           Padding(
// // //             padding: const EdgeInsets.symmetric(horizontal: 2),
// // //             child: Row(
// // //               children: [
// // //                 const Text(
// // //                   "Weekly schedule",
// // //                   style: TextStyle(
// // //                     fontSize: 15,
// // //                     fontWeight: FontWeight.w800,
// // //                     color: _ink,
// // //                   ),
// // //                 ),
// // //                 const SizedBox(width: 8),
// // //                 const Expanded(
// // //                   child: Text(
// // //                     "Tap a day or time to select all",
// // //                     textAlign: TextAlign.right,
// // //                     maxLines: 1,
// // //                     overflow: TextOverflow.ellipsis,
// // //                     style: TextStyle(
// // //                       fontSize: 10.5,
// // //                       color: _muted,
// // //                     ),
// // //                   ),
// // //                 ),
// // //               ],
// // //             ),
// // //           ),
// // //           const SizedBox(height: 12),
// // //           Table(
// // //             defaultVerticalAlignment: TableCellVerticalAlignment.middle,
// // //             columnWidths: const {
// // //               0: FixedColumnWidth(46),
// // //               1: FlexColumnWidth(),
// // //               2: FlexColumnWidth(),
// // //               3: FlexColumnWidth(),
// // //               4: FlexColumnWidth(),
// // //               5: FlexColumnWidth(),
// // //               6: FlexColumnWidth(),
// // //               7: FlexColumnWidth(),
// // //             },
// // //             children: [
// // //               TableRow(
// // //                 children: [
// // //                   const SizedBox(),
// // //                   ...days.map(buildDayHeader),
// // //                 ],
// // //               ),
// // //               ...times.map((time) {
// // //                 return TableRow(
// // //                   children: [
// // //                     buildTimeCell(time),
// // //                     ...days.map((day) => buildSlot(day, time)),
// // //                   ],
// // //                 );
// // //               }),
// // //             ],
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // UI: BOTTOM ACTION BAR
// // //   // ============================================================

// // //   Widget buildActionBar() {
// // //     return Container(
// // //       padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
// // //       decoration: const BoxDecoration(
// // //         color: Colors.white,
// // //         border: Border(top: BorderSide(color: _line)),
// // //       ),
// // //       child: Row(
// // //         children: [
// // //           Expanded(
// // //             child: OutlinedButton(
// // //               style: OutlinedButton.styleFrom(
// // //                 foregroundColor: _ink,
// // //                 side: const BorderSide(color: Color(0xFFCFDAD7)),
// // //                 padding: const EdgeInsets.symmetric(vertical: 15),
// // //                 shape: RoundedRectangleBorder(
// // //                   borderRadius: BorderRadius.circular(14),
// // //                 ),
// // //               ),
// // //               onPressed: saving ? null : clearAllSlots,
// // //               child: const Text(
// // //                 "Clear all",
// // //                 style: TextStyle(
// // //                   fontSize: 15,
// // //                   fontWeight: FontWeight.w700,
// // //                 ),
// // //               ),
// // //             ),
// // //           ),
// // //           const SizedBox(width: 12),
// // //           Expanded(
// // //             flex: 2,
// // //             child: ElevatedButton(
// // //               style: ElevatedButton.styleFrom(
// // //                 backgroundColor: _teal,
// // //                 disabledBackgroundColor: _teal.withAlpha(150),
// // //                 elevation: 0,
// // //                 padding: const EdgeInsets.symmetric(vertical: 15),
// // //                 shape: RoundedRectangleBorder(
// // //                   borderRadius: BorderRadius.circular(14),
// // //                 ),
// // //               ),
// // //               onPressed: saving ? null : saveSchedule,
// // //               child: saving
// // //                   ? const SizedBox(
// // //                       height: 20,
// // //                       width: 20,
// // //                       child: CircularProgressIndicator(
// // //                         color: Colors.white,
// // //                         strokeWidth: 2.2,
// // //                       ),
// // //                     )
// // //                   : const Row(
// // //                       mainAxisAlignment: MainAxisAlignment.center,
// // //                       children: [
// // //                         Icon(
// // //                           Icons.check_circle_outline,
// // //                           color: Colors.white,
// // //                           size: 20,
// // //                         ),
// // //                         SizedBox(width: 8),
// // //                         Text(
// // //                           "Save schedule",
// // //                           style: TextStyle(
// // //                             color: Colors.white,
// // //                             fontSize: 15,
// // //                             fontWeight: FontWeight.w800,
// // //                           ),
// // //                         ),
// // //                       ],
// // //                     ),
// // //             ),
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // BUILD
// // //   // ============================================================

// // //   @override
// // //   Widget build(BuildContext context) {
// // //     return Scaffold(
// // //       key: scaffoldKey,
// // //       backgroundColor: _bg,

// // //       appBar: AppBar(
// // //         backgroundColor: Colors.white,
// // //         surfaceTintColor: Colors.transparent,
// // //         elevation: 0,
// // //         scrolledUnderElevation: 0,
// // //         leading: IconButton(
// // //           icon: const Icon(Icons.menu_rounded, color: _ink),
// // //           onPressed: () {
// // //             scaffoldKey.currentState?.openDrawer();
// // //           },
// // //         ),
// // //         centerTitle: true,
// // //         title: Row(
// // //           mainAxisSize: MainAxisSize.min,
// // //           children: [
// // //             Image.asset(
// // //               "assets/images/logo.png",
// // //               height: 30,
// // //               errorBuilder: (context, error, stackTrace) {
// // //                 return const Icon(
// // //                   Icons.school_rounded,
// // //                   color: _teal,
// // //                   size: 28,
// // //                 );
// // //               },
// // //             ),
// // //             const SizedBox(width: 8),
// // //             const Text(
// // //               "House of Tutor",
// // //               style: TextStyle(
// // //                 color: _ink,
// // //                 fontSize: 17,
// // //                 fontWeight: FontWeight.w800,
// // //               ),
// // //             ),
// // //           ],
// // //         ),
// // //         actions: [
// // //           IconButton(
// // //             tooltip: "Add friend",
// // //             icon: const Icon(
// // //               Icons.person_add_alt_1_outlined,
// // //               color: _ink,
// // //             ),
// // //             onPressed: openAddFriend,
// // //           ),
// // //           NotificationBell(
// // //             color: _ink,
// // //             onBeforeOpen: ensureStudentNotBlocked,
// // //           ),
// // //           const SizedBox(width: 4),
// // //         ],
// // //         bottom: const PreferredSize(
// // //           preferredSize: Size.fromHeight(1),
// // //           child: Divider(
// // //             height: 1,
// // //             thickness: 1,
// // //             color: _line,
// // //           ),
// // //         ),
// // //       ),

// // //       // Drawer remains accessible so the student can open
// // //       // Edit Profile and submit an unblock request.
// // //       drawer: const StudentDrawer(),

// // //       body: loading
// // //           ? const Center(
// // //               child: CircularProgressIndicator(color: _teal),
// // //             )
// // //           : SafeArea(
// // //               child: Column(
// // //                 children: [
// // //                   Expanded(
// // //                     child: RefreshIndicator(
// // //                       color: _teal,
// // //                       onRefresh: () async {
// // //                         final blocked = await checkAccountBlockStatus();

// // //                         if (!blocked) {
// // //                           await fetchSchedule(silent: true);
// // //                         }
// // //                       },
// // //                       child: SingleChildScrollView(
// // //                         physics: const AlwaysScrollableScrollPhysics(),
// // //                         padding: const EdgeInsets.fromLTRB(
// // //                           16, 16, 16, 20,
// // //                         ),
// // //                         child: Column(
// // //                           crossAxisAlignment: CrossAxisAlignment.start,
// // //                           children: [
// // //                             buildSummaryCard(),

// // //                             const SizedBox(height: 22),

// // //                             buildSectionTitle(
// // //                               "Availability type",
// // //                               "Select your preferred learning schedule.",
// // //                             ),

// // //                             const SizedBox(height: 12),

// // //                             buildTypeSelector(),

// // //                             AnimatedSize(
// // //                               duration: const Duration(milliseconds: 220),
// // //                               curve: Curves.easeOut,
// // //                               alignment: Alignment.topCenter,
// // //                               child: isSpecificTime
// // //                                   ? Padding(
// // //                                       padding: const EdgeInsets.only(top: 16),
// // //                                       child: buildDateRange(),
// // //                                     )
// // //                                   : const SizedBox(
// // //                                       width: double.infinity,
// // //                                     ),
// // //                             ),

// // //                             const SizedBox(height: 22),

// // //                             buildLegendRow(),

// // //                             const SizedBox(height: 14),

// // //                             buildScheduleCard(),
// // //                           ],
// // //                         ),
// // //                       ),
// // //                     ),
// // //                   ),

// // //                   buildActionBar(),
// // //                 ],
// // //               ),
// // //             ),

// // //       bottomNavigationBar: Container(
// // //         decoration: const BoxDecoration(
// // //           border: Border(top: BorderSide(color: _line)),
// // //         ),
// // //         child: BottomNavigationBar(
// // //           currentIndex: selectedIndex,
// // //           type: BottomNavigationBarType.fixed,
// // //           backgroundColor: Colors.white,
// // //           elevation: 0,
// // //           selectedItemColor: _teal,
// // //           unselectedItemColor: const Color(0xFF93A5A1),
// // //           selectedLabelStyle: const TextStyle(
// // //             fontSize: 11.5,
// // //             fontWeight: FontWeight.w800,
// // //           ),
// // //           unselectedLabelStyle: const TextStyle(
// // //             fontSize: 11.5,
// // //             fontWeight: FontWeight.w600,
// // //           ),
// // //           onTap: onTapBottom,
// // //           items: const [
// // //             BottomNavigationBarItem(
// // //               icon: Icon(Icons.calendar_today_outlined),
// // //               activeIcon: Icon(Icons.calendar_today),
// // //               label: "Schedule",
// // //             ),
// // //             BottomNavigationBarItem(
// // //               icon: Icon(Icons.add_box_outlined),
// // //               activeIcon: Icon(Icons.add_box),
// // //               label: "Add courses",
// // //             ),
// // //             BottomNavigationBarItem(
// // //               icon: Icon(Icons.menu_book_outlined),
// // //               activeIcon: Icon(Icons.menu_book),
// // //               label: "My courses",
// // //             ),
// // //             BottomNavigationBarItem(
// // //               icon: Icon(Icons.class_outlined),
// // //               activeIcon: Icon(Icons.class_),
// // //               label: "Classes",
// // //             ),
// // //           ],
// // //         ),
// // //       ),
// // //     );
// // //   }
// // // }































// // // // import 'dart:convert';

// // // // import 'package:flutter/material.dart';
// // // // import 'package:house_of_tutor/StudentAddCourses.dart';
// // // // import 'package:house_of_tutor/StudentAddFriend.dart';
// // // // import 'package:house_of_tutor/StudentAllClasses.dart';
// // // // import 'package:house_of_tutor/StudentCourses.dart';
// // // // import 'package:house_of_tutor/StudentDrawer.dart';
// // // // import 'package:house_of_tutor/StudentNotfications.dart';
// // // // import 'package:house_of_tutor/services/api_client.dart';

// // // // class StudentHome extends StatefulWidget {
// // // //   const StudentHome({super.key});

// // // //   @override
// // // //   State<StudentHome> createState() => _StudentHomeState();
// // // // }

// // // // class _StudentHomeState extends State<StudentHome> {
// // // //   // ============================================================
// // // //   // THEME COLORS
// // // //   // ============================================================

// // // //   static const Color _teal = Color(0xFF0F766E);
// // // //   static const Color _tealLight = Color(0xFF14998E);
// // // //   static const Color _tealSoft = Color(0xFFE6F4F1);
// // // //   static const Color _bg = Color(0xFFF4F7F6);
// // // //   static const Color _ink = Color(0xFF16302B);
// // // //   static const Color _muted = Color(0xFF6B7F7A);
// // // //   static const Color _line = Color(0xFFE3ECEA);

// // // //   // Slot colors
// // // //   static const Color _freeFill = Color(0xFFE8F5EE);
// // // //   static const Color _freeBorder = Color(0xFFBFE3CF);
// // // //   static const Color _classFill = Color(0xFFFDE8E8);
// // // //   static const Color _classBorder = Color(0xFFF6C4C4);
// // // //   static const Color _classIcon = Color(0xFFDC2626);
// // // //   static const Color _rescheduleFill = Color(0xFFFEF3D6);
// // // //   static const Color _rescheduleBorder = Color(0xFFF5DB9A);
// // // //   static const Color _rescheduleIcon = Color(0xFFB45309);

// // // //   // ============================================================
// // // //   // BASIC VARIABLES
// // // //   // ============================================================

// // // //   final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey<ScaffoldState>();

// // // //   int selectedIndex = 0;

// // // //   bool loading = true;
// // // //   bool saving = false;

// // // //   // Availability type: Full Time / Specific Time
// // // //   bool isSpecificTime = false;

// // // //   DateTime? startDate;
// // // //   DateTime? endDate;

// // // //   final List<String> days = [
// // // //     "Mon",
// // // //     "Tue",
// // // //     "Wed",
// // // //     "Thu",
// // // //     "Fri",
// // // //     "Sat",
// // // //     "Sun",
// // // //   ];

// // // //   // MUST match the tutor slot labels character-for-character.
// // // //   final List<String> times = [
// // // //     "8:00-9:00 am",
// // // //     "9:00-10:00 am",
// // // //     "10:00-11:00 am",
// // // //     "11:00-12:00 pm",
// // // //     "12:00-1:00 pm",
// // // //     "1:00-2:00 pm",
// // // //     "2:00-3:00 pm",
// // // //     "3:00-4:00 pm",
// // // //     "4:00-5:00 pm",
// // // //     "5:00-6:00 pm",
// // // //     "6:00-7:00 pm",
// // // //     "7:00-8:00 pm",
// // // //     "8:00-9:00 pm",
// // // //     "9:00-10:00 pm",
// // // //   ];

// // // //   static const List<String> _months = [
// // // //     "Jan", "Feb", "Mar", "Apr",
// // // //     "May", "Jun", "Jul", "Aug",
// // // //     "Sep", "Oct", "Nov", "Dec",
// // // //   ];

// // // //   // ============================================================
// // // //   // SLOT STATUS
// // // //   //
// // // //   // green  = Available
// // // //   // red    = Normal Class
// // // //   // yellow = Re-Schedule / Pre-Schedule
// // // //   // ============================================================

// // // //   final Map<String, String> slotStatuses = {};

// // // //   // Only green slots can be selected for availability.
// // // //   final Set<String> selectedSlots = {};

// // // //   // ============================================================
// // // //   // HELPERS
// // // //   // ============================================================

// // // //   String normalizeDay(String day) {
// // // //     final value = day.trim().toLowerCase();

// // // //     if (value.startsWith("mon")) return "Mon";
// // // //     if (value.startsWith("tue")) return "Tue";
// // // //     if (value.startsWith("wed")) return "Wed";
// // // //     if (value.startsWith("thu")) return "Thu";
// // // //     if (value.startsWith("fri")) return "Fri";
// // // //     if (value.startsWith("sat")) return "Sat";
// // // //     if (value.startsWith("sun")) return "Sun";

// // // //     return day.trim();
// // // //   }

// // // //   String normalizeTime(String value) {
// // // //     return value
// // // //         .trim()
// // // //         .toLowerCase()
// // // //         .replaceAll("–", "-")
// // // //         .replaceAll("—", "-")
// // // //         .replaceAll(RegExp(r'\s+'), "");
// // // //   }

// // // //   // Time is normalized inside the key, so keys from the
// // // //   // server and keys from the grid always match.
// // // //   String slotKey(String day, String time) {
// // // //     return "${normalizeDay(day)}_${normalizeTime(time)}";
// // // //   }

// // // //   // Converts a normalized time back to the original label
// // // //   // (example: "8:00-9:00am" -> "8:00-9:00 am") before saving.
// // // //   String originalTimeLabel(String normalized) {
// // // //     for (final t in times) {
// // // //       if (normalizeTime(t) == normalized) return t;
// // // //     }
// // // //     return normalized;
// // // //   }

// // // //   String showDate(DateTime d) {
// // // //     return "${d.day.toString().padLeft(2, '0')} "
// // // //         "${_months[d.month - 1]} ${d.year}";
// // // //   }

// // // //   // Backend DateOnly format: yyyy-MM-dd
// // // //   String apiDate(DateTime d) {
// // // //     final m = d.month.toString().padLeft(2, '0');
// // // //     final day = d.day.toString().padLeft(2, '0');

// // // //     return "${d.year}-$m-$day";
// // // //   }

// // // //   void showMessage(String message, {bool error = false}) {
// // // //     if (!mounted) return;

// // // //     ScaffoldMessenger.of(context)
// // // //       ..hideCurrentSnackBar()
// // // //       ..showSnackBar(
// // // //         SnackBar(
// // // //           content: Text(
// // // //             message,
// // // //             style: const TextStyle(fontWeight: FontWeight.w600),
// // // //           ),
// // // //           backgroundColor: error ? const Color(0xFFB91C1C) : _teal,
// // // //           behavior: SnackBarBehavior.floating,
// // // //           margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
// // // //           shape: RoundedRectangleBorder(
// // // //             borderRadius: BorderRadius.circular(12),
// // // //           ),
// // // //         ),
// // // //       );
// // // //   }

// // // //   bool isBookedSlot(String day, String time) {
// // // //     final status = slotStatuses[slotKey(day, time)] ?? "green";
// // // //     return status == "red" || status == "yellow";
// // // //   }

// // // //   bool isAvailableSlot(String day, String time) {
// // // //     return !isBookedSlot(day, time);
// // // //   }

// // // //   // ============================================================
// // // //   // COUNTS
// // // //   // ============================================================

// // // //   int get selectedCount => selectedSlots.length;

// // // //   int get freeCount {
// // // //     return slotStatuses.values.where((s) => s == "green").length;
// // // //   }

// // // //   int get bookedCount {
// // // //     return slotStatuses.values
// // // //         .where((s) => s == "red" || s == "yellow")
// // // //         .length;
// // // //   }

// // // //   // ============================================================
// // // //   // CHECK DAY / TIME SELECTION
// // // //   // ============================================================

// // // //   bool isDaySelected(String day) {
// // // //     final availableTimes = times.where((time) => isAvailableSlot(day, time));

// // // //     if (availableTimes.isEmpty) return false;

// // // //     return availableTimes.every(
// // // //       (time) => selectedSlots.contains(slotKey(day, time)),
// // // //     );
// // // //   }

// // // //   bool isTimeSelected(String time) {
// // // //     final availableDays = days.where((day) => isAvailableSlot(day, time));

// // // //     if (availableDays.isEmpty) return false;

// // // //     return availableDays.every(
// // // //       (day) => selectedSlots.contains(slotKey(day, time)),
// // // //     );
// // // //   }

// // // //   @override
// // // //   void initState() {
// // // //     super.initState();
// // // //     fetchSchedule();
// // // //   }

// // // //   // ============================================================
// // // //   // FETCH STUDENT SCHEDULE
// // // //   // ============================================================

// // // //   Future<void> fetchSchedule({bool silent = false}) async {
// // // //     if (!mounted) return;

// // // //     if (!silent) {
// // // //       setState(() {
// // // //         loading = true;
// // // //       });
// // // //     }

// // // //     try {
// // // //       final response = await ApiClient.get(
// // // //         "/api/Student/get-student-schedules",
// // // //       );

// // // //       if (response.statusCode == 200) {
// // // //         final data = jsonDecode(utf8.decode(response.bodyBytes));

// // // //         final Map<String, String> loadedStatuses = {};
// // // //         final Set<String> loadedSelected = {};

// // // //         bool loadedSpecific = false;
// // // //         DateTime? loadedStart;
// // // //         DateTime? loadedEnd;

// // // //         if (data is List) {
// // // //           for (var item in data) {
// // // //             if (item is! Map) continue;

// // // //             final day = normalizeDay(item["day"]?.toString() ?? "");
// // // //             final time = normalizeTime(item["time"]?.toString() ?? "");

// // // //             if (day.isEmpty || time.isEmpty) continue;

// // // //             final key = slotKey(day, time);

// // // //             String status =
// // // //                 item["slot_status"]?.toString().toLowerCase() ?? "green";

// // // //             if (!["green", "red", "yellow"].contains(status)) {
// // // //               status = "green";
// // // //             }

// // // //             loadedStatuses[key] = status;

// // // //             // Only free slots are selectable.
// // // //             // Existing booked slots remain protected.
// // // //             if (status == "green") {
// // // //               loadedSelected.add(key);
// // // //             }

// // // //             // Availability type and date range
// // // //             final type = item["type"]?.toString().toLowerCase() ?? "";

// // // //             if (type.contains("specific")) {
// // // //               loadedSpecific = true;
// // // //             }

// // // //             if (item["startDate"] != null) {
// // // //               loadedStart = DateTime.tryParse(item["startDate"].toString());
// // // //             }

// // // //             if (item["endDate"] != null) {
// // // //               loadedEnd = DateTime.tryParse(item["endDate"].toString());
// // // //             }
// // // //           }
// // // //         }

// // // //         if (!mounted) return;

// // // //         setState(() {
// // // //           slotStatuses
// // // //             ..clear()
// // // //             ..addAll(loadedStatuses);

// // // //           selectedSlots
// // // //             ..clear()
// // // //             ..addAll(loadedSelected);

// // // //           isSpecificTime = loadedSpecific;
// // // //           startDate = loadedStart;
// // // //           endDate = loadedEnd;
// // // //         });
// // // //       } else {
// // // //         showMessage(
// // // //           "Unable to load schedule (${response.statusCode})",
// // // //           error: true,
// // // //         );
// // // //       }
// // // //     } catch (e) {
// // // //       showMessage("Error: $e", error: true);
// // // //     }

// // // //     if (mounted && !silent) {
// // // //       setState(() {
// // // //         loading = false;
// // // //       });
// // // //     }
// // // //   }

// // // //   // ============================================================
// // // //   // SAVE STUDENT SCHEDULE
// // // //   // ============================================================

// // // //   Future<void> saveSchedule() async {
// // // //     if (saving) return;

// // // //     if (selectedSlots.isEmpty) {
// // // //       showMessage("Please select available schedule slots");
// // // //       return;
// // // //     }

// // // //     if (isSpecificTime) {
// // // //       if (startDate == null || endDate == null) {
// // // //         showMessage("Please select start and end date");
// // // //         return;
// // // //       }

// // // //       if (endDate!.isBefore(startDate!)) {
// // // //         showMessage("End date cannot be before start date");
// // // //         return;
// // // //       }
// // // //     }

// // // //     setState(() {
// // // //       saving = true;
// // // //     });

// // // //     try {
// // // //       final List<Map<String, dynamic>> slots = [];

// // // //       for (final key in selectedSlots) {
// // // //         final index = key.indexOf("_");

// // // //         if (index == -1) continue;

// // // //         slots.add({
// // // //           "day": key.substring(0, index),
// // // //           "time": originalTimeLabel(key.substring(index + 1)),
// // // //         });
// // // //       }

// // // //       final Map<String, dynamic> body = {
// // // //         "availabilityType": isSpecificTime ? "specific" : "full",
// // // //         "startDate": isSpecificTime && startDate != null
// // // //             ? apiDate(startDate!)
// // // //             : null,
// // // //         "endDate":
// // // //             isSpecificTime && endDate != null ? apiDate(endDate!) : null,
// // // //         "slots": slots,
// // // //       };

// // // //       final response = await ApiClient.post(
// // // //         "/api/Student/save-student-schedule",
// // // //         body,
// // // //       );

// // // //       if (response.statusCode == 200) {
// // // //         showMessage("Schedule saved successfully");
// // // //         await fetchSchedule(silent: true);
// // // //       } else {
// // // //         String errorMessage = "Save failed";

// // // //         try {
// // // //           final data = jsonDecode(utf8.decode(response.bodyBytes));

// // // //           if (data is Map) {
// // // //             errorMessage = data["error"]?.toString() ??
// // // //                 data["message"]?.toString() ??
// // // //                 "Save failed";
// // // //           }
// // // //         } catch (_) {
// // // //           if (response.body.isNotEmpty) {
// // // //             errorMessage = response.body;
// // // //           }
// // // //         }

// // // //         showMessage(errorMessage, error: true);
// // // //       }
// // // //     } catch (e) {
// // // //       showMessage("Error: $e", error: true);
// // // //     }

// // // //     if (mounted) {
// // // //       setState(() {
// // // //         saving = false;
// // // //       });
// // // //     }
// // // //   }

// // // //   // ============================================================
// // // //   // DATE PICKER
// // // //   // ============================================================

// // // //   Future<void> pickDate(bool isStart) async {
// // // //     if (saving) return;

// // // //     final now = DateTime.now();

// // // //     final today = DateTime(now.year, now.month, now.day);

// // // //     DateTime first = isStart ? today : (startDate ?? today);

// // // //     final DateTime initial = (isStart ? startDate : endDate) ?? first;

// // // //     // Allow already saved past dates
// // // //     if (initial.isBefore(first)) {
// // // //       first = initial;
// // // //     }

// // // //     final picked = await showDatePicker(
// // // //       context: context,
// // // //       initialDate: initial,
// // // //       firstDate: first,
// // // //       lastDate: DateTime(2035),
// // // //       builder: (context, child) {
// // // //         return Theme(
// // // //           data: Theme.of(context).copyWith(
// // // //             colorScheme: const ColorScheme.light(
// // // //               primary: _teal,
// // // //               onPrimary: Colors.white,
// // // //               surface: Colors.white,
// // // //               onSurface: _ink,
// // // //             ),
// // // //           ),
// // // //           child: child!,
// // // //         );
// // // //       },
// // // //     );

// // // //     if (picked == null) return;

// // // //     setState(() {
// // // //       if (isStart) {
// // // //         startDate = picked;

// // // //         if (endDate != null && endDate!.isBefore(picked)) {
// // // //           endDate = null;
// // // //         }
// // // //       } else {
// // // //         endDate = picked;
// // // //       }
// // // //     });
// // // //   }

// // // //   // ============================================================
// // // //   // SELECTION ACTIONS
// // // //   // ============================================================

// // // //   void selectSlot(String day, String time) {
// // // //     if (saving) return;

// // // //     // Booked slots cannot be changed.
// // // //     if (!isAvailableSlot(day, time)) return;

// // // //     final key = slotKey(day, time);

// // // //     setState(() {
// // // //       if (selectedSlots.contains(key)) {
// // // //         selectedSlots.remove(key);
// // // //       } else {
// // // //         selectedSlots.add(key);
// // // //       }
// // // //     });
// // // //   }

// // // //   void selectDay(String day) {
// // // //     if (saving) return;

// // // //     final availableTimes =
// // // //         times.where((time) => isAvailableSlot(day, time)).toList();

// // // //     if (availableTimes.isEmpty) return;

// // // //     final allSelected = availableTimes.every(
// // // //       (time) => selectedSlots.contains(slotKey(day, time)),
// // // //     );

// // // //     setState(() {
// // // //       for (final time in availableTimes) {
// // // //         final key = slotKey(day, time);

// // // //         if (allSelected) {
// // // //           selectedSlots.remove(key);
// // // //         } else {
// // // //           selectedSlots.add(key);
// // // //         }
// // // //       }
// // // //     });
// // // //   }

// // // //   void selectTime(String time) {
// // // //     if (saving) return;

// // // //     final availableDays =
// // // //         days.where((day) => isAvailableSlot(day, time)).toList();

// // // //     if (availableDays.isEmpty) return;

// // // //     final allSelected = availableDays.every(
// // // //       (day) => selectedSlots.contains(slotKey(day, time)),
// // // //     );

// // // //     setState(() {
// // // //       for (final day in availableDays) {
// // // //         final key = slotKey(day, time);

// // // //         if (allSelected) {
// // // //           selectedSlots.remove(key);
// // // //         } else {
// // // //           selectedSlots.add(key);
// // // //         }
// // // //       }
// // // //     });
// // // //   }

// // // //   void clearAllSlots() {
// // // //     if (saving) return;

// // // //     setState(() {
// // // //       selectedSlots.clear();
// // // //       startDate = null;
// // // //       endDate = null;
// // // //     });
// // // //   }

// // // //   // ============================================================
// // // //   // NAVIGATION
// // // //   // ============================================================

// // // //   void openPage(int index, Widget page) {
// // // //     setState(() {
// // // //       selectedIndex = index;
// // // //     });

// // // //     Navigator.push(
// // // //       context,
// // // //       MaterialPageRoute(builder: (context) => page),
// // // //     ).then((_) {
// // // //       // Back on the Schedule tab when returning
// // // //       if (mounted) {
// // // //         setState(() {
// // // //           selectedIndex = 0;
// // // //         });
// // // //       }
// // // //     });
// // // //   }

// // // //   void onTapBottom(int index) {
// // // //     if (index == 0) return;

// // // //     if (index == 1) {
// // // //       openPage(1, const StudentAddCourses());
// // // //     } else if (index == 2) {
// // // //       openPage(2, const StudentCourses());
// // // //     } else if (index == 3) {
// // // //       openPage(3, const StudentAllClasses());
// // // //     }
// // // //   }

// // // //   void openAddFriend() {
// // // //     Navigator.push(
// // // //       context,
// // // //       MaterialPageRoute(builder: (context) => const StudentAddFriend()),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: SUMMARY CARD
// // // //   // ============================================================

// // // //   Widget buildSummaryCard() {
// // // //     return ClipRRect(
// // // //       borderRadius: BorderRadius.circular(22),
// // // //       child: Container(
// // // //         width: double.infinity,
// // // //         decoration: const BoxDecoration(
// // // //           gradient: LinearGradient(
// // // //             colors: [_teal, _tealLight],
// // // //             begin: Alignment.topLeft,
// // // //             end: Alignment.bottomRight,
// // // //           ),
// // // //         ),
// // // //         child: Stack(
// // // //           children: [
// // // //             // Soft decorative circles
// // // //             Positioned(
// // // //               right: -30,
// // // //               top: -30,
// // // //               child: Container(
// // // //                 height: 110,
// // // //                 width: 110,
// // // //                 decoration: const BoxDecoration(
// // // //                   shape: BoxShape.circle,
// // // //                   color: Color(0x14FFFFFF),
// // // //                 ),
// // // //               ),
// // // //             ),
// // // //             Positioned(
// // // //               right: 40,
// // // //               bottom: -40,
// // // //               child: Container(
// // // //                 height: 90,
// // // //                 width: 90,
// // // //                 decoration: const BoxDecoration(
// // // //                   shape: BoxShape.circle,
// // // //                   color: Color(0x0FFFFFFF),
// // // //                 ),
// // // //               ),
// // // //             ),

// // // //             Padding(
// // // //               padding: const EdgeInsets.all(18),
// // // //               child: Column(
// // // //                 crossAxisAlignment: CrossAxisAlignment.start,
// // // //                 children: [
// // // //                   Row(
// // // //                     children: [
// // // //                       Expanded(
// // // //                         child: Column(
// // // //                           crossAxisAlignment: CrossAxisAlignment.start,
// // // //                           children: const [
// // // //                             Text(
// // // //                               "MY AVAILABILITY",
// // // //                               style: TextStyle(
// // // //                                 color: Color(0xB3FFFFFF),
// // // //                                 fontSize: 10.5,
// // // //                                 fontWeight: FontWeight.w700,
// // // //                                 letterSpacing: 1.2,
// // // //                               ),
// // // //                             ),
// // // //                             SizedBox(height: 4),
// // // //                             Text(
// // // //                               "Manage your schedule",
// // // //                               style: TextStyle(
// // // //                                 color: Colors.white,
// // // //                                 fontSize: 21,
// // // //                                 fontWeight: FontWeight.w800,
// // // //                                 letterSpacing: -0.3,
// // // //                               ),
// // // //                             ),
// // // //                           ],
// // // //                         ),
// // // //                       ),
// // // //                       Container(
// // // //                         padding: const EdgeInsets.symmetric(
// // // //                           horizontal: 10,
// // // //                           vertical: 6,
// // // //                         ),
// // // //                         decoration: BoxDecoration(
// // // //                           color: const Color(0x2EFFFFFF),
// // // //                           borderRadius: BorderRadius.circular(20),
// // // //                         ),
// // // //                         child: Row(
// // // //                           mainAxisSize: MainAxisSize.min,
// // // //                           children: [
// // // //                             Icon(
// // // //                               isSpecificTime
// // // //                                   ? Icons.date_range_rounded
// // // //                                   : Icons.all_inclusive_rounded,
// // // //                               color: Colors.white,
// // // //                               size: 14,
// // // //                             ),
// // // //                             const SizedBox(width: 5),
// // // //                             Text(
// // // //                               isSpecificTime ? "Specific" : "Full Time",
// // // //                               style: const TextStyle(
// // // //                                 color: Colors.white,
// // // //                                 fontSize: 11,
// // // //                                 fontWeight: FontWeight.w700,
// // // //                               ),
// // // //                             ),
// // // //                           ],
// // // //                         ),
// // // //                       ),
// // // //                     ],
// // // //                   ),
// // // //                   const SizedBox(height: 6),
// // // //                   const Text(
// // // //                     "Choose the time slots you are free to learn.",
// // // //                     style: TextStyle(
// // // //                       color: Color(0xCCFFFFFF),
// // // //                       fontSize: 12.5,
// // // //                     ),
// // // //                   ),
// // // //                   const SizedBox(height: 16),
// // // //                   Container(
// // // //                     padding: const EdgeInsets.symmetric(vertical: 12),
// // // //                     decoration: BoxDecoration(
// // // //                       color: const Color(0x26FFFFFF),
// // // //                       borderRadius: BorderRadius.circular(14),
// // // //                     ),
// // // //                     child: Row(
// // // //                       children: [
// // // //                         buildStat(selectedCount, "Selected"),
// // // //                         buildStatDivider(),
// // // //                         buildStat(freeCount, "Free"),
// // // //                         buildStatDivider(),
// // // //                         buildStat(bookedCount, "Booked"),
// // // //                       ],
// // // //                     ),
// // // //                   ),
// // // //                 ],
// // // //               ),
// // // //             ),
// // // //           ],
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget buildStat(int value, String label) {
// // // //     return Expanded(
// // // //       child: Column(
// // // //         children: [
// // // //           Text(
// // // //             "$value",
// // // //             style: const TextStyle(
// // // //               color: Colors.white,
// // // //               fontSize: 20,
// // // //               fontWeight: FontWeight.w800,
// // // //             ),
// // // //           ),
// // // //           const SizedBox(height: 2),
// // // //           Text(
// // // //             label,
// // // //             style: const TextStyle(
// // // //               color: Color(0xB3FFFFFF),
// // // //               fontSize: 11,
// // // //               fontWeight: FontWeight.w600,
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget buildStatDivider() {
// // // //     return Container(
// // // //       width: 1,
// // // //       height: 28,
// // // //       color: const Color(0x33FFFFFF),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: SECTION TITLE
// // // //   // ============================================================

// // // //   Widget buildSectionTitle(String title, String subtitle) {
// // // //     return Column(
// // // //       crossAxisAlignment: CrossAxisAlignment.start,
// // // //       children: [
// // // //         Text(
// // // //           title,
// // // //           style: const TextStyle(
// // // //             fontSize: 15.5,
// // // //             fontWeight: FontWeight.w800,
// // // //             color: _ink,
// // // //           ),
// // // //         ),
// // // //         const SizedBox(height: 3),
// // // //         Text(
// // // //           subtitle,
// // // //           style: const TextStyle(
// // // //             fontSize: 12,
// // // //             color: _muted,
// // // //           ),
// // // //         ),
// // // //       ],
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: AVAILABILITY TYPE (FULL TIME / SPECIFIC TIME)
// // // //   // ============================================================

// // // //   Widget buildTypeSelector() {
// // // //     return Container(
// // // //       padding: const EdgeInsets.all(5),
// // // //       decoration: BoxDecoration(
// // // //         color: const Color(0xFFE6EEEC),
// // // //         borderRadius: BorderRadius.circular(16),
// // // //       ),
// // // //       child: Row(
// // // //         children: [
// // // //           typeOption("Specific Time", Icons.date_range_rounded, true),
// // // //           typeOption("Full Time", Icons.all_inclusive_rounded, false),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget typeOption(String label, IconData icon, bool value) {
// // // //     final bool selected = isSpecificTime == value;

// // // //     return Expanded(
// // // //       child: GestureDetector(
// // // //         behavior: HitTestBehavior.opaque,
// // // //         onTap: saving
// // // //             ? null
// // // //             : () {
// // // //                 setState(() {
// // // //                   isSpecificTime = value;
// // // //                 });
// // // //               },
// // // //         child: AnimatedContainer(
// // // //           duration: const Duration(milliseconds: 200),
// // // //           padding: const EdgeInsets.symmetric(vertical: 13),
// // // //           decoration: BoxDecoration(
// // // //             color: selected ? Colors.white : Colors.transparent,
// // // //             borderRadius: BorderRadius.circular(12),
// // // //             boxShadow: selected
// // // //                 ? const [
// // // //                     BoxShadow(
// // // //                       color: Color(0x14000000),
// // // //                       blurRadius: 8,
// // // //                       offset: Offset(0, 2),
// // // //                     ),
// // // //                   ]
// // // //                 : const [],
// // // //           ),
// // // //           child: Row(
// // // //             mainAxisAlignment: MainAxisAlignment.center,
// // // //             children: [
// // // //               Icon(
// // // //                 icon,
// // // //                 size: 18,
// // // //                 color: selected ? _teal : _muted,
// // // //               ),
// // // //               const SizedBox(width: 7),
// // // //               Flexible(
// // // //                 child: Text(
// // // //                   label,
// // // //                   maxLines: 1,
// // // //                   overflow: TextOverflow.ellipsis,
// // // //                   style: TextStyle(
// // // //                     fontSize: 13,
// // // //                     fontWeight: FontWeight.w800,
// // // //                     color: selected ? _teal : _muted,
// // // //                   ),
// // // //                 ),
// // // //               ),
// // // //             ],
// // // //           ),
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: DATE RANGE (ONLY FOR SPECIFIC TIME)
// // // //   // ============================================================

// // // //   Widget buildDateRange() {
// // // //     int? totalDays;

// // // //     if (startDate != null && endDate != null) {
// // // //       totalDays = endDate!.difference(startDate!).inDays + 1;
// // // //     }

// // // //     return Container(
// // // //       width: double.infinity,
// // // //       padding: const EdgeInsets.all(14),
// // // //       decoration: BoxDecoration(
// // // //         color: Colors.white,
// // // //         borderRadius: BorderRadius.circular(18),
// // // //         border: Border.all(color: _line),
// // // //       ),
// // // //       child: Column(
// // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // //         children: [
// // // //           Row(
// // // //             children: [
// // // //               Expanded(
// // // //                 child: buildSectionTitle(
// // // //                   "Date range",
// // // //                   "Set the period for this availability.",
// // // //                 ),
// // // //               ),
// // // //               if (totalDays != null)
// // // //                 Container(
// // // //                   padding: const EdgeInsets.symmetric(
// // // //                     horizontal: 10,
// // // //                     vertical: 5,
// // // //                   ),
// // // //                   decoration: BoxDecoration(
// // // //                     color: _tealSoft,
// // // //                     borderRadius: BorderRadius.circular(20),
// // // //                   ),
// // // //                   child: Text(
// // // //                     totalDays == 1 ? "1 day" : "$totalDays days",
// // // //                     style: const TextStyle(
// // // //                       fontSize: 11.5,
// // // //                       fontWeight: FontWeight.w800,
// // // //                       color: _teal,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //             ],
// // // //           ),
// // // //           const SizedBox(height: 12),
// // // //           Row(
// // // //             children: [
// // // //               dateTile("START DATE", startDate, true),
// // // //               const Padding(
// // // //                 padding: EdgeInsets.symmetric(horizontal: 8),
// // // //                 child: Icon(
// // // //                   Icons.arrow_forward_rounded,
// // // //                   size: 18,
// // // //                   color: _muted,
// // // //                 ),
// // // //               ),
// // // //               dateTile("END DATE", endDate, false),
// // // //             ],
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget dateTile(String label, DateTime? date, bool isStart) {
// // // //     final bool hasDate = date != null;

// // // //     return Expanded(
// // // //       child: InkWell(
// // // //         borderRadius: BorderRadius.circular(14),
// // // //         onTap: () => pickDate(isStart),
// // // //         child: Container(
// // // //           padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
// // // //           decoration: BoxDecoration(
// // // //             color: hasDate ? _tealSoft : const Color(0xFFF8FAF9),
// // // //             borderRadius: BorderRadius.circular(14),
// // // //             border: Border.all(
// // // //               color: hasDate ? _teal : _line,
// // // //               width: hasDate ? 1.2 : 1,
// // // //             ),
// // // //           ),
// // // //           child: Row(
// // // //             children: [
// // // //               Icon(
// // // //                 Icons.calendar_month_rounded,
// // // //                 size: 20,
// // // //                 color: hasDate ? _teal : _muted,
// // // //               ),
// // // //               const SizedBox(width: 9),
// // // //               Expanded(
// // // //                 child: Column(
// // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // //                   children: [
// // // //                     Text(
// // // //                       label,
// // // //                       style: const TextStyle(
// // // //                         fontSize: 9.5,
// // // //                         fontWeight: FontWeight.w700,
// // // //                         letterSpacing: 0.6,
// // // //                         color: _muted,
// // // //                       ),
// // // //                     ),
// // // //                     const SizedBox(height: 3),
// // // //                     Text(
// // // //                       hasDate ? showDate(date) : "Select date",
// // // //                       maxLines: 1,
// // // //                       overflow: TextOverflow.ellipsis,
// // // //                       style: TextStyle(
// // // //                         fontSize: 13,
// // // //                         fontWeight: FontWeight.w700,
// // // //                         color: hasDate ? _ink : _muted,
// // // //                       ),
// // // //                     ),
// // // //                   ],
// // // //                 ),
// // // //               ),
// // // //             ],
// // // //           ),
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: LEGEND
// // // //   // ============================================================

// // // //   Widget buildLegend(
// // // //     Color fill,
// // // //     Color border,
// // // //     String label, {
// // // //     bool check = false,
// // // //   }) {
// // // //     return Row(
// // // //       mainAxisSize: MainAxisSize.min,
// // // //       children: [
// // // //         Container(
// // // //           height: 16,
// // // //           width: 16,
// // // //           decoration: BoxDecoration(
// // // //             color: fill,
// // // //             borderRadius: BorderRadius.circular(5),
// // // //             border: Border.all(color: border, width: 1.2),
// // // //           ),
// // // //           child: check
// // // //               ? const Icon(Icons.check, color: Colors.white, size: 11)
// // // //               : null,
// // // //         ),
// // // //         const SizedBox(width: 6),
// // // //         Text(
// // // //           label,
// // // //           style: const TextStyle(
// // // //             fontSize: 11.5,
// // // //             fontWeight: FontWeight.w600,
// // // //             color: _ink,
// // // //           ),
// // // //         ),
// // // //       ],
// // // //     );
// // // //   }

// // // //   Widget buildLegendRow() {
// // // //     return Wrap(
// // // //       spacing: 16,
// // // //       runSpacing: 8,
// // // //       children: [
// // // //         buildLegend(_teal, _teal, "Selected", check: true),
// // // //         buildLegend(_freeFill, _freeBorder, "Available"),
// // // //         buildLegend(_classFill, _classBorder, "Class"),
// // // //         buildLegend(_rescheduleFill, _rescheduleBorder, "Re/Pre-schedule"),
// // // //       ],
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: GRID PIECES
// // // //   // ============================================================

// // // //   // Day header chip
// // // //   Widget buildDayHeader(String day) {
// // // //     final bool daySelected = isDaySelected(day);

// // // //     return GestureDetector(
// // // //       behavior: HitTestBehavior.opaque,
// // // //       onTap: () => selectDay(day),
// // // //       child: Padding(
// // // //         padding: const EdgeInsets.fromLTRB(2.5, 0, 2.5, 6),
// // // //         child: AnimatedContainer(
// // // //           duration: const Duration(milliseconds: 150),
// // // //           padding: const EdgeInsets.symmetric(vertical: 9),
// // // //           decoration: BoxDecoration(
// // // //             color: daySelected ? _teal : _tealSoft,
// // // //             borderRadius: BorderRadius.circular(10),
// // // //           ),
// // // //           child: Center(
// // // //             child: FittedBox(
// // // //               fit: BoxFit.scaleDown,
// // // //               child: Row(
// // // //                 mainAxisSize: MainAxisSize.min,
// // // //                 children: [
// // // //                   Text(
// // // //                     day,
// // // //                     style: TextStyle(
// // // //                       fontSize: 11.5,
// // // //                       fontWeight: FontWeight.w800,
// // // //                       color: daySelected ? Colors.white : _teal,
// // // //                     ),
// // // //                   ),
// // // //                   if (daySelected) ...[
// // // //                     const SizedBox(width: 2),
// // // //                     const Icon(Icons.check, size: 10, color: Colors.white),
// // // //                   ],
// // // //                 ],
// // // //               ),
// // // //             ),
// // // //           ),
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // Time label cell
// // // //   Widget buildTimeCell(String time) {
// // // //     final bool timeSelected = isTimeSelected(time);

// // // //     // "8:00-9:00 am" -> start "8:00", end "9:00 am"
// // // //     final parts = time.split("-");
// // // //     final String start = parts.first.trim();
// // // //     final String end = parts.length > 1 ? parts[1].trim() : "";

// // // //     return GestureDetector(
// // // //       behavior: HitTestBehavior.opaque,
// // // //       onTap: () => selectTime(time),
// // // //       child: Padding(
// // // //         padding: const EdgeInsets.fromLTRB(0, 2.5, 4, 2.5),
// // // //         child: AnimatedContainer(
// // // //           duration: const Duration(milliseconds: 150),
// // // //           padding: const EdgeInsets.symmetric(vertical: 5),
// // // //           decoration: BoxDecoration(
// // // //             color: timeSelected ? _tealSoft : Colors.transparent,
// // // //             borderRadius: BorderRadius.circular(8),
// // // //           ),
// // // //           child: Column(
// // // //             mainAxisSize: MainAxisSize.min,
// // // //             children: [
// // // //               Text(
// // // //                 start,
// // // //                 style: TextStyle(
// // // //                   fontSize: 11,
// // // //                   fontWeight: FontWeight.w800,
// // // //                   color: timeSelected ? _teal : _ink,
// // // //                 ),
// // // //               ),
// // // //               Text(
// // // //                 end,
// // // //                 style: const TextStyle(
// // // //                   fontSize: 8.5,
// // // //                   fontWeight: FontWeight.w600,
// // // //                   color: _muted,
// // // //                 ),
// // // //               ),
// // // //             ],
// // // //           ),
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // Single slot cell
// // // //   Widget buildSlot(String day, String time) {
// // // //     final key = slotKey(day, time);
// // // //     final String status = slotStatuses[key] ?? "green";
// // // //     final bool booked = status == "red" || status == "yellow";
// // // //     final bool selected = selectedSlots.contains(key);

// // // //     Color fill;
// // // //     Color border;
// // // //     Widget? icon;

// // // //     if (status == "red") {
// // // //       fill = _classFill;
// // // //       border = _classBorder;
// // // //       icon = const Icon(Icons.lock_outline, color: _classIcon, size: 14);
// // // //     } else if (status == "yellow") {
// // // //       fill = _rescheduleFill;
// // // //       border = _rescheduleBorder;
// // // //       icon = const Icon(Icons.event_repeat, color: _rescheduleIcon, size: 14);
// // // //     } else if (selected) {
// // // //       fill = _teal;
// // // //       border = _teal;
// // // //       icon = const Icon(Icons.check, color: Colors.white, size: 16);
// // // //     } else {
// // // //       fill = _freeFill;
// // // //       border = _freeBorder;
// // // //       icon = null;
// // // //     }

// // // //     return Padding(
// // // //       padding: const EdgeInsets.all(2.5),
// // // //       child: GestureDetector(
// // // //         behavior: HitTestBehavior.opaque,
// // // //         onTap: booked ? null : () => selectSlot(day, time),
// // // //         child: AspectRatio(
// // // //           aspectRatio: 1,
// // // //           child: AnimatedContainer(
// // // //             duration: const Duration(milliseconds: 150),
// // // //             decoration: BoxDecoration(
// // // //               color: fill,
// // // //               borderRadius: BorderRadius.circular(9),
// // // //               border: Border.all(color: border, width: 1.2),
// // // //             ),
// // // //             child: icon == null ? null : Center(child: icon),
// // // //           ),
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // Schedule grid card
// // // //   Widget buildScheduleCard() {
// // // //     return Container(
// // // //       padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
// // // //       decoration: BoxDecoration(
// // // //         color: Colors.white,
// // // //         borderRadius: BorderRadius.circular(20),
// // // //         border: Border.all(color: _line),
// // // //         boxShadow: const [
// // // //           BoxShadow(
// // // //             color: Color(0x0A000000),
// // // //             blurRadius: 12,
// // // //             offset: Offset(0, 4),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //       child: Column(
// // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // //         children: [
// // // //           Padding(
// // // //             padding: const EdgeInsets.symmetric(horizontal: 2),
// // // //             child: Row(
// // // //               children: [
// // // //                 const Text(
// // // //                   "Weekly schedule",
// // // //                   style: TextStyle(
// // // //                     fontSize: 15,
// // // //                     fontWeight: FontWeight.w800,
// // // //                     color: _ink,
// // // //                   ),
// // // //                 ),
// // // //                 const SizedBox(width: 8),
// // // //                 const Expanded(
// // // //                   child: Text(
// // // //                     "Tap a day or time to select all",
// // // //                     textAlign: TextAlign.right,
// // // //                     maxLines: 1,
// // // //                     overflow: TextOverflow.ellipsis,
// // // //                     style: TextStyle(
// // // //                       fontSize: 10.5,
// // // //                       color: _muted,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //               ],
// // // //             ),
// // // //           ),
// // // //           const SizedBox(height: 12),
// // // //           Table(
// // // //             defaultVerticalAlignment: TableCellVerticalAlignment.middle,
// // // //             columnWidths: const {
// // // //               0: FixedColumnWidth(46),
// // // //               1: FlexColumnWidth(),
// // // //               2: FlexColumnWidth(),
// // // //               3: FlexColumnWidth(),
// // // //               4: FlexColumnWidth(),
// // // //               5: FlexColumnWidth(),
// // // //               6: FlexColumnWidth(),
// // // //               7: FlexColumnWidth(),
// // // //             },
// // // //             children: [
// // // //               TableRow(
// // // //                 children: [
// // // //                   const SizedBox(),
// // // //                   ...days.map(buildDayHeader),
// // // //                 ],
// // // //               ),
// // // //               ...times.map((time) {
// // // //                 return TableRow(
// // // //                   children: [
// // // //                     buildTimeCell(time),
// // // //                     ...days.map((day) => buildSlot(day, time)),
// // // //                   ],
// // // //                 );
// // // //               }),
// // // //             ],
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: BOTTOM ACTION BAR
// // // //   // ============================================================

// // // //   Widget buildActionBar() {
// // // //     return Container(
// // // //       padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
// // // //       decoration: const BoxDecoration(
// // // //         color: Colors.white,
// // // //         border: Border(top: BorderSide(color: _line)),
// // // //       ),
// // // //       child: Row(
// // // //         children: [
// // // //           Expanded(
// // // //             child: OutlinedButton(
// // // //               style: OutlinedButton.styleFrom(
// // // //                 foregroundColor: _ink,
// // // //                 side: const BorderSide(color: Color(0xFFCFDAD7)),
// // // //                 padding: const EdgeInsets.symmetric(vertical: 15),
// // // //                 shape: RoundedRectangleBorder(
// // // //                   borderRadius: BorderRadius.circular(14),
// // // //                 ),
// // // //               ),
// // // //               onPressed: saving ? null : clearAllSlots,
// // // //               child: const Text(
// // // //                 "Clear all",
// // // //                 style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
// // // //               ),
// // // //             ),
// // // //           ),
// // // //           const SizedBox(width: 12),
// // // //           Expanded(
// // // //             flex: 2,
// // // //             child: ElevatedButton(
// // // //               style: ElevatedButton.styleFrom(
// // // //                 backgroundColor: _teal,
// // // //                 disabledBackgroundColor: _teal.withAlpha(150),
// // // //                 elevation: 0,
// // // //                 padding: const EdgeInsets.symmetric(vertical: 15),
// // // //                 shape: RoundedRectangleBorder(
// // // //                   borderRadius: BorderRadius.circular(14),
// // // //                 ),
// // // //               ),
// // // //               onPressed: saving ? null : saveSchedule,
// // // //               child: saving
// // // //                   ? const SizedBox(
// // // //                       height: 20,
// // // //                       width: 20,
// // // //                       child: CircularProgressIndicator(
// // // //                         color: Colors.white,
// // // //                         strokeWidth: 2.2,
// // // //                       ),
// // // //                     )
// // // //                   : const Row(
// // // //                       mainAxisAlignment: MainAxisAlignment.center,
// // // //                       children: [
// // // //                         Icon(
// // // //                           Icons.check_circle_outline,
// // // //                           color: Colors.white,
// // // //                           size: 20,
// // // //                         ),
// // // //                         SizedBox(width: 8),
// // // //                         Text(
// // // //                           "Save schedule",
// // // //                           style: TextStyle(
// // // //                             color: Colors.white,
// // // //                             fontSize: 15,
// // // //                             fontWeight: FontWeight.w800,
// // // //                           ),
// // // //                         ),
// // // //                       ],
// // // //                     ),
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // BUILD
// // // //   // ============================================================

// // // //   @override
// // // //   Widget build(BuildContext context) {
// // // //     return Scaffold(
// // // //       key: scaffoldKey,
// // // //       backgroundColor: _bg,

// // // //       appBar: AppBar(
// // // //         backgroundColor: Colors.white,
// // // //         surfaceTintColor: Colors.transparent,
// // // //         elevation: 0,
// // // //         scrolledUnderElevation: 0,
// // // //         leading: IconButton(
// // // //           icon: const Icon(Icons.menu_rounded, color: _ink),
// // // //           onPressed: () {
// // // //             scaffoldKey.currentState!.openDrawer();
// // // //           },
// // // //         ),
// // // //         centerTitle: true,
// // // //         title: Row(
// // // //           mainAxisSize: MainAxisSize.min,
// // // //           children: [
// // // //             Image.asset(
// // // //               "assets/images/logo.png",
// // // //               height: 30,
// // // //               errorBuilder: (context, error, stackTrace) {
// // // //                 return const Icon(
// // // //                   Icons.school_rounded,
// // // //                   color: _teal,
// // // //                   size: 28,
// // // //                 );
// // // //               },
// // // //             ),
// // // //             const SizedBox(width: 8),
// // // //             const Text(
// // // //               "House of Tutor",
// // // //               style: TextStyle(
// // // //                 color: _ink,
// // // //                 fontSize: 17,
// // // //                 fontWeight: FontWeight.w800,
// // // //               ),
// // // //             ),
// // // //           ],
// // // //         ),
// // // //         actions: [
// // // //           IconButton(
// // // //             tooltip: "Add friend",
// // // //             icon: const Icon(Icons.person_add_alt_1_outlined, color: _ink),
// // // //             onPressed: openAddFriend,
// // // //           ),
// // // //           IconButton(
// // // //             tooltip: "Notifications",
// // // //             icon: const Icon(Icons.notifications_none_rounded, color: _ink),
// // // //             onPressed: () {
// // // //               Navigator.push(
// // // //                 context,
// // // //                 MaterialPageRoute(
// // // //                   builder: (context) => const StudentNotfications(),
// // // //                 ),
// // // //               );
// // // //             },
// // // //           ),
// // // //           const SizedBox(width: 4),
// // // //         ],
// // // //         bottom: const PreferredSize(
// // // //           preferredSize: Size.fromHeight(1),
// // // //           child: Divider(height: 1, thickness: 1, color: _line),
// // // //         ),
// // // //       ),

// // // //       drawer: const StudentDrawer(),

// // // //       body: loading
// // // //           ? const Center(
// // // //               child: CircularProgressIndicator(color: _teal),
// // // //             )
// // // //           : SafeArea(
// // // //               child: Column(
// // // //                 children: [
// // // //                   Expanded(
// // // //                     child: RefreshIndicator(
// // // //                       color: _teal,
// // // //                       onRefresh: () => fetchSchedule(silent: true),
// // // //                       child: SingleChildScrollView(
// // // //                         physics: const AlwaysScrollableScrollPhysics(),
// // // //                         padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
// // // //                         child: Column(
// // // //                           crossAxisAlignment: CrossAxisAlignment.start,
// // // //                           children: [
// // // //                             // Summary
// // // //                             buildSummaryCard(),

// // // //                             const SizedBox(height: 22),

// // // //                             // Availability type
// // // //                             buildSectionTitle(
// // // //                               "Availability type",
// // // //                               "Select your preferred learning schedule.",
// // // //                             ),
// // // //                             const SizedBox(height: 12),
// // // //                             buildTypeSelector(),

// // // //                             // Date range
// // // //                             AnimatedSize(
// // // //                               duration: const Duration(milliseconds: 220),
// // // //                               curve: Curves.easeOut,
// // // //                               alignment: Alignment.topCenter,
// // // //                               child: isSpecificTime
// // // //                                   ? Padding(
// // // //                                       padding:
// // // //                                           const EdgeInsets.only(top: 16),
// // // //                                       child: buildDateRange(),
// // // //                                     )
// // // //                                   : const SizedBox(width: double.infinity),
// // // //                             ),

// // // //                             const SizedBox(height: 22),

// // // //                             // Legend
// // // //                             buildLegendRow(),

// // // //                             const SizedBox(height: 14),

// // // //                             // Grid
// // // //                             buildScheduleCard(),
// // // //                           ],
// // // //                         ),
// // // //                       ),
// // // //                     ),
// // // //                   ),

// // // //                   // Save / Clear
// // // //                   buildActionBar(),
// // // //                 ],
// // // //               ),
// // // //             ),

// // // //       bottomNavigationBar: Container(
// // // //         decoration: const BoxDecoration(
// // // //           border: Border(top: BorderSide(color: _line)),
// // // //         ),
// // // //         child: BottomNavigationBar(
// // // //           currentIndex: selectedIndex,
// // // //           type: BottomNavigationBarType.fixed,
// // // //           backgroundColor: Colors.white,
// // // //           elevation: 0,
// // // //           selectedItemColor: _teal,
// // // //           unselectedItemColor: const Color(0xFF93A5A1),
// // // //           selectedLabelStyle: const TextStyle(
// // // //             fontSize: 11.5,
// // // //             fontWeight: FontWeight.w800,
// // // //           ),
// // // //           unselectedLabelStyle: const TextStyle(
// // // //             fontSize: 11.5,
// // // //             fontWeight: FontWeight.w600,
// // // //           ),
// // // //           onTap: onTapBottom,
// // // //           items: const [
// // // //             BottomNavigationBarItem(
// // // //               icon: Icon(Icons.calendar_today_outlined),
// // // //               activeIcon: Icon(Icons.calendar_today),
// // // //               label: "Schedule",
// // // //             ),
// // // //             BottomNavigationBarItem(
// // // //               icon: Icon(Icons.add_box_outlined),
// // // //               activeIcon: Icon(Icons.add_box),
// // // //               label: "Add courses",
// // // //             ),
// // // //             BottomNavigationBarItem(
// // // //               icon: Icon(Icons.menu_book_outlined),
// // // //               activeIcon: Icon(Icons.menu_book),
// // // //               label: "My courses",
// // // //             ),
// // // //             BottomNavigationBarItem(
// // // //               icon: Icon(Icons.class_outlined),
// // // //               activeIcon: Icon(Icons.class_),
// // // //               label: "Classes",
// // // //             ),
// // // //           ],
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }
// // // // }



































// // // // import 'dart:convert';
// // // // import 'package:flutter/material.dart';
// // // // import 'package:house_of_tutor/StudentAddCourses.dart';
// // // // import 'package:house_of_tutor/StudentAddFriend.dart';
// // // // import 'package:house_of_tutor/StudentAllClasses.dart';
// // // // import 'package:house_of_tutor/StudentCourses.dart';
// // // // import 'package:house_of_tutor/StudentDrawer.dart';
// // // // import 'package:house_of_tutor/StudentNotfications.dart';
// // // // import 'package:house_of_tutor/services/api_client.dart';

// // // // class StudentHome extends StatefulWidget {
// // // //   const StudentHome({super.key});

// // // //   @override
// // // //   State<StudentHome> createState() => _StudentHomeState();
// // // // }

// // // // class _StudentHomeState extends State<StudentHome> {
// // // //   // ============================================================
// // // //   // THEME COLORS
// // // //   // ============================================================

// // // //   static const Color _teal = Color(0xFF0F766E);
// // // //   static const Color _tealLight = Color(0xFF14998E);
// // // //   static const Color _tealSoft = Color(0xFFE6F4F1);
// // // //   static const Color _bg = Color(0xFFF4F7F6);
// // // //   static const Color _ink = Color(0xFF16302B);
// // // //   static const Color _muted = Color(0xFF6B7F7A);
// // // //   static const Color _line = Color(0xFFE3ECEA);

// // // //   static const Color _freeFill = Color(0xFFE8F5EE);
// // // //   static const Color _freeBorder = Color(0xFFBFE3CF);
// // // //   static const Color _classFill = Color(0xFFFDE8E8);
// // // //   static const Color _classBorder = Color(0xFFF6C4C4);
// // // //   static const Color _classIcon = Color(0xFFDC2626);
// // // //   static const Color _rescheduleFill = Color(0xFFFEF3D6);
// // // //   static const Color _rescheduleBorder = Color(0xFFF5DB9A);
// // // //   static const Color _rescheduleIcon = Color(0xFFB45309);

// // // //   // ============================================================
// // // //   // BASIC VARIABLES
// // // //   // ============================================================

// // // //   final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey<ScaffoldState>();

// // // //   int selectedIndex = 0;

// // // //   bool loading = true;
// // // //   bool saving = false;

// // // //   // Blocked account status
// // // //   bool isBlocked = false;
// // // //   bool checkingBlockStatus = false;

// // // //   bool isSpecificTime = false;

// // // //   DateTime? startDate;
// // // //   DateTime? endDate;

// // // //   final List<String> days = [
// // // //     "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun",
// // // //   ];

// // // //   final List<String> times = [
// // // //     "8:00-9:00 am",
// // // //     "9:00-10:00 am",
// // // //     "10:00-11:00 am",
// // // //     "11:00-12:00 pm",
// // // //     "12:00-1:00 pm",
// // // //     "1:00-2:00 pm",
// // // //     "2:00-3:00 pm",
// // // //     "3:00-4:00 pm",
// // // //     "4:00-5:00 pm",
// // // //     "5:00-6:00 pm",
// // // //     "6:00-7:00 pm",
// // // //     "7:00-8:00 pm",
// // // //     "8:00-9:00 pm",
// // // //     "9:00-10:00 pm",
// // // //   ];

// // // //   static const List<String> _months = [
// // // //     "Jan", "Feb", "Mar", "Apr",
// // // //     "May", "Jun", "Jul", "Aug",
// // // //     "Sep", "Oct", "Nov", "Dec",
// // // //   ];

// // // //   final Map<String, String> slotStatuses = {};
// // // //   final Set<String> selectedSlots = {};

// // // //   // ============================================================
// // // //   // BLOCKED ACCOUNT HANDLING
// // // //   // ============================================================

// // // //   Future<bool> checkAccountBlockStatus({bool showPopup = false}) async {
// // // //     if (checkingBlockStatus) {
// // // //       return isBlocked;
// // // //     }

// // // //     checkingBlockStatus = true;

// // // //     try {
// // // //       final response = await ApiClient.get(
// // // //         "/api/Account/block-status",
// // // //       );

// // // //       dynamic decoded;

// // // //       try {
// // // //         decoded = await ApiClient.decodeJson(response);
// // // //       } catch (_) {
// // // //         decoded = null;
// // // //       }

// // // //       bool blocked = false;

// // // //       if (response.statusCode == 200 && decoded is Map) {
// // // //         blocked = decoded["blocked"] == true;
// // // //       } else if (response.statusCode == 403) {
// // // //         blocked = true;
// // // //       }

// // // //       if (!mounted) return blocked;

// // // //       setState(() {
// // // //         isBlocked = blocked;
// // // //       });

// // // //       if (blocked && showPopup) {
// // // //         showBlockedAccountDialog();
// // // //       }

// // // //       return blocked;
// // // //     } catch (e) {
// // // //       debugPrint("STUDENT BLOCK STATUS ERROR: $e");

// // // //       // If the status endpoint is unavailable, keep the
// // // //       // previously known status. Backend middleware remains
// // // //       // responsible for protecting restricted endpoints.
// // // //       return isBlocked;
// // // //     } finally {
// // // //       checkingBlockStatus = false;
// // // //     }
// // // //   }

// // // //   Future<bool> ensureStudentNotBlocked() async {
// // // //     final blocked = await checkAccountBlockStatus();

// // // //     if (blocked) {
// // // //       showBlockedAccountDialog();
// // // //       return false;
// // // //     }

// // // //     return true;
// // // //   }

// // // //   void showBlockedAccountDialog() {
// // // //     if (!mounted) return;

// // // //     // Prevent duplicate blocked dialogs.
// // // //     if (ModalRoute.of(context)?.isCurrent != true) return;

// // // //     showDialog(
// // // //       context: context,
// // // //       barrierDismissible: false,
// // // //       builder: (dialogContext) {
// // // //         return AlertDialog(
// // // //           shape: RoundedRectangleBorder(
// // // //             borderRadius: BorderRadius.circular(18),
// // // //           ),
// // // //           icon: const Icon(
// // // //             Icons.block_rounded,
// // // //             color: Colors.red,
// // // //             size: 45,
// // // //           ),
// // // //           title: const Text(
// // // //             "Account Blocked",
// // // //             textAlign: TextAlign.center,
// // // //             style: TextStyle(fontWeight: FontWeight.bold),
// // // //           ),
// // // //           content: const Text(
// // // //             "Your account is blocked by Admin. "
// // // //             "Please request the Admin to unblock your account.\n\n"
// // // //             "You can submit an unblock request from Edit Profile.",
// // // //             textAlign: TextAlign.center,
// // // //             style: TextStyle(
// // // //               fontSize: 14,
// // // //               height: 1.5,
// // // //             ),
// // // //           ),
// // // //           actionsAlignment: MainAxisAlignment.center,
// // // //           actions: [
// // // //             ElevatedButton(
// // // //               onPressed: () => Navigator.pop(dialogContext),
// // // //               style: ElevatedButton.styleFrom(
// // // //                 backgroundColor: _teal,
// // // //                 foregroundColor: Colors.white,
// // // //                 minimumSize: const Size(130, 44),
// // // //                 shape: RoundedRectangleBorder(
// // // //                   borderRadius: BorderRadius.circular(10),
// // // //                 ),
// // // //               ),
// // // //               child: const Text("OK"),
// // // //             ),
// // // //           ],
// // // //         );
// // // //       },
// // // //     );
// // // //   }

// // // //   // Call this when an API returns HTTP 403.
// // // //   Future<bool> handleBlockedResponse(int statusCode) async {
// // // //     if (statusCode != 403) return false;

// // // //     if (mounted) {
// // // //       setState(() {
// // // //         isBlocked = true;
// // // //       });
// // // //     }

// // // //     showBlockedAccountDialog();
// // // //     return true;
// // // //   }

// // // //   // ============================================================
// // // //   // HELPERS
// // // //   // ============================================================

// // // //   String normalizeDay(String day) {
// // // //     final value = day.trim().toLowerCase();

// // // //     if (value.startsWith("mon")) return "Mon";
// // // //     if (value.startsWith("tue")) return "Tue";
// // // //     if (value.startsWith("wed")) return "Wed";
// // // //     if (value.startsWith("thu")) return "Thu";
// // // //     if (value.startsWith("fri")) return "Fri";
// // // //     if (value.startsWith("sat")) return "Sat";
// // // //     if (value.startsWith("sun")) return "Sun";

// // // //     return day.trim();
// // // //   }

// // // //   String normalizeTime(String value) {
// // // //     return value
// // // //         .trim()
// // // //         .toLowerCase()
// // // //         .replaceAll("–", "-")
// // // //         .replaceAll("—", "-")
// // // //         .replaceAll(RegExp(r'\s+'), "");
// // // //   }

// // // //   String slotKey(String day, String time) {
// // // //     return "${normalizeDay(day)}_${normalizeTime(time)}";
// // // //   }

// // // //   String originalTimeLabel(String normalized) {
// // // //     for (final t in times) {
// // // //       if (normalizeTime(t) == normalized) return t;
// // // //     }
// // // //     return normalized;
// // // //   }

// // // //   String showDate(DateTime d) {
// // // //     return "${d.day.toString().padLeft(2, '0')} "
// // // //         "${_months[d.month - 1]} ${d.year}";
// // // //   }

// // // //   String apiDate(DateTime d) {
// // // //     final m = d.month.toString().padLeft(2, '0');
// // // //     final day = d.day.toString().padLeft(2, '0');
// // // //     return "${d.year}-$m-$day";
// // // //   }

// // // //   void showMessage(String message, {bool error = false}) {
// // // //     if (!mounted) return;

// // // //     ScaffoldMessenger.of(context)
// // // //       ..hideCurrentSnackBar()
// // // //       ..showSnackBar(
// // // //         SnackBar(
// // // //           content: Text(
// // // //             message,
// // // //             style: const TextStyle(fontWeight: FontWeight.w600),
// // // //           ),
// // // //           backgroundColor: error ? const Color(0xFFB91C1C) : _teal,
// // // //           behavior: SnackBarBehavior.floating,
// // // //           margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
// // // //           shape: RoundedRectangleBorder(
// // // //             borderRadius: BorderRadius.circular(12),
// // // //           ),
// // // //         ),
// // // //       );
// // // //   }

// // // //   bool isBookedSlot(String day, String time) {
// // // //     final status = slotStatuses[slotKey(day, time)] ?? "green";
// // // //     return status == "red" || status == "yellow";
// // // //   }

// // // //   bool isAvailableSlot(String day, String time) {
// // // //     return !isBookedSlot(day, time);
// // // //   }

// // // //   // ============================================================
// // // //   // COUNTS
// // // //   // ============================================================

// // // //   int get selectedCount => selectedSlots.length;

// // // //   int get freeCount {
// // // //     return slotStatuses.values.where((s) => s == "green").length;
// // // //   }

// // // //   int get bookedCount {
// // // //     return slotStatuses.values
// // // //         .where((s) => s == "red" || s == "yellow")
// // // //         .length;
// // // //   }

// // // //   // ============================================================
// // // //   // DAY / TIME SELECTION
// // // //   // ============================================================

// // // //   bool isDaySelected(String day) {
// // // //     final availableTimes = times.where(
// // // //       (time) => isAvailableSlot(day, time),
// // // //     );

// // // //     if (availableTimes.isEmpty) return false;

// // // //     return availableTimes.every(
// // // //       (time) => selectedSlots.contains(slotKey(day, time)),
// // // //     );
// // // //   }

// // // //   bool isTimeSelected(String time) {
// // // //     final availableDays = days.where(
// // // //       (day) => isAvailableSlot(day, time),
// // // //     );

// // // //     if (availableDays.isEmpty) return false;

// // // //     return availableDays.every(
// // // //       (day) => selectedSlots.contains(slotKey(day, time)),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // INITIALIZE
// // // //   // ============================================================

// // // //   @override
// // // //   void initState() {
// // // //     super.initState();
// // // //     initializeStudentHome();
// // // //   }

// // // //   Future<void> initializeStudentHome() async {
// // // //     final blocked = await checkAccountBlockStatus();

// // // //     if (!mounted) return;

// // // //     if (blocked) {
// // // //       setState(() {
// // // //         loading = false;
// // // //         slotStatuses.clear();
// // // //         selectedSlots.clear();
// // // //       });
// // // //       return;
// // // //     }

// // // //     await fetchSchedule();
// // // //   }

// // // //   // ============================================================
// // // //   // FETCH STUDENT SCHEDULE
// // // //   // ============================================================

// // // //   Future<void> fetchSchedule({bool silent = false}) async {
// // // //     if (!mounted) return;

// // // //     // Keep dashboard visible, but don't call restricted API.
// // // //     if (isBlocked) {
// // // //       if (mounted && !silent) {
// // // //         setState(() => loading = false);
// // // //       }
// // // //       return;
// // // //     }

// // // //     if (!silent) {
// // // //       setState(() {
// // // //         loading = true;
// // // //       });
// // // //     }

// // // //     try {
// // // //       final response = await ApiClient.get(
// // // //         "/api/Student/get-student-schedules",
// // // //       );

// // // //       if (response.statusCode == 403) {
// // // //         await handleBlockedResponse(response.statusCode);

// // // //         if (mounted) {
// // // //           setState(() => loading = false);
// // // //         }
// // // //         return;
// // // //       }

// // // //       if (response.statusCode == 200) {
// // // //         final data = jsonDecode(utf8.decode(response.bodyBytes));

// // // //         final Map<String, String> loadedStatuses = {};
// // // //         final Set<String> loadedSelected = {};

// // // //         bool loadedSpecific = false;
// // // //         DateTime? loadedStart;
// // // //         DateTime? loadedEnd;

// // // //         if (data is List) {
// // // //           for (var item in data) {
// // // //             if (item is! Map) continue;

// // // //             final day = normalizeDay(item["day"]?.toString() ?? "");
// // // //             final time = normalizeTime(item["time"]?.toString() ?? "");

// // // //             if (day.isEmpty || time.isEmpty) continue;

// // // //             final key = slotKey(day, time);

// // // //             String status =
// // // //                 item["slot_status"]?.toString().toLowerCase() ?? "green";

// // // //             if (!["green", "red", "yellow"].contains(status)) {
// // // //               status = "green";
// // // //             }

// // // //             loadedStatuses[key] = status;

// // // //             if (status == "green") {
// // // //               loadedSelected.add(key);
// // // //             }

// // // //             final type = item["type"]?.toString().toLowerCase() ?? "";

// // // //             if (type.contains("specific")) {
// // // //               loadedSpecific = true;
// // // //             }

// // // //             if (item["startDate"] != null) {
// // // //               loadedStart = DateTime.tryParse(
// // // //                 item["startDate"].toString(),
// // // //               );
// // // //             }

// // // //             if (item["endDate"] != null) {
// // // //               loadedEnd = DateTime.tryParse(
// // // //                 item["endDate"].toString(),
// // // //               );
// // // //             }
// // // //           }
// // // //         }

// // // //         if (!mounted) return;

// // // //         setState(() {
// // // //           slotStatuses
// // // //             ..clear()
// // // //             ..addAll(loadedStatuses);

// // // //           selectedSlots
// // // //             ..clear()
// // // //             ..addAll(loadedSelected);

// // // //           isSpecificTime = loadedSpecific;
// // // //           startDate = loadedStart;
// // // //           endDate = loadedEnd;
// // // //           loading = false;
// // // //         });
// // // //       } else {
// // // //         showMessage(
// // // //           "Unable to load schedule (${response.statusCode})",
// // // //           error: true,
// // // //         );
// // // //       }
// // // //     } catch (e) {
// // // //       showMessage("Error: $e", error: true);
// // // //     } finally {
// // // //       if (mounted && !silent) {
// // // //         setState(() {
// // // //           loading = false;
// // // //         });
// // // //       }
// // // //     }
// // // //   }

// // // //   // ============================================================
// // // //   // SAVE STUDENT SCHEDULE
// // // //   // ============================================================

// // // //   Future<void> saveSchedule() async {
// // // //     if (!await ensureStudentNotBlocked()) return;

// // // //     if (saving) return;

// // // //     if (selectedSlots.isEmpty) {
// // // //       showMessage("Please select available schedule slots");
// // // //       return;
// // // //     }

// // // //     if (isSpecificTime) {
// // // //       if (startDate == null || endDate == null) {
// // // //         showMessage("Please select start and end date");
// // // //         return;
// // // //       }

// // // //       if (endDate!.isBefore(startDate!)) {
// // // //         showMessage("End date cannot be before start date");
// // // //         return;
// // // //       }
// // // //     }

// // // //     setState(() {
// // // //       saving = true;
// // // //     });

// // // //     try {
// // // //       final List<Map<String, dynamic>> slots = [];

// // // //       for (final key in selectedSlots) {
// // // //         final index = key.indexOf("_");

// // // //         if (index == -1) continue;

// // // //         slots.add({
// // // //           "day": key.substring(0, index),
// // // //           "time": originalTimeLabel(key.substring(index + 1)),
// // // //         });
// // // //       }

// // // //       final Map<String, dynamic> body = {
// // // //         "availabilityType": isSpecificTime ? "specific" : "full",
// // // //         "startDate": isSpecificTime && startDate != null
// // // //             ? apiDate(startDate!)
// // // //             : null,
// // // //         "endDate": isSpecificTime && endDate != null
// // // //             ? apiDate(endDate!)
// // // //             : null,
// // // //         "slots": slots,
// // // //       };

// // // //       final response = await ApiClient.post(
// // // //         "/api/Student/save-student-schedule",
// // // //         body,
// // // //       );

// // // //       if (response.statusCode == 403) {
// // // //         await handleBlockedResponse(response.statusCode);
// // // //         return;
// // // //       }

// // // //       if (response.statusCode == 200) {
// // // //         showMessage("Schedule saved successfully");
// // // //         await fetchSchedule(silent: true);
// // // //       } else {
// // // //         String errorMessage = "Save failed";

// // // //         try {
// // // //           final data = jsonDecode(utf8.decode(response.bodyBytes));

// // // //           if (data is Map) {
// // // //             errorMessage = data["error"]?.toString() ??
// // // //                 data["message"]?.toString() ??
// // // //                 "Save failed";
// // // //           }
// // // //         } catch (_) {
// // // //           if (response.body.isNotEmpty) {
// // // //             errorMessage = response.body;
// // // //           }
// // // //         }

// // // //         showMessage(errorMessage, error: true);
// // // //       }
// // // //     } catch (e) {
// // // //       showMessage("Error: $e", error: true);
// // // //     } finally {
// // // //       if (mounted) {
// // // //         setState(() {
// // // //           saving = false;
// // // //         });
// // // //       }
// // // //     }
// // // //   }

// // // //   // ============================================================
// // // //   // DATE PICKER
// // // //   // ============================================================

// // // //   Future<void> pickDate(bool isStart) async {
// // // //     if (!await ensureStudentNotBlocked()) return;
// // // //     if (saving) return;

// // // //     final now = DateTime.now();
// // // //     final today = DateTime(now.year, now.month, now.day);

// // // //     DateTime first = isStart ? today : (startDate ?? today);
// // // //     final DateTime initial = (isStart ? startDate : endDate) ?? first;

// // // //     if (initial.isBefore(first)) {
// // // //       first = initial;
// // // //     }

// // // //     final picked = await showDatePicker(
// // // //       context: context,
// // // //       initialDate: initial,
// // // //       firstDate: first,
// // // //       lastDate: DateTime(2035),
// // // //       builder: (context, child) {
// // // //         return Theme(
// // // //           data: Theme.of(context).copyWith(
// // // //             colorScheme: const ColorScheme.light(
// // // //               primary: _teal,
// // // //               onPrimary: Colors.white,
// // // //               surface: Colors.white,
// // // //               onSurface: _ink,
// // // //             ),
// // // //           ),
// // // //           child: child!,
// // // //         );
// // // //       },
// // // //     );

// // // //     if (picked == null || !mounted) return;

// // // //     setState(() {
// // // //       if (isStart) {
// // // //         startDate = picked;

// // // //         if (endDate != null && endDate!.isBefore(picked)) {
// // // //           endDate = null;
// // // //         }
// // // //       } else {
// // // //         endDate = picked;
// // // //       }
// // // //     });
// // // //   }

// // // //   // ============================================================
// // // //   // SELECTION ACTIONS
// // // //   // ============================================================

// // // //   Future<void> selectSlot(String day, String time) async {
// // // //     if (!await ensureStudentNotBlocked()) return;
// // // //     if (saving) return;

// // // //     if (!isAvailableSlot(day, time)) return;

// // // //     final key = slotKey(day, time);

// // // //     setState(() {
// // // //       if (selectedSlots.contains(key)) {
// // // //         selectedSlots.remove(key);
// // // //       } else {
// // // //         selectedSlots.add(key);
// // // //       }
// // // //     });
// // // //   }

// // // //   Future<void> selectDay(String day) async {
// // // //     if (!await ensureStudentNotBlocked()) return;
// // // //     if (saving) return;

// // // //     final availableTimes = times
// // // //         .where((time) => isAvailableSlot(day, time))
// // // //         .toList();

// // // //     if (availableTimes.isEmpty) return;

// // // //     final allSelected = availableTimes.every(
// // // //       (time) => selectedSlots.contains(slotKey(day, time)),
// // // //     );

// // // //     setState(() {
// // // //       for (final time in availableTimes) {
// // // //         final key = slotKey(day, time);

// // // //         if (allSelected) {
// // // //           selectedSlots.remove(key);
// // // //         } else {
// // // //           selectedSlots.add(key);
// // // //         }
// // // //       }
// // // //     });
// // // //   }

// // // //   Future<void> selectTime(String time) async {
// // // //     if (!await ensureStudentNotBlocked()) return;
// // // //     if (saving) return;

// // // //     final availableDays = days
// // // //         .where((day) => isAvailableSlot(day, time))
// // // //         .toList();

// // // //     if (availableDays.isEmpty) return;

// // // //     final allSelected = availableDays.every(
// // // //       (day) => selectedSlots.contains(slotKey(day, time)),
// // // //     );

// // // //     setState(() {
// // // //       for (final day in availableDays) {
// // // //         final key = slotKey(day, time);

// // // //         if (allSelected) {
// // // //           selectedSlots.remove(key);
// // // //         } else {
// // // //           selectedSlots.add(key);
// // // //         }
// // // //       }
// // // //     });
// // // //   }

// // // //   Future<void> clearAllSlots() async {
// // // //     if (!await ensureStudentNotBlocked()) return;
// // // //     if (saving) return;

// // // //     setState(() {
// // // //       selectedSlots.clear();
// // // //       startDate = null;
// // // //       endDate = null;
// // // //     });
// // // //   }

// // // //   Future<void> changeAvailabilityType(bool value) async {
// // // //     if (!await ensureStudentNotBlocked()) return;
// // // //     if (saving) return;

// // // //     setState(() {
// // // //       isSpecificTime = value;
// // // //     });
// // // //   }

// // // //   // ============================================================
// // // //   // NAVIGATION
// // // //   // ============================================================

// // // //   Future<void> openPage(int index, Widget page) async {
// // // //     if (!await ensureStudentNotBlocked()) return;

// // // //     if (!mounted) return;

// // // //     setState(() {
// // // //       selectedIndex = index;
// // // //     });

// // // //     await Navigator.push(
// // // //       context,
// // // //       MaterialPageRoute(builder: (context) => page),
// // // //     );

// // // //     if (mounted) {
// // // //       setState(() {
// // // //         selectedIndex = 0;
// // // //       });
// // // //     }
// // // //   }

// // // //   Future<void> onTapBottom(int index) async {
// // // //     if (index == 0) return;

// // // //     if (!await ensureStudentNotBlocked()) return;

// // // //     if (index == 1) {
// // // //       await openPage(1, const StudentAddCourses());
// // // //     } else if (index == 2) {
// // // //       await openPage(2, const StudentCourses());
// // // //     } else if (index == 3) {
// // // //       await openPage(3, const StudentAllClasses());
// // // //     }
// // // //   }

// // // //   Future<void> openAddFriend() async {
// // // //     if (!await ensureStudentNotBlocked()) return;

// // // //     if (!mounted) return;

// // // //     Navigator.push(
// // // //       context,
// // // //       MaterialPageRoute(
// // // //         builder: (context) => const StudentAddFriend(),
// // // //       ),
// // // //     );
// // // //   }

// // // //   Future<void> openNotifications() async {
// // // //     if (!await ensureStudentNotBlocked()) return;

// // // //     if (!mounted) return;

// // // //     Navigator.push(
// // // //       context,
// // // //       MaterialPageRoute(
// // // //         builder: (context) => const StudentNotfications(),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: SUMMARY CARD
// // // //   // ============================================================

// // // //   Widget buildSummaryCard() {
// // // //     return ClipRRect(
// // // //       borderRadius: BorderRadius.circular(22),
// // // //       child: Container(
// // // //         width: double.infinity,
// // // //         decoration: const BoxDecoration(
// // // //           gradient: LinearGradient(
// // // //             colors: [_teal, _tealLight],
// // // //             begin: Alignment.topLeft,
// // // //             end: Alignment.bottomRight,
// // // //           ),
// // // //         ),
// // // //         child: Stack(
// // // //           children: [
// // // //             Positioned(
// // // //               right: -30,
// // // //               top: -30,
// // // //               child: Container(
// // // //                 height: 110,
// // // //                 width: 110,
// // // //                 decoration: const BoxDecoration(
// // // //                   shape: BoxShape.circle,
// // // //                   color: Color(0x14FFFFFF),
// // // //                 ),
// // // //               ),
// // // //             ),
// // // //             Positioned(
// // // //               right: 40,
// // // //               bottom: -40,
// // // //               child: Container(
// // // //                 height: 90,
// // // //                 width: 90,
// // // //                 decoration: const BoxDecoration(
// // // //                   shape: BoxShape.circle,
// // // //                   color: Color(0x0FFFFFFF),
// // // //                 ),
// // // //               ),
// // // //             ),
// // // //             Padding(
// // // //               padding: const EdgeInsets.all(18),
// // // //               child: Column(
// // // //                 crossAxisAlignment: CrossAxisAlignment.start,
// // // //                 children: [
// // // //                   Row(
// // // //                     children: [
// // // //                       Expanded(
// // // //                         child: Column(
// // // //                           crossAxisAlignment: CrossAxisAlignment.start,
// // // //                           children: const [
// // // //                             Text(
// // // //                               "MY AVAILABILITY",
// // // //                               style: TextStyle(
// // // //                                 color: Color(0xB3FFFFFF),
// // // //                                 fontSize: 10.5,
// // // //                                 fontWeight: FontWeight.w700,
// // // //                                 letterSpacing: 1.2,
// // // //                               ),
// // // //                             ),
// // // //                             SizedBox(height: 4),
// // // //                             Text(
// // // //                               "Manage your schedule",
// // // //                               style: TextStyle(
// // // //                                 color: Colors.white,
// // // //                                 fontSize: 21,
// // // //                                 fontWeight: FontWeight.w800,
// // // //                                 letterSpacing: -0.3,
// // // //                               ),
// // // //                             ),
// // // //                           ],
// // // //                         ),
// // // //                       ),
// // // //                       Container(
// // // //                         padding: const EdgeInsets.symmetric(
// // // //                           horizontal: 10,
// // // //                           vertical: 6,
// // // //                         ),
// // // //                         decoration: BoxDecoration(
// // // //                           color: const Color(0x2EFFFFFF),
// // // //                           borderRadius: BorderRadius.circular(20),
// // // //                         ),
// // // //                         child: Row(
// // // //                           mainAxisSize: MainAxisSize.min,
// // // //                           children: [
// // // //                             Icon(
// // // //                               isSpecificTime
// // // //                                   ? Icons.date_range_rounded
// // // //                                   : Icons.all_inclusive_rounded,
// // // //                               color: Colors.white,
// // // //                               size: 14,
// // // //                             ),
// // // //                             const SizedBox(width: 5),
// // // //                             Text(
// // // //                               isSpecificTime ? "Specific" : "Full Time",
// // // //                               style: const TextStyle(
// // // //                                 color: Colors.white,
// // // //                                 fontSize: 11,
// // // //                                 fontWeight: FontWeight.w700,
// // // //                               ),
// // // //                             ),
// // // //                           ],
// // // //                         ),
// // // //                       ),
// // // //                     ],
// // // //                   ),
// // // //                   const SizedBox(height: 6),
// // // //                   const Text(
// // // //                     "Choose the time slots you are free to learn.",
// // // //                     style: TextStyle(
// // // //                       color: Color(0xCCFFFFFF),
// // // //                       fontSize: 12.5,
// // // //                     ),
// // // //                   ),
// // // //                   const SizedBox(height: 16),
// // // //                   Container(
// // // //                     padding: const EdgeInsets.symmetric(vertical: 12),
// // // //                     decoration: BoxDecoration(
// // // //                       color: const Color(0x26FFFFFF),
// // // //                       borderRadius: BorderRadius.circular(14),
// // // //                     ),
// // // //                     child: Row(
// // // //                       children: [
// // // //                         buildStat(selectedCount, "Selected"),
// // // //                         buildStatDivider(),
// // // //                         buildStat(freeCount, "Free"),
// // // //                         buildStatDivider(),
// // // //                         buildStat(bookedCount, "Booked"),
// // // //                       ],
// // // //                     ),
// // // //                   ),
// // // //                 ],
// // // //               ),
// // // //             ),
// // // //           ],
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget buildStat(int value, String label) {
// // // //     return Expanded(
// // // //       child: Column(
// // // //         children: [
// // // //           Text(
// // // //             "$value",
// // // //             style: const TextStyle(
// // // //               color: Colors.white,
// // // //               fontSize: 20,
// // // //               fontWeight: FontWeight.w800,
// // // //             ),
// // // //           ),
// // // //           const SizedBox(height: 2),
// // // //           Text(
// // // //             label,
// // // //             style: const TextStyle(
// // // //               color: Color(0xB3FFFFFF),
// // // //               fontSize: 11,
// // // //               fontWeight: FontWeight.w600,
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget buildStatDivider() {
// // // //     return Container(
// // // //       width: 1,
// // // //       height: 28,
// // // //       color: const Color(0x33FFFFFF),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: SECTION TITLE
// // // //   // ============================================================

// // // //   Widget buildSectionTitle(String title, String subtitle) {
// // // //     return Column(
// // // //       crossAxisAlignment: CrossAxisAlignment.start,
// // // //       children: [
// // // //         Text(
// // // //           title,
// // // //           style: const TextStyle(
// // // //             fontSize: 15.5,
// // // //             fontWeight: FontWeight.w800,
// // // //             color: _ink,
// // // //           ),
// // // //         ),
// // // //         const SizedBox(height: 3),
// // // //         Text(
// // // //           subtitle,
// // // //           style: const TextStyle(
// // // //             fontSize: 12,
// // // //             color: _muted,
// // // //           ),
// // // //         ),
// // // //       ],
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: AVAILABILITY TYPE
// // // //   // ============================================================

// // // //   Widget buildTypeSelector() {
// // // //     return Container(
// // // //       padding: const EdgeInsets.all(5),
// // // //       decoration: BoxDecoration(
// // // //         color: const Color(0xFFE6EEEC),
// // // //         borderRadius: BorderRadius.circular(16),
// // // //       ),
// // // //       child: Row(
// // // //         children: [
// // // //           typeOption("Specific Time", Icons.date_range_rounded, true),
// // // //           typeOption("Full Time", Icons.all_inclusive_rounded, false),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget typeOption(String label, IconData icon, bool value) {
// // // //     final bool selected = isSpecificTime == value;

// // // //     return Expanded(
// // // //       child: GestureDetector(
// // // //         behavior: HitTestBehavior.opaque,
// // // //         onTap: saving ? null : () => changeAvailabilityType(value),
// // // //         child: AnimatedContainer(
// // // //           duration: const Duration(milliseconds: 200),
// // // //           padding: const EdgeInsets.symmetric(vertical: 13),
// // // //           decoration: BoxDecoration(
// // // //             color: selected ? Colors.white : Colors.transparent,
// // // //             borderRadius: BorderRadius.circular(12),
// // // //             boxShadow: selected
// // // //                 ? const [
// // // //                     BoxShadow(
// // // //                       color: Color(0x14000000),
// // // //                       blurRadius: 8,
// // // //                       offset: Offset(0, 2),
// // // //                     ),
// // // //                   ]
// // // //                 : const [],
// // // //           ),
// // // //           child: Row(
// // // //             mainAxisAlignment: MainAxisAlignment.center,
// // // //             children: [
// // // //               Icon(
// // // //                 icon,
// // // //                 size: 18,
// // // //                 color: selected ? _teal : _muted,
// // // //               ),
// // // //               const SizedBox(width: 7),
// // // //               Flexible(
// // // //                 child: Text(
// // // //                   label,
// // // //                   maxLines: 1,
// // // //                   overflow: TextOverflow.ellipsis,
// // // //                   style: TextStyle(
// // // //                     fontSize: 13,
// // // //                     fontWeight: FontWeight.w800,
// // // //                     color: selected ? _teal : _muted,
// // // //                   ),
// // // //                 ),
// // // //               ),
// // // //             ],
// // // //           ),
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: DATE RANGE
// // // //   // ============================================================

// // // //   Widget buildDateRange() {
// // // //     int? totalDays;

// // // //     if (startDate != null && endDate != null) {
// // // //       totalDays = endDate!.difference(startDate!).inDays + 1;
// // // //     }

// // // //     return Container(
// // // //       width: double.infinity,
// // // //       padding: const EdgeInsets.all(14),
// // // //       decoration: BoxDecoration(
// // // //         color: Colors.white,
// // // //         borderRadius: BorderRadius.circular(18),
// // // //         border: Border.all(color: _line),
// // // //       ),
// // // //       child: Column(
// // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // //         children: [
// // // //           Row(
// // // //             children: [
// // // //               Expanded(
// // // //                 child: buildSectionTitle(
// // // //                   "Date range",
// // // //                   "Set the period for this availability.",
// // // //                 ),
// // // //               ),
// // // //               if (totalDays != null)
// // // //                 Container(
// // // //                   padding: const EdgeInsets.symmetric(
// // // //                     horizontal: 10,
// // // //                     vertical: 5,
// // // //                   ),
// // // //                   decoration: BoxDecoration(
// // // //                     color: _tealSoft,
// // // //                     borderRadius: BorderRadius.circular(20),
// // // //                   ),
// // // //                   child: Text(
// // // //                     totalDays == 1 ? "1 day" : "$totalDays days",
// // // //                     style: const TextStyle(
// // // //                       fontSize: 11.5,
// // // //                       fontWeight: FontWeight.w800,
// // // //                       color: _teal,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //             ],
// // // //           ),
// // // //           const SizedBox(height: 12),
// // // //           Row(
// // // //             children: [
// // // //               dateTile("START DATE", startDate, true),
// // // //               const Padding(
// // // //                 padding: EdgeInsets.symmetric(horizontal: 8),
// // // //                 child: Icon(
// // // //                   Icons.arrow_forward_rounded,
// // // //                   size: 18,
// // // //                   color: _muted,
// // // //                 ),
// // // //               ),
// // // //               dateTile("END DATE", endDate, false),
// // // //             ],
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget dateTile(String label, DateTime? date, bool isStart) {
// // // //     final bool hasDate = date != null;

// // // //     return Expanded(
// // // //       child: InkWell(
// // // //         borderRadius: BorderRadius.circular(14),
// // // //         onTap: () => pickDate(isStart),
// // // //         child: Container(
// // // //           padding: const EdgeInsets.symmetric(
// // // //             horizontal: 12,
// // // //             vertical: 12,
// // // //           ),
// // // //           decoration: BoxDecoration(
// // // //             color: hasDate ? _tealSoft : const Color(0xFFF8FAF9),
// // // //             borderRadius: BorderRadius.circular(14),
// // // //             border: Border.all(
// // // //               color: hasDate ? _teal : _line,
// // // //               width: hasDate ? 1.2 : 1,
// // // //             ),
// // // //           ),
// // // //           child: Row(
// // // //             children: [
// // // //               Icon(
// // // //                 Icons.calendar_month_rounded,
// // // //                 size: 20,
// // // //                 color: hasDate ? _teal : _muted,
// // // //               ),
// // // //               const SizedBox(width: 9),
// // // //               Expanded(
// // // //                 child: Column(
// // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // //                   children: [
// // // //                     Text(
// // // //                       label,
// // // //                       style: const TextStyle(
// // // //                         fontSize: 9.5,
// // // //                         fontWeight: FontWeight.w700,
// // // //                         letterSpacing: 0.6,
// // // //                         color: _muted,
// // // //                       ),
// // // //                     ),
// // // //                     const SizedBox(height: 3),
// // // //                     Text(
// // // //                       hasDate ? showDate(date) : "Select date",
// // // //                       maxLines: 1,
// // // //                       overflow: TextOverflow.ellipsis,
// // // //                       style: TextStyle(
// // // //                         fontSize: 13,
// // // //                         fontWeight: FontWeight.w700,
// // // //                         color: hasDate ? _ink : _muted,
// // // //                       ),
// // // //                     ),
// // // //                   ],
// // // //                 ),
// // // //               ),
// // // //             ],
// // // //           ),
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: LEGEND
// // // //   // ============================================================

// // // //   Widget buildLegend(
// // // //     Color fill,
// // // //     Color border,
// // // //     String label, {
// // // //     bool check = false,
// // // //   }) {
// // // //     return Row(
// // // //       mainAxisSize: MainAxisSize.min,
// // // //       children: [
// // // //         Container(
// // // //           height: 16,
// // // //           width: 16,
// // // //           decoration: BoxDecoration(
// // // //             color: fill,
// // // //             borderRadius: BorderRadius.circular(5),
// // // //             border: Border.all(color: border, width: 1.2),
// // // //           ),
// // // //           child: check
// // // //               ? const Icon(Icons.check, color: Colors.white, size: 11)
// // // //               : null,
// // // //         ),
// // // //         const SizedBox(width: 6),
// // // //         Text(
// // // //           label,
// // // //           style: const TextStyle(
// // // //             fontSize: 11.5,
// // // //             fontWeight: FontWeight.w600,
// // // //             color: _ink,
// // // //           ),
// // // //         ),
// // // //       ],
// // // //     );
// // // //   }

// // // //   Widget buildLegendRow() {
// // // //     return Wrap(
// // // //       spacing: 16,
// // // //       runSpacing: 8,
// // // //       children: [
// // // //         buildLegend(_teal, _teal, "Selected", check: true),
// // // //         buildLegend(_freeFill, _freeBorder, "Available"),
// // // //         buildLegend(_classFill, _classBorder, "Class"),
// // // //         buildLegend(
// // // //           _rescheduleFill,
// // // //           _rescheduleBorder,
// // // //           "Re/Pre-schedule",
// // // //         ),
// // // //       ],
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: GRID PIECES
// // // //   // ============================================================

// // // //   Widget buildDayHeader(String day) {
// // // //     final bool daySelected = isDaySelected(day);

// // // //     return GestureDetector(
// // // //       behavior: HitTestBehavior.opaque,
// // // //       onTap: () => selectDay(day),
// // // //       child: Padding(
// // // //         padding: const EdgeInsets.fromLTRB(2.5, 0, 2.5, 6),
// // // //         child: AnimatedContainer(
// // // //           duration: const Duration(milliseconds: 150),
// // // //           padding: const EdgeInsets.symmetric(vertical: 9),
// // // //           decoration: BoxDecoration(
// // // //             color: daySelected ? _teal : _tealSoft,
// // // //             borderRadius: BorderRadius.circular(10),
// // // //           ),
// // // //           child: Center(
// // // //             child: FittedBox(
// // // //               fit: BoxFit.scaleDown,
// // // //               child: Row(
// // // //                 mainAxisSize: MainAxisSize.min,
// // // //                 children: [
// // // //                   Text(
// // // //                     day,
// // // //                     style: TextStyle(
// // // //                       fontSize: 11.5,
// // // //                       fontWeight: FontWeight.w800,
// // // //                       color: daySelected ? Colors.white : _teal,
// // // //                     ),
// // // //                   ),
// // // //                   if (daySelected) ...[
// // // //                     const SizedBox(width: 2),
// // // //                     const Icon(
// // // //                       Icons.check,
// // // //                       size: 10,
// // // //                       color: Colors.white,
// // // //                     ),
// // // //                   ],
// // // //                 ],
// // // //               ),
// // // //             ),
// // // //           ),
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget buildTimeCell(String time) {
// // // //     final bool timeSelected = isTimeSelected(time);

// // // //     final parts = time.split("-");
// // // //     final String start = parts.first.trim();
// // // //     final String end = parts.length > 1 ? parts[1].trim() : "";

// // // //     return GestureDetector(
// // // //       behavior: HitTestBehavior.opaque,
// // // //       onTap: () => selectTime(time),
// // // //       child: Padding(
// // // //         padding: const EdgeInsets.fromLTRB(0, 2.5, 4, 2.5),
// // // //         child: AnimatedContainer(
// // // //           duration: const Duration(milliseconds: 150),
// // // //           padding: const EdgeInsets.symmetric(vertical: 5),
// // // //           decoration: BoxDecoration(
// // // //             color: timeSelected ? _tealSoft : Colors.transparent,
// // // //             borderRadius: BorderRadius.circular(8),
// // // //           ),
// // // //           child: Column(
// // // //             mainAxisSize: MainAxisSize.min,
// // // //             children: [
// // // //               Text(
// // // //                 start,
// // // //                 style: TextStyle(
// // // //                   fontSize: 11,
// // // //                   fontWeight: FontWeight.w800,
// // // //                   color: timeSelected ? _teal : _ink,
// // // //                 ),
// // // //               ),
// // // //               Text(
// // // //                 end,
// // // //                 style: const TextStyle(
// // // //                   fontSize: 8.5,
// // // //                   fontWeight: FontWeight.w600,
// // // //                   color: _muted,
// // // //                 ),
// // // //               ),
// // // //             ],
// // // //           ),
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget buildSlot(String day, String time) {
// // // //     final key = slotKey(day, time);
// // // //     final String status = slotStatuses[key] ?? "green";
// // // //     final bool booked = status == "red" || status == "yellow";
// // // //     final bool selected = selectedSlots.contains(key);

// // // //     Color fill;
// // // //     Color border;
// // // //     Widget? icon;

// // // //     if (status == "red") {
// // // //       fill = _classFill;
// // // //       border = _classBorder;
// // // //       icon = const Icon(
// // // //         Icons.lock_outline,
// // // //         color: _classIcon,
// // // //         size: 14,
// // // //       );
// // // //     } else if (status == "yellow") {
// // // //       fill = _rescheduleFill;
// // // //       border = _rescheduleBorder;
// // // //       icon = const Icon(
// // // //         Icons.event_repeat,
// // // //         color: _rescheduleIcon,
// // // //         size: 14,
// // // //       );
// // // //     } else if (selected) {
// // // //       fill = _teal;
// // // //       border = _teal;
// // // //       icon = const Icon(
// // // //         Icons.check,
// // // //         color: Colors.white,
// // // //         size: 16,
// // // //       );
// // // //     } else {
// // // //       fill = _freeFill;
// // // //       border = _freeBorder;
// // // //       icon = null;
// // // //     }

// // // //     return Padding(
// // // //       padding: const EdgeInsets.all(2.5),
// // // //       child: GestureDetector(
// // // //         behavior: HitTestBehavior.opaque,
// // // //         onTap: booked ? null : () => selectSlot(day, time),
// // // //         child: AspectRatio(
// // // //           aspectRatio: 1,
// // // //           child: AnimatedContainer(
// // // //             duration: const Duration(milliseconds: 150),
// // // //             decoration: BoxDecoration(
// // // //               color: fill,
// // // //               borderRadius: BorderRadius.circular(9),
// // // //               border: Border.all(color: border, width: 1.2),
// // // //             ),
// // // //             child: icon == null ? null : Center(child: icon),
// // // //           ),
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }

// // // //   Widget buildScheduleCard() {
// // // //     return Container(
// // // //       padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
// // // //       decoration: BoxDecoration(
// // // //         color: Colors.white,
// // // //         borderRadius: BorderRadius.circular(20),
// // // //         border: Border.all(color: _line),
// // // //         boxShadow: const [
// // // //           BoxShadow(
// // // //             color: Color(0x0A000000),
// // // //             blurRadius: 12,
// // // //             offset: Offset(0, 4),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //       child: Column(
// // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // //         children: [
// // // //           Padding(
// // // //             padding: const EdgeInsets.symmetric(horizontal: 2),
// // // //             child: Row(
// // // //               children: [
// // // //                 const Text(
// // // //                   "Weekly schedule",
// // // //                   style: TextStyle(
// // // //                     fontSize: 15,
// // // //                     fontWeight: FontWeight.w800,
// // // //                     color: _ink,
// // // //                   ),
// // // //                 ),
// // // //                 const SizedBox(width: 8),
// // // //                 const Expanded(
// // // //                   child: Text(
// // // //                     "Tap a day or time to select all",
// // // //                     textAlign: TextAlign.right,
// // // //                     maxLines: 1,
// // // //                     overflow: TextOverflow.ellipsis,
// // // //                     style: TextStyle(
// // // //                       fontSize: 10.5,
// // // //                       color: _muted,
// // // //                     ),
// // // //                   ),
// // // //                 ),
// // // //               ],
// // // //             ),
// // // //           ),
// // // //           const SizedBox(height: 12),
// // // //           Table(
// // // //             defaultVerticalAlignment: TableCellVerticalAlignment.middle,
// // // //             columnWidths: const {
// // // //               0: FixedColumnWidth(46),
// // // //               1: FlexColumnWidth(),
// // // //               2: FlexColumnWidth(),
// // // //               3: FlexColumnWidth(),
// // // //               4: FlexColumnWidth(),
// // // //               5: FlexColumnWidth(),
// // // //               6: FlexColumnWidth(),
// // // //               7: FlexColumnWidth(),
// // // //             },
// // // //             children: [
// // // //               TableRow(
// // // //                 children: [
// // // //                   const SizedBox(),
// // // //                   ...days.map(buildDayHeader),
// // // //                 ],
// // // //               ),
// // // //               ...times.map((time) {
// // // //                 return TableRow(
// // // //                   children: [
// // // //                     buildTimeCell(time),
// // // //                     ...days.map((day) => buildSlot(day, time)),
// // // //                   ],
// // // //                 );
// // // //               }),
// // // //             ],
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // UI: BOTTOM ACTION BAR
// // // //   // ============================================================

// // // //   Widget buildActionBar() {
// // // //     return Container(
// // // //       padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
// // // //       decoration: const BoxDecoration(
// // // //         color: Colors.white,
// // // //         border: Border(top: BorderSide(color: _line)),
// // // //       ),
// // // //       child: Row(
// // // //         children: [
// // // //           Expanded(
// // // //             child: OutlinedButton(
// // // //               style: OutlinedButton.styleFrom(
// // // //                 foregroundColor: _ink,
// // // //                 side: const BorderSide(color: Color(0xFFCFDAD7)),
// // // //                 padding: const EdgeInsets.symmetric(vertical: 15),
// // // //                 shape: RoundedRectangleBorder(
// // // //                   borderRadius: BorderRadius.circular(14),
// // // //                 ),
// // // //               ),
// // // //               onPressed: saving ? null : clearAllSlots,
// // // //               child: const Text(
// // // //                 "Clear all",
// // // //                 style: TextStyle(
// // // //                   fontSize: 15,
// // // //                   fontWeight: FontWeight.w700,
// // // //                 ),
// // // //               ),
// // // //             ),
// // // //           ),
// // // //           const SizedBox(width: 12),
// // // //           Expanded(
// // // //             flex: 2,
// // // //             child: ElevatedButton(
// // // //               style: ElevatedButton.styleFrom(
// // // //                 backgroundColor: _teal,
// // // //                 disabledBackgroundColor: _teal.withAlpha(150),
// // // //                 elevation: 0,
// // // //                 padding: const EdgeInsets.symmetric(vertical: 15),
// // // //                 shape: RoundedRectangleBorder(
// // // //                   borderRadius: BorderRadius.circular(14),
// // // //                 ),
// // // //               ),
// // // //               onPressed: saving ? null : saveSchedule,
// // // //               child: saving
// // // //                   ? const SizedBox(
// // // //                       height: 20,
// // // //                       width: 20,
// // // //                       child: CircularProgressIndicator(
// // // //                         color: Colors.white,
// // // //                         strokeWidth: 2.2,
// // // //                       ),
// // // //                     )
// // // //                   : const Row(
// // // //                       mainAxisAlignment: MainAxisAlignment.center,
// // // //                       children: [
// // // //                         Icon(
// // // //                           Icons.check_circle_outline,
// // // //                           color: Colors.white,
// // // //                           size: 20,
// // // //                         ),
// // // //                         SizedBox(width: 8),
// // // //                         Text(
// // // //                           "Save schedule",
// // // //                           style: TextStyle(
// // // //                             color: Colors.white,
// // // //                             fontSize: 15,
// // // //                             fontWeight: FontWeight.w800,
// // // //                           ),
// // // //                         ),
// // // //                       ],
// // // //                     ),
// // // //             ),
// // // //           ),
// // // //         ],
// // // //       ),
// // // //     );
// // // //   }

// // // //   // ============================================================
// // // //   // BUILD
// // // //   // ============================================================

// // // //   @override
// // // //   Widget build(BuildContext context) {
// // // //     return Scaffold(
// // // //       key: scaffoldKey,
// // // //       backgroundColor: _bg,

// // // //       appBar: AppBar(
// // // //         backgroundColor: Colors.white,
// // // //         surfaceTintColor: Colors.transparent,
// // // //         elevation: 0,
// // // //         scrolledUnderElevation: 0,
// // // //         leading: IconButton(
// // // //           icon: const Icon(Icons.menu_rounded, color: _ink),
// // // //           onPressed: () {
// // // //             scaffoldKey.currentState?.openDrawer();
// // // //           },
// // // //         ),
// // // //         centerTitle: true,
// // // //         title: Row(
// // // //           mainAxisSize: MainAxisSize.min,
// // // //           children: [
// // // //             Image.asset(
// // // //               "assets/images/logo.png",
// // // //               height: 30,
// // // //               errorBuilder: (context, error, stackTrace) {
// // // //                 return const Icon(
// // // //                   Icons.school_rounded,
// // // //                   color: _teal,
// // // //                   size: 28,
// // // //                 );
// // // //               },
// // // //             ),
// // // //             const SizedBox(width: 8),
// // // //             const Text(
// // // //               "House of Tutor",
// // // //               style: TextStyle(
// // // //                 color: _ink,
// // // //                 fontSize: 17,
// // // //                 fontWeight: FontWeight.w800,
// // // //               ),
// // // //             ),
// // // //           ],
// // // //         ),
// // // //         actions: [
// // // //           IconButton(
// // // //             tooltip: "Add friend",
// // // //             icon: const Icon(
// // // //               Icons.person_add_alt_1_outlined,
// // // //               color: _ink,
// // // //             ),
// // // //             onPressed: openAddFriend,
// // // //           ),
// // // //           IconButton(
// // // //             tooltip: "Notifications",
// // // //             icon: const Icon(
// // // //               Icons.notifications_none_rounded,
// // // //               color: _ink,
// // // //             ),
// // // //             onPressed: openNotifications,
// // // //           ),
// // // //           const SizedBox(width: 4),
// // // //         ],
// // // //         bottom: const PreferredSize(
// // // //           preferredSize: Size.fromHeight(1),
// // // //           child: Divider(
// // // //             height: 1,
// // // //             thickness: 1,
// // // //             color: _line,
// // // //           ),
// // // //         ),
// // // //       ),

// // // //       // Drawer remains accessible so the student can open
// // // //       // Edit Profile and submit an unblock request.
// // // //       drawer: const StudentDrawer(),

// // // //       body: loading
// // // //           ? const Center(
// // // //               child: CircularProgressIndicator(color: _teal),
// // // //             )
// // // //           : SafeArea(
// // // //               child: Column(
// // // //                 children: [
// // // //                   Expanded(
// // // //                     child: RefreshIndicator(
// // // //                       color: _teal,
// // // //                       onRefresh: () async {
// // // //                         final blocked = await checkAccountBlockStatus();

// // // //                         if (!blocked) {
// // // //                           await fetchSchedule(silent: true);
// // // //                         }
// // // //                       },
// // // //                       child: SingleChildScrollView(
// // // //                         physics: const AlwaysScrollableScrollPhysics(),
// // // //                         padding: const EdgeInsets.fromLTRB(
// // // //                           16, 16, 16, 20,
// // // //                         ),
// // // //                         child: Column(
// // // //                           crossAxisAlignment: CrossAxisAlignment.start,
// // // //                           children: [
// // // //                             buildSummaryCard(),

// // // //                             const SizedBox(height: 22),

// // // //                             buildSectionTitle(
// // // //                               "Availability type",
// // // //                               "Select your preferred learning schedule.",
// // // //                             ),

// // // //                             const SizedBox(height: 12),

// // // //                             buildTypeSelector(),

// // // //                             AnimatedSize(
// // // //                               duration: const Duration(milliseconds: 220),
// // // //                               curve: Curves.easeOut,
// // // //                               alignment: Alignment.topCenter,
// // // //                               child: isSpecificTime
// // // //                                   ? Padding(
// // // //                                       padding: const EdgeInsets.only(top: 16),
// // // //                                       child: buildDateRange(),
// // // //                                     )
// // // //                                   : const SizedBox(
// // // //                                       width: double.infinity,
// // // //                                     ),
// // // //                             ),

// // // //                             const SizedBox(height: 22),

// // // //                             buildLegendRow(),

// // // //                             const SizedBox(height: 14),

// // // //                             buildScheduleCard(),
// // // //                           ],
// // // //                         ),
// // // //                       ),
// // // //                     ),
// // // //                   ),

// // // //                   buildActionBar(),
// // // //                 ],
// // // //               ),
// // // //             ),

// // // //       bottomNavigationBar: Container(
// // // //         decoration: const BoxDecoration(
// // // //           border: Border(top: BorderSide(color: _line)),
// // // //         ),
// // // //         child: BottomNavigationBar(
// // // //           currentIndex: selectedIndex,
// // // //           type: BottomNavigationBarType.fixed,
// // // //           backgroundColor: Colors.white,
// // // //           elevation: 0,
// // // //           selectedItemColor: _teal,
// // // //           unselectedItemColor: const Color(0xFF93A5A1),
// // // //           selectedLabelStyle: const TextStyle(
// // // //             fontSize: 11.5,
// // // //             fontWeight: FontWeight.w800,
// // // //           ),
// // // //           unselectedLabelStyle: const TextStyle(
// // // //             fontSize: 11.5,
// // // //             fontWeight: FontWeight.w600,
// // // //           ),
// // // //           onTap: onTapBottom,
// // // //           items: const [
// // // //             BottomNavigationBarItem(
// // // //               icon: Icon(Icons.calendar_today_outlined),
// // // //               activeIcon: Icon(Icons.calendar_today),
// // // //               label: "Schedule",
// // // //             ),
// // // //             BottomNavigationBarItem(
// // // //               icon: Icon(Icons.add_box_outlined),
// // // //               activeIcon: Icon(Icons.add_box),
// // // //               label: "Add courses",
// // // //             ),
// // // //             BottomNavigationBarItem(
// // // //               icon: Icon(Icons.menu_book_outlined),
// // // //               activeIcon: Icon(Icons.menu_book),
// // // //               label: "My courses",
// // // //             ),
// // // //             BottomNavigationBarItem(
// // // //               icon: Icon(Icons.class_outlined),
// // // //               activeIcon: Icon(Icons.class_),
// // // //               label: "Classes",
// // // //             ),
// // // //           ],
// // // //         ),
// // // //       ),
// // // //     );
// // // //   }
// // // // }































// // // // // import 'dart:convert';

// // // // // import 'package:flutter/material.dart';
// // // // // import 'package:house_of_tutor/StudentAddCourses.dart';
// // // // // import 'package:house_of_tutor/StudentAddFriend.dart';
// // // // // import 'package:house_of_tutor/StudentAllClasses.dart';
// // // // // import 'package:house_of_tutor/StudentCourses.dart';
// // // // // import 'package:house_of_tutor/StudentDrawer.dart';
// // // // // import 'package:house_of_tutor/StudentNotfications.dart';
// // // // // import 'package:house_of_tutor/services/api_client.dart';

// // // // // class StudentHome extends StatefulWidget {
// // // // //   const StudentHome({super.key});

// // // // //   @override
// // // // //   State<StudentHome> createState() => _StudentHomeState();
// // // // // }

// // // // // class _StudentHomeState extends State<StudentHome> {
// // // // //   // ============================================================
// // // // //   // THEME COLORS
// // // // //   // ============================================================

// // // // //   static const Color _teal = Color(0xFF0F766E);
// // // // //   static const Color _tealLight = Color(0xFF14998E);
// // // // //   static const Color _tealSoft = Color(0xFFE6F4F1);
// // // // //   static const Color _bg = Color(0xFFF4F7F6);
// // // // //   static const Color _ink = Color(0xFF16302B);
// // // // //   static const Color _muted = Color(0xFF6B7F7A);
// // // // //   static const Color _line = Color(0xFFE3ECEA);

// // // // //   // Slot colors
// // // // //   static const Color _freeFill = Color(0xFFE8F5EE);
// // // // //   static const Color _freeBorder = Color(0xFFBFE3CF);
// // // // //   static const Color _classFill = Color(0xFFFDE8E8);
// // // // //   static const Color _classBorder = Color(0xFFF6C4C4);
// // // // //   static const Color _classIcon = Color(0xFFDC2626);
// // // // //   static const Color _rescheduleFill = Color(0xFFFEF3D6);
// // // // //   static const Color _rescheduleBorder = Color(0xFFF5DB9A);
// // // // //   static const Color _rescheduleIcon = Color(0xFFB45309);

// // // // //   // ============================================================
// // // // //   // BASIC VARIABLES
// // // // //   // ============================================================

// // // // //   final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey<ScaffoldState>();

// // // // //   int selectedIndex = 0;

// // // // //   bool loading = true;
// // // // //   bool saving = false;

// // // // //   // Availability type: Full Time / Specific Time
// // // // //   bool isSpecificTime = false;

// // // // //   DateTime? startDate;
// // // // //   DateTime? endDate;

// // // // //   final List<String> days = [
// // // // //     "Mon",
// // // // //     "Tue",
// // // // //     "Wed",
// // // // //     "Thu",
// // // // //     "Fri",
// // // // //     "Sat",
// // // // //     "Sun",
// // // // //   ];

// // // // //   // MUST match the tutor slot labels character-for-character.
// // // // //   final List<String> times = [
// // // // //     "8:00-9:00 am",
// // // // //     "9:00-10:00 am",
// // // // //     "10:00-11:00 am",
// // // // //     "11:00-12:00 pm",
// // // // //     "12:00-1:00 pm",
// // // // //     "1:00-2:00 pm",
// // // // //     "2:00-3:00 pm",
// // // // //     "3:00-4:00 pm",
// // // // //     "4:00-5:00 pm",
// // // // //     "5:00-6:00 pm",
// // // // //     "6:00-7:00 pm",
// // // // //     "7:00-8:00 pm",
// // // // //     "8:00-9:00 pm",
// // // // //     "9:00-10:00 pm",
// // // // //   ];

// // // // //   static const List<String> _months = [
// // // // //     "Jan", "Feb", "Mar", "Apr",
// // // // //     "May", "Jun", "Jul", "Aug",
// // // // //     "Sep", "Oct", "Nov", "Dec",
// // // // //   ];

// // // // //   // ============================================================
// // // // //   // SLOT STATUS
// // // // //   //
// // // // //   // green  = Available
// // // // //   // red    = Normal Class
// // // // //   // yellow = Re-Schedule / Pre-Schedule
// // // // //   // ============================================================

// // // // //   final Map<String, String> slotStatuses = {};

// // // // //   // Only green slots can be selected for availability.
// // // // //   final Set<String> selectedSlots = {};

// // // // //   // ============================================================
// // // // //   // HELPERS
// // // // //   // ============================================================

// // // // //   String normalizeDay(String day) {
// // // // //     final value = day.trim().toLowerCase();

// // // // //     if (value.startsWith("mon")) return "Mon";
// // // // //     if (value.startsWith("tue")) return "Tue";
// // // // //     if (value.startsWith("wed")) return "Wed";
// // // // //     if (value.startsWith("thu")) return "Thu";
// // // // //     if (value.startsWith("fri")) return "Fri";
// // // // //     if (value.startsWith("sat")) return "Sat";
// // // // //     if (value.startsWith("sun")) return "Sun";

// // // // //     return day.trim();
// // // // //   }

// // // // //   String normalizeTime(String value) {
// // // // //     return value
// // // // //         .trim()
// // // // //         .toLowerCase()
// // // // //         .replaceAll("–", "-")
// // // // //         .replaceAll("—", "-")
// // // // //         .replaceAll(RegExp(r'\s+'), "");
// // // // //   }

// // // // //   // Time is normalized inside the key, so keys from the
// // // // //   // server and keys from the grid always match.
// // // // //   String slotKey(String day, String time) {
// // // // //     return "${normalizeDay(day)}_${normalizeTime(time)}";
// // // // //   }

// // // // //   // Converts a normalized time back to the original label
// // // // //   // (example: "8:00-9:00am" -> "8:00-9:00 am") before saving.
// // // // //   String originalTimeLabel(String normalized) {
// // // // //     for (final t in times) {
// // // // //       if (normalizeTime(t) == normalized) return t;
// // // // //     }
// // // // //     return normalized;
// // // // //   }

// // // // //   String showDate(DateTime d) {
// // // // //     return "${d.day.toString().padLeft(2, '0')} "
// // // // //         "${_months[d.month - 1]} ${d.year}";
// // // // //   }

// // // // //   // Backend DateOnly format: yyyy-MM-dd
// // // // //   String apiDate(DateTime d) {
// // // // //     final m = d.month.toString().padLeft(2, '0');
// // // // //     final day = d.day.toString().padLeft(2, '0');

// // // // //     return "${d.year}-$m-$day";
// // // // //   }

// // // // //   void showMessage(String message, {bool error = false}) {
// // // // //     if (!mounted) return;

// // // // //     ScaffoldMessenger.of(context)
// // // // //       ..hideCurrentSnackBar()
// // // // //       ..showSnackBar(
// // // // //         SnackBar(
// // // // //           content: Text(
// // // // //             message,
// // // // //             style: const TextStyle(fontWeight: FontWeight.w600),
// // // // //           ),
// // // // //           backgroundColor: error ? const Color(0xFFB91C1C) : _teal,
// // // // //           behavior: SnackBarBehavior.floating,
// // // // //           margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
// // // // //           shape: RoundedRectangleBorder(
// // // // //             borderRadius: BorderRadius.circular(12),
// // // // //           ),
// // // // //         ),
// // // // //       );
// // // // //   }

// // // // //   bool isBookedSlot(String day, String time) {
// // // // //     final status = slotStatuses[slotKey(day, time)] ?? "green";
// // // // //     return status == "red" || status == "yellow";
// // // // //   }

// // // // //   bool isAvailableSlot(String day, String time) {
// // // // //     return !isBookedSlot(day, time);
// // // // //   }

// // // // //   // ============================================================
// // // // //   // COUNTS
// // // // //   // ============================================================

// // // // //   int get selectedCount => selectedSlots.length;

// // // // //   int get freeCount {
// // // // //     return slotStatuses.values.where((s) => s == "green").length;
// // // // //   }

// // // // //   int get bookedCount {
// // // // //     return slotStatuses.values
// // // // //         .where((s) => s == "red" || s == "yellow")
// // // // //         .length;
// // // // //   }

// // // // //   // ============================================================
// // // // //   // CHECK DAY / TIME SELECTION
// // // // //   // ============================================================

// // // // //   bool isDaySelected(String day) {
// // // // //     final availableTimes = times.where((time) => isAvailableSlot(day, time));

// // // // //     if (availableTimes.isEmpty) return false;

// // // // //     return availableTimes.every(
// // // // //       (time) => selectedSlots.contains(slotKey(day, time)),
// // // // //     );
// // // // //   }

// // // // //   bool isTimeSelected(String time) {
// // // // //     final availableDays = days.where((day) => isAvailableSlot(day, time));

// // // // //     if (availableDays.isEmpty) return false;

// // // // //     return availableDays.every(
// // // // //       (day) => selectedSlots.contains(slotKey(day, time)),
// // // // //     );
// // // // //   }

// // // // //   @override
// // // // //   void initState() {
// // // // //     super.initState();
// // // // //     fetchSchedule();
// // // // //   }

// // // // //   // ============================================================
// // // // //   // FETCH STUDENT SCHEDULE
// // // // //   // ============================================================

// // // // //   Future<void> fetchSchedule({bool silent = false}) async {
// // // // //     if (!mounted) return;

// // // // //     if (!silent) {
// // // // //       setState(() {
// // // // //         loading = true;
// // // // //       });
// // // // //     }

// // // // //     try {
// // // // //       final response = await ApiClient.get(
// // // // //         "/api/Student/get-student-schedules",
// // // // //       );

// // // // //       if (response.statusCode == 200) {
// // // // //         final data = jsonDecode(utf8.decode(response.bodyBytes));

// // // // //         final Map<String, String> loadedStatuses = {};
// // // // //         final Set<String> loadedSelected = {};

// // // // //         bool loadedSpecific = false;
// // // // //         DateTime? loadedStart;
// // // // //         DateTime? loadedEnd;

// // // // //         if (data is List) {
// // // // //           for (var item in data) {
// // // // //             if (item is! Map) continue;

// // // // //             final day = normalizeDay(item["day"]?.toString() ?? "");
// // // // //             final time = normalizeTime(item["time"]?.toString() ?? "");

// // // // //             if (day.isEmpty || time.isEmpty) continue;

// // // // //             final key = slotKey(day, time);

// // // // //             String status =
// // // // //                 item["slot_status"]?.toString().toLowerCase() ?? "green";

// // // // //             if (!["green", "red", "yellow"].contains(status)) {
// // // // //               status = "green";
// // // // //             }

// // // // //             loadedStatuses[key] = status;

// // // // //             // Only free slots are selectable.
// // // // //             // Existing booked slots remain protected.
// // // // //             if (status == "green") {
// // // // //               loadedSelected.add(key);
// // // // //             }

// // // // //             // Availability type and date range
// // // // //             final type = item["type"]?.toString().toLowerCase() ?? "";

// // // // //             if (type.contains("specific")) {
// // // // //               loadedSpecific = true;
// // // // //             }

// // // // //             if (item["startDate"] != null) {
// // // // //               loadedStart = DateTime.tryParse(item["startDate"].toString());
// // // // //             }

// // // // //             if (item["endDate"] != null) {
// // // // //               loadedEnd = DateTime.tryParse(item["endDate"].toString());
// // // // //             }
// // // // //           }
// // // // //         }

// // // // //         if (!mounted) return;

// // // // //         setState(() {
// // // // //           slotStatuses
// // // // //             ..clear()
// // // // //             ..addAll(loadedStatuses);

// // // // //           selectedSlots
// // // // //             ..clear()
// // // // //             ..addAll(loadedSelected);

// // // // //           isSpecificTime = loadedSpecific;
// // // // //           startDate = loadedStart;
// // // // //           endDate = loadedEnd;
// // // // //         });
// // // // //       } else {
// // // // //         showMessage(
// // // // //           "Unable to load schedule (${response.statusCode})",
// // // // //           error: true,
// // // // //         );
// // // // //       }
// // // // //     } catch (e) {
// // // // //       showMessage("Error: $e", error: true);
// // // // //     }

// // // // //     if (mounted && !silent) {
// // // // //       setState(() {
// // // // //         loading = false;
// // // // //       });
// // // // //     }
// // // // //   }

// // // // //   // ============================================================
// // // // //   // SAVE STUDENT SCHEDULE
// // // // //   // ============================================================

// // // // //   Future<void> saveSchedule() async {
// // // // //     if (saving) return;

// // // // //     if (selectedSlots.isEmpty) {
// // // // //       showMessage("Please select available schedule slots");
// // // // //       return;
// // // // //     }

// // // // //     if (isSpecificTime) {
// // // // //       if (startDate == null || endDate == null) {
// // // // //         showMessage("Please select start and end date");
// // // // //         return;
// // // // //       }

// // // // //       if (endDate!.isBefore(startDate!)) {
// // // // //         showMessage("End date cannot be before start date");
// // // // //         return;
// // // // //       }
// // // // //     }

// // // // //     setState(() {
// // // // //       saving = true;
// // // // //     });

// // // // //     try {
// // // // //       final List<Map<String, dynamic>> slots = [];

// // // // //       for (final key in selectedSlots) {
// // // // //         final index = key.indexOf("_");

// // // // //         if (index == -1) continue;

// // // // //         slots.add({
// // // // //           "day": key.substring(0, index),
// // // // //           "time": originalTimeLabel(key.substring(index + 1)),
// // // // //         });
// // // // //       }

// // // // //       final Map<String, dynamic> body = {
// // // // //         "availabilityType": isSpecificTime ? "specific" : "full",
// // // // //         "startDate": isSpecificTime && startDate != null
// // // // //             ? apiDate(startDate!)
// // // // //             : null,
// // // // //         "endDate":
// // // // //             isSpecificTime && endDate != null ? apiDate(endDate!) : null,
// // // // //         "slots": slots,
// // // // //       };

// // // // //       final response = await ApiClient.post(
// // // // //         "/api/Student/save-student-schedule",
// // // // //         body,
// // // // //       );

// // // // //       if (response.statusCode == 200) {
// // // // //         showMessage("Schedule saved successfully");
// // // // //         await fetchSchedule(silent: true);
// // // // //       } else {
// // // // //         String errorMessage = "Save failed";

// // // // //         try {
// // // // //           final data = jsonDecode(utf8.decode(response.bodyBytes));

// // // // //           if (data is Map) {
// // // // //             errorMessage = data["error"]?.toString() ??
// // // // //                 data["message"]?.toString() ??
// // // // //                 "Save failed";
// // // // //           }
// // // // //         } catch (_) {
// // // // //           if (response.body.isNotEmpty) {
// // // // //             errorMessage = response.body;
// // // // //           }
// // // // //         }

// // // // //         showMessage(errorMessage, error: true);
// // // // //       }
// // // // //     } catch (e) {
// // // // //       showMessage("Error: $e", error: true);
// // // // //     }

// // // // //     if (mounted) {
// // // // //       setState(() {
// // // // //         saving = false;
// // // // //       });
// // // // //     }
// // // // //   }

// // // // //   // ============================================================
// // // // //   // DATE PICKER
// // // // //   // ============================================================

// // // // //   Future<void> pickDate(bool isStart) async {
// // // // //     if (saving) return;

// // // // //     final now = DateTime.now();

// // // // //     final today = DateTime(now.year, now.month, now.day);

// // // // //     DateTime first = isStart ? today : (startDate ?? today);

// // // // //     final DateTime initial = (isStart ? startDate : endDate) ?? first;

// // // // //     // Allow already saved past dates
// // // // //     if (initial.isBefore(first)) {
// // // // //       first = initial;
// // // // //     }

// // // // //     final picked = await showDatePicker(
// // // // //       context: context,
// // // // //       initialDate: initial,
// // // // //       firstDate: first,
// // // // //       lastDate: DateTime(2035),
// // // // //       builder: (context, child) {
// // // // //         return Theme(
// // // // //           data: Theme.of(context).copyWith(
// // // // //             colorScheme: const ColorScheme.light(
// // // // //               primary: _teal,
// // // // //               onPrimary: Colors.white,
// // // // //               surface: Colors.white,
// // // // //               onSurface: _ink,
// // // // //             ),
// // // // //           ),
// // // // //           child: child!,
// // // // //         );
// // // // //       },
// // // // //     );

// // // // //     if (picked == null) return;

// // // // //     setState(() {
// // // // //       if (isStart) {
// // // // //         startDate = picked;

// // // // //         if (endDate != null && endDate!.isBefore(picked)) {
// // // // //           endDate = null;
// // // // //         }
// // // // //       } else {
// // // // //         endDate = picked;
// // // // //       }
// // // // //     });
// // // // //   }

// // // // //   // ============================================================
// // // // //   // SELECTION ACTIONS
// // // // //   // ============================================================

// // // // //   void selectSlot(String day, String time) {
// // // // //     if (saving) return;

// // // // //     // Booked slots cannot be changed.
// // // // //     if (!isAvailableSlot(day, time)) return;

// // // // //     final key = slotKey(day, time);

// // // // //     setState(() {
// // // // //       if (selectedSlots.contains(key)) {
// // // // //         selectedSlots.remove(key);
// // // // //       } else {
// // // // //         selectedSlots.add(key);
// // // // //       }
// // // // //     });
// // // // //   }

// // // // //   void selectDay(String day) {
// // // // //     if (saving) return;

// // // // //     final availableTimes =
// // // // //         times.where((time) => isAvailableSlot(day, time)).toList();

// // // // //     if (availableTimes.isEmpty) return;

// // // // //     final allSelected = availableTimes.every(
// // // // //       (time) => selectedSlots.contains(slotKey(day, time)),
// // // // //     );

// // // // //     setState(() {
// // // // //       for (final time in availableTimes) {
// // // // //         final key = slotKey(day, time);

// // // // //         if (allSelected) {
// // // // //           selectedSlots.remove(key);
// // // // //         } else {
// // // // //           selectedSlots.add(key);
// // // // //         }
// // // // //       }
// // // // //     });
// // // // //   }

// // // // //   void selectTime(String time) {
// // // // //     if (saving) return;

// // // // //     final availableDays =
// // // // //         days.where((day) => isAvailableSlot(day, time)).toList();

// // // // //     if (availableDays.isEmpty) return;

// // // // //     final allSelected = availableDays.every(
// // // // //       (day) => selectedSlots.contains(slotKey(day, time)),
// // // // //     );

// // // // //     setState(() {
// // // // //       for (final day in availableDays) {
// // // // //         final key = slotKey(day, time);

// // // // //         if (allSelected) {
// // // // //           selectedSlots.remove(key);
// // // // //         } else {
// // // // //           selectedSlots.add(key);
// // // // //         }
// // // // //       }
// // // // //     });
// // // // //   }

// // // // //   void clearAllSlots() {
// // // // //     if (saving) return;

// // // // //     setState(() {
// // // // //       selectedSlots.clear();
// // // // //       startDate = null;
// // // // //       endDate = null;
// // // // //     });
// // // // //   }

// // // // //   // ============================================================
// // // // //   // NAVIGATION
// // // // //   // ============================================================

// // // // //   void openPage(int index, Widget page) {
// // // // //     setState(() {
// // // // //       selectedIndex = index;
// // // // //     });

// // // // //     Navigator.push(
// // // // //       context,
// // // // //       MaterialPageRoute(builder: (context) => page),
// // // // //     ).then((_) {
// // // // //       // Back on the Schedule tab when returning
// // // // //       if (mounted) {
// // // // //         setState(() {
// // // // //           selectedIndex = 0;
// // // // //         });
// // // // //       }
// // // // //     });
// // // // //   }

// // // // //   void onTapBottom(int index) {
// // // // //     if (index == 0) return;

// // // // //     if (index == 1) {
// // // // //       openPage(1, const StudentAddCourses());
// // // // //     } else if (index == 2) {
// // // // //       openPage(2, const StudentCourses());
// // // // //     } else if (index == 3) {
// // // // //       openPage(3, const StudentAllClasses());
// // // // //     }
// // // // //   }

// // // // //   void openAddFriend() {
// // // // //     Navigator.push(
// // // // //       context,
// // // // //       MaterialPageRoute(builder: (context) => const StudentAddFriend()),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // UI: SUMMARY CARD
// // // // //   // ============================================================

// // // // //   Widget buildSummaryCard() {
// // // // //     return ClipRRect(
// // // // //       borderRadius: BorderRadius.circular(22),
// // // // //       child: Container(
// // // // //         width: double.infinity,
// // // // //         decoration: const BoxDecoration(
// // // // //           gradient: LinearGradient(
// // // // //             colors: [_teal, _tealLight],
// // // // //             begin: Alignment.topLeft,
// // // // //             end: Alignment.bottomRight,
// // // // //           ),
// // // // //         ),
// // // // //         child: Stack(
// // // // //           children: [
// // // // //             // Soft decorative circles
// // // // //             Positioned(
// // // // //               right: -30,
// // // // //               top: -30,
// // // // //               child: Container(
// // // // //                 height: 110,
// // // // //                 width: 110,
// // // // //                 decoration: const BoxDecoration(
// // // // //                   shape: BoxShape.circle,
// // // // //                   color: Color(0x14FFFFFF),
// // // // //                 ),
// // // // //               ),
// // // // //             ),
// // // // //             Positioned(
// // // // //               right: 40,
// // // // //               bottom: -40,
// // // // //               child: Container(
// // // // //                 height: 90,
// // // // //                 width: 90,
// // // // //                 decoration: const BoxDecoration(
// // // // //                   shape: BoxShape.circle,
// // // // //                   color: Color(0x0FFFFFFF),
// // // // //                 ),
// // // // //               ),
// // // // //             ),

// // // // //             Padding(
// // // // //               padding: const EdgeInsets.all(18),
// // // // //               child: Column(
// // // // //                 crossAxisAlignment: CrossAxisAlignment.start,
// // // // //                 children: [
// // // // //                   Row(
// // // // //                     children: [
// // // // //                       Expanded(
// // // // //                         child: Column(
// // // // //                           crossAxisAlignment: CrossAxisAlignment.start,
// // // // //                           children: const [
// // // // //                             Text(
// // // // //                               "MY AVAILABILITY",
// // // // //                               style: TextStyle(
// // // // //                                 color: Color(0xB3FFFFFF),
// // // // //                                 fontSize: 10.5,
// // // // //                                 fontWeight: FontWeight.w700,
// // // // //                                 letterSpacing: 1.2,
// // // // //                               ),
// // // // //                             ),
// // // // //                             SizedBox(height: 4),
// // // // //                             Text(
// // // // //                               "Manage your schedule",
// // // // //                               style: TextStyle(
// // // // //                                 color: Colors.white,
// // // // //                                 fontSize: 21,
// // // // //                                 fontWeight: FontWeight.w800,
// // // // //                                 letterSpacing: -0.3,
// // // // //                               ),
// // // // //                             ),
// // // // //                           ],
// // // // //                         ),
// // // // //                       ),
// // // // //                       Container(
// // // // //                         padding: const EdgeInsets.symmetric(
// // // // //                           horizontal: 10,
// // // // //                           vertical: 6,
// // // // //                         ),
// // // // //                         decoration: BoxDecoration(
// // // // //                           color: const Color(0x2EFFFFFF),
// // // // //                           borderRadius: BorderRadius.circular(20),
// // // // //                         ),
// // // // //                         child: Row(
// // // // //                           mainAxisSize: MainAxisSize.min,
// // // // //                           children: [
// // // // //                             Icon(
// // // // //                               isSpecificTime
// // // // //                                   ? Icons.date_range_rounded
// // // // //                                   : Icons.all_inclusive_rounded,
// // // // //                               color: Colors.white,
// // // // //                               size: 14,
// // // // //                             ),
// // // // //                             const SizedBox(width: 5),
// // // // //                             Text(
// // // // //                               isSpecificTime ? "Specific" : "Full Time",
// // // // //                               style: const TextStyle(
// // // // //                                 color: Colors.white,
// // // // //                                 fontSize: 11,
// // // // //                                 fontWeight: FontWeight.w700,
// // // // //                               ),
// // // // //                             ),
// // // // //                           ],
// // // // //                         ),
// // // // //                       ),
// // // // //                     ],
// // // // //                   ),
// // // // //                   const SizedBox(height: 6),
// // // // //                   const Text(
// // // // //                     "Choose the time slots you are free to learn.",
// // // // //                     style: TextStyle(
// // // // //                       color: Color(0xCCFFFFFF),
// // // // //                       fontSize: 12.5,
// // // // //                     ),
// // // // //                   ),
// // // // //                   const SizedBox(height: 16),
// // // // //                   Container(
// // // // //                     padding: const EdgeInsets.symmetric(vertical: 12),
// // // // //                     decoration: BoxDecoration(
// // // // //                       color: const Color(0x26FFFFFF),
// // // // //                       borderRadius: BorderRadius.circular(14),
// // // // //                     ),
// // // // //                     child: Row(
// // // // //                       children: [
// // // // //                         buildStat(selectedCount, "Selected"),
// // // // //                         buildStatDivider(),
// // // // //                         buildStat(freeCount, "Free"),
// // // // //                         buildStatDivider(),
// // // // //                         buildStat(bookedCount, "Booked"),
// // // // //                       ],
// // // // //                     ),
// // // // //                   ),
// // // // //                 ],
// // // // //               ),
// // // // //             ),
// // // // //           ],
// // // // //         ),
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   Widget buildStat(int value, String label) {
// // // // //     return Expanded(
// // // // //       child: Column(
// // // // //         children: [
// // // // //           Text(
// // // // //             "$value",
// // // // //             style: const TextStyle(
// // // // //               color: Colors.white,
// // // // //               fontSize: 20,
// // // // //               fontWeight: FontWeight.w800,
// // // // //             ),
// // // // //           ),
// // // // //           const SizedBox(height: 2),
// // // // //           Text(
// // // // //             label,
// // // // //             style: const TextStyle(
// // // // //               color: Color(0xB3FFFFFF),
// // // // //               fontSize: 11,
// // // // //               fontWeight: FontWeight.w600,
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   Widget buildStatDivider() {
// // // // //     return Container(
// // // // //       width: 1,
// // // // //       height: 28,
// // // // //       color: const Color(0x33FFFFFF),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // UI: SECTION TITLE
// // // // //   // ============================================================

// // // // //   Widget buildSectionTitle(String title, String subtitle) {
// // // // //     return Column(
// // // // //       crossAxisAlignment: CrossAxisAlignment.start,
// // // // //       children: [
// // // // //         Text(
// // // // //           title,
// // // // //           style: const TextStyle(
// // // // //             fontSize: 15.5,
// // // // //             fontWeight: FontWeight.w800,
// // // // //             color: _ink,
// // // // //           ),
// // // // //         ),
// // // // //         const SizedBox(height: 3),
// // // // //         Text(
// // // // //           subtitle,
// // // // //           style: const TextStyle(
// // // // //             fontSize: 12,
// // // // //             color: _muted,
// // // // //           ),
// // // // //         ),
// // // // //       ],
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // UI: AVAILABILITY TYPE (FULL TIME / SPECIFIC TIME)
// // // // //   // ============================================================

// // // // //   Widget buildTypeSelector() {
// // // // //     return Container(
// // // // //       padding: const EdgeInsets.all(5),
// // // // //       decoration: BoxDecoration(
// // // // //         color: const Color(0xFFE6EEEC),
// // // // //         borderRadius: BorderRadius.circular(16),
// // // // //       ),
// // // // //       child: Row(
// // // // //         children: [
// // // // //           typeOption("Specific Time", Icons.date_range_rounded, true),
// // // // //           typeOption("Full Time", Icons.all_inclusive_rounded, false),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   Widget typeOption(String label, IconData icon, bool value) {
// // // // //     final bool selected = isSpecificTime == value;

// // // // //     return Expanded(
// // // // //       child: GestureDetector(
// // // // //         behavior: HitTestBehavior.opaque,
// // // // //         onTap: saving
// // // // //             ? null
// // // // //             : () {
// // // // //                 setState(() {
// // // // //                   isSpecificTime = value;
// // // // //                 });
// // // // //               },
// // // // //         child: AnimatedContainer(
// // // // //           duration: const Duration(milliseconds: 200),
// // // // //           padding: const EdgeInsets.symmetric(vertical: 13),
// // // // //           decoration: BoxDecoration(
// // // // //             color: selected ? Colors.white : Colors.transparent,
// // // // //             borderRadius: BorderRadius.circular(12),
// // // // //             boxShadow: selected
// // // // //                 ? const [
// // // // //                     BoxShadow(
// // // // //                       color: Color(0x14000000),
// // // // //                       blurRadius: 8,
// // // // //                       offset: Offset(0, 2),
// // // // //                     ),
// // // // //                   ]
// // // // //                 : const [],
// // // // //           ),
// // // // //           child: Row(
// // // // //             mainAxisAlignment: MainAxisAlignment.center,
// // // // //             children: [
// // // // //               Icon(
// // // // //                 icon,
// // // // //                 size: 18,
// // // // //                 color: selected ? _teal : _muted,
// // // // //               ),
// // // // //               const SizedBox(width: 7),
// // // // //               Flexible(
// // // // //                 child: Text(
// // // // //                   label,
// // // // //                   maxLines: 1,
// // // // //                   overflow: TextOverflow.ellipsis,
// // // // //                   style: TextStyle(
// // // // //                     fontSize: 13,
// // // // //                     fontWeight: FontWeight.w800,
// // // // //                     color: selected ? _teal : _muted,
// // // // //                   ),
// // // // //                 ),
// // // // //               ),
// // // // //             ],
// // // // //           ),
// // // // //         ),
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // UI: DATE RANGE (ONLY FOR SPECIFIC TIME)
// // // // //   // ============================================================

// // // // //   Widget buildDateRange() {
// // // // //     int? totalDays;

// // // // //     if (startDate != null && endDate != null) {
// // // // //       totalDays = endDate!.difference(startDate!).inDays + 1;
// // // // //     }

// // // // //     return Container(
// // // // //       width: double.infinity,
// // // // //       padding: const EdgeInsets.all(14),
// // // // //       decoration: BoxDecoration(
// // // // //         color: Colors.white,
// // // // //         borderRadius: BorderRadius.circular(18),
// // // // //         border: Border.all(color: _line),
// // // // //       ),
// // // // //       child: Column(
// // // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // // //         children: [
// // // // //           Row(
// // // // //             children: [
// // // // //               Expanded(
// // // // //                 child: buildSectionTitle(
// // // // //                   "Date range",
// // // // //                   "Set the period for this availability.",
// // // // //                 ),
// // // // //               ),
// // // // //               if (totalDays != null)
// // // // //                 Container(
// // // // //                   padding: const EdgeInsets.symmetric(
// // // // //                     horizontal: 10,
// // // // //                     vertical: 5,
// // // // //                   ),
// // // // //                   decoration: BoxDecoration(
// // // // //                     color: _tealSoft,
// // // // //                     borderRadius: BorderRadius.circular(20),
// // // // //                   ),
// // // // //                   child: Text(
// // // // //                     totalDays == 1 ? "1 day" : "$totalDays days",
// // // // //                     style: const TextStyle(
// // // // //                       fontSize: 11.5,
// // // // //                       fontWeight: FontWeight.w800,
// // // // //                       color: _teal,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //             ],
// // // // //           ),
// // // // //           const SizedBox(height: 12),
// // // // //           Row(
// // // // //             children: [
// // // // //               dateTile("START DATE", startDate, true),
// // // // //               const Padding(
// // // // //                 padding: EdgeInsets.symmetric(horizontal: 8),
// // // // //                 child: Icon(
// // // // //                   Icons.arrow_forward_rounded,
// // // // //                   size: 18,
// // // // //                   color: _muted,
// // // // //                 ),
// // // // //               ),
// // // // //               dateTile("END DATE", endDate, false),
// // // // //             ],
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   Widget dateTile(String label, DateTime? date, bool isStart) {
// // // // //     final bool hasDate = date != null;

// // // // //     return Expanded(
// // // // //       child: InkWell(
// // // // //         borderRadius: BorderRadius.circular(14),
// // // // //         onTap: () => pickDate(isStart),
// // // // //         child: Container(
// // // // //           padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
// // // // //           decoration: BoxDecoration(
// // // // //             color: hasDate ? _tealSoft : const Color(0xFFF8FAF9),
// // // // //             borderRadius: BorderRadius.circular(14),
// // // // //             border: Border.all(
// // // // //               color: hasDate ? _teal : _line,
// // // // //               width: hasDate ? 1.2 : 1,
// // // // //             ),
// // // // //           ),
// // // // //           child: Row(
// // // // //             children: [
// // // // //               Icon(
// // // // //                 Icons.calendar_month_rounded,
// // // // //                 size: 20,
// // // // //                 color: hasDate ? _teal : _muted,
// // // // //               ),
// // // // //               const SizedBox(width: 9),
// // // // //               Expanded(
// // // // //                 child: Column(
// // // // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // // // //                   children: [
// // // // //                     Text(
// // // // //                       label,
// // // // //                       style: const TextStyle(
// // // // //                         fontSize: 9.5,
// // // // //                         fontWeight: FontWeight.w700,
// // // // //                         letterSpacing: 0.6,
// // // // //                         color: _muted,
// // // // //                       ),
// // // // //                     ),
// // // // //                     const SizedBox(height: 3),
// // // // //                     Text(
// // // // //                       hasDate ? showDate(date) : "Select date",
// // // // //                       maxLines: 1,
// // // // //                       overflow: TextOverflow.ellipsis,
// // // // //                       style: TextStyle(
// // // // //                         fontSize: 13,
// // // // //                         fontWeight: FontWeight.w700,
// // // // //                         color: hasDate ? _ink : _muted,
// // // // //                       ),
// // // // //                     ),
// // // // //                   ],
// // // // //                 ),
// // // // //               ),
// // // // //             ],
// // // // //           ),
// // // // //         ),
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // UI: LEGEND
// // // // //   // ============================================================

// // // // //   Widget buildLegend(
// // // // //     Color fill,
// // // // //     Color border,
// // // // //     String label, {
// // // // //     bool check = false,
// // // // //   }) {
// // // // //     return Row(
// // // // //       mainAxisSize: MainAxisSize.min,
// // // // //       children: [
// // // // //         Container(
// // // // //           height: 16,
// // // // //           width: 16,
// // // // //           decoration: BoxDecoration(
// // // // //             color: fill,
// // // // //             borderRadius: BorderRadius.circular(5),
// // // // //             border: Border.all(color: border, width: 1.2),
// // // // //           ),
// // // // //           child: check
// // // // //               ? const Icon(Icons.check, color: Colors.white, size: 11)
// // // // //               : null,
// // // // //         ),
// // // // //         const SizedBox(width: 6),
// // // // //         Text(
// // // // //           label,
// // // // //           style: const TextStyle(
// // // // //             fontSize: 11.5,
// // // // //             fontWeight: FontWeight.w600,
// // // // //             color: _ink,
// // // // //           ),
// // // // //         ),
// // // // //       ],
// // // // //     );
// // // // //   }

// // // // //   Widget buildLegendRow() {
// // // // //     return Wrap(
// // // // //       spacing: 16,
// // // // //       runSpacing: 8,
// // // // //       children: [
// // // // //         buildLegend(_teal, _teal, "Selected", check: true),
// // // // //         buildLegend(_freeFill, _freeBorder, "Available"),
// // // // //         buildLegend(_classFill, _classBorder, "Class"),
// // // // //         buildLegend(_rescheduleFill, _rescheduleBorder, "Re/Pre-schedule"),
// // // // //       ],
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // UI: GRID PIECES
// // // // //   // ============================================================

// // // // //   // Day header chip
// // // // //   Widget buildDayHeader(String day) {
// // // // //     final bool daySelected = isDaySelected(day);

// // // // //     return GestureDetector(
// // // // //       behavior: HitTestBehavior.opaque,
// // // // //       onTap: () => selectDay(day),
// // // // //       child: Padding(
// // // // //         padding: const EdgeInsets.fromLTRB(2.5, 0, 2.5, 6),
// // // // //         child: AnimatedContainer(
// // // // //           duration: const Duration(milliseconds: 150),
// // // // //           padding: const EdgeInsets.symmetric(vertical: 9),
// // // // //           decoration: BoxDecoration(
// // // // //             color: daySelected ? _teal : _tealSoft,
// // // // //             borderRadius: BorderRadius.circular(10),
// // // // //           ),
// // // // //           child: Center(
// // // // //             child: FittedBox(
// // // // //               fit: BoxFit.scaleDown,
// // // // //               child: Row(
// // // // //                 mainAxisSize: MainAxisSize.min,
// // // // //                 children: [
// // // // //                   Text(
// // // // //                     day,
// // // // //                     style: TextStyle(
// // // // //                       fontSize: 11.5,
// // // // //                       fontWeight: FontWeight.w800,
// // // // //                       color: daySelected ? Colors.white : _teal,
// // // // //                     ),
// // // // //                   ),
// // // // //                   if (daySelected) ...[
// // // // //                     const SizedBox(width: 2),
// // // // //                     const Icon(Icons.check, size: 10, color: Colors.white),
// // // // //                   ],
// // // // //                 ],
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //         ),
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // Time label cell
// // // // //   Widget buildTimeCell(String time) {
// // // // //     final bool timeSelected = isTimeSelected(time);

// // // // //     // "8:00-9:00 am" -> start "8:00", end "9:00 am"
// // // // //     final parts = time.split("-");
// // // // //     final String start = parts.first.trim();
// // // // //     final String end = parts.length > 1 ? parts[1].trim() : "";

// // // // //     return GestureDetector(
// // // // //       behavior: HitTestBehavior.opaque,
// // // // //       onTap: () => selectTime(time),
// // // // //       child: Padding(
// // // // //         padding: const EdgeInsets.fromLTRB(0, 2.5, 4, 2.5),
// // // // //         child: AnimatedContainer(
// // // // //           duration: const Duration(milliseconds: 150),
// // // // //           padding: const EdgeInsets.symmetric(vertical: 5),
// // // // //           decoration: BoxDecoration(
// // // // //             color: timeSelected ? _tealSoft : Colors.transparent,
// // // // //             borderRadius: BorderRadius.circular(8),
// // // // //           ),
// // // // //           child: Column(
// // // // //             mainAxisSize: MainAxisSize.min,
// // // // //             children: [
// // // // //               Text(
// // // // //                 start,
// // // // //                 style: TextStyle(
// // // // //                   fontSize: 11,
// // // // //                   fontWeight: FontWeight.w800,
// // // // //                   color: timeSelected ? _teal : _ink,
// // // // //                 ),
// // // // //               ),
// // // // //               Text(
// // // // //                 end,
// // // // //                 style: const TextStyle(
// // // // //                   fontSize: 8.5,
// // // // //                   fontWeight: FontWeight.w600,
// // // // //                   color: _muted,
// // // // //                 ),
// // // // //               ),
// // // // //             ],
// // // // //           ),
// // // // //         ),
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // Single slot cell
// // // // //   Widget buildSlot(String day, String time) {
// // // // //     final key = slotKey(day, time);
// // // // //     final String status = slotStatuses[key] ?? "green";
// // // // //     final bool booked = status == "red" || status == "yellow";
// // // // //     final bool selected = selectedSlots.contains(key);

// // // // //     Color fill;
// // // // //     Color border;
// // // // //     Widget? icon;

// // // // //     if (status == "red") {
// // // // //       fill = _classFill;
// // // // //       border = _classBorder;
// // // // //       icon = const Icon(Icons.lock_outline, color: _classIcon, size: 14);
// // // // //     } else if (status == "yellow") {
// // // // //       fill = _rescheduleFill;
// // // // //       border = _rescheduleBorder;
// // // // //       icon = const Icon(Icons.event_repeat, color: _rescheduleIcon, size: 14);
// // // // //     } else if (selected) {
// // // // //       fill = _teal;
// // // // //       border = _teal;
// // // // //       icon = const Icon(Icons.check, color: Colors.white, size: 16);
// // // // //     } else {
// // // // //       fill = _freeFill;
// // // // //       border = _freeBorder;
// // // // //       icon = null;
// // // // //     }

// // // // //     return Padding(
// // // // //       padding: const EdgeInsets.all(2.5),
// // // // //       child: GestureDetector(
// // // // //         behavior: HitTestBehavior.opaque,
// // // // //         onTap: booked ? null : () => selectSlot(day, time),
// // // // //         child: AspectRatio(
// // // // //           aspectRatio: 1,
// // // // //           child: AnimatedContainer(
// // // // //             duration: const Duration(milliseconds: 150),
// // // // //             decoration: BoxDecoration(
// // // // //               color: fill,
// // // // //               borderRadius: BorderRadius.circular(9),
// // // // //               border: Border.all(color: border, width: 1.2),
// // // // //             ),
// // // // //             child: icon == null ? null : Center(child: icon),
// // // // //           ),
// // // // //         ),
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // Schedule grid card
// // // // //   Widget buildScheduleCard() {
// // // // //     return Container(
// // // // //       padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
// // // // //       decoration: BoxDecoration(
// // // // //         color: Colors.white,
// // // // //         borderRadius: BorderRadius.circular(20),
// // // // //         border: Border.all(color: _line),
// // // // //         boxShadow: const [
// // // // //           BoxShadow(
// // // // //             color: Color(0x0A000000),
// // // // //             blurRadius: 12,
// // // // //             offset: Offset(0, 4),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //       child: Column(
// // // // //         crossAxisAlignment: CrossAxisAlignment.start,
// // // // //         children: [
// // // // //           Padding(
// // // // //             padding: const EdgeInsets.symmetric(horizontal: 2),
// // // // //             child: Row(
// // // // //               children: [
// // // // //                 const Text(
// // // // //                   "Weekly schedule",
// // // // //                   style: TextStyle(
// // // // //                     fontSize: 15,
// // // // //                     fontWeight: FontWeight.w800,
// // // // //                     color: _ink,
// // // // //                   ),
// // // // //                 ),
// // // // //                 const SizedBox(width: 8),
// // // // //                 const Expanded(
// // // // //                   child: Text(
// // // // //                     "Tap a day or time to select all",
// // // // //                     textAlign: TextAlign.right,
// // // // //                     maxLines: 1,
// // // // //                     overflow: TextOverflow.ellipsis,
// // // // //                     style: TextStyle(
// // // // //                       fontSize: 10.5,
// // // // //                       color: _muted,
// // // // //                     ),
// // // // //                   ),
// // // // //                 ),
// // // // //               ],
// // // // //             ),
// // // // //           ),
// // // // //           const SizedBox(height: 12),
// // // // //           Table(
// // // // //             defaultVerticalAlignment: TableCellVerticalAlignment.middle,
// // // // //             columnWidths: const {
// // // // //               0: FixedColumnWidth(46),
// // // // //               1: FlexColumnWidth(),
// // // // //               2: FlexColumnWidth(),
// // // // //               3: FlexColumnWidth(),
// // // // //               4: FlexColumnWidth(),
// // // // //               5: FlexColumnWidth(),
// // // // //               6: FlexColumnWidth(),
// // // // //               7: FlexColumnWidth(),
// // // // //             },
// // // // //             children: [
// // // // //               TableRow(
// // // // //                 children: [
// // // // //                   const SizedBox(),
// // // // //                   ...days.map(buildDayHeader),
// // // // //                 ],
// // // // //               ),
// // // // //               ...times.map((time) {
// // // // //                 return TableRow(
// // // // //                   children: [
// // // // //                     buildTimeCell(time),
// // // // //                     ...days.map((day) => buildSlot(day, time)),
// // // // //                   ],
// // // // //                 );
// // // // //               }),
// // // // //             ],
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // UI: BOTTOM ACTION BAR
// // // // //   // ============================================================

// // // // //   Widget buildActionBar() {
// // // // //     return Container(
// // // // //       padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
// // // // //       decoration: const BoxDecoration(
// // // // //         color: Colors.white,
// // // // //         border: Border(top: BorderSide(color: _line)),
// // // // //       ),
// // // // //       child: Row(
// // // // //         children: [
// // // // //           Expanded(
// // // // //             child: OutlinedButton(
// // // // //               style: OutlinedButton.styleFrom(
// // // // //                 foregroundColor: _ink,
// // // // //                 side: const BorderSide(color: Color(0xFFCFDAD7)),
// // // // //                 padding: const EdgeInsets.symmetric(vertical: 15),
// // // // //                 shape: RoundedRectangleBorder(
// // // // //                   borderRadius: BorderRadius.circular(14),
// // // // //                 ),
// // // // //               ),
// // // // //               onPressed: saving ? null : clearAllSlots,
// // // // //               child: const Text(
// // // // //                 "Clear all",
// // // // //                 style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
// // // // //               ),
// // // // //             ),
// // // // //           ),
// // // // //           const SizedBox(width: 12),
// // // // //           Expanded(
// // // // //             flex: 2,
// // // // //             child: ElevatedButton(
// // // // //               style: ElevatedButton.styleFrom(
// // // // //                 backgroundColor: _teal,
// // // // //                 disabledBackgroundColor: _teal.withAlpha(150),
// // // // //                 elevation: 0,
// // // // //                 padding: const EdgeInsets.symmetric(vertical: 15),
// // // // //                 shape: RoundedRectangleBorder(
// // // // //                   borderRadius: BorderRadius.circular(14),
// // // // //                 ),
// // // // //               ),
// // // // //               onPressed: saving ? null : saveSchedule,
// // // // //               child: saving
// // // // //                   ? const SizedBox(
// // // // //                       height: 20,
// // // // //                       width: 20,
// // // // //                       child: CircularProgressIndicator(
// // // // //                         color: Colors.white,
// // // // //                         strokeWidth: 2.2,
// // // // //                       ),
// // // // //                     )
// // // // //                   : const Row(
// // // // //                       mainAxisAlignment: MainAxisAlignment.center,
// // // // //                       children: [
// // // // //                         Icon(
// // // // //                           Icons.check_circle_outline,
// // // // //                           color: Colors.white,
// // // // //                           size: 20,
// // // // //                         ),
// // // // //                         SizedBox(width: 8),
// // // // //                         Text(
// // // // //                           "Save schedule",
// // // // //                           style: TextStyle(
// // // // //                             color: Colors.white,
// // // // //                             fontSize: 15,
// // // // //                             fontWeight: FontWeight.w800,
// // // // //                           ),
// // // // //                         ),
// // // // //                       ],
// // // // //                     ),
// // // // //             ),
// // // // //           ),
// // // // //         ],
// // // // //       ),
// // // // //     );
// // // // //   }

// // // // //   // ============================================================
// // // // //   // BUILD
// // // // //   // ============================================================

// // // // //   @override
// // // // //   Widget build(BuildContext context) {
// // // // //     return Scaffold(
// // // // //       key: scaffoldKey,
// // // // //       backgroundColor: _bg,

// // // // //       appBar: AppBar(
// // // // //         backgroundColor: Colors.white,
// // // // //         surfaceTintColor: Colors.transparent,
// // // // //         elevation: 0,
// // // // //         scrolledUnderElevation: 0,
// // // // //         leading: IconButton(
// // // // //           icon: const Icon(Icons.menu_rounded, color: _ink),
// // // // //           onPressed: () {
// // // // //             scaffoldKey.currentState!.openDrawer();
// // // // //           },
// // // // //         ),
// // // // //         centerTitle: true,
// // // // //         title: Row(
// // // // //           mainAxisSize: MainAxisSize.min,
// // // // //           children: [
// // // // //             Image.asset(
// // // // //               "assets/images/logo.png",
// // // // //               height: 30,
// // // // //               errorBuilder: (context, error, stackTrace) {
// // // // //                 return const Icon(
// // // // //                   Icons.school_rounded,
// // // // //                   color: _teal,
// // // // //                   size: 28,
// // // // //                 );
// // // // //               },
// // // // //             ),
// // // // //             const SizedBox(width: 8),
// // // // //             const Text(
// // // // //               "House of Tutor",
// // // // //               style: TextStyle(
// // // // //                 color: _ink,
// // // // //                 fontSize: 17,
// // // // //                 fontWeight: FontWeight.w800,
// // // // //               ),
// // // // //             ),
// // // // //           ],
// // // // //         ),
// // // // //         actions: [
// // // // //           IconButton(
// // // // //             tooltip: "Add friend",
// // // // //             icon: const Icon(Icons.person_add_alt_1_outlined, color: _ink),
// // // // //             onPressed: openAddFriend,
// // // // //           ),
// // // // //           IconButton(
// // // // //             tooltip: "Notifications",
// // // // //             icon: const Icon(Icons.notifications_none_rounded, color: _ink),
// // // // //             onPressed: () {
// // // // //               Navigator.push(
// // // // //                 context,
// // // // //                 MaterialPageRoute(
// // // // //                   builder: (context) => const StudentNotfications(),
// // // // //                 ),
// // // // //               );
// // // // //             },
// // // // //           ),
// // // // //           const SizedBox(width: 4),
// // // // //         ],
// // // // //         bottom: const PreferredSize(
// // // // //           preferredSize: Size.fromHeight(1),
// // // // //           child: Divider(height: 1, thickness: 1, color: _line),
// // // // //         ),
// // // // //       ),

// // // // //       drawer: const StudentDrawer(),

// // // // //       body: loading
// // // // //           ? const Center(
// // // // //               child: CircularProgressIndicator(color: _teal),
// // // // //             )
// // // // //           : SafeArea(
// // // // //               child: Column(
// // // // //                 children: [
// // // // //                   Expanded(
// // // // //                     child: RefreshIndicator(
// // // // //                       color: _teal,
// // // // //                       onRefresh: () => fetchSchedule(silent: true),
// // // // //                       child: SingleChildScrollView(
// // // // //                         physics: const AlwaysScrollableScrollPhysics(),
// // // // //                         padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
// // // // //                         child: Column(
// // // // //                           crossAxisAlignment: CrossAxisAlignment.start,
// // // // //                           children: [
// // // // //                             // Summary
// // // // //                             buildSummaryCard(),

// // // // //                             const SizedBox(height: 22),

// // // // //                             // Availability type
// // // // //                             buildSectionTitle(
// // // // //                               "Availability type",
// // // // //                               "Select your preferred learning schedule.",
// // // // //                             ),
// // // // //                             const SizedBox(height: 12),
// // // // //                             buildTypeSelector(),

// // // // //                             // Date range
// // // // //                             AnimatedSize(
// // // // //                               duration: const Duration(milliseconds: 220),
// // // // //                               curve: Curves.easeOut,
// // // // //                               alignment: Alignment.topCenter,
// // // // //                               child: isSpecificTime
// // // // //                                   ? Padding(
// // // // //                                       padding:
// // // // //                                           const EdgeInsets.only(top: 16),
// // // // //                                       child: buildDateRange(),
// // // // //                                     )
// // // // //                                   : const SizedBox(width: double.infinity),
// // // // //                             ),

// // // // //                             const SizedBox(height: 22),

// // // // //                             // Legend
// // // // //                             buildLegendRow(),

// // // // //                             const SizedBox(height: 14),

// // // // //                             // Grid
// // // // //                             buildScheduleCard(),
// // // // //                           ],
// // // // //                         ),
// // // // //                       ),
// // // // //                     ),
// // // // //                   ),

// // // // //                   // Save / Clear
// // // // //                   buildActionBar(),
// // // // //                 ],
// // // // //               ),
// // // // //             ),

// // // // //       bottomNavigationBar: Container(
// // // // //         decoration: const BoxDecoration(
// // // // //           border: Border(top: BorderSide(color: _line)),
// // // // //         ),
// // // // //         child: BottomNavigationBar(
// // // // //           currentIndex: selectedIndex,
// // // // //           type: BottomNavigationBarType.fixed,
// // // // //           backgroundColor: Colors.white,
// // // // //           elevation: 0,
// // // // //           selectedItemColor: _teal,
// // // // //           unselectedItemColor: const Color(0xFF93A5A1),
// // // // //           selectedLabelStyle: const TextStyle(
// // // // //             fontSize: 11.5,
// // // // //             fontWeight: FontWeight.w800,
// // // // //           ),
// // // // //           unselectedLabelStyle: const TextStyle(
// // // // //             fontSize: 11.5,
// // // // //             fontWeight: FontWeight.w600,
// // // // //           ),
// // // // //           onTap: onTapBottom,
// // // // //           items: const [
// // // // //             BottomNavigationBarItem(
// // // // //               icon: Icon(Icons.calendar_today_outlined),
// // // // //               activeIcon: Icon(Icons.calendar_today),
// // // // //               label: "Schedule",
// // // // //             ),
// // // // //             BottomNavigationBarItem(
// // // // //               icon: Icon(Icons.add_box_outlined),
// // // // //               activeIcon: Icon(Icons.add_box),
// // // // //               label: "Add courses",
// // // // //             ),
// // // // //             BottomNavigationBarItem(
// // // // //               icon: Icon(Icons.menu_book_outlined),
// // // // //               activeIcon: Icon(Icons.menu_book),
// // // // //               label: "My courses",
// // // // //             ),
// // // // //             BottomNavigationBarItem(
// // // // //               icon: Icon(Icons.class_outlined),
// // // // //               activeIcon: Icon(Icons.class_),
// // // // //               label: "Classes",
// // // // //             ),
// // // // //           ],
// // // // //         ),
// // // // //       ),
// // // // //     );
// // // // //   }
// // // // // }