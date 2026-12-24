import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/StudentTutorReplacement.dart'
    show replacementStatusColor;

// ============================================================
// SMART TUTOR REPLACEMENT - TUTOR SCREENS
//
// TutorReplacementAssignmentsScreen
//  Tab 1 "Assignment Requests": replacement assignment requests
//     sent to this tutor -> accept / reject with reason
//     GET  /api/TutorReplacement/tutor/assignments
//     PUT  /api/TutorReplacement/tutor/respond/{id}
//  Tab 2 "Replacement History": requests where this tutor was the
//     previous tutor or the replacement tutor (transfer details).
//     GET  /api/TutorReplacement/tutor/replacement-info
// ============================================================

const Color _primary = Color(0xFF1E8E7E);
const Color _darkPrimary = Color(0xFF176B60);
const Color _bg = Color(0xFFF4F6F8);

class TutorReplacementAssignmentsScreen extends StatefulWidget {
  const TutorReplacementAssignmentsScreen({super.key});

  @override
  State<TutorReplacementAssignmentsScreen> createState() =>
      _TutorReplacementAssignmentsScreenState();
}

class _TutorReplacementAssignmentsScreenState
    extends State<TutorReplacementAssignmentsScreen> {
  bool isLoading = true;
  String errorMessage = '';

  List<dynamic> pendingAssignments = [];
  List<dynamic> assignmentHistory = [];
  List<dynamic> asPreviousTutor = [];
  List<dynamic> asReplacementTutor = [];

  @override
  void initState() {
    super.initState();
    fetchAll();
  }

  Future<void> fetchAll() async {
    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    try {
      final results = await Future.wait([
        ApiClient.get('/api/TutorReplacement/tutor/assignments'),
        ApiClient.get('/api/TutorReplacement/tutor/replacement-info'),
      ]);

      final assignmentsData = await ApiClient.decodeJson(results[0]);
      final infoData = await ApiClient.decodeJson(results[1]);

      if (!mounted) return;

      if (results[0].statusCode == 200 && assignmentsData is Map) {
        // backend sends pending_assignments/assignment_history; older
        // builds sent pending/history - accept both so the list loads.
        final dynamic pendingRaw =
            assignmentsData['pending_assignments'] ?? assignmentsData['pending'];
        final dynamic historyRaw =
            assignmentsData['assignment_history'] ?? assignmentsData['history'];

        pendingAssignments = pendingRaw is List ? pendingRaw : [];
        assignmentHistory = historyRaw is List ? historyRaw : [];
      }

      if (results[1].statusCode == 200 && infoData is Map) {
        asPreviousTutor = infoData['as_previous_tutor'] is List
            ? infoData['as_previous_tutor']
            : [];
        asReplacementTutor = infoData['as_replacement_tutor'] is List
            ? infoData['as_replacement_tutor']
            : [];
      }

      setState(() => isLoading = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        errorMessage = 'Unable to connect to server.';
      });
    }
  }

  Future<void> _respond(int id, bool accept) async {
    String? reason;

    if (!accept) {
      // The dialog owns and disposes its own TextEditingController
      // (disposing right after showDialog caused a red screen).
      reason = await showDialog<String>(
        context: context,
        builder: (dialogContext) => const _TutorRejectReasonDialog(),
      );
      if (reason == null) return;
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Accept Assignment'),
          content: const Text(
            'By accepting, the remaining classes of this student will be '
            'transferred to you. Completed classes and attendance history '
            'stay with the previous tutor. Continue?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _primary, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Accept'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      final response = await ApiClient.put(
        '/api/TutorReplacement/tutor/respond/$id',
        {'accept': accept, 'reason': reason},
      );
      final data = await ApiClient.decodeJson(response);
      if (!mounted) return;

      // On failure also show the backend's `detail` (the real database
      // error) so the cause is visible instead of a generic message.
      String text = 'Done';
      if (data is Map) {
        text = (data['message'] ?? 'Done').toString();
        final dynamic detail = data['detail'] ?? data['error'];
        if (response.statusCode != 200 && detail != null) {
          text = '$text\n$detail';
        }
      } else if (response.statusCode != 200) {
        text = 'Request failed (${response.statusCode}).';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor:
              response.statusCode == 200 ? _primary : Colors.red.shade700,
          duration: Duration(seconds: response.statusCode == 200 ? 4 : 10),
          content: Text(text),
        ),
      );
      fetchAll();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: _darkPrimary,
          elevation: 0,
          centerTitle: true,
          title: const Text('Tutor Replacements',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          bottom: const TabBar(
            labelColor: _darkPrimary,
            indicatorColor: _primary,
            tabs: [
              Tab(text: 'Assignment Requests'),
              Tab(text: 'Replacement History'),
            ],
          ),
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
                : TabBarView(
                    children: [
                      _assignmentsTab(),
                      _historyTab(),
                    ],
                  ),
      ),
    );
  }

  // ------------------------------------------------------------
  // TAB 1: pending assignment requests + responded history
  // ------------------------------------------------------------
  Widget _assignmentsTab() {
    if (pendingAssignments.isEmpty && assignmentHistory.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No replacement assignment requests.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54),
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: _primary,
      onRefresh: fetchAll,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (pendingAssignments.isNotEmpty) ...[
            const Text('PENDING - ACTION REQUIRED',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1,
                    color: _darkPrimary)),
            const SizedBox(height: 8),
            ...pendingAssignments.map((a) => _assignmentCard(a, pending: true)),
            const SizedBox(height: 16),
          ],
          if (assignmentHistory.isNotEmpty) ...[
            const Text('PREVIOUS ASSIGNMENT REQUESTS',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1,
                    color: Colors.black45)),
            const SizedBox(height: 8),
            ...assignmentHistory.map((a) => _assignmentCard(a, pending: false)),
          ],
        ],
      ),
    );
  }

  Widget _assignmentCard(dynamic a, {required bool pending}) {
    if (a is! Map) return const SizedBox.shrink();

    final String status = (a['status'] ?? '-').toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: pending ? _primary.withOpacity(0.5) : Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${a['student_name'] ?? 'Student'} — ${a['course_title'] ?? ''}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 14.5),
                ),
              ),
              if (!pending)
                Text(
                  a['tutor_response']?.toString() ?? status,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: replacementStatusColor(status)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          _row('Current tutor', '${a['current_tutor_name'] ?? '-'}'),
          _row('Reason', '${a['reason'] ?? '-'}'),
          if (a['remaining_classes'] != null)
            _row('Remaining classes', '${a['remaining_classes']}'),
          if (a['description'] != null &&
              a['description'].toString().isNotEmpty)
            _row('Student note', '${a['description']}'),
          if (pending) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () =>
                        _respond((a['replacement_request_id'] as num).toInt(), false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                      side: BorderSide(color: Colors.red.shade300),
                    ),
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () =>
                        _respond((a['replacement_request_id'] as num).toInt(), true),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: _primary,
                        foregroundColor: Colors.white),
                    child: const Text('Accept'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // TAB 2: replacement history (previous / replacement tutor)
  // ------------------------------------------------------------
  Widget _historyTab() {
    if (asPreviousTutor.isEmpty && asReplacementTutor.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No replacement history.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black54),
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: _primary,
      onRefresh: fetchAll,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (asPreviousTutor.isNotEmpty) ...[
            const Text('YOUR STUDENTS WHO REQUESTED REPLACEMENT',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1,
                    color: _darkPrimary)),
            const SizedBox(height: 8),
            ...asPreviousTutor.map((r) => _historyCard(r, previous: true)),
            const SizedBox(height: 16),
          ],
          if (asReplacementTutor.isNotEmpty) ...[
            const Text('STUDENTS TRANSFERRED TO YOU',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1,
                    color: _darkPrimary)),
            const SizedBox(height: 8),
            ...asReplacementTutor.map((r) => _historyCard(r, previous: false)),
          ],
        ],
      ),
    );
  }

  Widget _historyCard(dynamic r, {required bool previous}) {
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
                  '${r['student_name'] ?? 'Student'} — ${r['course_title'] ?? ''}',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 14.5),
                ),
              ),
              Text(status,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: replacementStatusColor(status))),
            ],
          ),
          const SizedBox(height: 6),
          _row('Reason', '${r['reason'] ?? '-'}'),
          if (previous && r['assigned_tutor_name'] != null)
            _row('Replacement tutor', '${r['assigned_tutor_name']}'),
          if (!previous)
            _row('Previous tutor', '${r['current_tutor_name'] ?? '-'}'),
          if (r['total_classes'] != null)
            _row('Total classes', '${r['total_classes']}'),
          if (r['completed_classes'] != null)
            _row('Completed classes', '${r['completed_classes']}'),
          if (r['transferred_classes'] != null &&
              (r['transferred_classes'] as num) > 0)
            _row('Transferred to new tutor', '${r['transferred_classes']}'),
          if (r['transfer_date'] != null)
            _row('Transfer date', '${r['transfer_date']}'),
          if (previous && status == 'Completed')
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Completed classes and attendance records remain in your history.',
                style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.black45,
                    fontStyle: FontStyle.italic),
              ),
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
// REJECT REASON DIALOG
// Owns its TextEditingController and disposes it in its own
// State.dispose() - never right after showDialog returns
// (that caused "A TextEditingController was used after being disposed").
// ============================================================

class _TutorRejectReasonDialog extends StatefulWidget {
  const _TutorRejectReasonDialog();

  @override
  State<_TutorRejectReasonDialog> createState() =>
      _TutorRejectReasonDialogState();
}

class _TutorRejectReasonDialogState extends State<_TutorRejectReasonDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reject Assignment'),
      content: TextField(
        controller: _controller,
        maxLines: 3,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Reason (optional)',
          border: OutlineInputBorder(),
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
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Reject'),
        ),
      ],
    );
  }
}
