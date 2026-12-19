import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';

class AdminRestoreRequestsScreen extends StatefulWidget {
  const AdminRestoreRequestsScreen({super.key});

  @override
  State<AdminRestoreRequestsScreen> createState() =>
      _AdminRestoreRequestsScreenState();
}

class _AdminRestoreRequestsScreenState
    extends State<AdminRestoreRequestsScreen> {
  List<Map<String, dynamic>> _requests = [];
  bool _loading = true;
  bool _refreshing = false;
  int? _busyRequestId;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadRequests();
  }

  Future<void> _loadRequests({bool pullToRefresh = false}) async {
    if (!mounted) return;
    setState(() {
      if (pullToRefresh) {
        _refreshing = true;
      } else {
        _loading = true;
      }
      _loadError = null;
    });

    final response = await ApiClient.get('/api/AccountRestore/admin/pending');
    if (!mounted) return;

    if (response.statusCode == 200) {
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        final rows = decoded is List
            ? decoded
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : <Map<String, dynamic>>[];
        setState(() {
          _requests = rows;
          _loading = false;
          _refreshing = false;
        });
      } catch (_) {
        setState(() {
          _loading = false;
          _refreshing = false;
          _loadError = 'The server returned an invalid requests response.';
        });
      }
    } else {
      setState(() {
        _loading = false;
        _refreshing = false;
        _loadError = ApiClient.messageFromBody(response.body) ??
            'Could not load restoration requests. Please try again.';
      });
    }
  }

  Future<void> _decide(Map<String, dynamic> request, bool approve) async {
    final requestId = _toInt(request['restoreRequestId']);
    if (requestId == null || _busyRequestId != null) return;

    final name = _text(request['fullName'], 'this user');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(approve ? 'Approve restoration?' : 'Reject request?'),
        content: Text(
          approve
              ? 'Restore $name’s account? Their account will become active.'
              : 'Reject $name’s restoration request? Their account will remain blocked.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor:
                  approve ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(approve ? 'Approve' : 'Reject'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busyRequestId = requestId);
    final response = await ApiClient.put(
      '/api/AccountRestore/admin/$requestId/decision',
      {'approve': approve, 'adminRemarks': null},
    );

    if (!mounted) return;
    setState(() => _busyRequestId = null);

    if (response.statusCode == 200) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(approve
              ? 'Account restored and activated.'
              : 'Request rejected; account remains blocked.'),
        ),
      );
      await _loadRequests();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ApiClient.messageFromBody(response.body) ??
              'Could not update the request. Please try again.'),
        ),
      );
    }
  }

  int? _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  String _text(dynamic value, String fallback) {
    final result = value?.toString().trim() ?? '';
    return result.isEmpty || result.toLowerCase() == 'null' ? fallback : result;
  }

  String _formatDate(dynamic value) {
    if (value == null) return '—';
    final parsed = DateTime.tryParse(value.toString());
    if (parsed == null) return value.toString();
    final local = parsed.toLocal();
    final date = '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year}';
    final time = '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    return '$date at $time';
  }

  Widget _requestCard(Map<String, dynamic> item) {
    final requestId = _toInt(item['restoreRequestId']);
    final busy = requestId != null && _busyRequestId == requestId;
    final name = _text(item['fullName'], 'Unknown user');
    final role = _text(item['role'], 'Account');
    final userId = _text(item['userId'], '—');
    final email = _text(item['email'], 'No email');
    final message = _text(item['requestMessage'], 'No message provided.');

    return Card(
      margin: const EdgeInsets.only(bottom: 13),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: const BoxDecoration(
                    color: Color(0xFFEEF2FF),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.person_outline,
                      color: Color(0xFF4F46E5)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A))),
                      const SizedBox(height: 3),
                      Text('$role · User #$userId',
                          style: const TextStyle(
                              color: Color(0xFF64748B), fontSize: 12)),
                    ],
                  ),
                ),
                if (busy)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 13),
            _detailRow(Icons.email_outlined, email),
            const SizedBox(height: 11),
            const Text('USER MESSAGE',
                style: TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6)),
            const SizedBox(height: 4),
            Text(message,
                style: const TextStyle(
                    color: Color(0xFF475569), height: 1.45)),
            const SizedBox(height: 10),
            _detailRow(Icons.schedule,
                'Submitted: ${_formatDate(item['requestedAt'])}',
                color: const Color(0xFF94A3B8)),
            const SizedBox(height: 15),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: busy ? null : () => _decide(item, true),
                    icon: const Icon(Icons.check_circle_outline, size: 19),
                    label: const Text('Approve'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : () => _decide(item, false),
                    icon: const Icon(Icons.close, size: 19),
                    label: const Text('Reject'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFDC2626),
                      side: const BorderSide(color: Color(0xFFFECACA)),
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String text, {Color color = const Color(0xFF334155)}) {
    return Row(
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: TextStyle(color: color),
              maxLines: 2,
              overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Restore requests'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : () => _loadRequests(),
            icon: const Icon(Icons.refresh, color: Color(0xFF4F46E5)),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Color(0xFF4F46E5)),
                  SizedBox(height: 12),
                  Text('Loading restoration requests…',
                      style: TextStyle(color: Color(0xFF64748B))),
                ],
              ),
            )
          : _loadError != null && _requests.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_outlined,
                            size: 42, color: Color(0xFF94A3B8)),
                        const SizedBox(height: 12),
                        Text(_loadError!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => _loadRequests(),
                          icon: const Icon(Icons.refresh),
                          label: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _loadRequests(pullToRefresh: true),
                  child: _requests.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 150),
                            Icon(Icons.inbox_outlined,
                                size: 48, color: Color(0xFF94A3B8)),
                            SizedBox(height: 12),
                            Center(
                              child: Text(
                                'No pending restoration requests.',
                                style: TextStyle(
                                    color: Color(0xFF64748B), fontSize: 15),
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                          itemCount: _requests.length,
                          itemBuilder: (context, index) =>
                              _requestCard(_requests[index]),
                        ),
                ),
    );
  }
}
