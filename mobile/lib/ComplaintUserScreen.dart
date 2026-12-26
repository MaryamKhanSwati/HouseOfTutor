
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';

class ComplaintUserScreen extends StatefulWidget {
  const ComplaintUserScreen({super.key, this.isParent = false});

  /// Parents write a subject and details to the admin instead of naming a person.
  final bool isParent;

  @override
  State<ComplaintUserScreen> createState() =>
      _ComplaintUserScreenState();
}

class _ComplaintUserScreenState extends State<ComplaintUserScreen>
    with SingleTickerProviderStateMixin {
  static const Color primary = Color(0xFF1E8E7E);
  static const Color background = Color(0xFFF4F4F4);

  late TabController _tabController;

  bool loading = true;
  bool submitting = false;

  List<dynamic> complaints = [];
  List<dynamic> eligiblePeople = [];

  int? selectedUserId;
  int? selectedRequestId;

  String selectedReason = 'Misbehavior / Misconduct';

  final TextEditingController otherReasonController =
      TextEditingController();

  final TextEditingController descriptionController =
      TextEditingController();

  final List<String> reasons = [
    'Misbehavior / Misconduct',
    'Unprofessional Behavior',
    'Payment Issues',
    'Attendance Issues',
    'Harassment / Inappropriate Behavior',
    'Violation of Terms and Conditions',
    'Communication Issues',
    'Other',
  ];

  @override
  void initState() {
    super.initState();

    _tabController = TabController(length: 2, vsync: this);
    loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    otherReasonController.dispose();
    descriptionController.dispose();
    super.dispose();
  }

  Map<String, dynamic> decodeResponse(dynamic response) {
    if (response is Map<String, dynamic>) return response;
    if (response is Map) return Map<String, dynamic>.from(response);

    if (response is String) {
      return Map<String, dynamic>.from(jsonDecode(response));
    }

    return {};
  }

  void showMessage(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Colors.red : primary,
      ),
    );
  }

  Future<void> loadData() async {
    if (mounted) setState(() => loading = true);

    try {
      await Future.wait([
        if (!widget.isParent) loadEligiblePeople(),
        loadMyComplaints(),
      ]);
    } catch (e) {
      showMessage('Unable to load complaints: $e', error: true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> loadEligiblePeople() async {
    final response =
        await ApiClient.get('/api/Complaint/eligible-people');

    final body = decodeResponse(response.body);

    if (response.statusCode == 200 && body['success'] == true) {
      eligiblePeople = List<dynamic>.from(body['data'] ?? []);
    } else {
      throw Exception(body['message'] ?? 'Unable to load eligible users');
    }
  }

  Future<void> loadMyComplaints() async {
    final response =
        await ApiClient.get('/api/Complaint/my');

    final body = decodeResponse(response.body);

    if (response.statusCode == 200 && body['success'] == true) {
      complaints = List<dynamic>.from(body['data'] ?? []);
    } else {
      throw Exception(body['message'] ?? 'Unable to load complaints');
    }
  }

  Future<void> submitComplaint() async {
    final isParent = widget.isParent;
    if (isParent && otherReasonController.text.trim().isEmpty) {
      showMessage('Please enter a subject.', error: true);
      return;
    }

    if (!isParent && selectedUserId == null) {
      showMessage('Please select a Tutor/Student.', error: true);
      return;
    }

    if (!isParent &&
        selectedReason == 'Other' &&
        otherReasonController.text.trim().isEmpty) {
      showMessage('Please specify the complaint reason.', error: true);
      return;
    }

    if (descriptionController.text.trim().length < 10) {
      showMessage(
        'Description must contain at least 10 characters.',
        error: true,
      );
      return;
    }

    setState(() => submitting = true);

    try {
      final Map<String, dynamic> requestBody = isParent
          ? {
              'subject': otherReasonController.text.trim(),
              'details': descriptionController.text.trim(),
            }
          : {
              'accused_user_id': selectedUserId,
              'related_request_id': selectedRequestId,
              'complaint_reason': selectedReason,
              'other_reason': selectedReason == 'Other'
                  ? otherReasonController.text.trim()
                  : null,
              'complaint_description': descriptionController.text.trim(),
            };

      final response = await ApiClient.post(
        isParent ? '/api/Complaint/parent' : '/api/Complaint',
        requestBody,
      );

      final body = decodeResponse(response.body);

      if (response.statusCode == 200 ||
          response.statusCode == 201) {
        if (body['success'] == true) {
          descriptionController.clear();
          otherReasonController.clear();

          setState(() {
            selectedUserId = null;
            selectedRequestId = null;
            selectedReason = reasons.first;
          });

          await loadMyComplaints();

          if (!mounted) return;

          _tabController.animateTo(1);

          showMessage(
            body['message'] ?? 'Complaint submitted successfully.',
          );
        } else {
          showMessage(
            body['message'] ?? 'Complaint submission failed.',
            error: true,
          );
        }
      } else {
        showMessage(
          body['message'] ?? 'Failed to submit complaint.',
          error: true,
        );
      }
    } catch (e) {
      showMessage('Error submitting complaint: $e', error: true);
    } finally {
      if (mounted) setState(() => submitting = false);
    }
  }

  String formatDate(dynamic value) {
    if (value == null) return 'N/A';

    try {
      final date = DateTime.parse(value.toString()).toLocal();
      return '${date.day}/${date.month}/${date.year}';
    } catch (_) {
      return value.toString();
    }
  }

  Color statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'resolved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      case 'underreview':
        return Colors.orange;
      default:
        return Colors.blue;
    }
  }

  Widget statusBadge(String status) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: statusColor(status).withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status == 'UnderReview' ? 'Under Review' : status,
        style: TextStyle(
          color: statusColor(status),
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 16),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: Color(0xFF333333),
        ),
      ),
    );
  }

  InputDecoration inputDecoration(String label, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: primary, width: 1.5),
      ),
    );
  }

  Widget buildSubmitForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: primary.withOpacity(0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              children: [
                Icon(Icons.report_problem_outlined,
                    color: primary, size: 30),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Submit a Complaint',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: primary,
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (widget.isParent) ...[
            sectionTitle('Subject'),
            TextField(
              controller: otherReasonController,
              maxLength: 200,
              decoration: inputDecoration(
                'Subject',
                hint: 'What is your complaint about?',
              ),
            ),
          ] else ...[
          sectionTitle('Select Tutor / Student'),

          DropdownButtonFormField<int>(
            value: selectedUserId,
            isExpanded: true,
            decoration: inputDecoration('Select Person'),
            items: eligiblePeople.map<DropdownMenuItem<int>>((person) {
              final id = person['user_id'] as int;
              final name = person['full_name'] ?? 'Unknown';
              final role = person['role'] ?? '';

              return DropdownMenuItem<int>(
                value: id,
                child: Text('$name ($role)'),
              );
            }).toList(),
            onChanged: (value) {
              setState(() {
                selectedUserId = value;
                selectedRequestId = null;
              });
            },
          ),

          if (selectedUserId != null) ...[
            sectionTitle('Related Class / Course'),

            Builder(
              builder: (context) {
                final person = eligiblePeople.firstWhere(
                  (p) => p['user_id'] == selectedUserId,
                );

                final requests =
                    List<dynamic>.from(person['requests'] ?? []);

                return DropdownButtonFormField<int?>(
                  value: selectedRequestId,
                  isExpanded: true,
                  decoration: inputDecoration(
                    'Select Related Class (Optional)',
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('General Complaint / No Specific Class'),
                    ),
                    ...requests.map((request) {
                      final id = request['request_id'] as int;
                      final course =
                          request['course_name'] ?? 'Course';

                      final date = formatDate(request['class_date']);

                      return DropdownMenuItem<int?>(
                        value: id,
                        child: Text(
                          '$course - $date',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }),
                  ],
                  onChanged: (value) {
                    setState(() => selectedRequestId = value);
                  },
                );
              },
            ),
          ],

          sectionTitle('Complaint Reason'),

          DropdownButtonFormField<String>(
            value: selectedReason,
            isExpanded: true,
            decoration: inputDecoration('Select Reason'),
            items: reasons.map((reason) {
              return DropdownMenuItem(
                value: reason,
                child: Text(reason),
              );
            }).toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() {
                  selectedReason = value;
                  if (value != 'Other') {
                    otherReasonController.clear();
                  }
                });
              }
            },
          ),

          if (selectedReason == 'Other') ...[
            sectionTitle('Specify Other Reason'),
            TextField(
              controller: otherReasonController,
              maxLength: 200,
              decoration: inputDecoration(
                'Other Reason',
                hint: 'Enter your complaint reason',
              ),
            ),
          ],
          ],

          sectionTitle('Complaint Description'),

          TextField(
            controller: descriptionController,
            maxLines: 5,
            maxLength: 4000,
            decoration: inputDecoration(
              'Description',
              hint: 'Explain your complaint in detail...',
            ),
          ),

          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: submitting ? null : submitComplaint,
              icon: submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send),
              label: Text(
                submitting ? 'Submitting...' : 'Submit Complaint',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),

          const SizedBox(height: 25),
        ],
      ),
    );
  }

  Widget buildComplaintList() {
    if (complaints.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_outlined, size: 65, color: Colors.grey),
            SizedBox(height: 12),
            Text(
              'No complaints submitted yet.',
              style: TextStyle(color: Colors.grey, fontSize: 15),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: primary,
      onRefresh: loadData,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: complaints.length,
        itemBuilder: (context, index) {
          final complaint = complaints[index];

          final status = complaint['status'] ?? 'Pending';

          return Card(
            elevation: 2,
            margin: const EdgeInsets.only(bottom: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => UserComplaintDetailsScreen(
                      complaintId: complaint['complaint_id'],
                    ),
                  ),
                ).then((_) => loadMyComplaints());
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Complaint #${complaint['complaint_id']}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        statusBadge(status),
                      ],
                    ),

                    const SizedBox(height: 14),

                    Text(
                      complaint['accused_user_id'] == null
                          ? 'Sent to the admin'
                          : 'Against: ${complaint['accused_name'] ?? 'N/A'}',
                      style: const TextStyle(fontSize: 14),
                    ),

                    const SizedBox(height: 7),

                    Text(
                      complaint['accused_user_id'] == null
                          ? 'Subject: ${complaint['other_reason'] ?? 'N/A'}'
                          : 'Reason: ${complaint['complaint_reason'] ?? 'N/A'}',
                    ),

                    const SizedBox(height: 7),

                    Text(
                      'Date: ${formatDate(complaint['created_at'])}',
                      style: const TextStyle(color: Colors.grey),
                    ),

                    const SizedBox(height: 12),

                    const Divider(),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: const [
                        Text(
                          'View Details',
                          style: TextStyle(
                            color: primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_ios,
                          color: primary,
                          size: 16,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: const Text(
          'Complaint Management',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: primary,
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: const [
            Tab(
              icon: Icon(Icons.add_circle_outline),
              text: 'Submit Complaint',
            ),
            Tab(
              icon: Icon(Icons.history),
              text: 'My Complaints',
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: loadData,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: primary))
          : TabBarView(
              controller: _tabController,
              children: [
                buildSubmitForm(),
                buildComplaintList(),
              ],
            ),
    );
  }
}

// ============================================================
// USER COMPLAINT DETAILS
// ============================================================

class UserComplaintDetailsScreen extends StatefulWidget {
  final int complaintId;

  const UserComplaintDetailsScreen({
    super.key,
    required this.complaintId,
  });

  @override
  State<UserComplaintDetailsScreen> createState() =>
      _UserComplaintDetailsScreenState();
}

class _UserComplaintDetailsScreenState
    extends State<UserComplaintDetailsScreen> {
  static const Color primary = Color(0xFF1E8E7E);

  bool loading = true;

  Map<String, dynamic> complaint = {};
  List<dynamic> history = [];

  @override
  void initState() {
    super.initState();
    loadDetails();
  }

  Map<String, dynamic> decodeResponse(dynamic response) {
    if (response is Map) return Map<String, dynamic>.from(response);
    return Map<String, dynamic>.from(jsonDecode(response.toString()));
  }

  Future<void> loadDetails() async {
    try {
      final response = await ApiClient.get(
        '/api/Complaint/my/${widget.complaintId}',
      );

      final body = decodeResponse(response.body);

      if (response.statusCode == 200 && body['success'] == true) {
        complaint = Map<String, dynamic>.from(body['complaint'] ?? {});
        history = List<dynamic>.from(body['history'] ?? []);
      } else {
        throw Exception(body['message'] ?? 'Unable to load details');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String formatDate(dynamic value) {
    if (value == null) return 'N/A';

    try {
      return DateTime.parse(value.toString())
          .toLocal()
          .toString()
          .substring(0, 16);
    } catch (_) {
      return value.toString();
    }
  }

  Color getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'resolved':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      case 'underreview':
        return Colors.orange;
      default:
        return Colors.blue;
    }
  }

  Widget infoTile(String title, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.grey,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F4F4),
      appBar: AppBar(
        title: const Text(
          'Complaint Details',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: primary,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: primary))
          : complaint.isEmpty
              ? const Center(child: Text('Complaint not found'))
              : RefreshIndicator(
                  onRefresh: loadDetails,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Complaint #${complaint['complaint_id']}',
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Chip(
                                label: Text(
                                  complaint['status'] ?? 'Pending',
                                  style: TextStyle(
                                    color: getStatusColor(
                                      complaint['status'] ?? 'Pending',
                                    ),
                                  ),
                                ),
                                backgroundColor: getStatusColor(
                                  complaint['status'] ?? 'Pending',
                                ).withOpacity(0.12),
                              ),
                              const Divider(height: 25),
                              if (complaint['accused_user_id'] != null) ...[
                                infoTile(
                                  'Against',
                                  '${complaint['accused_name'] ?? 'N/A'} (${complaint['accused_role'] ?? ''})',
                                ),
                                infoTile(
                                  'Complaint Reason',
                                  complaint['complaint_reason'] ?? 'N/A',
                                ),
                              ],
                              if (complaint['other_reason'] != null)
                                infoTile(
                                  complaint['accused_user_id'] == null
                                      ? 'Subject'
                                      : 'Other Reason',
                                  complaint['other_reason'],
                                ),
                              infoTile(
                                'Description',
                                complaint['complaint_description'] ?? 'N/A',
                              ),
                              infoTile(
                                'Related Course',
                                complaint['course_name'] ?? 'General Complaint',
                              ),
                              infoTile(
                                'Submitted On',
                                formatDate(complaint['created_at']),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 15),

                      Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Admin Response',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 17,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                complaint['admin_response'] ??
                                    'Admin has not responded yet.',
                                style: const TextStyle(fontSize: 14),
                              ),
                              if (complaint['reviewed_by_name'] != null) ...[
                                const SizedBox(height: 12),
                                Text(
                                  'Reviewed by: ${complaint['reviewed_by_name']}',
                                  style: const TextStyle(color: Colors.grey),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 15),

                      Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Complaint History',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 17,
                                ),
                              ),
                              const SizedBox(height: 16),

                              if (history.isEmpty)
                                const Text('No history available.'),

                              ...history.map((item) {
                                final status =
                                    item['new_status'] ?? 'Pending';

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 18),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.circle,
                                        size: 12,
                                        color: getStatusColor(status),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              status,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              '${item['changed_by_name'] ?? 'User'} (${item['changed_by_role'] ?? ''})',
                                              style: const TextStyle(
                                                color: Colors.grey,
                                              ),
                                            ),
                                            Text(
                                              formatDate(item['created_at']),
                                              style: const TextStyle(
                                                color: Colors.grey,
                                                fontSize: 12,
                                              ),
                                            ),
                                            if (item['admin_response'] != null)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 6,
                                                ),
                                                child: Text(
                                                  item['admin_response'],
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
