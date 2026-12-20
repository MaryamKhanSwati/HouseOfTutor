import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/StudentHome.dart';
import 'package:house_of_tutor/TutorDashboard.dart';
import 'package:house_of_tutor/services/api_client.dart';

class ClassCancellationRequestsScreen extends StatefulWidget {
  const ClassCancellationRequestsScreen({super.key, required this.isTutor});
  final bool isTutor;

  @override
  State<ClassCancellationRequestsScreen> createState() => _ClassCancellationRequestsScreenState();
}

class _ClassCancellationRequestsScreenState extends State<ClassCancellationRequestsScreen> {
  static const _teal = Color(0xff009688);
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  String _filter = 'All';

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ============================================================
  // BACK
  //
  // If there is a previous screen -> go back to it.
  // If not (screen was opened with pushReplacement) -> go to the
  // home screen of the current role so the user is never stuck.
  // ============================================================
  void _goBack() {
    final navigator = Navigator.of(context);

    if (navigator.canPop()) {
      navigator.pop();
      return;
    }

    navigator.pushReplacement(
      MaterialPageRoute(
        builder: (_) => widget.isTutor ? const TutorDashboard() : const StudentHome(),
      ),
    );
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final response = await ApiClient.get('/api/ClassCancellation/${widget.isTutor ? 'tutor' : 'student'}');
      final body = jsonDecode(response.body);
      if (response.statusCode != 200) {
        throw Exception(body is Map ? body['message'] ?? 'Unable to load cancellation requests.' : 'Unable to load cancellation requests.');
      }
      final rows = (body as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      if (!mounted) return;
      setState(() { _items = rows; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString().replaceFirst('Exception: ', ''); _loading = false; });
    }
  }

  // FIX: the controller now lives inside _DecisionDialog and is disposed
  // by the dialog itself. Disposing it right after showDialog() returned
  // caused the red screen.
  Future<void> _decide(Map<String, dynamic> item, bool approve) async {
    final responseText = await showDialog<String>(
      context: context,
      builder: (_) => _DecisionDialog(approve: approve),
    );

    if (responseText == null || !mounted) return;

    try {
      final result = await ApiClient.put('/api/ClassCancellation/${item['cancellationId']}/decision', {'decision': approve ? 'Approved' : 'Rejected', 'response': responseText.trim().isEmpty ? null : responseText.trim()});
      final body = jsonDecode(result.body);
      if (result.statusCode != 200) throw Exception(body is Map ? body['message'] ?? 'Decision failed.' : 'Decision failed.');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(body is Map ? (body['message']?.toString() ?? 'Decision saved.') : 'Decision saved.')));
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  String _date(dynamic value) {
    if (value == null) return 'Date not set';
    final text = value.toString();
    return text.length >= 10 ? text.substring(0, 10) : text;
  }

  Color _statusColor(String value) => switch (value.toLowerCase()) {
    'approved' => Colors.green,
    'rejected' => Colors.red,
    _ => Colors.orange,
  };

  @override
  Widget build(BuildContext context) {
    final statuses = ['All', 'Pending', 'Approved', 'Rejected'];
    final visible = _items.where((e) => _filter == 'All' || (e['status']?.toString().toLowerCase() == _filter.toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isTutor ? 'Cancellation Requests' : 'My Cancellation Requests'),
        backgroundColor: _teal,
        foregroundColor: Colors.white,
        // BACK ARROW
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: _goBack,
        ),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))],
      ),
      body: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(12, 14, 12, 6), child: Wrap(spacing: 8, children: statuses.map((s) => ChoiceChip(label: Text(s), selected: _filter == s, onSelected: (_) => setState(() => _filter = s), selectedColor: _teal.withOpacity(.18))).toList())),
        Expanded(child: _loading ? const Center(child: CircularProgressIndicator()) : _error != null
          ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 12), ElevatedButton(onPressed: _load, child: const Text('Retry'))]))
          : visible.isEmpty ? Center(child: Text(_filter == 'All' ? 'No cancellation requests yet.' : 'No $_filter requests.', style: const TextStyle(color: Colors.black54)))
          : RefreshIndicator(onRefresh: _load, child: ListView.builder(padding: const EdgeInsets.all(12), itemCount: visible.length, itemBuilder: (context, index) => _card(visible[index]))),
        ),
      ]),
    );
  }

  Widget _card(Map<String, dynamic> item) {
    final status = (item['status'] ?? 'Pending').toString();
    final fee = (item['cancellationFee'] ?? 0).toString();
    final currency = (item['currency'] ?? 'PKR').toString();
    final pending = status.toLowerCase() == 'pending';
    final initiatedByTutor = (item['initiatedByRole'] ?? 'Student').toString().toLowerCase() == 'tutor';
    final canDecide = pending && (widget.isTutor ? !initiatedByTutor : initiatedByTutor);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text((item['courseName'] ?? 'Class').toString(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))), Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: _statusColor(status).withOpacity(.12), borderRadius: BorderRadius.circular(20)), child: Text(status, style: TextStyle(color: _statusColor(status), fontWeight: FontWeight.w700))) ]),
        const SizedBox(height: 12),
        _line(widget.isTutor ? 'Student' : 'Tutor', (item[widget.isTutor ? 'studentName' : 'tutorName'] ?? '—').toString()),
        _line('Requested by', initiatedByTutor ? 'Tutor' : 'Student'),
        _line('Class', '${_date(item['classDate'])}  ·  ${(item['time'] ?? 'Time not set')}'),
        _line('Reason', (item['reason'] ?? '').toString()),
        _line('Late cancellation', item['isLate'] == true ? 'Yes' : 'No'),
        _line('Fee', '$currency $fee'),
        _line('Requested', (item['requestedAt'] ?? '').toString().replaceFirst('T', ' ')),
        if ((item['tutorResponse'] ?? '').toString().trim().isNotEmpty) _line('Response', item['tutorResponse'].toString()),
        if (canDecide) ...[
          const SizedBox(height: 12),
          Text(initiatedByTutor ? 'Your tutor requested this cancellation. Approving will cancel the class; rejecting keeps it scheduled.' : 'The student requested this cancellation. Approving will cancel the class; rejecting keeps it scheduled.', style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 8),
          Row(children: [Expanded(child: OutlinedButton.icon(onPressed: () => _decide(item, false), icon: const Icon(Icons.close), label: const Text('Reject'), style: OutlinedButton.styleFrom(foregroundColor: Colors.red))), const SizedBox(width: 10), Expanded(child: FilledButton.icon(onPressed: () => _decide(item, true), icon: const Icon(Icons.check), label: const Text('Approve'), style: FilledButton.styleFrom(backgroundColor: _teal)))]),
        ],
        if (pending && !canDecide) Padding(padding: const EdgeInsets.only(top: 10), child: Text(initiatedByTutor ? 'Waiting for the student to decide. The class remains scheduled until then.' : 'Waiting for the tutor to decide. The class remains scheduled until then.', style: const TextStyle(color: Colors.black54, fontStyle: FontStyle.italic))),
        if (status.toLowerCase() == 'approved' && item['classStatus'] != null) _line('Class status', item['classStatus'].toString()),
      ])),
    );
  }

  Widget _line(String title, String value) => Padding(padding: const EdgeInsets.only(top: 7), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 126, child: Text('$title:', style: const TextStyle(color: Colors.black54))), Expanded(child: Text(value))]));
}

// ============================================================
// APPROVE / REJECT DIALOG
//
// Owns its TextEditingController (disposed safely by its State).
// Pops the response text, or null if the user pressed Back.
// ============================================================

class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({required this.approve});

  final bool approve;

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final approve = widget.approve;

    return AlertDialog(
      title: Text(approve ? 'Approve cancellation?' : 'Reject cancellation?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(approve ? 'The class will be marked Cancelled.' : 'The class will remain scheduled.'),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            maxLength: 1000,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Response to student (optional)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Back'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(approve ? 'Approve' : 'Reject'),
        ),
      ],
    );
  }
}
































// import 'dart:convert';

// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/services/api_client.dart';

// class ClassCancellationRequestsScreen extends StatefulWidget {
//   const ClassCancellationRequestsScreen({super.key, required this.isTutor});
//   final bool isTutor;

//   @override
//   State<ClassCancellationRequestsScreen> createState() => _ClassCancellationRequestsScreenState();
// }

// class _ClassCancellationRequestsScreenState extends State<ClassCancellationRequestsScreen> {
//   static const _teal = Color(0xff009688);
//   bool _loading = true;
//   String? _error;
//   List<Map<String, dynamic>> _items = [];
//   String _filter = 'All';

//   @override
//   void initState() {
//     super.initState();
//     _load();
//   }

//   Future<void> _load() async {
//     setState(() { _loading = true; _error = null; });
//     try {
//       final response = await ApiClient.get('/api/ClassCancellation/${widget.isTutor ? 'tutor' : 'student'}');
//       final body = jsonDecode(response.body);
//       if (response.statusCode != 200) {
//         throw Exception(body is Map ? body['message'] ?? 'Unable to load cancellation requests.' : 'Unable to load cancellation requests.');
//       }
//       final rows = (body as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
//       if (!mounted) return;
//       setState(() { _items = rows; _loading = false; });
//     } catch (e) {
//       if (!mounted) return;
//       setState(() { _error = e.toString().replaceFirst('Exception: ', ''); _loading = false; });
//     }
//   }

//   Future<void> _decide(Map<String, dynamic> item, bool approve) async {
//     final responseController = TextEditingController();
//     final responseText = await showDialog<String?>(
//       context: context,
//       builder: (context) => AlertDialog(
//         title: Text(approve ? 'Approve cancellation?' : 'Reject cancellation?'),
//         content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
//           Text(approve ? 'The class will be marked Cancelled.' : 'The class will remain scheduled.'),
//           const SizedBox(height: 12),
//           TextField(controller: responseController, maxLength: 1000, maxLines: 3, decoration: const InputDecoration(labelText: 'Response to student (optional)', border: OutlineInputBorder())),
//         ]),
//         actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')), FilledButton(onPressed: () => Navigator.pop(context, responseController.text), child: Text(approve ? 'Approve' : 'Reject'))],
//       ),
//     );
//     responseController.dispose();
//     if (responseText == null) return;
//     try {
//       final result = await ApiClient.put('/api/ClassCancellation/${item['cancellationId']}/decision', {'decision': approve ? 'Approved' : 'Rejected', 'response': responseText.trim().isEmpty ? null : responseText.trim()});
//       final body = jsonDecode(result.body);
//       if (result.statusCode != 200) throw Exception(body is Map ? body['message'] ?? 'Decision failed.' : 'Decision failed.');
//       if (!mounted) return;
//       ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(body['message']?.toString() ?? 'Decision saved.')));
//       await _load();
//     } catch (e) {
//       if (!mounted) return;
//       ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
//     }
//   }

//   String _date(dynamic value) {
//     if (value == null) return 'Date not set';
//     final text = value.toString();
//     return text.length >= 10 ? text.substring(0, 10) : text;
//   }

//   Color _statusColor(String value) => switch (value.toLowerCase()) {
//     'approved' => Colors.green,
//     'rejected' => Colors.red,
//     _ => Colors.orange,
//   };

//   @override
//   Widget build(BuildContext context) {
//     final statuses = ['All', 'Pending', 'Approved', 'Rejected'];
//     final visible = _items.where((e) => _filter == 'All' || (e['status']?.toString().toLowerCase() == _filter.toLowerCase())).toList();
//     return Scaffold(
//       appBar: AppBar(title: Text(widget.isTutor ? 'Cancellation Requests' : 'My Cancellation Requests'), backgroundColor: _teal, foregroundColor: Colors.white, actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))]),
//       body: Column(children: [
//         Padding(padding: const EdgeInsets.fromLTRB(12, 14, 12, 6), child: Wrap(spacing: 8, children: statuses.map((s) => ChoiceChip(label: Text(s), selected: _filter == s, onSelected: (_) => setState(() => _filter = s), selectedColor: _teal.withOpacity(.18))).toList())),
//         Expanded(child: _loading ? const Center(child: CircularProgressIndicator()) : _error != null
//           ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 12), ElevatedButton(onPressed: _load, child: const Text('Retry'))]))
//           : visible.isEmpty ? Center(child: Text(_filter == 'All' ? 'No cancellation requests yet.' : 'No $_filter requests.', style: const TextStyle(color: Colors.black54)))
//           : RefreshIndicator(onRefresh: _load, child: ListView.builder(padding: const EdgeInsets.all(12), itemCount: visible.length, itemBuilder: (context, index) => _card(visible[index]))),
//         ),
//       ]),
//     );
//   }

//   Widget _card(Map<String, dynamic> item) {
//     final status = (item['status'] ?? 'Pending').toString();
//     final fee = (item['cancellationFee'] ?? 0).toString();
//     final currency = (item['currency'] ?? 'PKR').toString();
//     final pending = status.toLowerCase() == 'pending';
//     final initiatedByTutor = (item['initiatedByRole'] ?? 'Student').toString().toLowerCase() == 'tutor';
//     final canDecide = pending && (widget.isTutor ? !initiatedByTutor : initiatedByTutor);
//     return Card(
//       margin: const EdgeInsets.only(bottom: 12),
//       elevation: 1,
//       shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
//       child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
//         Row(children: [Expanded(child: Text((item['courseName'] ?? 'Class').toString(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold))), Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: _statusColor(status).withOpacity(.12), borderRadius: BorderRadius.circular(20)), child: Text(status, style: TextStyle(color: _statusColor(status), fontWeight: FontWeight.w700))) ]),
//         const SizedBox(height: 12),
//         _line(widget.isTutor ? 'Student' : 'Tutor', (item[widget.isTutor ? 'studentName' : 'tutorName'] ?? '—').toString()),
//         _line('Requested by', initiatedByTutor ? 'Tutor' : 'Student'),
//         _line('Class', '${_date(item['classDate'])}  ·  ${(item['time'] ?? 'Time not set')}'),
//         _line('Reason', (item['reason'] ?? '').toString()),
//         _line('Late cancellation', item['isLate'] == true ? 'Yes' : 'No'),
//         _line('Fee', '$currency $fee'),
//         _line('Requested', (item['requestedAt'] ?? '').toString().replaceFirst('T', ' ')),
//         if ((item['tutorResponse'] ?? '').toString().trim().isNotEmpty) _line('Response', item['tutorResponse'].toString()),
//         if (canDecide) ...[
//           const SizedBox(height: 12),
//           Text(initiatedByTutor ? 'Your tutor requested this cancellation. Approving will cancel the class; rejecting keeps it scheduled.' : 'The student requested this cancellation. Approving will cancel the class; rejecting keeps it scheduled.', style: const TextStyle(color: Colors.black54)),
//           const SizedBox(height: 8),
//           Row(children: [Expanded(child: OutlinedButton.icon(onPressed: () => _decide(item, false), icon: const Icon(Icons.close), label: const Text('Reject'), style: OutlinedButton.styleFrom(foregroundColor: Colors.red))), const SizedBox(width: 10), Expanded(child: FilledButton.icon(onPressed: () => _decide(item, true), icon: const Icon(Icons.check), label: const Text('Approve'), style: FilledButton.styleFrom(backgroundColor: _teal)))]),
//         ],
//         if (pending && !canDecide) Padding(padding: const EdgeInsets.only(top: 10), child: Text(initiatedByTutor ? 'Waiting for the student to decide. The class remains scheduled until then.' : 'Waiting for the tutor to decide. The class remains scheduled until then.', style: const TextStyle(color: Colors.black54, fontStyle: FontStyle.italic))),
//         if (status.toLowerCase() == 'approved' && item['classStatus'] != null) _line('Class status', item['classStatus'].toString()),
//       ])),
//     );
//   }

//   Widget _line(String title, String value) => Padding(padding: const EdgeInsets.only(top: 7), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 126, child: Text('$title:', style: const TextStyle(color: Colors.black54))), Expanded(child: Text(value))]));
// }
