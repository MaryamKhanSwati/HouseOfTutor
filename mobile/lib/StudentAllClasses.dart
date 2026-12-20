import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/StudentHome.dart';
import 'package:house_of_tutor/StudentAddCourses.dart';
import 'package:house_of_tutor/StudentCourses.dart';
import 'package:house_of_tutor/ClassCancellationRequestsScreen.dart';
import 'package:house_of_tutor/StudentDrawer.dart';
import 'package:house_of_tutor/services/api_client.dart';

class StudentAllClasses extends StatefulWidget {
  const StudentAllClasses({super.key});

  @override
  State<StudentAllClasses> createState() => _StudentAllClassesState();
}

class _StudentAllClassesState extends State<StudentAllClasses> {
  static const Color primaryColor = Color(0xff009688);
  static const String logoPath = 'assets/images/logo.png';

  bool isLoading = true;

  List<dynamic> classesList = [];

  String errorMessage = '';

  final GlobalKey<ScaffoldState> _scaffoldKey =
      GlobalKey<ScaffoldState>();

  int selectedIndex = 3;

  // Prevent duplicate leave-course requests.
  final Set<int> _leavingGroups = {};

  // Prevent duplicate cancellation requests.
  final Set<int> _cancellingRequests = {};

  @override
  void initState() {
    super.initState();
    fetchStudentClasses();
  }

  // ============================================================
  // BOTTOM NAVIGATION
  // ============================================================

  void onTapBottom(int index) {
    if (index == selectedIndex) return;

    Widget? screen;

    switch (index) {
      case 0:
        screen = const StudentHome();
        break;
      case 1:
        screen = const StudentAddCourses();
        break;
      case 2:
        screen = const StudentCourses();
        break;
      case 3:
        return;
    }

    if (screen != null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => screen!),
      );
    }
  }

  // ============================================================
  // FETCH STUDENT CLASSES
  //
  // GET /api/Student/all-classes
  //
  // IMPORTANT:
  // Response must contain request_group_id.
  // ============================================================

  Future<void> fetchStudentClasses() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    try {
      final response = await ApiClient.get(
        '/api/Student/all-classes',
      );

      debugPrint('All Classes Status: ${response.statusCode}');
      debugPrint('All Classes Body: ${response.body}');

      if (!mounted) return;

      if (response.statusCode >= 200 &&
          response.statusCode < 300) {
        final dynamic decoded =
            await ApiClient.decodeJson(response);

        if (!mounted) return;

        List<dynamic> items = [];

        if (decoded is Map) {
          if (decoded['data'] is List) {
            items = decoded['data'];
          } else {
            errorMessage = _text(
              decoded['message'],
              'Unable to load student classes.',
            );
          }
        } else if (decoded is List) {
          items = decoded;
        }

        setState(() {
          classesList = items;
          isLoading = false;
        });
      } else {
        setState(() {
          classesList = [];
          errorMessage =
              ApiClient.messageFromBody(response.body) ??
                  'Failed to load classes. Status: ${response.statusCode}';
          isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('All Classes Error: $e');

      if (!mounted) return;

      setState(() {
        classesList = [];
        errorMessage = 'An error occurred: $e';
        isLoading = false;
      });
    }
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String _text(dynamic value, String fallback) {
    if (value == null) return fallback;

    final String result = value.toString().trim();

    if (result.isEmpty || result.toLowerCase() == 'null') {
      return fallback;
    }

    return result;
  }

  int? _toInt(dynamic value) {
    if (value == null) return null;

    if (value is int) return value;

    if (value is num) return value.toInt();

    return int.tryParse(value.toString().trim());
  }

  double _toDouble(dynamic value) {
    if (value == null) return 0;

    if (value is num) return value.toDouble();

    return double.tryParse(value.toString()) ?? 0;
  }

  String _formatMoney(dynamic value) {
    return 'Rs. ${_toDouble(value).toStringAsFixed(2)}';
  }

  String _formatDate(dynamic value) {
    final String date = _text(value, '');

    if (date.isEmpty) return 'Not set';

    try {
      final DateTime parsed = DateTime.parse(date);

      return '${parsed.day.toString().padLeft(2, '0')}-'
          '${parsed.month.toString().padLeft(2, '0')}-'
          '${parsed.year}';
    } catch (_) {
      return date.contains('T') ? date.split('T').first : date;
    }
  }

  String _formatStatus(dynamic value) {
    final String status = _text(value, 'Accepted');

    return status.replaceAllMapped(
      RegExp(r'(?<=[a-z])(?=[A-Z])'),
      (match) => ' ',
    ).toUpperCase();
  }

  String _formatRequestType(dynamic value) {
    final String type = _text(value, 'Normal');

    return type.replaceAllMapped(
      RegExp(r'(?<=[a-z])(?=[A-Z])'),
      (match) => ' ',
    );
  }

  int? _weekdayFromName(String name) {
    final String day = name.trim().toLowerCase();

    if (day.length < 3) return null;

    const Map<String, int> days = {
      'mon': DateTime.monday,
      'tue': DateTime.tuesday,
      'wed': DateTime.wednesday,
      'thu': DateTime.thursday,
      'fri': DateTime.friday,
      'sat': DateTime.saturday,
      'sun': DateTime.sunday,
    };

    return days[day.substring(0, 3)];
  }

  // ============================================================
  // LOGO
  // ============================================================

  Widget buildLogo() {
    return Image.asset(
      logoPath,
      height: 32,
      width: 32,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        return Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.teal.shade50,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(
            Icons.school,
            color: primaryColor,
            size: 20,
          ),
        );
      },
    );
  }

  // ============================================================
  // LEAVE COURSE
  //
  // POST /api/Student/leave-course
  // ============================================================

  Future<void> leaveCourse(int requestGroupId) async {
    if (requestGroupId <= 0) {
      _showMessage(
        'Invalid request group ID.',
        isError: true,
      );
      return;
    }

    if (_leavingGroups.contains(requestGroupId)) return;

    setState(() {
      _leavingGroups.add(requestGroupId);
    });

    try {
      final response = await ApiClient.post(
        '/api/Student/leave-course',
        {
          'request_group_id': requestGroupId,
        },
      );

      debugPrint(
        'Leave Course Status: ${response.statusCode}',
      );

      debugPrint(
        'Leave Course Body: ${response.body}',
      );

      if (!mounted) return;

      final dynamic decoded =
          await ApiClient.decodeJson(response);

      if (response.statusCode >= 200 &&
          response.statusCode < 300) {
        if (decoded is! Map) {
          _showMessage(
            'Invalid server response.',
            isError: true,
          );
          return;
        }

        final bool success = decoded['success'] == true;

        if (!success) {
          _showMessage(
            _text(
              decoded['message'],
              'Unable to leave the course.',
            ),
            isError: true,
          );
          return;
        }

        // Display the financial calculation returned by backend.
        _showLeaveCourseResult(decoded);

        // Refresh classes after successful processing.
        await fetchStudentClasses();
      } else {
        final String message =
            decoded is Map
                ? _text(
                    decoded['message'],
                    'Unable to leave the course.',
                  )
                : ApiClient.messageFromBody(response.body) ??
                    'Unable to leave the course.';

        _showMessage(message, isError: true);
      }
    } catch (e) {
      debugPrint('Leave Course Error: $e');

      if (mounted) {
        _showMessage(
          'Error leaving course: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _leavingGroups.remove(requestGroupId);
        });
      }
    }
  }

  // ============================================================
  // LEAVE COURSE CONFIRMATION
  // ============================================================

  Future<void> confirmLeaveCourse({
    required int requestGroupId,
    required String courseName,
    required String tutorName,
  }) async {
    if (_leavingGroups.contains(requestGroupId)) return;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: Colors.orange,
                size: 27,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Leave Course?',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 19,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Are you sure you want to leave this course?',
                style: TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 15),

              _buildDialogInfo('Course', courseName),
              const SizedBox(height: 8),
              _buildDialogInfo('Tutor', tutorName),

              const SizedBox(height: 15),

              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Your future classes will be cancelled. '
                  'The payable amount will be calculated '
                  'according to the classes already completed.',
                  style: TextStyle(
                    color: Colors.deepOrange,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text(
                'Cancel',
                style: TextStyle(color: Colors.grey),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Yes, Leave Course'),
            ),
          ],
        );
      },
    );

    if (confirmed == true && mounted) {
      await leaveCourse(requestGroupId);
    }
  }

  Widget _buildDialogInfo(String title, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 65,
          child: Text(
            '$title:',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // LEAVE COURSE RESULT
  // ============================================================

  void _showLeaveCourseResult(Map result) {
    final bool alreadyProcessed =
        result['already_processed'] == true;

    final String message = _text(
      result['message'],
      'Course leave request processed successfully.',
    );

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Column(
            children: [
              Icon(
                alreadyProcessed
                    ? Icons.info_outline
                    : Icons.check_circle_outline,
                color: alreadyProcessed
                    ? Colors.orange
                    : Colors.green,
                size: 48,
              ),
              const SizedBox(height: 10),
              Text(
                alreadyProcessed
                    ? 'Already Processed'
                    : 'Course Left Successfully',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.grey,
                  ),
                ),

                const SizedBox(height: 18),

                _buildResultRow(
                  'Completed Classes',
                  '${_text(result['completed_classes'], '0')}',
                  Icons.check_circle_outline,
                ),

                _buildResultRow(
                  'Completed Hours',
                  '${_text(result['completed_hours'], '0')}',
                  Icons.access_time,
                ),

                _buildResultRow(
                  'Hourly Rate',
                  _formatMoney(result['hourly_rate']),
                  Icons.payments_outlined,
                ),

                _buildResultRow(
                  'Payable Amount',
                  _formatMoney(result['payable_amount']),
                  Icons.account_balance_wallet_outlined,
                  highlight: true,
                ),

                _buildResultRow(
                  'Future Classes Cancelled',
                  '${_text(result['cancelled_future_classes'], '0')}',
                  Icons.event_busy_outlined,
                ),

                const SizedBox(height: 12),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.teal.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'The payable amount is calculated '
                    'according to the completed classes '
                    'and the tutor hourly rate.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.black87,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () {
                  Navigator.pop(dialogContext);
                },
                child: const Text(
                  'OK',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildResultRow(
    String title,
    String value,
    IconData icon, {
    bool highlight = false,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: highlight
            ? Colors.teal.shade50
            : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(9),
        border: highlight
            ? Border.all(color: primaryColor.withOpacity(0.3))
            : null,
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: primaryColor,
            size: 19,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight:
                    highlight ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: highlight ? primaryColor : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  void _showMessage(
    String message, {
    bool isError = false,
  }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : primaryColor,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ============================================================
  // PICK DATE FOR SLOT
  // ============================================================

  Future<DateTime?> _pickDateForSlot(
    BuildContext pickerContext,
    String slotDay,
  ) {
    final DateTime now = DateTime.now();

    final DateTime today = DateTime(
      now.year,
      now.month,
      now.day,
    );

    final DateTime lastDate =
        today.add(const Duration(days: 90));

    final int? weekday = _weekdayFromName(slotDay);

    DateTime initialDate = today;

    if (weekday != null) {
      for (int i = 0; i <= 7; i++) {
        final DateTime date = today.add(Duration(days: i));

        if (date.weekday == weekday) {
          initialDate = date;
          break;
        }
      }
    }

    return showDatePicker(
      context: pickerContext,
      initialDate: initialDate,
      firstDate: today,
      lastDate: lastDate,
      helpText: weekday == null
          ? 'Select date'
          : 'Select a $slotDay',
      selectableDayPredicate: (DateTime day) {
        if (weekday == null) return true;
        return day.weekday == weekday;
      },
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(
              primary: primaryColor,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );
  }

  // ============================================================
  // AVAILABLE SLOTS
  //
  // GET /api/Student/available-slots/{requestId}
  // ============================================================

  Future<void> showActionBottomSheet(
    int requestId,
    String actionType,
  ) async {
    try {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Loading available slots...'),
          duration: Duration(seconds: 1),
        ),
      );

      final response = await ApiClient.get(
        '/api/Student/available-slots/$requestId',
      );

      debugPrint(
        'Available Slots Status: ${response.statusCode}',
      );

      debugPrint(
        'Available Slots Body: ${response.body}',
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final dynamic decoded =
            await ApiClient.decodeJson(response);

        List<dynamic> slots = [];

        if (decoded is List) {
          slots = decoded;
        } else if (decoded is Map &&
            decoded['data'] is List) {
          slots = decoded['data'];
        }

        if (!mounted) return;

        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.white,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(20),
            ),
          ),
          builder: (sheetContext) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 15),
                    Row(
                      mainAxisAlignment:
                          MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            actionType == 'Reschedule'
                                ? 'Re-Schedule Class'
                                : 'Pre-Schedule Class',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close,
                            color: Colors.grey,
                          ),
                          onPressed: () {
                            Navigator.pop(sheetContext);
                          },
                        ),
                      ],
                    ),
                    const Text(
                      'Choose an available time slot from your tutor.',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 15),
                    SizedBox(
                      height: 300,
                      child: slots.isEmpty
                          ? const Center(
                              child: Text(
                                'No available slots found.',
                                style: TextStyle(color: Colors.grey),
                              ),
                            )
                          : ListView.builder(
                              itemCount: slots.length,
                              itemBuilder: (context, index) {
                                final dynamic slot = slots[index];

                                if (slot is! Map) {
                                  return const SizedBox.shrink();
                                }

                                final String slotDay =
                                    _text(slot['day'], '');

                                final String slotTime =
                                    _text(slot['time'], '');

                                return Container(
                                  margin: const EdgeInsets.only(
                                    bottom: 10,
                                  ),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius:
                                        BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Colors.grey.shade200,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding:
                                            const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.teal.shade50,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: const Icon(
                                          Icons.calendar_today,
                                          color: primaryColor,
                                          size: 18,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              slotDay,
                                              style: const TextStyle(
                                                fontWeight:
                                                    FontWeight.bold,
                                                fontSize: 14,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              slotTime,
                                              style: TextStyle(
                                                color: Colors
                                                    .grey.shade600,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor:
                                              Colors.teal.shade50,
                                          foregroundColor: primaryColor,
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                        ),
                                        onPressed: slotDay.isEmpty ||
                                                slotTime.isEmpty
                                            ? null
                                            : () async {
                                                final DateTime?
                                                    pickedDate =
                                                    await _pickDateForSlot(
                                                  sheetContext,
                                                  slotDay,
                                                );

                                                if (pickedDate != null &&
                                                    sheetContext.mounted) {
                                                  Navigator.pop(
                                                    sheetContext,
                                                  );

                                                  submitScheduleRequest(
                                                    requestId,
                                                    slotDay,
                                                    slotTime,
                                                    pickedDate,
                                                    actionType,
                                                  );
                                                }
                                              },
                                        child: const Text(
                                          'Select >',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                        ),
                        onPressed: () {
                          Navigator.pop(sheetContext);
                        },
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                            color: Colors.black87,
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
      } else {
        final String message =
            ApiClient.messageFromBody(response.body) ??
                'Failed to fetch available slots.';

        _showMessage(message, isError: true);
      }
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Error loading available slots: $e',
        isError: true,
      );
    }
  }

  // ============================================================
  // SUBMIT RESCHEDULE / PRESCHEDULE
  // ============================================================

  Future<void> submitScheduleRequest(
    int parentRequestId,
    String day,
    String time,
    DateTime newDate,
    String actionType,
  ) async {
    try {
      final String endpoint =
          actionType == 'Reschedule'
              ? '/api/Student/create-reschedule'
              : '/api/Student/create-preschedule';

      final response = await ApiClient.post(
        endpoint,
        {
          'parentRequestId': parentRequestId,
          'day': day,
          'time': time,
          'newClassDate': newDate.toIso8601String(),
        },
      );

      debugPrint(
        '$actionType Status: ${response.statusCode}',
      );

      debugPrint(
        '$actionType Body: ${response.body}',
      );

      final dynamic resData =
          await ApiClient.decodeJson(response);

      if (!mounted) return;

      if (response.statusCode >= 200 &&
          response.statusCode < 300) {
        final String message = resData is Map
            ? _text(
                resData['message'],
                'Request sent successfully.',
              )
            : 'Request sent successfully.';

        _showMessage(message);

        await fetchStudentClasses();
      } else {
        final String message = resData is Map
            ? _text(
                resData['message'],
                'Failed to submit request.',
              )
            : resData.toString();

        _showMessage(message, isError: true);
      }
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Error submitting request: $e',
        isError: true,
      );
    }
  }

  // ============================================================
  // CLASS CANCELLATION REQUEST
  //
  // FIX: The old code created a TextEditingController here and
  // disposed it right after showDialog() returned. The dialog was
  // still playing its closing animation and the TextField was still
  // using the disposed controller -> red error screen.
  //
  // Now the controller lives INSIDE the dialog widget
  // (_CancellationReasonDialog) and is disposed by the dialog's own
  // State.dispose(), which Flutter calls at the safe time.
  // ============================================================

  dynamic _safeJson(String body) {
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  Future<void> _requestCancellation(int requestId) async {
    if (_cancellingRequests.contains(requestId)) return;

    _cancellingRequests.add(requestId);

    try {
      // 1) Get fee quote
      final quoteResponse = await ApiClient.get(
        '/api/ClassCancellation/quote/$requestId',
      );

      final dynamic quoteData = _safeJson(quoteResponse.body);

      if (!mounted) return;

      if (quoteResponse.statusCode != 200 || quoteData is! Map) {
        final String message = quoteData is Map
            ? (quoteData['message'] ??
                    'Could not calculate the cancellation fee.')
                .toString()
            : 'Could not calculate the cancellation fee.';

        _showMessage(message, isError: true);
        return;
      }

      // 2) Ask reason (controller is owned by the dialog widget)
      final String? reason = await showDialog<String>(
        context: context,
        builder: (_) => _CancellationReasonDialog(quote: quoteData),
      );

      if (reason == null || !mounted) return;

      // 3) Send request
      final response = await ApiClient.post(
        '/api/ClassCancellation/request/$requestId',
        {'reason': reason},
      );

      final dynamic result = _safeJson(response.body);

      if (!mounted) return;

      if (response.statusCode == 200) {
        _showMessage(
          result is Map
              ? (result['message'] ?? 'Cancellation request sent.')
                  .toString()
              : 'Cancellation request sent.',
        );

        await fetchStudentClasses();
      } else {
        _showMessage(
          result is Map
              ? (result['message'] ?? 'Unable to send request.')
                  .toString()
              : 'Unable to send request.',
          isError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showMessage('Unable to request cancellation: $e', isError: true);
    } finally {
      _cancellingRequests.remove(requestId);
    }
  }

  // ============================================================
  // REQUEST / CLASS CARD
  // ============================================================

  Widget _buildRequestCard(dynamic cls) {
    if (cls is! Map) {
      return const SizedBox.shrink();
    }

    final int? requestId = _toInt(cls['request_id']);

    // Do NOT use request_id as request_group_id.
    final int? requestGroupId =
        _toInt(cls['request_group_id']);

    final String courseName =
        _text(cls['course_name'], 'Course');

    final String tutorName =
        _text(cls['tutor_name'], 'Tutor');

    final String classDate =
        _formatDate(cls['class_date']);

    final String day = _text(cls['day'], '');

    final String time = _text(cls['time'], 'Not set');

    final String status = _formatStatus(cls['status']);

    final String requestType =
        _formatRequestType(cls['request_type']);

    final bool isLeaving = requestGroupId != null &&
        _leavingGroups.contains(requestGroupId);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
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
          // COURSE INFORMATION

          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.school,
                  color: primaryColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      courseName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$requestType Class',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  status,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.green.shade800,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(
              height: 1,
              color: Colors.black12,
            ),
          ),

          // TUTOR

          _buildInfoRow(
            icon: Icons.person_outline,
            title: 'Tutor',
            value: tutorName,
          ),

          const SizedBox(height: 8),

          // CLASS DATE

          _buildInfoRow(
            icon: Icons.calendar_today_outlined,
            title: 'Class Date',
            value: day.isEmpty ? classDate : '$classDate ($day)',
          ),

          const SizedBox(height: 8),

          // CLASS TIME

          _buildInfoRow(
            icon: Icons.access_time_outlined,
            title: 'Time',
            value: time,
          ),

          const SizedBox(height: 16),

          // RESCHEDULE / PRESCHEDULE

          Row(
            children: [
              Expanded(
                child: _buildActionButton(
                  icon: Icons.edit_calendar,
                  label: 'Re-Schedule',
                  onPressed: requestId == null
                      ? null
                      : () {
                          showActionBottomSheet(
                            requestId,
                            'Reschedule',
                          );
                        },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildActionButton(
                  icon: Icons.update,
                  label: 'Pre-Schedule',
                  onPressed: requestId == null
                      ? null
                      : () {
                          showActionBottomSheet(
                            requestId,
                            'Preschedule',
                          );
                        },
                ),
              ),
            ],
          ),

          if ((cls['status'] ?? '').toString().toLowerCase() == 'accepted') ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: requestId == null ||
                        _cancellingRequests.contains(requestId)
                    ? null
                    : () => _requestCancellation(requestId),
                icon: const Icon(Icons.event_busy_outlined),
                label: const Text('Request Class Cancellation'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.deepOrange,
                  side: BorderSide(color: Colors.deepOrange.shade200),
                ),
              ),
            ),
          ],

          const SizedBox(height: 12),

          // ====================================================
          // LEAVE COURSE BUTTON
          // ====================================================

          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade50,
                foregroundColor: Colors.red.shade700,
                disabledBackgroundColor: Colors.grey.shade100,
                disabledForegroundColor: Colors.grey,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: Colors.red.shade100,
                  ),
                ),
              ),
              onPressed: requestGroupId == null ||
                      requestGroupId <= 0 ||
                      isLeaving
                  ? null
                  : () {
                      confirmLeaveCourse(
                        requestGroupId: requestGroupId,
                        courseName: courseName,
                        tutorName: tutorName,
                      );
                    },
              icon: isLeaving
                  ? const SizedBox(
                      height: 17,
                      width: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.red,
                      ),
                    )
                  : const Icon(
                      Icons.exit_to_app,
                      size: 19,
                    ),
              label: Text(
                isLeaving
                    ? 'Processing...'
                    : requestGroupId == null
                        ? 'Leave Course (ID Missing)'
                        : 'Leave Course',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
          ),

          if (requestGroupId == null) ...[
            const SizedBox(height: 6),
            Text(
              'request_group_id is missing from the API response.',
              style: TextStyle(
                fontSize: 10,
                color: Colors.red.shade400,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // INFORMATION ROW
  // ============================================================

  Widget _buildInfoRow({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Row(
      children: [
        Icon(
          icon,
          size: 17,
          color: Colors.grey,
        ),
        const SizedBox(width: 8),
        Text(
          '$title: ',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              color: Colors.black87,
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // ACTION BUTTON
  // ============================================================

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback? onPressed,
  }) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        side: BorderSide(
          color: Colors.teal.shade100,
        ),
        backgroundColor: Colors.teal.shade50.withOpacity(0.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        padding: const EdgeInsets.symmetric(
          vertical: 10,
          horizontal: 5,
        ),
      ),
      icon: Icon(
        icon,
        size: 16,
        color: primaryColor,
      ),
      label: Text(
        label,
        maxLines: 1,
        style: const TextStyle(
          color: primaryColor,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
      onPressed: onPressed,
    );
  }

  // ============================================================
  // BODY
  // ============================================================

  Widget _buildBody() {
    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(
          color: primaryColor,
        ),
      );
    }

    if (errorMessage.isNotEmpty && classesList.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          const Icon(
            Icons.error_outline,
            size: 45,
            color: Colors.grey,
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              errorMessage,
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 15),
          Center(
            child: ElevatedButton.icon(
              onPressed: fetchStudentClasses,
              icon: const Icon(Icons.refresh),
              label: const Text('Try Again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
              ),
            ),
          ),
        ],
      );
    }

    if (classesList.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 110),
          Icon(
            Icons.calendar_month_outlined,
            size: 55,
            color: Colors.grey,
          ),
          SizedBox(height: 15),
          Center(
            child: Text(
              'No classes found right now.',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 15,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          SizedBox(height: 8),
          Center(
            child: Text(
              'Your accepted classes will appear here.',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 12,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: classesList.length,
      itemBuilder: (context, index) {
        return _buildRequestCard(classesList[index]);
      },
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Colors.grey.shade50,

      drawer: const StudentDrawer(),

      // APP BAR

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.menu,
            color: Colors.black87,
          ),
          onPressed: () {
            _scaffoldKey.currentState?.openDrawer();
          },
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            buildLogo(),
            const SizedBox(width: 8),
            const Text(
              'House of Tutor',
              style: TextStyle(
                color: Colors.black87,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Cancellation requests',
            icon: const Icon(Icons.event_busy_outlined, color: Color(0xff009688)),
            onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => const ClassCancellationRequestsScreen(isTutor: false),
            )),
          ),
        ],
      ),

      // BODY

      body: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 10,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your Classes',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Manage and view your upcoming tutoring sessions',
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: RefreshIndicator(
                color: primaryColor,
                onRefresh: fetchStudentClasses,
                child: _buildBody(),
              ),
            ),
          ],
        ),
      ),

      // BOTTOM NAVIGATION

      bottomNavigationBar: BottomNavigationBar(
        currentIndex: selectedIndex,
        type: BottomNavigationBarType.fixed,
        selectedItemColor: Colors.teal,
        unselectedItemColor: Colors.grey,
        onTap: onTapBottom,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.calendar_today),
            label: 'Schedule',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.add_box),
            label: 'Add Courses',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.request_page),
            label: 'Request',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.class_),
            label: 'Classes',
          ),
        ],
      ),
    );
  }
}

// ============================================================
// CANCELLATION REASON DIALOG
//
// Owns its TextEditingController, so it is disposed at the
// correct time (after the dialog is fully removed from the tree).
// Pops the reason String, or null if the user pressed Back.
// ============================================================

class _CancellationReasonDialog extends StatefulWidget {
  const _CancellationReasonDialog({required this.quote});

  final Map quote;

  @override
  State<_CancellationReasonDialog> createState() =>
      _CancellationReasonDialogState();
}

class _CancellationReasonDialogState
    extends State<_CancellationReasonDialog> {
  final TextEditingController _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Map quote = widget.quote;
    final bool isLate = quote['isLate'] == true;

    return AlertDialog(
      title: const Text('Request class cancellation'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Class starts: '
              '${quote['classStartsAt']?.toString().replaceFirst('T', ' ') ?? '—'}',
            ),
            const SizedBox(height: 8),
            Text(
              isLate
                  ? 'Late cancellation fee: '
                      '${quote['currency'] ?? 'PKR'} ${quote['cancellationFee'] ?? 0}'
                  : 'No cancellation fee — request is within the '
                      '${quote['allowedHours'] ?? 24}-hour window.',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: isLate
                    ? Colors.deepOrange
                    : Colors.green.shade700,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _reasonController,
              minLines: 2,
              maxLines: 4,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Reason (required)',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Back'),
        ),
        FilledButton(
          onPressed: _reasonController.text.trim().length < 3
              ? null
              : () => Navigator.pop(
                    context,
                    _reasonController.text.trim(),
                  ),
          child: const Text('Send request'),
        ),
      ],
    );
  }
}





























// import 'dart:convert';

// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/StudentHome.dart';
// import 'package:house_of_tutor/StudentAddCourses.dart';
// import 'package:house_of_tutor/StudentCourses.dart';
// import 'package:house_of_tutor/ClassCancellationRequestsScreen.dart';
// import 'package:house_of_tutor/StudentDrawer.dart';
// import 'package:house_of_tutor/services/api_client.dart';

// class StudentAllClasses extends StatefulWidget {
//   const StudentAllClasses({super.key});

//   @override
//   State<StudentAllClasses> createState() => _StudentAllClassesState();
// }

// class _StudentAllClassesState extends State<StudentAllClasses> {
//   static const Color primaryColor = Color(0xff009688);
//   static const String logoPath = 'assets/images/logo.png';

//   bool isLoading = true;

//   List<dynamic> classesList = [];

//   String errorMessage = '';

//   final GlobalKey<ScaffoldState> _scaffoldKey =
//       GlobalKey<ScaffoldState>();

//   int selectedIndex = 3;

//   // Prevent duplicate leave-course requests.
//   final Set<int> _leavingGroups = {};

//   @override
//   void initState() {
//     super.initState();
//     fetchStudentClasses();
//   }

//   // ============================================================
//   // BOTTOM NAVIGATION
//   // ============================================================

//   void onTapBottom(int index) {
//     if (index == selectedIndex) return;

//     Widget? screen;

//     switch (index) {
//       case 0:
//         screen = const StudentHome();
//         break;
//       case 1:
//         screen = const StudentAddCourses();
//         break;
//       case 2:
//         screen = const StudentCourses();
//         break;
//       case 3:
//         return;
//     }

//     if (screen != null) {
//       Navigator.pushReplacement(
//         context,
//         MaterialPageRoute(builder: (_) => screen!),
//       );
//     }
//   }

//   // ============================================================
//   // FETCH STUDENT CLASSES
//   //
//   // GET /api/Student/all-classes
//   //
//   // IMPORTANT:
//   // Response must contain request_group_id.
//   // ============================================================

//   Future<void> fetchStudentClasses() async {
//     if (!mounted) return;

//     setState(() {
//       isLoading = true;
//       errorMessage = '';
//     });

//     try {
//       final response = await ApiClient.get(
//         '/api/Student/all-classes',
//       );

//       debugPrint('All Classes Status: ${response.statusCode}');
//       debugPrint('All Classes Body: ${response.body}');

//       if (!mounted) return;

//       if (response.statusCode >= 200 &&
//           response.statusCode < 300) {
//         final dynamic decoded =
//             await ApiClient.decodeJson(response);

//         if (!mounted) return;

//         List<dynamic> items = [];

//         if (decoded is Map) {
//           if (decoded['data'] is List) {
//             items = decoded['data'];
//           } else {
//             errorMessage = _text(
//               decoded['message'],
//               'Unable to load student classes.',
//             );
//           }
//         } else if (decoded is List) {
//           items = decoded;
//         }

//         setState(() {
//           classesList = items;
//           isLoading = false;
//         });
//       } else {
//         setState(() {
//           classesList = [];
//           errorMessage =
//               ApiClient.messageFromBody(response.body) ??
//                   'Failed to load classes. Status: ${response.statusCode}';
//           isLoading = false;
//         });
//       }
//     } catch (e) {
//       debugPrint('All Classes Error: $e');

//       if (!mounted) return;

//       setState(() {
//         classesList = [];
//         errorMessage = 'An error occurred: $e';
//         isLoading = false;
//       });
//     }
//   }

//   // ============================================================
//   // HELPERS
//   // ============================================================

//   String _text(dynamic value, String fallback) {
//     if (value == null) return fallback;

//     final String result = value.toString().trim();

//     if (result.isEmpty || result.toLowerCase() == 'null') {
//       return fallback;
//     }

//     return result;
//   }

//   int? _toInt(dynamic value) {
//     if (value == null) return null;

//     if (value is int) return value;

//     if (value is num) return value.toInt();

//     return int.tryParse(value.toString().trim());
//   }

//   double _toDouble(dynamic value) {
//     if (value == null) return 0;

//     if (value is num) return value.toDouble();

//     return double.tryParse(value.toString()) ?? 0;
//   }

//   String _formatMoney(dynamic value) {
//     return 'Rs. ${_toDouble(value).toStringAsFixed(2)}';
//   }

//   String _formatDate(dynamic value) {
//     final String date = _text(value, '');

//     if (date.isEmpty) return 'Not set';

//     try {
//       final DateTime parsed = DateTime.parse(date);

//       return '${parsed.day.toString().padLeft(2, '0')}-'
//           '${parsed.month.toString().padLeft(2, '0')}-'
//           '${parsed.year}';
//     } catch (_) {
//       return date.contains('T') ? date.split('T').first : date;
//     }
//   }

//   String _formatStatus(dynamic value) {
//     final String status = _text(value, 'Accepted');

//     return status.replaceAllMapped(
//       RegExp(r'(?<=[a-z])(?=[A-Z])'),
//       (match) => ' ',
//     ).toUpperCase();
//   }

//   String _formatRequestType(dynamic value) {
//     final String type = _text(value, 'Normal');

//     return type.replaceAllMapped(
//       RegExp(r'(?<=[a-z])(?=[A-Z])'),
//       (match) => ' ',
//     );
//   }

//   int? _weekdayFromName(String name) {
//     final String day = name.trim().toLowerCase();

//     if (day.length < 3) return null;

//     const Map<String, int> days = {
//       'mon': DateTime.monday,
//       'tue': DateTime.tuesday,
//       'wed': DateTime.wednesday,
//       'thu': DateTime.thursday,
//       'fri': DateTime.friday,
//       'sat': DateTime.saturday,
//       'sun': DateTime.sunday,
//     };

//     return days[day.substring(0, 3)];
//   }

//   // ============================================================
//   // LOGO
//   // ============================================================

//   Widget buildLogo() {
//     return Image.asset(
//       logoPath,
//       height: 32,
//       width: 32,
//       fit: BoxFit.contain,
//       errorBuilder: (context, error, stackTrace) {
//         return Container(
//           padding: const EdgeInsets.all(6),
//           decoration: BoxDecoration(
//             color: Colors.teal.shade50,
//             borderRadius: BorderRadius.circular(8),
//           ),
//           child: const Icon(
//             Icons.school,
//             color: primaryColor,
//             size: 20,
//           ),
//         );
//       },
//     );
//   }

//   // ============================================================
//   // LEAVE COURSE
//   //
//   // POST /api/Student/leave-course
//   //
//   // Request:
//   // {
//   //   "request_group_id": 1009
//   // }
//   //
//   // Backend response:
//   // {
//   //   "success": true,
//   //   "already_processed": false,
//   //   "message": "...",
//   //   "request_group_id": 1009,
//   //   "student_id": 1,
//   //   "tutor_id": 2,
//   //   "course_id": 5,
//   //   "completed_classes": 2,
//   //   "completed_hours": 2,
//   //   "hourly_rate": 2300,
//   //   "payable_amount": 4600,
//   //   "cancelled_future_classes": 14
//   // }
//   // ============================================================

//   Future<void> leaveCourse(int requestGroupId) async {
//     if (requestGroupId <= 0) {
//       _showMessage(
//         'Invalid request group ID.',
//         isError: true,
//       );
//       return;
//     }

//     if (_leavingGroups.contains(requestGroupId)) return;

//     setState(() {
//       _leavingGroups.add(requestGroupId);
//     });

//     try {
//       final response = await ApiClient.post(
//         '/api/Student/leave-course',
//         {
//           'request_group_id': requestGroupId,
//         },
//       );

//       debugPrint(
//         'Leave Course Status: ${response.statusCode}',
//       );

//       debugPrint(
//         'Leave Course Body: ${response.body}',
//       );

//       if (!mounted) return;

//       final dynamic decoded =
//           await ApiClient.decodeJson(response);

//       if (response.statusCode >= 200 &&
//           response.statusCode < 300) {
//         if (decoded is! Map) {
//           _showMessage(
//             'Invalid server response.',
//             isError: true,
//           );
//           return;
//         }

//         final bool success = decoded['success'] == true;

//         if (!success) {
//           _showMessage(
//             _text(
//               decoded['message'],
//               'Unable to leave the course.',
//             ),
//             isError: true,
//           );
//           return;
//         }

//         // Display the financial calculation returned by backend.
//         _showLeaveCourseResult(decoded);

//         // Refresh classes after successful processing.
//         await fetchStudentClasses();
//       } else {
//         final String message =
//             decoded is Map
//                 ? _text(
//                     decoded['message'],
//                     'Unable to leave the course.',
//                   )
//                 : ApiClient.messageFromBody(response.body) ??
//                     'Unable to leave the course.';

//         _showMessage(message, isError: true);
//       }
//     } catch (e) {
//       debugPrint('Leave Course Error: $e');

//       if (mounted) {
//         _showMessage(
//           'Error leaving course: $e',
//           isError: true,
//         );
//       }
//     } finally {
//       if (mounted) {
//         setState(() {
//           _leavingGroups.remove(requestGroupId);
//         });
//       }
//     }
//   }

//   // ============================================================
//   // LEAVE COURSE CONFIRMATION
//   // ============================================================

//   Future<void> confirmLeaveCourse({
//     required int requestGroupId,
//     required String courseName,
//     required String tutorName,
//   }) async {
//     if (_leavingGroups.contains(requestGroupId)) return;

//     final bool? confirmed = await showDialog<bool>(
//       context: context,
//       barrierDismissible: false,
//       builder: (dialogContext) {
//         return AlertDialog(
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(16),
//           ),
//           title: const Row(
//             children: [
//               Icon(
//                 Icons.warning_amber_rounded,
//                 color: Colors.orange,
//                 size: 27,
//               ),
//               SizedBox(width: 8),
//               Expanded(
//                 child: Text(
//                   'Leave Course?',
//                   style: TextStyle(
//                     fontWeight: FontWeight.bold,
//                     fontSize: 19,
//                   ),
//                 ),
//               ),
//             ],
//           ),
//           content: Column(
//             mainAxisSize: MainAxisSize.min,
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               const Text(
//                 'Are you sure you want to leave this course?',
//                 style: TextStyle(fontSize: 14),
//               ),
//               const SizedBox(height: 15),

//               _buildDialogInfo('Course', courseName),
//               const SizedBox(height: 8),
//               _buildDialogInfo('Tutor', tutorName),

//               const SizedBox(height: 15),

//               Container(
//                 padding: const EdgeInsets.all(12),
//                 decoration: BoxDecoration(
//                   color: Colors.orange.shade50,
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//                 child: const Text(
//                   'Your future classes will be cancelled. '
//                   'The payable amount will be calculated '
//                   'according to the classes already completed.',
//                   style: TextStyle(
//                     color: Colors.deepOrange,
//                     fontSize: 12,
//                   ),
//                 ),
//               ),
//             ],
//           ),
//           actions: [
//             TextButton(
//               onPressed: () {
//                 Navigator.pop(dialogContext, false);
//               },
//               child: const Text(
//                 'Cancel',
//                 style: TextStyle(color: Colors.grey),
//               ),
//             ),
//             ElevatedButton(
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: Colors.red,
//                 foregroundColor: Colors.white,
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(8),
//                 ),
//               ),
//               onPressed: () {
//                 Navigator.pop(dialogContext, true);
//               },
//               child: const Text('Yes, Leave Course'),
//             ),
//           ],
//         );
//       },
//     );

//     if (confirmed == true && mounted) {
//       await leaveCourse(requestGroupId);
//     }
//   }

//   Widget _buildDialogInfo(String title, String value) {
//     return Row(
//       crossAxisAlignment: CrossAxisAlignment.start,
//       children: [
//         SizedBox(
//           width: 65,
//           child: Text(
//             '$title:',
//             style: const TextStyle(
//               fontWeight: FontWeight.w600,
//               fontSize: 13,
//             ),
//           ),
//         ),
//         Expanded(
//           child: Text(
//             value,
//             style: const TextStyle(fontSize: 13),
//           ),
//         ),
//       ],
//     );
//   }

//   // ============================================================
//   // LEAVE COURSE RESULT
//   //
//   // Displays completed classes and payable amount.
//   // ============================================================

//   void _showLeaveCourseResult(Map result) {
//     final bool alreadyProcessed =
//         result['already_processed'] == true;

//     final String message = _text(
//       result['message'],
//       'Course leave request processed successfully.',
//     );

//     showDialog(
//       context: context,
//       barrierDismissible: false,
//       builder: (dialogContext) {
//         return AlertDialog(
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(18),
//           ),
//           title: Column(
//             children: [
//               Icon(
//                 alreadyProcessed
//                     ? Icons.info_outline
//                     : Icons.check_circle_outline,
//                 color: alreadyProcessed
//                     ? Colors.orange
//                     : Colors.green,
//                 size: 48,
//               ),
//               const SizedBox(height: 10),
//               Text(
//                 alreadyProcessed
//                     ? 'Already Processed'
//                     : 'Course Left Successfully',
//                 textAlign: TextAlign.center,
//                 style: const TextStyle(
//                   fontSize: 18,
//                   fontWeight: FontWeight.bold,
//                 ),
//               ),
//             ],
//           ),
//           content: SingleChildScrollView(
//             child: Column(
//               mainAxisSize: MainAxisSize.min,
//               children: [
//                 Text(
//                   message,
//                   textAlign: TextAlign.center,
//                   style: const TextStyle(
//                     fontSize: 13,
//                     color: Colors.grey,
//                   ),
//                 ),

//                 const SizedBox(height: 18),

//                 _buildResultRow(
//                   'Completed Classes',
//                   '${_text(result['completed_classes'], '0')}',
//                   Icons.check_circle_outline,
//                 ),

//                 _buildResultRow(
//                   'Completed Hours',
//                   '${_text(result['completed_hours'], '0')}',
//                   Icons.access_time,
//                 ),

//                 _buildResultRow(
//                   'Hourly Rate',
//                   _formatMoney(result['hourly_rate']),
//                   Icons.payments_outlined,
//                 ),

//                 _buildResultRow(
//                   'Payable Amount',
//                   _formatMoney(result['payable_amount']),
//                   Icons.account_balance_wallet_outlined,
//                   highlight: true,
//                 ),

//                 _buildResultRow(
//                   'Future Classes Cancelled',
//                   '${_text(result['cancelled_future_classes'], '0')}',
//                   Icons.event_busy_outlined,
//                 ),

//                 const SizedBox(height: 12),

//                 Container(
//                   width: double.infinity,
//                   padding: const EdgeInsets.all(12),
//                   decoration: BoxDecoration(
//                     color: Colors.teal.shade50,
//                     borderRadius: BorderRadius.circular(10),
//                   ),
//                   child: const Text(
//                     'The payable amount is calculated '
//                     'according to the completed classes '
//                     'and the tutor hourly rate.',
//                     textAlign: TextAlign.center,
//                     style: TextStyle(
//                       fontSize: 12,
//                       color: Colors.black87,
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ),
//           actions: [
//             SizedBox(
//               width: double.infinity,
//               child: ElevatedButton(
//                 style: ElevatedButton.styleFrom(
//                   backgroundColor: primaryColor,
//                   foregroundColor: Colors.white,
//                   padding: const EdgeInsets.symmetric(vertical: 12),
//                   shape: RoundedRectangleBorder(
//                     borderRadius: BorderRadius.circular(10),
//                   ),
//                 ),
//                 onPressed: () {
//                   Navigator.pop(dialogContext);
//                 },
//                 child: const Text(
//                   'OK',
//                   style: TextStyle(fontWeight: FontWeight.bold),
//                 ),
//               ),
//             ),
//           ],
//         );
//       },
//     );
//   }

//   Widget _buildResultRow(
//     String title,
//     String value,
//     IconData icon, {
//     bool highlight = false,
//   }) {
//     return Container(
//       margin: const EdgeInsets.only(bottom: 9),
//       padding: const EdgeInsets.all(10),
//       decoration: BoxDecoration(
//         color: highlight
//             ? Colors.teal.shade50
//             : Colors.grey.shade50,
//         borderRadius: BorderRadius.circular(9),
//         border: highlight
//             ? Border.all(color: primaryColor.withOpacity(0.3))
//             : null,
//       ),
//       child: Row(
//         children: [
//           Icon(
//             icon,
//             color: primaryColor,
//             size: 19,
//           ),
//           const SizedBox(width: 9),
//           Expanded(
//             child: Text(
//               title,
//               style: TextStyle(
//                 fontSize: 12,
//                 fontWeight:
//                     highlight ? FontWeight.bold : FontWeight.w500,
//               ),
//             ),
//           ),
//           Text(
//             value,
//             style: TextStyle(
//               fontSize: 12,
//               fontWeight: FontWeight.bold,
//               color: highlight ? primaryColor : Colors.black87,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   void _showMessage(
//     String message, {
//     bool isError = false,
//   }) {
//     if (!mounted) return;

//     ScaffoldMessenger.of(context).showSnackBar(
//       SnackBar(
//         content: Text(message),
//         backgroundColor: isError ? Colors.red : primaryColor,
//         behavior: SnackBarBehavior.floating,
//       ),
//     );
//   }

//   // ============================================================
//   // PICK DATE FOR SLOT
//   // ============================================================

//   Future<DateTime?> _pickDateForSlot(
//     BuildContext pickerContext,
//     String slotDay,
//   ) {
//     final DateTime now = DateTime.now();

//     final DateTime today = DateTime(
//       now.year,
//       now.month,
//       now.day,
//     );

//     final DateTime lastDate =
//         today.add(const Duration(days: 90));

//     final int? weekday = _weekdayFromName(slotDay);

//     DateTime initialDate = today;

//     if (weekday != null) {
//       for (int i = 0; i <= 7; i++) {
//         final DateTime date = today.add(Duration(days: i));

//         if (date.weekday == weekday) {
//           initialDate = date;
//           break;
//         }
//       }
//     }

//     return showDatePicker(
//       context: pickerContext,
//       initialDate: initialDate,
//       firstDate: today,
//       lastDate: lastDate,
//       helpText: weekday == null
//           ? 'Select date'
//           : 'Select a $slotDay',
//       selectableDayPredicate: (DateTime day) {
//         if (weekday == null) return true;
//         return day.weekday == weekday;
//       },
//       builder: (context, child) {
//         return Theme(
//           data: ThemeData.light().copyWith(
//             colorScheme: const ColorScheme.light(
//               primary: primaryColor,
//               onPrimary: Colors.white,
//               surface: Colors.white,
//               onSurface: Colors.black,
//             ),
//           ),
//           child: child!,
//         );
//       },
//     );
//   }

//   // ============================================================
//   // AVAILABLE SLOTS
//   //
//   // GET /api/Student/available-slots/{requestId}
//   // ============================================================

//   Future<void> showActionBottomSheet(
//     int requestId,
//     String actionType,
//   ) async {
//     try {
//       if (!mounted) return;

//       ScaffoldMessenger.of(context).showSnackBar(
//         const SnackBar(
//           content: Text('Loading available slots...'),
//           duration: Duration(seconds: 1),
//         ),
//       );

//       final response = await ApiClient.get(
//         '/api/Student/available-slots/$requestId',
//       );

//       debugPrint(
//         'Available Slots Status: ${response.statusCode}',
//       );

//       debugPrint(
//         'Available Slots Body: ${response.body}',
//       );

//       if (!mounted) return;

//       if (response.statusCode == 200) {
//         final dynamic decoded =
//             await ApiClient.decodeJson(response);

//         List<dynamic> slots = [];

//         if (decoded is List) {
//           slots = decoded;
//         } else if (decoded is Map &&
//             decoded['data'] is List) {
//           slots = decoded['data'];
//         }

//         if (!mounted) return;

//         showModalBottomSheet(
//           context: context,
//           isScrollControlled: true,
//           backgroundColor: Colors.white,
//           shape: const RoundedRectangleBorder(
//             borderRadius: BorderRadius.vertical(
//               top: Radius.circular(20),
//             ),
//           ),
//           builder: (sheetContext) {
//             return SafeArea(
//               child: Padding(
//                 padding: const EdgeInsets.all(20),
//                 child: Column(
//                   mainAxisSize: MainAxisSize.min,
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Center(
//                       child: Container(
//                         width: 40,
//                         height: 4,
//                         decoration: BoxDecoration(
//                           color: Colors.grey.shade300,
//                           borderRadius: BorderRadius.circular(2),
//                         ),
//                       ),
//                     ),
//                     const SizedBox(height: 15),
//                     Row(
//                       mainAxisAlignment:
//                           MainAxisAlignment.spaceBetween,
//                       children: [
//                         Expanded(
//                           child: Text(
//                             actionType == 'Reschedule'
//                                 ? 'Re-Schedule Class'
//                                 : 'Pre-Schedule Class',
//                             style: const TextStyle(
//                               fontSize: 18,
//                               fontWeight: FontWeight.bold,
//                               color: Colors.black87,
//                             ),
//                           ),
//                         ),
//                         IconButton(
//                           icon: const Icon(
//                             Icons.close,
//                             color: Colors.grey,
//                           ),
//                           onPressed: () {
//                             Navigator.pop(sheetContext);
//                           },
//                         ),
//                       ],
//                     ),
//                     const Text(
//                       'Choose an available time slot from your tutor.',
//                       style: TextStyle(
//                         fontSize: 13,
//                         color: Colors.grey,
//                       ),
//                     ),
//                     const SizedBox(height: 15),
//                     SizedBox(
//                       height: 300,
//                       child: slots.isEmpty
//                           ? const Center(
//                               child: Text(
//                                 'No available slots found.',
//                                 style: TextStyle(color: Colors.grey),
//                               ),
//                             )
//                           : ListView.builder(
//                               itemCount: slots.length,
//                               itemBuilder: (context, index) {
//                                 final dynamic slot = slots[index];

//                                 if (slot is! Map) {
//                                   return const SizedBox.shrink();
//                                 }

//                                 final String slotDay =
//                                     _text(slot['day'], '');

//                                 final String slotTime =
//                                     _text(slot['time'], '');

//                                 return Container(
//                                   margin: const EdgeInsets.only(
//                                     bottom: 10,
//                                   ),
//                                   padding: const EdgeInsets.all(12),
//                                   decoration: BoxDecoration(
//                                     color: Colors.white,
//                                     borderRadius:
//                                         BorderRadius.circular(12),
//                                     border: Border.all(
//                                       color: Colors.grey.shade200,
//                                     ),
//                                   ),
//                                   child: Row(
//                                     children: [
//                                       Container(
//                                         padding:
//                                             const EdgeInsets.all(8),
//                                         decoration: BoxDecoration(
//                                           color: Colors.teal.shade50,
//                                           borderRadius:
//                                               BorderRadius.circular(8),
//                                         ),
//                                         child: const Icon(
//                                           Icons.calendar_today,
//                                           color: primaryColor,
//                                           size: 18,
//                                         ),
//                                       ),
//                                       const SizedBox(width: 12),
//                                       Expanded(
//                                         child: Column(
//                                           crossAxisAlignment:
//                                               CrossAxisAlignment.start,
//                                           children: [
//                                             Text(
//                                               slotDay,
//                                               style: const TextStyle(
//                                                 fontWeight:
//                                                     FontWeight.bold,
//                                                 fontSize: 14,
//                                               ),
//                                             ),
//                                             const SizedBox(height: 3),
//                                             Text(
//                                               slotTime,
//                                               style: TextStyle(
//                                                 color: Colors
//                                                     .grey.shade600,
//                                                 fontSize: 13,
//                                               ),
//                                             ),
//                                           ],
//                                         ),
//                                       ),
//                                       ElevatedButton(
//                                         style: ElevatedButton.styleFrom(
//                                           backgroundColor:
//                                               Colors.teal.shade50,
//                                           foregroundColor: primaryColor,
//                                           elevation: 0,
//                                           shape: RoundedRectangleBorder(
//                                             borderRadius:
//                                                 BorderRadius.circular(8),
//                                           ),
//                                         ),
//                                         onPressed: slotDay.isEmpty ||
//                                                 slotTime.isEmpty
//                                             ? null
//                                             : () async {
//                                                 final DateTime?
//                                                     pickedDate =
//                                                     await _pickDateForSlot(
//                                                   sheetContext,
//                                                   slotDay,
//                                                 );

//                                                 if (pickedDate != null &&
//                                                     sheetContext.mounted) {
//                                                   Navigator.pop(
//                                                     sheetContext,
//                                                   );

//                                                   submitScheduleRequest(
//                                                     requestId,
//                                                     slotDay,
//                                                     slotTime,
//                                                     pickedDate,
//                                                     actionType,
//                                                   );
//                                                 }
//                                               },
//                                         child: const Text(
//                                           'Select >',
//                                           style: TextStyle(
//                                             fontWeight: FontWeight.bold,
//                                           ),
//                                         ),
//                                       ),
//                                     ],
//                                   ),
//                                 );
//                               },
//                             ),
//                     ),
//                     const SizedBox(height: 10),
//                     SizedBox(
//                       width: double.infinity,
//                       child: OutlinedButton(
//                         style: OutlinedButton.styleFrom(
//                           shape: RoundedRectangleBorder(
//                             borderRadius: BorderRadius.circular(12),
//                           ),
//                           padding: const EdgeInsets.symmetric(
//                             vertical: 12,
//                           ),
//                         ),
//                         onPressed: () {
//                           Navigator.pop(sheetContext);
//                         },
//                         child: const Text(
//                           'Cancel',
//                           style: TextStyle(
//                             color: Colors.black87,
//                             fontWeight: FontWeight.bold,
//                           ),
//                         ),
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             );
//           },
//         );
//       } else {
//         final String message =
//             ApiClient.messageFromBody(response.body) ??
//                 'Failed to fetch available slots.';

//         _showMessage(message, isError: true);
//       }
//     } catch (e) {
//       if (!mounted) return;

//       _showMessage(
//         'Error loading available slots: $e',
//         isError: true,
//       );
//     }
//   }

//   // ============================================================
//   // SUBMIT RESCHEDULE / PRESCHEDULE
//   // ============================================================

//   Future<void> submitScheduleRequest(
//     int parentRequestId,
//     String day,
//     String time,
//     DateTime newDate,
//     String actionType,
//   ) async {
//     try {
//       final String endpoint =
//           actionType == 'Reschedule'
//               ? '/api/Student/create-reschedule'
//               : '/api/Student/create-preschedule';

//       final response = await ApiClient.post(
//         endpoint,
//         {
//           'parentRequestId': parentRequestId,
//           'day': day,
//           'time': time,
//           'newClassDate': newDate.toIso8601String(),
//         },
//       );

//       debugPrint(
//         '$actionType Status: ${response.statusCode}',
//       );

//       debugPrint(
//         '$actionType Body: ${response.body}',
//       );

//       final dynamic resData =
//           await ApiClient.decodeJson(response);

//       if (!mounted) return;

//       if (response.statusCode >= 200 &&
//           response.statusCode < 300) {
//         final String message = resData is Map
//             ? _text(
//                 resData['message'],
//                 'Request sent successfully.',
//               )
//             : 'Request sent successfully.';

//         _showMessage(message);

//         await fetchStudentClasses();
//       } else {
//         final String message = resData is Map
//             ? _text(
//                 resData['message'],
//                 'Failed to submit request.',
//               )
//             : resData.toString();

//         _showMessage(message, isError: true);
//       }
//     } catch (e) {
//       if (!mounted) return;

//       _showMessage(
//         'Error submitting request: $e',
//         isError: true,
//       );
//     }
//   }

//   Future<void> _requestCancellation(int requestId) async {
//     try {
//       final quoteResponse = await ApiClient.get('/api/ClassCancellation/quote/$requestId');
//       final quote = jsonDecode(quoteResponse.body);
//       if (quoteResponse.statusCode != 200) {
//         final message = quote is Map ? (quote['message'] ?? 'Could not calculate the cancellation fee.') : 'Could not calculate the cancellation fee.';
//         _showMessage(message.toString(), isError: true);
//         return;
//       }

//       final reasonController = TextEditingController();
//       final reason = await showDialog<String?>(
//         context: context,
//         builder: (dialogContext) => StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
//           title: const Text('Request class cancellation'),
//           content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
//             Text('Class starts: ${quote['classStartsAt']?.toString().replaceFirst('T', ' ') ?? '—'}'),
//             const SizedBox(height: 8),
//             Text(quote['isLate'] == true
//               ? 'Late cancellation fee: ${quote['currency'] ?? 'PKR'} ${quote['cancellationFee'] ?? 0}'
//               : 'No cancellation fee — request is within the ${quote['allowedHours'] ?? 24}-hour window.',
//               style: TextStyle(fontWeight: FontWeight.w700, color: quote['isLate'] == true ? Colors.deepOrange : Colors.green.shade700)),
//             const SizedBox(height: 14),
//             TextField(controller: reasonController, minLines: 2, maxLines: 4, maxLength: 1000,
//               decoration: const InputDecoration(labelText: 'Reason (required)', border: OutlineInputBorder()),
//               onChanged: (_) => setDialogState(() {})),
//           ])),
//           actions: [
//             TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Back')),
//             FilledButton(onPressed: reasonController.text.trim().length < 3 ? null : () => Navigator.pop(dialogContext, reasonController.text.trim()), child: const Text('Send request')),
//           ],
//         )),
//       );
//       reasonController.dispose();
//       if (reason == null) return;

//       final response = await ApiClient.post('/api/ClassCancellation/request/$requestId', {'reason': reason});
//       final result = jsonDecode(response.body);
//       if (response.statusCode == 200) {
//         _showMessage(result is Map ? (result['message'] ?? 'Cancellation request sent.').toString() : 'Cancellation request sent.');
//       } else {
//         _showMessage(result is Map ? (result['message'] ?? 'Unable to send request.').toString() : 'Unable to send request.', isError: true);
//       }
//     } catch (e) {
//       if (!mounted) return;
//       _showMessage('Unable to request cancellation: $e', isError: true);
//     }
//   }

//   // ============================================================
//   // REQUEST / CLASS CARD
//   // ============================================================

//   Widget _buildRequestCard(dynamic cls) {
//     if (cls is! Map) {
//       return const SizedBox.shrink();
//     }

//     final int? requestId = _toInt(cls['request_id']);

//     // Do NOT use request_id as request_group_id.
//     final int? requestGroupId =
//         _toInt(cls['request_group_id']);

//     final String courseName =
//         _text(cls['course_name'], 'Course');

//     final String tutorName =
//         _text(cls['tutor_name'], 'Tutor');

//     final String classDate =
//         _formatDate(cls['class_date']);

//     final String day = _text(cls['day'], '');

//     final String time = _text(cls['time'], 'Not set');

//     final String status = _formatStatus(cls['status']);

//     final String requestType =
//         _formatRequestType(cls['request_type']);

//     final bool isLeaving = requestGroupId != null &&
//         _leavingGroups.contains(requestGroupId);

//     return Container(
//       margin: const EdgeInsets.only(bottom: 16),
//       padding: const EdgeInsets.all(16),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(16),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.04),
//             blurRadius: 8,
//             offset: const Offset(0, 2),
//           ),
//         ],
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           // COURSE INFORMATION

//           Row(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               Container(
//                 width: 40,
//                 height: 40,
//                 decoration: BoxDecoration(
//                   color: Colors.teal.shade50,
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//                 child: const Icon(
//                   Icons.school,
//                   color: primaryColor,
//                   size: 20,
//                 ),
//               ),
//               const SizedBox(width: 12),
//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       courseName,
//                       maxLines: 2,
//                       overflow: TextOverflow.ellipsis,
//                       style: const TextStyle(
//                         fontSize: 16,
//                         fontWeight: FontWeight.bold,
//                         color: Colors.black87,
//                       ),
//                     ),
//                     const SizedBox(height: 3),
//                     Text(
//                       '$requestType Class',
//                       style: TextStyle(
//                         fontSize: 12,
//                         color: Colors.grey.shade500,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//               const SizedBox(width: 8),
//               Container(
//                 padding: const EdgeInsets.symmetric(
//                   horizontal: 10,
//                   vertical: 5,
//                 ),
//                 decoration: BoxDecoration(
//                   color: Colors.green.shade50,
//                   borderRadius: BorderRadius.circular(12),
//                 ),
//                 child: Text(
//                   status,
//                   textAlign: TextAlign.center,
//                   style: TextStyle(
//                     color: Colors.green.shade800,
//                     fontSize: 10,
//                     fontWeight: FontWeight.bold,
//                   ),
//                 ),
//               ),
//             ],
//           ),

//           const Padding(
//             padding: EdgeInsets.symmetric(vertical: 12),
//             child: Divider(
//               height: 1,
//               color: Colors.black12,
//             ),
//           ),

//           // TUTOR

//           _buildInfoRow(
//             icon: Icons.person_outline,
//             title: 'Tutor',
//             value: tutorName,
//           ),

//           const SizedBox(height: 8),

//           // CLASS DATE

//           _buildInfoRow(
//             icon: Icons.calendar_today_outlined,
//             title: 'Class Date',
//             value: day.isEmpty ? classDate : '$classDate ($day)',
//           ),

//           const SizedBox(height: 8),

//           // CLASS TIME

//           _buildInfoRow(
//             icon: Icons.access_time_outlined,
//             title: 'Time',
//             value: time,
//           ),

//           const SizedBox(height: 16),

//           // RESCHEDULE / PRESCHEDULE

//           Row(
//             children: [
//               Expanded(
//                 child: _buildActionButton(
//                   icon: Icons.edit_calendar,
//                   label: 'Re-Schedule',
//                   onPressed: requestId == null
//                       ? null
//                       : () {
//                           showActionBottomSheet(
//                             requestId,
//                             'Reschedule',
//                           );
//                         },
//                 ),
//               ),
//               const SizedBox(width: 10),
//               Expanded(
//                 child: _buildActionButton(
//                   icon: Icons.update,
//                   label: 'Pre-Schedule',
//                   onPressed: requestId == null
//                       ? null
//                       : () {
//                           showActionBottomSheet(
//                             requestId,
//                             'Preschedule',
//                           );
//                         },
//                 ),
//               ),
//             ],
//           ),

//           if ((cls['status'] ?? '').toString().toLowerCase() == 'accepted') ...[
//             const SizedBox(height: 12),
//             SizedBox(
//               width: double.infinity,
//               child: OutlinedButton.icon(
//                 onPressed: requestId == null ? null : () => _requestCancellation(requestId),
//                 icon: const Icon(Icons.event_busy_outlined),
//                 label: const Text('Request Class Cancellation'),
//                 style: OutlinedButton.styleFrom(foregroundColor: Colors.deepOrange, side: BorderSide(color: Colors.deepOrange.shade200)),
//               ),
//             ),
//           ],

//           const SizedBox(height: 12),

//           // ====================================================
//           // LEAVE COURSE BUTTON
//           // ====================================================

//           SizedBox(
//             width: double.infinity,
//             child: ElevatedButton.icon(
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: Colors.red.shade50,
//                 foregroundColor: Colors.red.shade700,
//                 disabledBackgroundColor: Colors.grey.shade100,
//                 disabledForegroundColor: Colors.grey,
//                 elevation: 0,
//                 padding: const EdgeInsets.symmetric(vertical: 12),
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(10),
//                   side: BorderSide(
//                     color: Colors.red.shade100,
//                   ),
//                 ),
//               ),
//               onPressed: requestGroupId == null ||
//                       requestGroupId <= 0 ||
//                       isLeaving
//                   ? null
//                   : () {
//                       confirmLeaveCourse(
//                         requestGroupId: requestGroupId,
//                         courseName: courseName,
//                         tutorName: tutorName,
//                       );
//                     },
//               icon: isLeaving
//                   ? const SizedBox(
//                       height: 17,
//                       width: 17,
//                       child: CircularProgressIndicator(
//                         strokeWidth: 2,
//                         color: Colors.red,
//                       ),
//                     )
//                   : const Icon(
//                       Icons.exit_to_app,
//                       size: 19,
//                     ),
//               label: Text(
//                 isLeaving
//                     ? 'Processing...'
//                     : requestGroupId == null
//                         ? 'Leave Course (ID Missing)'
//                         : 'Leave Course',
//                 style: const TextStyle(
//                   fontWeight: FontWeight.bold,
//                   fontSize: 13,
//                 ),
//               ),
//             ),
//           ),

//           if (requestGroupId == null) ...[
//             const SizedBox(height: 6),
//             Text(
//               'request_group_id is missing from the API response.',
//               style: TextStyle(
//                 fontSize: 10,
//                 color: Colors.red.shade400,
//               ),
//             ),
//           ],
//         ],
//       ),
//     );
//   }

//   // ============================================================
//   // INFORMATION ROW
//   // ============================================================

//   Widget _buildInfoRow({
//     required IconData icon,
//     required String title,
//     required String value,
//   }) {
//     return Row(
//       children: [
//         Icon(
//           icon,
//           size: 17,
//           color: Colors.grey,
//         ),
//         const SizedBox(width: 8),
//         Text(
//           '$title: ',
//           style: const TextStyle(
//             fontSize: 13,
//             fontWeight: FontWeight.w600,
//             color: Colors.black87,
//           ),
//         ),
//         Expanded(
//           child: Text(
//             value,
//             style: const TextStyle(
//               fontSize: 13,
//               color: Colors.black87,
//             ),
//           ),
//         ),
//       ],
//     );
//   }

//   // ============================================================
//   // ACTION BUTTON
//   // ============================================================

//   Widget _buildActionButton({
//     required IconData icon,
//     required String label,
//     required VoidCallback? onPressed,
//   }) {
//     return OutlinedButton.icon(
//       style: OutlinedButton.styleFrom(
//         side: BorderSide(
//           color: Colors.teal.shade100,
//         ),
//         backgroundColor: Colors.teal.shade50.withOpacity(0.5),
//         shape: RoundedRectangleBorder(
//           borderRadius: BorderRadius.circular(10),
//         ),
//         padding: const EdgeInsets.symmetric(
//           vertical: 10,
//           horizontal: 5,
//         ),
//       ),
//       icon: Icon(
//         icon,
//         size: 16,
//         color: primaryColor,
//       ),
//       label: Text(
//         label,
//         maxLines: 1,
//         style: const TextStyle(
//           color: primaryColor,
//           fontWeight: FontWeight.bold,
//           fontSize: 12,
//         ),
//       ),
//       onPressed: onPressed,
//     );
//   }

//   // ============================================================
//   // BODY
//   // ============================================================

//   Widget _buildBody() {
//     if (isLoading) {
//       return const Center(
//         child: CircularProgressIndicator(
//           color: primaryColor,
//         ),
//       );
//     }

//     if (errorMessage.isNotEmpty && classesList.isEmpty) {
//       return ListView(
//         physics: const AlwaysScrollableScrollPhysics(),
//         children: [
//           const SizedBox(height: 120),
//           const Icon(
//             Icons.error_outline,
//             size: 45,
//             color: Colors.grey,
//           ),
//           const SizedBox(height: 12),
//           Padding(
//             padding: const EdgeInsets.symmetric(horizontal: 20),
//             child: Text(
//               errorMessage,
//               style: const TextStyle(
//                 color: Colors.grey,
//                 fontSize: 14,
//               ),
//               textAlign: TextAlign.center,
//             ),
//           ),
//           const SizedBox(height: 15),
//           Center(
//             child: ElevatedButton.icon(
//               onPressed: fetchStudentClasses,
//               icon: const Icon(Icons.refresh),
//               label: const Text('Try Again'),
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: primaryColor,
//                 foregroundColor: Colors.white,
//               ),
//             ),
//           ),
//         ],
//       );
//     }

//     if (classesList.isEmpty) {
//       return ListView(
//         physics: const AlwaysScrollableScrollPhysics(),
//         children: const [
//           SizedBox(height: 110),
//           Icon(
//             Icons.calendar_month_outlined,
//             size: 55,
//             color: Colors.grey,
//           ),
//           SizedBox(height: 15),
//           Center(
//             child: Text(
//               'No classes found right now.',
//               style: TextStyle(
//                 color: Colors.grey,
//                 fontSize: 15,
//               ),
//               textAlign: TextAlign.center,
//             ),
//           ),
//           SizedBox(height: 8),
//           Center(
//             child: Text(
//               'Your accepted classes will appear here.',
//               style: TextStyle(
//                 color: Colors.grey,
//                 fontSize: 12,
//               ),
//               textAlign: TextAlign.center,
//             ),
//           ),
//         ],
//       );
//     }

//     return ListView.builder(
//       physics: const AlwaysScrollableScrollPhysics(),
//       itemCount: classesList.length,
//       itemBuilder: (context, index) {
//         return _buildRequestCard(classesList[index]);
//       },
//     );
//   }

//   // ============================================================
//   // BUILD
//   // ============================================================

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       key: _scaffoldKey,
//       backgroundColor: Colors.grey.shade50,

//       drawer: const StudentDrawer(),

//       // APP BAR

//       appBar: AppBar(
//         backgroundColor: Colors.white,
//         elevation: 0,
//         leading: IconButton(
//           icon: const Icon(
//             Icons.menu,
//             color: Colors.black87,
//           ),
//           onPressed: () {
//             _scaffoldKey.currentState?.openDrawer();
//           },
//         ),
//         title: Row(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             buildLogo(),
//             const SizedBox(width: 8),
//             const Text(
//               'House of Tutor',
//               style: TextStyle(
//                 color: Colors.black87,
//                 fontWeight: FontWeight.bold,
//                 fontSize: 18,
//               ),
//             ),
//           ],
//         ),
//         centerTitle: true,
//         actions: [
//           IconButton(
//             tooltip: 'Cancellation requests',
//             icon: const Icon(Icons.event_busy_outlined, color: Color(0xff009688)),
//             onPressed: () => Navigator.push(context, MaterialPageRoute(
//               builder: (_) => const ClassCancellationRequestsScreen(isTutor: false),
//             )),
//           ),
//         ],
//       ),

//       // BODY

//       body: Padding(
//         padding: const EdgeInsets.symmetric(
//           horizontal: 20,
//           vertical: 10,
//         ),
//         child: Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             const Text(
//               'Your Classes',
//               style: TextStyle(
//                 fontSize: 22,
//                 fontWeight: FontWeight.bold,
//                 color: Colors.black87,
//               ),
//             ),
//             const SizedBox(height: 4),
//             Text(
//               'Manage and view your upcoming tutoring sessions',
//               style: TextStyle(
//                 fontSize: 13,
//                 color: Colors.grey.shade600,
//               ),
//             ),
//             const SizedBox(height: 16),
//             Expanded(
//               child: RefreshIndicator(
//                 color: primaryColor,
//                 onRefresh: fetchStudentClasses,
//                 child: _buildBody(),
//               ),
//             ),
//           ],
//         ),
//       ),

//       // BOTTOM NAVIGATION

//       bottomNavigationBar: BottomNavigationBar(
//         currentIndex: selectedIndex,
//         type: BottomNavigationBarType.fixed,
//         selectedItemColor: Colors.teal,
//         unselectedItemColor: Colors.grey,
//         onTap: onTapBottom,
//         items: const [
//           BottomNavigationBarItem(
//             icon: Icon(Icons.calendar_today),
//             label: 'Schedule',
//           ),
//           BottomNavigationBarItem(
//             icon: Icon(Icons.add_box),
//             label: 'Add Courses',
//           ),
//           BottomNavigationBarItem(
//             icon: Icon(Icons.request_page),
//             label: 'Request',
//           ),
//           BottomNavigationBarItem(
//             icon: Icon(Icons.class_),
//             label: 'Classes',
//           ),
//         ],
//       ),
//     );
//   }
// }









































// // import 'package:flutter/material.dart';
// // import 'package:house_of_tutor/StudentHome.dart';
// // import 'package:house_of_tutor/StudentAddCourses.dart';
// // import 'package:house_of_tutor/StudentCourses.dart';
// // import 'package:house_of_tutor/StudentDrawer.dart';
// // import 'package:house_of_tutor/services/api_client.dart';

// // class StudentAllClasses extends StatefulWidget {
// //   const StudentAllClasses({super.key});

// //   @override
// //   State<StudentAllClasses> createState() => _StudentAllClassesState();
// // }

// // class _StudentAllClassesState extends State<StudentAllClasses> {
// //   static const Color primaryColor = Color(0xff009688);
// //   static const String logoPath = 'assets/images/logo.png';

// //   bool isLoading = true;

// //   List<dynamic> classesList = [];

// //   String errorMessage = '';

// //   final GlobalKey<ScaffoldState> _scaffoldKey =
// //       GlobalKey<ScaffoldState>();

// //   int selectedIndex = 3;

// //   // Prevent duplicate leave-course requests.
// //   final Set<int> _leavingGroups = {};

// //   @override
// //   void initState() {
// //     super.initState();
// //     fetchStudentClasses();
// //   }

// //   // ============================================================
// //   // BOTTOM NAVIGATION
// //   // ============================================================

// //   void onTapBottom(int index) {
// //     if (index == selectedIndex) return;

// //     Widget? screen;

// //     switch (index) {
// //       case 0:
// //         screen = const StudentHome();
// //         break;
// //       case 1:
// //         screen = const StudentAddCourses();
// //         break;
// //       case 2:
// //         screen = const StudentCourses();
// //         break;
// //       case 3:
// //         return;
// //     }

// //     if (screen != null) {
// //       Navigator.pushReplacement(
// //         context,
// //         MaterialPageRoute(builder: (_) => screen!),
// //       );
// //     }
// //   }

// //   // ============================================================
// //   // FETCH STUDENT CLASSES
// //   //
// //   // GET /api/Student/all-classes
// //   //
// //   // IMPORTANT:
// //   // Response must contain request_group_id.
// //   // ============================================================

// //   Future<void> fetchStudentClasses() async {
// //     if (!mounted) return;

// //     setState(() {
// //       isLoading = true;
// //       errorMessage = '';
// //     });

// //     try {
// //       final response = await ApiClient.get(
// //         '/api/Student/all-classes',
// //       );

// //       debugPrint('All Classes Status: ${response.statusCode}');
// //       debugPrint('All Classes Body: ${response.body}');

// //       if (!mounted) return;

// //       if (response.statusCode >= 200 &&
// //           response.statusCode < 300) {
// //         final dynamic decoded =
// //             await ApiClient.decodeJson(response);

// //         if (!mounted) return;

// //         List<dynamic> items = [];

// //         if (decoded is Map) {
// //           if (decoded['data'] is List) {
// //             items = decoded['data'];
// //           } else {
// //             errorMessage = _text(
// //               decoded['message'],
// //               'Unable to load student classes.',
// //             );
// //           }
// //         } else if (decoded is List) {
// //           items = decoded;
// //         }

// //         setState(() {
// //           classesList = items;
// //           isLoading = false;
// //         });
// //       } else {
// //         setState(() {
// //           classesList = [];
// //           errorMessage =
// //               ApiClient.messageFromBody(response.body) ??
// //                   'Failed to load classes. Status: ${response.statusCode}';
// //           isLoading = false;
// //         });
// //       }
// //     } catch (e) {
// //       debugPrint('All Classes Error: $e');

// //       if (!mounted) return;

// //       setState(() {
// //         classesList = [];
// //         errorMessage = 'An error occurred: $e';
// //         isLoading = false;
// //       });
// //     }
// //   }

// //   // ============================================================
// //   // HELPERS
// //   // ============================================================

// //   String _text(dynamic value, String fallback) {
// //     if (value == null) return fallback;

// //     final String result = value.toString().trim();

// //     if (result.isEmpty || result.toLowerCase() == 'null') {
// //       return fallback;
// //     }

// //     return result;
// //   }

// //   int? _toInt(dynamic value) {
// //     if (value == null) return null;

// //     if (value is int) return value;

// //     if (value is num) return value.toInt();

// //     return int.tryParse(value.toString().trim());
// //   }

// //   double _toDouble(dynamic value) {
// //     if (value == null) return 0;

// //     if (value is num) return value.toDouble();

// //     return double.tryParse(value.toString()) ?? 0;
// //   }

// //   String _formatMoney(dynamic value) {
// //     return 'Rs. ${_toDouble(value).toStringAsFixed(2)}';
// //   }

// //   String _formatDate(dynamic value) {
// //     final String date = _text(value, '');

// //     if (date.isEmpty) return 'Not set';

// //     try {
// //       final DateTime parsed = DateTime.parse(date);

// //       return '${parsed.day.toString().padLeft(2, '0')}-'
// //           '${parsed.month.toString().padLeft(2, '0')}-'
// //           '${parsed.year}';
// //     } catch (_) {
// //       return date.contains('T') ? date.split('T').first : date;
// //     }
// //   }

// //   String _formatStatus(dynamic value) {
// //     final String status = _text(value, 'Accepted');

// //     return status.replaceAllMapped(
// //       RegExp(r'(?<=[a-z])(?=[A-Z])'),
// //       (match) => ' ',
// //     ).toUpperCase();
// //   }

// //   String _formatRequestType(dynamic value) {
// //     final String type = _text(value, 'Normal');

// //     return type.replaceAllMapped(
// //       RegExp(r'(?<=[a-z])(?=[A-Z])'),
// //       (match) => ' ',
// //     );
// //   }

// //   int? _weekdayFromName(String name) {
// //     final String day = name.trim().toLowerCase();

// //     if (day.length < 3) return null;

// //     const Map<String, int> days = {
// //       'mon': DateTime.monday,
// //       'tue': DateTime.tuesday,
// //       'wed': DateTime.wednesday,
// //       'thu': DateTime.thursday,
// //       'fri': DateTime.friday,
// //       'sat': DateTime.saturday,
// //       'sun': DateTime.sunday,
// //     };

// //     return days[day.substring(0, 3)];
// //   }

// //   // ============================================================
// //   // LOGO
// //   // ============================================================

// //   Widget buildLogo() {
// //     return Image.asset(
// //       logoPath,
// //       height: 32,
// //       width: 32,
// //       fit: BoxFit.contain,
// //       errorBuilder: (context, error, stackTrace) {
// //         return Container(
// //           padding: const EdgeInsets.all(6),
// //           decoration: BoxDecoration(
// //             color: Colors.teal.shade50,
// //             borderRadius: BorderRadius.circular(8),
// //           ),
// //           child: const Icon(
// //             Icons.school,
// //             color: primaryColor,
// //             size: 20,
// //           ),
// //         );
// //       },
// //     );
// //   }

// //   // ============================================================
// //   // LEAVE COURSE
// //   //
// //   // POST /api/Student/leave-course
// //   //
// //   // Request:
// //   // {
// //   //   "request_group_id": 1009
// //   // }
// //   //
// //   // Backend response:
// //   // {
// //   //   "success": true,
// //   //   "already_processed": false,
// //   //   "message": "...",
// //   //   "request_group_id": 1009,
// //   //   "student_id": 1,
// //   //   "tutor_id": 2,
// //   //   "course_id": 5,
// //   //   "completed_classes": 2,
// //   //   "completed_hours": 2,
// //   //   "hourly_rate": 2300,
// //   //   "payable_amount": 4600,
// //   //   "cancelled_future_classes": 14
// //   // }
// //   // ============================================================

// //   Future<void> leaveCourse(int requestGroupId) async {
// //     if (requestGroupId <= 0) {
// //       _showMessage(
// //         'Invalid request group ID.',
// //         isError: true,
// //       );
// //       return;
// //     }

// //     if (_leavingGroups.contains(requestGroupId)) return;

// //     setState(() {
// //       _leavingGroups.add(requestGroupId);
// //     });

// //     try {
// //       final response = await ApiClient.post(
// //         '/api/Student/leave-course',
// //         {
// //           'request_group_id': requestGroupId,
// //         },
// //       );

// //       debugPrint(
// //         'Leave Course Status: ${response.statusCode}',
// //       );

// //       debugPrint(
// //         'Leave Course Body: ${response.body}',
// //       );

// //       if (!mounted) return;

// //       final dynamic decoded =
// //           await ApiClient.decodeJson(response);

// //       if (response.statusCode >= 200 &&
// //           response.statusCode < 300) {
// //         if (decoded is! Map) {
// //           _showMessage(
// //             'Invalid server response.',
// //             isError: true,
// //           );
// //           return;
// //         }

// //         final bool success = decoded['success'] == true;

// //         if (!success) {
// //           _showMessage(
// //             _text(
// //               decoded['message'],
// //               'Unable to leave the course.',
// //             ),
// //             isError: true,
// //           );
// //           return;
// //         }

// //         // Display the financial calculation returned by backend.
// //         _showLeaveCourseResult(decoded);

// //         // Refresh classes after successful processing.
// //         await fetchStudentClasses();
// //       } else {
// //         final String message =
// //             decoded is Map
// //                 ? _text(
// //                     decoded['message'],
// //                     'Unable to leave the course.',
// //                   )
// //                 : ApiClient.messageFromBody(response.body) ??
// //                     'Unable to leave the course.';

// //         _showMessage(message, isError: true);
// //       }
// //     } catch (e) {
// //       debugPrint('Leave Course Error: $e');

// //       if (mounted) {
// //         _showMessage(
// //           'Error leaving course: $e',
// //           isError: true,
// //         );
// //       }
// //     } finally {
// //       if (mounted) {
// //         setState(() {
// //           _leavingGroups.remove(requestGroupId);
// //         });
// //       }
// //     }
// //   }

// //   // ============================================================
// //   // LEAVE COURSE CONFIRMATION
// //   // ============================================================

// //   Future<void> confirmLeaveCourse({
// //     required int requestGroupId,
// //     required String courseName,
// //     required String tutorName,
// //   }) async {
// //     if (_leavingGroups.contains(requestGroupId)) return;

// //     final bool? confirmed = await showDialog<bool>(
// //       context: context,
// //       barrierDismissible: false,
// //       builder: (dialogContext) {
// //         return AlertDialog(
// //           shape: RoundedRectangleBorder(
// //             borderRadius: BorderRadius.circular(16),
// //           ),
// //           title: const Row(
// //             children: [
// //               Icon(
// //                 Icons.warning_amber_rounded,
// //                 color: Colors.orange,
// //                 size: 27,
// //               ),
// //               SizedBox(width: 8),
// //               Expanded(
// //                 child: Text(
// //                   'Leave Course?',
// //                   style: TextStyle(
// //                     fontWeight: FontWeight.bold,
// //                     fontSize: 19,
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           ),
// //           content: Column(
// //             mainAxisSize: MainAxisSize.min,
// //             crossAxisAlignment: CrossAxisAlignment.start,
// //             children: [
// //               const Text(
// //                 'Are you sure you want to leave this course?',
// //                 style: TextStyle(fontSize: 14),
// //               ),
// //               const SizedBox(height: 15),

// //               _buildDialogInfo('Course', courseName),
// //               const SizedBox(height: 8),
// //               _buildDialogInfo('Tutor', tutorName),

// //               const SizedBox(height: 15),

// //               Container(
// //                 padding: const EdgeInsets.all(12),
// //                 decoration: BoxDecoration(
// //                   color: Colors.orange.shade50,
// //                   borderRadius: BorderRadius.circular(10),
// //                 ),
// //                 child: const Text(
// //                   'Your future classes will be cancelled. '
// //                   'The payable amount will be calculated '
// //                   'according to the classes already completed.',
// //                   style: TextStyle(
// //                     color: Colors.deepOrange,
// //                     fontSize: 12,
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           ),
// //           actions: [
// //             TextButton(
// //               onPressed: () {
// //                 Navigator.pop(dialogContext, false);
// //               },
// //               child: const Text(
// //                 'Cancel',
// //                 style: TextStyle(color: Colors.grey),
// //               ),
// //             ),
// //             ElevatedButton(
// //               style: ElevatedButton.styleFrom(
// //                 backgroundColor: Colors.red,
// //                 foregroundColor: Colors.white,
// //                 shape: RoundedRectangleBorder(
// //                   borderRadius: BorderRadius.circular(8),
// //                 ),
// //               ),
// //               onPressed: () {
// //                 Navigator.pop(dialogContext, true);
// //               },
// //               child: const Text('Yes, Leave Course'),
// //             ),
// //           ],
// //         );
// //       },
// //     );

// //     if (confirmed == true && mounted) {
// //       await leaveCourse(requestGroupId);
// //     }
// //   }

// //   Widget _buildDialogInfo(String title, String value) {
// //     return Row(
// //       crossAxisAlignment: CrossAxisAlignment.start,
// //       children: [
// //         SizedBox(
// //           width: 65,
// //           child: Text(
// //             '$title:',
// //             style: const TextStyle(
// //               fontWeight: FontWeight.w600,
// //               fontSize: 13,
// //             ),
// //           ),
// //         ),
// //         Expanded(
// //           child: Text(
// //             value,
// //             style: const TextStyle(fontSize: 13),
// //           ),
// //         ),
// //       ],
// //     );
// //   }

// //   // ============================================================
// //   // LEAVE COURSE RESULT
// //   //
// //   // Displays completed classes and payable amount.
// //   // ============================================================

// //   void _showLeaveCourseResult(Map result) {
// //     final bool alreadyProcessed =
// //         result['already_processed'] == true;

// //     final String message = _text(
// //       result['message'],
// //       'Course leave request processed successfully.',
// //     );

// //     showDialog(
// //       context: context,
// //       barrierDismissible: false,
// //       builder: (dialogContext) {
// //         return AlertDialog(
// //           shape: RoundedRectangleBorder(
// //             borderRadius: BorderRadius.circular(18),
// //           ),
// //           title: Column(
// //             children: [
// //               Icon(
// //                 alreadyProcessed
// //                     ? Icons.info_outline
// //                     : Icons.check_circle_outline,
// //                 color: alreadyProcessed
// //                     ? Colors.orange
// //                     : Colors.green,
// //                 size: 48,
// //               ),
// //               const SizedBox(height: 10),
// //               Text(
// //                 alreadyProcessed
// //                     ? 'Already Processed'
// //                     : 'Course Left Successfully',
// //                 textAlign: TextAlign.center,
// //                 style: const TextStyle(
// //                   fontSize: 18,
// //                   fontWeight: FontWeight.bold,
// //                 ),
// //               ),
// //             ],
// //           ),
// //           content: SingleChildScrollView(
// //             child: Column(
// //               mainAxisSize: MainAxisSize.min,
// //               children: [
// //                 Text(
// //                   message,
// //                   textAlign: TextAlign.center,
// //                   style: const TextStyle(
// //                     fontSize: 13,
// //                     color: Colors.grey,
// //                   ),
// //                 ),

// //                 const SizedBox(height: 18),

// //                 _buildResultRow(
// //                   'Completed Classes',
// //                   '${_text(result['completed_classes'], '0')}',
// //                   Icons.check_circle_outline,
// //                 ),

// //                 _buildResultRow(
// //                   'Completed Hours',
// //                   '${_text(result['completed_hours'], '0')}',
// //                   Icons.access_time,
// //                 ),

// //                 _buildResultRow(
// //                   'Hourly Rate',
// //                   _formatMoney(result['hourly_rate']),
// //                   Icons.payments_outlined,
// //                 ),

// //                 _buildResultRow(
// //                   'Payable Amount',
// //                   _formatMoney(result['payable_amount']),
// //                   Icons.account_balance_wallet_outlined,
// //                   highlight: true,
// //                 ),

// //                 _buildResultRow(
// //                   'Future Classes Cancelled',
// //                   '${_text(result['cancelled_future_classes'], '0')}',
// //                   Icons.event_busy_outlined,
// //                 ),

// //                 const SizedBox(height: 12),

// //                 Container(
// //                   width: double.infinity,
// //                   padding: const EdgeInsets.all(12),
// //                   decoration: BoxDecoration(
// //                     color: Colors.teal.shade50,
// //                     borderRadius: BorderRadius.circular(10),
// //                   ),
// //                   child: const Text(
// //                     'The payable amount is calculated '
// //                     'according to the completed classes '
// //                     'and the tutor hourly rate.',
// //                     textAlign: TextAlign.center,
// //                     style: TextStyle(
// //                       fontSize: 12,
// //                       color: Colors.black87,
// //                     ),
// //                   ),
// //                 ),
// //               ],
// //             ),
// //           ),
// //           actions: [
// //             SizedBox(
// //               width: double.infinity,
// //               child: ElevatedButton(
// //                 style: ElevatedButton.styleFrom(
// //                   backgroundColor: primaryColor,
// //                   foregroundColor: Colors.white,
// //                   padding: const EdgeInsets.symmetric(vertical: 12),
// //                   shape: RoundedRectangleBorder(
// //                     borderRadius: BorderRadius.circular(10),
// //                   ),
// //                 ),
// //                 onPressed: () {
// //                   Navigator.pop(dialogContext);
// //                 },
// //                 child: const Text(
// //                   'OK',
// //                   style: TextStyle(fontWeight: FontWeight.bold),
// //                 ),
// //               ),
// //             ),
// //           ],
// //         );
// //       },
// //     );
// //   }

// //   Widget _buildResultRow(
// //     String title,
// //     String value,
// //     IconData icon, {
// //     bool highlight = false,
// //   }) {
// //     return Container(
// //       margin: const EdgeInsets.only(bottom: 9),
// //       padding: const EdgeInsets.all(10),
// //       decoration: BoxDecoration(
// //         color: highlight
// //             ? Colors.teal.shade50
// //             : Colors.grey.shade50,
// //         borderRadius: BorderRadius.circular(9),
// //         border: highlight
// //             ? Border.all(color: primaryColor.withOpacity(0.3))
// //             : null,
// //       ),
// //       child: Row(
// //         children: [
// //           Icon(
// //             icon,
// //             color: primaryColor,
// //             size: 19,
// //           ),
// //           const SizedBox(width: 9),
// //           Expanded(
// //             child: Text(
// //               title,
// //               style: TextStyle(
// //                 fontSize: 12,
// //                 fontWeight:
// //                     highlight ? FontWeight.bold : FontWeight.w500,
// //               ),
// //             ),
// //           ),
// //           Text(
// //             value,
// //             style: TextStyle(
// //               fontSize: 12,
// //               fontWeight: FontWeight.bold,
// //               color: highlight ? primaryColor : Colors.black87,
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   void _showMessage(
// //     String message, {
// //     bool isError = false,
// //   }) {
// //     if (!mounted) return;

// //     ScaffoldMessenger.of(context).showSnackBar(
// //       SnackBar(
// //         content: Text(message),
// //         backgroundColor: isError ? Colors.red : primaryColor,
// //         behavior: SnackBarBehavior.floating,
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // PICK DATE FOR SLOT
// //   // ============================================================

// //   Future<DateTime?> _pickDateForSlot(
// //     BuildContext pickerContext,
// //     String slotDay,
// //   ) {
// //     final DateTime now = DateTime.now();

// //     final DateTime today = DateTime(
// //       now.year,
// //       now.month,
// //       now.day,
// //     );

// //     final DateTime lastDate =
// //         today.add(const Duration(days: 90));

// //     final int? weekday = _weekdayFromName(slotDay);

// //     DateTime initialDate = today;

// //     if (weekday != null) {
// //       for (int i = 0; i <= 7; i++) {
// //         final DateTime date = today.add(Duration(days: i));

// //         if (date.weekday == weekday) {
// //           initialDate = date;
// //           break;
// //         }
// //       }
// //     }

// //     return showDatePicker(
// //       context: pickerContext,
// //       initialDate: initialDate,
// //       firstDate: today,
// //       lastDate: lastDate,
// //       helpText: weekday == null
// //           ? 'Select date'
// //           : 'Select a $slotDay',
// //       selectableDayPredicate: (DateTime day) {
// //         if (weekday == null) return true;
// //         return day.weekday == weekday;
// //       },
// //       builder: (context, child) {
// //         return Theme(
// //           data: ThemeData.light().copyWith(
// //             colorScheme: const ColorScheme.light(
// //               primary: primaryColor,
// //               onPrimary: Colors.white,
// //               surface: Colors.white,
// //               onSurface: Colors.black,
// //             ),
// //           ),
// //           child: child!,
// //         );
// //       },
// //     );
// //   }

// //   // ============================================================
// //   // AVAILABLE SLOTS
// //   //
// //   // GET /api/Student/available-slots/{requestId}
// //   // ============================================================

// //   Future<void> showActionBottomSheet(
// //     int requestId,
// //     String actionType,
// //   ) async {
// //     try {
// //       if (!mounted) return;

// //       ScaffoldMessenger.of(context).showSnackBar(
// //         const SnackBar(
// //           content: Text('Loading available slots...'),
// //           duration: Duration(seconds: 1),
// //         ),
// //       );

// //       final response = await ApiClient.get(
// //         '/api/Student/available-slots/$requestId',
// //       );

// //       debugPrint(
// //         'Available Slots Status: ${response.statusCode}',
// //       );

// //       debugPrint(
// //         'Available Slots Body: ${response.body}',
// //       );

// //       if (!mounted) return;

// //       if (response.statusCode == 200) {
// //         final dynamic decoded =
// //             await ApiClient.decodeJson(response);

// //         List<dynamic> slots = [];

// //         if (decoded is List) {
// //           slots = decoded;
// //         } else if (decoded is Map &&
// //             decoded['data'] is List) {
// //           slots = decoded['data'];
// //         }

// //         if (!mounted) return;

// //         showModalBottomSheet(
// //           context: context,
// //           isScrollControlled: true,
// //           backgroundColor: Colors.white,
// //           shape: const RoundedRectangleBorder(
// //             borderRadius: BorderRadius.vertical(
// //               top: Radius.circular(20),
// //             ),
// //           ),
// //           builder: (sheetContext) {
// //             return SafeArea(
// //               child: Padding(
// //                 padding: const EdgeInsets.all(20),
// //                 child: Column(
// //                   mainAxisSize: MainAxisSize.min,
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Center(
// //                       child: Container(
// //                         width: 40,
// //                         height: 4,
// //                         decoration: BoxDecoration(
// //                           color: Colors.grey.shade300,
// //                           borderRadius: BorderRadius.circular(2),
// //                         ),
// //                       ),
// //                     ),
// //                     const SizedBox(height: 15),
// //                     Row(
// //                       mainAxisAlignment:
// //                           MainAxisAlignment.spaceBetween,
// //                       children: [
// //                         Expanded(
// //                           child: Text(
// //                             actionType == 'Reschedule'
// //                                 ? 'Re-Schedule Class'
// //                                 : 'Pre-Schedule Class',
// //                             style: const TextStyle(
// //                               fontSize: 18,
// //                               fontWeight: FontWeight.bold,
// //                               color: Colors.black87,
// //                             ),
// //                           ),
// //                         ),
// //                         IconButton(
// //                           icon: const Icon(
// //                             Icons.close,
// //                             color: Colors.grey,
// //                           ),
// //                           onPressed: () {
// //                             Navigator.pop(sheetContext);
// //                           },
// //                         ),
// //                       ],
// //                     ),
// //                     const Text(
// //                       'Choose an available time slot from your tutor.',
// //                       style: TextStyle(
// //                         fontSize: 13,
// //                         color: Colors.grey,
// //                       ),
// //                     ),
// //                     const SizedBox(height: 15),
// //                     SizedBox(
// //                       height: 300,
// //                       child: slots.isEmpty
// //                           ? const Center(
// //                               child: Text(
// //                                 'No available slots found.',
// //                                 style: TextStyle(color: Colors.grey),
// //                               ),
// //                             )
// //                           : ListView.builder(
// //                               itemCount: slots.length,
// //                               itemBuilder: (context, index) {
// //                                 final dynamic slot = slots[index];

// //                                 if (slot is! Map) {
// //                                   return const SizedBox.shrink();
// //                                 }

// //                                 final String slotDay =
// //                                     _text(slot['day'], '');

// //                                 final String slotTime =
// //                                     _text(slot['time'], '');

// //                                 return Container(
// //                                   margin: const EdgeInsets.only(
// //                                     bottom: 10,
// //                                   ),
// //                                   padding: const EdgeInsets.all(12),
// //                                   decoration: BoxDecoration(
// //                                     color: Colors.white,
// //                                     borderRadius:
// //                                         BorderRadius.circular(12),
// //                                     border: Border.all(
// //                                       color: Colors.grey.shade200,
// //                                     ),
// //                                   ),
// //                                   child: Row(
// //                                     children: [
// //                                       Container(
// //                                         padding:
// //                                             const EdgeInsets.all(8),
// //                                         decoration: BoxDecoration(
// //                                           color: Colors.teal.shade50,
// //                                           borderRadius:
// //                                               BorderRadius.circular(8),
// //                                         ),
// //                                         child: const Icon(
// //                                           Icons.calendar_today,
// //                                           color: primaryColor,
// //                                           size: 18,
// //                                         ),
// //                                       ),
// //                                       const SizedBox(width: 12),
// //                                       Expanded(
// //                                         child: Column(
// //                                           crossAxisAlignment:
// //                                               CrossAxisAlignment.start,
// //                                           children: [
// //                                             Text(
// //                                               slotDay,
// //                                               style: const TextStyle(
// //                                                 fontWeight:
// //                                                     FontWeight.bold,
// //                                                 fontSize: 14,
// //                                               ),
// //                                             ),
// //                                             const SizedBox(height: 3),
// //                                             Text(
// //                                               slotTime,
// //                                               style: TextStyle(
// //                                                 color: Colors
// //                                                     .grey.shade600,
// //                                                 fontSize: 13,
// //                                               ),
// //                                             ),
// //                                           ],
// //                                         ),
// //                                       ),
// //                                       ElevatedButton(
// //                                         style: ElevatedButton.styleFrom(
// //                                           backgroundColor:
// //                                               Colors.teal.shade50,
// //                                           foregroundColor: primaryColor,
// //                                           elevation: 0,
// //                                           shape: RoundedRectangleBorder(
// //                                             borderRadius:
// //                                                 BorderRadius.circular(8),
// //                                           ),
// //                                         ),
// //                                         onPressed: slotDay.isEmpty ||
// //                                                 slotTime.isEmpty
// //                                             ? null
// //                                             : () async {
// //                                                 final DateTime?
// //                                                     pickedDate =
// //                                                     await _pickDateForSlot(
// //                                                   sheetContext,
// //                                                   slotDay,
// //                                                 );

// //                                                 if (pickedDate != null &&
// //                                                     sheetContext.mounted) {
// //                                                   Navigator.pop(
// //                                                     sheetContext,
// //                                                   );

// //                                                   submitScheduleRequest(
// //                                                     requestId,
// //                                                     slotDay,
// //                                                     slotTime,
// //                                                     pickedDate,
// //                                                     actionType,
// //                                                   );
// //                                                 }
// //                                               },
// //                                         child: const Text(
// //                                           'Select >',
// //                                           style: TextStyle(
// //                                             fontWeight: FontWeight.bold,
// //                                           ),
// //                                         ),
// //                                       ),
// //                                     ],
// //                                   ),
// //                                 );
// //                               },
// //                             ),
// //                     ),
// //                     const SizedBox(height: 10),
// //                     SizedBox(
// //                       width: double.infinity,
// //                       child: OutlinedButton(
// //                         style: OutlinedButton.styleFrom(
// //                           shape: RoundedRectangleBorder(
// //                             borderRadius: BorderRadius.circular(12),
// //                           ),
// //                           padding: const EdgeInsets.symmetric(
// //                             vertical: 12,
// //                           ),
// //                         ),
// //                         onPressed: () {
// //                           Navigator.pop(sheetContext);
// //                         },
// //                         child: const Text(
// //                           'Cancel',
// //                           style: TextStyle(
// //                             color: Colors.black87,
// //                             fontWeight: FontWeight.bold,
// //                           ),
// //                         ),
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //             );
// //           },
// //         );
// //       } else {
// //         final String message =
// //             ApiClient.messageFromBody(response.body) ??
// //                 'Failed to fetch available slots.';

// //         _showMessage(message, isError: true);
// //       }
// //     } catch (e) {
// //       if (!mounted) return;

// //       _showMessage(
// //         'Error loading available slots: $e',
// //         isError: true,
// //       );
// //     }
// //   }

// //   // ============================================================
// //   // SUBMIT RESCHEDULE / PRESCHEDULE
// //   // ============================================================

// //   Future<void> submitScheduleRequest(
// //     int parentRequestId,
// //     String day,
// //     String time,
// //     DateTime newDate,
// //     String actionType,
// //   ) async {
// //     try {
// //       final String endpoint =
// //           actionType == 'Reschedule'
// //               ? '/api/Student/create-reschedule'
// //               : '/api/Student/create-preschedule';

// //       final response = await ApiClient.post(
// //         endpoint,
// //         {
// //           'parentRequestId': parentRequestId,
// //           'day': day,
// //           'time': time,
// //           'newClassDate': newDate.toIso8601String(),
// //         },
// //       );

// //       debugPrint(
// //         '$actionType Status: ${response.statusCode}',
// //       );

// //       debugPrint(
// //         '$actionType Body: ${response.body}',
// //       );

// //       final dynamic resData =
// //           await ApiClient.decodeJson(response);

// //       if (!mounted) return;

// //       if (response.statusCode >= 200 &&
// //           response.statusCode < 300) {
// //         final String message = resData is Map
// //             ? _text(
// //                 resData['message'],
// //                 'Request sent successfully.',
// //               )
// //             : 'Request sent successfully.';

// //         _showMessage(message);

// //         await fetchStudentClasses();
// //       } else {
// //         final String message = resData is Map
// //             ? _text(
// //                 resData['message'],
// //                 'Failed to submit request.',
// //               )
// //             : resData.toString();

// //         _showMessage(message, isError: true);
// //       }
// //     } catch (e) {
// //       if (!mounted) return;

// //       _showMessage(
// //         'Error submitting request: $e',
// //         isError: true,
// //       );
// //     }
// //   }

// //   // ============================================================
// //   // REQUEST / CLASS CARD
// //   // ============================================================

// //   Widget _buildRequestCard(dynamic cls) {
// //     if (cls is! Map) {
// //       return const SizedBox.shrink();
// //     }

// //     final int? requestId = _toInt(cls['request_id']);

// //     // Do NOT use request_id as request_group_id.
// //     final int? requestGroupId =
// //         _toInt(cls['request_group_id']);

// //     final String courseName =
// //         _text(cls['course_name'], 'Course');

// //     final String tutorName =
// //         _text(cls['tutor_name'], 'Tutor');

// //     final String classDate =
// //         _formatDate(cls['class_date']);

// //     final String day = _text(cls['day'], '');

// //     final String time = _text(cls['time'], 'Not set');

// //     final String status = _formatStatus(cls['status']);

// //     final String requestType =
// //         _formatRequestType(cls['request_type']);

// //     final bool isLeaving = requestGroupId != null &&
// //         _leavingGroups.contains(requestGroupId);

// //     return Container(
// //       margin: const EdgeInsets.only(bottom: 16),
// //       padding: const EdgeInsets.all(16),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(16),
// //         boxShadow: [
// //           BoxShadow(
// //             color: Colors.black.withOpacity(0.04),
// //             blurRadius: 8,
// //             offset: const Offset(0, 2),
// //           ),
// //         ],
// //       ),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           // COURSE INFORMATION

// //           Row(
// //             crossAxisAlignment: CrossAxisAlignment.start,
// //             children: [
// //               Container(
// //                 width: 40,
// //                 height: 40,
// //                 decoration: BoxDecoration(
// //                   color: Colors.teal.shade50,
// //                   borderRadius: BorderRadius.circular(10),
// //                 ),
// //                 child: const Icon(
// //                   Icons.school,
// //                   color: primaryColor,
// //                   size: 20,
// //                 ),
// //               ),
// //               const SizedBox(width: 12),
// //               Expanded(
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Text(
// //                       courseName,
// //                       maxLines: 2,
// //                       overflow: TextOverflow.ellipsis,
// //                       style: const TextStyle(
// //                         fontSize: 16,
// //                         fontWeight: FontWeight.bold,
// //                         color: Colors.black87,
// //                       ),
// //                     ),
// //                     const SizedBox(height: 3),
// //                     Text(
// //                       '$requestType Class',
// //                       style: TextStyle(
// //                         fontSize: 12,
// //                         color: Colors.grey.shade500,
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //               const SizedBox(width: 8),
// //               Container(
// //                 padding: const EdgeInsets.symmetric(
// //                   horizontal: 10,
// //                   vertical: 5,
// //                 ),
// //                 decoration: BoxDecoration(
// //                   color: Colors.green.shade50,
// //                   borderRadius: BorderRadius.circular(12),
// //                 ),
// //                 child: Text(
// //                   status,
// //                   textAlign: TextAlign.center,
// //                   style: TextStyle(
// //                     color: Colors.green.shade800,
// //                     fontSize: 10,
// //                     fontWeight: FontWeight.bold,
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           ),

// //           const Padding(
// //             padding: EdgeInsets.symmetric(vertical: 12),
// //             child: Divider(
// //               height: 1,
// //               color: Colors.black12,
// //             ),
// //           ),

// //           // TUTOR

// //           _buildInfoRow(
// //             icon: Icons.person_outline,
// //             title: 'Tutor',
// //             value: tutorName,
// //           ),

// //           const SizedBox(height: 8),

// //           // CLASS DATE

// //           _buildInfoRow(
// //             icon: Icons.calendar_today_outlined,
// //             title: 'Class Date',
// //             value: day.isEmpty ? classDate : '$classDate ($day)',
// //           ),

// //           const SizedBox(height: 8),

// //           // CLASS TIME

// //           _buildInfoRow(
// //             icon: Icons.access_time_outlined,
// //             title: 'Time',
// //             value: time,
// //           ),

// //           const SizedBox(height: 16),

// //           // RESCHEDULE / PRESCHEDULE

// //           Row(
// //             children: [
// //               Expanded(
// //                 child: _buildActionButton(
// //                   icon: Icons.edit_calendar,
// //                   label: 'Re-Schedule',
// //                   onPressed: requestId == null
// //                       ? null
// //                       : () {
// //                           showActionBottomSheet(
// //                             requestId,
// //                             'Reschedule',
// //                           );
// //                         },
// //                 ),
// //               ),
// //               const SizedBox(width: 10),
// //               Expanded(
// //                 child: _buildActionButton(
// //                   icon: Icons.update,
// //                   label: 'Pre-Schedule',
// //                   onPressed: requestId == null
// //                       ? null
// //                       : () {
// //                           showActionBottomSheet(
// //                             requestId,
// //                             'Preschedule',
// //                           );
// //                         },
// //                 ),
// //               ),
// //             ],
// //           ),

// //           const SizedBox(height: 12),

// //           // ====================================================
// //           // LEAVE COURSE BUTTON
// //           // ====================================================

// //           SizedBox(
// //             width: double.infinity,
// //             child: ElevatedButton.icon(
// //               style: ElevatedButton.styleFrom(
// //                 backgroundColor: Colors.red.shade50,
// //                 foregroundColor: Colors.red.shade700,
// //                 disabledBackgroundColor: Colors.grey.shade100,
// //                 disabledForegroundColor: Colors.grey,
// //                 elevation: 0,
// //                 padding: const EdgeInsets.symmetric(vertical: 12),
// //                 shape: RoundedRectangleBorder(
// //                   borderRadius: BorderRadius.circular(10),
// //                   side: BorderSide(
// //                     color: Colors.red.shade100,
// //                   ),
// //                 ),
// //               ),
// //               onPressed: requestGroupId == null ||
// //                       requestGroupId <= 0 ||
// //                       isLeaving
// //                   ? null
// //                   : () {
// //                       confirmLeaveCourse(
// //                         requestGroupId: requestGroupId,
// //                         courseName: courseName,
// //                         tutorName: tutorName,
// //                       );
// //                     },
// //               icon: isLeaving
// //                   ? const SizedBox(
// //                       height: 17,
// //                       width: 17,
// //                       child: CircularProgressIndicator(
// //                         strokeWidth: 2,
// //                         color: Colors.red,
// //                       ),
// //                     )
// //                   : const Icon(
// //                       Icons.exit_to_app,
// //                       size: 19,
// //                     ),
// //               label: Text(
// //                 isLeaving
// //                     ? 'Processing...'
// //                     : requestGroupId == null
// //                         ? 'Leave Course (ID Missing)'
// //                         : 'Leave Course',
// //                 style: const TextStyle(
// //                   fontWeight: FontWeight.bold,
// //                   fontSize: 13,
// //                 ),
// //               ),
// //             ),
// //           ),

// //           if (requestGroupId == null) ...[
// //             const SizedBox(height: 6),
// //             Text(
// //               'request_group_id is missing from the API response.',
// //               style: TextStyle(
// //                 fontSize: 10,
// //                 color: Colors.red.shade400,
// //               ),
// //             ),
// //           ],
// //         ],
// //       ),
// //     );
// //   }

// //   // ============================================================
// //   // INFORMATION ROW
// //   // ============================================================

// //   Widget _buildInfoRow({
// //     required IconData icon,
// //     required String title,
// //     required String value,
// //   }) {
// //     return Row(
// //       children: [
// //         Icon(
// //           icon,
// //           size: 17,
// //           color: Colors.grey,
// //         ),
// //         const SizedBox(width: 8),
// //         Text(
// //           '$title: ',
// //           style: const TextStyle(
// //             fontSize: 13,
// //             fontWeight: FontWeight.w600,
// //             color: Colors.black87,
// //           ),
// //         ),
// //         Expanded(
// //           child: Text(
// //             value,
// //             style: const TextStyle(
// //               fontSize: 13,
// //               color: Colors.black87,
// //             ),
// //           ),
// //         ),
// //       ],
// //     );
// //   }

// //   // ============================================================
// //   // ACTION BUTTON
// //   // ============================================================

// //   Widget _buildActionButton({
// //     required IconData icon,
// //     required String label,
// //     required VoidCallback? onPressed,
// //   }) {
// //     return OutlinedButton.icon(
// //       style: OutlinedButton.styleFrom(
// //         side: BorderSide(
// //           color: Colors.teal.shade100,
// //         ),
// //         backgroundColor: Colors.teal.shade50.withOpacity(0.5),
// //         shape: RoundedRectangleBorder(
// //           borderRadius: BorderRadius.circular(10),
// //         ),
// //         padding: const EdgeInsets.symmetric(
// //           vertical: 10,
// //           horizontal: 5,
// //         ),
// //       ),
// //       icon: Icon(
// //         icon,
// //         size: 16,
// //         color: primaryColor,
// //       ),
// //       label: Text(
// //         label,
// //         maxLines: 1,
// //         style: const TextStyle(
// //           color: primaryColor,
// //           fontWeight: FontWeight.bold,
// //           fontSize: 12,
// //         ),
// //       ),
// //       onPressed: onPressed,
// //     );
// //   }

// //   // ============================================================
// //   // BODY
// //   // ============================================================

// //   Widget _buildBody() {
// //     if (isLoading) {
// //       return const Center(
// //         child: CircularProgressIndicator(
// //           color: primaryColor,
// //         ),
// //       );
// //     }

// //     if (errorMessage.isNotEmpty && classesList.isEmpty) {
// //       return ListView(
// //         physics: const AlwaysScrollableScrollPhysics(),
// //         children: [
// //           const SizedBox(height: 120),
// //           const Icon(
// //             Icons.error_outline,
// //             size: 45,
// //             color: Colors.grey,
// //           ),
// //           const SizedBox(height: 12),
// //           Padding(
// //             padding: const EdgeInsets.symmetric(horizontal: 20),
// //             child: Text(
// //               errorMessage,
// //               style: const TextStyle(
// //                 color: Colors.grey,
// //                 fontSize: 14,
// //               ),
// //               textAlign: TextAlign.center,
// //             ),
// //           ),
// //           const SizedBox(height: 15),
// //           Center(
// //             child: ElevatedButton.icon(
// //               onPressed: fetchStudentClasses,
// //               icon: const Icon(Icons.refresh),
// //               label: const Text('Try Again'),
// //               style: ElevatedButton.styleFrom(
// //                 backgroundColor: primaryColor,
// //                 foregroundColor: Colors.white,
// //               ),
// //             ),
// //           ),
// //         ],
// //       );
// //     }

// //     if (classesList.isEmpty) {
// //       return ListView(
// //         physics: const AlwaysScrollableScrollPhysics(),
// //         children: const [
// //           SizedBox(height: 110),
// //           Icon(
// //             Icons.calendar_month_outlined,
// //             size: 55,
// //             color: Colors.grey,
// //           ),
// //           SizedBox(height: 15),
// //           Center(
// //             child: Text(
// //               'No classes found right now.',
// //               style: TextStyle(
// //                 color: Colors.grey,
// //                 fontSize: 15,
// //               ),
// //               textAlign: TextAlign.center,
// //             ),
// //           ),
// //           SizedBox(height: 8),
// //           Center(
// //             child: Text(
// //               'Your accepted classes will appear here.',
// //               style: TextStyle(
// //                 color: Colors.grey,
// //                 fontSize: 12,
// //               ),
// //               textAlign: TextAlign.center,
// //             ),
// //           ),
// //         ],
// //       );
// //     }

// //     return ListView.builder(
// //       physics: const AlwaysScrollableScrollPhysics(),
// //       itemCount: classesList.length,
// //       itemBuilder: (context, index) {
// //         return _buildRequestCard(classesList[index]);
// //       },
// //     );
// //   }

// //   // ============================================================
// //   // BUILD
// //   // ============================================================

// //   @override
// //   Widget build(BuildContext context) {
// //     return Scaffold(
// //       key: _scaffoldKey,
// //       backgroundColor: Colors.grey.shade50,

// //       drawer: const StudentDrawer(),

// //       // APP BAR

// //       appBar: AppBar(
// //         backgroundColor: Colors.white,
// //         elevation: 0,
// //         leading: IconButton(
// //           icon: const Icon(
// //             Icons.menu,
// //             color: Colors.black87,
// //           ),
// //           onPressed: () {
// //             _scaffoldKey.currentState?.openDrawer();
// //           },
// //         ),
// //         title: Row(
// //           mainAxisSize: MainAxisSize.min,
// //           children: [
// //             buildLogo(),
// //             const SizedBox(width: 8),
// //             const Text(
// //               'House of Tutor',
// //               style: TextStyle(
// //                 color: Colors.black87,
// //                 fontWeight: FontWeight.bold,
// //                 fontSize: 18,
// //               ),
// //             ),
// //           ],
// //         ),
// //         centerTitle: true,
// //       ),

// //       // BODY

// //       body: Padding(
// //         padding: const EdgeInsets.symmetric(
// //           horizontal: 20,
// //           vertical: 10,
// //         ),
// //         child: Column(
// //           crossAxisAlignment: CrossAxisAlignment.start,
// //           children: [
// //             const Text(
// //               'Your Classes',
// //               style: TextStyle(
// //                 fontSize: 22,
// //                 fontWeight: FontWeight.bold,
// //                 color: Colors.black87,
// //               ),
// //             ),
// //             const SizedBox(height: 4),
// //             Text(
// //               'Manage and view your upcoming tutoring sessions',
// //               style: TextStyle(
// //                 fontSize: 13,
// //                 color: Colors.grey.shade600,
// //               ),
// //             ),
// //             const SizedBox(height: 16),
// //             Expanded(
// //               child: RefreshIndicator(
// //                 color: primaryColor,
// //                 onRefresh: fetchStudentClasses,
// //                 child: _buildBody(),
// //               ),
// //             ),
// //           ],
// //         ),
// //       ),

// //       // BOTTOM NAVIGATION

// //       bottomNavigationBar: BottomNavigationBar(
// //         currentIndex: selectedIndex,
// //         type: BottomNavigationBarType.fixed,
// //         selectedItemColor: Colors.teal,
// //         unselectedItemColor: Colors.grey,
// //         onTap: onTapBottom,
// //         items: const [
// //           BottomNavigationBarItem(
// //             icon: Icon(Icons.calendar_today),
// //             label: 'Schedule',
// //           ),
// //           BottomNavigationBarItem(
// //             icon: Icon(Icons.add_box),
// //             label: 'Add Courses',
// //           ),
// //           BottomNavigationBarItem(
// //             icon: Icon(Icons.request_page),
// //             label: 'Request',
// //           ),
// //           BottomNavigationBarItem(
// //             icon: Icon(Icons.class_),
// //             label: 'Classes',
// //           ),
// //         ],
// //       ),
// //     );
// //   }
// // }













































// // // import 'package:flutter/material.dart';
// // // import 'package:house_of_tutor/StudentHome.dart';
// // // import 'package:house_of_tutor/StudentAddCourses.dart';
// // // import 'package:house_of_tutor/StudentCourses.dart';
// // // import 'package:house_of_tutor/StudentDrawer.dart';
// // // import 'package:house_of_tutor/services/api_client.dart';

// // // class StudentAllClasses extends StatefulWidget {
// // //   const StudentAllClasses({super.key});

// // //   @override
// // //   State<StudentAllClasses> createState() => _StudentAllClassesState();
// // // }

// // // class _StudentAllClassesState extends State<StudentAllClasses> {
// // //   static const Color primaryColor = Color(0xff009688);

// // //   static const String logoPath = 'assets/images/logo.png';

// // //   bool isLoading = true;

// // //   List<dynamic> classesList = [];

// // //   String errorMessage = '';

// // //   final GlobalKey<ScaffoldState> _scaffoldKey =
// // //       GlobalKey<ScaffoldState>();

// // //   int selectedIndex = 3;

// // //   @override
// // //   void initState() {
// // //     super.initState();
// // //     fetchStudentClasses();
// // //   }

// // //   // ============================================================
// // //   // BOTTOM NAVIGATION
// // //   // ============================================================

// // //   void onTapBottom(int index) {
// // //     if (index == selectedIndex) return;

// // //     Widget? screen;

// // //     switch (index) {
// // //       case 0:
// // //         screen = const StudentHome();
// // //         break;

// // //       case 1:
// // //         screen = const StudentAddCourses();
// // //         break;

// // //       case 2:
// // //         screen = const StudentCourses();
// // //         break;

// // //       case 3:
// // //         return;
// // //     }

// // //     if (screen == null) return;

// // //     Navigator.pushReplacement(
// // //       context,
// // //       MaterialPageRoute(builder: (_) => screen!),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // FETCH STUDENT CLASSES
// // //   //
// // //   // GET /api/Student/all-classes
// // //   //
// // //   // Backend response:
// // //   //
// // //   // {
// // //   //   "success": true,
// // //   //   "message": "Student classes fetched successfully",
// // //   //   "data": [
// // //   //     {
// // //   //       "request_id": 1,
// // //   //       "tutor_id": 2,
// // //   //       "tutor_name": "Tutor Name",
// // //   //       "course_id": 5,
// // //   //       "course_name": "Programming",
// // //   //       "class_date": "2026-11-15T00:00:00",
// // //   //       "day": "Sunday",
// // //   //       "time": "10:00-11:00 am",
// // //   //       "request_type": "Normal",
// // //   //       "status": "Accepted",
// // //   //       "request_date": "2026-11-10T00:00:00"
// // //   //     }
// // //   //   ]
// // //   // }
// // //   // ============================================================

// // //   Future<void> fetchStudentClasses() async {
// // //     if (!mounted) return;

// // //     setState(() {
// // //       isLoading = true;
// // //       errorMessage = '';
// // //     });

// // //     try {
// // //       final response = await ApiClient.get(
// // //         '/api/Student/all-classes',
// // //       );

// // //       debugPrint('All Classes Status: ${response.statusCode}');
// // //       debugPrint('All Classes Body: ${response.body}');

// // //       if (!mounted) return;

// // //       if (response.statusCode >= 200 &&
// // //           response.statusCode < 300) {
// // //         final dynamic decoded =
// // //             await ApiClient.decodeJson(response);

// // //         if (!mounted) return;

// // //         List<dynamic> items = [];

// // //         if (decoded is Map) {
// // //           if (decoded['success'] == true &&
// // //               decoded['data'] is List) {
// // //             items = decoded['data'];
// // //           } else if (decoded['data'] is List) {
// // //             items = decoded['data'];
// // //           } else {
// // //             errorMessage = decoded['message']?.toString() ??
// // //                 'Unable to load student classes.';
// // //           }
// // //         } else if (decoded is List) {
// // //           items = decoded;
// // //         }

// // //         setState(() {
// // //           classesList = items;
// // //           isLoading = false;
// // //         });
// // //       } else {
// // //         final message =
// // //             ApiClient.messageFromBody(response.body);

// // //         setState(() {
// // //           classesList = [];

// // //           errorMessage = message ??
// // //               'Failed to load classes. Status: ${response.statusCode}';

// // //           isLoading = false;
// // //         });
// // //       }
// // //     } catch (e) {
// // //       debugPrint('All Classes Error: $e');

// // //       if (!mounted) return;

// // //       setState(() {
// // //         classesList = [];
// // //         errorMessage = 'An error occurred: $e';
// // //         isLoading = false;
// // //       });
// // //     }
// // //   }

// // //   // ============================================================
// // //   // HELPERS
// // //   // ============================================================

// // //   String _text(dynamic value, String fallback) {
// // //     if (value == null) return fallback;

// // //     final String result = value.toString().trim();

// // //     if (result.isEmpty || result.toLowerCase() == 'null') {
// // //       return fallback;
// // //     }

// // //     return result;
// // //   }

// // //   int? _toInt(dynamic value) {
// // //     if (value == null) return null;

// // //     if (value is int) return value;

// // //     if (value is num) return value.toInt();

// // //     return int.tryParse(value.toString().trim());
// // //   }

// // //   String _formatDate(dynamic value) {
// // //     final String date = _text(value, '');

// // //     if (date.isEmpty) return 'Not set';

// // //     try {
// // //       final DateTime parsed = DateTime.parse(date);

// // //       return '${parsed.day.toString().padLeft(2, '0')}-'
// // //           '${parsed.month.toString().padLeft(2, '0')}-'
// // //           '${parsed.year}';
// // //     } catch (_) {
// // //       return date.contains('T')
// // //           ? date.split('T').first
// // //           : date;
// // //     }
// // //   }

// // //   String _formatStatus(dynamic value) {
// // //     final String status = _text(value, 'Accepted');

// // //     return status.replaceAllMapped(
// // //       RegExp(r'(?<=[a-z])(?=[A-Z])'),
// // //       (match) => ' ',
// // //     ).toUpperCase();
// // //   }

// // //   String _formatRequestType(dynamic value) {
// // //     final String type = _text(value, 'Normal');

// // //     return type.replaceAllMapped(
// // //       RegExp(r'(?<=[a-z])(?=[A-Z])'),
// // //       (match) => ' ',
// // //     );
// // //   }

// // //   int? _weekdayFromName(String name) {
// // //     final String day = name.trim().toLowerCase();

// // //     if (day.length < 3) return null;

// // //     const Map<String, int> days = {
// // //       'mon': DateTime.monday,
// // //       'tue': DateTime.tuesday,
// // //       'wed': DateTime.wednesday,
// // //       'thu': DateTime.thursday,
// // //       'fri': DateTime.friday,
// // //       'sat': DateTime.saturday,
// // //       'sun': DateTime.sunday,
// // //     };

// // //     return days[day.substring(0, 3)];
// // //   }

// // //   // ============================================================
// // //   // LOGO
// // //   // ============================================================

// // //   Widget buildLogo() {
// // //     return Image.asset(
// // //       logoPath,
// // //       height: 32,
// // //       width: 32,
// // //       fit: BoxFit.contain,
// // //       errorBuilder: (context, error, stackTrace) {
// // //         return Container(
// // //           padding: const EdgeInsets.all(6),
// // //           decoration: BoxDecoration(
// // //             color: Colors.teal.shade50,
// // //             borderRadius: BorderRadius.circular(8),
// // //           ),
// // //           child: const Icon(
// // //             Icons.school,
// // //             color: primaryColor,
// // //             size: 20,
// // //           ),
// // //         );
// // //       },
// // //     );
// // //   }

// // //   // ============================================================
// // //   // PICK DATE FOR SLOT
// // //   // ============================================================

// // //   Future<DateTime?> _pickDateForSlot(
// // //     BuildContext pickerContext,
// // //     String slotDay,
// // //   ) {
// // //     final DateTime now = DateTime.now();

// // //     final DateTime today = DateTime(
// // //       now.year,
// // //       now.month,
// // //       now.day,
// // //     );

// // //     final DateTime lastDate =
// // //         today.add(const Duration(days: 90));

// // //     final int? weekday = _weekdayFromName(slotDay);

// // //     DateTime initialDate = today;

// // //     if (weekday != null) {
// // //       for (int i = 0; i <= 7; i++) {
// // //         final DateTime date =
// // //             today.add(Duration(days: i));

// // //         if (date.weekday == weekday) {
// // //           initialDate = date;
// // //           break;
// // //         }
// // //       }
// // //     }

// // //     return showDatePicker(
// // //       context: pickerContext,
// // //       initialDate: initialDate,
// // //       firstDate: today,
// // //       lastDate: lastDate,
// // //       helpText: weekday == null
// // //           ? 'Select date'
// // //           : 'Select a $slotDay',
// // //       selectableDayPredicate: (DateTime day) {
// // //         if (weekday == null) return true;

// // //         return day.weekday == weekday;
// // //       },
// // //       builder: (context, child) {
// // //         return Theme(
// // //           data: ThemeData.light().copyWith(
// // //             colorScheme: const ColorScheme.light(
// // //               primary: primaryColor,
// // //               onPrimary: Colors.white,
// // //               surface: Colors.white,
// // //               onSurface: Colors.black,
// // //             ),
// // //           ),
// // //           child: child!,
// // //         );
// // //       },
// // //     );
// // //   }

// // //   // ============================================================
// // //   // AVAILABLE SLOTS
// // //   //
// // //   // GET /api/Student/available-slots/{requestId}
// // //   //
// // //   // NOTE:
// // //   // This endpoint is retained from your existing frontend.
// // //   // ============================================================

// // //   Future<void> showActionBottomSheet(
// // //     int requestId,
// // //     String actionType,
// // //   ) async {
// // //     try {
// // //       if (!mounted) return;

// // //       ScaffoldMessenger.of(context).showSnackBar(
// // //         const SnackBar(
// // //           content: Text('Loading available slots...'),
// // //           duration: Duration(seconds: 1),
// // //         ),
// // //       );

// // //       final response = await ApiClient.get(
// // //         '/api/Student/available-slots/$requestId',
// // //       );

// // //       debugPrint(
// // //         'Available Slots Status: ${response.statusCode}',
// // //       );

// // //       debugPrint(
// // //         'Available Slots Body: ${response.body}',
// // //       );

// // //       if (!mounted) return;

// // //       if (response.statusCode == 200) {
// // //         final dynamic decoded =
// // //             await ApiClient.decodeJson(response);

// // //         List<dynamic> slots = [];

// // //         if (decoded is List) {
// // //           slots = decoded;
// // //         } else if (decoded is Map &&
// // //             decoded['data'] is List) {
// // //           slots = decoded['data'];
// // //         }

// // //         if (!mounted) return;

// // //         showModalBottomSheet(
// // //           context: context,
// // //           isScrollControlled: true,
// // //           backgroundColor: Colors.white,
// // //           shape: const RoundedRectangleBorder(
// // //             borderRadius: BorderRadius.vertical(
// // //               top: Radius.circular(20),
// // //             ),
// // //           ),
// // //           builder: (sheetContext) {
// // //             return SafeArea(
// // //               child: Padding(
// // //                 padding: const EdgeInsets.all(20),
// // //                 child: Column(
// // //                   mainAxisSize: MainAxisSize.min,
// // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // //                   children: [
// // //                     Center(
// // //                       child: Container(
// // //                         width: 40,
// // //                         height: 4,
// // //                         decoration: BoxDecoration(
// // //                           color: Colors.grey.shade300,
// // //                           borderRadius: BorderRadius.circular(2),
// // //                         ),
// // //                       ),
// // //                     ),

// // //                     const SizedBox(height: 15),

// // //                     Row(
// // //                       mainAxisAlignment:
// // //                           MainAxisAlignment.spaceBetween,
// // //                       children: [
// // //                         Expanded(
// // //                           child: Text(
// // //                             actionType == 'Reschedule'
// // //                                 ? 'Re-Schedule Class'
// // //                                 : 'Pre-Schedule Class',
// // //                             style: const TextStyle(
// // //                               fontSize: 18,
// // //                               fontWeight: FontWeight.bold,
// // //                               color: Colors.black87,
// // //                             ),
// // //                           ),
// // //                         ),
// // //                         IconButton(
// // //                           icon: const Icon(
// // //                             Icons.close,
// // //                             color: Colors.grey,
// // //                           ),
// // //                           onPressed: () {
// // //                             Navigator.pop(sheetContext);
// // //                           },
// // //                         ),
// // //                       ],
// // //                     ),

// // //                     const Text(
// // //                       'Choose an available time slot from your tutor.',
// // //                       style: TextStyle(
// // //                         fontSize: 13,
// // //                         color: Colors.grey,
// // //                       ),
// // //                     ),

// // //                     const SizedBox(height: 15),

// // //                     SizedBox(
// // //                       height: 300,
// // //                       child: slots.isEmpty
// // //                           ? const Center(
// // //                               child: Text(
// // //                                 'No available slots found.',
// // //                                 style: TextStyle(
// // //                                   color: Colors.grey,
// // //                                 ),
// // //                               ),
// // //                             )
// // //                           : ListView.builder(
// // //                               itemCount: slots.length,
// // //                               itemBuilder: (context, index) {
// // //                                 final dynamic slot = slots[index];

// // //                                 if (slot is! Map) {
// // //                                   return const SizedBox.shrink();
// // //                                 }

// // //                                 final String slotDay =
// // //                                     _text(slot['day'], '');

// // //                                 final String slotTime =
// // //                                     _text(slot['time'], '');

// // //                                 return Container(
// // //                                   margin: const EdgeInsets.only(
// // //                                     bottom: 10,
// // //                                   ),
// // //                                   padding: const EdgeInsets.all(12),
// // //                                   decoration: BoxDecoration(
// // //                                     color: Colors.white,
// // //                                     borderRadius:
// // //                                         BorderRadius.circular(12),
// // //                                     border: Border.all(
// // //                                       color: Colors.grey.shade200,
// // //                                     ),
// // //                                   ),
// // //                                   child: Row(
// // //                                     children: [
// // //                                       Container(
// // //                                         padding:
// // //                                             const EdgeInsets.all(8),
// // //                                         decoration: BoxDecoration(
// // //                                           color: Colors.teal.shade50,
// // //                                           borderRadius:
// // //                                               BorderRadius.circular(8),
// // //                                         ),
// // //                                         child: const Icon(
// // //                                           Icons.calendar_today,
// // //                                           color: primaryColor,
// // //                                           size: 18,
// // //                                         ),
// // //                                       ),

// // //                                       const SizedBox(width: 12),

// // //                                       Expanded(
// // //                                         child: Column(
// // //                                           crossAxisAlignment:
// // //                                               CrossAxisAlignment.start,
// // //                                           children: [
// // //                                             Text(
// // //                                               slotDay,
// // //                                               style: const TextStyle(
// // //                                                 fontWeight:
// // //                                                     FontWeight.bold,
// // //                                                 fontSize: 14,
// // //                                               ),
// // //                                             ),
// // //                                             const SizedBox(height: 3),
// // //                                             Text(
// // //                                               slotTime,
// // //                                               style: TextStyle(
// // //                                                 color: Colors
// // //                                                     .grey.shade600,
// // //                                                 fontSize: 13,
// // //                                               ),
// // //                                             ),
// // //                                           ],
// // //                                         ),
// // //                                       ),

// // //                                       ElevatedButton(
// // //                                         style:
// // //                                             ElevatedButton.styleFrom(
// // //                                           backgroundColor:
// // //                                               Colors.teal.shade50,
// // //                                           foregroundColor:
// // //                                               primaryColor,
// // //                                           elevation: 0,
// // //                                           shape:
// // //                                               RoundedRectangleBorder(
// // //                                             borderRadius:
// // //                                                 BorderRadius.circular(8),
// // //                                           ),
// // //                                         ),
// // //                                         onPressed: slotDay.isEmpty ||
// // //                                                 slotTime.isEmpty
// // //                                             ? null
// // //                                             : () async {
// // //                                                 final DateTime?
// // //                                                     pickedDate =
// // //                                                     await _pickDateForSlot(
// // //                                                   sheetContext,
// // //                                                   slotDay,
// // //                                                 );

// // //                                                 if (pickedDate != null &&
// // //                                                     sheetContext.mounted) {
// // //                                                   Navigator.pop(
// // //                                                     sheetContext,
// // //                                                   );

// // //                                                   submitScheduleRequest(
// // //                                                     requestId,
// // //                                                     slotDay,
// // //                                                     slotTime,
// // //                                                     pickedDate,
// // //                                                     actionType,
// // //                                                   );
// // //                                                 }
// // //                                               },
// // //                                         child: const Text(
// // //                                           'Select >',
// // //                                           style: TextStyle(
// // //                                             fontWeight:
// // //                                                 FontWeight.bold,
// // //                                           ),
// // //                                         ),
// // //                                       ),
// // //                                     ],
// // //                                   ),
// // //                                 );
// // //                               },
// // //                             ),
// // //                     ),

// // //                     const SizedBox(height: 10),

// // //                     SizedBox(
// // //                       width: double.infinity,
// // //                       child: OutlinedButton(
// // //                         style: OutlinedButton.styleFrom(
// // //                           shape: RoundedRectangleBorder(
// // //                             borderRadius:
// // //                                 BorderRadius.circular(12),
// // //                           ),
// // //                           padding: const EdgeInsets.symmetric(
// // //                             vertical: 12,
// // //                           ),
// // //                         ),
// // //                         onPressed: () {
// // //                           Navigator.pop(sheetContext);
// // //                         },
// // //                         child: const Text(
// // //                           'Cancel',
// // //                           style: TextStyle(
// // //                             color: Colors.black87,
// // //                             fontWeight: FontWeight.bold,
// // //                           ),
// // //                         ),
// // //                       ),
// // //                     ),
// // //                   ],
// // //                 ),
// // //               ),
// // //             );
// // //           },
// // //         );
// // //       } else {
// // //         final String message =
// // //             ApiClient.messageFromBody(response.body) ??
// // //                 'Failed to fetch available slots.';

// // //         ScaffoldMessenger.of(context).showSnackBar(
// // //           SnackBar(
// // //             content: Text(message),
// // //             backgroundColor: Colors.red,
// // //           ),
// // //         );
// // //       }
// // //     } catch (e) {
// // //       if (!mounted) return;

// // //       ScaffoldMessenger.of(context).showSnackBar(
// // //         SnackBar(
// // //           content: Text('Error loading available slots: $e'),
// // //           backgroundColor: Colors.red,
// // //         ),
// // //       );
// // //     }
// // //   }

// // //   // ============================================================
// // //   // SUBMIT RESCHEDULE / PRESCHEDULE
// // //   //
// // //   // These two existing endpoints are retained.
// // //   // ============================================================

// // //   Future<void> submitScheduleRequest(
// // //     int parentRequestId,
// // //     String day,
// // //     String time,
// // //     DateTime newDate,
// // //     String actionType,
// // //   ) async {
// // //     try {
// // //       final String endpoint =
// // //           actionType == 'Reschedule'
// // //               ? '/api/Student/create-reschedule'
// // //               : '/api/Student/create-preschedule';

// // //       final response = await ApiClient.post(
// // //         endpoint,
// // //         {
// // //           'parentRequestId': parentRequestId,
// // //           'day': day,
// // //           'time': time,
// // //           'newClassDate': newDate.toIso8601String(),
// // //         },
// // //       );

// // //       debugPrint(
// // //         '$actionType Status: ${response.statusCode}',
// // //       );

// // //       debugPrint(
// // //         '$actionType Body: ${response.body}',
// // //       );

// // //       final dynamic resData =
// // //           await ApiClient.decodeJson(response);

// // //       if (!mounted) return;

// // //       if (response.statusCode >= 200 &&
// // //           response.statusCode < 300) {
// // //         final String message =
// // //             resData is Map
// // //                 ? _text(
// // //                     resData['message'],
// // //                     'Request sent successfully.',
// // //                   )
// // //                 : 'Request sent successfully.';

// // //         ScaffoldMessenger.of(context).showSnackBar(
// // //           SnackBar(
// // //             content: Text(message),
// // //             backgroundColor: primaryColor,
// // //           ),
// // //         );

// // //         fetchStudentClasses();
// // //       } else {
// // //         final String message =
// // //             resData is Map
// // //                 ? _text(
// // //                     resData['message'],
// // //                     'Failed to submit request.',
// // //                   )
// // //                 : resData.toString();

// // //         ScaffoldMessenger.of(context).showSnackBar(
// // //           SnackBar(
// // //             content: Text(message),
// // //             backgroundColor: Colors.red,
// // //           ),
// // //         );
// // //       }
// // //     } catch (e) {
// // //       if (!mounted) return;

// // //       ScaffoldMessenger.of(context).showSnackBar(
// // //         SnackBar(
// // //           content: Text('Error submitting request: $e'),
// // //           backgroundColor: Colors.red,
// // //         ),
// // //       );
// // //     }
// // //   }

// // //   // ============================================================
// // //   // REQUEST / CLASS CARD
// // //   // ============================================================

// // //   Widget _buildRequestCard(dynamic cls) {
// // //     if (cls is! Map) {
// // //       return const SizedBox.shrink();
// // //     }

// // //     final int? requestId =
// // //         _toInt(cls['request_id']);

// // //     final String courseName =
// // //         _text(cls['course_name'], 'Course');

// // //     final String tutorName =
// // //         _text(cls['tutor_name'], 'Tutor');

// // //     final String classDate =
// // //         _formatDate(cls['class_date']);

// // //     final String day =
// // //         _text(cls['day'], '');

// // //     final String time =
// // //         _text(cls['time'], 'Not set');

// // //     final String status =
// // //         _formatStatus(cls['status']);

// // //     final String requestType =
// // //         _formatRequestType(cls['request_type']);

// // //     return Container(
// // //       margin: const EdgeInsets.only(bottom: 16),
// // //       padding: const EdgeInsets.all(16),
// // //       decoration: BoxDecoration(
// // //         color: Colors.white,
// // //         borderRadius: BorderRadius.circular(16),
// // //         boxShadow: [
// // //           BoxShadow(
// // //             color: Colors.black.withOpacity(0.04),
// // //             blurRadius: 8,
// // //             offset: const Offset(0, 2),
// // //           ),
// // //         ],
// // //       ),
// // //       child: Column(
// // //         crossAxisAlignment: CrossAxisAlignment.start,
// // //         children: [
// // //           // ====================================================
// // //           // COURSE INFORMATION
// // //           // ====================================================

// // //           Row(
// // //             crossAxisAlignment: CrossAxisAlignment.start,
// // //             children: [
// // //               Container(
// // //                 width: 40,
// // //                 height: 40,
// // //                 decoration: BoxDecoration(
// // //                   color: Colors.teal.shade50,
// // //                   borderRadius: BorderRadius.circular(10),
// // //                 ),
// // //                 child: const Icon(
// // //                   Icons.school,
// // //                   color: primaryColor,
// // //                   size: 20,
// // //                 ),
// // //               ),

// // //               const SizedBox(width: 12),

// // //               Expanded(
// // //                 child: Column(
// // //                   crossAxisAlignment: CrossAxisAlignment.start,
// // //                   children: [
// // //                     Text(
// // //                       courseName,
// // //                       maxLines: 2,
// // //                       overflow: TextOverflow.ellipsis,
// // //                       style: const TextStyle(
// // //                         fontSize: 16,
// // //                         fontWeight: FontWeight.bold,
// // //                         color: Colors.black87,
// // //                       ),
// // //                     ),

// // //                     const SizedBox(height: 3),

// // //                     Text(
// // //                       '$requestType Class',
// // //                       style: TextStyle(
// // //                         fontSize: 12,
// // //                         color: Colors.grey.shade500,
// // //                       ),
// // //                     ),
// // //                   ],
// // //                 ),
// // //               ),

// // //               const SizedBox(width: 8),

// // //               Container(
// // //                 padding: const EdgeInsets.symmetric(
// // //                   horizontal: 10,
// // //                   vertical: 5,
// // //                 ),
// // //                 decoration: BoxDecoration(
// // //                   color: Colors.green.shade50,
// // //                   borderRadius: BorderRadius.circular(12),
// // //                 ),
// // //                 child: Text(
// // //                   status,
// // //                   textAlign: TextAlign.center,
// // //                   style: TextStyle(
// // //                     color: Colors.green.shade800,
// // //                     fontSize: 10,
// // //                     fontWeight: FontWeight.bold,
// // //                   ),
// // //                 ),
// // //               ),
// // //             ],
// // //           ),

// // //           const Padding(
// // //             padding: EdgeInsets.symmetric(vertical: 12),
// // //             child: Divider(
// // //               height: 1,
// // //               color: Colors.black12,
// // //             ),
// // //           ),

// // //           // ====================================================
// // //           // TUTOR
// // //           // ====================================================

// // //           _buildInfoRow(
// // //             icon: Icons.person_outline,
// // //             title: 'Tutor',
// // //             value: tutorName,
// // //           ),

// // //           const SizedBox(height: 8),

// // //           // ====================================================
// // //           // CLASS DATE
// // //           // ====================================================

// // //           _buildInfoRow(
// // //             icon: Icons.calendar_today_outlined,
// // //             title: 'Class Date',
// // //             value: day.isEmpty
// // //                 ? classDate
// // //                 : '$classDate ($day)',
// // //           ),

// // //           const SizedBox(height: 8),

// // //           // ====================================================
// // //           // CLASS TIME
// // //           // ====================================================

// // //           _buildInfoRow(
// // //             icon: Icons.access_time_outlined,
// // //             title: 'Time',
// // //             value: time,
// // //           ),

// // //           const SizedBox(height: 16),

// // //           // ====================================================
// // //           // RESCHEDULE / PRESCHEDULE BUTTONS
// // //           // ====================================================

// // //           Row(
// // //             children: [
// // //               Expanded(
// // //                 child: _buildActionButton(
// // //                   icon: Icons.edit_calendar,
// // //                   label: 'Re-Schedule',
// // //                   onPressed: requestId == null
// // //                       ? null
// // //                       : () {
// // //                           showActionBottomSheet(
// // //                             requestId,
// // //                             'Reschedule',
// // //                           );
// // //                         },
// // //                 ),
// // //               ),

// // //               const SizedBox(width: 10),

// // //               Expanded(
// // //                 child: _buildActionButton(
// // //                   icon: Icons.update,
// // //                   label: 'Pre-Schedule',
// // //                   onPressed: requestId == null
// // //                       ? null
// // //                       : () {
// // //                           showActionBottomSheet(
// // //                             requestId,
// // //                             'Preschedule',
// // //                           );
// // //                         },
// // //                 ),
// // //               ),
// // //             ],
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }

// // //   // ============================================================
// // //   // INFORMATION ROW
// // //   // ============================================================

// // //   Widget _buildInfoRow({
// // //     required IconData icon,
// // //     required String title,
// // //     required String value,
// // //   }) {
// // //     return Row(
// // //       children: [
// // //         Icon(
// // //           icon,
// // //           size: 17,
// // //           color: Colors.grey,
// // //         ),

// // //         const SizedBox(width: 8),

// // //         Text(
// // //           '$title: ',
// // //           style: const TextStyle(
// // //             fontSize: 13,
// // //             fontWeight: FontWeight.w600,
// // //             color: Colors.black87,
// // //           ),
// // //         ),

// // //         Expanded(
// // //           child: Text(
// // //             value,
// // //             style: const TextStyle(
// // //               fontSize: 13,
// // //               color: Colors.black87,
// // //             ),
// // //           ),
// // //         ),
// // //       ],
// // //     );
// // //   }

// // //   // ============================================================
// // //   // ACTION BUTTON
// // //   // ============================================================

// // //   Widget _buildActionButton({
// // //     required IconData icon,
// // //     required String label,
// // //     required VoidCallback? onPressed,
// // //   }) {
// // //     return OutlinedButton.icon(
// // //       style: OutlinedButton.styleFrom(
// // //         side: BorderSide(
// // //           color: Colors.teal.shade100,
// // //         ),
// // //         backgroundColor:
// // //             Colors.teal.shade50.withOpacity(0.5),
// // //         shape: RoundedRectangleBorder(
// // //           borderRadius: BorderRadius.circular(10),
// // //         ),
// // //         padding: const EdgeInsets.symmetric(
// // //           vertical: 10,
// // //           horizontal: 5,
// // //         ),
// // //       ),
// // //       icon: Icon(
// // //         icon,
// // //         size: 16,
// // //         color: primaryColor,
// // //       ),
// // //       label: Text(
// // //         label,
// // //         maxLines: 1,
// // //         style: const TextStyle(
// // //           color: primaryColor,
// // //           fontWeight: FontWeight.bold,
// // //           fontSize: 12,
// // //         ),
// // //       ),
// // //       onPressed: onPressed,
// // //     );
// // //   }

// // //   // ============================================================
// // //   // BODY
// // //   // ============================================================

// // //   Widget _buildBody() {
// // //     if (isLoading) {
// // //       return const Center(
// // //         child: CircularProgressIndicator(
// // //           color: primaryColor,
// // //         ),
// // //       );
// // //     }

// // //     if (errorMessage.isNotEmpty &&
// // //         classesList.isEmpty) {
// // //       return ListView(
// // //         physics: const AlwaysScrollableScrollPhysics(),
// // //         children: [
// // //           const SizedBox(height: 120),

// // //           const Icon(
// // //             Icons.error_outline,
// // //             size: 45,
// // //             color: Colors.grey,
// // //           ),

// // //           const SizedBox(height: 12),

// // //           Padding(
// // //             padding: const EdgeInsets.symmetric(
// // //               horizontal: 20,
// // //             ),
// // //             child: Text(
// // //               errorMessage,
// // //               style: const TextStyle(
// // //                 color: Colors.grey,
// // //                 fontSize: 14,
// // //               ),
// // //               textAlign: TextAlign.center,
// // //             ),
// // //           ),

// // //           const SizedBox(height: 15),

// // //           Center(
// // //             child: ElevatedButton.icon(
// // //               onPressed: fetchStudentClasses,
// // //               icon: const Icon(Icons.refresh),
// // //               label: const Text('Try Again'),
// // //               style: ElevatedButton.styleFrom(
// // //                 backgroundColor: primaryColor,
// // //                 foregroundColor: Colors.white,
// // //               ),
// // //             ),
// // //           ),
// // //         ],
// // //       );
// // //     }

// // //     if (classesList.isEmpty) {
// // //       return ListView(
// // //         physics: const AlwaysScrollableScrollPhysics(),
// // //         children: const [
// // //           SizedBox(height: 110),

// // //           Icon(
// // //             Icons.calendar_month_outlined,
// // //             size: 55,
// // //             color: Colors.grey,
// // //           ),

// // //           SizedBox(height: 15),

// // //           Center(
// // //             child: Text(
// // //               'No classes found right now.',
// // //               style: TextStyle(
// // //                 color: Colors.grey,
// // //                 fontSize: 15,
// // //               ),
// // //               textAlign: TextAlign.center,
// // //             ),
// // //           ),

// // //           SizedBox(height: 8),

// // //           Center(
// // //             child: Text(
// // //               'Your accepted classes will appear here.',
// // //               style: TextStyle(
// // //                 color: Colors.grey,
// // //                 fontSize: 12,
// // //               ),
// // //               textAlign: TextAlign.center,
// // //             ),
// // //           ),
// // //         ],
// // //       );
// // //     }

// // //     return ListView.builder(
// // //       physics: const AlwaysScrollableScrollPhysics(),
// // //       itemCount: classesList.length,
// // //       itemBuilder: (context, index) {
// // //         return _buildRequestCard(
// // //           classesList[index],
// // //         );
// // //       },
// // //     );
// // //   }

// // //   // ============================================================
// // //   // BUILD
// // //   // ============================================================

// // //   @override
// // //   Widget build(BuildContext context) {
// // //     return Scaffold(
// // //       key: _scaffoldKey,

// // //       backgroundColor: Colors.grey.shade50,

// // //       drawer: const StudentDrawer(),

// // //       // ========================================================
// // //       // APP BAR
// // //       // ========================================================

// // //       appBar: AppBar(
// // //         backgroundColor: Colors.white,
// // //         elevation: 0,

// // //         leading: IconButton(
// // //           icon: const Icon(
// // //             Icons.menu,
// // //             color: Colors.black87,
// // //           ),
// // //           onPressed: () {
// // //             _scaffoldKey.currentState?.openDrawer();
// // //           },
// // //         ),

// // //         title: Row(
// // //           mainAxisSize: MainAxisSize.min,
// // //           children: [
// // //             buildLogo(),

// // //             const SizedBox(width: 8),

// // //             const Text(
// // //               'House of Tutor',
// // //               style: TextStyle(
// // //                 color: Colors.black87,
// // //                 fontWeight: FontWeight.bold,
// // //                 fontSize: 18,
// // //               ),
// // //             ),
// // //           ],
// // //         ),

// // //         centerTitle: true,
// // //       ),

// // //       // ========================================================
// // //       // BODY
// // //       // ========================================================

// // //       body: Padding(
// // //         padding: const EdgeInsets.symmetric(
// // //           horizontal: 20,
// // //           vertical: 10,
// // //         ),
// // //         child: Column(
// // //           crossAxisAlignment: CrossAxisAlignment.start,
// // //           children: [
// // //             const Text(
// // //               'Your Classes',
// // //               style: TextStyle(
// // //                 fontSize: 22,
// // //                 fontWeight: FontWeight.bold,
// // //                 color: Colors.black87,
// // //               ),
// // //             ),

// // //             const SizedBox(height: 4),

// // //             Text(
// // //               'Manage and view your upcoming tutoring sessions',
// // //               style: TextStyle(
// // //                 fontSize: 13,
// // //                 color: Colors.grey.shade600,
// // //               ),
// // //             ),

// // //             const SizedBox(height: 16),

// // //             Expanded(
// // //               child: RefreshIndicator(
// // //                 color: primaryColor,
// // //                 onRefresh: fetchStudentClasses,
// // //                 child: _buildBody(),
// // //               ),
// // //             ),
// // //           ],
// // //         ),
// // //       ),

// // //       // ========================================================
// // //       // BOTTOM NAVIGATION
// // //       // ========================================================

// // //       bottomNavigationBar: BottomNavigationBar(
// // //         currentIndex: selectedIndex,
// // //         type: BottomNavigationBarType.fixed,
// // //         selectedItemColor: Colors.teal,
// // //         unselectedItemColor: Colors.grey,
// // //         onTap: onTapBottom,

// // //         items: const [
// // //           BottomNavigationBarItem(
// // //             icon: Icon(Icons.calendar_today),
// // //             label: 'Schedule',
// // //           ),

// // //           BottomNavigationBarItem(
// // //             icon: Icon(Icons.add_box),
// // //             label: 'Add Courses',
// // //           ),

// // //           BottomNavigationBarItem(
// // //             icon: Icon(Icons.request_page),
// // //             label: 'Request',
// // //           ),

// // //           BottomNavigationBarItem(
// // //             icon: Icon(Icons.class_),
// // //             label: 'Classes',
// // //           ),
// // //         ],
// // //       ),
// // //     );
// // //   }
// // // }