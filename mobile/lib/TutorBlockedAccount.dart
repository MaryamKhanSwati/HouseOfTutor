import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/TutorDrawer.dart';
import 'package:house_of_tutor/services/api_client.dart';

/// Shown when a Tutor account is Blocked.
/// APIs: GET  /api/AccountRestore/me
///       POST /api/AccountRestore/me   (message is optional)
class TutorBlockedAccount extends StatefulWidget {
  /// Called when the admin has restored the account (status is no longer Blocked).
  final VoidCallback onRestored;

  const TutorBlockedAccount({super.key, required this.onRestored});

  @override
  State<TutorBlockedAccount> createState() => _TutorBlockedAccountState();
}

class _TutorBlockedAccountState extends State<TutorBlockedAccount> {
  static const Color primaryColor = Color(0xff1E8E7E);
  static const Color lightTeal = Color(0xffEAF5F2);
  static const Color backgroundColor = Color(0xffF7F9F8);
  static const Color textColor = Color(0xff263B38);
  static const Color greyColor = Color(0xff899592);
  static const Color redColor = Color(0xffE05252);
  static const Color yellowColor = Color(0xffE5A323);

  final TextEditingController messageController = TextEditingController();

  bool isLoading = true;
  bool isSubmitting = false;

  // Latest restore request (null if the tutor never sent one)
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

  // =====================================================
  // SHOW MESSAGE
  // =====================================================

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: textColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  // =====================================================
  // LOAD STATUS
  // GET: /api/AccountRestore/me
  // =====================================================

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
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      showMessage("Unable to connect to the server.");
    }
  }

  // =====================================================
  // SUBMIT RESTORE REQUEST
  // POST: /api/AccountRestore/me
  // Message is OPTIONAL
  // =====================================================

  Future<void> submitRequest() async {
    if (isSubmitting) return;

    FocusScope.of(context).unfocus();

    final text = messageController.text.trim();

    setState(() => isSubmitting = true);

    try {
      final response = await ApiClient.post(
        "/api/AccountRestore/me",
        {
          // Optional: send null when the tutor writes nothing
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
        );

        // e.g. a pending request already exists
        if (response.statusCode == 409) {
          await loadStatus();
        }
      }
    } catch (e) {
      showMessage("Unable to connect to the server.");
    }

    if (!mounted) return;

    setState(() => isSubmitting = false);
  }

  // =====================================================
  // HELPERS
  // =====================================================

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

  // =====================================================
  // BLOCKED BANNER
  // =====================================================

  Widget blockedBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xffF3CFCF)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              color: Color(0xffFDECEC),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.block_rounded,
              color: redColor,
              size: 34,
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            "Your account is blocked",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: textColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "You cannot use the app right now. "
            "You can send a request to the admin to restore your account.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // PENDING CARD
  // =====================================================

  Widget pendingCard() {
    final message = request?["requestMessage"]?.toString();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xffFFF8E6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xffF3DFA8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.hourglass_top_rounded, color: yellowColor, size: 20),
              SizedBox(width: 8),
              Text(
                "Request pending",
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            "Your request was sent to the admin. Please wait for a decision.",
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            "Submitted: ${formatDate(request?["requestedAt"])}",
            style: const TextStyle(fontSize: 11.5, color: greyColor),
          ),
          if (message != null && message.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              "Your message: $message",
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: textColor,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // =====================================================
  // REJECTED CARD
  // =====================================================

  Widget rejectedCard() {
    final remarks = request?["adminRemarks"]?.toString();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xffFDECEC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xffF3CFCF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.cancel_outlined, color: redColor, size: 20),
              SizedBox(width: 8),
              Text(
                "Last request was rejected",
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            "Reviewed: ${formatDate(request?["reviewedAt"])}",
            style: const TextStyle(fontSize: 11.5, color: greyColor),
          ),
          if (remarks != null && remarks.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              "Admin remarks: $remarks",
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: textColor,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            "You can send a new request below.",
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // REQUEST FORM (message is optional)
  // =====================================================

  Widget requestForm() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xffE8EDEA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Request restoration",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: textColor,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            "Message (optional)",
            style: TextStyle(fontSize: 12, color: greyColor),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: messageController,
            enabled: !isSubmitting,
            maxLines: 4,
            maxLength: 500,
            style: const TextStyle(fontSize: 13, color: textColor),
            decoration: InputDecoration(
              hintText: "Tell the admin why your account should be restored...",
              hintStyle: const TextStyle(fontSize: 12.5, color: greyColor),
              filled: true,
              fillColor: backgroundColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xffE3EAE7)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xffE3EAE7)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: primaryColor),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: isSubmitting ? null : submitRequest,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                disabledBackgroundColor: Colors.grey.shade400,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              icon: isSubmitting
                  ? const SizedBox(
                      height: 17,
                      width: 17,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: Text(
                isSubmitting ? "Sending..." : "Send Request",
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // MAIN BUILD
  // =====================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: primaryColor),
        title: const Text(
          "Account Blocked",
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: primaryColor,
          ),
        ),
        actions: [
          IconButton(
            onPressed: isLoading ? null : loadStatus,
            icon: const Icon(Icons.refresh_rounded, color: primaryColor),
            tooltip: "Check status",
          ),
        ],
      ),

      // Drawer is kept so the tutor can sign out
      drawer: const TutorDrawer(),

      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(color: primaryColor),
            )
          : RefreshIndicator(
              color: primaryColor,
              onRefresh: loadStatus,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(15, 18, 15, 25),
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
                        color: lightTeal,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: const [
                          Icon(Icons.info_outline_rounded,
                              color: primaryColor, size: 17),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              "Pull down or tap refresh to check if the admin has restored your account.",
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.3,
                                color: primaryColor,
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