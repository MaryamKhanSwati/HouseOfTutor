
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/TutorAddSubject.dart';
import 'package:house_of_tutor/TutorDrawer.dart';
import 'package:house_of_tutor/TutorHome.dart';
import 'package:house_of_tutor/TutorNotification.dart';
import 'package:house_of_tutor/TutorStudentProfile.dart';
import 'package:house_of_tutor/TutorTodayClasses.dart';
import 'package:house_of_tutor/services/api_client.dart';

class TutorStudentRequest extends StatefulWidget {
  const TutorStudentRequest({super.key});

  @override
  State<TutorStudentRequest> createState() =>
      _TutorStudentRequestState();
}

class _TutorStudentRequestState extends State<TutorStudentRequest> {
  // =========================================================
  // STATE VARIABLES
  // =========================================================

  bool isLoading = false;

  int? processingRequestId;

  List<dynamic> requestsList = [];

  int selectedIndex = 1;

  static const Color primaryColor = Color(0xFF009688);
  static const Color backgroundColor = Color(0xFFF5F7FA);

  @override
  void initState() {
    super.initState();
    fetchRequests();
  }

  // =========================================================
  // SAFE DATA CONVERSION
  // =========================================================

  int getInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    return int.tryParse(value.toString()) ?? 0;
  }

  String getString(dynamic value, [String defaultValue = "N/A"]) {
    if (value == null || value.toString().trim().isEmpty) {
      return defaultValue;
    }

    return value.toString();
  }

  bool getBool(dynamic value) {
    if (value is bool) return value;
    return value?.toString().toLowerCase() == "true";
  }

  List<dynamic> getList(dynamic value) {
    return value is List ? value : [];
  }

  // =========================================================
  // DATE FORMATTING
  // =========================================================

  String formatDate(dynamic value) {
    if (value == null || value.toString().isEmpty) {
      return "N/A";
    }

    try {
      final date = DateTime.parse(value.toString());

      return "${date.day.toString().padLeft(2, '0')}-"
          "${date.month.toString().padLeft(2, '0')}-"
          "${date.year}";
    } catch (_) {
      return value.toString().split("T").first;
    }
  }

  // =========================================================
  // TIME FORMATTING
  // =========================================================

  String formatTime(dynamic value) {
    if (value == null || value.toString().isEmpty) {
      return "N/A";
    }

    try {
      final parts = value.toString().split(":");

      int hour = int.parse(parts[0]);
      int minute = int.parse(parts[1]);

      final period = hour >= 12 ? "PM" : "AM";

      hour = hour % 12;

      if (hour == 0) hour = 12;

      return "$hour:${minute.toString().padLeft(2, '0')} $period";
    } catch (_) {
      return value.toString();
    }
  }

  // =========================================================
  // FORMAT SLOT
  // =========================================================

  String formatSlot(dynamic slot) {
    if (slot is! Map) return "N/A";

    final day = getString(slot["day"]);

    final start = formatTime(slot["start_time"]);

    final end = formatTime(slot["end_time"]);

    return "$day ($start - $end)";
  }

  // =========================================================
  // FETCH REQUESTS API
  // GET: /api/Tutor/my-requests
  // =========================================================

  Future<void> fetchRequests({bool showLoader = true}) async {
    if (!mounted) return;

    if (showLoader) {
      setState(() {
        isLoading = true;
      });
    }

    try {
      final response = await ApiClient.get(
        "/api/Tutor/my-requests",
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        List<dynamic> loadedRequests = [];

        if (decoded is Map) {
          if (decoded["success"] == false) {
            throw Exception(
              getString(decoded["message"], "Unable to fetch requests"),
            );
          }

          if (decoded["data"] is List) {
            loadedRequests = decoded["data"];
          } else if (decoded["requests"] is List) {
            loadedRequests = decoded["requests"];
          }
        } else if (decoded is List) {
          loadedRequests = decoded;
        }

        if (!mounted) return;

        setState(() {
          requestsList = loadedRequests;
        });
      } else {
        final message = extractErrorMessage(
          response.body,
          "Failed to load requests (${response.statusCode})",
        );

        if (mounted) {
          showMessage(message, Colors.red);
        }
      }
    } catch (e) {
      if (mounted) {
        showMessage(
          "Error loading requests: $e",
          Colors.red,
        );
      }
    } finally {
      if (mounted && showLoader) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // =========================================================
  // EXTRACT BACKEND ERROR MESSAGE
  // =========================================================

  String extractErrorMessage(
    String responseBody,
    String defaultMessage,
  ) {
    try {
      final decoded = jsonDecode(responseBody);

      if (decoded is Map) {
        if (decoded["message"] != null) {
          return decoded["message"].toString();
        }

        if (decoded["error"] != null) {
          return decoded["error"].toString();
        }

        if (decoded["errors"] is Map) {
          final errors = decoded["errors"] as Map;

          final messages = <String>[];

          for (final value in errors.values) {
            if (value is List) {
              messages.addAll(
                value.map((e) => e.toString()),
              );
            } else {
              messages.add(value.toString());
            }
          }

          if (messages.isNotEmpty) {
            return messages.join("\n");
          }
        }
      }
    } catch (_) {}

    return defaultMessage;
  }

  // =========================================================
  // ACCEPT REQUEST API
  // PUT: /api/Tutor/accept-request/{id}
  // =========================================================

  Future<void> acceptRequest(int requestId) async {
    if (requestId <= 0) {
      showMessage("Invalid request ID", Colors.red);
      return;
    }

    if (processingRequestId != null) return;

    setState(() {
      processingRequestId = requestId;
    });

    try {
      final response = await ApiClient.put(
        "/api/Tutor/accept-request/$requestId",
        {},
      );

      if (response.statusCode == 200) {
        dynamic decoded;

        try {
          decoded = jsonDecode(response.body);
        } catch (_) {
          decoded = null;
        }

        if (decoded is Map && decoded["success"] == false) {
          if (mounted) {
            showMessage(
              getString(
                decoded["message"],
                "Failed to accept request",
              ),
              Colors.red,
            );
          }
          return;
        }

        if (!mounted) return;

        final message = decoded is Map
            ? getString(
                decoded["message"],
                "Request accepted successfully",
              )
            : "Request accepted successfully";

        showMessage(message, Colors.green);

        // Remove accepted request immediately.
        setState(() {
          requestsList.removeWhere(
            (item) =>
                item is Map &&
                getInt(item["request_id"]) == requestId,
          );
        });

        // Refresh from backend without replacing the screen
        // with the full loading indicator.
        await fetchRequests(showLoader: false);
      } else {
        if (!mounted) return;

        showMessage(
          extractErrorMessage(
            response.body,
            "Failed to accept request (${response.statusCode})",
          ),
          Colors.red,
        );
      }
    } catch (e) {
      if (mounted) {
        showMessage(
          "Error accepting request: $e",
          Colors.red,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          processingRequestId = null;
        });
      }
    }
  }

  // =========================================================
  // REJECT REQUEST API
  // PUT: /api/Tutor/reject-request/{id}
  // =========================================================

  Future<void> rejectRequest(int requestId) async {
    if (requestId <= 0) {
      showMessage("Invalid request ID", Colors.red);
      return;
    }

    if (processingRequestId != null) return;

    setState(() {
      processingRequestId = requestId;
    });

    try {
      final response = await ApiClient.put(
        "/api/Tutor/reject-request/$requestId",
        {},
      );

      if (response.statusCode == 200) {
        dynamic decoded;

        try {
          decoded = jsonDecode(response.body);
        } catch (_) {
          decoded = null;
        }

        if (decoded is Map && decoded["success"] == false) {
          if (mounted) {
            showMessage(
              getString(
                decoded["message"],
                "Failed to reject request",
              ),
              Colors.red,
            );
          }
          return;
        }

        if (!mounted) return;

        final message = decoded is Map
            ? getString(
                decoded["message"],
                "Request rejected successfully",
              )
            : "Request rejected successfully";

        showMessage(message, Colors.orange);

        // Remove rejected request.
        setState(() {
          requestsList.removeWhere(
            (item) =>
                item is Map &&
                getInt(item["request_id"]) == requestId,
          );
        });

        // Backend may activate the next queued tutor.
        // Fetch again to display the updated pending list.
        await fetchRequests(showLoader: false);
      } else {
        if (!mounted) return;

        showMessage(
          extractErrorMessage(
            response.body,
            "Failed to reject request (${response.statusCode})",
          ),
          Colors.red,
        );
      }
    } catch (e) {
      if (mounted) {
        showMessage(
          "Error rejecting request: $e",
          Colors.red,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          processingRequestId = null;
        });
      }
    }
  }

  // =========================================================
  // SNACKBAR
  // =========================================================

  void showMessage(String message, Color color) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // =========================================================
  // BOTTOM NAVIGATION
  // =========================================================

  void onItemTapped(int index) {
    if (selectedIndex == index) return;

    setState(() {
      selectedIndex = index;
    });

    switch (index) {
      case 0:
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => const TutorHome(),
          ),
        );
        break;

      case 1:
        break;

      case 2:
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => const TutorTodayClasses(),
          ),
        );
        break;

      case 3:
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => const TutorAddSubject(),
          ),
        );
        break;
    }
  }

  // =========================================================
  // LOGO
  // =========================================================

  Widget buildLogo() {
    return Image.asset(
      "assets/images/logo.png",
      height: 34,
      width: 34,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        return Container(
          height: 34,
          width: 34,
          decoration: BoxDecoration(
            color: Colors.teal.shade50,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(
            Icons.school,
            color: Color(0xFF00695C),
            size: 23,
          ),
        );
      },
    );
  }

  // =========================================================
  // COURSE PLAN DETAILS
  // =========================================================

  Widget buildCoursePlanSection(dynamic req) {
    final bool hasPlan = getBool(req["has_course_plan"]);

    final String planType = getString(
      req["plan_type"],
      "Normal",
    );

    final int originalDuration = getInt(
      req["original_duration_weeks"],
    );

    final int originalClasses = getInt(
      req["original_classes_per_week"],
    );

    final int requestedDuration = getInt(
      req["requested_duration_weeks"],
    );

    final int requestedClasses = getInt(
      req["requested_classes_per_week"],
    );

    final int totalClasses = getInt(
      req["total_classes"],
    );

    final int standardDuration = getInt(
      req["standard_duration_weeks"],
    );

    final int standardClasses = getInt(
      req["standard_classes_per_week"],
    );

    final String planStatus = getString(
      req["plan_status"],
      "Not applicable",
    );

    final String startDate = formatDate(
      req["plan_start_date"],
    );

    final String targetDate = formatDate(
      req["target_end_date"],
    );

    final bool accelerated =
        planType.toLowerCase() == "accelerated";

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accelerated
            ? Colors.orange.shade50
            : Colors.teal.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accelerated
              ? Colors.orange.shade200
              : Colors.teal.shade100,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.menu_book_outlined,
                color: accelerated
                    ? Colors.deepOrange
                    : primaryColor,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  "Course Plan Details",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: accelerated
                      ? Colors.orange.shade100
                      : Colors.teal.shade100,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  planType,
                  style: TextStyle(
                    color: accelerated
                        ? Colors.deepOrange.shade800
                        : Colors.teal.shade800,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          if (hasPlan) ...[
            _detailRow(
              icon: Icons.history,
              label: "Original Duration",
              value: "$originalDuration Weeks",
            ),

            const SizedBox(height: 9),

            _detailRow(
              icon: Icons.calendar_view_week,
              label: "Original Classes / Week",
              value: "$originalClasses",
            ),

            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),

            _detailRow(
              icon: Icons.timelapse,
              label: "Requested Duration",
              value: "$requestedDuration Weeks",
            ),

            const SizedBox(height: 9),

            _detailRow(
              icon: Icons.event_available,
              label: "Classes / Week",
              value: "$requestedClasses",
            ),

            const SizedBox(height: 9),

            _detailRow(
              icon: Icons.school_outlined,
              label: "Total Classes",
              value: "$totalClasses Classes",
            ),

            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1),
            ),

            _detailRow(
              icon: Icons.play_circle_outline,
              label: "Plan Start Date",
              value: startDate,
            ),

            const SizedBox(height: 9),

            _detailRow(
              icon: Icons.flag_outlined,
              label: "Target End Date",
              value: targetDate,
            ),

            const SizedBox(height: 9),

            _detailRow(
              icon: Icons.info_outline,
              label: "Plan Status",
              value: planStatus,
            ),
          ] else ...[
            _detailRow(
              icon: Icons.timelapse,
              label: "Standard Duration",
              value: standardDuration > 0
                  ? "$standardDuration Weeks"
                  : "N/A",
            ),

            const SizedBox(height: 9),

            _detailRow(
              icon: Icons.event_available,
              label: "Standard Classes / Week",
              value: standardClasses > 0
                  ? "$standardClasses"
                  : "N/A",
            ),

            const SizedBox(height: 8),

            Text(
              "This request does not have a separate course plan.",
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade700,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // =========================================================
  // SELECTED WEEKLY SLOTS
  // =========================================================

  Widget buildSelectedSlots(dynamic req) {
    final slots = getList(req["slots"]);

    if (slots.isEmpty) {
      return _detailRow(
        icon: Icons.access_time,
        label: "Selected Schedule",
        value: "${getString(req["day"])} - ${formatTime(req["time"])}",
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.blue.shade100,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.calendar_month,
                color: Colors.blue.shade700,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Student's Selected Weekly Slots (${slots.length})",
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          ...List.generate(slots.length, (index) {
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(
                horizontal: 11,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: Colors.blue.shade100,
                    child: Text(
                      "${index + 1}",
                      style: TextStyle(
                        color: Colors.blue.shade800,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      formatSlot(slots[index]),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // =========================================================
  // REQUEST CARD
  // =========================================================

  Widget buildRequestCard(dynamic req) {
    if (req is! Map) {
      return const SizedBox.shrink();
    }

    final int requestId = getInt(req["request_id"]);

    final int studentId = getInt(req["student_id"]);

    final String studentName = getString(
      req["student_name"],
      "Student Name",
    );

    final String studentEmail = getString(
      req["student_email"],
      "Not provided",
    );

    final String studentPhone = getString(
      req["student_phone"],
      "Not provided",
    );

    final String courseName = getString(
      req["course_name"],
      "Subject",
    );

    final String requestDate = formatDate(
      req["request_date"],
    );

    final String classDate = formatDate(
      req["class_date"],
    );

    final String requestType = getString(
      req["request_type"],
      "Normal",
    );

    final int requestGroupId = getInt(
      req["request_group_id"],
    );

    final int tutorSequence = getInt(
      req["tutor_sequence"],
    );

    final String responseDeadline = formatDate(
      req["response_deadline"],
    );

    final bool isProcessing =
        processingRequestId == requestId;

    final bool accelerated =
        getString(req["plan_type"], "Normal").toLowerCase() ==
            "accelerated";

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // =============================================
          // STUDENT HEADER
          // =============================================

          Row(
            children: [
              Container(
                height: 45,
                width: 45,
                decoration: BoxDecoration(
                  color: primaryColor,
                  borderRadius: BorderRadius.circular(25),
                ),
                child: const Icon(
                  Icons.person,
                  color: Colors.white,
                  size: 24,
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      studentName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      "Teaching Request",
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.teal.shade50,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    courseName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF00695C),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 13),
            child: Divider(height: 1),
          ),

          // =============================================
          // REQUEST INFORMATION
          // =============================================

          const Text(
            "Request Information",
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),

          const SizedBox(height: 12),

          _detailRow(
            icon: Icons.numbers,
            label: "Request ID",
            value: "$requestId",
          ),

          const SizedBox(height: 9),

          _detailRow(
            icon: Icons.groups_outlined,
            label: "Request Group ID",
            value: requestGroupId > 0
                ? "$requestGroupId"
                : "N/A",
          ),

          const SizedBox(height: 9),

          _detailRow(
            icon: Icons.format_list_numbered,
            label: "Tutor Sequence",
            value: tutorSequence > 0
                ? "$tutorSequence"
                : "N/A",
          ),

          const SizedBox(height: 9),

          _detailRow(
            icon: Icons.mail_outline,
            label: "Requested On",
            value: requestDate,
          ),

          const SizedBox(height: 9),

          _detailRow(
            icon: Icons.calendar_today_outlined,
            label: "First Class Date",
            value: classDate,
          ),

          const SizedBox(height: 9),

          _detailRow(
            icon: Icons.category_outlined,
            label: "Request Type",
            value: requestType,
          ),

          const SizedBox(height: 9),

          _detailRow(
            icon: Icons.hourglass_bottom,
            label: "Response Deadline",
            value: responseDeadline,
          ),

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 13),
            child: Divider(height: 1),
          ),

          // =============================================
          // STUDENT CONTACT INFORMATION
          // =============================================

          const Text(
            "Student Information",
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),

          const SizedBox(height: 12),

          _detailRow(
            icon: Icons.email_outlined,
            label: "Email",
            value: studentEmail,
          ),

          const SizedBox(height: 9),

          _detailRow(
            icon: Icons.phone_outlined,
            label: "Phone",
            value: studentPhone,
          ),

          const SizedBox(height: 15),

          // =============================================
          // LEARNING INFORMATION
          // =============================================

          const Text(
            "Learning Information",
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),

          const SizedBox(height: 12),

          _detailRow(
            icon: Icons.cast_for_education,
            label: "Learning Mode",
            value: getString(req["learning_mode"]),
          ),

          const SizedBox(height: 9),

          _detailRow(
            icon: Icons.timelapse,
            label: "Learning Duration",
            value: "${getString(req["learning_duration"])} "
                "${getString(req["learning_duration_unit"], "")}".trim(),
          ),

          const SizedBox(height: 15),

          // =============================================
          // WEEKLY SCHEDULE
          // =============================================

          buildSelectedSlots(req),

          const SizedBox(height: 15),

          // =============================================
          // COURSE PLAN
          // =============================================

          buildCoursePlanSection(req),

          const SizedBox(height: 16),

          // =============================================
          // VIEW STUDENT PROFILE
          // =============================================

          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                  color: Colors.grey.shade300,
                ),
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: isProcessing
                  ? null
                  : () {
                      if (studentId <= 0) {
                        showMessage(
                          "Student information not found",
                          Colors.red,
                        );
                        return;
                      }

                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TutorStudentProfile(
                            studentId: studentId,
                          ),
                        ),
                      );
                    },
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.person_outline,
                    color: primaryColor,
                    size: 18,
                  ),
                  SizedBox(width: 6),
                  Text(
                    "View Student Profile",
                    style: TextStyle(
                      color: primaryColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // =============================================
          // ACCEPT AND REJECT BUTTONS
          // =============================================

          Row(
            children: [
              // ACCEPT BUTTON

              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    disabledBackgroundColor: Colors.grey.shade300,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      vertical: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: processingRequestId != null
                      ? null
                      : () => acceptRequest(requestId),
                  child: isProcessing
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.check,
                              color: Colors.white,
                              size: 16,
                            ),
                            SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                "Accept Request",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),

              const SizedBox(width: 10),

              // REJECT BUTTON

              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(
                      color: Colors.redAccent,
                    ),
                    padding: const EdgeInsets.symmetric(
                      vertical: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: processingRequestId != null
                      ? null
                      : () => rejectRequest(requestId),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.close,
                        color: Colors.redAccent,
                        size: 16,
                      ),
                      SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          "Decline",
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // =========================================================
  // DETAIL ROW
  // =========================================================

  Widget _detailRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 18,
          color: Colors.grey.shade600,
        ),

        const SizedBox(width: 8),

        Expanded(
          flex: 5,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade600,
            ),
          ),
        ),

        const SizedBox(width: 8),

        Expanded(
          flex: 5,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
        ),
      ],
    );
  }

  // =========================================================
  // EMPTY REQUESTS VIEW
  // =========================================================

  Widget buildEmptyView() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(
          height: MediaQuery.of(context).size.height * 0.30,
        ),

        Center(
          child: Column(
            children: [
              Icon(
                Icons.inbox_outlined,
                size: 60,
                color: Colors.grey.shade400,
              ),

              const SizedBox(height: 12),

              Text(
                "No pending requests found",
                style: TextStyle(
                  fontSize: 15,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w600,
                ),
              ),

              const SizedBox(height: 5),

              Text(
                "New student requests will appear here.",
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade500,
                ),
              ),

              const SizedBox(height: 15),

              TextButton.icon(
                onPressed: () => fetchRequests(),
                icon: const Icon(
                  Icons.refresh,
                  color: primaryColor,
                ),
                label: const Text(
                  "Refresh Requests",
                  style: TextStyle(
                    color: primaryColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,

      // =====================================================
      // APP BAR
      // =====================================================

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,

        leading: Builder(
          builder: (context) {
            return IconButton(
              icon: const Icon(
                Icons.menu,
                color: Colors.black87,
              ),
              onPressed: () {
                Scaffold.of(context).openDrawer();
              },
            );
          },
        ),

        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            buildLogo(),

            const SizedBox(width: 8),

            const Text(
              "House of Tutor",
              style: TextStyle(
                color: Colors.black87,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),

        actions: [
          IconButton(
            tooltip: "Notifications",
            icon: const Icon(
              Icons.notifications_none,
              color: Colors.black87,
              size: 27,
            ),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const TutorNotification(),
                ),
              );
            },
          ),
        ],
      ),

      drawer: const TutorDrawer(),

      // =====================================================
      // BODY
      // =====================================================

      body: SafeArea(
        child: RefreshIndicator(
          color: primaryColor,
          onRefresh: () => fetchRequests(showLoader: false),

          child: isLoading
              ? const Center(
                  child: CircularProgressIndicator(
                    color: primaryColor,
                  ),
                )
              : requestsList.isEmpty
                  ? buildEmptyView()
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(12),
                      itemCount: requestsList.length,
                      itemBuilder: (context, index) {
                        return buildRequestCard(
                          requestsList[index],
                        );
                      },
                    ),
        ),
      ),

      // =====================================================
      // BOTTOM NAVIGATION
      // =====================================================

      bottomNavigationBar: BottomNavigationBar(
        currentIndex: selectedIndex,
        onTap: onItemTapped,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: primaryColor,
        unselectedItemColor: Colors.grey,

        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_today),
            label: "Schedule",
          ),

          BottomNavigationBarItem(
            icon: Icon(Icons.people_outline),
            label: "Request",
          ),

          BottomNavigationBarItem(
            icon: Icon(Icons.school_outlined),
            label: "Today",
          ),

          BottomNavigationBarItem(
            icon: Icon(Icons.add_circle_outline),
            label: "Subject",
          ),
        ],
      ),
    );
  }
}
