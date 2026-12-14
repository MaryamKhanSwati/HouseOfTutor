import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';

/// Flutter port of the group frontend's AdminRestoreRequestsScreen.
/// APIs: GET /api/AccountRestore/admin/pending
///       PUT /api/AccountRestore/admin/{requestId}/decision
class AdminRestoreRequestsScreen extends StatefulWidget {
  const AdminRestoreRequestsScreen({super.key});

  @override
  State<AdminRestoreRequestsScreen> createState() => _AdminRestoreRequestsScreenState();
}

class _AdminRestoreRequestsScreenState extends State<AdminRestoreRequestsScreen> {
  List<dynamic> _requests = [];
  bool _loading = true;
  int? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final response = await ApiClient.get('/api/AccountRestore/admin/pending');
      if (!mounted) return;
      if (response.statusCode == 200) {
        final decoded = response.body.isEmpty ? [] : jsonDecode(response.body);
        setState(() {
          _requests = decoded is List ? decoded : [];
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
        _snack(ApiClient.messageFromBody(response.body) ?? 'Could not load restoration requests.');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _snack('Unable to connect to the server.');
    }
  }

  dynamic _get(Map item, String key, [String? pascal]) => item[key] ?? (pascal == null ? null : item[pascal]);

  Future<void> _decide(Map item, bool approve) async {
    final rawId = _get(item, 'restoreRequestId', 'RestoreRequestId');
    final id = int.tryParse(rawId?.toString() ?? '');
    if (id == null) {
      _snack('This request has no valid ID.');
      return;
    }
    final name = _get(item, 'fullName', 'FullName')?.toString() ?? 'this user';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(approve ? 'Approve restoration?' : 'Reject restoration?'),
        content: Text('Are you sure you want to ${approve ? 'approve' : 'reject'} $name\'s request?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: approve ? const Color(0xFF16A34A) : const Color(0xFFDC2626)),
            onPressed: () => Navigator.pop(context, true),
            child: Text(approve ? 'Approve' : 'Reject'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busyId = id);
    try {
      final response = await ApiClient.put(
        '/api/AccountRestore/admin/$id/decision',
        {'approve': approve, 'adminRemarks': null},
      );
      if (!mounted) return;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        _snack(approve ? 'Account restored and activated.' : 'Request rejected; account remains blocked.');
        await _load();
      } else {
        _snack(ApiClient.messageFromBody(response.body) ?? 'Could not update request.');
      }
    } catch (_) {
      if (mounted) _snack('Unable to connect to the server.');
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _date(dynamic value) {
    if (value == null) return '—';
    final date = DateTime.tryParse(value.toString());
    return date == null ? value.toString() : '${date.toLocal()}'.split('.').first;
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
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'Refresh')],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF4F46E5)))
          : RefreshIndicator(
              onRefresh: _load,
              child: _requests.isEmpty
                  ? ListView(children: const [SizedBox(height: 180), Center(child: Icon(Icons.inbox_outlined, size: 50, color: Color(0xFF94A3B8))), SizedBox(height: 12), Center(child: Text('No pending restoration requests.', style: TextStyle(color: Color(0xFF64748B))))])
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _requests.length,
                      itemBuilder: (context, index) {
                        final raw = _requests[index];
                        final item = raw is Map ? raw : <String, dynamic>{};
                        final id = int.tryParse(_get(item, 'restoreRequestId', 'RestoreRequestId')?.toString() ?? '');
                        final name = _get(item, 'fullName', 'FullName')?.toString() ?? 'Unknown user';
                        final role = _get(item, 'role', 'Role')?.toString() ?? 'Account';
                        final userId = _get(item, 'userId', 'UserId')?.toString() ?? '—';
                        final email = _get(item, 'email', 'Email')?.toString() ?? 'No email';
                        final message = _get(item, 'requestMessage', 'RequestMessage')?.toString();
                        final requestedAt = _get(item, 'requestedAt', 'RequestedAt');
                        final busy = id != null && _busyId == id;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 13),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFE2E8F0))),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                const CircleAvatar(backgroundColor: Color(0xFFEEF2FF), child: Icon(Icons.person, color: Color(0xFF4F46E5))),
                                const SizedBox(width: 12),
                                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                  Text('$role · User #$userId', style: const TextStyle(color: Color(0xFF64748B), fontSize: 12)),
                                ])),
                              ]),
                              const SizedBox(height: 12),
                              Text(email, style: const TextStyle(color: Color(0xFF334155))),
                              const SizedBox(height: 9),
                              Text(message?.trim().isNotEmpty == true ? message! : 'No message provided.', style: const TextStyle(color: Color(0xFF475569), height: 1.4)),
                              const SizedBox(height: 9),
                              Text('Submitted: ${_date(requestedAt)}', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                              const SizedBox(height: 14),
                              Row(children: [
                                Expanded(child: FilledButton(
                                  onPressed: busy ? null : () => _decide(item, true),
                                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A)),
                                  child: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Approve'),
                                )),
                                const SizedBox(width: 10),
                                Expanded(child: FilledButton(
                                  onPressed: busy ? null : () => _decide(item, false),
                                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
                                  child: const Text('Reject'),
                                )),
                              ]),
                            ]),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
