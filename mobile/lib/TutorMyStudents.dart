import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:house_of_tutor/services/api_client.dart';

class TutorMyStudents extends StatefulWidget {
  const TutorMyStudents({super.key});

  @override
  State<TutorMyStudents> createState() => _TutorMyStudentsState();
}

class _TutorMyStudentsState extends State<TutorMyStudents> {
  // ============================================================
  // COLORS
  // ============================================================

  final Color primaryColor = const Color(0xFF0F766E);
  final Color primaryDark = const Color(0xFF115E59);
  final Color secondaryColor = const Color(0xFF6366F1);

  final Color backgroundColor = const Color(0xFFF5F7FA);
  final Color cardColor = Colors.white;
  final Color textColor = const Color(0xFF172B35);
  final Color subtitleColor = const Color(0xFF84919B);

  final Color successColor = const Color(0xFF16A36A);
  final Color warningColor = const Color(0xFFE99A32);

  // ============================================================
  // VARIABLES
  // ============================================================

  bool isLoading = false;
  List<dynamic> studentsList = [];

  // ============================================================
  // INITIALIZATION
  // ============================================================

  @override
  void initState() {
    super.initState();
    fetchMyStudents();
  }

  // ============================================================
  // DISPOSE CONTROLLER AFTER DIALOG ANIMATION
  // ============================================================

  void _disposeLater(TextEditingController controller) {
    Future.delayed(const Duration(milliseconds: 500), () {
      controller.dispose();
    });
  }

  // ============================================================
  // GET MY STUDENTS
  // GET /api/Tutor/my-students
  // ============================================================

  Future<void> fetchMyStudents() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
    });

    try {
      final response = await ApiClient.get("/api/Tutor/my-students");

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        List<dynamic> result = [];

        if (decoded is List) {
          result = decoded;
        } else if (decoded is Map) {
          if (decoded["data"] is List) {
            result = decoded["data"];
          } else if (decoded["students"] is List) {
            result = decoded["students"];
          }
        }

        if (!mounted) return;

        setState(() {
          studentsList = result;
        });
      } else {
        _showError(_extractErrorMessage(response.body));
      }
    } catch (e) {
      _showError("Unable to load students.\n$e");
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // ============================================================
  // STATISTICS
  // ============================================================

  int get totalStudents => studentsList.length;

  int get completedCourses {
    return studentsList.where((item) {
      return _toBool(
        _getValue(item, ["isCompleted", "is_completed"]),
      );
    }).length;
  }

  int get activeCourses => totalStudents - completedCourses;

  // ============================================================
  // VIEW COURSE CONTENT API
  // GET /api/Tutor/tutor-course-content/{studentId}/{courseId}
  // ============================================================

  Future<List<dynamic>> fetchCourseContent(
    int studentId,
    int courseId,
  ) async {
    final response = await ApiClient.get(
      "/api/Tutor/tutor-course-content/$studentId/$courseId",
    );

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);

      if (decoded is List) {
        return List<dynamic>.from(decoded);
      }

      if (decoded is Map) {
        if (decoded["data"] is List) {
          return List<dynamic>.from(decoded["data"]);
        }

        if (decoded["contents"] is List) {
          return List<dynamic>.from(decoded["contents"]);
        }
      }

      return [];
    }

    if (response.statusCode == 403) {
      throw Exception(
        "You are not authorized to view this course content.",
      );
    }

    throw Exception(_extractErrorMessage(response.body));
  }

  // ============================================================
  // SHOW COURSE CONTENT
  // ============================================================

  Future<void> showCourseContent({
    required int studentId,
    required int courseId,
    required String studentName,
    required String courseName,
  }) async {
    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => Center(
        child: CircularProgressIndicator(color: primaryColor),
      ),
    );

    try {
      final contents = await fetchCourseContent(studentId, courseId);

      if (!mounted) return;

      Navigator.of(context, rootNavigator: true).pop();

      showDialog(
        context: context,
        builder: (dialogContext) {
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 24,
            ),
            child: Container(
              constraints: const BoxConstraints(maxHeight: 680),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      _iconContainer(
                        Icons.folder_copy_outlined,
                        secondaryColor,
                        48,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Course Materials",
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              courseName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: subtitleColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _closeButton(dialogContext),
                    ],
                  ),

                  const SizedBox(height: 18),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F7F6),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.person_outline,
                          color: primaryColor,
                          size: 20,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            studentName,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: textColor,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Text(
                          "${contents.length} Files",
                          style: TextStyle(
                            color: primaryColor,
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  if (contents.isEmpty)
                    Flexible(child: _buildEmptyContent())
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: contents.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 11),
                        itemBuilder: (context, index) {
                          final item = contents[index];

                          final title = _getString(
                            item,
                            ["title"],
                            "Untitled",
                          );

                          final fileName = _getString(
                            item,
                            ["file_name", "fileName"],
                          );

                          final description = _getString(
                            item,
                            ["description"],
                          );

                          final fileUrl = _getString(
                            item,
                            ["file_url", "fileUrl"],
                          );

                          final filePath = _getString(
                            item,
                            ["file_path", "filePath"],
                          );

                          final uploadedDate = _getString(
                            item,
                            ["uploaded_date", "uploadedDate"],
                          );

                          return _buildContentCard(
                            title: title,
                            fileName: fileName,
                            description: description,
                            fileUrl: fileUrl,
                            filePath: filePath,
                            uploadedDate: uploadedDate,
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );
    } catch (e) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();

        _showError(
          e.toString().replaceFirst("Exception: ", ""),
        );
      }
    }
  }

  // ============================================================
  // EMPTY COURSE CONTENT
  // ============================================================

  Widget _buildEmptyContent() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.folder_off_outlined,
              size: 58,
              color: Colors.grey.shade300,
            ),
            const SizedBox(height: 13),
            Text(
              "No Materials Available",
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: textColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              "Course materials uploaded by the student will appear here.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: subtitleColor,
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
  // COURSE CONTENT CARD
  // ============================================================

  Widget _buildContentCard({
    required String title,
    required String fileName,
    required String description,
    required String fileUrl,
    required String filePath,
    required String uploadedDate,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFAFBFC),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE9EEF1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconContainer(
                _fileIcon(fileName.isNotEmpty ? fileName : fileUrl),
                secondaryColor,
                42,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),

          if (description.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              description,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade700,
                height: 1.5,
              ),
            ),
          ],

          if (fileName.isNotEmpty) ...[
            const SizedBox(height: 11),
            Row(
              children: [
                Icon(
                  Icons.attach_file,
                  size: 16,
                  color: subtitleColor,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: subtitleColor,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ],

          if (uploadedDate.isNotEmpty) ...[
            const SizedBox(height: 7),
            Row(
              children: [
                Icon(
                  Icons.calendar_today_outlined,
                  size: 13,
                  color: subtitleColor,
                ),
                const SizedBox(width: 6),
                Text(
                  "Uploaded ${_formatDate(uploadedDate)}",
                  style: TextStyle(
                    fontSize: 10,
                    color: subtitleColor,
                  ),
                ),
              ],
            ),
          ],

          if (fileUrl.isNotEmpty || filePath.isNotEmpty) ...[
            const SizedBox(height: 13),
            SizedBox(
              height: 42,
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  _openFile(fileUrl, filePath, fileName);
                },
                icon: const Icon(Icons.open_in_new, size: 17),
                label: const Text(
                  "Open Material",
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: secondaryColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // FILE ICON
  // ============================================================

  IconData _fileIcon(String file) {
    final value = file.toLowerCase();

    if (value.endsWith(".pdf")) {
      return Icons.picture_as_pdf_outlined;
    }

    if (value.endsWith(".doc") || value.endsWith(".docx")) {
      return Icons.article_outlined;
    }

    if (value.endsWith(".jpg") ||
        value.endsWith(".jpeg") ||
        value.endsWith(".png") ||
        value.endsWith(".webp")) {
      return Icons.image_outlined;
    }

    return Icons.insert_drive_file_outlined;
  }

  // ============================================================
  // OPEN FILE
  // ============================================================

  Future<void> _openFile(
    String fileUrl,
    String filePath,
    String fileName,
  ) async {
    try {
      String url = fileUrl.isNotEmpty ? fileUrl : filePath;

      if (url.isEmpty) {
        _showError("File URL is not available.");
        return;
      }

      if (!url.startsWith("http://") &&
          !url.startsWith("https://")) {
        final baseUrl = ApiClient.baseUrlForFiles;

        if (baseUrl.endsWith("/") && url.startsWith("/")) {
          url = baseUrl.substring(0, baseUrl.length - 1) + url;
        } else if (!baseUrl.endsWith("/") &&
            !url.startsWith("/")) {
          url = "$baseUrl/$url";
        } else {
          url = "$baseUrl$url";
        }
      }

      final lowerFileName = fileName.toLowerCase();
      final lowerUrl = url.toLowerCase().split("?").first;

      final isImage =
          lowerFileName.endsWith(".jpg") ||
          lowerFileName.endsWith(".jpeg") ||
          lowerFileName.endsWith(".png") ||
          lowerFileName.endsWith(".webp") ||
          lowerUrl.endsWith(".jpg") ||
          lowerUrl.endsWith(".jpeg") ||
          lowerUrl.endsWith(".png") ||
          lowerUrl.endsWith(".webp");

      if (isImage) {
        _showImageDialog(
          imageUrl: url,
          fileName: fileName,
        );
        return;
      }

      final uri = Uri.tryParse(url);

      if (uri == null ||
          (uri.scheme != "http" && uri.scheme != "https")) {
        _showError("Invalid file URL.");
        return;
      }

      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched) {
        _showError("Unable to open this file.");
      }
    } catch (e) {
      _showError("Unable to open file.\n$e");
    }
  }

  // ============================================================
  // IMAGE PREVIEW
  // ============================================================

  void _showImageDialog({
    required String imageUrl,
    required String fileName,
  }) {
    showDialog(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(12),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.image_outlined,
                        color: primaryColor,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          fileName.isNotEmpty
                              ? fileName
                              : "Uploaded Image",
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                      ),
                      _closeButton(dialogContext),
                    ],
                  ),
                ),

                Container(
                  width: double.infinity,
                  constraints: BoxConstraints(
                    maxHeight:
                        MediaQuery.of(dialogContext).size.height * 0.70,
                  ),
                  color: Colors.black,
                  child: InteractiveViewer(
                    minScale: 0.5,
                    maxScale: 4,
                    child: Image.network(
                      imageUrl,
                      fit: BoxFit.contain,
                      loadingBuilder: (
                        context,
                        child,
                        loadingProgress,
                      ) {
                        if (loadingProgress == null) return child;

                        return SizedBox(
                          height: 300,
                          child: Center(
                            child: CircularProgressIndicator(
                              color: primaryColor,
                              value:
                                  loadingProgress.expectedTotalBytes != null
                                      ? loadingProgress.cumulativeBytesLoaded /
                                          loadingProgress.expectedTotalBytes!
                                      : null,
                            ),
                          ),
                        );
                      },
                      errorBuilder: (_, __, ___) {
                        return const SizedBox(
                          height: 300,
                          child: Center(
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: Colors.white,
                              size: 55,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.all(13),
                  child: Row(
                    children: [
                      Icon(
                        Icons.zoom_in,
                        size: 18,
                        color: subtitleColor,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          "Pinch to zoom image",
                          style: TextStyle(
                            fontSize: 11,
                            color: subtitleColor,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(dialogContext);
                        },
                        child: Text(
                          "Close",
                          style: TextStyle(
                            color: primaryColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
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
  // MARK COURSE DONE
  // POST /api/Tutor/mark-course-done
  // BODY: { studentId, courseId }
  // ============================================================

  Future<void> completeCourse({
    required int studentId,
    required int courseId,
    required String studentName,
    required String courseName,
  }) async {
    if (studentId <= 0 || courseId <= 0) {
      _showError("Invalid student ID or course ID.");
      return;
    }

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          insetPadding: const EdgeInsets.symmetric(horizontal: 22),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    height: 65,
                    width: 65,
                    decoration: BoxDecoration(
                      color: successColor.withOpacity(0.10),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.verified_outlined,
                      size: 34,
                      color: successColor,
                    ),
                  ),
                ),

                const SizedBox(height: 17),

                Center(
                  child: Text(
                    "Finalize Course",
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                    ),
                  ),
                ),

                const SizedBox(height: 9),

                Center(
                  child: Text(
                    "Are you sure you want to mark this course as completed?",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: subtitleColor,
                      height: 1.5,
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                _infoRow("Student", studentName),
                const SizedBox(height: 9),
                _infoRow("Course", courseName),

                const SizedBox(height: 16),

                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF8E9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline,
                        color: Color(0xFFCC8A20),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          "All required classes must already be completed. The backend will calculate the total fee and finalize the course.",
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.brown.shade700,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 21),

                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(dialogContext, false);
                        },
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          foregroundColor: textColor,
                          side: BorderSide(
                            color: Colors.grey.shade300,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text("Cancel"),
                      ),
                    ),

                    const SizedBox(width: 11),

                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(dialogContext, true);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          "Finalize",
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    if (confirm != true || !mounted) return;

    _showLoadingDialog();

    try {
      final response = await ApiClient.post(
        "/api/Tutor/mark-course-done",
        {
          "studentId": studentId,
          "courseId": courseId,
        },
      );

      if (!mounted) return;

      // Close loading dialog.
      Navigator.of(context, rootNavigator: true).pop();

      if (response.statusCode >= 200 &&
          response.statusCode < 300) {
        dynamic decoded;

        try {
          decoded = jsonDecode(response.body);
        } catch (_) {
          decoded = null;
        }

        if (decoded is! Map) {
          _showError(
            "Course was finalized, but the server returned an invalid response.",
          );
          return;
        }

        // Read the exact values returned by the backend.
        final String message = _getString(
          decoded,
          ["message"],
          "Course finalized successfully.",
        );

        final int completedClasses = _toInt(
          _getValue(decoded, [
            "completed_classes",
            "completedClasses",
          ]),
        );

        final int totalClasses = _toInt(
          _getValue(decoded, [
            "total_classes",
            "totalClasses",
          ]),
        );

        final double totalHours = _toDouble(
          _getValue(decoded, [
            "totalHours",
            "total_hours",
          ]),
        );

        final double hourlyRate = _toDouble(
          _getValue(decoded, [
            "hourlyRate",
            "hourly_rate",
          ]),
        );

        final double totalFee = _toDouble(
          _getValue(decoded, [
            "totalFee",
            "total_fee",
          ]),
        );

        final String courseStatus = _getString(
          decoded,
          ["course_status", "courseStatus"],
          "Completed",
        );

        // Refresh the student list after successful finalization.
        await fetchMyStudents();

        if (!mounted) return;

        // Show detailed completion result.
        _showCourseFinalizedDialog(
          message: message,
          completedClasses: completedClasses,
          totalClasses: totalClasses,
          totalHours: totalHours,
          hourlyRate: hourlyRate,
          totalFee: totalFee,
          courseStatus: courseStatus,
          studentName: studentName,
          courseName: courseName,
        );
      } else {
        _showError(_extractErrorMessage(response.body));
      }
    } catch (e) {
      if (mounted) {
        // Close loading dialog if it is still open.
        Navigator.of(context, rootNavigator: true).pop();

        _showError("Unable to finalize course.\n$e");
      }
    }
  }

  // ============================================================
  // COURSE FINALIZED SUCCESS DIALOG
  // Displays actual backend response details.
  // ============================================================

  void _showCourseFinalizedDialog({
    required String message,
    required int completedClasses,
    required int totalClasses,
    required double totalHours,
    required double hourlyRate,
    required double totalFee,
    required String courseStatus,
    required String studentName,
    required String courseName,
  }) {
    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 25,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // SUCCESS ICON
                  Container(
                    height: 76,
                    width: 76,
                    decoration: BoxDecoration(
                      color: successColor.withOpacity(0.11),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_circle_rounded,
                      color: successColor,
                      size: 49,
                    ),
                  ),

                  const SizedBox(height: 17),

                  // TITLE
                  Text(
                    "Course Finalized\nSuccessfully",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 21,
                      height: 1.25,
                      fontWeight: FontWeight.w900,
                      color: textColor,
                    ),
                  ),

                  const SizedBox(height: 9),

                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: subtitleColor,
                      height: 1.5,
                    ),
                  ),

                  const SizedBox(height: 19),

                  // STUDENT AND COURSE DETAILS
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F8FA),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _infoRow("Student", studentName),
                        const SizedBox(height: 9),
                        _infoRow("Course", courseName),
                      ],
                    ),
                  ),

                  const SizedBox(height: 17),

                  // SUMMARY TITLE
                  Row(
                    children: [
                      Icon(
                        Icons.receipt_long_outlined,
                        color: primaryColor,
                        size: 19,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        "Course Completion Summary",
                        style: TextStyle(
                          color: textColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // COMPLETED CLASSES
                  _buildFinalizationDetail(
                    label: "Completed Classes",
                    value: "$completedClasses/$totalClasses",
                    icon: Icons.menu_book_outlined,
                  ),

                  const SizedBox(height: 10),

                  // TOTAL HOURS
                  _buildFinalizationDetail(
                    label: "Total Hours",
                    value: _formatNumber(totalHours),
                    icon: Icons.access_time_rounded,
                  ),

                  const SizedBox(height: 10),

                  // HOURLY RATE
                  _buildFinalizationDetail(
                    label: "Hourly Rate",
                    value: _formatMoney(hourlyRate),
                    icon: Icons.payments_outlined,
                  ),

                  const SizedBox(height: 10),

                  // TOTAL COURSE FEE
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF8F5),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: successColor.withOpacity(0.20),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          height: 38,
                          width: 38,
                          decoration: BoxDecoration(
                            color: successColor.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.account_balance_wallet_outlined,
                            color: successColor,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Text(
                            "Total Course Fee",
                            style: TextStyle(
                              color: textColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Flexible(
                          child: Text(
                            _formatMoney(totalFee),
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              color: successColor,
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // COURSE STATUS
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: successColor.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.verified_rounded,
                          color: successColor,
                          size: 19,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            "Course Status",
                            style: TextStyle(
                              color: textColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        Text(
                          courseStatus,
                          style: TextStyle(
                            color: successColor,
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 21),

                  // CLOSE BUTTON
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(dialogContext);
                      },
                      icon: const Icon(
                        Icons.check_rounded,
                        size: 19,
                      ),
                      label: const Text(
                        "Done",
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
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

  // ============================================================
  // FINALIZATION DETAIL ROW
  // ============================================================

  Widget _buildFinalizationDetail({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 13,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFEDF0F2),
        ),
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: subtitleColor,
            size: 19,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: subtitleColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: textColor,
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // NUMBER FORMATTING
  // ============================================================

  String _formatNumber(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }

    return value.toStringAsFixed(2).replaceFirst(
          RegExp(r'\.?0+$'),
          '',
        );
  }

  String _formatMoney(double value) {
    final formatted = _formatNumber(value);
    final parts = formatted.split(".");
    final wholeNumber = parts[0];

    final buffer = StringBuffer();

    for (int i = 0; i < wholeNumber.length; i++) {
      buffer.write(wholeNumber[i]);

      final remaining = wholeNumber.length - i - 1;

      if (remaining > 0 && remaining % 3 == 0) {
        buffer.write(",");
      }
    }

    if (parts.length > 1) {
      return "${buffer.toString()}.${parts[1]}";
    }

    return buffer.toString();
  }

  // ============================================================
  // GIVE FEEDBACK
  // POST /api/Tutor/give-feedback
  //
  // FIXES APPLIED (button "does nothing" report):
  //  1. The button is NEVER a silent onPressed:null anymore —
  //     invalid IDs now show a visible error instead of a dead
  //     tap target.
  //  2. Submit errors are shown AFTER the dialog closes: a
  //     SnackBar raised while a modal dialog is open renders
  //     BEHIND the dialog barrier, which looked like the button
  //     not working.
  //  3. The list refreshes on every outcome, so a server-side
  //     "Feedback already submitted" instantly flips the card
  //     to "Feedback Submitted".
  // ============================================================

  Future<void> _showFeedbackDialog({
    required int studentId,
    required int courseId,
    required String studentName,
    required String courseName,
  }) async {
    // Same guard as completeCourse(): visible, not silent.
    if (studentId <= 0 || courseId <= 0) {
      _showError("Invalid student ID or course ID.");
      return;
    }

    double rating = 5;

    final commentController = TextEditingController();

    bool isSubmitting = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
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
                borderRadius: BorderRadius.circular(24),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _iconContainer(
                          Icons.rate_review_outlined,
                          secondaryColor,
                          46,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Give Feedback",
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: textColor,
                                ),
                              ),
                              Text(
                                "Share your learning experience",
                                style: TextStyle(
                                  fontSize: 11,
                                  color: subtitleColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _closeButton(dialogContext),
                      ],
                    ),

                    const SizedBox(height: 20),

                    Container(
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
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            courseName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: subtitleColor,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 22),

                    Center(
                      child: Text(
                        "How was your experience?",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                    ),

                    const SizedBox(height: 10),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(5, (index) {
                        final star = index + 1;

                        return IconButton(
                          onPressed: isSubmitting
                              ? null
                              : () {
                                  setDialogState(() {
                                    rating = star.toDouble();
                                  });
                                },
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                          ),
                          constraints: const BoxConstraints(),
                          icon: Icon(
                            star <= rating
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            color: const Color(0xFFF5B82E),
                            size: 37,
                          ),
                        );
                      }),
                    ),

                    Center(
                      child: Text(
                        _ratingText(rating),
                        style: TextStyle(
                          color: primaryColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),

                    const SizedBox(height: 22),

                    Text(
                      "Your Comments",
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: textColor,
                        fontSize: 13,
                      ),
                    ),

                    const SizedBox(height: 9),

                    TextField(
                      controller: commentController,
                      maxLines: 4,
                      enabled: !isSubmitting,
                      decoration: InputDecoration(
                        hintText: "Write your feedback here...",
                        hintStyle: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade400,
                        ),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFB),
                        contentPadding: const EdgeInsets.all(14),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: BorderSide(
                            color: Colors.grey.shade200,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: BorderSide(
                            color: Colors.grey.shade200,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(13),
                          borderSide: BorderSide(
                            color: primaryColor,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 21),

                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: isSubmitting
                                ? null
                                : () {
                                    Navigator.pop(dialogContext);
                                  },
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 47),
                              foregroundColor: textColor,
                              side: BorderSide(
                                color: Colors.grey.shade300,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: const Text("Cancel"),
                          ),
                        ),

                        const SizedBox(width: 11),

                        Expanded(
                          child: ElevatedButton(
                            onPressed: isSubmitting
                                ? null
                                : () async {
                                    setDialogState(() {
                                      isSubmitting = true;
                                    });

                                    try {
                                      final response =
                                          await ApiClient.post(
                                        "/api/Tutor/give-feedback",
                                        {
                                          "studentId": studentId,
                                          "courseId": courseId,
                                          "rating": rating.toInt(),
                                          "comment": commentController.text.trim(),
                                        },
                                      );

                                      final int status =
                                          response.statusCode;
                                      final String body =
                                          response.body;

                                      // Close the dialog FIRST so
                                      // the result message is not
                                      // rendered behind the modal
                                      // barrier.
                                      if (dialogContext.mounted) {
                                        Navigator.pop(dialogContext);
                                      }

                                      // Refresh on every outcome:
                                      // if the server says the
                                      // feedback already exists,
                                      // the card flips to
                                      // "Feedback Submitted".
                                      await fetchMyStudents();

                                      if (!mounted) return;

                                      if (status >= 200 &&
                                          status < 300) {
                                        _showSuccess(
                                          "Feedback submitted successfully.",
                                        );
                                      } else {
                                        _showError(
                                          _extractErrorMessage(body),
                                        );
                                      }
                                    } catch (e) {
                                      if (dialogContext.mounted) {
                                        Navigator.pop(dialogContext);
                                      }

                                      if (!mounted) return;

                                      await fetchMyStudents();

                                      if (!mounted) return;

                                      _showError(
                                        "Unable to submit feedback.\n$e",
                                      );
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryColor,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              minimumSize: const Size(0, 47),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: isSubmitting
                                ? const SizedBox(
                                    height: 19,
                                    width: 19,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    "Submit Feedback",
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    _disposeLater(commentController);
  }

  // ============================================================
  // RATING TEXT
  // ============================================================

  String _ratingText(double rating) {
    switch (rating.toInt()) {
      case 1:
        return "Poor";
      case 2:
        return "Fair";
      case 3:
        return "Good";
      case 4:
        return "Very Good";
      default:
        return "Excellent";
    }
  }

  // ============================================================
  // STUDENT CARD
  // ============================================================

  Widget _buildStudentCard({
    required int studentId,
    required int courseId,
    required String studentName,
    required String courseName,
    required bool isCompleted,
    required String completedDate,
    required bool feedbackGiven,
  }) {
    final statusColor = isCompleted ? successColor : warningColor;

    return Container(
      margin: const EdgeInsets.only(bottom: 17),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFFEBEFF2),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1B3440).withOpacity(0.045),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // STUDENT HEADER
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 18, 17, 15),
            child: Row(
              children: [
                Container(
                  width: 53,
                  height: 53,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        primaryColor,
                        const Color(0xFF36A99A),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: Center(
                    child: Text(
                      _initials(studentName),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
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
                        studentName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                        ),
                      ),

                      const SizedBox(height: 6),

                      Row(
                        children: [
                          Icon(
                            Icons.menu_book_rounded,
                            size: 15,
                            color: primaryColor,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              courseName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: subtitleColor,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 5),

                Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: Colors.grey.shade300,
                  size: 15,
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 17),
            child: Divider(
              height: 1,
              color: Colors.grey.shade100,
            ),
          ),

          // COURSE STATUS
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 15, 17, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "COURSE STATUS",
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w800,
                    color: subtitleColor,
                  ),
                ),

                const SizedBox(height: 11),

                Row(
                  children: [
                    Expanded(
                      child: _buildStatusBox(
                        isCompleted ? "Completed" : "In Progress",
                        isCompleted
                            ? Icons.check_circle_outline_rounded
                            : Icons.schedule_rounded,
                        statusColor,
                      ),
                    ),

                    const SizedBox(width: 9),

                    Expanded(
                      child: _buildStatusBox(
                        feedbackGiven ? "Feedback Given" : "No Feedback",
                        feedbackGiven
                            ? Icons.rate_review_rounded
                            : Icons.rate_review_outlined,
                        feedbackGiven
                            ? secondaryColor
                            : const Color(0xFF89939D),
                      ),
                    ),
                  ],
                ),

                if (isCompleted && completedDate.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        Icons.event_available_outlined,
                        size: 16,
                        color: successColor,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        "Completed on ${_formatDate(completedDate)}",
                        style: TextStyle(
                          fontSize: 11,
                          color: subtitleColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // ACTION SECTION
          Container(
            padding: const EdgeInsets.fromLTRB(17, 15, 17, 17),
            decoration: const BoxDecoration(
              color: Color(0xFFFAFBFC),
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(22),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "COURSE MANAGEMENT",
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w800,
                    color: subtitleColor,
                  ),
                ),

                const SizedBox(height: 11),

                // VIEW CONTENT
                _buildActionButton(
                  label: "View Course Content",
                  icon: Icons.folder_open_rounded,
                  color: secondaryColor,
                  filled: false,
                  onPressed: studentId <= 0 || courseId <= 0
                      ? null
                      : () {
                          showCourseContent(
                            studentId: studentId,
                            courseId: courseId,
                            studentName: studentName,
                            courseName: courseName,
                          );
                        },
                ),

                const SizedBox(height: 9),

                // FINALIZE COURSE
                if (!isCompleted)
                  _buildActionButton(
                    label: "Finalize Course",
                    icon: Icons.verified_rounded,
                    color: primaryColor,
                    filled: true,
                    onPressed: studentId <= 0 || courseId <= 0
                        ? null
                        : () {
                            completeCourse(
                              studentId: studentId,
                              courseId: courseId,
                              studentName: studentName,
                              courseName: courseName,
                            );
                          },
                  )
                else
                  _buildCompletedBox(
                    "Course Successfully Completed",
                    Icons.check_circle_rounded,
                    successColor,
                  ),

                const SizedBox(height: 9),

                // FEEDBACK
                // Always tappable: invalid IDs are validated
                // INSIDE _showFeedbackDialog with a visible
                // error, instead of a silently dead button.
                if (!feedbackGiven)
                  _buildActionButton(
                    label: "Give Feedback",
                    icon: Icons.rate_review_rounded,
                    color: secondaryColor,
                    filled: false,
                    onPressed: () {
                      _showFeedbackDialog(
                        studentId: studentId,
                        courseId: courseId,
                        studentName: studentName,
                        courseName: courseName,
                      );
                    },
                  )
                else
                  _buildCompletedBox(
                    "Feedback Submitted",
                    Icons.check_circle_outline_rounded,
                    secondaryColor,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // STUDENT INITIALS
  // ============================================================

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((element) => element.isNotEmpty)
        .toList();

    if (parts.isEmpty) return "S";

    if (parts.length == 1) {
      return parts.first[0].toUpperCase();
    }

    return "${parts.first[0]}${parts.last[0]}".toUpperCase();
  }

  // ============================================================
  // STATUS BADGE
  // ============================================================

  Widget _buildStatusBox(
    String title,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 11,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.085),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withOpacity(0.12),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ACTION BUTTON
  // ============================================================

  Widget _buildActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required bool filled,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 45,
      child: filled
          ? ElevatedButton.icon(
              onPressed: onPressed,
              icon: Icon(icon, size: 18),
              label: Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.grey.shade300,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            )
          : OutlinedButton.icon(
              onPressed: onPressed,
              icon: Icon(icon, size: 18),
              label: Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: color,
                side: BorderSide(
                  color: color.withOpacity(0.35),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
    );
  }

  // ============================================================
  // COMPLETED STATUS BOX
  // ============================================================

  Widget _buildCompletedBox(
    String title,
    IconData icon,
    Color color,
  ) {
    return Container(
      width: double.infinity,
      height: 45,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withOpacity(0.15),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // STATISTICS CARD
  // ============================================================

  Widget _buildStatisticsCard() {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(19),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.035),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildStatistic(
              "Total",
              totalStudents.toString(),
              Icons.people_alt_outlined,
              primaryColor,
            ),
          ),

          Container(
            width: 1,
            height: 43,
            color: Colors.grey.shade200,
          ),

          Expanded(
            child: _buildStatistic(
              "Active",
              activeCourses.toString(),
              Icons.menu_book_outlined,
              warningColor,
            ),
          ),

          Container(
            width: 1,
            height: 43,
            color: Colors.grey.shade200,
          ),

          Expanded(
            child: _buildStatistic(
              "Completed",
              completedCourses.toString(),
              Icons.task_alt_rounded,
              successColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatistic(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Column(
      children: [
        Icon(icon, size: 21, color: color),
        const SizedBox(height: 7),
        Text(
          value,
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w900,
            color: textColor,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: subtitleColor,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // MAIN BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: fetchMyStudents,
          color: primaryColor,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // HEADER
              SliverToBoxAdapter(
                child: _buildHeader(),
              ),

              // STATISTICS
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    17,
                    18,
                    17,
                    21,
                  ),
                  child: _buildStatisticsCard(),
                ),
              ),

              // STUDENTS SECTION TITLE
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    18,
                    0,
                    18,
                    14,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              "Student Overview",
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              "Manage your student courses and activities",
                              style: TextStyle(
                                fontSize: 11,
                                color: subtitleColor,
                              ),
                            ),
                          ],
                        ),
                      ),

                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: primaryColor.withOpacity(0.09),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          "$totalStudents",
                          style: TextStyle(
                            color: primaryColor,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // LOADING STATE
              if (isLoading && studentsList.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildLoadingState(),
                )

              // EMPTY STATE
              else if (studentsList.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildEmptyState(),
                )

              // STUDENT LIST
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    17,
                    0,
                    17,
                    30,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final item = studentsList[index];

                        final int studentId = _toInt(
                          _getValue(item, [
                            "studentId",
                            "student_id",
                          ]),
                        );

                        final int courseId = _toInt(
                          _getValue(item, [
                            "courseId",
                            "course_id",
                          ]),
                        );

                        final String studentName = _getString(
                          item,
                          ["studentName", "student_name"],
                          "Student Name",
                        );

                        final String courseName = _getString(
                          item,
                          ["courseName", "course_name"],
                          "Course Name",
                        );

                        final bool isCompleted = _toBool(
                          _getValue(item, [
                            "isCompleted",
                            "is_completed",
                          ]),
                        );

                        final String completedDate = _getString(
                          item,
                          [
                            "completedDate",
                            "completed_date",
                          ],
                        );

                        final bool feedbackGiven = _toBool(
                          _getValue(item, [
                            "feedbackGiven",
                            "feedback_given",
                          ]),
                        );

                        return _buildStudentCard(
                          studentId: studentId,
                          courseId: courseId,
                          studentName: studentName,
                          courseName: courseName,
                          isCompleted: isCompleted,
                          completedDate: completedDate,
                          feedbackGiven: feedbackGiven,
                        );
                      },
                      childCount: studentsList.length,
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
  // IMPROVED HEADER
  // Removed HOUSE OF TUTOR and Tutor Dashboard branding.
  // ============================================================

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        21,
        21,
        21,
        27,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            primaryDark,
            primaryColor,
            const Color(0xFF168F82),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(27),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 45,
                width: 45,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.groups_rounded,
                  color: Colors.white,
                  size: 25,
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Text(
                  "My Students",
                  style: const TextStyle(
                    fontSize: 20,
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                  ),
                ),
              ),

              Material(
                color: Colors.white.withOpacity(0.14),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: isLoading ? null : fetchMyStudents,
                  borderRadius: BorderRadius.circular(12),
                  child: const SizedBox(
                    width: 43,
                    height: 43,
                    child: Icon(
                      Icons.refresh_rounded,
                      color: Colors.white,
                      size: 23,
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          const Text(
            "Manage your students",
            style: TextStyle(
              color: Colors.white,
              fontSize: 25,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
            ),
          ),

          const SizedBox(height: 7),

          const Text(
            "Track progress, manage courses and connect with your students.",
            style: TextStyle(
              color: Colors.white70,
              fontSize: 12,
              height: 1.5,
            ),
          ),

          const SizedBox(height: 18),

          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 13,
              vertical: 11,
            ),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.13),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.white.withOpacity(0.15),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.school_outlined,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    "$totalStudents student course${totalStudents == 1 ? '' : 's'} assigned to you",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white70,
                  size: 17,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // LOADING STATE
  // ============================================================

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(
            color: primaryColor,
            strokeWidth: 3,
          ),
          const SizedBox(height: 15),
          Text(
            "Loading your students...",
            style: TextStyle(
              color: subtitleColor,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // EMPTY STATE
  // ============================================================

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 30),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 115,
              height: 115,
              decoration: BoxDecoration(
                color: primaryColor.withOpacity(0.075),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.people_alt_outlined,
                color: primaryColor,
                size: 55,
              ),
            ),

            const SizedBox(height: 22),

            Text(
              "No Students Yet",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: textColor,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              "Your assigned students will appear here. Once a student starts learning with you, you can manage their courses and progress.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: subtitleColor,
                height: 1.6,
              ),
            ),

            const SizedBox(height: 21),

            ElevatedButton.icon(
              onPressed: fetchMyStudents,
              icon: const Icon(
                Icons.refresh_rounded,
                size: 18,
              ),
              label: const Text("Refresh"),
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 23,
                  vertical: 13,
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
  // REUSABLE ICON CONTAINER
  // ============================================================

  Widget _iconContainer(
    IconData icon,
    Color color,
    double size,
  ) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(
        icon,
        color: color,
        size: size * 0.48,
      ),
    );
  }

  // ============================================================
  // CLOSE BUTTON
  // ============================================================

  Widget _closeButton(BuildContext dialogContext) {
    return IconButton(
      onPressed: () {
        Navigator.pop(dialogContext);
      },
      icon: Icon(
        Icons.close_rounded,
        color: subtitleColor,
      ),
      style: IconButton.styleFrom(
        backgroundColor: backgroundColor,
        minimumSize: const Size(37, 37),
      ),
    );
  }

  // ============================================================
  // INFO ROW
  // ============================================================

  Widget _infoRow(
    String label,
    String value,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 65,
          child: Text(
            label,
            style: TextStyle(
              color: subtitleColor,
              fontSize: 12,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: textColor,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // LOADING DIALOG
  // ============================================================

  void _showLoadingDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        return Center(
          child: Container(
            padding: const EdgeInsets.all(23),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: CircularProgressIndicator(
              color: primaryColor,
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // SUCCESS MESSAGE
  // ============================================================

  void _showSuccess(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.check_circle_outline,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: successColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  // ============================================================
  // ERROR MESSAGE
  // ============================================================

  void _showError(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  // ============================================================
  // EXTRACT API ERROR
  // ============================================================

  String _extractErrorMessage(String body) {
    try {
      final decoded = jsonDecode(body);

      if (decoded is Map) {
        if (decoded["message"] != null) {
          return decoded["message"].toString();
        }

        if (decoded["error"] != null) {
          return decoded["error"].toString();
        }

        if (decoded["title"] != null) {
          return decoded["title"].toString();
        }

        if (decoded["errors"] is Map) {
          final errors = decoded["errors"] as Map;
          final messages = <String>[];

          errors.forEach((key, value) {
            if (value is List) {
              messages.addAll(
                value.map((e) => e.toString()),
              );
            } else {
              messages.add(value.toString());
            }
          });

          if (messages.isNotEmpty) {
            return messages.join("\n");
          }
        }
      }

      return body.isNotEmpty ? body : "Something went wrong.";
    } catch (_) {
      return body.isNotEmpty ? body : "Something went wrong.";
    }
  }

  // ============================================================
  // GET VALUE FROM JSON
  // ============================================================

  dynamic _getValue(
    dynamic item,
    List<String> keys,
  ) {
    if (item is! Map) return null;

    for (final key in keys) {
      if (item.containsKey(key) && item[key] != null) {
        return item[key];
      }
    }

    return null;
  }

  // ============================================================
  // GET STRING
  // ============================================================

  String _getString(
    dynamic item,
    List<String> keys, [
    String defaultValue = "",
  ]) {
    final value = _getValue(item, keys);

    if (value == null) return defaultValue;

    return value.toString();
  }

  // ============================================================
  // CONVERT TO INT
  // ============================================================

  int _toInt(dynamic value) {
    if (value is int) return value;

    if (value is double) return value.toInt();

    return int.tryParse(value?.toString() ?? "") ?? 0;
  }

  // ============================================================
  // CONVERT TO DOUBLE
  // ============================================================

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();

    return double.tryParse(value?.toString() ?? "") ?? 0.0;
  }

  // ============================================================
  // CONVERT TO BOOL
  // ============================================================

  bool _toBool(dynamic value) {
    if (value is bool) return value;

    if (value is String) {
      return value.toLowerCase() == "true" || value == "1";
    }

    if (value is int) return value == 1;

    return false;
  }

  // ============================================================
  // FORMAT DATE
  // ============================================================

  String _formatDate(String value) {
    if (value.isEmpty) return "";

    try {
      final date = DateTime.parse(value).toLocal();

      final day = date.day.toString().padLeft(2, "0");
      final month = date.month.toString().padLeft(2, "0");
      final year = date.year.toString();

      return "$day-$month-$year";
    } catch (_) {
      return value;
    }
  }
}