import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/LoginScreen.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/auth_store.dart';

/// Flutter port of the group frontend's AccountRestrictedScreen.
/// API: GET/POST /api/AccountRestore/me
class AccountRestrictedScreen extends StatefulWidget {
  const AccountRestrictedScreen({super.key});

  @override
  State<AccountRestrictedScreen> createState() => _AccountRestrictedScreenState();
}

class _AccountRestrictedScreenState extends State<AccountRestrictedScreen> {
  final _messageController = TextEditingController();
  Map<String, dynamic>? _request;
  String _accountStatus = 'Blocked';
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadRequest();
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _signOut() async {
    await AuthStore.instance.clear();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  dynamic _field(Map data, String camel, [String? pascal]) =>
      data[camel] ?? (pascal == null ? null : data[pascal]);

  Future<void> _loadRequest() async {
    if (mounted) setState(() => _loading = true);
    try {
      final response = await ApiClient.get('/api/AccountRestore/me');
      if (!mounted) return;
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          final data = Map<String, dynamic>.from(decoded);
          final rawRequest = data['request'];
          setState(() {
            _accountStatus = (data['accountStatus'] ?? 'Blocked').toString();
            _request = rawRequest is Map
                ? Map<String, dynamic>.from(rawRequest)
                : null;
            _loading = false;
          });
          if (_accountStatus.toLowerCase() == 'active') {
            _showMessage('Account restored',
                'Your account is active again. Please sign in to continue.');
            await _signOut();
            return;
          }
        } else {
          setState(() => _loading = false);
        }
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        setState(() => _loading = false);
        _showMessage('Sign in again', 'Your session is no longer valid.');
        await _signOut();
        return;
      } else {
        setState(() => _loading = false);
        _showMessage('Could not check status', ApiClient.messageFromBody(response.body) ?? 'Please try again.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      _showMessage('Connection error', 'Could not reach the server. Please try again.');
    }
  }

  Future<void> _submitRequest() async {
    setState(() => _submitting = true);
    try {
      final response = await ApiClient.post(
        '/api/AccountRestore/me',
        {'requestMessage': _messageController.text.trim().isEmpty
            ? null
            : _messageController.text.trim()},
      );
      if (!mounted) return;
      if (response.statusCode == 200 || response.statusCode == 201) {
        _messageController.clear();
        _showMessage('Request sent', 'Your restoration request was sent to the Admin.');
        await _loadRequest();
      } else {
        _showMessage('Could not send request',
            ApiClient.messageFromBody(response.body) ?? 'Please try again later.');
      }
    } catch (e) {
      if (mounted) _showMessage('Connection error', 'Please try again later.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showMessage(String title, String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$title: $message')));
  }

  @override
  Widget build(BuildContext context) {
    final status = (_request == null
            ? ''
            : (_field(_request!, 'requestStatus', 'RequestStatus') ?? '').toString())
        .toLowerCase();
    final pending = status == 'pending';
    final remarks = _request == null
        ? null
        : _field(_request!, 'adminRemarks', 'AdminRemarks')?.toString();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: Color(0xFF4F46E5)))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    shrinkWrap: true,
                    children: [
                      const SizedBox(height: 16),
                      const CircleAvatar(
                        radius: 38,
                        backgroundColor: Color(0xFFFEF3C7),
                        child: Icon(Icons.lock, size: 34, color: Color(0xFFB45309)),
                      ),
                      const SizedBox(height: 18),
                      const Text('Account restricted', textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                      const SizedBox(height: 10),
                      const Text(
                        'Your account is blocked. You can request restoration, but other app actions are disabled until an Admin restores access.',
                        textAlign: TextAlign.center,
                        style: TextStyle(height: 1.5, color: Color(0xFF475569)),
                      ),
                      const SizedBox(height: 24),
                      Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('Account status', style: TextStyle(color: Color(0xFF64748B))),
                            const SizedBox(height: 5),
                            Text(_accountStatus.toUpperCase(), style: const TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w800, fontSize: 17)),
                            if (_request != null) ...[
                              const SizedBox(height: 14),
                              const Text('Restoration request', style: TextStyle(color: Color(0xFF64748B))),
                              const SizedBox(height: 5),
                              Text(_field(_request!, 'requestStatus', 'RequestStatus')?.toString() ?? 'Unknown',
                                  style: const TextStyle(color: Color(0xFF92400E), fontWeight: FontWeight.w700)),
                              if (remarks != null && remarks.trim().isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text('Admin: $remarks', style: const TextStyle(color: Color(0xFF475569))),
                              ],
                            ],
                          ]),
                        ),
                      ),
                      if (pending)
                        Container(
                          margin: const EdgeInsets.only(top: 20),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(12)),
                          child: const Text('Your request is awaiting Admin review.', textAlign: TextAlign.center,
                              style: TextStyle(color: Color(0xFF92400E), fontWeight: FontWeight.w600)),
                        )
                      else ...[
                        const Padding(
                          padding: EdgeInsets.only(top: 24, bottom: 10),
                          child: Text('Request restoration', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        ),
                        TextField(
                          controller: _messageController,
                          minLines: 3,
                          maxLines: 5,
                          maxLength: 1000,
                          decoration: InputDecoration(
                            hintText: 'Optional: explain why you are requesting restoration',
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: _submitting ? null : _submitRequest,
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF4F46E5), minimumSize: const Size.fromHeight(50)),
                          child: _submitting
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Text('Send restoration request'),
                        ),
                      ],
                      TextButton(onPressed: _loadRequest, child: Text(_loading ? 'Checking status…' : 'Refresh request status')),
                      TextButton(onPressed: _signOut, child: const Text('Sign out', style: TextStyle(color: Color(0xFF64748B)))),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
