import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/StudentTutorReplacement.dart'
    show replacementStatusColor;

// ============================================================
// SMART TUTOR REPLACEMENT - PARENT SCREEN
//
// ParentChildReplacementScreen(child) -> linked child's tutor
// replacement requests, status, current + replacement tutor,
// reason & approval, transferred remaining classes, new tutor,
// schedule and history.
//   GET /api/TutorReplacement/parent/child/{studentId}
// (backend verifies the parent-child link - only linked
//  children are visible)
// ============================================================

const Color _primary = Color(0xFF1E8E7E);
const Color _darkPrimary = Color(0xFF176B60);
const Color _bg = Color(0xFFF4F6F8);

class ParentChildReplacementScreen extends StatefulWidget {
  final Map<String, dynamic> child;

  const ParentChildReplacementScreen({super.key, required this.child});

  @override
  State<ParentChildReplacementScreen> createState() =>
      _ParentChildReplacementScreenState();
}

class _ParentChildReplacementScreenState
    extends State<ParentChildReplacementScreen> {
  bool isLoading = true;
  String errorMessage = '';
  List<dynamic> requests = [];

  int? _getStudentId() {
    for (final key in [
      'studentId',
      'student_id',
      'id',
      'Id',
      'StudentId',
      'StudentID',
    ]) {
      final value = widget.child[key];
      if (value is int) return value;
      if (value != null) {
        final parsed = int.tryParse(value.toString());
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  String get _childName {
    for (final key in ['fullName', 'FullName', 'name', 'Name']) {
      final value = widget.child[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }
    return 'Child';
  }

  @override
  void initState() {
    super.initState();
    fetchRequests();
  }

  Future<void> fetchRequests() async {
    final int? studentId = _getStudentId();

    if (studentId == null) {
      setState(() {
        isLoading = false;
        errorMessage = 'Student information not found.';
      });
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    try {
      final response =
          await ApiClient.get('/api/TutorReplacement/parent/child/$studentId');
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
        title: const Text('Tutor Replacement',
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
              : RefreshIndicator(
                  color: _primary,
                  onRefresh: fetchRequests,
                  child: ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      Text(
                        "$_childName's tutor replacement requests",
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: _darkPrimary),
                      ),
                      const SizedBox(height: 10),
                      if (requests.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: const Text(
                            'No tutor replacement requests for this child.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.black54),
                          ),
                        )
                      else
                        ...requests.map((r) => _requestCard(r)),
                    ],
                  ),
                ),
    );
  }

  Widget _requestCard(dynamic r) {
    if (r is! Map) return const SizedBox.shrink();

    final String status = (r['status'] ?? '-').toString();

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
                      fontWeight: FontWeight.bold, fontSize: 14.5),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: replacementStatusColor(status).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(status,
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: replacementStatusColor(status))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _row('Previous tutor', '${r['current_tutor_name'] ?? '-'}'),
          if (r['assigned_tutor_name'] != null)
            _row('New tutor', '${r['assigned_tutor_name']}'),
          if (r['preferred_tutor_name'] != null &&
              r['assigned_tutor_name'] == null)
            _row('Preferred tutor', '${r['preferred_tutor_name']}'),
          _row('Reason', '${r['reason'] ?? '-'}'),
          if (r['admin_remarks'] != null)
            _row('Admin decision', '${r['admin_remarks']}'),
          if (r['tutor_response'] != null)
            _row('New tutor response', '${r['tutor_response']}'),
          if (r['total_classes'] != null)
            _row('Total classes', '${r['total_classes']}'),
          if (r['completed_classes'] != null)
            _row('Completed classes', '${r['completed_classes']}'),
          if (r['transferred_classes'] != null &&
              (r['transferred_classes'] as num) > 0)
            _row('Remaining classes transferred', '${r['transferred_classes']}'),
          if (r['transfer_date'] != null)
            _row('Transfer date', '${r['transfer_date']}'),
          if (r['financial_status'] != null && r['financial_status'] != 'None')
            _row(
              'Fee adjustment',
              '${r['financial_status']}'
              '${r['fee_difference'] != null ? ' (Rs. ${r['fee_difference']})' : ''}',
            ),
          const SizedBox(height: 4),
          if (status == 'Completed')
            const Text(
              'Previous completed classes and attendance remain in the '
              'original records. The new tutor continues with the remaining classes.',
              style: TextStyle(
                  fontSize: 11.5,
                  color: Colors.black45,
                  fontStyle: FontStyle.italic,
                  height: 1.4),
            ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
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
