
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';

class TutorNotification extends StatefulWidget {
  const TutorNotification({super.key});

  @override
  State<TutorNotification> createState() => _TutorNotificationState();
}

class _TutorNotificationState extends State<TutorNotification> {
  // =========================================================
  // STATE VARIABLES
  // =========================================================

  bool isLoading = false;

  List<dynamic> notificationsList = [];

  int totalRequests = 0;

  // Prevent multiple clicks on the same request
  int? processingRequestId;

  @override
  void initState() {
    super.initState();
    fetchNotifications();
  }

  // =========================================================
  // DATE FORMAT
  // =========================================================

  String formatDate(dynamic value) {
    if (value == null || value.toString().isEmpty) {
      return "Not available";
    }

    try {
      final date = DateTime.parse(value.toString());

      return "${date.day.toString().padLeft(2, '0')}-"
          "${date.month.toString().padLeft(2, '0')}-"
          "${date.year}";
    } catch (e) {
      return value.toString().split('T')[0];
    }
  }

  // =========================================================
  // FETCH RE-SCHEDULE / PRE-SCHEDULE REQUESTS API
  //
  // INTEGRATION FIX:
  // The updated backend has NO "/api/Tutor/pre-reschedule-requests"
  // route (that would 404). The tutor-side equivalent is:
  //
  //   GET /api/Tutor/notifications
  //
  // which returns:
  //   {
  //     "success": true,
  //     "notifications": [
  //       {
  //         "requestId": 1,
  //         "parentRequestId": 0,
  //         "requestType": "Reschedule" | "Preschedule",
  //         "day": "Monday",
  //         "time": "10:00-11:00",
  //         "classDate": "2026-12-08T00:00:00",
  //         "originalClassDate": "2026-12-01T00:00:00",
  //         "requestDate": "2026-12-04T12:00:00",
  //         "studentName": "Ali Khan",
  //         "courseTitle": "Math"
  //       }
  //     ]
  //   }
  //
  // The card UI below reads snake_case keys, so the response is
  // normalized here (camelCase -> snake_case, courseTitle ->
  // course_name). Accept/Reject already use the correct routes:
  //   PUT /api/Tutor/accept-re-and-pre-schedule-request/{id}
  //   PUT /api/Tutor/reject-re-and-pre-schedule-request/{id}
  // =========================================================

  String _pick(dynamic item, String snakeKey, List<String> camelKeys) {
    if (item is! Map) return "";

    final direct = item[snakeKey];

    if (direct != null) return direct.toString();

    for (final key in camelKeys) {
      final value = item[key];

      if (value != null) return value.toString();
    }

    return "";
  }

  Map<String, dynamic> _normalizeRequest(dynamic item) {
    if (item is! Map) return <String, dynamic>{};

    final courseName =
        _pick(item, "course_name", ["courseTitle", "courseName"]);

    return <String, dynamic>{
      "request_id": _pick(item, "request_id", ["requestId"]),
      "parent_request_id":
          _pick(item, "parent_request_id", ["parentRequestId"]),
      "request_type":
          _pick(item, "request_type", ["requestType"]),
      "course_name": courseName,
      "day": _pick(item, "day", ["day"]),
      "time": _pick(item, "time", ["time"]),
      "class_date": _pick(item, "class_date", ["classDate"]),
      "original_class_date":
          _pick(item, "original_class_date", ["originalClassDate"]),
      "request_date": _pick(item, "request_date", ["requestDate"]),
      "student_name":
          _pick(item, "student_name", ["studentName"]),
      "status": _pick(item, "status", ["status"]),
    };
  }

  Future<void> fetchNotifications() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
    });

    try {
      final response = await ApiClient.get(
        "/api/Tutor/notifications",
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        List<dynamic> rawRequests = [];

        if (decoded is Map) {
          final requests =
              decoded["notifications"] ?? decoded["requests"];

          rawRequests = requests is List ? requests : [];
        } else if (decoded is List) {
          // Fallback if backend ever returns a direct list
          rawRequests = decoded;
        }

        final requests =
            rawRequests.map(_normalizeRequest).toList();

        if (mounted) {
          setState(() {
            notificationsList = requests;

            totalRequests =
                decoded is Map && decoded["totalRequests"] != null
                    ? (decoded["totalRequests"] as num).toInt()
                    : requests.length;
          });
        }
      } else {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "Failed to load requests (${response.statusCode})",
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Error loading requests: $e"),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // =========================================================
  // ACCEPT RE-SCHEDULE / PRE-SCHEDULE REQUEST
  // =========================================================

  Future<void> acceptRequest(int requestId) async {
    if (processingRequestId != null) return;

    setState(() {
      processingRequestId = requestId;
    });

    try {
      final response = await ApiClient.put(
        "/api/Tutor/accept-re-and-pre-schedule-request/$requestId",
        {},
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Request accepted successfully"),
            backgroundColor: Colors.green,
          ),
        );

        await fetchNotifications();
      } else {
        String message = "Failed to accept request";

        try {
          final decoded = jsonDecode(response.body);

          if (decoded is Map && decoded["message"] != null) {
            message = decoded["message"].toString();
          }
        } catch (_) {}

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Error accepting request: $e"),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          processingRequestId = null;
        });
      }
    }
  }

  // =========================================================
  // REJECT RE-SCHEDULE / PRE-SCHEDULE REQUEST
  // =========================================================

  Future<void> rejectRequest(int requestId) async {
    if (processingRequestId != null) return;

    setState(() {
      processingRequestId = requestId;
    });

    try {
      final response = await ApiClient.put(
        "/api/Tutor/reject-re-and-pre-schedule-request/$requestId",
        {},
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Request rejected successfully"),
            backgroundColor: Colors.orange,
          ),
        );

        await fetchNotifications();
      } else {
        String message = "Failed to reject request";

        try {
          final decoded = jsonDecode(response.body);

          if (decoded is Map && decoded["message"] != null) {
            message = decoded["message"].toString();
          }
        } catch (_) {}

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Error rejecting request: $e"),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          processingRequestId = null;
        });
      }
    }
  }

  // =========================================================
  // DETAIL ROW
  // =========================================================

  Widget detailRow({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: Colors.grey.shade600,
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              color: Colors.grey,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              value.isEmpty ? "Not available" : value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // NOTIFICATION CARD
  // =========================================================

  Widget buildNotificationCard(dynamic item) {
    // Backend uses snake_case fields

    final int requestId =
        int.tryParse(item["request_id"]?.toString() ?? "0") ?? 0;

    final String requestType =
        item["request_type"]?.toString() ?? "Reschedule";

    final String courseTitle =
        item["course_name"]?.toString() ?? "Course";

    final String studentName =
        item["student_name"]?.toString() ?? "Student";

    final String day =
        item["day"]?.toString() ?? "";

    final String time =
        item["time"]?.toString() ?? "";

    // Newly selected class date
    final String newClassDate =
        formatDate(item["class_date"]);

    // Original class date
    final String originalClassDate =
        formatDate(item["original_class_date"]);

    final String requestDate =
        formatDate(item["request_date"]);

    final bool isReschedule =
        requestType.toLowerCase() == "reschedule";

    final bool isProcessing =
        processingRequestId == requestId;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // =========================================
          // REQUEST TYPE
          // =========================================

          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: isReschedule
                  ? Colors.orange.shade50
                  : Colors.purple.shade50,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.calendar_month,
                  size: 14,
                  color: isReschedule
                      ? Colors.orange.shade800
                      : Colors.purple.shade700,
                ),
                const SizedBox(width: 5),
                Text(
                  requestType,
                  style: TextStyle(
                    color: isReschedule
                        ? Colors.orange.shade800
                        : Colors.purple.shade700,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // =========================================
          // COURSE NAME
          // =========================================

          Text(
            courseTitle,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),

          const SizedBox(height: 6),

          // =========================================
          // STUDENT NAME
          // =========================================

          Row(
            children: [
              Icon(
                Icons.person_outline,
                size: 16,
                color: Colors.grey.shade600,
              ),
              const SizedBox(width: 6),
              Text(
                studentName,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.grey.shade700,
                ),
              ),
            ],
          ),

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1),
          ),

          // =========================================
          // ORIGINAL CLASS DATE
          // =========================================

          detailRow(
            icon: Icons.event_busy_outlined,
            title: "ORIGINAL DATE",
            value: originalClassDate,
          ),

          const SizedBox(height: 8),

          // =========================================
          // NEW CLASS DATE
          // =========================================

          detailRow(
            icon: Icons.event_available_outlined,
            title: "NEW DATE",
            value: newClassDate,
          ),

          const SizedBox(height: 8),

          // =========================================
          // DAY AND TIME
          // =========================================

          detailRow(
            icon: Icons.access_time_outlined,
            title: "DAY & TIME",
            value: "$day, $time",
          ),

          const SizedBox(height: 8),

          // =========================================
          // REQUEST DATE
          // =========================================

          detailRow(
            icon: Icons.notifications_active_outlined,
            title: "REQUESTED ON",
            value: requestDate,
          ),

          const SizedBox(height: 16),

          // =========================================
          // ACCEPT AND REJECT BUTTONS
          // =========================================

          if (requestId > 0)
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF009688),
                      disabledBackgroundColor:
                          Colors.teal.shade200,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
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
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Row(
                            mainAxisAlignment:
                                MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.check,
                                color: Colors.white,
                                size: 16,
                              ),
                              SizedBox(width: 4),
                              Text(
                                "Accept",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(
                        color: Colors.redAccent,
                      ),
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: processingRequestId != null
                        ? null
                        : () => rejectRequest(requestId),
                    child: const Row(
                      mainAxisAlignment:
                          MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.close,
                          color: Colors.redAccent,
                          size: 16,
                        ),
                        SizedBox(width: 4),
                        Text(
                          "Reject",
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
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
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,

        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new,
            color: Colors.black87,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),

        title: const Text(
          "Notifications",
          style: TextStyle(
            color: Colors.black87,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),

        actions: [
          IconButton(
            onPressed: fetchNotifications,
            icon: const Icon(
              Icons.refresh,
              color: Colors.black87,
            ),
          ),
        ],
      ),

      body: SafeArea(
        child: isLoading
            ? const Center(
                child: CircularProgressIndicator(
                  color: Color(0xFF009688),
                ),
              )
            : notificationsList.isEmpty
                ? RefreshIndicator(
                    onRefresh: fetchNotifications,
                    child: ListView(
                      physics:
                          const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height:
                              MediaQuery.of(context).size.height * 0.35,
                        ),
                        Center(
                          child: Icon(
                            Icons.notifications_none,
                            size: 55,
                            color: Colors.grey.shade400,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: Text(
                            "No new Re-Schedule or Pre-Schedule requests",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: fetchNotifications,
                    child: ListView.builder(
                      physics:
                          const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(12),
                      itemCount: notificationsList.length + 1,

                      itemBuilder: (context, index) {
                        // Total request count
                        if (index == 0) {
                          return Padding(
                            padding: const EdgeInsets.only(
                              left: 4,
                              right: 4,
                              bottom: 14,
                            ),
                            child: Text(
                              "Pending Requests ($totalRequests)",
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                          );
                        }

                        final item = notificationsList[index - 1];

                        return buildNotificationCard(item);
                      },
                    ),
                  ),
      ),
    );
  }
}