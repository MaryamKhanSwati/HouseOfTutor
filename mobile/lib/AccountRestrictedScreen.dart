import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/LoginScreen.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/auth_store.dart';

/// Restricted landing page for a signed-in Student or Tutor whose account is
/// blocked. The backend permits this screen's GET/POST self-service endpoint
/// while denying access to the rest of the app.
class AccountRestrictedScreen extends StatefulWidget {
  const AccountRestrictedScreen({super.key});

  @override
  State<AccountRestrictedScreen> createState() =>
      _AccountRestrictedScreenState();
}

class _AccountRestrictedScreenState extends State<AccountRestrictedScreen> {
  final TextEditingController _messageController = TextEditingController();

  Map<String, dynamic>? _request;
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  bool _restoreDialogShown = false;

  bool get _requestPending =>
      (_request?['requestStatus']?.toString().toLowerCase() ?? '') == 'pending';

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

  Future<void> _loadRequest() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    final response = await ApiClient.get('/api/AccountRestore/me');
    if (!mounted) return;

    if (response.statusCode == 200) {
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        final data = decoded is Map<String, dynamic>
            ? decoded
            : <String, dynamic>{};
        final status = data['accountStatus']?.toString().toLowerCase();
        final rawRequest = data['request'];

        setState(() {
          _request = rawRequest is Map
              ? Map<String, dynamic>.from(rawRequest)
              : null;
          _loading = false;
        });

        if (status == 'active' && !_restoreDialogShown) {
          _restoreDialogShown = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            showDialog<void>(
              context: context,
              barrierDismissible: false,
              builder: (dialogContext) => AlertDialog(
                title: const Text('Account restored'),
                content: const Text(
                  'Your account is active again. Sign in again to continue.',
                ),
                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.of(dialogContext).pop();
                      _signOut();
                    },
                    child: const Text('Continue'),
                  ),
                ],
              ),
            );
          });
        }
      } catch (_) {
        setState(() {
          _loading = false;
          _error = 'Could not read your account status. Please try again.';
        });
      }
    } else {
      setState(() {
        _loading = false;
        _error = ApiClient.messageFromBody(response.body) ??
            'Unable to check restoration status. Please try again.';
      });
    }
  }

  Future<void> _submitRequest() async {
    if (_submitting || _requestPending) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    final response = await ApiClient.post(
      '/api/AccountRestore/me',
      {
        'requestMessage': _messageController.text.trim().isEmpty
            ? null
            : _messageController.text.trim(),
      },
    );

    if (!mounted) return;
    setState(() => _submitting = false);

    if (response.statusCode == 200 || response.statusCode == 201) {
      _messageController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Restoration request sent to Admin.')),
      );
      await _loadRequest();
    } else {
      setState(() {
        _error = ApiClient.messageFromBody(response.body) ??
            'Could not send your request. Please try again later.';
      });
    }
  }

  Future<void> _signOut() async {
    await AuthStore.instance.clear();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF14213D);
    const muted = Color(0xFF64748B);
    const accent = Color(0xFF249688);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F8FA),
      appBar: AppBar(
        title: const Text('Account status'),
        backgroundColor: const Color(0xFFF5F8FA),
        foregroundColor: ink,
        elevation: 0,
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: 'Refresh status',
            onPressed: _loading ? null : _loadRequest,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 32),
              children: [
                Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    margin: const EdgeInsets.only(bottom: 18),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFF1D6),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.lock_outline_rounded,
                      size: 36,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ),
                const Text(
                  'Account restricted',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: ink,
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Your account is blocked. App features are unavailable until an Admin restores your access. You can check your request or ask for a review below.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, height: 1.5),
                ),
                const SizedBox(height: 24),
                Card(
                  color: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('ACCOUNT STATUS',
                            style: TextStyle(
                                color: muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.7)),
                        const SizedBox(height: 5),
                        const Text('BLOCKED',
                            style: TextStyle(
                                color: Color(0xFFB91C1C),
                                fontSize: 17,
                                fontWeight: FontWeight.w800)),
                        if (_loading) ...[
                          const SizedBox(height: 14),
                          const LinearProgressIndicator(color: accent),
                        ] else if (_request != null) ...[
                          const SizedBox(height: 14),
                          const Text('RESTORATION REQUEST',
                              style: TextStyle(
                                  color: muted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.7)),
                          const SizedBox(height: 5),
                          Text(
                            _request!['requestStatus']?.toString() ?? 'Unknown',
                            style: const TextStyle(
                                color: Color(0xFF92400E),
                                fontSize: 16,
                                fontWeight: FontWeight.w700),
                          ),
                          if ((_request!['adminRemarks']?.toString() ?? '')
                              .trim()
                              .isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              'Admin: ${_request!['adminRemarks']}',
                              style: const TextStyle(color: muted, height: 1.4),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Color(0xFFB91C1C)),
                    ),
                  ),
                ],
                if (_requestPending) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7DB),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Your restoration request is awaiting Admin review.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Color(0xFF92400E),
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 22),
                  const Text(
                    'Request restoration',
                    style: TextStyle(
                        color: ink, fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _messageController,
                    minLines: 3,
                    maxLines: 5,
                    maxLength: 1000,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Optional: explain why you are requesting restoration',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: _submitting || _loading ? null : _submitRequest,
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      child: _submitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Text(
                              'Send restoration request',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: _loading ? null : _loadRequest,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(_loading ? 'Checking status...' : 'Refresh request status'),
                  style: TextButton.styleFrom(foregroundColor: accent),
                ),
                TextButton(
                  onPressed: _signOut,
                  child: const Text('Sign out',
                      style: TextStyle(
                          color: muted, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
















































// import 'dart:convert';

// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/LoginScreen.dart';
// import 'package:house_of_tutor/services/api_client.dart';
// import 'package:house_of_tutor/services/auth_store.dart';

// /// Restricted landing page for a signed-in Student or Tutor whose account is
// /// blocked. The backend permits this screen's GET/POST self-service endpoint
// /// while denying access to the rest of the app.
// class AccountRestrictedScreen extends StatefulWidget {
//   const AccountRestrictedScreen({super.key});

//   @override
//   State<AccountRestrictedScreen> createState() =>
//       _AccountRestrictedScreenState();
// }

// class _AccountRestrictedScreenState extends State<AccountRestrictedScreen> {
//   final TextEditingController _messageController = TextEditingController();

//   Map<String, dynamic>? _request;
//   bool _loading = true;
//   bool _submitting = false;
//   String? _error;
//   bool _restoreDialogShown = false;

//   bool get _requestPending =>
//       (_request?['requestStatus']?.toString().toLowerCase() ?? '') == 'pending';

//   @override
//   void initState() {
//     super.initState();
//     _loadRequest();
//   }

//   @override
//   void dispose() {
//     _messageController.dispose();
//     super.dispose();
//   }

//   Future<void> _loadRequest() async {
//     if (mounted) {
//       setState(() {
//         _loading = true;
//         _error = null;
//       });
//     }

//     final response = await ApiClient.get('/api/AccountRestore/me');
//     if (!mounted) return;

//     if (response.statusCode == 200) {
//       try {
//         final decoded = jsonDecode(utf8.decode(response.bodyBytes));
//         final data = decoded is Map<String, dynamic>
//             ? decoded
//             : <String, dynamic>{};
//         final status = data['accountStatus']?.toString().toLowerCase();
//         final rawRequest = data['request'];

//         setState(() {
//           _request = rawRequest is Map
//               ? Map<String, dynamic>.from(rawRequest)
//               : null;
//           _loading = false;
//         });

//         if (status == 'active' && !_restoreDialogShown) {
//           _restoreDialogShown = true;
//           WidgetsBinding.instance.addPostFrameCallback((_) {
//             if (!mounted) return;
//             showDialog<void>(
//               context: context,
//               barrierDismissible: false,
//               builder: (dialogContext) => AlertDialog(
//                 title: const Text('Account restored'),
//                 content: const Text(
//                   'Your account is active again. Sign in again to continue.',
//                 ),
//                 actions: [
//                   TextButton(
//                     onPressed: () {
//                       Navigator.of(dialogContext).pop();
//                       _signOut();
//                     },
//                     child: const Text('Continue'),
//                   ),
//                 ],
//               ),
//             );
//           });
//         }
//       } catch (_) {
//         setState(() {
//           _loading = false;
//           _error = 'Could not read your account status. Please try again.';
//         });
//       }
//     } else {
//       setState(() {
//         _loading = false;
//         _error = ApiClient.messageFromBody(response.body) ??
//             'Unable to check restoration status. Please try again.';
//       });
//     }
//   }

//   Future<void> _submitRequest() async {
//     if (_submitting || _requestPending) return;
//     setState(() {
//       _submitting = true;
//       _error = null;
//     });

//     final response = await ApiClient.post(
//       '/api/AccountRestore/me',
//       {
//         'requestMessage': _messageController.text.trim().isEmpty
//             ? null
//             : _messageController.text.trim(),
//       },
//     );

//     if (!mounted) return;
//     setState(() => _submitting = false);

//     if (response.statusCode == 200 || response.statusCode == 201) {
//       _messageController.clear();
//       ScaffoldMessenger.of(context).showSnackBar(
//         const SnackBar(content: Text('Restoration request sent to Admin.')),
//       );
//       await _loadRequest();
//     } else {
//       setState(() {
//         _error = ApiClient.messageFromBody(response.body) ??
//             'Could not send your request. Please try again later.';
//       });
//     }
//   }

//   Future<void> _signOut() async {
//     await AuthStore.instance.clear();
//     if (!mounted) return;
//     Navigator.of(context).pushAndRemoveUntil(
//       MaterialPageRoute(builder: (_) => const LoginScreen()),
//       (route) => false,
//     );
//   }

//   @override
//   Widget build(BuildContext context) {
//     const ink = Color(0xFF14213D);
//     const muted = Color(0xFF64748B);
//     const accent = Color(0xFF249688);

//     return Scaffold(
//       backgroundColor: const Color(0xFFF5F8FA),
//       appBar: AppBar(
//         title: const Text('Account status'),
//         backgroundColor: const Color(0xFFF5F8FA),
//         foregroundColor: ink,
//         elevation: 0,
//         automaticallyImplyLeading: false,
//         actions: [
//           IconButton(
//             tooltip: 'Refresh status',
//             onPressed: _loading ? null : _loadRequest,
//             icon: const Icon(Icons.refresh),
//           ),
//         ],
//       ),
//       body: SafeArea(
//         child: Center(
//           child: ConstrainedBox(
//             constraints: const BoxConstraints(maxWidth: 560),
//             child: ListView(
//               padding: const EdgeInsets.fromLTRB(22, 18, 22, 32),
//               children: [
//                 Center(
//                   child: Container(
//                     width: 76,
//                     height: 76,
//                     margin: const EdgeInsets.only(bottom: 18),
//                     decoration: const BoxDecoration(
//                       color: Color(0xFFFFF1D6),
//                       shape: BoxShape.circle,
//                     ),
//                     child: const Icon(
//                       Icons.lock_outline_rounded,
//                       size: 36,
//                       color: Color(0xFFB45309),
//                     ),
//                   ),
//                 ),
//                 const Text(
//                   'Account restricted',
//                   textAlign: TextAlign.center,
//                   style: TextStyle(
//                     color: ink,
//                     fontSize: 25,
//                     fontWeight: FontWeight.w800,
//                   ),
//                 ),
//                 const SizedBox(height: 10),
//                 const Text(
//                   'Your account is blocked. App features are unavailable until an Admin restores your access. You can check your request or ask for a review below.',
//                   textAlign: TextAlign.center,
//                   style: TextStyle(color: muted, height: 1.5),
//                 ),
//                 const SizedBox(height: 24),
//                 Card(
//                   color: Colors.white,
//                   elevation: 0,
//                   shape: RoundedRectangleBorder(
//                     borderRadius: BorderRadius.circular(16),
//                     side: const BorderSide(color: Color(0xFFE2E8F0)),
//                   ),
//                   child: Padding(
//                     padding: const EdgeInsets.all(18),
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         const Text('ACCOUNT STATUS',
//                             style: TextStyle(
//                                 color: muted,
//                                 fontSize: 12,
//                                 fontWeight: FontWeight.w700,
//                                 letterSpacing: 0.7)),
//                         const SizedBox(height: 5),
//                         const Text('BLOCKED',
//                             style: TextStyle(
//                                 color: Color(0xFFB91C1C),
//                                 fontSize: 17,
//                                 fontWeight: FontWeight.w800)),
//                         if (_loading) ...[
//                           const SizedBox(height: 14),
//                           const LinearProgressIndicator(color: accent),
//                         ] else if (_request != null) ...[
//                           const SizedBox(height: 14),
//                           const Text('RESTORATION REQUEST',
//                               style: TextStyle(
//                                   color: muted,
//                                   fontSize: 12,
//                                   fontWeight: FontWeight.w700,
//                                   letterSpacing: 0.7)),
//                           const SizedBox(height: 5),
//                           Text(
//                             _request!['requestStatus']?.toString() ?? 'Unknown',
//                             style: const TextStyle(
//                                 color: Color(0xFF92400E),
//                                 fontSize: 16,
//                                 fontWeight: FontWeight.w700),
//                           ),
//                           if ((_request!['adminRemarks']?.toString() ?? '')
//                               .trim()
//                               .isNotEmpty) ...[
//                             const SizedBox(height: 10),
//                             Text(
//                               'Admin: ${_request!['adminRemarks']}',
//                               style: const TextStyle(color: muted, height: 1.4),
//                             ),
//                           ],
//                         ],
//                       ],
//                     ),
//                   ),
//                 ),
//                 if (_error != null) ...[
//                   const SizedBox(height: 14),
//                   Container(
//                     padding: const EdgeInsets.all(13),
//                     decoration: BoxDecoration(
//                       color: const Color(0xFFFFF1F2),
//                       borderRadius: BorderRadius.circular(12),
//                     ),
//                     child: Text(
//                       _error!,
//                       style: const TextStyle(color: Color(0xFFB91C1C)),
//                     ),
//                   ),
//                 ],
//                 if (_requestPending) ...[
//                   const SizedBox(height: 18),
//                   Container(
//                     padding: const EdgeInsets.all(14),
//                     decoration: BoxDecoration(
//                       color: const Color(0xFFFFF7DB),
//                       borderRadius: BorderRadius.circular(12),
//                     ),
//                     child: const Text(
//                       'Your restoration request is awaiting Admin review.',
//                       textAlign: TextAlign.center,
//                       style: TextStyle(
//                           color: Color(0xFF92400E),
//                           fontWeight: FontWeight.w600),
//                     ),
//                   ),
//                 ] else ...[
//                   const SizedBox(height: 22),
//                   const Text(
//                     'Request restoration',
//                     style: TextStyle(
//                         color: ink, fontSize: 17, fontWeight: FontWeight.w700),
//                   ),
//                   const SizedBox(height: 10),
//                   TextField(
//                     controller: _messageController,
//                     minLines: 3,
//                     maxLines: 5,
//                     maxLength: 1000,
//                     textCapitalization: TextCapitalization.sentences,
//                     decoration: InputDecoration(
//                       hintText: 'Optional: explain why you are requesting restoration',
//                       filled: true,
//                       fillColor: Colors.white,
//                       border: OutlineInputBorder(
//                         borderRadius: BorderRadius.circular(12),
//                         borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
//                       ),
//                       enabledBorder: OutlineInputBorder(
//                         borderRadius: BorderRadius.circular(12),
//                         borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
//                       ),
//                     ),
//                   ),
//                   const SizedBox(height: 8),
//                   SizedBox(
//                     height: 52,
//                     child: FilledButton(
//                       onPressed: _submitting || _loading ? null : _submitRequest,
//                       style: FilledButton.styleFrom(
//                         backgroundColor: accent,
//                         shape: RoundedRectangleBorder(
//                             borderRadius: BorderRadius.circular(12)),
//                       ),
//                       child: _submitting
//                           ? const SizedBox(
//                               width: 22,
//                               height: 22,
//                               child: CircularProgressIndicator(
//                                   strokeWidth: 2, color: Colors.white),
//                             )
//                           : const Text(
//                               'Send restoration request',
//                               style: TextStyle(fontWeight: FontWeight.w700),
//                             ),
//                     ),
//                   ),
//                 ],
//                 const SizedBox(height: 12),
//                 TextButton.icon(
//                   onPressed: _loading ? null : _loadRequest,
//                   icon: const Icon(Icons.refresh_rounded),
//                   label: Text(_loading ? 'Checking status...' : 'Refresh request status'),
//                   style: TextButton.styleFrom(foregroundColor: accent),
//                 ),
//                 TextButton(
//                   onPressed: _signOut,
//                   child: const Text('Sign out',
//                       style: TextStyle(
//                           color: muted, fontWeight: FontWeight.w600)),
//                 ),
//               ],
//             ),
//           ),
//         ),
//       ),
//     );
//   }
// }
