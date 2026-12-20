import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';

class TutorCourseMarkAsDone extends StatefulWidget {
  const TutorCourseMarkAsDone({super.key});

  @override
  State<TutorCourseMarkAsDone> createState() =>
      _TutorCourseMarkAsDoneState();
}

class _TutorCourseMarkAsDoneState extends State<TutorCourseMarkAsDone> {
  // =========================================================
  // COLORS
  // =========================================================

  static const Color primaryColor = Color(0xFF1E8E7E);
  static const Color darkColor = Color(0xFF173B38);
  static const Color backgroundColor = Color(0xFFF4F7F9);
  static const Color textColor = Color(0xFF253238);
  static const Color mutedColor = Color(0xFF78868B);

  // Valid grades (same as the backend)
  static const List<String> gradeOptions = ['A', 'B', 'C', 'D', 'F'];

  // =========================================================
  // STATE VARIABLES
  // =========================================================

  bool isLoading = false;
  bool isSubmitting = false;

  // The course currently being finalized (shows a spinner on it only)
  String? submittingKey;

  List<dynamic> coursesList = [];

  @override
  void initState() {
    super.initState();
    fetchCoursesForMarkDone();
  }

  // =========================================================
  // GO BACK
  // Tries the local navigator first, then the root navigator
  // (needed when this screen is inside a tab / nested navigator).
  // =========================================================

  void _goBack() {
    final localNavigator = Navigator.of(context);

    if (localNavigator.canPop()) {
      localNavigator.pop();
      return;
    }

    final rootNavigator = Navigator.of(context, rootNavigator: true);

    if (rootNavigator.canPop()) {
      rootNavigator.pop();
      return;
    }

    _showMessage(
      'There is no previous screen to go back to.',
      isError: true,
    );
  }

  // =========================================================
  // SAFE HELPERS
  // =========================================================

  dynamic _decodeResponse(String body) {
    try {
      return jsonDecode(body);
    } catch (_) {
      return body;
    }
  }

  String _getErrorMessage(dynamic decoded, String fallback) {
    if (decoded is Map) {
      final message = decoded['message'] ??
          decoded['Message'] ??
          decoded['error'] ??
          decoded['title'];

      if (message != null && message.toString().trim().isNotEmpty) {
        return message.toString();
      }

      final errors = decoded['errors'];

      if (errors is Map) {
        final messages = <String>[];

        for (final value in errors.values) {
          if (value is List) {
            messages.addAll(value.map((e) => e.toString()));
          } else {
            messages.add(value.toString());
          }
        }

        if (messages.isNotEmpty) {
          return messages.join('\n');
        }
      }
    }

    if (decoded is String && decoded.trim().isNotEmpty) {
      return decoded;
    }

    return fallback;
  }

  int _getInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();

    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  double _getDouble(dynamic value) {
    if (value is num) return value.toDouble();

    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  String _getString(dynamic value, [String fallback = '']) {
    if (value == null) return fallback;

    final text = value.toString();

    return text == 'null' ? fallback : text;
  }

  bool _getBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;

    return value?.toString().toLowerCase() == 'true';
  }

  int _getStudentId(Map item) {
    return _getInt(
      item['student_id'] ?? item['studentId'] ?? item['StudentId'],
    );
  }

  int _getCourseId(Map item) {
    return _getInt(
      item['course_id'] ?? item['courseId'] ?? item['CourseId'],
    );
  }

  // =========================================================
  // FETCH COURSES API
  // GET /api/Tutor/my-courses-for-mark-as-done
  // =========================================================

  Future<void> fetchCoursesForMarkDone() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
    });

    try {
      final response = await ApiClient.get(
        "/api/Tutor/my-courses-for-mark-as-done",
      );

      debugPrint("COURSES STATUS: ${response.statusCode}");
      debugPrint("COURSES RESPONSE: ${response.body}");

      if (!mounted) return;

      final decoded = _decodeResponse(
        utf8.decode(response.bodyBytes),
      );

      if (response.statusCode == 200) {
        List<dynamic> result = [];

        if (decoded is List) {
          result = decoded;
        } else if (decoded is Map) {
          final data = decoded['data'] ?? decoded['courses'];

          if (data is List) {
            result = data;
          }
        }

        setState(() {
          coursesList = result;
        });
      } else {
        _showMessage(
          _getErrorMessage(
            decoded,
            "Failed to load courses (${response.statusCode}).",
          ),
          isError: true,
        );
      }
    } catch (e) {
      debugPrint("FETCH COURSES ERROR: $e");

      _showMessage("Error loading courses: $e", isError: true);
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // =========================================================
  // GRADE DIALOG
  //
  // The grade is chosen with buttons (A, B, C, D, F), so:
  //  - no TextEditingController (no red "disposed" error screen)
  //  - the grade is always valid and never empty
  // =========================================================

  Future<void> _showMarkDoneDialog(
    int studentId,
    int courseId,
    String studentName,
    String courseName,
  ) async {
    if (isSubmitting) return;

    String? selectedGrade;

    final String? grade = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              backgroundColor: Colors.white,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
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
                      // ICON + TITLE
                      Row(
                        children: [
                          Container(
                            height: 48,
                            width: 48,
                            decoration: BoxDecoration(
                              color: primaryColor.withOpacity(0.10),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.workspace_premium_outlined,
                              color: primaryColor,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Finalize Course',
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    color: textColor,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Select the final grade',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: mutedColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 18),

                      // STUDENT + COURSE
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: backgroundColor,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              studentName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              courseName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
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
                        'FINAL GRADE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                          color: mutedColor,
                        ),
                      ),

                      const SizedBox(height: 10),

                      // GRADE BUTTONS
                      Row(
                        children: List.generate(gradeOptions.length, (index) {
                          final value = gradeOptions[index];
                          final bool isSelected = selectedGrade == value;

                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: index == gradeOptions.length - 1
                                    ? 0
                                    : 8,
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () {
                                  setDialogState(() {
                                    selectedGrade = value;
                                  });
                                },
                                child: AnimatedContainer(
                                  duration:
                                      const Duration(milliseconds: 150),
                                  height: 50,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? primaryColor
                                        : Colors.white,
                                    borderRadius:
                                        BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSelected
                                          ? primaryColor
                                          : const Color(0xFFDDE5E8),
                                      width: 1.4,
                                    ),
                                  ),
                                  child: Text(
                                    value,
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: isSelected
                                          ? Colors.white
                                          : textColor,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),

                      const SizedBox(height: 16),

                      // INFO
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF7E9),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline,
                              color: Color(0xFFD28A26),
                              size: 18,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'The course can only be finalized after all required classes have been completed.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF6B5B3A),
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 22),

                      // BUTTONS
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
                                  color: Color(0xFFDDE5E8),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton(
                              onPressed: selectedGrade == null
                                  ? null
                                  : () {
                                      Navigator.pop(
                                        dialogContext,
                                        selectedGrade,
                                      );
                                    },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryColor,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor:
                                    const Color(0xFFC9D4D6),
                                elevation: 0,
                                minimumSize: const Size(0, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Finalize Course',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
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

    if (grade == null || !mounted) return;

    // Let the dialog finish closing before the screen updates.
    await Future.delayed(const Duration(milliseconds: 250));

    if (!mounted) return;

    await markCourseDone(studentId, courseId, grade);
  }

  // =========================================================
  // MARK COURSE DONE API
  // POST /api/Tutor/mark-course-done
  // BODY: { "studentId": 1, "courseId": 1, "grade": "A" }
  // =========================================================

  Future<void> markCourseDone(
    int studentId,
    int courseId,
    String grade,
  ) async {
    if (isSubmitting) return;

    if (studentId <= 0 || courseId <= 0) {
      _showMessage(
        "Invalid student or course information.",
        isError: true,
      );
      return;
    }

    final String cleanGrade = grade.trim().toUpperCase();

    if (!gradeOptions.contains(cleanGrade)) {
      _showMessage(
        "Please select a valid grade (A, B, C, D or F).",
        isError: true,
      );
      return;
    }

    if (!mounted) return;

    setState(() {
      isSubmitting = true;
      submittingKey = "$studentId-$courseId";
    });

    try {
      final requestBody = {
        "studentId": studentId,
        "courseId": courseId,
        "grade": cleanGrade,
      };

      debugPrint("MARK COURSE DONE REQUEST: $requestBody");

      final response = await ApiClient.post(
        "/api/Tutor/mark-course-done",
        requestBody,
      );

      debugPrint("MARK COURSE DONE STATUS: ${response.statusCode}");
      debugPrint("MARK COURSE DONE RESPONSE: ${response.body}");

      if (!mounted) return;

      final decoded = _decodeResponse(
        utf8.decode(response.bodyBytes),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final Map result = decoded is Map ? decoded : {};

        final String message = _getErrorMessage(
          decoded,
          "Course finalized successfully.",
        );

        final double totalHours = _getDouble(
          result['totalHours'] ?? result['total_hours'],
        );

        final double hourlyRate = _getDouble(
          result['hourlyRate'] ?? result['hourly_rate'],
        );

        final double totalFee = _getDouble(
          result['totalFee'] ?? result['total_fee'],
        );

        final int completedClasses = _getInt(
          result['completed_classes'] ?? result['completedClasses'],
        );

        final int totalClasses = _getInt(
          result['total_classes'] ?? result['totalClasses'],
        );

        final String savedGrade = _getString(
          result['grade'],
          cleanGrade,
        );

        // Refresh the list so the saved grade shows on the card.
        await fetchCoursesForMarkDone();

        if (!mounted) return;

        await _showCompletionResult(
          message: message,
          grade: savedGrade,
          completedClasses: completedClasses,
          totalClasses: totalClasses,
          totalHours: totalHours,
          hourlyRate: hourlyRate,
          totalFee: totalFee,
        );
      } else {
        final String message = _getErrorMessage(
          decoded,
          "Failed to finalize course (${response.statusCode}).",
        );

        _showBackendValidationError(message, decoded);
      }
    } catch (e) {
      debugPrint("MARK COURSE DONE ERROR: $e");

      _showMessage("Error finalizing course: $e", isError: true);
    } finally {
      if (mounted) {
        setState(() {
          isSubmitting = false;
          submittingKey = null;
        });
      }
    }
  }

  // =========================================================
  // BACKEND VALIDATION ERROR DETAILS
  // =========================================================

  void _showBackendValidationError(String message, dynamic decoded) {
    String details = message;

    if (decoded is Map) {
      final int completed = _getInt(decoded['completed_classes']);
      final int required = _getInt(decoded['required_classes']);
      final int remaining = _getInt(decoded['remaining_classes']);

      if (decoded.containsKey('remaining_classes')) {
        details += "\n\nCompleted Classes: $completed"
            "\nRequired Classes: $required"
            "\nRemaining Classes: $remaining";
      }
    }

    _showMessage(details, isError: true, duration: 6);
  }

  // =========================================================
  // SUCCESS RESULT DIALOG
  // =========================================================

  Future<void> _showCompletionResult({
    required String message,
    required String grade,
    required int completedClasses,
    required int totalClasses,
    required double totalHours,
    required double hourlyRate,
    required double totalFee,
  }) async {
    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.white,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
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
                  Center(
                    child: Container(
                      height: 62,
                      width: 62,
                      decoration: BoxDecoration(
                        color: primaryColor.withOpacity(0.10),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_circle_rounded,
                        color: primaryColor,
                        size: 36,
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  const Center(
                    child: Text(
                      'Course Finalized',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                  ),

                  const SizedBox(height: 6),

                  Center(
                    child: Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: mutedColor,
                        height: 1.4,
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),

                  Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: backgroundColor,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        _resultRow('Final Grade', grade),
                        const Divider(height: 20),
                        _resultRow(
                          'Completed Classes',
                          totalClasses > 0
                              ? '$completedClasses / $totalClasses'
                              : '$completedClasses',
                        ),
                        const Divider(height: 20),
                        _resultRow(
                          'Teaching Hours',
                          '${totalHours.toStringAsFixed(2)} hrs',
                        ),
                        const Divider(height: 20),
                        _resultRow(
                          'Hourly Rate',
                          'Rs. ${hourlyRate.toStringAsFixed(2)}',
                        ),
                        const Divider(height: 20),
                        _resultRow(
                          'Total Course Fee',
                          'Rs. ${totalFee.toStringAsFixed(2)}',
                          isHighlighted: true,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(dialogContext);
                      },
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
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _resultRow(
    String title,
    String value, {
    bool isHighlighted = false,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              color: mutedColor,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value,
              style: TextStyle(
                fontSize: isHighlighted ? 15 : 13,
                color: isHighlighted ? primaryColor : textColor,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // =========================================================
  // SNACKBAR
  // =========================================================

  void _showMessage(
    String message, {
    required bool isError,
    int duration = 4,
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
          duration: Duration(seconds: duration),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          margin: const EdgeInsets.all(14),
        ),
      );
  }

  // =========================================================
  // SMALL HELPERS
  // =========================================================

  String _getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));

    if (parts.isEmpty || parts.first.isEmpty) return "S";

    if (parts.length >= 2) {
      return "${parts[0][0]}${parts[1][0]}".toUpperCase();
    }

    return parts[0][0].toUpperCase();
  }

  String _formatDate(String value) {
    if (value.isEmpty) return "";

    try {
      final date = DateTime.parse(
        value.length >= 10 ? value.substring(0, 10) : value,
      );

      return "${date.day.toString().padLeft(2, '0')}/"
          "${date.month.toString().padLeft(2, '0')}/"
          "${date.year}";
    } catch (_) {
      return value;
    }
  }

  int get _completedCount => coursesList
      .where((e) =>
          e is Map &&
          _getBool(
            e['is_completed'] ?? e['isCompleted'] ?? e['IsCompleted'],
          ))
      .length;

  // =========================================================
  // SUMMARY HEADER
  // =========================================================

  Widget _buildSummary() {
    final int total = coursesList.length;
    final int completed = _completedCount;
    final int active = total - completed;

    Widget item(String label, int value, IconData icon) {
      return Expanded(
        child: Row(
          children: [
            Container(
              height: 38,
              width: 38,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.16),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 9),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$value',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.8),
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF173D45), Color(0xFF1E8E7E)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withOpacity(0.20),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          item('Total', total, Icons.menu_book_rounded),
          item('Active', active, Icons.hourglass_top_rounded),
          item('Completed', completed, Icons.verified_rounded),
        ],
      ),
    );
  }

  // =========================================================
  // COURSE CARD
  // =========================================================

  Widget _buildCourseCard(dynamic data) {
    if (data is! Map) {
      return const SizedBox.shrink();
    }

    final Map item = data;

    final int studentId = _getStudentId(item);
    final int courseId = _getCourseId(item);

    final String studentName = _getString(
      item['student_name'] ?? item['studentName'] ?? item['StudentName'],
      "Student Name",
    );

    final String courseName = _getString(
      item['course_name'] ?? item['courseName'] ?? item['CourseName'],
      "Course Name",
    );

    final bool isCompleted = _getBool(
      item['is_completed'] ?? item['isCompleted'] ?? item['IsCompleted'],
    );

    final String grade = _getString(item['grade'] ?? item['Grade']);

    final String formattedDate = _formatDate(
      _getString(
        item['completed_date'] ??
            item['completedDate'] ??
            item['CompletedDate'],
      ),
    );

    final bool thisSubmitting =
        isSubmitting && submittingKey == "$studentId-$courseId";

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE9EEF0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // STUDENT + STATUS
          Row(
            children: [
              Container(
                height: 48,
                width: 48,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1E8E7E), Color(0xFF4F46E5)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Center(
                  child: Text(
                    _getInitials(studentName),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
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
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(
                          Icons.menu_book_outlined,
                          size: 14,
                          color: mutedColor,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            courseName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: mutedColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 6),

              _buildStatusBadge(isCompleted),
            ],
          ),

          // GRADE + DATE (completed courses)
          if (isCompleted &&
              (grade.isNotEmpty || formattedDate.isNotEmpty)) ...[
            const SizedBox(height: 13),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (grade.isNotEmpty)
                  _buildInfoChip(
                    icon: Icons.workspace_premium_outlined,
                    text: "Grade: $grade",
                    background: const Color(0xFFFFF6E0),
                    foreground: const Color(0xFFB7791F),
                  ),
                if (formattedDate.isNotEmpty)
                  _buildInfoChip(
                    icon: Icons.event_available_outlined,
                    text: "Done: $formattedDate",
                    background: const Color(0xFFE6F4F1),
                    foreground: const Color(0xFF00695C),
                  ),
              ],
            ),
          ],

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Color(0xFFEDF1F2)),
          ),

          // ACTION
          if (isCompleted)
            Container(
              width: double.infinity,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFE6F4F1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      color: Color(0xFF00695C),
                      size: 18,
                    ),
                    SizedBox(width: 7),
                    Text(
                      "Course Completed",
                      style: TextStyle(
                        color: Color(0xFF00695C),
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: isSubmitting || studentId <= 0 || courseId <= 0
                    ? null
                    : () => _showMarkDoneDialog(
                          studentId,
                          courseId,
                          studentName,
                          courseName,
                        ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFC9D4D6),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: thisSubmitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.task_alt_rounded, size: 18),
                            SizedBox(width: 7),
                            Text(
                              "Complete Course",
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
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
  }

  Widget _buildStatusBadge(bool isCompleted) {
    final Color color =
        isCompleted ? const Color(0xFF00695C) : const Color(0xFFD28A26);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isCompleted
            ? const Color(0xFFE6F4F1)
            : const Color(0xFFFFF6E5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isCompleted ? Icons.check_circle : Icons.hourglass_top_rounded,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            isCompleted ? "Completed" : "Active",
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoChip({
    required IconData icon,
    required String text,
    required Color background,
    required Color foreground,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: foreground,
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
        padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 35),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 90,
              width: 90,
              decoration: BoxDecoration(
                color: primaryColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(26),
              ),
              child: const Icon(
                Icons.menu_book_outlined,
                size: 44,
                color: primaryColor,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              "No courses found",
              style: TextStyle(
                fontSize: 17,
                color: textColor,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              "Your students' courses will appear here.",
              style: TextStyle(fontSize: 12, color: mutedColor),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: fetchCoursesForMarkDone,
              icon: const Icon(Icons.refresh),
              label: const Text("Refresh"),
              style: OutlinedButton.styleFrom(
                foregroundColor: primaryColor,
                side: const BorderSide(color: primaryColor),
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

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.white,
        centerTitle: true,
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: textColor,
            size: 19,
          ),
          onPressed: _goBack,
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/images/logo.png',
              height: 28,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.school_rounded,
                color: primaryColor,
                size: 26,
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              "House of Tutor",
              style: TextStyle(
                color: primaryColor,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: isLoading ? null : fetchCoursesForMarkDone,
            icon: const Icon(Icons.refresh_rounded, color: primaryColor),
          ),
        ],
      ),
      body: SafeArea(
        child: isLoading
            ? const Center(
                child: CircularProgressIndicator(color: primaryColor),
              )
            : RefreshIndicator(
                color: primaryColor,
                onRefresh: fetchCoursesForMarkDone,
                child: coursesList.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(
                            height:
                                MediaQuery.of(context).size.height * 0.6,
                            child: _buildEmptyState(),
                          ),
                        ],
                      )
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                        children: [
                          const Text(
                            "Mark Course Status",
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            "Finalize a course after all required classes are completed.",
                            style: TextStyle(
                              fontSize: 12.5,
                              color: mutedColor,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _buildSummary(),
                          const SizedBox(height: 20),
                          ...coursesList.map(_buildCourseCard),
                        ],
                      ),
              ),
      ),
    );
  }
}




























// import 'dart:convert';

// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/services/api_client.dart';

// class TutorCourseMarkAsDone extends StatefulWidget {
//   const TutorCourseMarkAsDone({super.key});

//   @override
//   State<TutorCourseMarkAsDone> createState() =>
//       _TutorCourseMarkAsDoneState();
// }

// class _TutorCourseMarkAsDoneState extends State<TutorCourseMarkAsDone> {
//   // =========================================================
//   // COLORS
//   // =========================================================

//   static const Color primaryColor = Color(0xFF1E8E7E);
//   static const Color darkColor = Color(0xFF173B38);
//   static const Color backgroundColor = Color(0xFFF4F7F9);
//   static const Color textColor = Color(0xFF253238);
//   static const Color mutedColor = Color(0xFF78868B);

//   // Valid grades (same as the backend)
//   static const List<String> gradeOptions = ['A', 'B', 'C', 'D', 'F'];

//   // =========================================================
//   // STATE VARIABLES
//   // =========================================================

//   bool isLoading = false;
//   bool isSubmitting = false;

//   // The course currently being finalized (shows a spinner on it only)
//   String? submittingKey;

//   List<dynamic> coursesList = [];

//   @override
//   void initState() {
//     super.initState();
//     fetchCoursesForMarkDone();
//   }

//   // =========================================================
//   // SAFE HELPERS
//   // =========================================================

//   dynamic _decodeResponse(String body) {
//     try {
//       return jsonDecode(body);
//     } catch (_) {
//       return body;
//     }
//   }

//   String _getErrorMessage(dynamic decoded, String fallback) {
//     if (decoded is Map) {
//       final message = decoded['message'] ??
//           decoded['Message'] ??
//           decoded['error'] ??
//           decoded['title'];

//       if (message != null && message.toString().trim().isNotEmpty) {
//         return message.toString();
//       }

//       final errors = decoded['errors'];

//       if (errors is Map) {
//         final messages = <String>[];

//         for (final value in errors.values) {
//           if (value is List) {
//             messages.addAll(value.map((e) => e.toString()));
//           } else {
//             messages.add(value.toString());
//           }
//         }

//         if (messages.isNotEmpty) {
//           return messages.join('\n');
//         }
//       }
//     }

//     if (decoded is String && decoded.trim().isNotEmpty) {
//       return decoded;
//     }

//     return fallback;
//   }

//   int _getInt(dynamic value) {
//     if (value is int) return value;
//     if (value is num) return value.toInt();

//     return int.tryParse(value?.toString() ?? '') ?? 0;
//   }

//   double _getDouble(dynamic value) {
//     if (value is num) return value.toDouble();

//     return double.tryParse(value?.toString() ?? '') ?? 0.0;
//   }

//   String _getString(dynamic value, [String fallback = '']) {
//     if (value == null) return fallback;

//     final text = value.toString();

//     return text == 'null' ? fallback : text;
//   }

//   bool _getBool(dynamic value) {
//     if (value is bool) return value;
//     if (value is num) return value != 0;

//     return value?.toString().toLowerCase() == 'true';
//   }

//   int _getStudentId(Map item) {
//     return _getInt(
//       item['student_id'] ?? item['studentId'] ?? item['StudentId'],
//     );
//   }

//   int _getCourseId(Map item) {
//     return _getInt(
//       item['course_id'] ?? item['courseId'] ?? item['CourseId'],
//     );
//   }

//   // =========================================================
//   // FETCH COURSES API
//   // GET /api/Tutor/my-courses-for-mark-as-done
//   // =========================================================

//   Future<void> fetchCoursesForMarkDone() async {
//     if (!mounted) return;

//     setState(() {
//       isLoading = true;
//     });

//     try {
//       final response = await ApiClient.get(
//         "/api/Tutor/my-courses-for-mark-as-done",
//       );

//       debugPrint("COURSES STATUS: ${response.statusCode}");
//       debugPrint("COURSES RESPONSE: ${response.body}");

//       if (!mounted) return;

//       final decoded = _decodeResponse(
//         utf8.decode(response.bodyBytes),
//       );

//       if (response.statusCode == 200) {
//         List<dynamic> result = [];

//         if (decoded is List) {
//           result = decoded;
//         } else if (decoded is Map) {
//           final data = decoded['data'] ?? decoded['courses'];

//           if (data is List) {
//             result = data;
//           }
//         }

//         setState(() {
//           coursesList = result;
//         });
//       } else {
//         _showMessage(
//           _getErrorMessage(
//             decoded,
//             "Failed to load courses (${response.statusCode}).",
//           ),
//           isError: true,
//         );
//       }
//     } catch (e) {
//       debugPrint("FETCH COURSES ERROR: $e");

//       _showMessage("Error loading courses: $e", isError: true);
//     } finally {
//       if (mounted) {
//         setState(() {
//           isLoading = false;
//         });
//       }
//     }
//   }

//   // =========================================================
//   // GRADE DIALOG
//   //
//   // The grade is chosen with buttons (A, B, C, D, F), so:
//   //  - no TextEditingController (no red "disposed" error screen)
//   //  - the grade is always valid and never empty
//   // =========================================================

//   Future<void> _showMarkDoneDialog(
//     int studentId,
//     int courseId,
//     String studentName,
//     String courseName,
//   ) async {
//     if (isSubmitting) return;

//     String? selectedGrade;

//     final String? grade = await showDialog<String>(
//       context: context,
//       builder: (dialogContext) {
//         return StatefulBuilder(
//           builder: (context, setDialogState) {
//             return Dialog(
//               backgroundColor: Colors.white,
//               insetPadding: const EdgeInsets.symmetric(
//                 horizontal: 16,
//                 vertical: 24,
//               ),
//               shape: RoundedRectangleBorder(
//                 borderRadius: BorderRadius.circular(22),
//               ),
//               child: ConstrainedBox(
//                 constraints: const BoxConstraints(maxWidth: 440),
//                 child: SingleChildScrollView(
//                   padding: const EdgeInsets.all(22),
//                   child: Column(
//                     mainAxisSize: MainAxisSize.min,
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       // ICON + TITLE
//                       Row(
//                         children: [
//                           Container(
//                             height: 48,
//                             width: 48,
//                             decoration: BoxDecoration(
//                               color: primaryColor.withOpacity(0.10),
//                               borderRadius: BorderRadius.circular(14),
//                             ),
//                             child: const Icon(
//                               Icons.workspace_premium_outlined,
//                               color: primaryColor,
//                               size: 26,
//                             ),
//                           ),
//                           const SizedBox(width: 12),
//                           const Expanded(
//                             child: Column(
//                               crossAxisAlignment: CrossAxisAlignment.start,
//                               children: [
//                                 Text(
//                                   'Finalize Course',
//                                   style: TextStyle(
//                                     fontSize: 19,
//                                     fontWeight: FontWeight.w800,
//                                     color: textColor,
//                                   ),
//                                 ),
//                                 SizedBox(height: 2),
//                                 Text(
//                                   'Select the final grade',
//                                   style: TextStyle(
//                                     fontSize: 12,
//                                     color: mutedColor,
//                                   ),
//                                 ),
//                               ],
//                             ),
//                           ),
//                         ],
//                       ),

//                       const SizedBox(height: 18),

//                       // STUDENT + COURSE
//                       Container(
//                         width: double.infinity,
//                         padding: const EdgeInsets.all(13),
//                         decoration: BoxDecoration(
//                           color: backgroundColor,
//                           borderRadius: BorderRadius.circular(13),
//                         ),
//                         child: Column(
//                           crossAxisAlignment: CrossAxisAlignment.start,
//                           children: [
//                             Text(
//                               studentName,
//                               maxLines: 1,
//                               overflow: TextOverflow.ellipsis,
//                               style: const TextStyle(
//                                 fontSize: 14,
//                                 fontWeight: FontWeight.w700,
//                                 color: textColor,
//                               ),
//                             ),
//                             const SizedBox(height: 3),
//                             Text(
//                               courseName,
//                               maxLines: 2,
//                               overflow: TextOverflow.ellipsis,
//                               style: const TextStyle(
//                                 fontSize: 12,
//                                 color: mutedColor,
//                               ),
//                             ),
//                           ],
//                         ),
//                       ),

//                       const SizedBox(height: 20),

//                       const Text(
//                         'FINAL GRADE',
//                         style: TextStyle(
//                           fontSize: 10,
//                           fontWeight: FontWeight.w800,
//                           letterSpacing: 1,
//                           color: mutedColor,
//                         ),
//                       ),

//                       const SizedBox(height: 10),

//                       // GRADE BUTTONS
//                       Row(
//                         children: List.generate(gradeOptions.length, (index) {
//                           final value = gradeOptions[index];
//                           final bool isSelected = selectedGrade == value;

//                           return Expanded(
//                             child: Padding(
//                               padding: EdgeInsets.only(
//                                 right: index == gradeOptions.length - 1
//                                     ? 0
//                                     : 8,
//                               ),
//                               child: InkWell(
//                                 borderRadius: BorderRadius.circular(12),
//                                 onTap: () {
//                                   setDialogState(() {
//                                     selectedGrade = value;
//                                   });
//                                 },
//                                 child: AnimatedContainer(
//                                   duration:
//                                       const Duration(milliseconds: 150),
//                                   height: 50,
//                                   alignment: Alignment.center,
//                                   decoration: BoxDecoration(
//                                     color: isSelected
//                                         ? primaryColor
//                                         : Colors.white,
//                                     borderRadius:
//                                         BorderRadius.circular(12),
//                                     border: Border.all(
//                                       color: isSelected
//                                           ? primaryColor
//                                           : const Color(0xFFDDE5E8),
//                                       width: 1.4,
//                                     ),
//                                   ),
//                                   child: Text(
//                                     value,
//                                     style: TextStyle(
//                                       fontSize: 18,
//                                       fontWeight: FontWeight.w800,
//                                       color: isSelected
//                                           ? Colors.white
//                                           : textColor,
//                                     ),
//                                   ),
//                                 ),
//                               ),
//                             ),
//                           );
//                         }),
//                       ),

//                       const SizedBox(height: 16),

//                       // INFO
//                       Container(
//                         padding: const EdgeInsets.all(12),
//                         decoration: BoxDecoration(
//                           color: const Color(0xFFFFF7E9),
//                           borderRadius: BorderRadius.circular(12),
//                         ),
//                         child: const Row(
//                           crossAxisAlignment: CrossAxisAlignment.start,
//                           children: [
//                             Icon(
//                               Icons.info_outline,
//                               color: Color(0xFFD28A26),
//                               size: 18,
//                             ),
//                             SizedBox(width: 8),
//                             Expanded(
//                               child: Text(
//                                 'The course can only be finalized after all required classes have been completed.',
//                                 style: TextStyle(
//                                   fontSize: 11.5,
//                                   color: Color(0xFF6B5B3A),
//                                   height: 1.4,
//                                 ),
//                               ),
//                             ),
//                           ],
//                         ),
//                       ),

//                       const SizedBox(height: 22),

//                       // BUTTONS
//                       Row(
//                         children: [
//                           Expanded(
//                             child: OutlinedButton(
//                               onPressed: () {
//                                 Navigator.pop(dialogContext);
//                               },
//                               style: OutlinedButton.styleFrom(
//                                 foregroundColor: mutedColor,
//                                 minimumSize: const Size(0, 48),
//                                 side: const BorderSide(
//                                   color: Color(0xFFDDE5E8),
//                                 ),
//                                 shape: RoundedRectangleBorder(
//                                   borderRadius: BorderRadius.circular(12),
//                                 ),
//                               ),
//                               child: const Text('Cancel'),
//                             ),
//                           ),
//                           const SizedBox(width: 12),
//                           Expanded(
//                             flex: 2,
//                             child: ElevatedButton(
//                               onPressed: selectedGrade == null
//                                   ? null
//                                   : () {
//                                       Navigator.pop(
//                                         dialogContext,
//                                         selectedGrade,
//                                       );
//                                     },
//                               style: ElevatedButton.styleFrom(
//                                 backgroundColor: primaryColor,
//                                 foregroundColor: Colors.white,
//                                 disabledBackgroundColor:
//                                     const Color(0xFFC9D4D6),
//                                 elevation: 0,
//                                 minimumSize: const Size(0, 48),
//                                 padding: const EdgeInsets.symmetric(
//                                   horizontal: 8,
//                                 ),
//                                 shape: RoundedRectangleBorder(
//                                   borderRadius: BorderRadius.circular(12),
//                                 ),
//                               ),
//                               child: const FittedBox(
//                                 fit: BoxFit.scaleDown,
//                                 child: Text(
//                                   'Finalize Course',
//                                   style: TextStyle(
//                                     fontWeight: FontWeight.w800,
//                                   ),
//                                 ),
//                               ),
//                             ),
//                           ),
//                         ],
//                       ),
//                     ],
//                   ),
//                 ),
//               ),
//             );
//           },
//         );
//       },
//     );

//     if (grade == null || !mounted) return;

//     // Let the dialog finish closing before the screen updates.
//     await Future.delayed(const Duration(milliseconds: 250));

//     if (!mounted) return;

//     await markCourseDone(studentId, courseId, grade);
//   }

//   // =========================================================
//   // MARK COURSE DONE API
//   // POST /api/Tutor/mark-course-done
//   // BODY: { "studentId": 1, "courseId": 1, "grade": "A" }
//   // =========================================================

//   Future<void> markCourseDone(
//     int studentId,
//     int courseId,
//     String grade,
//   ) async {
//     if (isSubmitting) return;

//     if (studentId <= 0 || courseId <= 0) {
//       _showMessage(
//         "Invalid student or course information.",
//         isError: true,
//       );
//       return;
//     }

//     final String cleanGrade = grade.trim().toUpperCase();

//     if (!gradeOptions.contains(cleanGrade)) {
//       _showMessage(
//         "Please select a valid grade (A, B, C, D or F).",
//         isError: true,
//       );
//       return;
//     }

//     if (!mounted) return;

//     setState(() {
//       isSubmitting = true;
//       submittingKey = "$studentId-$courseId";
//     });

//     try {
//       final requestBody = {
//         "studentId": studentId,
//         "courseId": courseId,
//         "grade": cleanGrade,
//       };

//       debugPrint("MARK COURSE DONE REQUEST: $requestBody");

//       final response = await ApiClient.post(
//         "/api/Tutor/mark-course-done",
//         requestBody,
//       );

//       debugPrint("MARK COURSE DONE STATUS: ${response.statusCode}");
//       debugPrint("MARK COURSE DONE RESPONSE: ${response.body}");

//       if (!mounted) return;

//       final decoded = _decodeResponse(
//         utf8.decode(response.bodyBytes),
//       );

//       if (response.statusCode >= 200 && response.statusCode < 300) {
//         final Map result = decoded is Map ? decoded : {};

//         final String message = _getErrorMessage(
//           decoded,
//           "Course finalized successfully.",
//         );

//         final double totalHours = _getDouble(
//           result['totalHours'] ?? result['total_hours'],
//         );

//         final double hourlyRate = _getDouble(
//           result['hourlyRate'] ?? result['hourly_rate'],
//         );

//         final double totalFee = _getDouble(
//           result['totalFee'] ?? result['total_fee'],
//         );

//         final int completedClasses = _getInt(
//           result['completed_classes'] ?? result['completedClasses'],
//         );

//         final int totalClasses = _getInt(
//           result['total_classes'] ?? result['totalClasses'],
//         );

//         final String savedGrade = _getString(
//           result['grade'],
//           cleanGrade,
//         );

//         // Refresh the list so the saved grade shows on the card.
//         await fetchCoursesForMarkDone();

//         if (!mounted) return;

//         await _showCompletionResult(
//           message: message,
//           grade: savedGrade,
//           completedClasses: completedClasses,
//           totalClasses: totalClasses,
//           totalHours: totalHours,
//           hourlyRate: hourlyRate,
//           totalFee: totalFee,
//         );
//       } else {
//         final String message = _getErrorMessage(
//           decoded,
//           "Failed to finalize course (${response.statusCode}).",
//         );

//         _showBackendValidationError(message, decoded);
//       }
//     } catch (e) {
//       debugPrint("MARK COURSE DONE ERROR: $e");

//       _showMessage("Error finalizing course: $e", isError: true);
//     } finally {
//       if (mounted) {
//         setState(() {
//           isSubmitting = false;
//           submittingKey = null;
//         });
//       }
//     }
//   }

//   // =========================================================
//   // BACKEND VALIDATION ERROR DETAILS
//   // =========================================================

//   void _showBackendValidationError(String message, dynamic decoded) {
//     String details = message;

//     if (decoded is Map) {
//       final int completed = _getInt(decoded['completed_classes']);
//       final int required = _getInt(decoded['required_classes']);
//       final int remaining = _getInt(decoded['remaining_classes']);

//       if (decoded.containsKey('remaining_classes')) {
//         details += "\n\nCompleted Classes: $completed"
//             "\nRequired Classes: $required"
//             "\nRemaining Classes: $remaining";
//       }
//     }

//     _showMessage(details, isError: true, duration: 6);
//   }

//   // =========================================================
//   // SUCCESS RESULT DIALOG
//   // =========================================================

//   Future<void> _showCompletionResult({
//     required String message,
//     required String grade,
//     required int completedClasses,
//     required int totalClasses,
//     required double totalHours,
//     required double hourlyRate,
//     required double totalFee,
//   }) async {
//     if (!mounted) return;

//     await showDialog(
//       context: context,
//       builder: (dialogContext) {
//         return Dialog(
//           backgroundColor: Colors.white,
//           insetPadding: const EdgeInsets.symmetric(
//             horizontal: 16,
//             vertical: 24,
//           ),
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(22),
//           ),
//           child: ConstrainedBox(
//             constraints: const BoxConstraints(maxWidth: 440),
//             child: SingleChildScrollView(
//               padding: const EdgeInsets.all(22),
//               child: Column(
//                 mainAxisSize: MainAxisSize.min,
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Center(
//                     child: Container(
//                       height: 62,
//                       width: 62,
//                       decoration: BoxDecoration(
//                         color: primaryColor.withOpacity(0.10),
//                         shape: BoxShape.circle,
//                       ),
//                       child: const Icon(
//                         Icons.check_circle_rounded,
//                         color: primaryColor,
//                         size: 36,
//                       ),
//                     ),
//                   ),

//                   const SizedBox(height: 14),

//                   const Center(
//                     child: Text(
//                       'Course Finalized',
//                       style: TextStyle(
//                         fontSize: 20,
//                         fontWeight: FontWeight.w800,
//                         color: textColor,
//                       ),
//                     ),
//                   ),

//                   const SizedBox(height: 6),

//                   Center(
//                     child: Text(
//                       message,
//                       textAlign: TextAlign.center,
//                       style: const TextStyle(
//                         fontSize: 12.5,
//                         color: mutedColor,
//                         height: 1.4,
//                       ),
//                     ),
//                   ),

//                   const SizedBox(height: 18),

//                   Container(
//                     padding: const EdgeInsets.all(15),
//                     decoration: BoxDecoration(
//                       color: backgroundColor,
//                       borderRadius: BorderRadius.circular(14),
//                     ),
//                     child: Column(
//                       children: [
//                         _resultRow('Final Grade', grade),
//                         const Divider(height: 20),
//                         _resultRow(
//                           'Completed Classes',
//                           totalClasses > 0
//                               ? '$completedClasses / $totalClasses'
//                               : '$completedClasses',
//                         ),
//                         const Divider(height: 20),
//                         _resultRow(
//                           'Teaching Hours',
//                           '${totalHours.toStringAsFixed(2)} hrs',
//                         ),
//                         const Divider(height: 20),
//                         _resultRow(
//                           'Hourly Rate',
//                           'Rs. ${hourlyRate.toStringAsFixed(2)}',
//                         ),
//                         const Divider(height: 20),
//                         _resultRow(
//                           'Total Course Fee',
//                           'Rs. ${totalFee.toStringAsFixed(2)}',
//                           isHighlighted: true,
//                         ),
//                       ],
//                     ),
//                   ),

//                   const SizedBox(height: 20),

//                   SizedBox(
//                     width: double.infinity,
//                     height: 48,
//                     child: ElevatedButton(
//                       onPressed: () {
//                         Navigator.pop(dialogContext);
//                       },
//                       style: ElevatedButton.styleFrom(
//                         backgroundColor: primaryColor,
//                         foregroundColor: Colors.white,
//                         elevation: 0,
//                         shape: RoundedRectangleBorder(
//                           borderRadius: BorderRadius.circular(12),
//                         ),
//                       ),
//                       child: const Text(
//                         'Done',
//                         style: TextStyle(fontWeight: FontWeight.w800),
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//           ),
//         );
//       },
//     );
//   }

//   Widget _resultRow(
//     String title,
//     String value, {
//     bool isHighlighted = false,
//   }) {
//     return Row(
//       children: [
//         Expanded(
//           child: Text(
//             title,
//             style: const TextStyle(
//               fontSize: 12,
//               color: mutedColor,
//               fontWeight: FontWeight.w500,
//             ),
//           ),
//         ),
//         const SizedBox(width: 8),
//         Flexible(
//           child: FittedBox(
//             fit: BoxFit.scaleDown,
//             alignment: Alignment.centerRight,
//             child: Text(
//               value,
//               style: TextStyle(
//                 fontSize: isHighlighted ? 15 : 13,
//                 color: isHighlighted ? primaryColor : textColor,
//                 fontWeight: FontWeight.w800,
//               ),
//             ),
//           ),
//         ),
//       ],
//     );
//   }

//   // =========================================================
//   // SNACKBAR
//   // =========================================================

//   void _showMessage(
//     String message, {
//     required bool isError,
//     int duration = 4,
//   }) {
//     if (!mounted) return;

//     ScaffoldMessenger.of(context)
//       ..hideCurrentSnackBar()
//       ..showSnackBar(
//         SnackBar(
//           content: Text(message),
//           backgroundColor:
//               isError ? const Color(0xFFD94B4B) : primaryColor,
//           behavior: SnackBarBehavior.floating,
//           duration: Duration(seconds: duration),
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(12),
//           ),
//           margin: const EdgeInsets.all(14),
//         ),
//       );
//   }

//   // =========================================================
//   // SMALL HELPERS
//   // =========================================================

//   String _getInitials(String name) {
//     final parts = name.trim().split(RegExp(r'\s+'));

//     if (parts.isEmpty || parts.first.isEmpty) return "S";

//     if (parts.length >= 2) {
//       return "${parts[0][0]}${parts[1][0]}".toUpperCase();
//     }

//     return parts[0][0].toUpperCase();
//   }

//   String _formatDate(String value) {
//     if (value.isEmpty) return "";

//     try {
//       final date = DateTime.parse(
//         value.length >= 10 ? value.substring(0, 10) : value,
//       );

//       return "${date.day.toString().padLeft(2, '0')}/"
//           "${date.month.toString().padLeft(2, '0')}/"
//           "${date.year}";
//     } catch (_) {
//       return value;
//     }
//   }

//   int get _completedCount => coursesList
//       .where((e) =>
//           e is Map &&
//           _getBool(
//             e['is_completed'] ?? e['isCompleted'] ?? e['IsCompleted'],
//           ))
//       .length;

//   // =========================================================
//   // SUMMARY HEADER
//   // =========================================================

//   Widget _buildSummary() {
//     final int total = coursesList.length;
//     final int completed = _completedCount;
//     final int active = total - completed;

//     Widget item(String label, int value, IconData icon) {
//       return Expanded(
//         child: Row(
//           children: [
//             Container(
//               height: 38,
//               width: 38,
//               decoration: BoxDecoration(
//                 color: Colors.white.withOpacity(0.16),
//                 borderRadius: BorderRadius.circular(11),
//               ),
//               child: Icon(icon, color: Colors.white, size: 20),
//             ),
//             const SizedBox(width: 9),
//             Flexible(
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   Text(
//                     '$value',
//                     style: const TextStyle(
//                       color: Colors.white,
//                       fontSize: 18,
//                       fontWeight: FontWeight.w800,
//                     ),
//                   ),
//                   Text(
//                     label,
//                     maxLines: 1,
//                     overflow: TextOverflow.ellipsis,
//                     style: TextStyle(
//                       color: Colors.white.withOpacity(0.8),
//                       fontSize: 10.5,
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//           ],
//         ),
//       );
//     }

//     return Container(
//       width: double.infinity,
//       padding: const EdgeInsets.all(16),
//       decoration: BoxDecoration(
//         gradient: const LinearGradient(
//           colors: [Color(0xFF173D45), Color(0xFF1E8E7E)],
//           begin: Alignment.topLeft,
//           end: Alignment.bottomRight,
//         ),
//         borderRadius: BorderRadius.circular(20),
//         boxShadow: [
//           BoxShadow(
//             color: primaryColor.withOpacity(0.20),
//             blurRadius: 14,
//             offset: const Offset(0, 6),
//           ),
//         ],
//       ),
//       child: Row(
//         children: [
//           item('Total', total, Icons.menu_book_rounded),
//           item('Active', active, Icons.hourglass_top_rounded),
//           item('Completed', completed, Icons.verified_rounded),
//         ],
//       ),
//     );
//   }

//   // =========================================================
//   // COURSE CARD
//   // =========================================================

//   Widget _buildCourseCard(dynamic data) {
//     if (data is! Map) {
//       return const SizedBox.shrink();
//     }

//     final Map item = data;

//     final int studentId = _getStudentId(item);
//     final int courseId = _getCourseId(item);

//     final String studentName = _getString(
//       item['student_name'] ?? item['studentName'] ?? item['StudentName'],
//       "Student Name",
//     );

//     final String courseName = _getString(
//       item['course_name'] ?? item['courseName'] ?? item['CourseName'],
//       "Course Name",
//     );

//     final bool isCompleted = _getBool(
//       item['is_completed'] ?? item['isCompleted'] ?? item['IsCompleted'],
//     );

//     final String grade = _getString(item['grade'] ?? item['Grade']);

//     final String formattedDate = _formatDate(
//       _getString(
//         item['completed_date'] ??
//             item['completedDate'] ??
//             item['CompletedDate'],
//       ),
//     );

//     final bool thisSubmitting =
//         isSubmitting && submittingKey == "$studentId-$courseId";

//     return Container(
//       margin: const EdgeInsets.only(bottom: 14),
//       padding: const EdgeInsets.all(16),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(18),
//         border: Border.all(color: const Color(0xFFE9EEF0)),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.03),
//             blurRadius: 12,
//             offset: const Offset(0, 4),
//           ),
//         ],
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           // STUDENT + STATUS
//           Row(
//             children: [
//               Container(
//                 height: 48,
//                 width: 48,
//                 decoration: BoxDecoration(
//                   gradient: const LinearGradient(
//                     colors: [Color(0xFF1E8E7E), Color(0xFF4F46E5)],
//                     begin: Alignment.topLeft,
//                     end: Alignment.bottomRight,
//                   ),
//                   borderRadius: BorderRadius.circular(15),
//                 ),
//                 child: Center(
//                   child: Text(
//                     _getInitials(studentName),
//                     style: const TextStyle(
//                       color: Colors.white,
//                       fontWeight: FontWeight.w800,
//                       fontSize: 15,
//                     ),
//                   ),
//                 ),
//               ),

//               const SizedBox(width: 12),

//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       studentName,
//                       maxLines: 1,
//                       overflow: TextOverflow.ellipsis,
//                       style: const TextStyle(
//                         fontSize: 15.5,
//                         fontWeight: FontWeight.w800,
//                         color: textColor,
//                       ),
//                     ),
//                     const SizedBox(height: 4),
//                     Row(
//                       children: [
//                         const Icon(
//                           Icons.menu_book_outlined,
//                           size: 14,
//                           color: mutedColor,
//                         ),
//                         const SizedBox(width: 5),
//                         Expanded(
//                           child: Text(
//                             courseName,
//                             maxLines: 1,
//                             overflow: TextOverflow.ellipsis,
//                             style: const TextStyle(
//                               fontSize: 12,
//                               color: mutedColor,
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),
//                   ],
//                 ),
//               ),

//               const SizedBox(width: 6),

//               _buildStatusBadge(isCompleted),
//             ],
//           ),

//           // GRADE + DATE (completed courses)
//           if (isCompleted &&
//               (grade.isNotEmpty || formattedDate.isNotEmpty)) ...[
//             const SizedBox(height: 13),
//             Wrap(
//               spacing: 8,
//               runSpacing: 8,
//               children: [
//                 if (grade.isNotEmpty)
//                   _buildInfoChip(
//                     icon: Icons.workspace_premium_outlined,
//                     text: "Grade: $grade",
//                     background: const Color(0xFFFFF6E0),
//                     foreground: const Color(0xFFB7791F),
//                   ),
//                 if (formattedDate.isNotEmpty)
//                   _buildInfoChip(
//                     icon: Icons.event_available_outlined,
//                     text: "Done: $formattedDate",
//                     background: const Color(0xFFE6F4F1),
//                     foreground: const Color(0xFF00695C),
//                   ),
//               ],
//             ),
//           ],

//           const Padding(
//             padding: EdgeInsets.symmetric(vertical: 14),
//             child: Divider(height: 1, color: Color(0xFFEDF1F2)),
//           ),

//           // ACTION
//           if (isCompleted)
//             Container(
//               width: double.infinity,
//               height: 46,
//               alignment: Alignment.center,
//               decoration: BoxDecoration(
//                 color: const Color(0xFFE6F4F1),
//                 borderRadius: BorderRadius.circular(12),
//               ),
//               child: const FittedBox(
//                 fit: BoxFit.scaleDown,
//                 child: Row(
//                   mainAxisSize: MainAxisSize.min,
//                   children: [
//                     Icon(
//                       Icons.check_circle_outline,
//                       color: Color(0xFF00695C),
//                       size: 18,
//                     ),
//                     SizedBox(width: 7),
//                     Text(
//                       "Course Completed",
//                       style: TextStyle(
//                         color: Color(0xFF00695C),
//                         fontWeight: FontWeight.w800,
//                         fontSize: 13,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             )
//           else
//             SizedBox(
//               width: double.infinity,
//               height: 46,
//               child: ElevatedButton(
//                 onPressed: isSubmitting || studentId <= 0 || courseId <= 0
//                     ? null
//                     : () => _showMarkDoneDialog(
//                           studentId,
//                           courseId,
//                           studentName,
//                           courseName,
//                         ),
//                 style: ElevatedButton.styleFrom(
//                   backgroundColor: primaryColor,
//                   foregroundColor: Colors.white,
//                   disabledBackgroundColor: const Color(0xFFC9D4D6),
//                   elevation: 0,
//                   padding: const EdgeInsets.symmetric(horizontal: 8),
//                   shape: RoundedRectangleBorder(
//                     borderRadius: BorderRadius.circular(12),
//                   ),
//                 ),
//                 child: thisSubmitting
//                     ? const SizedBox(
//                         height: 20,
//                         width: 20,
//                         child: CircularProgressIndicator(
//                           strokeWidth: 2,
//                           color: Colors.white,
//                         ),
//                       )
//                     : const FittedBox(
//                         fit: BoxFit.scaleDown,
//                         child: Row(
//                           mainAxisSize: MainAxisSize.min,
//                           children: [
//                             Icon(Icons.task_alt_rounded, size: 18),
//                             SizedBox(width: 7),
//                             Text(
//                               "Complete Course",
//                               style: TextStyle(
//                                 fontWeight: FontWeight.w800,
//                                 fontSize: 13,
//                               ),
//                             ),
//                           ],
//                         ),
//                       ),
//               ),
//             ),
//         ],
//       ),
//     );
//   }

//   Widget _buildStatusBadge(bool isCompleted) {
//     final Color color =
//         isCompleted ? const Color(0xFF00695C) : const Color(0xFFD28A26);

//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
//       decoration: BoxDecoration(
//         color: isCompleted
//             ? const Color(0xFFE6F4F1)
//             : const Color(0xFFFFF6E5),
//         borderRadius: BorderRadius.circular(20),
//       ),
//       child: Row(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Icon(
//             isCompleted ? Icons.check_circle : Icons.hourglass_top_rounded,
//             size: 12,
//             color: color,
//           ),
//           const SizedBox(width: 4),
//           Text(
//             isCompleted ? "Completed" : "Active",
//             style: TextStyle(
//               color: color,
//               fontSize: 11,
//               fontWeight: FontWeight.w800,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildInfoChip({
//     required IconData icon,
//     required String text,
//     required Color background,
//     required Color foreground,
//   }) {
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
//       decoration: BoxDecoration(
//         color: background,
//         borderRadius: BorderRadius.circular(9),
//       ),
//       child: Row(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Icon(icon, size: 14, color: foreground),
//           const SizedBox(width: 5),
//           Text(
//             text,
//             style: TextStyle(
//               fontSize: 12,
//               fontWeight: FontWeight.w800,
//               color: foreground,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // =========================================================
//   // EMPTY STATE
//   // =========================================================

//   Widget _buildEmptyState() {
//     return Center(
//       child: Padding(
//         padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 35),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             Container(
//               height: 90,
//               width: 90,
//               decoration: BoxDecoration(
//                 color: primaryColor.withOpacity(0.08),
//                 borderRadius: BorderRadius.circular(26),
//               ),
//               child: const Icon(
//                 Icons.menu_book_outlined,
//                 size: 44,
//                 color: primaryColor,
//               ),
//             ),
//             const SizedBox(height: 16),
//             const Text(
//               "No courses found",
//               style: TextStyle(
//                 fontSize: 17,
//                 color: textColor,
//                 fontWeight: FontWeight.w800,
//               ),
//             ),
//             const SizedBox(height: 6),
//             const Text(
//               "Your students' courses will appear here.",
//               style: TextStyle(fontSize: 12, color: mutedColor),
//             ),
//             const SizedBox(height: 16),
//             OutlinedButton.icon(
//               onPressed: fetchCoursesForMarkDone,
//               icon: const Icon(Icons.refresh),
//               label: const Text("Refresh"),
//               style: OutlinedButton.styleFrom(
//                 foregroundColor: primaryColor,
//                 side: const BorderSide(color: primaryColor),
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

//   // =========================================================
//   // BUILD
//   // =========================================================

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: backgroundColor,
//       appBar: AppBar(
//         backgroundColor: Colors.white,
//         elevation: 0,
//         scrolledUnderElevation: 0,
//         surfaceTintColor: Colors.white,
//         centerTitle: true,
//         leading: IconButton(
//           icon: const Icon(
//             Icons.arrow_back_ios_new_rounded,
//             color: textColor,
//             size: 19,
//           ),
//           onPressed: () {
//             Navigator.pop(context);
//           },
//         ),
//         title: Row(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             Image.asset(
//               'assets/images/logo.png',
//               height: 28,
//               errorBuilder: (_, __, ___) => const Icon(
//                 Icons.school_rounded,
//                 color: primaryColor,
//                 size: 26,
//               ),
//             ),
//             const SizedBox(width: 8),
//             const Text(
//               "House of Tutor",
//               style: TextStyle(
//                 color: primaryColor,
//                 fontSize: 16,
//                 fontWeight: FontWeight.w800,
//               ),
//             ),
//           ],
//         ),
//         actions: [
//           IconButton(
//             tooltip: 'Refresh',
//             onPressed: isLoading ? null : fetchCoursesForMarkDone,
//             icon: const Icon(Icons.refresh_rounded, color: primaryColor),
//           ),
//         ],
//       ),
//       body: SafeArea(
//         child: isLoading
//             ? const Center(
//                 child: CircularProgressIndicator(color: primaryColor),
//               )
//             : RefreshIndicator(
//                 color: primaryColor,
//                 onRefresh: fetchCoursesForMarkDone,
//                 child: coursesList.isEmpty
//                     ? ListView(
//                         physics: const AlwaysScrollableScrollPhysics(),
//                         children: [
//                           SizedBox(
//                             height:
//                                 MediaQuery.of(context).size.height * 0.6,
//                             child: _buildEmptyState(),
//                           ),
//                         ],
//                       )
//                     : ListView(
//                         physics: const AlwaysScrollableScrollPhysics(),
//                         padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
//                         children: [
//                           const Text(
//                             "Mark Course Status",
//                             style: TextStyle(
//                               fontSize: 22,
//                               fontWeight: FontWeight.w800,
//                               color: textColor,
//                             ),
//                           ),
//                           const SizedBox(height: 4),
//                           const Text(
//                             "Finalize a course after all required classes are completed.",
//                             style: TextStyle(
//                               fontSize: 12.5,
//                               color: mutedColor,
//                             ),
//                           ),
//                           const SizedBox(height: 16),
//                           _buildSummary(),
//                           const SizedBox(height: 20),
//                           ...coursesList.map(_buildCourseCard),
//                         ],
//                       ),
//               ),
//       ),
//     );
//   }
// }