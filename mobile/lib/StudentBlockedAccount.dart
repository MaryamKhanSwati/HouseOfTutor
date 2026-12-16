import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/StudentDrawer.dart';
import 'package:house_of_tutor/services/api_client.dart';

/// Shown when a Student account is Blocked.
/// APIs: GET  /api/AccountRestore/me
///       POST /api/AccountRestore/me   (message is optional)
class StudentBlockedAccount extends StatefulWidget {
  /// Called when the admin has restored the account (status is no longer Blocked).
  final VoidCallback onRestored;

  const StudentBlockedAccount({super.key, required this.onRestored});

  @override
  State<StudentBlockedAccount> createState() => _StudentBlockedAccountState();
}

class _StudentBlockedAccountState extends State<StudentBlockedAccount> {
  static const Color _teal = Color(0xFF0F766E);
  static const Color _tealSoft = Color(0xFFE6F4F1);
  static const Color _bg = Color(0xFFF4F7F6);
  static const Color _ink = Color(0xFF16302B);
  static const Color _muted = Color(0xFF6B7F7A);
  static const Color _line = Color(0xFFE3ECEA);
  static const Color _red = Color(0xFFDC2626);
  static const Color _amber = Color(0xFFB45309);

  final TextEditingController messageController = TextEditingController();

  bool isLoading = true;
  bool isSubmitting = false;

  // Latest restore request (null if the student never sent one)
  Map<String, dynamic>? request;

  @override
  void initState() {
    super.initState();
    loadStatus();
  }

  @override
  void dispose() {
    messageController.dispose();
    super.dispose();
  }

  // ============================================================
  // SHOW MESSAGE
  // ============================================================

  void showMessage(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          backgroundColor: error ? const Color(0xFFB91C1C) : _teal,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  // ============================================================
  // LOAD STATUS
  // GET: /api/AccountRestore/me
  // ============================================================

  Future<void> loadStatus() async {
    if (!mounted) return;

    setState(() => isLoading = true);

    try {
      final response = await ApiClient.get("/api/AccountRestore/me");

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));

        final status = data["accountStatus"]?.toString() ?? "";

        // Admin approved: account is active again
        if (status.toLowerCase() != "blocked") {
          widget.onRestored();
          return;
        }

        final req = data["request"];

        setState(() {
          request = req is Map ? Map<String, dynamic>.from(req) : null;
          isLoading = false;
        });
        return;
      }

      setState(() => isLoading = false);
      showMessage(
        ApiClient.messageFromBody(response.body) ??
            "Unable to load account status (${response.statusCode})",
        error: true,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      showMessage("Unable to connect to the server.", error: true);
    }
  }

  // ============================================================
  // SUBMIT RESTORE REQUEST
  // POST: /api/AccountRestore/me
  // Message is OPTIONAL
  // ============================================================

  Future<void> submitRequest() async {
    if (isSubmitting) return;

    FocusScope.of(context).unfocus();

    final text = messageController.text.trim();

    setState(() => isSubmitting = true);

    try {
      final response = await ApiClient.post(
        "/api/AccountRestore/me",
        {
          // Optional: send null when the student writes nothing
          "requestMessage": text.isEmpty ? null : text,
        },
      );

      if (!mounted) return;

      if (response.statusCode >= 200 && response.statusCode < 300) {
        messageController.clear();
        showMessage("Restoration request submitted.");
        await loadStatus();
      } else {
        showMessage(
          ApiClient.messageFromBody(response.body) ??
              "Could not submit request (${response.statusCode})",
          error: true,
        );

        // e.g. a pending request already exists
        if (response.statusCode == 409) {
          await loadStatus();
        }
      }
    } catch (e) {
      showMessage("Unable to connect to the server.", error: true);
    }

    if (!mounted) return;

    setState(() => isSubmitting = false);
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String get requestStatus =>
      request?["requestStatus"]?.toString().toLowerCase() ?? "";

  bool get isPending => requestStatus == "pending";

  bool get isRejected => requestStatus == "rejected";

  String formatDate(dynamic value) {
    if (value == null) return "—";

    final date = DateTime.tryParse(value.toString());

    if (date == null) return value.toString();

    return "${date.toLocal()}".split(".").first;
  }

  // ============================================================
  // BLOCKED BANNER
  // ============================================================

  Widget blockedBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF6C4C4)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              color: Color(0xFFFDE8E8),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.block_rounded,
              color: _red,
              size: 34,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            "Your account is blocked",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            "You cannot use the app right now. "
            "You can send a request to the admin to restore your account.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: _muted,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // PENDING CARD
  // ============================================================

  Widget pendingCard() {
    final message = request?["requestMessage"]?.toString();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3D6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF5DB9A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.hourglass_top_rounded, color: _amber, size: 20),
              SizedBox(width: 8),
              Text(
                "Request pending",
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            "Your request was sent to the admin. Please wait for a decision.",
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: _ink,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            "Submitted: ${formatDate(request?["requestedAt"])}",
            style: const TextStyle(fontSize: 11.5, color: _muted),
          ),
          if (message != null && message.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              "Your message: $message",
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: _ink,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // REJECTED CARD
  // ============================================================

  Widget rejectedCard() {
    final remarks = request?["adminRemarks"]?.toString();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFDE8E8),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF6C4C4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.cancel_outlined, color: _red, size: 20),
              SizedBox(width: 8),
              Text(
                "Last request was rejected",
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            "Reviewed: ${formatDate(request?["reviewedAt"])}",
            style: const TextStyle(fontSize: 11.5, color: _muted),
          ),
          if (remarks != null && remarks.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              "Admin remarks: $remarks",
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: _ink,
              ),
            ),
          ],
          const SizedBox(height: 8),
          const Text(
            "You can send a new request below.",
            style: TextStyle(fontSize: 12, color: _muted),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // REQUEST FORM (message is optional)
  // ============================================================

  Widget requestForm() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Request restoration",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            "Message (optional)",
            style: TextStyle(fontSize: 12, color: _muted),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: messageController,
            enabled: !isSubmitting,
            maxLines: 4,
            maxLength: 500,
            style: const TextStyle(fontSize: 13, color: _ink),
            decoration: InputDecoration(
              hintText: "Tell the admin why your account should be restored...",
              hintStyle: const TextStyle(fontSize: 12.5, color: _muted),
              filled: true,
              fillColor: _bg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _teal),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isSubmitting ? null : submitRequest,
              style: ElevatedButton.styleFrom(
                backgroundColor: _teal,
                disabledBackgroundColor: _teal.withAlpha(150),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: isSubmitting
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: Text(
                isSubmitting ? "Sending..." : "Send Request",
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: _ink),
        title: const Text(
          "Account Blocked",
          style: TextStyle(
            color: _ink,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            onPressed: isLoading ? null : loadStatus,
            icon: const Icon(Icons.refresh_rounded, color: _ink),
            tooltip: "Check status",
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: _line),
        ),
      ),

      // Drawer is kept so the student can sign out
      drawer: const StudentDrawer(),

      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: _teal),
            )
          : RefreshIndicator(
              color: _teal,
              onRefresh: loadStatus,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 25),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    blockedBanner(),

                    const SizedBox(height: 16),

                    if (isPending) ...[
                      pendingCard(),
                    ] else ...[
                      if (isRejected) ...[
                        rejectedCard(),
                        const SizedBox(height: 16),
                      ],
                      requestForm(),
                    ],

                    const SizedBox(height: 14),

                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _tealSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            color: _teal,
                            size: 17,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Pull down or tap refresh to check if the admin has restored your account.",
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.3,
                                color: _teal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}