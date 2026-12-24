import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/StudentTutorReplacement.dart'
    show RecommendedTutorCard, replacementStatusColor;

// ============================================================
// SMART TUTOR REPLACEMENT - ADMIN SCREENS
//
// 1) AdminTutorReplacementScreen -> all replacement requests
//    (status filter + list + history per student)
//    GET /api/TutorReplacement/admin/requests?status=
// 2) AdminReplacementDetailScreen -> review one request:
//    student/tutor details, reason, class history, remaining
//    classes, recommended tutors, approve/reject/under-review,
//    replacement tutor selection, financial adjustment review.
//    GET /api/TutorReplacement/admin/request/{id}
//    PUT /api/TutorReplacement/admin/review/{id}
//    PUT /api/TutorReplacement/admin/financial/{id}
//    GET /api/TutorReplacement/admin/history/{studentId}
// ============================================================

const Color _primary = Color(0xFF1E8E7E);
const Color _darkPrimary = Color(0xFF176B60);
const Color _bg = Color(0xFFF4F6F8);

class AdminTutorReplacementScreen extends StatefulWidget {
  const AdminTutorReplacementScreen({super.key});

  @override
  State<AdminTutorReplacementScreen> createState() =>
      _AdminTutorReplacementScreenState();
}

class _AdminTutorReplacementScreenState
    extends State<AdminTutorReplacementScreen> {
  bool isLoading = true;
  String errorMessage = '';
  List<dynamic> requests = [];
  String? statusFilter;

  static const List<String> statusOptions = [
    'Pending',
    'Under Review',
    'Approved',
    'Rejected',
    'Tutor Assignment Pending',
    'Completed',
    'Cancelled',
  ];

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
      String path = '/api/TutorReplacement/admin/requests';
      if (statusFilter != null) {
        path += '?status=${Uri.encodeQueryComponent(statusFilter!)}';
      }

      final response = await ApiClient.get(path);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _darkPrimary,
        elevation: 0,
        centerTitle: true,
        title: const Text('Tutor Replacement Requests',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      ),
      body: Column(
        children: [
          // STATUS FILTER CHIPS
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: const Text('All'),
                      selected: statusFilter == null,
                      selectedColor: const Color(0xFFE8F5F2),
                      onSelected: (_) {
                        setState(() => statusFilter = null);
                        fetchRequests();
                      },
                    ),
                  ),
                  ...statusOptions.map((s) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(s, style: const TextStyle(fontSize: 12)),
                          selected: statusFilter == s,
                          selectedColor: const Color(0xFFE8F5F2),
                          onSelected: (_) {
                            setState(() => statusFilter = s);
                            fetchRequests();
                          },
                        ),
                      )),
                ],
              ),
            ),
          ),

          Expanded(
            child: isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: _primary))
                : errorMessage.isNotEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(errorMessage, textAlign: TextAlign.center),
                        ),
                      )
                    : requests.isEmpty
                        ? const Center(
                            child: Text('No replacement requests found.',
                                style: TextStyle(color: Colors.black54)))
                        : RefreshIndicator(
                            color: _primary,
                            onRefresh: fetchRequests,
                            child: ListView.builder(
                              padding: const EdgeInsets.all(14),
                              itemCount: requests.length,
                              itemBuilder: (context, index) {
                                final dynamic r = requests[index];
                                if (r is! Map) return const SizedBox.shrink();

                                final String status =
                                    (r['status'] ?? 'Pending').toString();
                                final Color sc = replacementStatusColor(status);

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border:
                                        Border.all(color: Colors.grey.shade200),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${r['student_name'] ?? 'Student'} — ${r['course_title'] ?? ''}',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14.5),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 9, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: sc.withOpacity(0.1),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            child: Text(status,
                                                style: TextStyle(
                                                    color: sc,
                                                    fontSize: 10.5,
                                                    fontWeight:
                                                        FontWeight.bold)),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Current tutor: ${r['current_tutor_name'] ?? '-'}'
                                        '${r['assigned_tutor_name'] != null ? '  →  ${r['assigned_tutor_name']}' : ''}',
                                        style: const TextStyle(
                                            fontSize: 12.5,
                                            color: Colors.black54),
                                      ),
                                      Text(
                                        'Reason: ${r['reason'] ?? '-'}',
                                        style: const TextStyle(
                                            fontSize: 12.5,
                                            color: Colors.black54),
                                      ),
                                      if (r['financial_status'] ==
                                          'Pending Approval')
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 4),
                                          child: Text(
                                            'Fee adjustment awaiting review '
                                            '(${r['fee_difference'] ?? '-'})',
                                            style: TextStyle(
                                                fontSize: 12,
                                                color: Colors.deepOrange.shade700,
                                                fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                      const SizedBox(height: 6),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: TextButton.icon(
                                          onPressed: () async {
                                            await Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    AdminReplacementDetailScreen(
                                                  replacementRequestId:
                                                      (r['replacement_request_id']
                                                              as num)
                                                          .toInt(),
                                                ),
                                              ),
                                            );
                                            fetchRequests();
                                          },
                                          icon: const Icon(
                                              Icons.manage_search_rounded,
                                              size: 18,
                                              color: _primary),
                                          label: const Text('Review',
                                              style: TextStyle(color: _primary)),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// 2) ADMIN: REQUEST DETAIL + REVIEW ACTIONS
// ============================================================

class AdminReplacementDetailScreen extends StatefulWidget {
  final int replacementRequestId;

  const AdminReplacementDetailScreen({
    super.key,
    required this.replacementRequestId,
  });

  @override
  State<AdminReplacementDetailScreen> createState() =>
      _AdminReplacementDetailScreenState();
}

class _AdminReplacementDetailScreenState
    extends State<AdminReplacementDetailScreen> {
  bool isLoading = true;
  bool isBusy = false;
  String errorMessage = '';

  Map<String, dynamic>? request;
  Map<String, dynamic>? summary;
  List<dynamic> recommendations = [];
  List<dynamic> previousRequests = [];
  int? selectedTutorId;

  @override
  void initState() {
    super.initState();
    fetchDetail();
  }

  Future<void> fetchDetail() async {
    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    try {
      final response = await ApiClient.get(
          '/api/TutorReplacement/admin/request/${widget.replacementRequestId}');
      final data = await ApiClient.decodeJson(response);

      if (!mounted) return;

      if (response.statusCode == 200 && data is Map) {
        setState(() {
          request = data['request'] is Map
              ? Map<String, dynamic>.from(data['request'])
              : null;
          summary = data['assignment_summary'] is Map
              ? Map<String, dynamic>.from(data['assignment_summary'])
              : null;
          recommendations =
              data['recommendations'] is List ? data['recommendations'] : [];
          previousRequests =
              data['previous_requests'] is List ? data['previous_requests'] : [];
          if (request != null && request!['preferred_tutor_id'] != null) {
            selectedTutorId = (request!['preferred_tutor_id'] as num).toInt();
          }
          isLoading = false;
        });
      } else {
        setState(() {
          isLoading = false;
          errorMessage = data is Map
              ? (data['message'] ?? 'Failed to load details').toString()
              : 'Failed to load details';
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

  Future<void> _review(String decision, {String? remarks, int? tutorId}) async {
    setState(() => isBusy = true);
    try {
      final response = await ApiClient.put(
        '/api/TutorReplacement/admin/review/${widget.replacementRequestId}',
        {
          'decision': decision,
          'adminRemarks': remarks,
          'assignedTutorId': tutorId,
        },
      );
      final data = await ApiClient.decodeJson(response);
      if (!mounted) return;
      setState(() => isBusy = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor:
              response.statusCode == 200 ? _primary : Colors.red.shade700,
          content: Text(data is Map
              ? (data['message'] ?? 'Done').toString()
              : 'Done'),
        ),
      );
      fetchDetail();
    } catch (_) {
      if (!mounted) return;
      setState(() => isBusy = false);
    }
  }

  Future<void> _financialReview(bool approve) async {
    setState(() => isBusy = true);
    try {
      final response = await ApiClient.put(
        '/api/TutorReplacement/admin/financial/${widget.replacementRequestId}',
        {'approve': approve, 'remarks': null},
      );
      final data = await ApiClient.decodeJson(response);
      if (!mounted) return;
      setState(() => isBusy = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor:
              response.statusCode == 200 ? _primary : Colors.red.shade700,
          content: Text(data is Map
              ? (data['message'] ?? 'Done').toString()
              : 'Done'),
        ),
      );
      fetchDetail();
    } catch (_) {
      if (!mounted) return;
      setState(() => isBusy = false);
    }
  }

  Future<void> _showRejectDialog() async {
    // The dialog owns and disposes its own TextEditingController
    // (disposing right after showDialog caused a red screen).
    final String? reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => const _AdminRejectReasonDialog(),
    );

    if (reason != null && reason.trim().isNotEmpty) {
      await _review('Rejected', remarks: reason.trim());
    }
  }

  Future<void> _showApproveDialog() async {
    if (selectedTutorId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.red,
          content: Text(
              'Select a replacement tutor from the recommendations first.'),
        ),
      );
      return;
    }

    await _review('Approved', tutorId: selectedTutorId);
  }

  @override
  Widget build(BuildContext context) {
    final String status = (request?['status'] ?? '').toString();

    // The assigned tutor rejected -> request is Tutor Assignment Pending
    // with no assigned tutor. Admin can then approve again with another
    // tutor (the backend allows it, so the action bar must stay visible).
    final bool tutorRejected = request != null &&
        status == 'Tutor Assignment Pending' &&
        request!['assigned_tutor_id'] == null;

    final bool reviewable =
        status == 'Pending' || status == 'Under Review' || tutorRejected;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _darkPrimary,
        elevation: 0,
        centerTitle: true,
        title: Text('Request #${widget.replacementRequestId}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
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
              : request == null
                  ? const Center(child: Text('Request not found.'))
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _infoCard(status),
                          const SizedBox(height: 14),
                          _summaryCard(),
                          const SizedBox(height: 14),
                          if (request!['financial_status'] ==
                              'Pending Approval')
                            _financialCard(),
                          const SizedBox(height: 14),
                          _recommendationsCard(reviewable),
                          const SizedBox(height: 14),
                          if (previousRequests.isNotEmpty)
                            _previousRequestsCard(),
                          const SizedBox(height: 90),
                        ],
                      ),
                    ),
      bottomNavigationBar: reviewable && !isLoading
          ? SafeArea(
              child: Container(
                padding: const EdgeInsets.all(14),
                color: Colors.white,
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: isBusy ? null : _showRejectDialog,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade700,
                          side: BorderSide(color: Colors.red.shade300),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        child: const Text('Reject'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: isBusy
                            ? null
                            : () => _review('Under Review'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.blue.shade700,
                          side: BorderSide(color: Colors.blue.shade200),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        child: const Text('Under Review'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: isBusy ? null : _showApproveDialog,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        child: const Text('Approve'),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _infoCard(String status) {
    return Container(
      width: double.infinity,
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
              const Expanded(
                child: Text('Request Information',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
              Text(status,
                  style: TextStyle(
                      color: replacementStatusColor(status),
                      fontWeight: FontWeight.bold,
                      fontSize: 12)),
            ],
          ),
          const Divider(height: 20),
          _row('Student', '${request!['student_name'] ?? '-'}'),
          _row('Course', '${request!['course_title'] ?? '-'}'),
          _row('Current tutor', '${request!['current_tutor_name'] ?? '-'}'),
          _row('Reason', '${request!['reason'] ?? '-'}'),
          if ((request!['description'] ?? '').toString().isNotEmpty)
            _row('Student note', '${request!['description']}'),
          if (request!['preferred_tutor_name'] != null)
            _row('Preferred tutor', '${request!['preferred_tutor_name']}'),
          if (request!['assigned_tutor_name'] != null)
            _row('Assigned tutor', '${request!['assigned_tutor_name']}'),
          if (request!['tutor_response'] != null)
            _row('Tutor response',
                '${request!['tutor_response']}'
                '${request!['tutor_reject_reason'] != null ? ' — ${request!['tutor_reject_reason']}' : ''}'),
          if (status == 'Tutor Assignment Pending' &&
              request!['assigned_tutor_id'] == null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4E5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'The assigned tutor rejected this assignment. Select a tutor '
                'below and tap Approve to send a new assignment request.',
                style: TextStyle(
                    fontSize: 11.5, color: Color(0xFF92400E), height: 1.4),
              ),
            ),
          if (request!['admin_remarks'] != null)
            _row('Admin remarks', '${request!['admin_remarks']}'),
        ],
      ),
    );
  }

  Widget _summaryCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Class & Attendance Summary',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const Divider(height: 20),
          _row('Total classes', '${summary?['total_classes'] ?? '-'}'),
          _row('Conducted classes', '${summary?['completed_classes'] ?? '-'}'),
          _row('Remaining classes', '${summary?['remaining_classes'] ?? '-'}'),
          if (request!['transferred_classes'] != null &&
              (request!['transferred_classes'] as num) > 0)
            _row('Transferred classes', '${request!['transferred_classes']}'),
          if (request!['previous_hourly_rate'] != null)
            _row('Previous tutor fee',
                'Rs. ${request!['previous_hourly_rate']} / hr'),
          if (request!['new_hourly_rate'] != null)
            _row('New tutor fee', 'Rs. ${request!['new_hourly_rate']} / hr'),
          if (request!['fee_difference'] != null)
            _row('Fee difference',
                'Rs. ${request!['fee_difference']} (${request!['financial_status'] ?? '-'})'),
        ],
      ),
    );
  }

  Widget _financialCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF3D9B0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Financial Adjustment Awaiting Review',
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Color(0xFF92400E))),
          const SizedBox(height: 6),
          Text(
            'Fee difference for remaining classes: Rs. ${request!['fee_difference']}. '
            'Approving applies it through the existing fee record. '
            'Nothing is charged or refunded automatically.',
            style: const TextStyle(fontSize: 12, height: 1.4),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: isBusy ? null : () => _financialReview(false),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700),
                  child: const Text('Reject'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: isBusy ? null : () => _financialReview(true),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: _primary, foregroundColor: Colors.white),
                  child: const Text('Approve & Apply'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _recommendationsCard(bool reviewable) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Recommended Replacement Tutors',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 4),
          Text(
            reviewable
                ? 'Select the tutor who will receive the assignment request.'
                : 'Smart recommendations for this request.',
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 10),
          if (recommendations.isEmpty)
            const Text(
              'No suitable replacement tutor is currently available.',
              style: TextStyle(fontSize: 12.5, color: Colors.black54),
            )
          else
            ...recommendations.map((t) {
              final int? tid =
                  t is Map ? (t['tutor_id'] as num?)?.toInt() : null;
              return RecommendedTutorCard(
                tutor: t,
                selected: selectedTutorId != null && selectedTutorId == tid,
                onSelect: reviewable && tid != null
                    ? () => setState(() => selectedTutorId = tid)
                    : null,
              );
            }),
        ],
      ),
    );
  }

  Widget _previousRequestsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Previous Replacement Requests (this student)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          const Divider(height: 18),
          ...previousRequests.map((p) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '#${p['replacement_request_id']} • ${p['course_title'] ?? '-'} • '
                  '${p['reason'] ?? '-'} • ${p['status'] ?? '-'}',
                  style: const TextStyle(fontSize: 12, color: Colors.black54),
                ),
              )),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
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
}

// ============================================================
// ADMIN REJECT DIALOG (explanation required)
// Owns its TextEditingController and disposes it in its own
// State.dispose() - never right after showDialog returns.
// ============================================================

class _AdminRejectReasonDialog extends StatefulWidget {
  const _AdminRejectReasonDialog();

  @override
  State<_AdminRejectReasonDialog> createState() =>
      _AdminRejectReasonDialogState();
}

class _AdminRejectReasonDialogState extends State<_AdminRejectReasonDialog> {
  final TextEditingController _controller = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reject Request'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          maxLines: 3,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Explanation (required)',
            border: OutlineInputBorder(),
          ),
          validator: (v) => (v == null || v.trim().isEmpty)
              ? 'An explanation is required when rejecting.'
              : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white),
          onPressed: () {
            if (_formKey.currentState?.validate() != true) return;
            Navigator.pop(context, _controller.text.trim());
          },
          child: const Text('Reject'),
        ),
      ],
    );
  }
}
