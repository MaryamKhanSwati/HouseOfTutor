
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';

class AdminComplaintManagement extends StatefulWidget {
  const AdminComplaintManagement({super.key});

  @override
  State<AdminComplaintManagement> createState() =>
      _AdminComplaintManagementState();
}

class _AdminComplaintManagementState
    extends State<AdminComplaintManagement> {
  static const Color primary = Color(0xFF1E8E7E);

  bool loading = true;

  String selectedFilter = 'All';

  List<dynamic> complaints = [];

  final List<String> filters = [
    'All',
    'Pending',
    'UnderReview',
    'Resolved',
    'Rejected',
  ];

  @override
  void initState() {
    super.initState();
    loadComplaints();
  }

  Map<String, dynamic> decodeResponse(dynamic response) {
    if (response is Map) return Map<String, dynamic>.from(response);

    return Map<String, dynamic>.from(
      jsonDecode(response.toString()),
    );
  }

  Future<void> loadComplaints() async {
    if (mounted) setState(() => loading = true);

    try {
      String endpoint = '/api/Complaint/admin';

      if (selectedFilter != 'All') {
        endpoint += '?status=${Uri.encodeQueryComponent(selectedFilter)}';
      }

      final response = await ApiClient.get(endpoint);

      final body = decodeResponse(response.body);

      if (response.statusCode == 200 && body['success'] == true) {
        complaints = List<dynamic>.from(body['data'] ?? []);
      } else {
        throw Exception(
          body['message'] ?? 'Unable to load complaints',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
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

  String formatDate(dynamic value) {
    if (value == null) return 'N/A';

    try {
      final date = DateTime.parse(value.toString()).toLocal();

      return '${date.day}/${date.month}/${date.year}';
    } catch (_) {
      return value.toString();
    }
  }

  Widget statusBadge(String status) {
    final color = statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status == 'UnderReview' ? 'Under Review' : status,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget buildStatistics() {
    final pending = complaints.where(
      (c) => c['status'] == 'Pending',
    ).length;

    final reviewing = complaints.where(
      (c) => c['status'] == 'UnderReview',
    ).length;

    final resolved = complaints.where(
      (c) => c['status'] == 'Resolved',
    ).length;

    return Row(
      children: [
        Expanded(
          child: statCard(
            'Total',
            complaints.length.toString(),
            Colors.blue,
            Icons.report,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: statCard(
            'Pending',
            pending.toString(),
            Colors.orange,
            Icons.pending_actions,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: statCard(
            'Review',
            reviewing.toString(),
            Colors.deepOrange,
            Icons.rate_review,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: statCard(
            'Resolved',
            resolved.toString(),
            Colors.green,
            Icons.check_circle,
          ),
        ),
      ],
    );
  }

  Widget statCard(
    String title,
    String value,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        vertical: 13,
        horizontal: 6,
      ),
      decoration: BoxDecoration(
        color: color.withOpacity(0.09),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 7),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            title,
            style: const TextStyle(fontSize: 11),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget buildComplaintCard(dynamic complaint) {
    final status = complaint['status'] ?? 'Pending';

    final complainantRole =
        complaint['complainant_role'] ?? 'User';

    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 13),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final updated = await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => AdminComplaintDetailsScreen(
                complaintId: complaint['complaint_id'],
              ),
            ),
          );

          if (updated == true) {
            loadComplaints();
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(15),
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

              const Divider(height: 22),

              Row(
                children: [
                  const Icon(
                    Icons.person_outline,
                    size: 20,
                    color: Colors.grey,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'By: ${complaint['complainant_name'] ?? 'N/A'}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      complainantRole,
                      style: const TextStyle(
                        color: primary,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              Text(
                complaint['accused_user_id'] == null
                    ? 'From a parent: ${complaint['other_reason'] ?? ''}'
                    : 'Against: ${complaint['accused_name'] ?? 'N/A'} (${complaint['accused_role'] ?? ''})',
              ),

              const SizedBox(height: 8),

              Text(
                'Reason: ${complaint['complaint_reason'] ?? 'N/A'}',
              ),

              const SizedBox(height: 8),

              Text(
                'Course: ${complaint['course_name'] ?? 'General Complaint'}',
              ),

              const SizedBox(height: 8),

              Text(
                'Submitted: ${formatDate(complaint['created_at'])}',
                style: const TextStyle(
                  color: Colors.grey,
                  fontSize: 12,
                ),
              ),

              const SizedBox(height: 12),

              const Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'Review Complaint',
                    style: TextStyle(
                      color: primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(width: 7),
                  Icon(
                    Icons.arrow_forward_ios,
                    color: primary,
                    size: 15,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F4F4),
      appBar: AppBar(
        backgroundColor: primary,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Complaint Management',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            onPressed: loadComplaints,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: buildStatistics(),
          ),

          SizedBox(
            height: 48,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: filters.length,
              itemBuilder: (context, index) {
                final filter = filters[index];

                final selected = selectedFilter == filter;

                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      filter == 'UnderReview'
                          ? 'Under Review'
                          : filter,
                    ),
                    selected: selected,
                    selectedColor: primary,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.w600,
                    ),
                    onSelected: (_) {
                      setState(() => selectedFilter = filter);
                      loadComplaints();
                    },
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 10),

          Expanded(
            child: loading
                ? const Center(
                    child: CircularProgressIndicator(color: primary),
                  )
                : complaints.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.inbox_outlined,
                              color: Colors.grey,
                              size: 65,
                            ),
                            SizedBox(height: 12),
                            Text(
                              'No complaints found.',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        color: primary,
                        onRefresh: loadComplaints,
                        child: ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: complaints.length,
                          itemBuilder: (context, index) {
                            return buildComplaintCard(complaints[index]);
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
// ADMIN COMPLAINT DETAILS AND REVIEW
// ============================================================

class AdminComplaintDetailsScreen extends StatefulWidget {
  final int complaintId;

  const AdminComplaintDetailsScreen({
    super.key,
    required this.complaintId,
  });

  @override
  State<AdminComplaintDetailsScreen> createState() =>
      _AdminComplaintDetailsScreenState();
}

class _AdminComplaintDetailsScreenState
    extends State<AdminComplaintDetailsScreen> {
  static const Color primary = Color(0xFF1E8E7E);

  bool loading = true;
  bool saving = false;

  Map<String, dynamic> complaint = {};
  List<dynamic> history = [];

  String selectedStatus = 'Pending';

  final TextEditingController responseController =
      TextEditingController();

  final List<String> statuses = [
    'Pending',
    'UnderReview',
    'Resolved',
    'Rejected',
  ];

  @override
  void initState() {
    super.initState();
    loadDetails();
  }

  @override
  void dispose() {
    responseController.dispose();
    super.dispose();
  }

  Map<String, dynamic> decodeResponse(dynamic response) {
    if (response is Map) return Map<String, dynamic>.from(response);

    return Map<String, dynamic>.from(
      jsonDecode(response.toString()),
    );
  }

  Future<void> loadDetails() async {
    try {
      final response = await ApiClient.get(
        '/api/Complaint/admin/${widget.complaintId}',
      );

      final body = decodeResponse(response.body);

      if (response.statusCode == 200 && body['success'] == true) {
        complaint = Map<String, dynamic>.from(body['complaint'] ?? {});

        history = List<dynamic>.from(body['history'] ?? []);

        selectedStatus = complaint['status'] ?? 'Pending';

        responseController.text =
            complaint['admin_response'] ?? '';
      } else {
        throw Exception(
          body['message'] ?? 'Unable to load complaint',
        );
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

  Future<void> reviewComplaint() async {
    if (responseController.text.trim().length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter an Admin response.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => saving = true);

    try {
      final response = await ApiClient.put(
        '/api/Complaint/admin/${widget.complaintId}/review',
        {
          'status': selectedStatus,
          'admin_response': responseController.text.trim(),
        },
      );

      final body = decodeResponse(response.body);

      if (response.statusCode == 200 && body['success'] == true) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              body['message'] ?? 'Complaint review saved.',
            ),
            backgroundColor: primary,
          ),
        );

        await loadDetails();

        if (!mounted) return;

        // Tell the previous screen to refresh its complaint list.
        Navigator.pop(context, true);
      } else {
        throw Exception(
          body['message'] ?? 'Unable to save complaint review',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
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

  Widget detailItem(String title, dynamic value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value?.toString() ?? 'N/A',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget buildComplaintInformation() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Complaint Information',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            const Divider(height: 25),

            detailItem(
              'Complaint ID',
              complaint['complaint_id'],
            ),

            detailItem(
              'Complainant',
              '${complaint['complainant_name'] ?? 'N/A'} (${complaint['complainant_role'] ?? ''})',
            ),

            detailItem(
              'Complainant Email',
              complaint['complainant_email'],
            ),

            // A parent's complaint is not against one person.
            if (complaint['accused_user_id'] != null) ...[
              detailItem(
                'Accused Person',
                '${complaint['accused_name'] ?? 'N/A'} (${complaint['accused_role'] ?? ''})',
              ),
              detailItem('Accused Email', complaint['accused_email']),
              detailItem('Accused Phone', complaint['accused_phone']),
            ],

            detailItem(
              'Complaint Reason',
              complaint['complaint_reason'],
            ),

            if (complaint['other_reason'] != null)
              detailItem(
                'Other Reason',
                complaint['other_reason'],
              ),

            detailItem(
              'Description',
              complaint['complaint_description'],
            ),

            detailItem(
              'Related Course',
              complaint['course_name'] ?? 'General Complaint',
            ),

            detailItem(
              'Related Class Date',
              complaint['class_date'] == null
                  ? 'N/A'
                  : formatDate(complaint['class_date']),
            ),

            detailItem(
              'Class Status',
              complaint['request_status'],
            ),

            detailItem(
              'Submitted On',
              formatDate(complaint['created_at']),
            ),

            detailItem(
              'Last Updated',
              formatDate(complaint['updated_at']),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildReviewSection() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Admin Review',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 18),

            const Text(
              'Update Complaint Status',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),

            const SizedBox(height: 9),

            DropdownButtonFormField<String>(
              value: selectedStatus,
              isExpanded: true,
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
              ),
              items: statuses.map((status) {
                return DropdownMenuItem<String>(
                  value: status,
                  child: Text(
                    status == 'UnderReview' ? 'Under Review' : status,
                  ),
                );
              }).toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => selectedStatus = value);
                }
              },
            ),

            const SizedBox(height: 18),

            const Text(
              'Admin Response',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),

            const SizedBox(height: 9),

            TextField(
              controller: responseController,
              maxLines: 5,
              maxLength: 4000,
              decoration: InputDecoration(
                hintText: 'Write your review and response...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),

            const SizedBox(height: 12),

            SizedBox(
              height: 50,
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: saving ? null : reviewComplaint,
                icon: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.save),
                label: Text(
                  saving ? 'Saving...' : 'Save Admin Review',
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
          ],
        ),
      ),
    );
  }

  Widget buildHistory() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(17),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Complaint History',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 18),

            if (history.isEmpty)
              const Text('No complaint history available.'),

            ...history.map((item) {
              final status = item['new_status'] ?? 'Pending';

              return Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.circle,
                      size: 13,
                      color: statusColor(status),
                    ),

                    const SizedBox(width: 12),

                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            status == 'UnderReview'
                                ? 'Under Review'
                                : status,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),

                          const SizedBox(height: 5),

                          Text(
                            'By: ${item['changed_by_name'] ?? 'Unknown'} (${item['changed_by_role'] ?? ''})',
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

                          if (item['admin_response'] != null) ...[
                            const SizedBox(height: 7),
                            Text(
                              'Response: ${item['admin_response']}',
                            ),
                          ],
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F4F4),
      appBar: AppBar(
        backgroundColor: primary,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Complaint Details',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          IconButton(
            onPressed: loadDetails,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: loading
          ? const Center(
              child: CircularProgressIndicator(color: primary),
            )
          : complaint.isEmpty
              ? const Center(
                  child: Text('Complaint not found'),
                )
              : RefreshIndicator(
                  onRefresh: loadDetails,
                  child: ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      buildComplaintInformation(),
                      const SizedBox(height: 15),
                      buildReviewSection(),
                      const SizedBox(height: 15),
                      buildHistory(),
                      const SizedBox(height: 25),
                    ],
                  ),
                ),
    );
  }
}
