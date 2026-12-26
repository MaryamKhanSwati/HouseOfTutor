
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/api_config.dart';

class TutorPayment extends StatefulWidget {
  const TutorPayment({super.key});

  @override
  State<TutorPayment> createState() => _TutorPaymentState();
}

class _TutorPaymentState extends State<TutorPayment> {
  // =========================================================
  // COLORS
  // =========================================================

  static const Color primaryColor = Color(0xFF1E8E7E);
  static const Color backgroundColor = Color(0xFFF4F7F9);
  static const Color textColor = Color(0xFF263238);
  static const Color secondaryTextColor = Color(0xFF78909C);
  static const Color successColor = Color(0xFF15966B);
  static const Color warningColor = Color(0xFFE69A28);
  static const Color dangerColor = Color(0xFFE05252);

  // =========================================================
  // STATE
  // =========================================================

  bool isLoading = false;
  bool isAccountLoading = false;
  bool isSavingAccount = false;
  bool isDeletingAccount = false;

  List<dynamic> paymentList = [];
  bool showPaymentHistory = false;

  List<dynamic> get displayedPayments => paymentList
      .where((item) => _isPendingPayment(item) != showPaymentHistory)
      .toList();

  Map<String, dynamic>? paymentAccount;

  int? reviewingPaymentId;

  double totalCollected = 0;
  double pendingClearance = 0;

  // =========================================================
  // ACCOUNT CONTROLLERS
  // =========================================================

  final TextEditingController bankNameController =
      TextEditingController();

  final TextEditingController accountHolderController =
      TextEditingController();

  final TextEditingController accountNumberController =
      TextEditingController();

  String accountType = "Bank";

  bool get hasAccount => paymentAccount != null;

  @override
  void initState() {
    super.initState();
    fetchPayments();
    fetchPaymentAccount();
  }

  @override
  void dispose() {
    bankNameController.dispose();
    accountHolderController.dispose();
    accountNumberController.dispose();
    super.dispose();
  }

  // =========================================================
  // SAFE CONVERSIONS
  // =========================================================

  double _toDouble(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();

    return double.tryParse(
          value.toString().replaceAll(',', '').trim(),
        ) ??
        0;
  }

  int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();

    return int.tryParse(value?.toString() ?? "") ?? 0;
  }

  dynamic _read(Map item, List<String> keys) {
    for (final key in keys) {
      if (item.containsKey(key) && item[key] != null) {
        return item[key];
      }
    }
    return null;
  }

  bool _isPendingPayment(dynamic raw) {
    if (raw is! Map) return false;
    final paymentStatus = _read(raw, ["paymentStatus", "PaymentStatus"])
            ?.toString()
            .toLowerCase() ??
        "";
    final tutorStatus = _read(raw, ["tutorStatus", "TutorStatus"])
            ?.toString()
            .toLowerCase() ??
        "";
    if (paymentStatus == "accepted" || tutorStatus == "received") return false;
    if (paymentStatus == "rejected" || tutorStatus == "notreceived") return false;
    return true;
  }

  String _formatAmount(double amount) {
    return amount.toStringAsFixed(0).replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]},',
    );
  }

  String _responseMessage(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);

      if (decoded is Map) {
        return (decoded["message"] ??
                decoded["Message"] ??
                fallback)
            .toString();
      }
    } catch (_) {}

    return body.trim().isNotEmpty ? body : fallback;
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? dangerColor : successColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  String _proofUrl(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    return '$apiBaseUrl${path.startsWith('/') ? '' : '/'}$path';
  }

  Future<void> _showProofPreview(String path) async {
    final url = _proofUrl(path);
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: InteractiveViewer(
          child: Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : const SizedBox(
                    height: 280,
                    child: Center(child: CircularProgressIndicator()),
                  ),
            errorBuilder: (context, error, stackTrace) => const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Could not load the uploaded payment proof.'),
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // FETCH PAYMENT SUBMISSIONS
  // GET /api/Tutor/payment-list
  // =========================================================

  Future<void> fetchPayments({bool showLoader = true}) async {
    if (!mounted) return;

    if (showLoader) {
      setState(() => isLoading = true);
    }

    try {
      final response = await ApiClient.get(
        "/api/Tutor/payment-list",
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        if (decoded is! Map) {
          throw Exception("Invalid payment response.");
        }

        final rawPending = decoded["payments"] ?? decoded["Payments"];
        final rawHistory = decoded["history"] ?? decoded["History"];
        final pendingRows = rawPending is List ? rawPending : <dynamic>[];
        final historyRows = rawHistory is List ? rawHistory : <dynamic>[];
        final allPayments = <dynamic>[...pendingRows, ...historyRows];

        double collected = _toDouble(
          decoded["totalCollected"] ?? decoded["TotalCollected"],
        );
        double pending = _toDouble(
          decoded["totalPendingAmount"] ?? decoded["TotalPendingAmount"],
        );

        // Compatibility with older responses that omit summary values.
        if (decoded["totalCollected"] == null &&
            decoded["TotalCollected"] == null) {
          for (final item in historyRows) {
            if (item is Map &&
                (_read(item, ["paymentStatus", "PaymentStatus"])
                        ?.toString()
                        .toLowerCase() ==
                    "accepted")) {
              collected += _toDouble(_read(item, ["amount", "Amount"]));
            }
          }
        }
        if (decoded["totalPendingAmount"] == null &&
            decoded["TotalPendingAmount"] == null) {
          for (final item in pendingRows) {
            if (item is Map) {
              pending += _toDouble(_read(item, ["amount", "Amount"]));
            }
          }
        }

        if (!mounted) return;
        setState(() {
          paymentList = allPayments;
          totalCollected = collected;
          pendingClearance = pending;
        });
      } else {
        throw Exception(
          _responseMessage(
            response.body,
            "Failed to load payments.",
          ),
        );
      }
    } catch (e) {
      _showMessage(
        "Unable to load payments: ${e.toString().replaceFirst('Exception: ', '')}",
        isError: true,
      );
    } finally {
      if (mounted && showLoader) {
        setState(() => isLoading = false);
      }
    }
  }

  // =========================================================
  // FETCH BANK ACCOUNT
  // GET /api/Tutor/payment-account
  // =========================================================

  Future<void> fetchPaymentAccount() async {
    if (!mounted) return;

    setState(() => isAccountLoading = true);

    try {
      final response = await ApiClient.get(
        "/api/Tutor/payment-account",
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        if (decoded is Map) {
          final rawAccount = decoded["account"] ?? decoded["Account"];
          final account = rawAccount is Map
              ? Map<String, dynamic>.from(rawAccount)
              : null;

          if (!mounted) return;

          setState(() {
            paymentAccount = account;

            bankNameController.text =
                account?["bankName"]?.toString() ?? "";

            accountHolderController.text =
                account?["accountHolderName"]?.toString() ?? "";

            accountNumberController.text =
                account?["accountNumber"]?.toString() ?? "";

            accountType =
                account?["accountType"]?.toString() ?? "Bank";
          });
        }
      } else if (response.statusCode == 404) {
        if (!mounted) return;

        setState(() {
          paymentAccount = null;
          bankNameController.clear();
          accountHolderController.clear();
          accountNumberController.clear();
          accountType = "Bank";
        });
      } else {
        throw Exception(
          _responseMessage(
            response.body,
            "Unable to load bank account.",
          ),
        );
      }
    } catch (e) {
      _showMessage(
        "Account loading failed: ${e.toString().replaceFirst('Exception: ', '')}",
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => isAccountLoading = false);
      }
    }
  }

  // =========================================================
  // SAVE / UPDATE BANK ACCOUNT
  //
  // POST /api/Tutor/payment-account
  // PUT  /api/Tutor/payment-account/{accountId}
  // =========================================================

  Future<void> savePaymentAccount(BuildContext dialogContext) async {
    final bankName = bankNameController.text.trim();
    final holderName = accountHolderController.text.trim();
    final accountNumber = accountNumberController.text.trim();

    if (bankName.isEmpty ||
        holderName.isEmpty ||
        accountNumber.isEmpty) {
      _showMessage(
        "Please fill all bank account fields.",
        isError: true,
      );
      return;
    }

    setState(() => isSavingAccount = true);

    try {
      final body = {
        "bankName": bankName,
        "accountHolderName": holderName,
        "accountNumber": accountNumber,
        "accountType": accountType,
      };

      final accountId = hasAccount
          ? _toInt(_read(paymentAccount!, ["accountId", "AccountId"]))
          : 0;
      if (hasAccount && accountId <= 0) {
        throw Exception("Bank account ID is missing. Refresh and try again.");
      }
      final response = hasAccount
          ? await ApiClient.put(
              "/api/Tutor/payment-account/$accountId",
              body,
            )
          : await ApiClient.post(
              "/api/Tutor/payment-account",
              body,
            );

      if (response.statusCode == 200) {
        _showMessage(
          hasAccount
              ? "Bank account updated successfully."
              : "Bank account added successfully.",
        );

        if (dialogContext.mounted) Navigator.pop(dialogContext);

        await fetchPaymentAccount();
      } else {
        throw Exception(
          _responseMessage(
            response.body,
            "Unable to save bank account.",
          ),
        );
      }
    } catch (e) {
      _showMessage(
        e.toString().replaceFirst("Exception: ", ""),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => isSavingAccount = false);
      }
    }
  }

  // =========================================================
  // DELETE / DEACTIVATE BANK ACCOUNT
  // DELETE /api/Tutor/payment-account/{accountId}
  // =========================================================

  Future<void> deletePaymentAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Deactivate Account"),
        content: const Text(
          "Are you sure you want to deactivate your payment account?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: dangerColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Deactivate"),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => isDeletingAccount = true);

    try {
      final accountId = _toInt(
        _read(paymentAccount!, ["accountId", "AccountId"]),
      );
      if (accountId <= 0) {
        throw Exception("Bank account ID is missing. Refresh and try again.");
      }
      final response = await ApiClient.delete(
        "/api/Tutor/payment-account/$accountId",
      );

      if (response.statusCode == 200) {
        setState(() {
          paymentAccount = null;
          bankNameController.clear();
          accountHolderController.clear();
          accountNumberController.clear();
          accountType = "Bank";
        });

        _showMessage("Payment account deactivated successfully.");
      } else {
        throw Exception(
          _responseMessage(
            response.body,
            "Unable to deactivate account.",
          ),
        );
      }
    } catch (e) {
      _showMessage(
        e.toString().replaceFirst("Exception: ", ""),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => isDeletingAccount = false);
      }
    }
  }

  // =========================================================
  // ACCOUNT FORM DIALOG
  // =========================================================

  void openAccountDialog() {
    if (paymentAccount == null) {
      bankNameController.clear();
      accountHolderController.clear();
      accountNumberController.clear();
      accountType = "Bank";
    }

    showDialog(
      context: context,
      barrierDismissible: !isSavingAccount,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              insetPadding: const EdgeInsets.symmetric(horizontal: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Text(
                hasAccount
                    ? "Update Payment Account"
                    : "Add Payment Account",
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _accountTextField(
                      controller: bankNameController,
                      label: "Bank / Wallet Name",
                      icon: Icons.account_balance,
                    ),
                    const SizedBox(height: 13),

                    _accountTextField(
                      controller: accountHolderController,
                      label: "Account Holder Name",
                      icon: Icons.person_outline,
                    ),
                    const SizedBox(height: 13),

                    _accountTextField(
                      controller: accountNumberController,
                      label: "Account Number",
                      icon: Icons.numbers,
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 13),

                    DropdownButtonFormField<String>(
                      value: accountType,
                      decoration: InputDecoration(
                        labelText: "Account Type",
                        prefixIcon: const Icon(Icons.wallet_outlined),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: "Bank",
                          child: Text("Bank"),
                        ),
                        DropdownMenuItem(
                          value: "MobileWallet",
                          child: Text("Mobile Wallet"),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            accountType = value;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSavingAccount
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text("Cancel"),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isSavingAccount
                      ? null
                      : () => savePaymentAccount(dialogContext),
                  child: isSavingAccount
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(hasAccount ? "Update" : "Save"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _accountTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: primaryColor),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  // =========================================================
  // REVIEW PAYMENT
  // PUT /api/Tutor/payment-verify/{id} or /payment-reject/{id}
  // =========================================================

  Future<void> reviewPayment({
    required int paymentId,
    required String status,
    String? rejectionReason,
  }) async {
    if (reviewingPaymentId != null) return;

    setState(() => reviewingPaymentId = paymentId);

    try {
      final accepted = status.toLowerCase() == "accepted";
      final response = await ApiClient.put(
        accepted
            ? "/api/Tutor/payment-verify/$paymentId"
            : "/api/Tutor/payment-reject/$paymentId",
        accepted ? null : {"reason": rejectionReason?.trim() ?? ""},
      );

      if (response.statusCode == 200) {
        _showMessage(
          status == "Accepted"
              ? "Payment accepted successfully."
              : "Payment rejected successfully.",
        );

        await fetchPayments(showLoader: false);
      } else {
        throw Exception(
          _responseMessage(
            response.body,
            "Unable to review payment.",
          ),
        );
      }
    } catch (e) {
      _showMessage(
        e.toString().replaceFirst("Exception: ", ""),
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => reviewingPaymentId = null);
      }
    }
  }

  // =========================================================
  // ACCEPT CONFIRMATION
  // =========================================================

  Future<void> confirmAcceptPayment(int paymentId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Accept Payment"),
        content: const Text(
          "Have you verified the payment and its submitted proof?",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: successColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Accept"),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await reviewPayment(
        paymentId: paymentId,
        status: "Accepted",
      );
    }
  }

  // =========================================================
  // REJECT PAYMENT DIALOG
  // =========================================================

  Future<void> rejectPayment(int paymentId) async {
    final controller = TextEditingController();

    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Reject Payment"),
        content: TextField(
          controller: controller,
          maxLines: 3,
          maxLength: 500,
          decoration: InputDecoration(
            hintText: "Enter rejection reason...",
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: dangerColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              if (controller.text.trim().isEmpty) {
                _showMessage(
                  "Rejection reason is required.",
                  isError: true,
                );
                return;
              }

              Navigator.pop(context, controller.text.trim());
            },
            child: const Text("Reject"),
          ),
        ],
      ),
    );

    // The dialog still uses the controller while it closes, so it is not disposed here.

    if (reason != null && reason.trim().isNotEmpty) {
      await reviewPayment(
        paymentId: paymentId,
        status: "Rejected",
        rejectionReason: reason,
      );
    }
  }

  // =========================================================
  // STATUS BADGE
  // =========================================================

  Widget _statusBadge(String status) {
    Color color;
    Color background;
    IconData icon;

    switch (status.toLowerCase()) {
      case "accepted":
        color = successColor;
        background = const Color(0xFFE7F6EF);
        icon = Icons.check_circle;
        break;

      case "pending":
        color = warningColor;
        background = const Color(0xFFFFF5E5);
        icon = Icons.access_time;
        break;

      case "rejected":
        color = dangerColor;
        background = const Color(0xFFFDECEC);
        icon = Icons.cancel;
        break;

      default:
        color = secondaryTextColor;
        background = const Color(0xFFF0F2F4);
        icon = Icons.info_outline;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            status,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // BANK ACCOUNT CARD
  // =========================================================

  Widget _accountCard() {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEDF0F2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  "My Payment Account",
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
              ),
              IconButton(
                onPressed: fetchPaymentAccount,
                icon: const Icon(
                  Icons.refresh,
                  color: primaryColor,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          if (isAccountLoading)
            const Center(
              child: CircularProgressIndicator(
                color: primaryColor,
              ),
            )
          else if (paymentAccount == null)
            Column(
              children: [
                const Icon(
                  Icons.account_balance_outlined,
                  size: 45,
                  color: secondaryTextColor,
                ),
                const SizedBox(height: 8),
                const Text(
                  "No payment account added yet.",
                  style: TextStyle(color: secondaryTextColor),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: openAccountDialog,
                  icon: const Icon(Icons.add),
                  label: const Text("Add Account"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            )
          else
            Column(
              children: [
                _accountDetail(
                  "Account Type",
                  paymentAccount!["accountType"]?.toString() ?? "N/A",
                ),
                _accountDetail(
                  "Bank / Wallet",
                  paymentAccount!["bankName"]?.toString() ?? "N/A",
                ),
                _accountDetail(
                  "Account Holder",
                  paymentAccount!["accountHolderName"]?.toString() ?? "N/A",
                ),
                _accountDetail(
                  "Account Number",
                  paymentAccount!["accountNumber"]?.toString() ?? "N/A",
                ),

                const SizedBox(height: 14),

                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: openAccountDialog,
                        icon: const Icon(Icons.edit, size: 17),
                        label: const Text("Edit Account"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: isDeletingAccount
                            ? null
                            : deletePaymentAccount,
                        icon: isDeletingAccount
                            ? const SizedBox(
                                height: 16,
                                width: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.delete_outline,
                                size: 17,
                              ),
                        label: const Text("Deactivate"),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: dangerColor,
                          side: const BorderSide(
                            color: dangerColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _accountDetail(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: secondaryTextColor,
                fontSize: 12,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: textColor,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // PAYMENT CARD
  // =========================================================

  Widget _paymentCard(dynamic rawItem) {
    if (rawItem is! Map) return const SizedBox.shrink();

    final Map item = rawItem;

    final int paymentId = _toInt(
      _read(item, ["paymentId", "PaymentId"]),
    );

    final String studentName =
        _read(item, ["studentName", "StudentName", "student", "Student"])
                ?.toString() ??
            "Unknown Student";

    // Set when the payment is for a study group fee.
    final String? groupName = _read(item, ["groupName"])?.toString();

    final double amount = _toDouble(
      _read(item, ["amount", "Amount"]),
    );

    final String status =
        _read(item, ["paymentStatus", "PaymentStatus"])?.toString() ??
            "Pending";

    final String paymentType =
        _read(item, ["paymentType", "PaymentType"])?.toString() ??
            "N/A";

    final String transactionReference =
        _read(item, ["transactionReference", "TransactionReference"])
                ?.toString() ??
            "N/A";

    final String paymentDate =
        _read(item, ["paymentDate", "PaymentDate"])
                ?.toString()
                .split("T")
                .first ??
            "N/A";

    final String proofPath =
        _read(item, ["paymentProofPath", "PaymentProofPath"])
                ?.toString() ??
            "";

    final String rejectionReason =
        _read(item, ["rejectionReason", "RejectionReason"])
                ?.toString() ??
            "";

    final String bankName =
        _read(item, ["paidToBankName", "PaidToBankName"])
                ?.toString() ??
            "N/A";

    final String accountNumber =
        _read(item, ["paidToAccountNumber", "PaidToAccountNumber"])
                ?.toString() ??
            "N/A";

    final bool isPending = status.toLowerCase() == "pending";
    final bool isReviewing = reviewingPaymentId == paymentId;

    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEDF0F2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.025),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                backgroundColor: Color(0xFFE8F5F2),
                child: Icon(
                  Icons.person,
                  color: primaryColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  groupName == null ? studentName : "$studentName\nStudy group: $groupName",
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: textColor,
                  ),
                ),
              ),
              Text(
                "Rs. ${_formatAmount(amount)}",
                style: const TextStyle(
                  color: primaryColor,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ],
          ),

          const SizedBox(height: 15),
          const Divider(),
          const SizedBox(height: 10),

          _accountDetail("Payment Type", paymentType),
          _accountDetail("Transaction Date", paymentDate),
          _accountDetail("Transaction Reference", transactionReference),
          _accountDetail("Paid To Bank", bankName),
          _accountDetail("Paid To Account", accountNumber),

          const SizedBox(height: 12),

          if (proofPath.isNotEmpty)
            InkWell(
              onTap: () => _showProofPreview(proofPath),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5F2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.image_outlined, color: primaryColor, size: 19),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "View uploaded payment proof",
                        style: TextStyle(fontSize: 12, color: textColor),
                      ),
                    ),
                    Icon(Icons.open_in_full, size: 16, color: primaryColor),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 12),

          Row(
            children: [
              const Text(
                "Payment Status: ",
                style: TextStyle(
                  color: secondaryTextColor,
                  fontSize: 12,
                ),
              ),
              _statusBadge(status),
            ],
          ),

          if (status.toLowerCase() == "rejected" &&
              rejectionReason.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFDECEC),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                "Rejection Reason: $rejectionReason",
                style: const TextStyle(
                  color: dangerColor,
                  fontSize: 12,
                ),
              ),
            ),
          ],

          if (isPending) ...[
            const SizedBox(height: 16),

            if (isReviewing)
              const Center(
                child: CircularProgressIndicator(
                  color: primaryColor,
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: reviewingPaymentId != null
                          ? null
                          : () => confirmAcceptPayment(paymentId),
                      icon: const Icon(
                        Icons.check_circle_outline,
                        size: 18,
                      ),
                      label: const Text("Accept"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: successColor,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: reviewingPaymentId != null
                          ? null
                          : () => rejectPayment(paymentId),
                      icon: const Icon(
                        Icons.cancel_outlined,
                        size: 18,
                      ),
                      label: const Text("Reject"),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: dangerColor,
                        side: const BorderSide(
                          color: dangerColor,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  // =========================================================
  // SUMMARY CARD
  // =========================================================

  Widget _summaryCard({
    required String title,
    required double amount,
    required IconData icon,
    required Color color,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFEDF0F2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 25),
          const SizedBox(height: 13),
          Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              color: secondaryTextColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              "Rs. ${_formatAmount(amount)}",
              style: TextStyle(
                fontSize: 19,
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 10,
              color: secondaryTextColor,
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // EMPTY STATE
  // =========================================================

  Widget _emptyState() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 45),
      child: Center(
        child: Column(
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 55,
              color: secondaryTextColor,
            ),
            SizedBox(height: 12),
            Text(
              "No Payment Submissions",
              style: TextStyle(
                color: textColor,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 7),
            Text(
              "There are no payment records available.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: secondaryTextColor,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================
  // BUILD
  // =========================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new,
            color: textColor,
            size: 19,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Container(
              height: 38,
              width: 38,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F5F2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Image.asset(
                "assets/images/logo.png",
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.school,
                  color: primaryColor,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "House of Tutor",
                  style: TextStyle(
                    color: textColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  "Tutor Dashboard",
                  style: TextStyle(
                    color: secondaryTextColor,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () {
              fetchPayments();
              fetchPaymentAccount();
            },
            icon: const Icon(
              Icons.refresh,
              color: primaryColor,
            ),
          ),
        ],
      ),

      body: SafeArea(
        child: isLoading
            ? const Center(
                child: CircularProgressIndicator(
                  color: primaryColor,
                ),
              )
            : RefreshIndicator(
                color: primaryColor,
                onRefresh: () async {
                  await fetchPayments(showLoader: false);
                  await fetchPaymentAccount();
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(17),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Payment Overview",
                        style: TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        "Manage your bank account and student payments.",
                        style: TextStyle(
                          color: secondaryTextColor,
                          fontSize: 12,
                        ),
                      ),

                      const SizedBox(height: 22),

                      // BANK ACCOUNT MANAGEMENT
                      _accountCard(),

                      const SizedBox(height: 24),

                      // SUMMARY
                      Row(
                        children: [
                          Expanded(
                            child: _summaryCard(
                              title: "Total Collected",
                              amount: totalCollected,
                              icon: Icons.account_balance_wallet,
                              color: successColor,
                              subtitle: "Accepted payments",
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _summaryCard(
                              title: "Pending Clearance",
                              amount: pendingClearance,
                              icon: Icons.pending_actions,
                              color: warningColor,
                              subtitle: "Awaiting review",
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 27),

                      // PAYMENT LIST HEADER
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              "Payment Submissions",
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: textColor,
                              ),
                            ),
                          ),
                          Text(
                            "${displayedPayments.length} Records",
                            style: const TextStyle(
                              fontSize: 11,
                              color: secondaryTextColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: Text(
                              'Pending (${paymentList.where(_isPendingPayment).length})',
                            ),
                            selected: !showPaymentHistory,
                            onSelected: (_) => setState(() => showPaymentHistory = false),
                          ),
                          ChoiceChip(
                            label: Text(
                              'History (${paymentList.where((item) => !_isPendingPayment(item)).length})',
                            ),
                            selected: showPaymentHistory,
                            onSelected: (_) => setState(() => showPaymentHistory = true),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      if (displayedPayments.isEmpty)
                        _emptyState()
                      else
                        ...displayedPayments.map(
                          (item) => _paymentCard(item),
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
// import 'package:house_of_tutor/services/api_client.dart';

// class TutorPayment extends StatefulWidget {
//   const TutorPayment({super.key});

//   @override
//   State<TutorPayment> createState() => _TutorPaymentState();
// }

// class _TutorPaymentState extends State<TutorPayment> {
//   // =========================================================
//   // COLORS
//   // =========================================================

//   static const Color primaryColor = Color(0xFF1E8E7E);
//   static const Color backgroundColor = Color(0xFFF4F7F9);
//   static const Color textColor = Color(0xFF263238);
//   static const Color secondaryTextColor = Color(0xFF78909C);
//   static const Color successColor = Color(0xFF15966B);
//   static const Color warningColor = Color(0xFFE69A28);
//   static const Color dangerColor = Color(0xFFE05252);

//   // =========================================================
//   // STATE VARIABLES
//   // =========================================================

//   bool isLoading = false;

//   List<dynamic> paymentList = [];

//   double totalCollected = 0;

//   // Individual payment update loading
//   int? updatingPaymentId;

//   @override
//   void initState() {
//     super.initState();
//     fetchPayments();
//   }

//   // =========================================================
//   // SAFE CONVERSIONS
//   // =========================================================

//   double _toDouble(dynamic value) {
//     if (value == null) return 0;

//     if (value is num) {
//       return value.toDouble();
//     }

//     return double.tryParse(
//           value.toString().replaceAll(',', '').trim(),
//         ) ??
//         0;
//   }

//   int _toInt(dynamic value) {
//     if (value is int) return value;
//     if (value is num) return value.toInt();

//     return int.tryParse(value?.toString() ?? "") ?? 0;
//   }

//   // Reads the first available key from a payment item.
//   dynamic _read(Map item, List<String> keys) {
//     for (final key in keys) {
//       if (item.containsKey(key) && item[key] != null) {
//         return item[key];
//       }
//     }
//     return null;
//   }

//   // =========================================================
//   // FORMAT AMOUNT
//   // =========================================================

//   String _formatAmount(double amount) {
//     return amount.toStringAsFixed(0).replaceAllMapped(
//       RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
//       (match) => '${match[1]},',
//     );
//   }

//   // =========================================================
//   // SNACKBARS
//   // =========================================================

//   void _showMessage(String message, {bool isError = false}) {
//     if (!mounted) return;

//     ScaffoldMessenger.of(context)
//       ..hideCurrentSnackBar()
//       ..showSnackBar(
//         SnackBar(
//           content: Text(message),
//           backgroundColor: isError ? dangerColor : successColor,
//           behavior: SnackBarBehavior.floating,
//         ),
//       );
//   }

//   // =========================================================
//   // FETCH PAYMENT LIST API
//   // GET /api/Tutor/payment-list
//   // =========================================================

//   Future<void> fetchPayments({bool showLoader = true}) async {
//     if (!mounted) return;

//     if (showLoader) {
//       setState(() {
//         isLoading = true;
//       });
//     }

//     try {
//       final response = await ApiClient.get(
//         "/api/Tutor/payment-list",
//       );

//       if (response.statusCode == 200) {
//         final decoded = jsonDecode(response.body);

//         if (decoded is Map) {
//           final dynamic rawPayments =
//               decoded["payments"] ?? decoded["Payments"];

//           final List<dynamic> payments =
//               rawPayments is List ? rawPayments : [];

//           // Received payments are excluded by the backend, so
//           // totalCollected must come directly from the backend.
//           final double collected = _toDouble(
//             decoded["totalCollected"] ?? decoded["TotalCollected"],
//           );

//           if (!mounted) return;

//           setState(() {
//             paymentList = payments;
//             totalCollected = collected;
//           });
//         } else {
//           throw Exception("Invalid payment response format");
//         }
//       } else {
//         throw Exception(
//           "Failed to load payments (${response.statusCode})",
//         );
//       }
//     } catch (e) {
//       _showMessage("Unable to load payments: $e", isError: true);
//     } finally {
//       if (mounted && showLoader) {
//         setState(() {
//           isLoading = false;
//         });
//       }
//     }
//   }

//   // =========================================================
//   // UPDATE PAYMENT STATUS API
//   // PUT /api/Tutor/payment-status
//   // =========================================================

//   Future<void> updatePaymentStatus(
//     int paymentId,
//     String status,
//   ) async {
//     if (updatingPaymentId != null || !mounted) return;

//     setState(() {
//       updatingPaymentId = paymentId;
//     });

//     try {
//       final response = await ApiClient.put(
//         "/api/Tutor/payment-status",
//         {
//           "paymentId": paymentId,
//           "status": status,
//         },
//       );

//       if (response.statusCode == 200) {
//         _showMessage(
//           status == "Received"
//               ? "Payment marked as received successfully."
//               : "Payment marked as not received.",
//         );

//         // Refresh the list. If the status becomes Received, the
//         // backend removes that payment from the list and adds its
//         // amount to totalCollected.
//         await fetchPayments(showLoader: false);
//       } else {
//         String message = "Failed to update payment status.";

//         try {
//           final decoded = jsonDecode(response.body);

//           if (decoded is Map && decoded["message"] != null) {
//             message = decoded["message"].toString();
//           }
//         } catch (_) {
//           if (response.body.trim().isNotEmpty) {
//             message = response.body.trim();
//           }
//         }

//         throw Exception(message);
//       }
//     } catch (e) {
//       _showMessage(
//         e.toString().replaceFirst("Exception: ", ""),
//         isError: true,
//       );
//     } finally {
//       if (mounted) {
//         setState(() {
//           updatingPaymentId = null;
//         });
//       }
//     }
//   }

//   // =========================================================
//   // CALCULATE PENDING CLEARANCE
//   // =========================================================

//   double _calculatePendingClearance() {
//     double total = 0;

//     for (final item in paymentList) {
//       if (item is! Map) continue;

//       total += _toDouble(_read(item, ["amount", "Amount"]));
//     }

//     return total;
//   }

//   // =========================================================
//   // CONFIRMATION DIALOG
//   // =========================================================

//   Future<void> _confirmPaymentStatus(
//     int paymentId,
//     String status,
//     String studentName,
//   ) async {
//     if (paymentId <= 0) {
//       _showMessage("Invalid payment ID.", isError: true);
//       return;
//     }

//     final bool isReceived = status == "Received";

//     final bool? confirmed = await showDialog<bool>(
//       context: context,
//       builder: (dialogContext) {
//         return AlertDialog(
//           insetPadding: const EdgeInsets.symmetric(
//             horizontal: 16,
//             vertical: 24,
//           ),
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(20),
//           ),
//           title: Row(
//             children: [
//               Icon(
//                 isReceived
//                     ? Icons.check_circle_outline
//                     : Icons.info_outline,
//                 color: isReceived ? successColor : dangerColor,
//               ),
//               const SizedBox(width: 10),
//               Expanded(
//                 child: Text(
//                   isReceived
//                       ? "Confirm Payment"
//                       : "Update Payment",
//                   maxLines: 1,
//                   overflow: TextOverflow.ellipsis,
//                   style: const TextStyle(
//                     fontSize: 18,
//                     fontWeight: FontWeight.bold,
//                   ),
//                 ),
//               ),
//             ],
//           ),
//           content: Text(
//             isReceived
//                 ? "Have you received the payment from $studentName?"
//                 : "Are you sure you have not received the payment from $studentName?",
//             style: const TextStyle(
//               fontSize: 14,
//               height: 1.5,
//               color: secondaryTextColor,
//             ),
//           ),
//           actions: [
//             TextButton(
//               onPressed: () {
//                 Navigator.pop(dialogContext, false);
//               },
//               child: const Text(
//                 "Cancel",
//                 style: TextStyle(color: secondaryTextColor),
//               ),
//             ),
//             ElevatedButton(
//               style: ElevatedButton.styleFrom(
//                 backgroundColor:
//                     isReceived ? successColor : dangerColor,
//                 foregroundColor: Colors.white,
//                 elevation: 0,
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//               ),
//               onPressed: () {
//                 Navigator.pop(dialogContext, true);
//               },
//               child: Text(
//                 isReceived ? "Yes, Received" : "Confirm",
//               ),
//             ),
//           ],
//         );
//       },
//     );

//     if (confirmed == true && mounted) {
//       // Let the dialog finish closing before updating the screen.
//       await Future.delayed(const Duration(milliseconds: 250));

//       if (!mounted) return;

//       await updatePaymentStatus(paymentId, status);
//     }
//   }

//   // =========================================================
//   // PAYMENT STATUS BADGE
//   // =========================================================

//   Widget _statusBadge(String status) {
//     Color color;
//     Color background;
//     IconData icon;

//     final String value = status.toLowerCase();

//     if (value == "received") {
//       color = successColor;
//       background = const Color(0xFFE7F6EF);
//       icon = Icons.check_circle;
//     } else if (value == "sent") {
//       color = primaryColor;
//       background = const Color(0xFFE8F5F2);
//       icon = Icons.send_rounded;
//     } else if (value == "pending") {
//       color = warningColor;
//       background = const Color(0xFFFFF5E5);
//       icon = Icons.access_time_rounded;
//     } else {
//       color = dangerColor;
//       background = const Color(0xFFFDECEC);
//       icon = Icons.error_outline;
//     }

//     return Container(
//       padding: const EdgeInsets.symmetric(
//         horizontal: 10,
//         vertical: 7,
//       ),
//       decoration: BoxDecoration(
//         color: background,
//         borderRadius: BorderRadius.circular(20),
//       ),
//       child: Row(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Icon(
//             icon,
//             size: 12,
//             color: color,
//           ),
//           const SizedBox(width: 5),
//           Flexible(
//             child: Text(
//               status,
//               maxLines: 1,
//               overflow: TextOverflow.ellipsis,
//               style: TextStyle(
//                 color: color,
//                 fontSize: 11,
//                 fontWeight: FontWeight.w700,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // =========================================================
//   // SUMMARY CARD
//   // =========================================================

//   Widget _summaryCard({
//     required String title,
//     required String amount,
//     required IconData icon,
//     required Color color,
//     required String subtitle,
//   }) {
//     return Container(
//       padding: const EdgeInsets.all(16),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(18),
//         border: Border.all(
//           color: const Color(0xFFEDF0F2),
//         ),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.025),
//             blurRadius: 12,
//             offset: const Offset(0, 4),
//           ),
//         ],
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               Container(
//                 height: 38,
//                 width: 38,
//                 decoration: BoxDecoration(
//                   color: color.withOpacity(0.10),
//                   borderRadius: BorderRadius.circular(11),
//                 ),
//                 child: Icon(
//                   icon,
//                   color: color,
//                   size: 20,
//                 ),
//               ),
//               const Spacer(),
//               Icon(
//                 Icons.trending_up_rounded,
//                 color: color.withOpacity(0.7),
//                 size: 18,
//               ),
//             ],
//           ),

//           const SizedBox(height: 16),

//           Text(
//             title,
//             maxLines: 1,
//             overflow: TextOverflow.ellipsis,
//             style: const TextStyle(
//               fontSize: 12,
//               color: secondaryTextColor,
//               fontWeight: FontWeight.w600,
//             ),
//           ),

//           const SizedBox(height: 7),

//           FittedBox(
//             fit: BoxFit.scaleDown,
//             alignment: Alignment.centerLeft,
//             child: Text(
//               "Rs. $amount",
//               style: TextStyle(
//                 fontSize: 21,
//                 fontWeight: FontWeight.w800,
//                 color: color,
//               ),
//             ),
//           ),

//           const SizedBox(height: 5),

//           Text(
//             subtitle,
//             maxLines: 1,
//             overflow: TextOverflow.ellipsis,
//             style: const TextStyle(
//               fontSize: 10,
//               color: secondaryTextColor,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // =========================================================
//   // PAYMENT DETAIL ROW
//   // =========================================================

//   Widget _detailRow({
//     required IconData icon,
//     required String label,
//     required String value,
//   }) {
//     return Row(
//       children: [
//         Icon(
//           icon,
//           size: 16,
//           color: secondaryTextColor,
//         ),

//         const SizedBox(width: 8),

//         Text(
//           label,
//           style: const TextStyle(
//             fontSize: 12,
//             color: secondaryTextColor,
//           ),
//         ),

//         const SizedBox(width: 8),

//         Expanded(
//           child: Text(
//             value,
//             textAlign: TextAlign.end,
//             maxLines: 1,
//             overflow: TextOverflow.ellipsis,
//             style: const TextStyle(
//               fontSize: 12,
//               fontWeight: FontWeight.w600,
//               color: textColor,
//             ),
//           ),
//         ),
//       ],
//     );
//   }

//   // =========================================================
//   // ACTION BUTTON CONTENT (always fits its width)
//   // =========================================================

//   Widget _buttonContent(IconData icon, String label) {
//     return FittedBox(
//       fit: BoxFit.scaleDown,
//       child: Row(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Icon(icon, size: 17),
//           const SizedBox(width: 6),
//           Text(
//             label,
//             style: const TextStyle(
//               fontWeight: FontWeight.w700,
//               fontSize: 12,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // =========================================================
//   // PAYMENT CARD
//   // =========================================================

//   Widget _paymentCard(dynamic rawItem) {
//     if (rawItem is! Map) return const SizedBox.shrink();

//     final Map item = rawItem;

//     final int paymentId = _toInt(
//       _read(item, ["paymentId", "PaymentId", "payment_id"]),
//     );

//     final String studentName =
//         _read(item, ["student", "Student"])?.toString() ??
//             "Unknown Student";

//     final String courseTitle =
//         _read(item, ["course", "Course"])?.toString() ??
//             "Unknown Course";

//     final double amount = _toDouble(
//       _read(item, ["amount", "Amount"]),
//     );

//     final String paymentType =
//         _read(item, ["paymentType", "PaymentType"])?.toString() ??
//             "Full";

//     final String parentStatus =
//         _read(item, ["parentStatus", "ParentStatus"])?.toString() ??
//             "Pending";

//     final String tutorStatus =
//         _read(item, ["tutorStatus", "TutorStatus"])?.toString() ??
//             "Pending";

//     final String paymentDate =
//         _read(item, ["paymentDate", "PaymentDate"])
//                 ?.toString()
//                 .split("T")
//                 .first ??
//             "N/A";

//     final bool isUpdating = updatingPaymentId == paymentId;

//     return Container(
//       margin: const EdgeInsets.only(bottom: 16),
//       padding: const EdgeInsets.all(17),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(19),
//         border: Border.all(
//           color: const Color(0xFFEDF0F2),
//         ),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.025),
//             blurRadius: 12,
//             offset: const Offset(0, 4),
//           ),
//         ],
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           // =================================================
//           // STUDENT AND AMOUNT
//           // =================================================

//           Row(
//             children: [
//               Container(
//                 height: 48,
//                 width: 48,
//                 decoration: BoxDecoration(
//                   color: const Color(0xFFE8F5F2),
//                   borderRadius: BorderRadius.circular(15),
//                 ),
//                 child: const Icon(
//                   Icons.person_rounded,
//                   color: primaryColor,
//                   size: 26,
//                 ),
//               ),

//               const SizedBox(width: 12),

//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       studentName,
//                       maxLines: 1,
//                       overflow: TextOverflow.ellipsis,
//                       style: const TextStyle(
//                         fontSize: 15,
//                         fontWeight: FontWeight.w800,
//                         color: textColor,
//                       ),
//                     ),

//                     const SizedBox(height: 4),

//                     Text(
//                       courseTitle,
//                       maxLines: 1,
//                       overflow: TextOverflow.ellipsis,
//                       style: const TextStyle(
//                         fontSize: 12,
//                         color: secondaryTextColor,
//                       ),
//                     ),
//                   ],
//                 ),
//               ),

//               const SizedBox(width: 8),

//               ConstrainedBox(
//                 constraints: const BoxConstraints(maxWidth: 110),
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.end,
//                   children: [
//                     const Text(
//                       "AMOUNT",
//                       style: TextStyle(
//                         fontSize: 9,
//                         color: secondaryTextColor,
//                         fontWeight: FontWeight.bold,
//                         letterSpacing: 0.7,
//                       ),
//                     ),

//                     const SizedBox(height: 5),

//                     FittedBox(
//                       fit: BoxFit.scaleDown,
//                       alignment: Alignment.centerRight,
//                       child: Text(
//                         "Rs. ${_formatAmount(amount)}",
//                         style: const TextStyle(
//                           fontSize: 15,
//                           color: primaryColor,
//                           fontWeight: FontWeight.w800,
//                         ),
//                       ),
//                     ),
//                   ],
//                 ),
//               ),
//             ],
//           ),

//           const SizedBox(height: 17),

//           const Divider(
//             height: 1,
//             color: Color(0xFFEDF0F2),
//           ),

//           const SizedBox(height: 15),

//           // =================================================
//           // PAYMENT DETAILS
//           // =================================================

//           _detailRow(
//             icon: Icons.payment_rounded,
//             label: "Payment Type",
//             value: paymentType,
//           ),

//           const SizedBox(height: 12),

//           _detailRow(
//             icon: Icons.calendar_month_rounded,
//             label: "Transaction Date",
//             value: paymentDate,
//           ),

//           const SizedBox(height: 17),

//           // =================================================
//           // PAYMENT STATUS
//           // =================================================

//           Row(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     const Text(
//                       "PARENT STATUS",
//                       style: TextStyle(
//                         fontSize: 9,
//                         color: secondaryTextColor,
//                         fontWeight: FontWeight.w800,
//                         letterSpacing: 0.5,
//                       ),
//                     ),

//                     const SizedBox(height: 7),

//                     _statusBadge(parentStatus),
//                   ],
//                 ),
//               ),

//               const SizedBox(width: 8),

//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     const Text(
//                       "YOUR STATUS",
//                       style: TextStyle(
//                         fontSize: 9,
//                         color: secondaryTextColor,
//                         fontWeight: FontWeight.w800,
//                         letterSpacing: 0.5,
//                       ),
//                     ),

//                     const SizedBox(height: 7),

//                     _statusBadge(tutorStatus),
//                   ],
//                 ),
//               ),
//             ],
//           ),

//           const SizedBox(height: 17),

//           // =================================================
//           // ACTION BUTTONS
//           // =================================================

//           if (isUpdating)
//             const Center(
//               child: Padding(
//                 padding: EdgeInsets.symmetric(vertical: 10),
//                 child: SizedBox(
//                   height: 26,
//                   width: 26,
//                   child: CircularProgressIndicator(
//                     color: primaryColor,
//                     strokeWidth: 2.5,
//                   ),
//                 ),
//               ),
//             )
//           else
//             Row(
//               children: [
//                 Expanded(
//                   child: ElevatedButton(
//                     onPressed: updatingPaymentId != null
//                         ? null
//                         : () {
//                             _confirmPaymentStatus(
//                               paymentId,
//                               "Received",
//                               studentName,
//                             );
//                           },
//                     style: ElevatedButton.styleFrom(
//                       backgroundColor: successColor,
//                       foregroundColor: Colors.white,
//                       elevation: 0,
//                       padding: const EdgeInsets.symmetric(
//                         vertical: 13,
//                         horizontal: 6,
//                       ),
//                       shape: RoundedRectangleBorder(
//                         borderRadius: BorderRadius.circular(11),
//                       ),
//                     ),
//                     child: _buttonContent(
//                       Icons.check_circle_outline,
//                       "Received",
//                     ),
//                   ),
//                 ),

//                 const SizedBox(width: 10),

//                 Expanded(
//                   child: OutlinedButton(
//                     onPressed: updatingPaymentId != null
//                         ? null
//                         : () {
//                             _confirmPaymentStatus(
//                               paymentId,
//                               "NotReceived",
//                               studentName,
//                             );
//                           },
//                     style: OutlinedButton.styleFrom(
//                       foregroundColor: dangerColor,
//                       side: const BorderSide(
//                         color: Color(0xFFFFD5D5),
//                       ),
//                       padding: const EdgeInsets.symmetric(
//                         vertical: 13,
//                         horizontal: 6,
//                       ),
//                       shape: RoundedRectangleBorder(
//                         borderRadius: BorderRadius.circular(11),
//                       ),
//                     ),
//                     child: _buttonContent(
//                       Icons.cancel_outlined,
//                       "Not Received",
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//         ],
//       ),
//     );
//   }

//   // =========================================================
//   // EMPTY STATE
//   // =========================================================

//   Widget _emptyState() {
//     return Center(
//       child: Padding(
//         padding: const EdgeInsets.all(25),
//         child: Column(
//           mainAxisAlignment: MainAxisAlignment.center,
//           children: [
//             Container(
//               height: 100,
//               width: 100,
//               decoration: BoxDecoration(
//                 color: const Color(0xFFE8F5F2),
//                 borderRadius: BorderRadius.circular(30),
//               ),
//               child: const Icon(
//                 Icons.account_balance_wallet_outlined,
//                 color: primaryColor,
//                 size: 48,
//               ),
//             ),

//             const SizedBox(height: 22),

//             const Text(
//               "No Pending Payments",
//               style: TextStyle(
//                 fontSize: 18,
//                 fontWeight: FontWeight.w800,
//                 color: textColor,
//               ),
//             ),

//             const SizedBox(height: 9),

//             const Text(
//               "You don't have any payments awaiting confirmation right now.",
//               textAlign: TextAlign.center,
//               style: TextStyle(
//                 fontSize: 13,
//                 height: 1.5,
//                 color: secondaryTextColor,
//               ),
//             ),

//             const SizedBox(height: 20),

//             OutlinedButton.icon(
//               onPressed: () => fetchPayments(),
//               icon: const Icon(Icons.refresh),
//               label: const Text("Refresh"),
//               style: OutlinedButton.styleFrom(
//                 foregroundColor: primaryColor,
//                 side: const BorderSide(color: primaryColor),
//                 shape: RoundedRectangleBorder(
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // =========================================================
//   // BUILD
//   // =========================================================

//   @override
//   Widget build(BuildContext context) {
//     final double pendingClearance = _calculatePendingClearance();

//     return Scaffold(
//       backgroundColor: backgroundColor,

//       // =====================================================
//       // APP BAR
//       // =====================================================

//       appBar: AppBar(
//         backgroundColor: Colors.white,
//         elevation: 0,
//         scrolledUnderElevation: 0,
//         centerTitle: false,

//         leading: IconButton(
//           icon: const Icon(
//             Icons.arrow_back_ios_new_rounded,
//             color: textColor,
//             size: 19,
//           ),
//           onPressed: () => Navigator.pop(context),
//         ),

//         title: Row(
//           children: [
//             // TUTOR LOGO
//             Container(
//               height: 39,
//               width: 39,
//               padding: const EdgeInsets.all(4),
//               decoration: BoxDecoration(
//                 color: const Color(0xFFE8F5F2),
//                 borderRadius: BorderRadius.circular(11),
//               ),
//               child: Image.asset(
//                 'assets/images/logo.png',
//                 fit: BoxFit.contain,
//                 errorBuilder: (context, error, stackTrace) {
//                   return const Icon(
//                     Icons.school_rounded,
//                     color: primaryColor,
//                     size: 25,
//                   );
//                 },
//               ),
//             ),

//             const SizedBox(width: 10),

//             const Flexible(
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 mainAxisSize: MainAxisSize.min,
//                 children: [
//                   Text(
//                     "House of Tutor",
//                     maxLines: 1,
//                     overflow: TextOverflow.ellipsis,
//                     style: TextStyle(
//                       color: textColor,
//                       fontSize: 15,
//                       fontWeight: FontWeight.w800,
//                     ),
//                   ),

//                   SizedBox(height: 2),

//                   Text(
//                     "Tutor Dashboard",
//                     maxLines: 1,
//                     overflow: TextOverflow.ellipsis,
//                     style: TextStyle(
//                       color: secondaryTextColor,
//                       fontSize: 10,
//                       fontWeight: FontWeight.w500,
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//           ],
//         ),

//         actions: [
//           IconButton(
//             onPressed: () => fetchPayments(),
//             icon: const Icon(
//               Icons.refresh_rounded,
//               color: primaryColor,
//             ),
//             tooltip: "Refresh Payments",
//           ),

//           const SizedBox(width: 5),
//         ],
//       ),

//       // =====================================================
//       // BODY
//       // =====================================================

//       body: SafeArea(
//         child: isLoading
//             ? const Center(
//                 child: CircularProgressIndicator(
//                   color: primaryColor,
//                 ),
//               )
//             : RefreshIndicator(
//                 color: primaryColor,
//                 onRefresh: () => fetchPayments(
//                   showLoader: false,
//                 ),
//                 child: SingleChildScrollView(
//                   physics: const AlwaysScrollableScrollPhysics(),
//                   child: Padding(
//                     padding: const EdgeInsets.fromLTRB(
//                       17,
//                       22,
//                       17,
//                       25,
//                     ),
//                     child: Column(
//                       crossAxisAlignment: CrossAxisAlignment.start,
//                       children: [
//                         // =====================================
//                         // PAGE HEADER
//                         // =====================================

//                         Row(
//                           children: [
//                             const Expanded(
//                               child: Column(
//                                 crossAxisAlignment:
//                                     CrossAxisAlignment.start,
//                                 children: [
//                                   Text(
//                                     "Payment Overview",
//                                     style: TextStyle(
//                                       fontSize: 23,
//                                       fontWeight: FontWeight.w800,
//                                       color: textColor,
//                                     ),
//                                   ),

//                                   SizedBox(height: 6),

//                                   Text(
//                                     "Manage your earnings and payments",
//                                     style: TextStyle(
//                                       fontSize: 12,
//                                       color: secondaryTextColor,
//                                     ),
//                                   ),
//                                 ],
//                               ),
//                             ),

//                             const SizedBox(width: 8),

//                             Container(
//                               padding: const EdgeInsets.symmetric(
//                                 horizontal: 11,
//                                 vertical: 8,
//                               ),
//                               decoration: BoxDecoration(
//                                 color: const Color(0xFFE8F5F2),
//                                 borderRadius: BorderRadius.circular(10),
//                               ),
//                               child: Text(
//                                 "${paymentList.length} Records",
//                                 style: const TextStyle(
//                                   fontSize: 11,
//                                   color: primaryColor,
//                                   fontWeight: FontWeight.w800,
//                                 ),
//                               ),
//                             ),
//                           ],
//                         ),

//                         const SizedBox(height: 22),

//                         // =====================================
//                         // SUMMARY CARDS
//                         // =====================================

//                         Row(
//                           children: [
//                             Expanded(
//                               child: _summaryCard(
//                                 title: "Total Collected",
//                                 amount: _formatAmount(
//                                   totalCollected,
//                                 ),
//                                 icon: Icons.account_balance_wallet_rounded,
//                                 color: successColor,
//                                 subtitle: "Successfully received",
//                               ),
//                             ),

//                             const SizedBox(width: 12),

//                             Expanded(
//                               child: _summaryCard(
//                                 title: "Pending Clearance",
//                                 amount: _formatAmount(
//                                   pendingClearance,
//                                 ),
//                                 icon: Icons.pending_actions_rounded,
//                                 color: warningColor,
//                                 subtitle: "Awaiting confirmation",
//                               ),
//                             ),
//                           ],
//                         ),

//                         const SizedBox(height: 27),

//                         // =====================================
//                         // PAYMENT LIST HEADER
//                         // =====================================

//                         Row(
//                           children: [
//                             const Expanded(
//                               child: Text(
//                                 "Payment Records",
//                                 style: TextStyle(
//                                   fontSize: 17,
//                                   fontWeight: FontWeight.w800,
//                                   color: textColor,
//                                 ),
//                               ),
//                             ),

//                             Text(
//                               "${paymentList.length} Pending",
//                               style: const TextStyle(
//                                 fontSize: 11,
//                                 fontWeight: FontWeight.w600,
//                                 color: secondaryTextColor,
//                               ),
//                             ),
//                           ],
//                         ),

//                         const SizedBox(height: 15),

//                         // =====================================
//                         // PAYMENT LIST
//                         // =====================================

//                         if (paymentList.isEmpty)
//                           SizedBox(
//                             height: 340,
//                             child: _emptyState(),
//                           )
//                         else
//                           ...paymentList.map(
//                             (item) => _paymentCard(item),
//                           ),
//                       ],
//                     ),
//                   ),
//                 ),
//               ),
//       ),
//     );
//   }
// }
































// import 'dart:convert';

// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/services/api_client.dart';

// class TutorPayment extends StatefulWidget {
//   const TutorPayment({super.key});

//   @override
//   State<TutorPayment> createState() => _TutorPaymentState();
// }

// class _TutorPaymentState extends State<TutorPayment> {
//   // =========================================================
//   // COLORS
//   // =========================================================

//   static const Color primaryColor = Color(0xFF1E8E7E);
//   static const Color backgroundColor = Color(0xFFF4F7F9);
//   static const Color textColor = Color(0xFF263238);
//   static const Color secondaryTextColor = Color(0xFF78909C);
//   static const Color successColor = Color(0xFF15966B);
//   static const Color warningColor = Color(0xFFE69A28);
//   static const Color dangerColor = Color(0xFFE05252);

//   // =========================================================
//   // STATE
//   // =========================================================

//   bool isLoading = false;
//   bool isAccountLoading = false;
//   bool isSavingAccount = false;
//   bool isDeletingAccount = false;

//   List<dynamic> paymentList = [];

//   Map<String, dynamic>? paymentAccount;

//   int? reviewingPaymentId;

//   double totalCollected = 0;
//   double pendingClearance = 0;

//   // =========================================================
//   // ACCOUNT CONTROLLERS
//   // =========================================================

//   final TextEditingController bankNameController =
//       TextEditingController();

//   final TextEditingController accountHolderController =
//       TextEditingController();

//   final TextEditingController accountNumberController =
//       TextEditingController();

//   String accountType = "Bank";

//   bool get hasAccount => paymentAccount != null;

//   @override
//   void initState() {
//     super.initState();
//     fetchPayments();
//     fetchPaymentAccount();
//   }

//   @override
//   void dispose() {
//     bankNameController.dispose();
//     accountHolderController.dispose();
//     accountNumberController.dispose();
//     super.dispose();
//   }

//   // =========================================================
//   // SAFE CONVERSIONS
//   // =========================================================

//   double _toDouble(dynamic value) {
//     if (value == null) return 0;
//     if (value is num) return value.toDouble();

//     return double.tryParse(
//           value.toString().replaceAll(',', '').trim(),
//         ) ??
//         0;
//   }

//   int _toInt(dynamic value) {
//     if (value is int) return value;
//     if (value is num) return value.toInt();

//     return int.tryParse(value?.toString() ?? "") ?? 0;
//   }

//   dynamic _read(Map item, List<String> keys) {
//     for (final key in keys) {
//       if (item.containsKey(key) && item[key] != null) {
//         return item[key];
//       }
//     }
//     return null;
//   }

//   String _formatAmount(double amount) {
//     return amount.toStringAsFixed(0).replaceAllMapped(
//       RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
//       (match) => '${match[1]},',
//     );
//   }

//   String _responseMessage(String body, String fallback) {
//     try {
//       final decoded = jsonDecode(body);

//       if (decoded is Map) {
//         return (decoded["message"] ??
//                 decoded["Message"] ??
//                 fallback)
//             .toString();
//       }
//     } catch (_) {}

//     return body.trim().isNotEmpty ? body : fallback;
//   }

//   void _showMessage(String message, {bool isError = false}) {
//     if (!mounted) return;

//     ScaffoldMessenger.of(context)
//       ..hideCurrentSnackBar()
//       ..showSnackBar(
//         SnackBar(
//           content: Text(message),
//           backgroundColor: isError ? dangerColor : successColor,
//           behavior: SnackBarBehavior.floating,
//         ),
//       );
//   }

//   // =========================================================
//   // FETCH PAYMENT SUBMISSIONS
//   // GET /api/Tutor/payment-submissions
//   // =========================================================

//   Future<void> fetchPayments({bool showLoader = true}) async {
//     if (!mounted) return;

//     if (showLoader) {
//       setState(() => isLoading = true);
//     }

//     try {
//       final response = await ApiClient.get(
//         "/api/Tutor/payment-submissions",
//       );

//       if (response.statusCode == 200) {
//         final decoded = jsonDecode(response.body);

//         if (decoded is! Map) {
//           throw Exception("Invalid payment response.");
//         }

//         final rawPayments = decoded["payments"] ??
//             decoded["Payments"];

//         final List<dynamic> payments =
//             rawPayments is List ? rawPayments : [];

//         double collected = 0;
//         double pending = 0;

//         for (final item in payments) {
//           if (item is! Map) continue;

//           final amount = _toDouble(
//             _read(item, ["amount", "Amount"]),
//           );

//           final status = _read(
//             item,
//             ["paymentStatus", "PaymentStatus"],
//           )?.toString().toLowerCase() ?? "";

//           if (status == "accepted") {
//             collected += amount;
//           } else if (status == "pending") {
//             pending += amount;
//           }
//         }

//         if (!mounted) return;

//         setState(() {
//           paymentList = payments;
//           totalCollected = collected;
//           pendingClearance = pending;
//         });
//       } else {
//         throw Exception(
//           _responseMessage(
//             response.body,
//             "Failed to load payments.",
//           ),
//         );
//       }
//     } catch (e) {
//       _showMessage(
//         "Unable to load payments: ${e.toString().replaceFirst('Exception: ', '')}",
//         isError: true,
//       );
//     } finally {
//       if (mounted && showLoader) {
//         setState(() => isLoading = false);
//       }
//     }
//   }

//   // =========================================================
//   // FETCH BANK ACCOUNT
//   // GET /api/Tutor/my-payment-account
//   // =========================================================

//   Future<void> fetchPaymentAccount() async {
//     if (!mounted) return;

//     setState(() => isAccountLoading = true);

//     try {
//       final response = await ApiClient.get(
//         "/api/Tutor/my-payment-account",
//       );

//       if (response.statusCode == 200) {
//         final decoded = jsonDecode(response.body);

//         if (decoded is Map) {
//           final account = Map<String, dynamic>.from(decoded);

//           if (!mounted) return;

//           setState(() {
//             paymentAccount = account;

//             bankNameController.text =
//                 account["bankName"]?.toString() ?? "";

//             accountHolderController.text =
//                 account["accountHolderName"]?.toString() ?? "";

//             accountNumberController.text =
//                 account["accountNumber"]?.toString() ?? "";

//             accountType =
//                 account["accountType"]?.toString() ?? "Bank";
//           });
//         }
//       } else if (response.statusCode == 404) {
//         if (!mounted) return;

//         setState(() {
//           paymentAccount = null;
//           bankNameController.clear();
//           accountHolderController.clear();
//           accountNumberController.clear();
//           accountType = "Bank";
//         });
//       } else {
//         throw Exception(
//           _responseMessage(
//             response.body,
//             "Unable to load bank account.",
//           ),
//         );
//       }
//     } catch (e) {
//       _showMessage(
//         "Account loading failed: ${e.toString().replaceFirst('Exception: ', '')}",
//         isError: true,
//       );
//     } finally {
//       if (mounted) {
//         setState(() => isAccountLoading = false);
//       }
//     }
//   }

//   // =========================================================
//   // SAVE / UPDATE BANK ACCOUNT
//   //
//   // POST /api/Tutor/save-payment-account
//   // PUT  /api/Tutor/update-payment-account
//   // =========================================================

//   Future<void> savePaymentAccount() async {
//     final bankName = bankNameController.text.trim();
//     final holderName = accountHolderController.text.trim();
//     final accountNumber = accountNumberController.text.trim();

//     if (bankName.isEmpty ||
//         holderName.isEmpty ||
//         accountNumber.isEmpty) {
//       _showMessage(
//         "Please fill all bank account fields.",
//         isError: true,
//       );
//       return;
//     }

//     setState(() => isSavingAccount = true);

//     try {
//       final body = {
//         "bankName": bankName,
//         "accountHolderName": holderName,
//         "accountNumber": accountNumber,
//         "accountType": accountType,
//       };

//       final response = hasAccount
//           ? await ApiClient.put(
//               "/api/Tutor/update-payment-account",
//               body,
//             )
//           : await ApiClient.post(
//               "/api/Tutor/save-payment-account",
//               body,
//             );

//       if (response.statusCode == 200) {
//         _showMessage(
//           hasAccount
//               ? "Bank account updated successfully."
//               : "Bank account added successfully.",
//         );

//         if (mounted) Navigator.pop(context);

//         await fetchPaymentAccount();
//       } else {
//         throw Exception(
//           _responseMessage(
//             response.body,
//             "Unable to save bank account.",
//           ),
//         );
//       }
//     } catch (e) {
//       _showMessage(
//         e.toString().replaceFirst("Exception: ", ""),
//         isError: true,
//       );
//     } finally {
//       if (mounted) {
//         setState(() => isSavingAccount = false);
//       }
//     }
//   }

//   // =========================================================
//   // DELETE / DEACTIVATE BANK ACCOUNT
//   // DELETE /api/Tutor/delete-payment-account
//   // =========================================================

//   Future<void> deletePaymentAccount() async {
//     final confirmed = await showDialog<bool>(
//       context: context,
//       builder: (context) => AlertDialog(
//         title: const Text("Deactivate Account"),
//         content: const Text(
//           "Are you sure you want to deactivate your payment account?",
//         ),
//         actions: [
//           TextButton(
//             onPressed: () => Navigator.pop(context, false),
//             child: const Text("Cancel"),
//           ),
//           ElevatedButton(
//             style: ElevatedButton.styleFrom(
//               backgroundColor: dangerColor,
//               foregroundColor: Colors.white,
//             ),
//             onPressed: () => Navigator.pop(context, true),
//             child: const Text("Deactivate"),
//           ),
//         ],
//       ),
//     );

//     if (confirmed != true) return;

//     setState(() => isDeletingAccount = true);

//     try {
//       final response = await ApiClient.delete(
//         "/api/Tutor/delete-payment-account",
//       );

//       if (response.statusCode == 200) {
//         setState(() {
//           paymentAccount = null;
//           bankNameController.clear();
//           accountHolderController.clear();
//           accountNumberController.clear();
//           accountType = "Bank";
//         });

//         _showMessage("Payment account deactivated successfully.");
//       } else {
//         throw Exception(
//           _responseMessage(
//             response.body,
//             "Unable to deactivate account.",
//           ),
//         );
//       }
//     } catch (e) {
//       _showMessage(
//         e.toString().replaceFirst("Exception: ", ""),
//         isError: true,
//       );
//     } finally {
//       if (mounted) {
//         setState(() => isDeletingAccount = false);
//       }
//     }
//   }

//   // =========================================================
//   // ACCOUNT FORM DIALOG
//   // =========================================================

//   void openAccountDialog() {
//     if (paymentAccount == null) {
//       bankNameController.clear();
//       accountHolderController.clear();
//       accountNumberController.clear();
//       accountType = "Bank";
//     }

//     showDialog(
//       context: context,
//       barrierDismissible: !isSavingAccount,
//       builder: (dialogContext) {
//         return StatefulBuilder(
//           builder: (context, setDialogState) {
//             return AlertDialog(
//               insetPadding: const EdgeInsets.symmetric(horizontal: 18),
//               shape: RoundedRectangleBorder(
//                 borderRadius: BorderRadius.circular(20),
//               ),
//               title: Text(
//                 hasAccount
//                     ? "Update Payment Account"
//                     : "Add Payment Account",
//                 style: const TextStyle(
//                   fontWeight: FontWeight.bold,
//                   fontSize: 18,
//                 ),
//               ),
//               content: SingleChildScrollView(
//                 child: Column(
//                   mainAxisSize: MainAxisSize.min,
//                   children: [
//                     _accountTextField(
//                       controller: bankNameController,
//                       label: "Bank / Wallet Name",
//                       icon: Icons.account_balance,
//                     ),
//                     const SizedBox(height: 13),

//                     _accountTextField(
//                       controller: accountHolderController,
//                       label: "Account Holder Name",
//                       icon: Icons.person_outline,
//                     ),
//                     const SizedBox(height: 13),

//                     _accountTextField(
//                       controller: accountNumberController,
//                       label: "Account Number",
//                       icon: Icons.numbers,
//                       keyboardType: TextInputType.number,
//                     ),
//                     const SizedBox(height: 13),

//                     DropdownButtonFormField<String>(
//                       value: accountType,
//                       decoration: InputDecoration(
//                         labelText: "Account Type",
//                         prefixIcon: const Icon(Icons.wallet_outlined),
//                         border: OutlineInputBorder(
//                           borderRadius: BorderRadius.circular(12),
//                         ),
//                       ),
//                       items: const [
//                         DropdownMenuItem(
//                           value: "Bank",
//                           child: Text("Bank"),
//                         ),
//                         DropdownMenuItem(
//                           value: "MobileWallet",
//                           child: Text("Mobile Wallet"),
//                         ),
//                       ],
//                       onChanged: (value) {
//                         if (value != null) {
//                           setDialogState(() {
//                             accountType = value;
//                           });
//                         }
//                       },
//                     ),
//                   ],
//                 ),
//               ),
//               actions: [
//                 TextButton(
//                   onPressed: isSavingAccount
//                       ? null
//                       : () => Navigator.pop(dialogContext),
//                   child: const Text("Cancel"),
//                 ),
//                 ElevatedButton(
//                   style: ElevatedButton.styleFrom(
//                     backgroundColor: primaryColor,
//                     foregroundColor: Colors.white,
//                   ),
//                   onPressed: isSavingAccount
//                       ? null
//                       : savePaymentAccount,
//                   child: isSavingAccount
//                       ? const SizedBox(
//                           height: 18,
//                           width: 18,
//                           child: CircularProgressIndicator(
//                             color: Colors.white,
//                             strokeWidth: 2,
//                           ),
//                         )
//                       : Text(hasAccount ? "Update" : "Save"),
//                 ),
//               ],
//             );
//           },
//         );
//       },
//     );
//   }

//   Widget _accountTextField({
//     required TextEditingController controller,
//     required String label,
//     required IconData icon,
//     TextInputType keyboardType = TextInputType.text,
//   }) {
//     return TextField(
//       controller: controller,
//       keyboardType: keyboardType,
//       decoration: InputDecoration(
//         labelText: label,
//         prefixIcon: Icon(icon, color: primaryColor),
//         border: OutlineInputBorder(
//           borderRadius: BorderRadius.circular(12),
//         ),
//       ),
//     );
//   }

//   // =========================================================
//   // REVIEW PAYMENT
//   // PUT /api/Tutor/review-payment
//   // =========================================================

//   Future<void> reviewPayment({
//     required int paymentId,
//     required String status,
//     String? rejectionReason,
//   }) async {
//     if (reviewingPaymentId != null) return;

//     setState(() => reviewingPaymentId = paymentId);

//     try {
//       final response = await ApiClient.put(
//         "/api/Tutor/review-payment",
//         {
//           "paymentId": paymentId,
//           "status": status,
//           "rejectionReason": rejectionReason,
//         },
//       );

//       if (response.statusCode == 200) {
//         _showMessage(
//           status == "Accepted"
//               ? "Payment accepted successfully."
//               : "Payment rejected successfully.",
//         );

//         await fetchPayments(showLoader: false);
//       } else {
//         throw Exception(
//           _responseMessage(
//             response.body,
//             "Unable to review payment.",
//           ),
//         );
//       }
//     } catch (e) {
//       _showMessage(
//         e.toString().replaceFirst("Exception: ", ""),
//         isError: true,
//       );
//     } finally {
//       if (mounted) {
//         setState(() => reviewingPaymentId = null);
//       }
//     }
//   }

//   // =========================================================
//   // ACCEPT CONFIRMATION
//   // =========================================================

//   Future<void> confirmAcceptPayment(int paymentId) async {
//     final confirmed = await showDialog<bool>(
//       context: context,
//       builder: (context) => AlertDialog(
//         title: const Text("Accept Payment"),
//         content: const Text(
//           "Have you verified the payment and its submitted proof?",
//         ),
//         actions: [
//           TextButton(
//             onPressed: () => Navigator.pop(context, false),
//             child: const Text("Cancel"),
//           ),
//           ElevatedButton(
//             style: ElevatedButton.styleFrom(
//               backgroundColor: successColor,
//               foregroundColor: Colors.white,
//             ),
//             onPressed: () => Navigator.pop(context, true),
//             child: const Text("Accept"),
//           ),
//         ],
//       ),
//     );

//     if (confirmed == true) {
//       await reviewPayment(
//         paymentId: paymentId,
//         status: "Accepted",
//       );
//     }
//   }

//   // =========================================================
//   // REJECT PAYMENT DIALOG
//   // =========================================================

//   Future<void> rejectPayment(int paymentId) async {
//     final controller = TextEditingController();

//     final reason = await showDialog<String>(
//       context: context,
//       builder: (context) => AlertDialog(
//         title: const Text("Reject Payment"),
//         content: TextField(
//           controller: controller,
//           maxLines: 3,
//           decoration: InputDecoration(
//             hintText: "Enter rejection reason...",
//             border: OutlineInputBorder(
//               borderRadius: BorderRadius.circular(12),
//             ),
//           ),
//         ),
//         actions: [
//           TextButton(
//             onPressed: () => Navigator.pop(context),
//             child: const Text("Cancel"),
//           ),
//           ElevatedButton(
//             style: ElevatedButton.styleFrom(
//               backgroundColor: dangerColor,
//               foregroundColor: Colors.white,
//             ),
//             onPressed: () {
//               if (controller.text.trim().isEmpty) {
//                 _showMessage(
//                   "Rejection reason is required.",
//                   isError: true,
//                 );
//                 return;
//               }

//               Navigator.pop(context, controller.text.trim());
//             },
//             child: const Text("Reject"),
//           ),
//         ],
//       ),
//     );

//     controller.dispose();

//     if (reason != null && reason.trim().isNotEmpty) {
//       await reviewPayment(
//         paymentId: paymentId,
//         status: "Rejected",
//         rejectionReason: reason,
//       );
//     }
//   }

//   // =========================================================
//   // STATUS BADGE
//   // =========================================================

//   Widget _statusBadge(String status) {
//     Color color;
//     Color background;
//     IconData icon;

//     switch (status.toLowerCase()) {
//       case "accepted":
//         color = successColor;
//         background = const Color(0xFFE7F6EF);
//         icon = Icons.check_circle;
//         break;

//       case "pending":
//         color = warningColor;
//         background = const Color(0xFFFFF5E5);
//         icon = Icons.access_time;
//         break;

//       case "rejected":
//         color = dangerColor;
//         background = const Color(0xFFFDECEC);
//         icon = Icons.cancel;
//         break;

//       default:
//         color = secondaryTextColor;
//         background = const Color(0xFFF0F2F4);
//         icon = Icons.info_outline;
//     }

//     return Container(
//       padding: const EdgeInsets.symmetric(
//         horizontal: 10,
//         vertical: 7,
//       ),
//       decoration: BoxDecoration(
//         color: background,
//         borderRadius: BorderRadius.circular(20),
//       ),
//       child: Row(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Icon(icon, size: 13, color: color),
//           const SizedBox(width: 5),
//           Text(
//             status,
//             style: TextStyle(
//               color: color,
//               fontSize: 11,
//               fontWeight: FontWeight.w700,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // =========================================================
//   // BANK ACCOUNT CARD
//   // =========================================================

//   Widget _accountCard() {
//     return Container(
//       padding: const EdgeInsets.all(17),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(18),
//         border: Border.all(color: const Color(0xFFEDF0F2)),
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               const Expanded(
//                 child: Text(
//                   "My Payment Account",
//                   style: TextStyle(
//                     fontSize: 16,
//                     fontWeight: FontWeight.w800,
//                     color: textColor,
//                   ),
//                 ),
//               ),
//               IconButton(
//                 onPressed: fetchPaymentAccount,
//                 icon: const Icon(
//                   Icons.refresh,
//                   color: primaryColor,
//                 ),
//               ),
//             ],
//           ),

//           const SizedBox(height: 8),

//           if (isAccountLoading)
//             const Center(
//               child: CircularProgressIndicator(
//                 color: primaryColor,
//               ),
//             )
//           else if (paymentAccount == null)
//             Column(
//               children: [
//                 const Icon(
//                   Icons.account_balance_outlined,
//                   size: 45,
//                   color: secondaryTextColor,
//                 ),
//                 const SizedBox(height: 8),
//                 const Text(
//                   "No payment account added yet.",
//                   style: TextStyle(color: secondaryTextColor),
//                 ),
//                 const SizedBox(height: 12),
//                 ElevatedButton.icon(
//                   onPressed: openAccountDialog,
//                   icon: const Icon(Icons.add),
//                   label: const Text("Add Account"),
//                   style: ElevatedButton.styleFrom(
//                     backgroundColor: primaryColor,
//                     foregroundColor: Colors.white,
//                   ),
//                 ),
//               ],
//             )
//           else
//             Column(
//               children: [
//                 _accountDetail(
//                   "Account Type",
//                   paymentAccount!["accountType"]?.toString() ?? "N/A",
//                 ),
//                 _accountDetail(
//                   "Bank / Wallet",
//                   paymentAccount!["bankName"]?.toString() ?? "N/A",
//                 ),
//                 _accountDetail(
//                   "Account Holder",
//                   paymentAccount!["accountHolderName"]?.toString() ?? "N/A",
//                 ),
//                 _accountDetail(
//                   "Account Number",
//                   paymentAccount!["accountNumber"]?.toString() ?? "N/A",
//                 ),

//                 const SizedBox(height: 14),

//                 Row(
//                   children: [
//                     Expanded(
//                       child: ElevatedButton.icon(
//                         onPressed: openAccountDialog,
//                         icon: const Icon(Icons.edit, size: 17),
//                         label: const Text("Edit Account"),
//                         style: ElevatedButton.styleFrom(
//                           backgroundColor: primaryColor,
//                           foregroundColor: Colors.white,
//                         ),
//                       ),
//                     ),
//                     const SizedBox(width: 10),
//                     Expanded(
//                       child: OutlinedButton.icon(
//                         onPressed: isDeletingAccount
//                             ? null
//                             : deletePaymentAccount,
//                         icon: isDeletingAccount
//                             ? const SizedBox(
//                                 height: 16,
//                                 width: 16,
//                                 child: CircularProgressIndicator(
//                                   strokeWidth: 2,
//                                 ),
//                               )
//                             : const Icon(
//                                 Icons.delete_outline,
//                                 size: 17,
//                               ),
//                         label: const Text("Deactivate"),
//                         style: OutlinedButton.styleFrom(
//                           foregroundColor: dangerColor,
//                           side: const BorderSide(
//                             color: dangerColor,
//                           ),
//                         ),
//                       ),
//                     ),
//                   ],
//                 ),
//               ],
//             ),
//         ],
//       ),
//     );
//   }

//   Widget _accountDetail(String label, String value) {
//     return Padding(
//       padding: const EdgeInsets.symmetric(vertical: 7),
//       child: Row(
//         children: [
//           Expanded(
//             child: Text(
//               label,
//               style: const TextStyle(
//                 color: secondaryTextColor,
//                 fontSize: 12,
//               ),
//             ),
//           ),
//           Expanded(
//             child: Text(
//               value,
//               textAlign: TextAlign.end,
//               style: const TextStyle(
//                 color: textColor,
//                 fontWeight: FontWeight.w700,
//                 fontSize: 12,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // =========================================================
//   // PAYMENT CARD
//   // =========================================================

//   Widget _paymentCard(dynamic rawItem) {
//     if (rawItem is! Map) return const SizedBox.shrink();

//     final Map item = rawItem;

//     final int paymentId = _toInt(
//       _read(item, ["paymentId", "PaymentId"]),
//     );

//     final String studentName =
//         _read(item, ["studentName", "StudentName"])?.toString() ??
//             "Unknown Student";

//     final double amount = _toDouble(
//       _read(item, ["amount", "Amount"]),
//     );

//     final String status =
//         _read(item, ["paymentStatus", "PaymentStatus"])?.toString() ??
//             "Pending";

//     final String paymentType =
//         _read(item, ["paymentType", "PaymentType"])?.toString() ??
//             "N/A";

//     final String transactionReference =
//         _read(item, ["transactionReference", "TransactionReference"])
//                 ?.toString() ??
//             "N/A";

//     final String paymentDate =
//         _read(item, ["paymentDate", "PaymentDate"])
//                 ?.toString()
//                 .split("T")
//                 .first ??
//             "N/A";

//     final String proofPath =
//         _read(item, ["paymentProofPath", "PaymentProofPath"])
//                 ?.toString() ??
//             "";

//     final String rejectionReason =
//         _read(item, ["rejectionReason", "RejectionReason"])
//                 ?.toString() ??
//             "";

//     final String bankName =
//         _read(item, ["paidToBankName", "PaidToBankName"])
//                 ?.toString() ??
//             "N/A";

//     final String accountNumber =
//         _read(item, ["paidToAccountNumber", "PaidToAccountNumber"])
//                 ?.toString() ??
//             "N/A";

//     final bool isPending = status.toLowerCase() == "pending";
//     final bool isReviewing = reviewingPaymentId == paymentId;

//     return Container(
//       margin: const EdgeInsets.only(bottom: 15),
//       padding: const EdgeInsets.all(16),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(18),
//         border: Border.all(color: const Color(0xFFEDF0F2)),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.025),
//             blurRadius: 12,
//             offset: const Offset(0, 4),
//           ),
//         ],
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               const CircleAvatar(
//                 backgroundColor: Color(0xFFE8F5F2),
//                 child: Icon(
//                   Icons.person,
//                   color: primaryColor,
//                 ),
//               ),
//               const SizedBox(width: 10),
//               Expanded(
//                 child: Text(
//                   studentName,
//                   style: const TextStyle(
//                     fontWeight: FontWeight.w800,
//                     fontSize: 15,
//                     color: textColor,
//                   ),
//                 ),
//               ),
//               Text(
//                 "Rs. ${_formatAmount(amount)}",
//                 style: const TextStyle(
//                   color: primaryColor,
//                   fontWeight: FontWeight.w800,
//                   fontSize: 15,
//                 ),
//               ),
//             ],
//           ),

//           const SizedBox(height: 15),
//           const Divider(),
//           const SizedBox(height: 10),

//           _accountDetail("Payment Type", paymentType),
//           _accountDetail("Transaction Date", paymentDate),
//           _accountDetail("Transaction Reference", transactionReference),
//           _accountDetail("Paid To Bank", bankName),
//           _accountDetail("Paid To Account", accountNumber),

//           const SizedBox(height: 12),

//           if (proofPath.isNotEmpty)
//             Container(
//               padding: const EdgeInsets.all(10),
//               decoration: BoxDecoration(
//                 color: const Color(0xFFE8F5F2),
//                 borderRadius: BorderRadius.circular(10),
//               ),
//               child: Row(
//                 children: const [
//                   Icon(
//                     Icons.attach_file,
//                     color: primaryColor,
//                     size: 18,
//                   ),
//                   SizedBox(width: 7),
//                   Expanded(
//                     child: Text(
//                       "Payment proof has been submitted. Check the proof path in the payment record.",
//                       style: TextStyle(
//                         fontSize: 11,
//                         color: textColor,
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//             ),

//           const SizedBox(height: 12),

//           Row(
//             children: [
//               const Text(
//                 "Payment Status: ",
//                 style: TextStyle(
//                   color: secondaryTextColor,
//                   fontSize: 12,
//                 ),
//               ),
//               _statusBadge(status),
//             ],
//           ),

//           if (status.toLowerCase() == "rejected" &&
//               rejectionReason.isNotEmpty) ...[
//             const SizedBox(height: 12),
//             Container(
//               width: double.infinity,
//               padding: const EdgeInsets.all(10),
//               decoration: BoxDecoration(
//                 color: const Color(0xFFFDECEC),
//                 borderRadius: BorderRadius.circular(10),
//               ),
//               child: Text(
//                 "Rejection Reason: $rejectionReason",
//                 style: const TextStyle(
//                   color: dangerColor,
//                   fontSize: 12,
//                 ),
//               ),
//             ),
//           ],

//           if (isPending) ...[
//             const SizedBox(height: 16),

//             if (isReviewing)
//               const Center(
//                 child: CircularProgressIndicator(
//                   color: primaryColor,
//                 ),
//               )
//             else
//               Row(
//                 children: [
//                   Expanded(
//                     child: ElevatedButton.icon(
//                       onPressed: reviewingPaymentId != null
//                           ? null
//                           : () => confirmAcceptPayment(paymentId),
//                       icon: const Icon(
//                         Icons.check_circle_outline,
//                         size: 18,
//                       ),
//                       label: const Text("Accept"),
//                       style: ElevatedButton.styleFrom(
//                         backgroundColor: successColor,
//                         foregroundColor: Colors.white,
//                       ),
//                     ),
//                   ),
//                   const SizedBox(width: 10),
//                   Expanded(
//                     child: OutlinedButton.icon(
//                       onPressed: reviewingPaymentId != null
//                           ? null
//                           : () => rejectPayment(paymentId),
//                       icon: const Icon(
//                         Icons.cancel_outlined,
//                         size: 18,
//                       ),
//                       label: const Text("Reject"),
//                       style: OutlinedButton.styleFrom(
//                         foregroundColor: dangerColor,
//                         side: const BorderSide(
//                           color: dangerColor,
//                         ),
//                       ),
//                     ),
//                   ),
//                 ],
//               ),
//           ],
//         ],
//       ),
//     );
//   }

//   // =========================================================
//   // SUMMARY CARD
//   // =========================================================

//   Widget _summaryCard({
//     required String title,
//     required double amount,
//     required IconData icon,
//     required Color color,
//     required String subtitle,
//   }) {
//     return Container(
//       padding: const EdgeInsets.all(15),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(17),
//         border: Border.all(color: const Color(0xFFEDF0F2)),
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Icon(icon, color: color, size: 25),
//           const SizedBox(height: 13),
//           Text(
//             title,
//             style: const TextStyle(
//               fontSize: 11,
//               color: secondaryTextColor,
//               fontWeight: FontWeight.w600,
//             ),
//           ),
//           const SizedBox(height: 7),
//           FittedBox(
//             fit: BoxFit.scaleDown,
//             child: Text(
//               "Rs. ${_formatAmount(amount)}",
//               style: TextStyle(
//                 fontSize: 19,
//                 color: color,
//                 fontWeight: FontWeight.w800,
//               ),
//             ),
//           ),
//           const SizedBox(height: 5),
//           Text(
//             subtitle,
//             style: const TextStyle(
//               fontSize: 10,
//               color: secondaryTextColor,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // =========================================================
//   // EMPTY STATE
//   // =========================================================

//   Widget _emptyState() {
//     return const Padding(
//       padding: EdgeInsets.symmetric(vertical: 45),
//       child: Center(
//         child: Column(
//           children: [
//             Icon(
//               Icons.receipt_long_outlined,
//               size: 55,
//               color: secondaryTextColor,
//             ),
//             SizedBox(height: 12),
//             Text(
//               "No Payment Submissions",
//               style: TextStyle(
//                 color: textColor,
//                 fontSize: 16,
//                 fontWeight: FontWeight.bold,
//               ),
//             ),
//             SizedBox(height: 7),
//             Text(
//               "There are no payment records available.",
//               textAlign: TextAlign.center,
//               style: TextStyle(
//                 color: secondaryTextColor,
//                 fontSize: 12,
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // =========================================================
//   // BUILD
//   // =========================================================

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       backgroundColor: backgroundColor,

//       appBar: AppBar(
//         backgroundColor: Colors.white,
//         elevation: 0,
//         scrolledUnderElevation: 0,
//         leading: IconButton(
//           icon: const Icon(
//             Icons.arrow_back_ios_new,
//             color: textColor,
//             size: 19,
//           ),
//           onPressed: () => Navigator.pop(context),
//         ),
//         title: Row(
//           children: [
//             Container(
//               height: 38,
//               width: 38,
//               padding: const EdgeInsets.all(4),
//               decoration: BoxDecoration(
//                 color: const Color(0xFFE8F5F2),
//                 borderRadius: BorderRadius.circular(10),
//               ),
//               child: Image.asset(
//                 "assets/images/logo.png",
//                 fit: BoxFit.contain,
//                 errorBuilder: (_, __, ___) => const Icon(
//                   Icons.school,
//                   color: primaryColor,
//                 ),
//               ),
//             ),
//             const SizedBox(width: 10),
//             const Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Text(
//                   "House of Tutor",
//                   style: TextStyle(
//                     color: textColor,
//                     fontSize: 15,
//                     fontWeight: FontWeight.w800,
//                   ),
//                 ),
//                 Text(
//                   "Tutor Dashboard",
//                   style: TextStyle(
//                     color: secondaryTextColor,
//                     fontSize: 10,
//                   ),
//                 ),
//               ],
//             ),
//           ],
//         ),
//         actions: [
//           IconButton(
//             onPressed: () {
//               fetchPayments();
//               fetchPaymentAccount();
//             },
//             icon: const Icon(
//               Icons.refresh,
//               color: primaryColor,
//             ),
//           ),
//         ],
//       ),

//       body: SafeArea(
//         child: isLoading
//             ? const Center(
//                 child: CircularProgressIndicator(
//                   color: primaryColor,
//                 ),
//               )
//             : RefreshIndicator(
//                 color: primaryColor,
//                 onRefresh: () async {
//                   await fetchPayments(showLoader: false);
//                   await fetchPaymentAccount();
//                 },
//                 child: SingleChildScrollView(
//                   physics: const AlwaysScrollableScrollPhysics(),
//                   padding: const EdgeInsets.all(17),
//                   child: Column(
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       const Text(
//                         "Payment Overview",
//                         style: TextStyle(
//                           fontSize: 23,
//                           fontWeight: FontWeight.w800,
//                           color: textColor,
//                         ),
//                       ),
//                       const SizedBox(height: 5),
//                       const Text(
//                         "Manage your bank account and student payments.",
//                         style: TextStyle(
//                           color: secondaryTextColor,
//                           fontSize: 12,
//                         ),
//                       ),

//                       const SizedBox(height: 22),

//                       // BANK ACCOUNT MANAGEMENT
//                       _accountCard(),

//                       const SizedBox(height: 24),

//                       // SUMMARY
//                       Row(
//                         children: [
//                           Expanded(
//                             child: _summaryCard(
//                               title: "Total Collected",
//                               amount: totalCollected,
//                               icon: Icons.account_balance_wallet,
//                               color: successColor,
//                               subtitle: "Accepted payments",
//                             ),
//                           ),
//                           const SizedBox(width: 12),
//                           Expanded(
//                             child: _summaryCard(
//                               title: "Pending Clearance",
//                               amount: pendingClearance,
//                               icon: Icons.pending_actions,
//                               color: warningColor,
//                               subtitle: "Awaiting review",
//                             ),
//                           ),
//                         ],
//                       ),

//                       const SizedBox(height: 27),

//                       // PAYMENT LIST HEADER
//                       Row(
//                         children: [
//                           const Expanded(
//                             child: Text(
//                               "Payment Submissions",
//                               style: TextStyle(
//                                 fontSize: 17,
//                                 fontWeight: FontWeight.w800,
//                                 color: textColor,
//                               ),
//                             ),
//                           ),
//                           Text(
//                             "${paymentList.length} Records",
//                             style: const TextStyle(
//                               fontSize: 11,
//                               color: secondaryTextColor,
//                               fontWeight: FontWeight.w600,
//                             ),
//                           ),
//                         ],
//                       ),

//                       const SizedBox(height: 15),

//                       if (paymentList.isEmpty)
//                         _emptyState()
//                       else
//                         ...paymentList.map(
//                           (item) => _paymentCard(item),
//                         ),
//                     ],
//                   ),
//                 ),
//               ),
//       ),
//     );
//   }
// }




































// // import 'dart:convert';

// // import 'package:flutter/material.dart';
// // import 'package:house_of_tutor/services/api_client.dart';

// // class TutorPayment extends StatefulWidget {
// //   const TutorPayment({super.key});

// //   @override
// //   State<TutorPayment> createState() => _TutorPaymentState();
// // }

// // class _TutorPaymentState extends State<TutorPayment> {
// //   // =========================================================
// //   // COLORS
// //   // =========================================================

// //   static const Color primaryColor = Color(0xFF1E8E7E);
// //   static const Color backgroundColor = Color(0xFFF4F7F9);
// //   static const Color textColor = Color(0xFF263238);
// //   static const Color secondaryTextColor = Color(0xFF78909C);
// //   static const Color successColor = Color(0xFF15966B);
// //   static const Color warningColor = Color(0xFFE69A28);
// //   static const Color dangerColor = Color(0xFFE05252);

// //   // =========================================================
// //   // STATE VARIABLES
// //   // =========================================================

// //   bool isLoading = false;

// //   List<dynamic> paymentList = [];

// //   double totalCollected = 0;

// //   // Individual payment update loading
// //   int? updatingPaymentId;

// //   @override
// //   void initState() {
// //     super.initState();
// //     fetchPayments();
// //   }

// //   // =========================================================
// //   // SAFE CONVERSIONS
// //   // =========================================================

// //   double _toDouble(dynamic value) {
// //     if (value == null) return 0;

// //     if (value is num) {
// //       return value.toDouble();
// //     }

// //     return double.tryParse(
// //           value.toString().replaceAll(',', '').trim(),
// //         ) ??
// //         0;
// //   }

// //   int _toInt(dynamic value) {
// //     if (value is int) return value;
// //     if (value is num) return value.toInt();

// //     return int.tryParse(value?.toString() ?? "") ?? 0;
// //   }

// //   // Reads the first available key from a payment item.
// //   dynamic _read(Map item, List<String> keys) {
// //     for (final key in keys) {
// //       if (item.containsKey(key) && item[key] != null) {
// //         return item[key];
// //       }
// //     }
// //     return null;
// //   }

// //   // =========================================================
// //   // FORMAT AMOUNT
// //   // =========================================================

// //   String _formatAmount(double amount) {
// //     return amount.toStringAsFixed(0).replaceAllMapped(
// //       RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
// //       (match) => '${match[1]},',
// //     );
// //   }

// //   // =========================================================
// //   // SNACKBARS
// //   // =========================================================

// //   void _showMessage(String message, {bool isError = false}) {
// //     if (!mounted) return;

// //     ScaffoldMessenger.of(context)
// //       ..hideCurrentSnackBar()
// //       ..showSnackBar(
// //         SnackBar(
// //           content: Text(message),
// //           backgroundColor: isError ? dangerColor : successColor,
// //           behavior: SnackBarBehavior.floating,
// //         ),
// //       );
// //   }

// //   // =========================================================
// //   // FETCH PAYMENT LIST API
// //   // GET /api/Tutor/payment-list
// //   // =========================================================

// //   Future<void> fetchPayments({bool showLoader = true}) async {
// //     if (!mounted) return;

// //     if (showLoader) {
// //       setState(() {
// //         isLoading = true;
// //       });
// //     }

// //     try {
// //       final response = await ApiClient.get(
// //         "/api/Tutor/payment-list",
// //       );

// //       if (response.statusCode == 200) {
// //         final decoded = jsonDecode(response.body);

// //         if (decoded is Map) {
// //           final dynamic rawPayments =
// //               decoded["payments"] ?? decoded["Payments"];

// //           final List<dynamic> payments =
// //               rawPayments is List ? rawPayments : [];

// //           // Received payments are excluded by the backend, so
// //           // totalCollected must come directly from the backend.
// //           final double collected = _toDouble(
// //             decoded["totalCollected"] ?? decoded["TotalCollected"],
// //           );

// //           if (!mounted) return;

// //           setState(() {
// //             paymentList = payments;
// //             totalCollected = collected;
// //           });
// //         } else {
// //           throw Exception("Invalid payment response format");
// //         }
// //       } else {
// //         throw Exception(
// //           "Failed to load payments (${response.statusCode})",
// //         );
// //       }
// //     } catch (e) {
// //       _showMessage("Unable to load payments: $e", isError: true);
// //     } finally {
// //       if (mounted && showLoader) {
// //         setState(() {
// //           isLoading = false;
// //         });
// //       }
// //     }
// //   }

// //   // =========================================================
// //   // UPDATE PAYMENT STATUS API
// //   // PUT /api/Tutor/payment-status
// //   // =========================================================

// //   Future<void> updatePaymentStatus(
// //     int paymentId,
// //     String status,
// //   ) async {
// //     if (updatingPaymentId != null || !mounted) return;

// //     setState(() {
// //       updatingPaymentId = paymentId;
// //     });

// //     try {
// //       final response = await ApiClient.put(
// //         "/api/Tutor/payment-status",
// //         {
// //           "paymentId": paymentId,
// //           "status": status,
// //         },
// //       );

// //       if (response.statusCode == 200) {
// //         _showMessage(
// //           status == "Received"
// //               ? "Payment marked as received successfully."
// //               : "Payment marked as not received.",
// //         );

// //         // Refresh the list. If the status becomes Received, the
// //         // backend removes that payment from the list and adds its
// //         // amount to totalCollected.
// //         await fetchPayments(showLoader: false);
// //       } else {
// //         String message = "Failed to update payment status.";

// //         try {
// //           final decoded = jsonDecode(response.body);

// //           if (decoded is Map && decoded["message"] != null) {
// //             message = decoded["message"].toString();
// //           }
// //         } catch (_) {
// //           if (response.body.trim().isNotEmpty) {
// //             message = response.body.trim();
// //           }
// //         }

// //         throw Exception(message);
// //       }
// //     } catch (e) {
// //       _showMessage(
// //         e.toString().replaceFirst("Exception: ", ""),
// //         isError: true,
// //       );
// //     } finally {
// //       if (mounted) {
// //         setState(() {
// //           updatingPaymentId = null;
// //         });
// //       }
// //     }
// //   }

// //   // =========================================================
// //   // CALCULATE PENDING CLEARANCE
// //   // =========================================================

// //   double _calculatePendingClearance() {
// //     double total = 0;

// //     for (final item in paymentList) {
// //       if (item is! Map) continue;

// //       total += _toDouble(_read(item, ["amount", "Amount"]));
// //     }

// //     return total;
// //   }

// //   // =========================================================
// //   // CONFIRMATION DIALOG
// //   // =========================================================

// //   Future<void> _confirmPaymentStatus(
// //     int paymentId,
// //     String status,
// //     String studentName,
// //   ) async {
// //     if (paymentId <= 0) {
// //       _showMessage("Invalid payment ID.", isError: true);
// //       return;
// //     }

// //     final bool isReceived = status == "Received";

// //     final bool? confirmed = await showDialog<bool>(
// //       context: context,
// //       builder: (dialogContext) {
// //         return AlertDialog(
// //           insetPadding: const EdgeInsets.symmetric(
// //             horizontal: 16,
// //             vertical: 24,
// //           ),
// //           shape: RoundedRectangleBorder(
// //             borderRadius: BorderRadius.circular(20),
// //           ),
// //           title: Row(
// //             children: [
// //               Icon(
// //                 isReceived
// //                     ? Icons.check_circle_outline
// //                     : Icons.info_outline,
// //                 color: isReceived ? successColor : dangerColor,
// //               ),
// //               const SizedBox(width: 10),
// //               Expanded(
// //                 child: Text(
// //                   isReceived
// //                       ? "Confirm Payment"
// //                       : "Update Payment",
// //                   maxLines: 1,
// //                   overflow: TextOverflow.ellipsis,
// //                   style: const TextStyle(
// //                     fontSize: 18,
// //                     fontWeight: FontWeight.bold,
// //                   ),
// //                 ),
// //               ),
// //             ],
// //           ),
// //           content: Text(
// //             isReceived
// //                 ? "Have you received the payment from $studentName?"
// //                 : "Are you sure you have not received the payment from $studentName?",
// //             style: const TextStyle(
// //               fontSize: 14,
// //               height: 1.5,
// //               color: secondaryTextColor,
// //             ),
// //           ),
// //           actions: [
// //             TextButton(
// //               onPressed: () {
// //                 Navigator.pop(dialogContext, false);
// //               },
// //               child: const Text(
// //                 "Cancel",
// //                 style: TextStyle(color: secondaryTextColor),
// //               ),
// //             ),
// //             ElevatedButton(
// //               style: ElevatedButton.styleFrom(
// //                 backgroundColor:
// //                     isReceived ? successColor : dangerColor,
// //                 foregroundColor: Colors.white,
// //                 elevation: 0,
// //                 shape: RoundedRectangleBorder(
// //                   borderRadius: BorderRadius.circular(10),
// //                 ),
// //               ),
// //               onPressed: () {
// //                 Navigator.pop(dialogContext, true);
// //               },
// //               child: Text(
// //                 isReceived ? "Yes, Received" : "Confirm",
// //               ),
// //             ),
// //           ],
// //         );
// //       },
// //     );

// //     if (confirmed == true && mounted) {
// //       // Let the dialog finish closing before updating the screen.
// //       await Future.delayed(const Duration(milliseconds: 250));

// //       if (!mounted) return;

// //       await updatePaymentStatus(paymentId, status);
// //     }
// //   }

// //   // =========================================================
// //   // PAYMENT STATUS BADGE
// //   // =========================================================

// //   Widget _statusBadge(String status) {
// //     Color color;
// //     Color background;
// //     IconData icon;

// //     final String value = status.toLowerCase();

// //     if (value == "received") {
// //       color = successColor;
// //       background = const Color(0xFFE7F6EF);
// //       icon = Icons.check_circle;
// //     } else if (value == "sent") {
// //       color = primaryColor;
// //       background = const Color(0xFFE8F5F2);
// //       icon = Icons.send_rounded;
// //     } else if (value == "pending") {
// //       color = warningColor;
// //       background = const Color(0xFFFFF5E5);
// //       icon = Icons.access_time_rounded;
// //     } else {
// //       color = dangerColor;
// //       background = const Color(0xFFFDECEC);
// //       icon = Icons.error_outline;
// //     }

// //     return Container(
// //       padding: const EdgeInsets.symmetric(
// //         horizontal: 10,
// //         vertical: 7,
// //       ),
// //       decoration: BoxDecoration(
// //         color: background,
// //         borderRadius: BorderRadius.circular(20),
// //       ),
// //       child: Row(
// //         mainAxisSize: MainAxisSize.min,
// //         children: [
// //           Icon(
// //             icon,
// //             size: 12,
// //             color: color,
// //           ),
// //           const SizedBox(width: 5),
// //           Flexible(
// //             child: Text(
// //               status,
// //               maxLines: 1,
// //               overflow: TextOverflow.ellipsis,
// //               style: TextStyle(
// //                 color: color,
// //                 fontSize: 11,
// //                 fontWeight: FontWeight.w700,
// //               ),
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   // =========================================================
// //   // SUMMARY CARD
// //   // =========================================================

// //   Widget _summaryCard({
// //     required String title,
// //     required String amount,
// //     required IconData icon,
// //     required Color color,
// //     required String subtitle,
// //   }) {
// //     return Container(
// //       padding: const EdgeInsets.all(16),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(18),
// //         border: Border.all(
// //           color: const Color(0xFFEDF0F2),
// //         ),
// //         boxShadow: [
// //           BoxShadow(
// //             color: Colors.black.withOpacity(0.025),
// //             blurRadius: 12,
// //             offset: const Offset(0, 4),
// //           ),
// //         ],
// //       ),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           Row(
// //             children: [
// //               Container(
// //                 height: 38,
// //                 width: 38,
// //                 decoration: BoxDecoration(
// //                   color: color.withOpacity(0.10),
// //                   borderRadius: BorderRadius.circular(11),
// //                 ),
// //                 child: Icon(
// //                   icon,
// //                   color: color,
// //                   size: 20,
// //                 ),
// //               ),
// //               const Spacer(),
// //               Icon(
// //                 Icons.trending_up_rounded,
// //                 color: color.withOpacity(0.7),
// //                 size: 18,
// //               ),
// //             ],
// //           ),

// //           const SizedBox(height: 16),

// //           Text(
// //             title,
// //             maxLines: 1,
// //             overflow: TextOverflow.ellipsis,
// //             style: const TextStyle(
// //               fontSize: 12,
// //               color: secondaryTextColor,
// //               fontWeight: FontWeight.w600,
// //             ),
// //           ),

// //           const SizedBox(height: 7),

// //           FittedBox(
// //             fit: BoxFit.scaleDown,
// //             alignment: Alignment.centerLeft,
// //             child: Text(
// //               "Rs. $amount",
// //               style: TextStyle(
// //                 fontSize: 21,
// //                 fontWeight: FontWeight.w800,
// //                 color: color,
// //               ),
// //             ),
// //           ),

// //           const SizedBox(height: 5),

// //           Text(
// //             subtitle,
// //             maxLines: 1,
// //             overflow: TextOverflow.ellipsis,
// //             style: const TextStyle(
// //               fontSize: 10,
// //               color: secondaryTextColor,
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   // =========================================================
// //   // PAYMENT DETAIL ROW
// //   // =========================================================

// //   Widget _detailRow({
// //     required IconData icon,
// //     required String label,
// //     required String value,
// //   }) {
// //     return Row(
// //       children: [
// //         Icon(
// //           icon,
// //           size: 16,
// //           color: secondaryTextColor,
// //         ),

// //         const SizedBox(width: 8),

// //         Text(
// //           label,
// //           style: const TextStyle(
// //             fontSize: 12,
// //             color: secondaryTextColor,
// //           ),
// //         ),

// //         const SizedBox(width: 8),

// //         Expanded(
// //           child: Text(
// //             value,
// //             textAlign: TextAlign.end,
// //             maxLines: 1,
// //             overflow: TextOverflow.ellipsis,
// //             style: const TextStyle(
// //               fontSize: 12,
// //               fontWeight: FontWeight.w600,
// //               color: textColor,
// //             ),
// //           ),
// //         ),
// //       ],
// //     );
// //   }

// //   // =========================================================
// //   // ACTION BUTTON CONTENT (always fits its width)
// //   // =========================================================

// //   Widget _buttonContent(IconData icon, String label) {
// //     return FittedBox(
// //       fit: BoxFit.scaleDown,
// //       child: Row(
// //         mainAxisSize: MainAxisSize.min,
// //         children: [
// //           Icon(icon, size: 17),
// //           const SizedBox(width: 6),
// //           Text(
// //             label,
// //             style: const TextStyle(
// //               fontWeight: FontWeight.w700,
// //               fontSize: 12,
// //             ),
// //           ),
// //         ],
// //       ),
// //     );
// //   }

// //   // =========================================================
// //   // PAYMENT CARD
// //   // =========================================================

// //   Widget _paymentCard(dynamic rawItem) {
// //     if (rawItem is! Map) return const SizedBox.shrink();

// //     final Map item = rawItem;

// //     final int paymentId = _toInt(
// //       _read(item, ["paymentId", "PaymentId", "payment_id"]),
// //     );

// //     final String studentName =
// //         _read(item, ["student", "Student"])?.toString() ??
// //             "Unknown Student";

// //     final String courseTitle =
// //         _read(item, ["course", "Course"])?.toString() ??
// //             "Unknown Course";

// //     final double amount = _toDouble(
// //       _read(item, ["amount", "Amount"]),
// //     );

// //     final String paymentType =
// //         _read(item, ["paymentType", "PaymentType"])?.toString() ??
// //             "Full";

// //     final String parentStatus =
// //         _read(item, ["parentStatus", "ParentStatus"])?.toString() ??
// //             "Pending";

// //     final String tutorStatus =
// //         _read(item, ["tutorStatus", "TutorStatus"])?.toString() ??
// //             "Pending";

// //     final String paymentDate =
// //         _read(item, ["paymentDate", "PaymentDate"])
// //                 ?.toString()
// //                 .split("T")
// //                 .first ??
// //             "N/A";

// //     final bool isUpdating = updatingPaymentId == paymentId;

// //     return Container(
// //       margin: const EdgeInsets.only(bottom: 16),
// //       padding: const EdgeInsets.all(17),
// //       decoration: BoxDecoration(
// //         color: Colors.white,
// //         borderRadius: BorderRadius.circular(19),
// //         border: Border.all(
// //           color: const Color(0xFFEDF0F2),
// //         ),
// //         boxShadow: [
// //           BoxShadow(
// //             color: Colors.black.withOpacity(0.025),
// //             blurRadius: 12,
// //             offset: const Offset(0, 4),
// //           ),
// //         ],
// //       ),
// //       child: Column(
// //         crossAxisAlignment: CrossAxisAlignment.start,
// //         children: [
// //           // =================================================
// //           // STUDENT AND AMOUNT
// //           // =================================================

// //           Row(
// //             children: [
// //               Container(
// //                 height: 48,
// //                 width: 48,
// //                 decoration: BoxDecoration(
// //                   color: const Color(0xFFE8F5F2),
// //                   borderRadius: BorderRadius.circular(15),
// //                 ),
// //                 child: const Icon(
// //                   Icons.person_rounded,
// //                   color: primaryColor,
// //                   size: 26,
// //                 ),
// //               ),

// //               const SizedBox(width: 12),

// //               Expanded(
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     Text(
// //                       studentName,
// //                       maxLines: 1,
// //                       overflow: TextOverflow.ellipsis,
// //                       style: const TextStyle(
// //                         fontSize: 15,
// //                         fontWeight: FontWeight.w800,
// //                         color: textColor,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 4),

// //                     Text(
// //                       courseTitle,
// //                       maxLines: 1,
// //                       overflow: TextOverflow.ellipsis,
// //                       style: const TextStyle(
// //                         fontSize: 12,
// //                         color: secondaryTextColor,
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),

// //               const SizedBox(width: 8),

// //               ConstrainedBox(
// //                 constraints: const BoxConstraints(maxWidth: 110),
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.end,
// //                   children: [
// //                     const Text(
// //                       "AMOUNT",
// //                       style: TextStyle(
// //                         fontSize: 9,
// //                         color: secondaryTextColor,
// //                         fontWeight: FontWeight.bold,
// //                         letterSpacing: 0.7,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 5),

// //                     FittedBox(
// //                       fit: BoxFit.scaleDown,
// //                       alignment: Alignment.centerRight,
// //                       child: Text(
// //                         "Rs. ${_formatAmount(amount)}",
// //                         style: const TextStyle(
// //                           fontSize: 15,
// //                           color: primaryColor,
// //                           fontWeight: FontWeight.w800,
// //                         ),
// //                       ),
// //                     ),
// //                   ],
// //                 ),
// //               ),
// //             ],
// //           ),

// //           const SizedBox(height: 17),

// //           const Divider(
// //             height: 1,
// //             color: Color(0xFFEDF0F2),
// //           ),

// //           const SizedBox(height: 15),

// //           // =================================================
// //           // PAYMENT DETAILS
// //           // =================================================

// //           _detailRow(
// //             icon: Icons.payment_rounded,
// //             label: "Payment Type",
// //             value: paymentType,
// //           ),

// //           const SizedBox(height: 12),

// //           _detailRow(
// //             icon: Icons.calendar_month_rounded,
// //             label: "Transaction Date",
// //             value: paymentDate,
// //           ),

// //           const SizedBox(height: 17),

// //           // =================================================
// //           // PAYMENT STATUS
// //           // =================================================

// //           Row(
// //             crossAxisAlignment: CrossAxisAlignment.start,
// //             children: [
// //               Expanded(
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     const Text(
// //                       "PARENT STATUS",
// //                       style: TextStyle(
// //                         fontSize: 9,
// //                         color: secondaryTextColor,
// //                         fontWeight: FontWeight.w800,
// //                         letterSpacing: 0.5,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 7),

// //                     _statusBadge(parentStatus),
// //                   ],
// //                 ),
// //               ),

// //               const SizedBox(width: 8),

// //               Expanded(
// //                 child: Column(
// //                   crossAxisAlignment: CrossAxisAlignment.start,
// //                   children: [
// //                     const Text(
// //                       "YOUR STATUS",
// //                       style: TextStyle(
// //                         fontSize: 9,
// //                         color: secondaryTextColor,
// //                         fontWeight: FontWeight.w800,
// //                         letterSpacing: 0.5,
// //                       ),
// //                     ),

// //                     const SizedBox(height: 7),

// //                     _statusBadge(tutorStatus),
// //                   ],
// //                 ),
// //               ),
// //             ],
// //           ),

// //           const SizedBox(height: 17),

// //           // =================================================
// //           // ACTION BUTTONS
// //           // =================================================

// //           if (isUpdating)
// //             const Center(
// //               child: Padding(
// //                 padding: EdgeInsets.symmetric(vertical: 10),
// //                 child: SizedBox(
// //                   height: 26,
// //                   width: 26,
// //                   child: CircularProgressIndicator(
// //                     color: primaryColor,
// //                     strokeWidth: 2.5,
// //                   ),
// //                 ),
// //               ),
// //             )
// //           else
// //             Row(
// //               children: [
// //                 Expanded(
// //                   child: ElevatedButton(
// //                     onPressed: updatingPaymentId != null
// //                         ? null
// //                         : () {
// //                             _confirmPaymentStatus(
// //                               paymentId,
// //                               "Received",
// //                               studentName,
// //                             );
// //                           },
// //                     style: ElevatedButton.styleFrom(
// //                       backgroundColor: successColor,
// //                       foregroundColor: Colors.white,
// //                       elevation: 0,
// //                       padding: const EdgeInsets.symmetric(
// //                         vertical: 13,
// //                         horizontal: 6,
// //                       ),
// //                       shape: RoundedRectangleBorder(
// //                         borderRadius: BorderRadius.circular(11),
// //                       ),
// //                     ),
// //                     child: _buttonContent(
// //                       Icons.check_circle_outline,
// //                       "Received",
// //                     ),
// //                   ),
// //                 ),

// //                 const SizedBox(width: 10),

// //                 Expanded(
// //                   child: OutlinedButton(
// //                     onPressed: updatingPaymentId != null
// //                         ? null
// //                         : () {
// //                             _confirmPaymentStatus(
// //                               paymentId,
// //                               "NotReceived",
// //                               studentName,
// //                             );
// //                           },
// //                     style: OutlinedButton.styleFrom(
// //                       foregroundColor: dangerColor,
// //                       side: const BorderSide(
// //                         color: Color(0xFFFFD5D5),
// //                       ),
// //                       padding: const EdgeInsets.symmetric(
// //                         vertical: 13,
// //                         horizontal: 6,
// //                       ),
// //                       shape: RoundedRectangleBorder(
// //                         borderRadius: BorderRadius.circular(11),
// //                       ),
// //                     ),
// //                     child: _buttonContent(
// //                       Icons.cancel_outlined,
// //                       "Not Received",
// //                     ),
// //                   ),
// //                 ),
// //               ],
// //             ),
// //         ],
// //       ),
// //     );
// //   }

// //   // =========================================================
// //   // EMPTY STATE
// //   // =========================================================

// //   Widget _emptyState() {
// //     return Center(
// //       child: Padding(
// //         padding: const EdgeInsets.all(25),
// //         child: Column(
// //           mainAxisAlignment: MainAxisAlignment.center,
// //           children: [
// //             Container(
// //               height: 100,
// //               width: 100,
// //               decoration: BoxDecoration(
// //                 color: const Color(0xFFE8F5F2),
// //                 borderRadius: BorderRadius.circular(30),
// //               ),
// //               child: const Icon(
// //                 Icons.account_balance_wallet_outlined,
// //                 color: primaryColor,
// //                 size: 48,
// //               ),
// //             ),

// //             const SizedBox(height: 22),

// //             const Text(
// //               "No Pending Payments",
// //               style: TextStyle(
// //                 fontSize: 18,
// //                 fontWeight: FontWeight.w800,
// //                 color: textColor,
// //               ),
// //             ),

// //             const SizedBox(height: 9),

// //             const Text(
// //               "You don't have any payments awaiting confirmation right now.",
// //               textAlign: TextAlign.center,
// //               style: TextStyle(
// //                 fontSize: 13,
// //                 height: 1.5,
// //                 color: secondaryTextColor,
// //               ),
// //             ),

// //             const SizedBox(height: 20),

// //             OutlinedButton.icon(
// //               onPressed: () => fetchPayments(),
// //               icon: const Icon(Icons.refresh),
// //               label: const Text("Refresh"),
// //               style: OutlinedButton.styleFrom(
// //                 foregroundColor: primaryColor,
// //                 side: const BorderSide(color: primaryColor),
// //                 shape: RoundedRectangleBorder(
// //                   borderRadius: BorderRadius.circular(10),
// //                 ),
// //               ),
// //             ),
// //           ],
// //         ),
// //       ),
// //     );
// //   }

// //   // =========================================================
// //   // BUILD
// //   // =========================================================

// //   @override
// //   Widget build(BuildContext context) {
// //     final double pendingClearance = _calculatePendingClearance();

// //     return Scaffold(
// //       backgroundColor: backgroundColor,

// //       // =====================================================
// //       // APP BAR
// //       // =====================================================

// //       appBar: AppBar(
// //         backgroundColor: Colors.white,
// //         elevation: 0,
// //         scrolledUnderElevation: 0,
// //         centerTitle: false,

// //         leading: IconButton(
// //           icon: const Icon(
// //             Icons.arrow_back_ios_new_rounded,
// //             color: textColor,
// //             size: 19,
// //           ),
// //           onPressed: () => Navigator.pop(context),
// //         ),

// //         title: Row(
// //           children: [
// //             // TUTOR LOGO
// //             Container(
// //               height: 39,
// //               width: 39,
// //               padding: const EdgeInsets.all(4),
// //               decoration: BoxDecoration(
// //                 color: const Color(0xFFE8F5F2),
// //                 borderRadius: BorderRadius.circular(11),
// //               ),
// //               child: Image.asset(
// //                 'assets/images/logo.png',
// //                 fit: BoxFit.contain,
// //                 errorBuilder: (context, error, stackTrace) {
// //                   return const Icon(
// //                     Icons.school_rounded,
// //                     color: primaryColor,
// //                     size: 25,
// //                   );
// //                 },
// //               ),
// //             ),

// //             const SizedBox(width: 10),

// //             const Flexible(
// //               child: Column(
// //                 crossAxisAlignment: CrossAxisAlignment.start,
// //                 mainAxisSize: MainAxisSize.min,
// //                 children: [
// //                   Text(
// //                     "House of Tutor",
// //                     maxLines: 1,
// //                     overflow: TextOverflow.ellipsis,
// //                     style: TextStyle(
// //                       color: textColor,
// //                       fontSize: 15,
// //                       fontWeight: FontWeight.w800,
// //                     ),
// //                   ),

// //                   SizedBox(height: 2),

// //                   Text(
// //                     "Tutor Dashboard",
// //                     maxLines: 1,
// //                     overflow: TextOverflow.ellipsis,
// //                     style: TextStyle(
// //                       color: secondaryTextColor,
// //                       fontSize: 10,
// //                       fontWeight: FontWeight.w500,
// //                     ),
// //                   ),
// //                 ],
// //               ),
// //             ),
// //           ],
// //         ),

// //         actions: [
// //           IconButton(
// //             onPressed: () => fetchPayments(),
// //             icon: const Icon(
// //               Icons.refresh_rounded,
// //               color: primaryColor,
// //             ),
// //             tooltip: "Refresh Payments",
// //           ),

// //           const SizedBox(width: 5),
// //         ],
// //       ),

// //       // =====================================================
// //       // BODY
// //       // =====================================================

// //       body: SafeArea(
// //         child: isLoading
// //             ? const Center(
// //                 child: CircularProgressIndicator(
// //                   color: primaryColor,
// //                 ),
// //               )
// //             : RefreshIndicator(
// //                 color: primaryColor,
// //                 onRefresh: () => fetchPayments(
// //                   showLoader: false,
// //                 ),
// //                 child: SingleChildScrollView(
// //                   physics: const AlwaysScrollableScrollPhysics(),
// //                   child: Padding(
// //                     padding: const EdgeInsets.fromLTRB(
// //                       17,
// //                       22,
// //                       17,
// //                       25,
// //                     ),
// //                     child: Column(
// //                       crossAxisAlignment: CrossAxisAlignment.start,
// //                       children: [
// //                         // =====================================
// //                         // PAGE HEADER
// //                         // =====================================

// //                         Row(
// //                           children: [
// //                             const Expanded(
// //                               child: Column(
// //                                 crossAxisAlignment:
// //                                     CrossAxisAlignment.start,
// //                                 children: [
// //                                   Text(
// //                                     "Payment Overview",
// //                                     style: TextStyle(
// //                                       fontSize: 23,
// //                                       fontWeight: FontWeight.w800,
// //                                       color: textColor,
// //                                     ),
// //                                   ),

// //                                   SizedBox(height: 6),

// //                                   Text(
// //                                     "Manage your earnings and payments",
// //                                     style: TextStyle(
// //                                       fontSize: 12,
// //                                       color: secondaryTextColor,
// //                                     ),
// //                                   ),
// //                                 ],
// //                               ),
// //                             ),

// //                             const SizedBox(width: 8),

// //                             Container(
// //                               padding: const EdgeInsets.symmetric(
// //                                 horizontal: 11,
// //                                 vertical: 8,
// //                               ),
// //                               decoration: BoxDecoration(
// //                                 color: const Color(0xFFE8F5F2),
// //                                 borderRadius: BorderRadius.circular(10),
// //                               ),
// //                               child: Text(
// //                                 "${paymentList.length} Records",
// //                                 style: const TextStyle(
// //                                   fontSize: 11,
// //                                   color: primaryColor,
// //                                   fontWeight: FontWeight.w800,
// //                                 ),
// //                               ),
// //                             ),
// //                           ],
// //                         ),

// //                         const SizedBox(height: 22),

// //                         // =====================================
// //                         // SUMMARY CARDS
// //                         // =====================================

// //                         Row(
// //                           children: [
// //                             Expanded(
// //                               child: _summaryCard(
// //                                 title: "Total Collected",
// //                                 amount: _formatAmount(
// //                                   totalCollected,
// //                                 ),
// //                                 icon: Icons.account_balance_wallet_rounded,
// //                                 color: successColor,
// //                                 subtitle: "Successfully received",
// //                               ),
// //                             ),

// //                             const SizedBox(width: 12),

// //                             Expanded(
// //                               child: _summaryCard(
// //                                 title: "Pending Clearance",
// //                                 amount: _formatAmount(
// //                                   pendingClearance,
// //                                 ),
// //                                 icon: Icons.pending_actions_rounded,
// //                                 color: warningColor,
// //                                 subtitle: "Awaiting confirmation",
// //                               ),
// //                             ),
// //                           ],
// //                         ),

// //                         const SizedBox(height: 27),

// //                         // =====================================
// //                         // PAYMENT LIST HEADER
// //                         // =====================================

// //                         Row(
// //                           children: [
// //                             const Expanded(
// //                               child: Text(
// //                                 "Payment Records",
// //                                 style: TextStyle(
// //                                   fontSize: 17,
// //                                   fontWeight: FontWeight.w800,
// //                                   color: textColor,
// //                                 ),
// //                               ),
// //                             ),

// //                             Text(
// //                               "${paymentList.length} Pending",
// //                               style: const TextStyle(
// //                                 fontSize: 11,
// //                                 fontWeight: FontWeight.w600,
// //                                 color: secondaryTextColor,
// //                               ),
// //                             ),
// //                           ],
// //                         ),

// //                         const SizedBox(height: 15),

// //                         // =====================================
// //                         // PAYMENT LIST
// //                         // =====================================

// //                         if (paymentList.isEmpty)
// //                           SizedBox(
// //                             height: 340,
// //                             child: _emptyState(),
// //                           )
// //                         else
// //                           ...paymentList.map(
// //                             (item) => _paymentCard(item),
// //                           ),
// //                       ],
// //                     ),
// //                   ),
// //                 ),
// //               ),
// //       ),
// //     );
// //   }
// // }