import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';

// ============================================================
// SMART TUTOR REPLACEMENT - STUDENT SCREENS
//
// 1) StudentTutorReplacementScreen  -> my replacement requests
//      (status list + details + cancel)
//      GET /api/TutorReplacement/my-requests
// 2) RequestTutorReplacementScreen  -> new replacement request
//      (select assignment, reason, description, view smart
//       recommendations, pick preferred tutor)
//      GET  /api/Student/my-tutors                (existing)
//      GET  /api/TutorReplacement/recommendations
//      POST /api/TutorReplacement/request
// 3) Recommended tutor cards shared by both screens.
// ============================================================

const Color _primary = Color(0xFF1E8E7E);
const Color _darkPrimary = Color(0xFF176B60);
const Color _bg = Color(0xFFF4F6F8);

const List<String> kReplacementReasons = [
  'Tutor unavailable',
  'Tutor frequently cancels classes',
  'Not satisfied with teaching quality',
  'Difficulty understanding the tutor',
  'Tutor is taking a long-term leave',
  'Personal preference',
  'Other',
];

Color replacementStatusColor(String status) {
  switch (status) {
    case 'Pending':
      return Colors.orange.shade800;
    case 'Under Review':
      return Colors.blue.shade700;
    case 'Approved':
    case 'Tutor Assignment Pending':
      return Colors.teal.shade700;
    case 'Completed':
      return Colors.green.shade700;
    case 'Rejected':
      return Colors.red.shade700;
    case 'Cancelled':
      return Colors.grey.shade600;
    default:
      return Colors.black54;
  }
}

// ============================================================
// 1) STUDENT: MY REPLACEMENT REQUESTS (status list)
// ============================================================

class StudentTutorReplacementScreen extends StatefulWidget {
  const StudentTutorReplacementScreen({super.key});

  @override
  State<StudentTutorReplacementScreen> createState() =>
      _StudentTutorReplacementScreenState();
}

class _StudentTutorReplacementScreenState
    extends State<StudentTutorReplacementScreen> {
  bool isLoading = true;
  String errorMessage = '';
  List<dynamic> requests = [];

  @override
  void initState() {
    super.initState();
    fetchRequests();
  }

  Future<void> fetchRequests() async {
    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    try {
      final response =
          await ApiClient.get('/api/TutorReplacement/my-requests');
      final data = await ApiClient.decodeJson(response);

      if (!mounted) return;

      if (response.statusCode == 200 && data is Map) {
        setState(() {
          requests = data['requests'] is List ? data['requests'] : [];
          isLoading = false;
        });
      } else {
        setState(() {
          isLoading = false;
          errorMessage = data is Map
              ? (data['message'] ?? 'Failed to load requests').toString()
              : 'Failed to load requests';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        errorMessage = 'Unable to connect to server.';
      });
    }
  }

  Future<void> _cancelRequest(int id) async {
    try {
      final response =
          await ApiClient.put('/api/TutorReplacement/cancel/$id', {});
      final data = await ApiClient.decodeJson(response);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(data is Map
              ? (data['message'] ?? 'Done').toString()
              : 'Done'),
        ),
      );
      fetchRequests();
    } catch (_) {}
  }

  void _openDetail(dynamic request) {
    if (request is! Map) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (_, controller) => SingleChildScrollView(
          controller: controller,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Replacement Request Details',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 14),
              _detailRow('Course', '${request['course_title'] ?? '-'}'),
              _detailRow(
                  'Current Tutor', '${request['current_tutor_name'] ?? '-'}'),
              _detailRow('Reason', '${request['reason'] ?? '-'}'),
              if ((request['description'] ?? '').toString().isNotEmpty)
                _detailRow('Your note', '${request['description']}'),
              _detailRow('Status', '${request['status'] ?? '-'}'),
              if (request['preferred_tutor_name'] != null)
                _detailRow(
                    'Preferred tutor', '${request['preferred_tutor_name']}'),
              if (request['assigned_tutor_name'] != null)
                _detailRow(
                    'Assigned tutor', '${request['assigned_tutor_name']}'),
              if (request['tutor_response'] != null)
                _detailRow('Tutor response', '${request['tutor_response']}'),
              if (request['admin_remarks'] != null)
                _detailRow('Admin remarks', '${request['admin_remarks']}'),
              if (request['remaining_classes'] != null)
                _detailRow('Remaining classes', '${request['remaining_classes']}'),
              if (request['transferred_classes'] != null &&
                  (request['transferred_classes'] as num) > 0)
                _detailRow(
                    'Classes transferred', '${request['transferred_classes']}'),
              if (request['transfer_date'] != null)
                _detailRow('Transfer date', '${request['transfer_date']}'),
              if (request['financial_status'] != null &&
                  request['financial_status'] != 'None')
                _detailRow(
                  'Fee adjustment',
                  '${request['financial_status']}'
                  '${request['fee_difference'] != null ? ' (${request['fee_difference']})' : ''}',
                ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label,
                style: const TextStyle(fontSize: 12.5, color: Colors.black54)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _darkPrimary,
        elevation: 0,
        centerTitle: true,
        title: const Text('Tutor Replacement',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const RequestTutorReplacementScreen(),
            ),
          );
          fetchRequests();
        },
        icon: const Icon(Icons.swap_horiz_rounded),
        label: const Text('Request Replacement'),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: _primary))
          : errorMessage.isNotEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(errorMessage, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: fetchRequests,
                          style: ElevatedButton.styleFrom(
                              backgroundColor: _primary,
                              foregroundColor: Colors.white),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : requests.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No tutor replacement requests yet.\nUse "Request Replacement" to change your tutor.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.black54, height: 1.5),
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      color: _primary,
                      onRefresh: fetchRequests,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                        itemCount: requests.length,
                        itemBuilder: (context, index) {
                          final dynamic r = requests[index];
                          if (r is! Map) return const SizedBox.shrink();

                          final String status =
                              (r['status'] ?? 'Pending').toString();
                          final Color statusColor =
                              replacementStatusColor(status);

                          // The assigned tutor rejected the assignment:
                          // Tutor Assignment Pending with no assigned tutor.
                          final bool needsNewTutor =
                              status == 'Tutor Assignment Pending' &&
                                  r['assigned_tutor_id'] == null;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${r['course_title'] ?? 'Course'}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: statusColor.withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        status,
                                        style: TextStyle(
                                            color: statusColor,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Current tutor: ${r['current_tutor_name'] ?? '-'}',
                                  style: const TextStyle(
                                      fontSize: 12.5, color: Colors.black54),
                                ),
                                Text(
                                  'Reason: ${r['reason'] ?? '-'}',
                                  style: const TextStyle(
                                      fontSize: 12.5, color: Colors.black54),
                                ),
                                if (r['assigned_tutor_name'] != null)
                                  Text(
                                    'New tutor: ${r['assigned_tutor_name']}',
                                    style: const TextStyle(
                                        fontSize: 12.5,
                                        color: _darkPrimary,
                                        fontWeight: FontWeight.w600),
                                  ),

                                // Assigned tutor rejected -> ask student
                                // to select another suitable tutor.
                                if (needsNewTutor) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFF4E5),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Text(
                                      'The selected tutor could not take this '
                                      'assignment. Please select another tutor.',
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF92400E),
                                          height: 1.4),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _primary,
                                        foregroundColor: Colors.white,
                                      ),
                                      icon: const Icon(
                                          Icons.person_search_rounded,
                                          size: 18),
                                      label: const Text('Select New Tutor'),
                                      onPressed: () async {
                                        final changed =
                                            await Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                SelectAnotherTutorScreen(
                                              replacementRequestId:
                                                  (r['replacement_request_id']
                                                          as num)
                                                      .toInt(),
                                              courseId:
                                                  (r['course_id'] as num)
                                                      .toInt(),
                                              currentTutorId:
                                                  (r['current_tutor_id']
                                                          as num)
                                                      .toInt(),
                                            ),
                                          ),
                                        );
                                        if (changed == true) {
                                          fetchRequests();
                                        }
                                      },
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    TextButton.icon(
                                      onPressed: () => _openDetail(r),
                                      icon: const Icon(Icons.visibility_outlined,
                                          size: 16, color: _primary),
                                      label: const Text('Details',
                                          style: TextStyle(color: _primary)),
                                    ),
                                    if (status == 'Pending')
                                      TextButton.icon(
                                        onPressed: () => _cancelRequest(
                                            (r['replacement_request_id'] as num)
                                                .toInt()),
                                        icon: Icon(Icons.cancel_outlined,
                                            size: 16,
                                            color: Colors.red.shade400),
                                        label: Text('Cancel',
                                            style: TextStyle(
                                                color: Colors.red.shade400)),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}

// ============================================================
// 2) STUDENT: REQUEST TUTOR REPLACEMENT (form + recommendations)
// ============================================================

class RequestTutorReplacementScreen extends StatefulWidget {
  final int? preselectedTutorId;
  final int? preselectedCourseId;
  final String? preselectedTutorName;
  final String? preselectedCourseName;

  const RequestTutorReplacementScreen({
    super.key,
    this.preselectedTutorId,
    this.preselectedCourseId,
    this.preselectedTutorName,
    this.preselectedCourseName,
  });

  @override
  State<RequestTutorReplacementScreen> createState() =>
      _RequestTutorReplacementScreenState();
}

class _RequestTutorReplacementScreenState
    extends State<RequestTutorReplacementScreen> {
  bool isLoading = true;
  bool isSubmitting = false;
  bool isLoadingRecommendations = false;
  String errorMessage = '';

  List<dynamic> assignments = []; // from /api/Student/my-tutors
  Map<String, dynamic>? selectedAssignment;

  String? selectedReason;
  final TextEditingController descriptionController = TextEditingController();

  List<dynamic> recommendations = [];
  int? preferredTutorId; // null = automatic recommendation
  bool showRecommendations = false;

  @override
  void initState() {
    super.initState();
    if (widget.preselectedTutorId != null &&
        widget.preselectedCourseId != null) {
      selectedAssignment = {
        'tutorId': widget.preselectedTutorId,
        'tutorName': widget.preselectedTutorName ?? 'Tutor',
        'courseId': widget.preselectedCourseId,
        'courseName': widget.preselectedCourseName ?? 'Course',
      };
    }
    fetchAssignments();
  }

  @override
  void dispose() {
    descriptionController.dispose();
    super.dispose();
  }

  Future<void> fetchAssignments() async {
    try {
      final response = await ApiClient.get('/api/Student/my-tutors');
      final data = await ApiClient.decodeJson(response);
      if (!mounted) return;

      if (response.statusCode == 200 && data is List) {
        // Only ACTIVE assignments (course not completed) can request
        // a replacement (business rule 1).
        final active = data
            .where((t) => t is Map && t['isCompleted'] != true)
            .toList();

        setState(() {
          assignments = active;
          isLoading = false;

          // keep preselection if it exists in the list
          if (selectedAssignment != null) {
            final match = active.where((t) =>
                t['tutorId'] == selectedAssignment!['tutorId'] &&
                t['courseId'] == selectedAssignment!['courseId']);
            selectedAssignment =
                match.isNotEmpty ? Map<String, dynamic>.from(match.first) : null;
          }
        });
      } else {
        setState(() {
          isLoading = false;
          errorMessage = 'Unable to load your active tutors.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        errorMessage = 'Unable to connect to server.';
      });
    }
  }

  Future<void> loadRecommendations() async {
    if (selectedAssignment == null) {
      _message('Select your current tutor and course first.', error: true);
      return;
    }

    setState(() {
      isLoadingRecommendations = true;
      showRecommendations = true;
      recommendations = [];
      preferredTutorId = null;
    });

    try {
      final int courseId = (selectedAssignment!['courseId'] as num).toInt();
      final int tutorId = (selectedAssignment!['tutorId'] as num).toInt();

      final response = await ApiClient.get(
        '/api/TutorReplacement/recommendations'
        '?courseId=$courseId&currentTutorId=$tutorId',
      );
      final data = await ApiClient.decodeJson(response);

      if (!mounted) return;

      if (response.statusCode == 200 && data is Map) {
        setState(() {
          recommendations =
              data['recommendations'] is List ? data['recommendations'] : [];
          isLoadingRecommendations = false;
        });
      } else {
        setState(() => isLoadingRecommendations = false);
        _message(
          data is Map
              ? (data['message'] ?? 'Could not load recommendations').toString()
              : 'Could not load recommendations',
          error: true,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => isLoadingRecommendations = false);
      _message('Unable to connect to server.', error: true);
    }
  }

  Future<void> submitRequest() async {
    if (selectedAssignment == null) {
      _message('Select your current tutor and course.', error: true);
      return;
    }
    if (selectedReason == null) {
      _message('Please select a replacement reason.', error: true);
      return;
    }

    setState(() => isSubmitting = true);

    try {
      final Map<String, dynamic> body = {
        'courseId': (selectedAssignment!['courseId'] as num).toInt(),
        'currentTutorId': (selectedAssignment!['tutorId'] as num).toInt(),
        'reason': selectedReason,
        'description': descriptionController.text.trim().isEmpty
            ? null
            : descriptionController.text.trim(),
        'preferredTutorId': preferredTutorId,
      };

      final response =
          await ApiClient.post('/api/TutorReplacement/request', body);
      final data = await ApiClient.decodeJson(response);

      if (!mounted) return;
      setState(() => isSubmitting = false);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: _primary,
            content: Text(data is Map
                ? (data['message'] ?? 'Request submitted.').toString()
                : 'Request submitted.'),
          ),
        );
        Navigator.pop(context, true);
      } else {
        _message(
          data is Map
              ? (data['message'] ?? 'Could not submit the request.').toString()
              : 'Could not submit the request.',
          error: true,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => isSubmitting = false);
      _message('Unable to connect to server.', error: true);
    }
  }

  void _message(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error ? Colors.red.shade700 : _primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _darkPrimary,
        elevation: 0,
        centerTitle: true,
        title: const Text('Request Tutor Replacement',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: _primary))
          : errorMessage.isNotEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(errorMessage, textAlign: TextAlign.center),
                  ),
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionTitle('1. CURRENT TUTOR & COURSE'),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: _cardDecoration(),
                        child: assignments.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: Text(
                                  'You have no active tutor assignment eligible for replacement.',
                                  style: TextStyle(color: Colors.black54),
                                ),
                              )
                            : DropdownButtonFormField<String>(
                                value: selectedAssignment == null
                                    ? null
                                    : '${selectedAssignment!['tutorId']}|${selectedAssignment!['courseId']}',
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  contentPadding:
                                      EdgeInsets.symmetric(horizontal: 12),
                                  prefixIcon: Icon(Icons.person_outline,
                                      color: _primary),
                                ),
                                hint: const Text(
                                    'Select your current tutor & course'),
                                items: assignments.map<DropdownMenuItem<String>>((t) {
                                  return DropdownMenuItem<String>(
                                    value: '${t['tutorId']}|${t['courseId']}',
                                    child: Text(
                                      '${t['tutorName']} — ${t['courseName']}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  );
                                }).toList(),
                                onChanged: (value) {
                                  if (value == null) return;
                                  final parts = value.split('|');
                                  final match = assignments.firstWhere((t) =>
                                      t['tutorId'].toString() == parts[0] &&
                                      t['courseId'].toString() == parts[1]);
                                  setState(() {
                                    selectedAssignment =
                                        Map<String, dynamic>.from(match);
                                    recommendations = [];
                                    showRecommendations = false;
                                    preferredTutorId = null;
                                  });
                                },
                              ),
                      ),

                      const SizedBox(height: 20),
                      _sectionTitle('2. REPLACEMENT REASON'),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: _cardDecoration(),
                        child: DropdownButtonFormField<String>(
                          value: selectedReason,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            contentPadding:
                                EdgeInsets.symmetric(horizontal: 12),
                            prefixIcon:
                                Icon(Icons.help_outline, color: _primary),
                          ),
                          hint: const Text('Select a reason'),
                          items: kReplacementReasons
                              .map((r) => DropdownMenuItem(
                                    value: r,
                                    child: Text(r,
                                        overflow: TextOverflow.ellipsis),
                                  ))
                              .toList(),
                          onChanged: (value) =>
                              setState(() => selectedReason = value),
                        ),
                      ),

                      const SizedBox(height: 12),
                      Container(
                        decoration: _cardDecoration(),
                        child: TextField(
                          controller: descriptionController,
                          maxLines: 3,
                          maxLength: 1000,
                          decoration: const InputDecoration(
                            hintText:
                                'Optional: explain the reason (max 1000 characters)',
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.all(14),
                          ),
                        ),
                      ),

                      const SizedBox(height: 20),
                      _sectionTitle('3. REPLACEMENT TUTOR'),
                      const SizedBox(height: 4),
                      const Text(
                        'View smart recommendations and pick a preferred tutor, '
                        'or let Admin assign the most suitable tutor automatically.',
                        style: TextStyle(
                            fontSize: 12, color: Colors.black54, height: 1.4),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: isLoadingRecommendations
                              ? null
                              : loadRecommendations,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _primary,
                            side: const BorderSide(color: _primary),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          icon: const Icon(Icons.auto_awesome, size: 18),
                          label: Text(isLoadingRecommendations
                              ? 'Finding suitable tutors...'
                              : 'View Recommended Tutors'),
                        ),
                      ),

                      if (showRecommendations) ...[
                        const SizedBox(height: 12),
                        if (isLoadingRecommendations)
                          const Center(
                              child: Padding(
                            padding: EdgeInsets.all(14),
                            child:
                                CircularProgressIndicator(color: _primary),
                          ))
                        else if (recommendations.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: _cardDecoration(),
                            child: const Text(
                              'No suitable replacement tutors are available right now. '
                              'You can still submit the request and Admin will review it.',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.black54,
                                  height: 1.4),
                            ),
                          )
                        else ...[
                          // automatic option
                          RadioListTile<int?>(
                            value: null,
                            groupValue: preferredTutorId,
                            activeColor: _primary,
                            title: const Text('Automatic recommendation',
                                style: TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 13.5)),
                            subtitle: const Text(
                                'Admin assigns the most suitable tutor',
                                style: TextStyle(fontSize: 11.5)),
                            onChanged: (v) =>
                                setState(() => preferredTutorId = v),
                          ),
                          ...recommendations.map((t) =>
                              RecommendedTutorCard(
                                tutor: t,
                                selected: preferredTutorId ==
                                    (t is Map ? (t['tutor_id'] as num?)?.toInt() : null),
                                onSelect: () => setState(() {
                                  preferredTutorId =
                                      (t['tutor_id'] as num).toInt();
                                }),
                              )),
                        ],
                      ],

                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: isSubmitting ? null : submitRequest,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.send_rounded, size: 18),
                          label: Text(isSubmitting
                              ? 'Submitting...'
                              : 'Submit Replacement Request'),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
    );
  }

  Widget _sectionTitle(String text) => Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.1,
          color: _darkPrimary,
        ),
      );

  BoxDecoration _cardDecoration() => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      );
}

// ============================================================
// 3) RECOMMENDED TUTOR CARD (shared student + admin)
// ============================================================

class RecommendedTutorCard extends StatelessWidget {
  final dynamic tutor;
  final bool selected;
  final VoidCallback? onSelect;

  const RecommendedTutorCard({
    super.key,
    required this.tutor,
    this.selected = false,
    this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    if (tutor is! Map) return const SizedBox.shrink();

    final String name = (tutor['tutor_name'] ?? 'Tutor').toString();
    final String qualification =
        (tutor['qualification'] ?? 'Not provided').toString();
    final String experience = tutor['experience'] == null
        ? 'Not provided'
        : '${tutor['experience']} years';
    final double rating =
        double.tryParse((tutor['average_rating'] ?? 0).toString()) ?? 0;
    final int reviews =
        int.tryParse((tutor['total_reviews'] ?? 0).toString()) ?? 0;
    final double score =
        double.tryParse((tutor['recommendation_score'] ?? 0).toString()) ?? 0;
    final bool urgent = tutor['is_urgent_tutor'] == true;
    final String fee = (tutor['hourly_rate'] ?? '-').toString();
    final String mode = (tutor['teaching_mode'] ?? '-').toString();
    final String distance = tutor['distance_km'] == null
        ? 'N/A'
        : '${tutor['distance_km']} km';
    final List subjects =
        tutor['subjects_offered'] is List ? tutor['subjects_offered'] : [];
    final List slots =
        tutor['available_slots'] is List ? tutor['available_slots'] : [];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? _primary : Colors.grey.shade200,
          width: selected ? 1.6 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: const Color(0xFFE8F5F2),
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : 'T',
                  style: const TextStyle(
                      color: _primary, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 14)),
                    Text('$qualification • $experience',
                        style: const TextStyle(
                            fontSize: 11.5, color: Colors.black54)),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5F2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Score ${score.toStringAsFixed(1)}',
                  style: const TextStyle(
                      color: _darkPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 11),
                ),
              ),
              if (onSelect != null)
                Radio<int?>(
                  value: (tutor['tutor_id'] as num?)?.toInt(),
                  groupValue: selected
                      ? (tutor['tutor_id'] as num?)?.toInt()
                      : -1,
                  activeColor: _primary,
                  onChanged: (_) => onSelect!(),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _chip(Icons.star_rounded,
                  '${rating.toStringAsFixed(1)} ($reviews)', Colors.amber.shade800),
              _chip(Icons.payments_outlined, 'Rs. $fee / hr', _primary),
              _chip(Icons.school_outlined, mode, Colors.indigo),
              if (mode.toLowerCase() == 'visiting')
                _chip(Icons.place_outlined, distance, Colors.blueGrey),
              if (urgent)
                _chip(Icons.bolt_rounded, 'Urgent Tutor / Double Fee',
                    Colors.deepOrange),
              _chip(Icons.schedule,
                  '${slots.length} matching slot(s)', Colors.teal),
            ],
          ),
          if (subjects.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Subjects: ${subjects.join(', ')}',
              style: const TextStyle(fontSize: 11.5, color: Colors.black54),
            ),
          ],
          if (slots.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Available: ${slots.map((s) => '${s['day']} ${s['time']}').join(', ')}',
              style: const TextStyle(fontSize: 11, color: Colors.black45),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 10.5, color: color, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ============================================================
// SELECT ANOTHER TUTOR (after the assigned tutor rejected)
//   GET /api/TutorReplacement/recommendations
//   PUT /api/TutorReplacement/select-tutor/{id}
// ============================================================

class SelectAnotherTutorScreen extends StatefulWidget {
  final int replacementRequestId;
  final int courseId;
  final int currentTutorId;

  const SelectAnotherTutorScreen({
    super.key,
    required this.replacementRequestId,
    required this.courseId,
    required this.currentTutorId,
  });

  @override
  State<SelectAnotherTutorScreen> createState() =>
      _SelectAnotherTutorScreenState();
}

class _SelectAnotherTutorScreenState extends State<SelectAnotherTutorScreen> {
  bool isLoading = true;
  bool isSubmitting = false;
  String errorMessage = '';
  List<dynamic> recommendations = [];
  int? selectedTutorId;

  @override
  void initState() {
    super.initState();
    fetchRecommendations();
  }

  Future<void> fetchRecommendations() async {
    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    try {
      final response = await ApiClient.get(
        '/api/TutorReplacement/recommendations'
        '?courseId=${widget.courseId}&currentTutorId=${widget.currentTutorId}',
      );
      final data = await ApiClient.decodeJson(response);

      if (!mounted) return;

      if (response.statusCode == 200 && data is Map) {
        setState(() {
          recommendations =
              data['recommendations'] is List ? data['recommendations'] : [];
          isLoading = false;
        });
      } else {
        setState(() {
          isLoading = false;
          errorMessage = data is Map
              ? (data['message'] ?? 'Could not load tutors').toString()
              : 'Could not load tutors';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        errorMessage = 'Unable to connect to server.';
      });
    }
  }

  Future<void> confirmSelection() async {
    if (selectedTutorId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.red,
          content: Text('Tap a tutor card to select the new tutor.'),
        ),
      );
      return;
    }

    setState(() => isSubmitting = true);

    try {
      final response = await ApiClient.put(
        '/api/TutorReplacement/select-tutor/${widget.replacementRequestId}',
        {'tutorId': selectedTutorId},
      );
      final data = await ApiClient.decodeJson(response);

      if (!mounted) return;
      setState(() => isSubmitting = false);

      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: _primary,
            content: Text(data is Map
                ? (data['message'] ?? 'Tutor selected.').toString()
                : 'Tutor selected.'),
          ),
        );
        Navigator.pop(context, true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade700,
            content: Text(data is Map
                ? (data['message'] ?? 'Could not select the tutor.').toString()
                : 'Could not select the tutor.'),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _darkPrimary,
        elevation: 0,
        centerTitle: true,
        title: const Text('Select New Tutor',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: _primary))
          : errorMessage.isNotEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(errorMessage, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: fetchRecommendations,
                          style: ElevatedButton.styleFrom(
                              backgroundColor: _primary,
                              foregroundColor: Colors.white),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : recommendations.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No other suitable tutors are available right now. '
                          'Admin has been informed and will review your request.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.black54, height: 1.5),
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        const Text(
                          'Tap a tutor card to choose your new tutor. '
                          'Your request keeps its place in the process.',
                          style: TextStyle(
                              fontSize: 12.5, color: Colors.black54),
                        ),
                        const SizedBox(height: 12),
                        ...recommendations.map((t) {
                          final int? tid = t is Map
                              ? (t['tutor_id'] as num?)?.toInt()
                              : null;
                          return GestureDetector(
                            onTap: tid == null
                                ? null
                                : () =>
                                    setState(() => selectedTutorId = tid),
                            child: RecommendedTutorCard(
                              tutor: t,
                              selected:
                                  selectedTutorId != null && selectedTutorId == tid,
                              onSelect: tid == null
                                  ? null
                                  : () =>
                                      setState(() => selectedTutorId = tid),
                            ),
                          );
                        }),
                        const SizedBox(height: 80),
                      ],
                    ),
      bottomNavigationBar: recommendations.isEmpty || isLoading
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.all(14),
                color: Colors.white,
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: isSubmitting ? null : confirmSelection,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.check_circle_outline, size: 19),
                    label: Text(isSubmitting
                        ? 'Sending...'
                        : 'Send Assignment Request To Selected Tutor'),
                  ),
                ),
              ),
            ),
    );
  }
}
