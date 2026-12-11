import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:house_of_tutor/AdminDrawer.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:url_launcher/url_launcher.dart';

class AdminTutorCourseVerification extends StatefulWidget {
  const AdminTutorCourseVerification({super.key});

  @override
  State<AdminTutorCourseVerification> createState() =>
      _AdminTutorCourseVerificationState();
}

class _AdminTutorCourseVerificationState
    extends State<AdminTutorCourseVerification> {
  // =========================================================
  // COLORS
  // =========================================================

  final Color primaryColor = const Color(0xFF1E8E7E);
  final Color darkPrimary = const Color(0xFF146B60);
  final Color backgroundColor = const Color(0xFFF5F8F8);
  final Color textColor = const Color(0xFF263238);
  final Color secondaryText = const Color(0xFF7A898C);
  final Color borderColor = const Color(0xFFE8EEEE);

  // =========================================================
  // VARIABLES
  // =========================================================

  bool isLoading = true;
  bool isProcessing = false;

  List<dynamic> pendingCourses = [];

  @override
  void initState() {
    super.initState();
    loadPendingCourses();
  }

  // =========================================================
  // LOGO
  // =========================================================

  Widget buildLogo({double size = 42}) {
    return Image.asset(
      'assets/images/logo.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            Icons.school_rounded,
            color: primaryColor,
            size: size * 0.65,
          ),
        );
      },
    );
  }

  // =========================================================
  // LOAD PENDING COURSES
  // GET: /api/Admin/pending-tutor-courses
  // =========================================================

  Future<void> loadPendingCourses() async {
    if (mounted) {
      setState(() {
        isLoading = true;
      });
    }

    try {
      final response =
          await ApiClient.get('/api/Admin/pending-tutor-courses');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        List<dynamic> courses = [];

        if (decoded is List) {
          courses = decoded;
        } else if (decoded is Map) {
          courses = decoded['courses'] ?? [];
        }

        if (!mounted) return;

        setState(() {
          pendingCourses = courses;
          isLoading = false;
        });
      } else {
        throw Exception(
          'Failed to load pending courses: ${response.body}',
        );
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      showMessage('Error loading pending courses: $e', isError: true);
    }
  }

  // =========================================================
  // APPROVE
  // =========================================================

  Future<void> approveCourse(Map<String, dynamic> course) async {
    final int evidenceId =
        int.tryParse(course['evidence_id']?.toString() ?? '') ?? 0;

    if (evidenceId == 0) {
      showMessage('Invalid transcript ID.', isError: true);
      return;
    }

    final remarksController = TextEditingController(
      text: 'Transcript verified successfully.',
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(Icons.verified_rounded, color: primaryColor),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Approve Transcript',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Are you sure you want to approve this tutor course?',
                style: TextStyle(height: 1.5),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: remarksController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Verification Remarks',
                  hintText: 'Enter remarks',
                  filled: true,
                  fillColor: backgroundColor,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Approve'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await reviewCourse(
        evidenceId: evidenceId,
        status: 'Verified',
        remarks: remarksController.text.trim(),
        successMessage: 'Transcript approved successfully.',
      );
    }

    remarksController.dispose();
  }

  // =========================================================
  // REJECT
  // =========================================================

  Future<void> rejectCourse(Map<String, dynamic> course) async {
    final int evidenceId =
        int.tryParse(course['evidence_id']?.toString() ?? '') ?? 0;

    if (evidenceId == 0) {
      showMessage('Invalid transcript ID.', isError: true);
      return;
    }

    final remarksController = TextEditingController();
    String? errorText;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Row(
                children: [
                  Icon(Icons.cancel_rounded, color: Colors.red),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Reject Transcript',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Please provide a reason for rejecting this transcript.',
                    style: TextStyle(height: 1.5),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: remarksController,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: 'Rejection Reason',
                      hintText: 'Example: Transcript is unclear.',
                      filled: true,
                      fillColor: backgroundColor,
                      errorText: errorText,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              ),
              actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade600,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    if (remarksController.text.trim().isEmpty) {
                      setDialogState(() {
                        errorText = 'Please enter a rejection reason.';
                      });
                      return;
                    }

                    Navigator.pop(dialogContext, true);
                  },
                  child: const Text('Reject'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed == true) {
      await reviewCourse(
        evidenceId: evidenceId,
        status: 'Rejected',
        remarks: remarksController.text.trim(),
        successMessage: 'Transcript rejected successfully.',
      );
    }

    remarksController.dispose();
  }

  // =========================================================
  // COMMON API METHOD
  // PUT: /api/Admin/verify-tutor-course/{evidenceId}
  // =========================================================

  Future<void> reviewCourse({
    required int evidenceId,
    required String status,
    required String remarks,
    required String successMessage,
  }) async {
    if (isProcessing) return;

    setState(() {
      isProcessing = true;
    });

    try {
      final response = await ApiClient.put(
        '/api/Admin/verify-tutor-course/$evidenceId',
        {
          'status': status,
          'remarks': remarks,
        },
      );

      if (response.statusCode == 200) {
        showMessage(successMessage);
        await loadPendingCourses();
      } else {
        String errorMessage = 'Something went wrong.';

        try {
          final decoded = jsonDecode(response.body);

          if (decoded is Map) {
            errorMessage =
                decoded['message']?.toString() ?? response.body;
          } else {
            errorMessage = response.body;
          }
        } catch (_) {
          errorMessage = response.body;
        }

        showMessage(errorMessage, isError: true);
      }
    } catch (e) {
      showMessage('Error: $e', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          isProcessing = false;
        });
      }
    }
  }

  // =========================================================
  // OPEN TRANSCRIPT
  // =========================================================

  Future<void> openTranscript(Map<String, dynamic> course) async {
    final String url = course['transcript_url']?.toString() ?? '';

    if (url.isEmpty) {
      showMessage('Transcript URL is not available.', isError: true);
      return;
    }

    final uri = Uri.tryParse(url);

    if (uri == null || !uri.hasScheme) {
      showMessage('Invalid transcript URL.', isError: true);
      return;
    }

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!opened) {
        showMessage('Unable to open transcript.', isError: true);
      }
    } catch (e) {
      showMessage('Could not open transcript: $e', isError: true);
    }
  }

  // =========================================================
  // PREVIEW IMAGE TRANSCRIPT
  // =========================================================

  void previewImage(Map<String, dynamic> course) {
    final String url = course['transcript_url']?.toString() ?? '';

    if (url.isEmpty) {
      showMessage('Transcript URL is not available.', isError: true);
      return;
    }

    showDialog(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.white,
          insetPadding: const EdgeInsets.all(16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.75,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                  child: Row(
                    children: [
                      Icon(
                        Icons.description_outlined,
                        color: primaryColor,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Transcript Preview',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: borderColor),
                Expanded(
                  child: InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 5,
                    child: Center(
                      child: Image.network(
                        url,
                        fit: BoxFit.contain,
                        loadingBuilder: (context, child, progress) {
                          if (progress == null) return child;

                          return CircularProgressIndicator(
                            color: primaryColor,
                          );
                        },
                        errorBuilder: (context, error, stackTrace) {
                          return const Padding(
                            padding: EdgeInsets.all(30),
                            child: Text(
                              'Unable to load transcript image.',
                            ),
                          );
                        },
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

  // =========================================================
  // VIEW TRANSCRIPT
  // =========================================================

  void viewTranscript(Map<String, dynamic> course) {
    final String fileName =
        course['file_name']?.toString().toLowerCase() ?? '';

    final bool isImage = fileName.endsWith('.jpg') ||
        fileName.endsWith('.jpeg') ||
        fileName.endsWith('.png') ||
        fileName.endsWith('.webp');

    if (isImage) {
      previewImage(course);
    } else {
      openTranscript(course);
    }
  }

  // =========================================================
  // MESSAGE
  // =========================================================

  void showMessage(String message, {bool isError = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? Colors.red.shade600 : darkPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        margin: const EdgeInsets.all(15),
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check_circle_outline,
              color: Colors.white,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }

  // =========================================================
  // HELPERS
  // =========================================================

  String getValue(dynamic value, {String fallback = 'Not provided'}) {
    if (value == null || value.toString().trim().isEmpty) {
      return fallback;
    }

    return value.toString().trim();
  }

  String getFirstValue(
    Map<String, dynamic> data,
    List<String> keys, {
    String fallback = 'Not available',
  }) {
    for (final key in keys) {
      final value = data[key];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString().trim();
      }
    }

    return fallback;
  }

  String formatBool(dynamic value) {
    if (value == null) return 'Not provided';

    if (value is bool) {
      return value ? 'Yes' : 'No';
    }

    final text = value.toString().toLowerCase();

    if (text == 'true' || text == '1') return 'Yes';
    if (text == 'false' || text == '0') return 'No';

    return value.toString();
  }

  String formatDate(dynamic value) {
    if (value == null || value.toString().trim().isEmpty) {
      return 'Not available';
    }

    try {
      final date = DateTime.parse(value.toString()).toLocal();
      return '${date.day.toString().padLeft(2, '0')}/'
          '${date.month.toString().padLeft(2, '0')}/'
          '${date.year}';
    } catch (_) {
      return value.toString().split('T').first;
    }
  }

  // =========================================================
  // SMALL SECTION LABEL
  // =========================================================

  Widget sectionLabel(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: secondaryText,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.1,
        ),
      ),
    );
  }

  // =========================================================
  // DETAIL ITEM
  // =========================================================

  Widget buildDetailItem({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 19,
            color: primaryColor,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: secondaryText,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  value,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 13,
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
  // COURSE CARD
  // =========================================================

  Widget buildCourseCard(Map<String, dynamic> course) {
    final String fileName =
        getValue(course['file_name'], fallback: 'Transcript');

    final String courseTitle = getFirstValue(
      course,
      [
        'courseTitle',
        'CourseTitle',
        'course_title',
        'course_name',
        'CourseName',
      ],
      fallback: 'Course title not available',
    );

    final String tutorName = getFirstValue(
      course,
      [
        'userFullName',
        'UserFullName',
        'user_full_name',
        'tutorName',
        'TutorName',
        'tutor_name',
      ],
      fallback: 'Tutor name not available',
    );

    final String grade = getValue(course['grade']);
    final String institute = getValue(course['institute']);
    final String labCompleted = formatBool(course['lab_completed']);
    final String gradeStatus =
        getValue(course['grade_verification_status']);
    final String uploadedDate = formatDate(course['uploaded_date']);
    final String evidenceType =
        getValue(course['evidence_type'], fallback: 'Transcript');

    final bool isPdf = fileName.toLowerCase().endsWith('.pdf');

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.035),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ================================================
          // CARD HEADER
          // ================================================

          Padding(
            padding: const EdgeInsets.all(17),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: primaryColor.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.menu_book_rounded,
                    color: primaryColor,
                    size: 25,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        courseTitle,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            Icons.person_outline_rounded,
                            color: secondaryText,
                            size: 16,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              tutorName,
                              style: TextStyle(
                                color: secondaryText,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF5E5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        color: Color(0xFFE49A28),
                        size: 13,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Pending',
                        style: TextStyle(
                          color: Color(0xFFB97812),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Divider(height: 1, color: borderColor),

          // ================================================
          // COURSE INFORMATION
          // ================================================

          Padding(
            padding: const EdgeInsets.all(17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                sectionLabel('Course Information'),

                Row(
                  children: [
                    Expanded(
                      child: buildDetailItem(
                        icon: Icons.school_outlined,
                        label: 'Course ID',
                        value: getValue(course['course_id']),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: buildDetailItem(
                        icon: Icons.person_outline,
                        label: 'Tutor ID',
                        value: getValue(course['tutor_id']),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: buildDetailItem(
                        icon: Icons.grade_outlined,
                        label: 'Grade',
                        value: grade,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: buildDetailItem(
                        icon: Icons.science_outlined,
                        label: 'Lab Completed',
                        value: labCompleted,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                buildDetailItem(
                  icon: Icons.account_balance_outlined,
                  label: 'Institute',
                  value: institute,
                ),

                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: buildDetailItem(
                        icon: Icons.verified_outlined,
                        label: 'Grade Status',
                        value: gradeStatus,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: buildDetailItem(
                        icon: Icons.category_outlined,
                        label: 'Evidence Type',
                        value: evidenceType,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                buildDetailItem(
                  icon: Icons.calendar_today_outlined,
                  label: 'Uploaded Date',
                  value: uploadedDate,
                ),

                const SizedBox(height: 20),

                // ==========================================
                // TRANSCRIPT FILE
                // ==========================================

                sectionLabel('Uploaded Transcript'),

                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4F8F8),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: isPdf
                              ? const Color(0xFFFFEEEE)
                              : const Color(0xFFE8F5F2),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          isPdf
                              ? Icons.picture_as_pdf_rounded
                              : Icons.image_rounded,
                          color: isPdf
                              ? Colors.red.shade600
                              : primaryColor,
                          size: 25,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fileName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isPdf ? 'PDF Document' : 'Image Document',
                              style: TextStyle(
                                color: secondaryText,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => viewTranscript(course),
                        icon: const Icon(Icons.visibility_outlined, size: 17),
                        label: const Text('View'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: primaryColor,
                          side: BorderSide(
                            color: primaryColor.withOpacity(0.5),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                // ==========================================
                // ACTION BUTTONS
                // ==========================================

                sectionLabel('Verification Actions'),

                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: isProcessing
                            ? null
                            : () => approveCourse(course),
                        icon: const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 19,
                        ),
                        label: const Text(
                          'Approve',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: primaryColor.withOpacity(0.4),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: isProcessing
                            ? null
                            : () => rejectCourse(course),
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 19,
                        ),
                        label: const Text(
                          'Reject',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade600,
                          side: BorderSide(
                            color: Colors.red.shade200,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                if (isProcessing) ...[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(
                    color: primaryColor,
                    backgroundColor: primaryColor.withOpacity(0.12),
                    minHeight: 3,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Processing verification...',
                    style: TextStyle(
                      color: secondaryText,
                      fontSize: 11,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // DASHBOARD HEADER
  // =========================================================

  Widget buildDashboardHeader() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            darkPrimary,
            primaryColor,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withOpacity(0.18),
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
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: buildLogo(size: 42),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'HOUSE OF TUTOR',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Admin Verification Center',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.verified_user_rounded,
                color: Colors.white,
                size: 28,
              ),
            ],
          ),

          const SizedBox(height: 25),

          const Text(
            'Tutor Course\nVerification',
            style: TextStyle(
              color: Colors.white,
              fontSize: 25,
              height: 1.25,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 8),

          const Text(
            'Review tutor transcripts and verify academic qualifications.',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 13,
              height: 1.5,
            ),
          ),

          const SizedBox(height: 22),

          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.13),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.white.withOpacity(0.18),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 43,
                  height: 43,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.pending_actions_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Pending Transcripts',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${pendingCourses.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 25,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Awaiting Review',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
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
  // EMPTY STATE
  // =========================================================

  Widget buildEmptyState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 70),
        Center(
          child: Container(
            width: 115,
            height: 115,
            decoration: BoxDecoration(
              color: primaryColor.withOpacity(0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.verified_rounded,
              color: primaryColor,
              size: 58,
            ),
          ),
        ),
        const SizedBox(height: 25),
        Center(
          child: Text(
            'All Caught Up!',
            style: TextStyle(
              color: textColor,
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 9),
        const Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 35),
            child: Text(
              'There are no pending tutor transcripts right now. All submissions have been reviewed.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF879497),
                fontSize: 13,
                height: 1.6,
              ),
            ),
          ),
        ),
        const SizedBox(height: 25),
        Center(
          child: OutlinedButton.icon(
            onPressed: loadPendingCourses,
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
      drawer: const AdminDrawer(),

      appBar: AppBar(
        elevation: 0,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        titleSpacing: 0,
        title: Row(
          children: [
            buildLogo(size: 36),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Course Verification',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: isLoading ? null : loadPendingCourses,
            icon: const Icon(
              Icons.refresh_rounded,
              color: Colors.white,
            ),
            tooltip: 'Refresh',
          ),
          const SizedBox(width: 5),
        ],
      ),

      body: RefreshIndicator(
        onRefresh: loadPendingCourses,
        color: primaryColor,
        child: isLoading
            ? Center(
                child: CircularProgressIndicator(
                  color: primaryColor,
                  strokeWidth: 3,
                ),
              )
            : pendingCourses.isEmpty
                ? buildEmptyState()
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 30),
                    children: [
                      buildDashboardHeader(),

                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Submitted Transcripts',
                              style: TextStyle(
                                color: textColor,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: primaryColor.withOpacity(0.09),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${pendingCourses.length} Pending',
                              style: TextStyle(
                                color: primaryColor,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 5),

                      Text(
                        'Review the details and take an appropriate action.',
                        style: TextStyle(
                          color: secondaryText,
                          fontSize: 12,
                        ),
                      ),

                      const SizedBox(height: 17),

                      ...pendingCourses.map((item) {
                        final course = Map<String, dynamic>.from(item);
                        return buildCourseCard(course);
                      }),
                    ],
                  ),
      ),
    );
  }
}





























// import 'dart:convert';

// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/AdminDrawer.dart';
// import 'package:house_of_tutor/services/api_client.dart';
// import 'package:url_launcher/url_launcher.dart';

// class AdminTutorCourseVerification extends StatefulWidget {
//   const AdminTutorCourseVerification({super.key});

//   @override
//   State<AdminTutorCourseVerification> createState() =>
//       _AdminTutorCourseVerificationState();
// }

// class _AdminTutorCourseVerificationState
//     extends State<AdminTutorCourseVerification> {
//   // =========================================================
//   // COLORS
//   // =========================================================

//   final Color primaryColor = const Color(0xFF1E8E7E);
//   final Color backgroundColor = const Color(0xFFF4F4F4);
//   final Color textColor = const Color(0xFF333333);

//   // =========================================================
//   // VARIABLES
//   // =========================================================

//   bool isLoading = true;
//   bool isProcessing = false;

//   List<dynamic> pendingCourses = [];

//   @override
//   void initState() {
//     super.initState();
//     loadPendingCourses();
//   }

//   // =========================================================
//   // LOAD PENDING COURSES
//   // GET: /api/Admin/pending-tutor-courses
//   // =========================================================

//   Future<void> loadPendingCourses() async {
//     if (mounted) {
//       setState(() {
//         isLoading = true;
//       });
//     }

//     try {
//       final response =
//           await ApiClient.get('/api/Admin/pending-tutor-courses');

//       if (response.statusCode == 200) {
//         final decoded = jsonDecode(response.body);

//         List<dynamic> courses = [];

//         if (decoded is List) {
//           courses = decoded;
//         } else if (decoded is Map) {
//           courses = decoded['courses'] ?? [];
//         }

//         if (!mounted) return;

//         setState(() {
//           pendingCourses = courses;
//           isLoading = false;
//         });
//       } else {
//         throw Exception(
//           'Failed to load pending courses: ${response.body}',
//         );
//       }
//     } catch (e) {
//       if (!mounted) return;

//       setState(() {
//         isLoading = false;
//       });

//       showMessage('Error loading pending courses: $e', isError: true);
//     }
//   }

//   // =========================================================
//   // APPROVE
//   // =========================================================

//   Future<void> approveCourse(Map<String, dynamic> course) async {
//     final int evidenceId =
//         int.tryParse(course['evidence_id']?.toString() ?? '') ?? 0;

//     if (evidenceId == 0) {
//       showMessage('Invalid transcript ID.', isError: true);
//       return;
//     }

//     final remarksController = TextEditingController(
//       text: 'Transcript verified successfully.',
//     );

//     final confirmed = await showDialog<bool>(
//       context: context,
//       builder: (dialogContext) {
//         return AlertDialog(
//           title: const Text('Approve Transcript'),
//           content: Column(
//             mainAxisSize: MainAxisSize.min,
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               const Text(
//                 'Are you sure you want to approve this tutor course?',
//               ),
//               const SizedBox(height: 15),
//               TextField(
//                 controller: remarksController,
//                 maxLines: 3,
//                 decoration: const InputDecoration(
//                   labelText: 'Remarks',
//                   hintText: 'Enter verification remarks',
//                   border: OutlineInputBorder(),
//                 ),
//               ),
//             ],
//           ),
//           actions: [
//             TextButton(
//               onPressed: () => Navigator.pop(dialogContext, false),
//               child: const Text('Cancel'),
//             ),
//             ElevatedButton(
//               style: ElevatedButton.styleFrom(
//                 backgroundColor: primaryColor,
//                 foregroundColor: Colors.white,
//               ),
//               onPressed: () => Navigator.pop(dialogContext, true),
//               child: const Text('Approve'),
//             ),
//           ],
//         );
//       },
//     );

//     if (confirmed != true) return;

//     await reviewCourse(
//       evidenceId: evidenceId,
//       status: 'Verified',
//       remarks: remarksController.text.trim(),
//       successMessage: 'Transcript approved successfully.',
//     );
//   }

//   // =========================================================
//   // REJECT
//   // =========================================================

//   Future<void> rejectCourse(Map<String, dynamic> course) async {
//     final int evidenceId =
//         int.tryParse(course['evidence_id']?.toString() ?? '') ?? 0;

//     if (evidenceId == 0) {
//       showMessage('Invalid transcript ID.', isError: true);
//       return;
//     }

//     final remarksController = TextEditingController();
//     String? errorText;

//     final confirmed = await showDialog<bool>(
//       context: context,
//       builder: (dialogContext) {
//         return StatefulBuilder(
//           builder: (context, setDialogState) {
//             return AlertDialog(
//               title: const Text('Reject Transcript'),
//               content: Column(
//                 mainAxisSize: MainAxisSize.min,
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 children: [
//                   const Text(
//                     'Please enter the reason for rejecting this transcript.',
//                   ),
//                   const SizedBox(height: 15),
//                   TextField(
//                     controller: remarksController,
//                     maxLines: 4,
//                     decoration: InputDecoration(
//                       labelText: 'Rejection Reason',
//                       hintText: 'Example: Transcript is unclear.',
//                       border: const OutlineInputBorder(),
//                       errorText: errorText,
//                     ),
//                   ),
//                 ],
//               ),
//               actions: [
//                 TextButton(
//                   onPressed: () => Navigator.pop(dialogContext, false),
//                   child: const Text('Cancel'),
//                 ),
//                 ElevatedButton(
//                   style: ElevatedButton.styleFrom(
//                     backgroundColor: Colors.red,
//                     foregroundColor: Colors.white,
//                   ),
//                   onPressed: () {
//                     if (remarksController.text.trim().isEmpty) {
//                       setDialogState(() {
//                         errorText = 'Please enter a rejection reason.';
//                       });
//                       return;
//                     }

//                     Navigator.pop(dialogContext, true);
//                   },
//                   child: const Text('Reject'),
//                 ),
//               ],
//             );
//           },
//         );
//       },
//     );

//     if (confirmed != true) return;

//     await reviewCourse(
//       evidenceId: evidenceId,
//       status: 'Rejected',
//       remarks: remarksController.text.trim(),
//       successMessage: 'Transcript rejected successfully.',
//     );
//   }

//   // =========================================================
//   // COMMON API METHOD
//   // PUT: /api/Admin/verify-tutor-course/{evidenceId}
//   // Body: { "status": "Verified" | "Rejected", "remarks": "..." }
//   // =========================================================

//   Future<void> reviewCourse({
//     required int evidenceId,
//     required String status,
//     required String remarks,
//     required String successMessage,
//   }) async {
//     if (isProcessing) return;

//     setState(() {
//       isProcessing = true;
//     });

//     try {
//       final response = await ApiClient.put(
//         '/api/Admin/verify-tutor-course/$evidenceId',
//         {
//           'status': status,
//           'remarks': remarks,
//         },
//       );

//       if (response.statusCode == 200) {
//         showMessage(successMessage);
//         await loadPendingCourses();
//       } else {
//         String errorMessage = 'Something went wrong.';

//         try {
//           final decoded = jsonDecode(response.body);
//           errorMessage = decoded['message']?.toString() ?? response.body;
//         } catch (_) {
//           errorMessage = response.body;
//         }

//         showMessage(errorMessage, isError: true);
//       }
//     } catch (e) {
//       showMessage('Error: $e', isError: true);
//     } finally {
//       if (mounted) {
//         setState(() {
//           isProcessing = false;
//         });
//       }
//     }
//   }

//   // =========================================================
//   // OPEN TRANSCRIPT (PDF OPENS EXTERNALLY)
//   // =========================================================

//   Future<void> openTranscript(Map<String, dynamic> course) async {
//     final String url = course['transcript_url']?.toString() ?? '';

//     if (url.isEmpty) {
//       showMessage('Transcript URL is not available.', isError: true);
//       return;
//     }

//     final uri = Uri.tryParse(url);

//     if (uri == null || !uri.hasScheme) {
//       showMessage('Invalid transcript URL.', isError: true);
//       return;
//     }

//     try {
//       final opened = await launchUrl(
//         uri,
//         mode: LaunchMode.externalApplication,
//       );

//       if (!opened) {
//         showMessage('Unable to open transcript.', isError: true);
//       }
//     } catch (e) {
//       showMessage('Could not open transcript: $e', isError: true);
//     }
//   }

//   // =========================================================
//   // PREVIEW IMAGE TRANSCRIPT
//   // =========================================================

//   void previewImage(Map<String, dynamic> course) {
//     final String url = course['transcript_url']?.toString() ?? '';

//     if (url.isEmpty) {
//       showMessage('Transcript URL is not available.', isError: true);
//       return;
//     }

//     showDialog(
//       context: context,
//       builder: (dialogContext) {
//         return Dialog(
//           insetPadding: const EdgeInsets.all(15),
//           child: Column(
//             mainAxisSize: MainAxisSize.min,
//             children: [
//               Padding(
//                 padding: const EdgeInsets.all(12),
//                 child: Row(
//                   children: [
//                     const Expanded(
//                       child: Text(
//                         'Transcript Preview',
//                         style: TextStyle(
//                           fontSize: 17,
//                           fontWeight: FontWeight.bold,
//                         ),
//                       ),
//                     ),
//                     IconButton(
//                       onPressed: () => Navigator.pop(dialogContext),
//                       icon: const Icon(Icons.close),
//                     ),
//                   ],
//                 ),
//               ),
//               Flexible(
//                 child: InteractiveViewer(
//                   child: Image.network(
//                     url,
//                     fit: BoxFit.contain,
//                     loadingBuilder: (context, child, progress) {
//                       if (progress == null) return child;

//                       return const Padding(
//                         padding: EdgeInsets.all(30),
//                         child: CircularProgressIndicator(),
//                       );
//                     },
//                     errorBuilder: (context, error, stackTrace) {
//                       return const Padding(
//                         padding: EdgeInsets.all(30),
//                         child: Text('Unable to load transcript image.'),
//                       );
//                     },
//                   ),
//                 ),
//               ),
//               const SizedBox(height: 15),
//             ],
//           ),
//         );
//       },
//     );
//   }

//   // =========================================================
//   // VIEW TRANSCRIPT
//   // =========================================================

//   void viewTranscript(Map<String, dynamic> course) {
//     final String fileName =
//         course['file_name']?.toString().toLowerCase() ?? '';

//     final bool isImage = fileName.endsWith('.jpg') ||
//         fileName.endsWith('.jpeg') ||
//         fileName.endsWith('.png');

//     if (isImage) {
//       previewImage(course);
//     } else {
//       openTranscript(course);
//     }
//   }

//   // =========================================================
//   // MESSAGE
//   // =========================================================

//   void showMessage(String message, {bool isError = false}) {
//     if (!mounted) return;

//     ScaffoldMessenger.of(context).showSnackBar(
//       SnackBar(
//         content: Text(message),
//         backgroundColor: isError ? Colors.red : primaryColor,
//       ),
//     );
//   }

//   // =========================================================
//   // HELPERS
//   // =========================================================

//   String getValue(dynamic value, {String fallback = 'Not provided'}) {
//     if (value == null || value.toString().trim().isEmpty) {
//       return fallback;
//     }

//     return value.toString();
//   }

//   String formatBool(dynamic value) {
//     if (value == null) return 'Not provided';
//     if (value is bool) return value ? 'Yes' : 'No';

//     final text = value.toString().toLowerCase();
//     if (text == 'true' || text == '1') return 'Yes';
//     if (text == 'false' || text == '0') return 'No';

//     return value.toString();
//   }

//   String formatDate(dynamic value) {
//     if (value == null || value.toString().trim().isEmpty) {
//       return 'Not available';
//     }

//     // 2026-11-15T10:20:30 -> 2026-11-15
//     return value.toString().split('T').first;
//   }

//   // =========================================================
//   // COURSE CARD
//   // =========================================================

//   Widget buildCourseCard(Map<String, dynamic> course) {
//     final String fileName =
//         getValue(course['file_name'], fallback: 'Transcript');

//     final String grade = getValue(course['grade']);
//     final String institute = getValue(course['institute']);
//     final String labCompleted = formatBool(course['lab_completed']);
//     final String gradeStatus =
//         getValue(course['grade_verification_status']);
//     final String uploadedDate = formatDate(course['uploaded_date']);
//     final String evidenceType =
//         getValue(course['evidence_type'], fallback: 'Transcript');

//     return Card(
//       margin: const EdgeInsets.only(bottom: 16),
//       elevation: 2,
//       color: Colors.white,
//       shape: RoundedRectangleBorder(
//         borderRadius: BorderRadius.circular(14),
//       ),
//       child: Padding(
//         padding: const EdgeInsets.all(16),
//         child: Column(
//           crossAxisAlignment: CrossAxisAlignment.start,
//           children: [
//             Row(
//               children: [
//                 CircleAvatar(
//                   backgroundColor: primaryColor.withOpacity(0.12),
//                   child: Icon(
//                     Icons.school,
//                     color: primaryColor,
//                   ),
//                 ),
//                 const SizedBox(width: 12),
//                 Expanded(
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Text(
//                         'Course ID: ${getValue(course['course_id'])}',
//                         style: TextStyle(
//                           fontSize: 16,
//                           fontWeight: FontWeight.bold,
//                           color: textColor,
//                         ),
//                       ),
//                       Text(
//                         'Tutor ID: ${getValue(course['tutor_id'])}',
//                         style: const TextStyle(
//                           color: Colors.grey,
//                           fontSize: 13,
//                         ),
//                       ),
//                     ],
//                   ),
//                 ),
//                 Container(
//                   padding: const EdgeInsets.symmetric(
//                     horizontal: 10,
//                     vertical: 6,
//                   ),
//                   decoration: BoxDecoration(
//                     color: Colors.orange.withOpacity(0.12),
//                     borderRadius: BorderRadius.circular(20),
//                   ),
//                   child: const Text(
//                     'PENDING',
//                     style: TextStyle(
//                       color: Colors.orange,
//                       fontSize: 11,
//                       fontWeight: FontWeight.bold,
//                     ),
//                   ),
//                 ),
//               ],
//             ),

//             const Divider(height: 25),

//             buildDetailRow('Grade', grade),
//             buildDetailRow('Institute', institute),
//             buildDetailRow('Lab Completed', labCompleted),
//             buildDetailRow('Grade Status', gradeStatus),
//             buildDetailRow('Evidence Type', evidenceType),
//             buildDetailRow('Uploaded Date', uploadedDate),

//             const SizedBox(height: 12),

//             Container(
//               padding: const EdgeInsets.all(12),
//               decoration: BoxDecoration(
//                 color: backgroundColor,
//                 borderRadius: BorderRadius.circular(10),
//               ),
//               child: Row(
//                 children: [
//                   Icon(
//                     fileName.toLowerCase().endsWith('.pdf')
//                         ? Icons.picture_as_pdf
//                         : Icons.image,
//                     color: primaryColor,
//                     size: 28,
//                   ),
//                   const SizedBox(width: 10),
//                   Expanded(
//                     child: Text(
//                       fileName,
//                       maxLines: 2,
//                       overflow: TextOverflow.ellipsis,
//                       style: const TextStyle(
//                         fontWeight: FontWeight.w500,
//                       ),
//                     ),
//                   ),
//                   TextButton(
//                     onPressed: () => viewTranscript(course),
//                     child: const Text('View'),
//                   ),
//                 ],
//               ),
//             ),

//             const SizedBox(height: 18),

//             Row(
//               children: [
//                 Expanded(
//                   child: ElevatedButton.icon(
//                     onPressed:
//                         isProcessing ? null : () => approveCourse(course),
//                     icon: const Icon(Icons.check_circle_outline),
//                     label: const Text('Approve'),
//                     style: ElevatedButton.styleFrom(
//                       backgroundColor: primaryColor,
//                       foregroundColor: Colors.white,
//                       padding: const EdgeInsets.symmetric(vertical: 12),
//                       shape: RoundedRectangleBorder(
//                         borderRadius: BorderRadius.circular(9),
//                       ),
//                     ),
//                   ),
//                 ),
//                 const SizedBox(width: 12),
//                 Expanded(
//                   child: ElevatedButton.icon(
//                     onPressed:
//                         isProcessing ? null : () => rejectCourse(course),
//                     icon: const Icon(Icons.cancel_outlined),
//                     label: const Text('Reject'),
//                     style: ElevatedButton.styleFrom(
//                       backgroundColor: Colors.red,
//                       foregroundColor: Colors.white,
//                       padding: const EdgeInsets.symmetric(vertical: 12),
//                       shape: RoundedRectangleBorder(
//                         borderRadius: BorderRadius.circular(9),
//                       ),
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // =========================================================
//   // DETAIL ROW
//   // =========================================================

//   Widget buildDetailRow(String title, String value) {
//     return Padding(
//       padding: const EdgeInsets.only(bottom: 9),
//       child: Row(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           SizedBox(
//             width: 125,
//             child: Text(
//               title,
//               style: const TextStyle(
//                 color: Colors.grey,
//                 fontSize: 13,
//               ),
//             ),
//           ),
//           Expanded(
//             child: Text(
//               value,
//               style: TextStyle(
//                 color: textColor,
//                 fontSize: 13,
//                 fontWeight: FontWeight.w600,
//               ),
//             ),
//           ),
//         ],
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
//       drawer: const AdminDrawer(),
//       appBar: AppBar(
//         title: const Text(
//           'Tutor Course Verification',
//           style: TextStyle(
//             color: Colors.white,
//             fontWeight: FontWeight.bold,
//             fontSize: 18,
//           ),
//         ),
//         backgroundColor: primaryColor,
//         iconTheme: const IconThemeData(color: Colors.white),
//         actions: [
//           IconButton(
//             onPressed: isLoading ? null : loadPendingCourses,
//             icon: const Icon(Icons.refresh, color: Colors.white),
//             tooltip: 'Refresh',
//           ),
//         ],
//       ),
//       body: RefreshIndicator(
//         onRefresh: loadPendingCourses,
//         color: primaryColor,
//         child: isLoading
//             ? Center(
//                 child: CircularProgressIndicator(
//                   color: primaryColor,
//                 ),
//               )
//             : pendingCourses.isEmpty
//                 ? ListView(
//                     physics: const AlwaysScrollableScrollPhysics(),
//                     children: [
//                       const SizedBox(height: 130),
//                       Icon(
//                         Icons.verified_user_outlined,
//                         size: 75,
//                         color: Colors.grey.shade400,
//                       ),
//                       const SizedBox(height: 18),
//                       const Center(
//                         child: Text(
//                           'No Pending Transcripts',
//                           style: TextStyle(
//                             fontSize: 18,
//                             fontWeight: FontWeight.bold,
//                           ),
//                         ),
//                       ),
//                       const SizedBox(height: 8),
//                       const Center(
//                         child: Text(
//                           'All tutor transcripts have been reviewed.',
//                           style: TextStyle(color: Colors.grey),
//                         ),
//                       ),
//                     ],
//                   )
//                 : ListView(
//                     physics: const AlwaysScrollableScrollPhysics(),
//                     padding: const EdgeInsets.all(16),
//                     children: [
//                       Container(
//                         padding: const EdgeInsets.all(16),
//                         margin: const EdgeInsets.only(bottom: 18),
//                         decoration: BoxDecoration(
//                           color: Colors.white,
//                           borderRadius: BorderRadius.circular(12),
//                         ),
//                         child: Row(
//                           children: [
//                             Icon(
//                               Icons.pending_actions,
//                               color: primaryColor,
//                               size: 30,
//                             ),
//                             const SizedBox(width: 12),
//                             Expanded(
//                               child: Column(
//                                 crossAxisAlignment: CrossAxisAlignment.start,
//                                 children: [
//                                   const Text(
//                                     'Pending Verification',
//                                     style: TextStyle(
//                                       fontWeight: FontWeight.bold,
//                                       fontSize: 16,
//                                     ),
//                                   ),
//                                   Text(
//                                     '${pendingCourses.length} transcript(s) waiting for review',
//                                     style: const TextStyle(
//                                       color: Colors.grey,
//                                       fontSize: 13,
//                                     ),
//                                   ),
//                                 ],
//                               ),
//                             ),
//                           ],
//                         ),
//                       ),
//                       ...pendingCourses.map((item) {
//                         final course = Map<String, dynamic>.from(item);
//                         return buildCourseCard(course);
//                       }),
//                     ],
//                   ),
//       ),
//     );
//   }
// }