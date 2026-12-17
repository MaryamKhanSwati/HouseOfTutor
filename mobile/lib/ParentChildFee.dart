
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';

class ParentChildFee extends StatefulWidget {
  const ParentChildFee({Key? key}) : super(key: key);

  @override
  State<ParentChildFee> createState() => _ParentChildFeeState();
}

class _ParentChildFeeState extends State<ParentChildFee> {
  static const Color primaryColor = Color(0xFF1E8E7E);
  static const Color secondaryColor = Color(0xFF6A1B9A);
  static const Color backgroundColor = Color(0xFFF4F6F8);
  static const Color textColor = Color(0xFF263238);

  // IMPORTANT:
  // These paths assume apiBaseUrl already ends with /api.
  static const String childrenFeeApi = '/Parent/children-fee';
  static const String studentFeesApi = '/Parent/student-fees';
  static const String paymentDetailsApi = '/Parent/payment-details';
  static const String submitPaymentApi = '/Parent/submit-payment';

  bool isLoading = true;
  bool isSendingPayment = false;

  Map<String, dynamic> feeData = {};
  List<dynamic> childrenList = [];

  int? selectedStudentId;

  // Detailed fee records returned by student-fees/{studentId}.
  final Map<int, List<dynamic>> studentFeeDetails = {};

  @override
  void initState() {
    super.initState();
    fetchChildrenFee();
  }

  // =========================================================
  // SAFE JSON HELPERS
  // =========================================================

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return <String, dynamic>{};
  }

  dynamic _getValue(
    Map<String, dynamic> data,
    List<String> possibleKeys, [
    dynamic defaultValue,
  ]) {
    for (final key in possibleKeys) {
      if (data.containsKey(key) && data[key] != null) {
        return data[key];
      }
    }
    return defaultValue;
  }

  double _toDouble(dynamic value) {
    if (value == null) return 0;

    if (value is num) return value.toDouble();

    return double.tryParse(
          value.toString().replaceAll(',', '').trim(),
        ) ??
        0;
  }

  int _toInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is num) return value.toInt();

    return int.tryParse(value.toString()) ?? 0;
  }

  String _formatNumber(dynamic value) {
    final number = _toDouble(value);
    final isWholeNumber = number == number.roundToDouble();

    final text = isWholeNumber
        ? number.toStringAsFixed(0)
        : number.toStringAsFixed(2);

    final parts = text.split('.');
    final integerPart = parts[0];

    final formattedInteger = integerPart.replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]},',
    );

    if (parts.length == 1 || parts[1] == '00') {
      return formattedInteger;
    }

    return '$formattedInteger.${parts[1]}';
  }

  Map<String, dynamic> _decodeResponse(String body) {
    if (body.trim().isEmpty) return {};

    try {
      final decoded = jsonDecode(body);

      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }

      if (decoded is String) {
        return {'message': decoded};
      }

      return {'message': decoded.toString()};
    } catch (_) {
      return {'message': body.trim()};
    }
  }

  String _getErrorMessage(String body, int statusCode) {
    final data = _decodeResponse(body);

    final message = _getValue(
      data,
      ['message', 'Message', 'error', 'Error', 'title'],
    );

    if (message != null && message.toString().trim().isNotEmpty) {
      return message.toString();
    }

    final available = _getValue(
      data,
      ['availableToSubmit', 'AvailableToSubmit'],
    );

    if (available != null) {
      return 'Available amount: Rs. ${_formatNumber(available)}';
    }

    return 'Request failed. Status code: $statusCode';
  }

  int _childId(dynamic child) {
    return _toInt(
      _getValue(_asMap(child), ['studentId', 'StudentId']),
    );
  }

  // =========================================================
  // FETCH FAMILY FEE SUMMARY
  // GET: Parent/children-fee
  // =========================================================

  Future<void> fetchChildrenFee() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
    });

    try {
      final response = await ApiClient.get(childrenFeeApi);

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = _decodeResponse(response.body);

        final rawChildren = _getValue(
          data,
          ['children', 'Children'],
          [],
        );

        final loadedChildren =
            rawChildren is List ? rawChildren : <dynamic>[];

        int? newSelectedId = selectedStudentId;

        if (newSelectedId != null) {
          final stillExists = loadedChildren.any(
            (child) => _childId(child) == newSelectedId,
          );

          if (!stillExists) {
            newSelectedId = null;
          }
        }

        if (loadedChildren.isNotEmpty && newSelectedId == null) {
          newSelectedId = _childId(loadedChildren.first);
        }

        setState(() {
          feeData = data;
          childrenList = loadedChildren;
          selectedStudentId = newSelectedId;
          isLoading = false;
        });

        // Load detailed fees for the selected child.
        if (newSelectedId != null) {
          await fetchStudentFees(newSelectedId);
        }
      } else {
        setState(() {
          isLoading = false;
        });

        _showSnackBar(
          _getErrorMessage(response.body, response.statusCode),
          isError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      _showSnackBar(
        'Unable to load fee statement: $e',
        isError: true,
      );
    }
  }

  // =========================================================
  // FETCH SELECTED CHILD'S DETAILED FEES
  // GET: Parent/student-fees/{studentId}
  // =========================================================

  Future<void> fetchStudentFees(int studentId) async {
    try {
      final response = await ApiClient.get(
        '$studentFeesApi/$studentId',
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = _decodeResponse(response.body);

        final rawFees = _getValue(
          data,
          ['fees', 'Fees'],
          [],
        );

        final fees = rawFees is List ? rawFees : <dynamic>[];

        setState(() {
          studentFeeDetails[studentId] = fees;
        });
      } else {
        _showSnackBar(
          _getErrorMessage(response.body, response.statusCode),
          isError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;

      _showSnackBar(
        'Unable to load detailed student fees: $e',
        isError: true,
      );
    }
  }

  // =========================================================
  // GET FEE DETAILS AND TUTOR BANK ACCOUNT
  // GET: Parent/payment-details/{feeId}
  // =========================================================

  Future<Map<String, dynamic>?> fetchPaymentDetails(int feeId) async {
    try {
      final response = await ApiClient.get(
        '$paymentDetailsApi/$feeId',
      );

      final data = _decodeResponse(response.body);

      if (response.statusCode == 200) {
        return data;
      }

      _showSnackBar(
        _getErrorMessage(response.body, response.statusCode),
        isError: true,
      );

      return null;
    } catch (e) {
      _showSnackBar(
        'Unable to load tutor payment details: $e',
        isError: true,
      );

      return null;
    }
  }

  // =========================================================
  // SUBMIT PAYMENT
  // POST: Parent/submit-payment
  //
  // Content-Type: multipart/form-data
  //
  // Fields:
  // FeeId
  // Amount
  // TransactionReference
  // ProofFile
  // =========================================================

  Future<void> submitPayment({
    required int feeId,
    required double amount,
    required String transactionReference,
    required File proofFile,
  }) async {
    if (isSendingPayment || !mounted) return;

    setState(() {
      isSendingPayment = true;
    });

    try {
      final response = await ApiClient.uploadFile(
        submitPaymentApi,
        file: proofFile,
        fileFieldName: 'ProofFile',
        fields: {
          'FeeId': feeId.toString(),
          'Amount': amount.toString(),
          'TransactionReference': transactionReference.trim(),
        },
      );

      if (!mounted) return;

      final responseData = _decodeResponse(response.body);

      if (response.statusCode >= 200 &&
          response.statusCode < 300) {
        final message = _getValue(
          responseData,
          ['message', 'Message'],
          'Payment submitted successfully.',
        );

        _showSnackBar(
          message.toString(),
          isSuccess: true,
        );

        await fetchChildrenFee();
      } else {
        _showSnackBar(
          _getErrorMessage(response.body, response.statusCode),
          isError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;

      _showSnackBar(
        'Payment submission failed: $e',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() {
          isSendingPayment = false;
        });
      }
    }
  }

  // =========================================================
  // SELECT PAYMENT PROOF FILE
  // Allowed: JPG, JPEG, PNG, PDF
  // Maximum: 5 MB
  // =========================================================

  Future<File?> _pickPaymentProof() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
        allowMultiple: false,
        withData: false,
      );

      if (result == null || result.files.isEmpty) {
        return null;
      }

      final pickedFile = result.files.single;

      if (pickedFile.path == null) {
        _showSnackBar(
          'Unable to access the selected file.',
          isError: true,
        );
        return null;
      }

      final file = File(pickedFile.path!);

      if (!await file.exists()) {
        _showSnackBar(
          'Selected file does not exist.',
          isError: true,
        );
        return null;
      }

      final fileSize = await file.length();

      if (fileSize > 5 * 1024 * 1024) {
        _showSnackBar(
          'File size cannot exceed 5 MB.',
          isError: true,
        );
        return null;
      }

      return file;
    } catch (e) {
      _showSnackBar(
        'Unable to select payment proof: $e',
        isError: true,
      );
      return null;
    }
  }

  // =========================================================
  // PAYMENT DIALOG
  // =========================================================

  Future<void> _showPaymentDialog(
    bool isFullPayment,
    Map<String, dynamic> selectedChild,
    Map<String, dynamic> courseFee,
  ) async {
    final feeId = _toInt(
      _getValue(courseFee, ['feeId', 'FeeId']),
    );

    if (feeId <= 0) {
      _showSnackBar(
        'Invalid fee ID. Please refresh and try again.',
        isError: true,
      );
      return;
    }

    // First get the latest available amount and bank details.
    final details = await fetchPaymentDetails(feeId);

    if (!mounted || details == null) return;

    final availableToSubmit = _toDouble(
      _getValue(
        details,
        ['availableToSubmit', 'AvailableToSubmit'],
        0,
      ),
    );

    final remainingFee = _toDouble(
      _getValue(
        details,
        ['remainingFee', 'RemainingFee'],
        0,
      ),
    );

    if (availableToSubmit <= 0) {
      _showSnackBar(
        'No amount is currently available to submit. '
        'There may already be a pending payment.',
        isError: true,
      );
      return;
    }

    final account = _asMap(
      _getValue(details, ['tutorAccount', 'TutorAccount'], {}),
    );

    final studentName = _getValue(
      selectedChild,
      ['studentName', 'StudentName'],
      'Student',
    ).toString();

    final amountController = TextEditingController(
      text: isFullPayment
          ? availableToSubmit.toStringAsFixed(2)
          : '',
    );

    final referenceController = TextEditingController();

    File? selectedProof;
    String? validationError;

    final paymentResult = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, dialogSetState) {
            final bankName = _getValue(
              account,
              ['bankName', 'BankName'],
              'Not available',
            ).toString();

            final accountHolder = _getValue(
              account,
              ['accountHolderName', 'AccountHolderName'],
              'Not available',
            ).toString();

            final accountNumber = _getValue(
              account,
              ['accountNumber', 'AccountNumber'],
              'Not available',
            ).toString();

            final accountType = _getValue(
              account,
              ['accountType', 'AccountType'],
              'Not specified',
            ).toString();

            return Dialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 20,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 500),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          height: 52,
                          width: 52,
                          decoration: BoxDecoration(
                            color: primaryColor.withOpacity(0.10),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.account_balance_wallet_outlined,
                            color: primaryColor,
                            size: 27,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Center(
                        child: Text(
                          isFullPayment
                              ? 'Full Fee Payment'
                              : 'Partial Fee Payment',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Center(
                        child: Text(
                          studentName,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Available balance
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: backgroundColor,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          children: [
                            Text(
                              'AVAILABLE TO SUBMIT',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              'Rs. ${_formatNumber(availableToSubmit)}',
                              style: const TextStyle(
                                color: primaryColor,
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'Remaining fee: Rs. ${_formatNumber(remainingFee)}',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 18),

                      // Tutor bank account details
                      const Text(
                        'Tutor Payment Account',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 9),

                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: Colors.blueGrey.withOpacity(0.06),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: Colors.grey.shade200,
                          ),
                        ),
                        child: Column(
                          children: [
                            _accountRow('Bank', bankName),
                            _accountRow('Account Holder', accountHolder),
                            _accountRow('Account Number', accountNumber),
                            _accountRow('Account Type', accountType),
                          ],
                        ),
                      ),

                      const SizedBox(height: 18),

                      const Text(
                        'Payment Amount',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 8),

                      TextField(
                        controller: amountController,
                        enabled: !isFullPayment,
                        keyboardType:
                            const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          prefixText: 'Rs. ',
                          hintText: 'Enter amount',
                          filled: true,
                          fillColor: Colors.grey.shade50,
                          errorText: validationError,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),

                      if (isFullPayment) ...[
                        const SizedBox(height: 6),
                        Text(
                          'The available amount will be submitted.',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],

                      const SizedBox(height: 17),

                      const Text(
                        'Transaction Reference',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 8),

                      TextField(
                        controller: referenceController,
                        maxLength: 100,
                        decoration: InputDecoration(
                          hintText: 'Enter transaction ID / reference',
                          counterText: '',
                          prefixIcon: const Icon(
                            Icons.receipt_long_outlined,
                            color: primaryColor,
                          ),
                          filled: true,
                          fillColor: Colors.grey.shade50,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),

                      const SizedBox(height: 17),

                      const Text(
                        'Payment Proof',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 8),

                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () async {
                          final file = await _pickPaymentProof();

                          if (file != null) {
                            dialogSetState(() {
                              selectedProof = file;
                            });
                          }
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selectedProof == null
                                  ? Colors.grey.shade300
                                  : primaryColor,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                selectedProof == null
                                    ? Icons.upload_file_rounded
                                    : Icons.check_circle_rounded,
                                color: primaryColor,
                                size: 24,
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      selectedProof == null
                                          ? 'Choose payment proof'
                                          : selectedProof!.path
                                              .split(Platform.pathSeparator)
                                              .last,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: textColor,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'JPG, JPEG, PNG or PDF • Maximum 5 MB',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.attach_file_rounded,
                                color: primaryColor,
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 23),

                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                Navigator.pop(dialogContext);
                              },
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.grey.shade700,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                              ),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () {
                                final amount = double.tryParse(
                                  amountController.text.trim(),
                                );

                                if (amount == null || amount <= 0) {
                                  dialogSetState(() {
                                    validationError =
                                        'Enter a valid payment amount.';
                                  });
                                  return;
                                }

                                if (amount > availableToSubmit) {
                                  dialogSetState(() {
                                    validationError =
                                        'Amount exceeds available amount.';
                                  });
                                  return;
                                }

                                if (referenceController.text.trim().isEmpty) {
                                  dialogSetState(() {
                                    validationError =
                                        'Enter the transaction reference.';
                                  });
                                  return;
                                }

                                if (referenceController.text.trim().length >
                                    100) {
                                  dialogSetState(() {
                                    validationError =
                                        'Reference cannot exceed 100 characters.';
                                  });
                                  return;
                                }

                                if (selectedProof == null) {
                                  dialogSetState(() {
                                    validationError =
                                        'Please select payment proof.';
                                  });
                                  return;
                                }

                                Navigator.pop(
                                  dialogContext,
                                  {
                                    'amount': amount,
                                    'reference':
                                        referenceController.text.trim(),
                                    'proof': selectedProof,
                                  },
                                );
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryColor,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                elevation: 0,
                              ),
                              child: const Text(
                                'Submit',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    amountController.dispose();
    referenceController.dispose();

    if (paymentResult == null || !mounted) return;

    final amount = _toDouble(paymentResult['amount']);
    final reference = paymentResult['reference'].toString();
    final proof = paymentResult['proof'] as File;

    await submitPayment(
      feeId: feeId,
      amount: amount,
      transactionReference: reference,
      proofFile: proof,
    );
  }

  // =========================================================
  // ACCOUNT DETAILS ROW
  // =========================================================

  Widget _accountRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 105,
            child: Text(
              title,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 11,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: textColor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // SNACKBAR
  // =========================================================

  void _showSnackBar(
    String message, {
    bool isError = false,
    bool isSuccess = false,
  }) {
    if (!mounted) return;

    final color = isError
        ? Colors.red.shade700
        : isSuccess
            ? Colors.green.shade700
            : primaryColor;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w500,
            ),
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  // =========================================================
  // LOGO
  // =========================================================

  Widget _buildLogo({double size = 38}) {
    return Container(
      height: size,
      width: size,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: primaryColor.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Image.asset(
        'assets/images/logo.png',
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) {
          return const Icon(
            Icons.school_rounded,
            color: primaryColor,
            size: 27,
          );
        },
      ),
    );
  }

  // =========================================================
  // SECTION TITLE
  // =========================================================

  Widget _buildSectionTitle(String title, {String? subtitle}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ],
    );
  }

  // =========================================================
  // FAMILY SUMMARY VALUE
  // =========================================================

  Widget _buildSummaryValue(
    String label,
    dynamic value,
    Color valueColor,
  ) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withOpacity(0.65),
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'Rs. ${_formatNumber(value)}',
              style: TextStyle(
                color: valueColor,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // STUDENT SUMMARY
  // =========================================================

  Widget _buildStudentSummary(Map<String, dynamic> student) {
    final totalFee = _getValue(
      student,
      ['totalFee', 'TotalFee'],
      0,
    );

    final totalPaid = _getValue(
      student,
      ['totalPaid', 'TotalPaid'],
      0,
    );

    final totalRemaining = _getValue(
      student,
      ['totalRemaining', 'TotalRemaining'],
      0,
    );

    final studentName = _getValue(
      student,
      ['studentName', 'StudentName'],
      'Student',
    );

    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 40,
                width: 40,
                decoration: BoxDecoration(
                  color: primaryColor.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.person_outline_rounded,
                  color: primaryColor,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  '$studentName\'s Fee Summary',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 15),
            child: Divider(height: 1),
          ),
          Row(
            children: [
              _buildStudentAmount('Total Fee', totalFee, textColor),
              _buildStudentAmount(
                'Paid',
                totalPaid,
                Colors.green.shade700,
              ),
              _buildStudentAmount(
                'Remaining',
                totalRemaining,
                Colors.red.shade700,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStudentAmount(
    String title,
    dynamic amount,
    Color color,
  ) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'Rs. ${_formatNumber(amount)}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // BUTTON CONTENT
  // =========================================================

  Widget _buttonContent(IconData icon, String label) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17),
          const SizedBox(width: 6),
          Text(label),
        ],
      ),
    );
  }

  // =========================================================
  // COURSE CARD
  // =========================================================

  Widget _buildCourseCard(
    Map<String, dynamic> student,
    Map<String, dynamic> courseFee,
  ) {
    final feeId = _toInt(
      _getValue(courseFee, ['feeId', 'FeeId']),
    );

    final totalFee = _toDouble(
      _getValue(courseFee, ['totalFee', 'TotalFee'], 0),
    );

    double paid = _toDouble(
      _getValue(courseFee, ['paid', 'Paid'], 0),
    );

    double remaining = _toDouble(
      _getValue(courseFee, ['remaining', 'Remaining'], 0),
    );

    // Use the detailed student-fees API data when available.
    // Its accepted amount is the amount counted as accepted by
    // the parent's payment-details endpoints.
    final studentId = _childId(student);
    final detailedFees = studentFeeDetails[studentId] ?? [];

    for (final item in detailedFees) {
      final detail = _asMap(item);
      final detailFeeId = _toInt(
        _getValue(detail, ['feeId', 'FeeId']),
      );

      if (detailFeeId == feeId) {
        paid = _toDouble(
          _getValue(
            detail,
            ['totalAccepted', 'TotalAccepted'],
            paid,
          ),
        );

        remaining = _toDouble(
          _getValue(
            detail,
            ['remainingFee', 'RemainingFee'],
            remaining,
          ),
        );
        break;
      }
    }

    final isPaid = remaining <= 0;

    final courseName = _getValue(
      courseFee,
      ['course', 'Course', 'courseName', 'CourseName'],
      'Course',
    ).toString();

    final tutorName = _getValue(
      courseFee,
      ['tutor', 'Tutor'],
      'Instructor',
    ).toString();

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.025),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 43,
                width: 43,
                decoration: BoxDecoration(
                  color: secondaryColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.menu_book_rounded,
                  color: secondaryColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      courseName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Icon(
                          Icons.person_outline,
                          size: 14,
                          color: Colors.grey.shade600,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            tutorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isPaid
                      ? Colors.green.shade50
                      : Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isPaid ? 'Paid' : 'Pending',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isPaid
                        ? Colors.green.shade700
                        : Colors.orange.shade800,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                _buildCourseAmount('Total Fee', totalFee, textColor),
                _buildCourseAmount(
                  'Paid',
                  paid,
                  Colors.green.shade700,
                ),
                _buildCourseAmount(
                  'Remaining',
                  remaining,
                  isPaid
                      ? Colors.green.shade700
                      : Colors.red.shade700,
                ),
              ],
            ),
          ),

          if (!isPaid) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: isSendingPayment
                        ? null
                        : () => _showPaymentDialog(
                              true,
                              student,
                              courseFee,
                            ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey.shade300,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        vertical: 13,
                        horizontal: 6,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    child: _buttonContent(
                      Icons.check_circle_outline,
                      'Pay Full',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: isSendingPayment
                        ? null
                        : () => _showPaymentDialog(
                              false,
                              student,
                              courseFee,
                            ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryColor,
                      side: const BorderSide(color: primaryColor),
                      padding: const EdgeInsets.symmetric(
                        vertical: 13,
                        horizontal: 6,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    child: _buttonContent(
                      Icons.payments_outlined,
                      'Partial Pay',
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 13),
            Row(
              children: [
                Icon(
                  Icons.verified_rounded,
                  size: 17,
                  color: Colors.green.shade700,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'This course fee has been fully paid.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.green.shade700,
                      fontWeight: FontWeight.w600,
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

  Widget _buildCourseAmount(
    String title,
    double amount,
    Color color,
  ) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 10,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'Rs. ${_formatNumber(amount)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // EMPTY STATE
  // =========================================================

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 30,
          vertical: 65,
        ),
        child: Column(
          children: [
            Container(
              height: 85,
              width: 85,
              decoration: BoxDecoration(
                color: primaryColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(25),
              ),
              child: const Icon(
                Icons.receipt_long_outlined,
                size: 42,
                color: primaryColor,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'No Fee Records Found',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'There are currently no fee records available for your children.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: fetchChildrenFee,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
              style: OutlinedButton.styleFrom(
                foregroundColor: primaryColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================
  // MAIN UI
  // =========================================================

  @override
  Widget build(BuildContext context) {
    final totalFamilyFee = _getValue(
      feeData,
      ['totalFee', 'TotalFee'],
      0,
    );

    final totalFamilyPaid = _getValue(
      feeData,
      ['totalPaid', 'TotalPaid'],
      0,
    );

    final totalFamilyRemaining = _getValue(
      feeData,
      ['totalRemaining', 'TotalRemaining'],
      0,
    );

    Map<String, dynamic>? currentStudent;

    if (childrenList.isNotEmpty) {
      for (final child in childrenList) {
        if (_childId(child) == selectedStudentId) {
          currentStudent = _asMap(child);
          break;
        }
      }

      currentStudent ??= _asMap(childrenList.first);
    }

    final rawCourses = currentStudent == null
        ? null
        : _getValue(
            currentStudent,
            ['courses', 'Courses'],
            [],
          );

    final List<dynamic> courses =
        rawCourses is List ? rawCourses : <dynamic>[];

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.white,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: textColor,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildLogo(size: 35),
            const SizedBox(width: 10),
            const Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'House of Tutor',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: textColor,
                    ),
                  ),
                  Text(
                    'Family Fee Statement',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.grey,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: isLoading ? null : fetchChildrenFee,
            icon: const Icon(
              Icons.refresh_rounded,
              color: primaryColor,
            ),
          ),
          const SizedBox(width: 5),
        ],
      ),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: primaryColor,
              ),
            )
          : RefreshIndicator(
              color: primaryColor,
              onRefresh: fetchChildrenFee,
              child: childrenList.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        _buildEmptyState(),
                      ],
                    )
                  : SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        17,
                        20,
                        17,
                        30,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Family Statement',
                            style: TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.bold,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Manage and review your children\'s course payments.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(height: 20),

                          // FAMILY SUMMARY
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xFF173D45),
                                  Color(0xFF1E8E7E),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(21),
                              boxShadow: [
                                BoxShadow(
                                  color: primaryColor.withOpacity(0.20),
                                  blurRadius: 16,
                                  offset: const Offset(0, 7),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'FAMILY OVERVIEW',
                                      style: TextStyle(
                                        color: Colors.white.withOpacity(0.75),
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 1.3,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.all(9),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.14),
                                        borderRadius:
                                            BorderRadius.circular(11),
                                      ),
                                      child: const Icon(
                                        Icons.account_balance_wallet_outlined,
                                        color: Colors.white,
                                        size: 21,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  'Total Remaining Balance',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.8),
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'Rs. ${_formatNumber(totalFamilyRemaining)}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 30,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                Container(
                                  height: 1,
                                  color: Colors.white.withOpacity(0.20),
                                ),
                                const SizedBox(height: 17),
                                Row(
                                  children: [
                                    _buildSummaryValue(
                                      'Total Fee',
                                      totalFamilyFee,
                                      Colors.white,
                                    ),
                                    Container(
                                      height: 35,
                                      width: 1,
                                      color: Colors.white.withOpacity(0.2),
                                    ),
                                    const SizedBox(width: 12),
                                    _buildSummaryValue(
                                      'Total Paid',
                                      totalFamilyPaid,
                                      const Color(0xFFB9F6CA),
                                    ),
                                    Container(
                                      height: 35,
                                      width: 1,
                                      color: Colors.white.withOpacity(0.2),
                                    ),
                                    const SizedBox(width: 12),
                                    _buildSummaryValue(
                                      'Remaining',
                                      totalFamilyRemaining,
                                      const Color(0xFFFFCDD2),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 26),

                          // CHILD SELECTOR
                          _buildSectionTitle(
                            'Select Student',
                            subtitle:
                                'Choose a child to view their course fees.',
                          ),
                          const SizedBox(height: 13),

                          SizedBox(
                            height: 48,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: childrenList.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 9),
                              itemBuilder: (context, index) {
                                final child = _asMap(childrenList[index]);

                                final childId = _toInt(
                                  _getValue(
                                    child,
                                    ['studentId', 'StudentId'],
                                  ),
                                );

                                final childName = _getValue(
                                  child,
                                  ['studentName', 'StudentName'],
                                  'Student',
                                ).toString();

                                final isSelected =
                                    childId == selectedStudentId;

                                return ChoiceChip(
                                  avatar: Icon(
                                    Icons.person_rounded,
                                    size: 17,
                                    color: isSelected
                                        ? Colors.white
                                        : primaryColor,
                                  ),
                                  label: Text(childName),
                                  selected: isSelected,
                                  showCheckmark: false,
                                  selectedColor: primaryColor,
                                  backgroundColor: Colors.white,
                                  labelStyle: TextStyle(
                                    color: isSelected
                                        ? Colors.white
                                        : textColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  side: BorderSide(
                                    color: isSelected
                                        ? primaryColor
                                        : Colors.grey.shade300,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(25),
                                  ),
                                  onSelected: (_) async {
                                    setState(() {
                                      selectedStudentId = childId;
                                    });

                                    await fetchStudentFees(childId);
                                  },
                                );
                              },
                            ),
                          ),

                          const SizedBox(height: 20),

                          if (currentStudent != null) ...[
                            _buildStudentSummary(currentStudent),
                            const SizedBox(height: 25),

                            _buildSectionTitle(
                              'Course Breakdown',
                              subtitle:
                                  'Payment details for each enrolled course.',
                            ),
                            const SizedBox(height: 13),

                            if (courses.isEmpty)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(22),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: Colors.grey.shade200,
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Icon(
                                      Icons.menu_book_outlined,
                                      color: Colors.grey.shade400,
                                      size: 35,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'No course fee records found.',
                                      style: TextStyle(
                                        color: Colors.grey.shade600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              ...courses.map((course) {
                                return _buildCourseCard(
                                  currentStudent!,
                                  _asMap(course),
                                );
                              }).toList(),
                          ],
                        ],
                      ),
                    ),
            ),
    );
  }
}




























// import 'dart:convert';
// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/services/api_client.dart';

// class ParentChildFee extends StatefulWidget {
//   const ParentChildFee({Key? key}) : super(key: key);

//   @override
//   State<ParentChildFee> createState() => _ParentChildFeeState();
// }

// class _ParentChildFeeState extends State<ParentChildFee> {
//   static const Color primaryColor = Color(0xFF1E8E7E);
//   static const Color secondaryColor = Color(0xFF6A1B9A);
//   static const Color backgroundColor = Color(0xFFF4F6F8);
//   static const Color textColor = Color(0xFF263238);

//   bool isLoading = true;
//   bool isSendingPayment = false;

//   Map<String, dynamic> feeData = {};
//   List<dynamic> childrenList = [];
//   int? selectedStudentId;

//   @override
//   void initState() {
//     super.initState();
//     fetchChildrenFee();
//   }

//   // =========================================================
//   // SAFE JSON HELPERS
//   // =========================================================

//   // Converts any Map (or anything else) into a safe Map<String, dynamic>.
//   Map<String, dynamic> _asMap(dynamic value) {
//     if (value is Map) {
//       return Map<String, dynamic>.from(value);
//     }
//     return <String, dynamic>{};
//   }

//   dynamic _getValue(
//     Map<String, dynamic> data,
//     List<String> possibleKeys, [
//     dynamic defaultValue,
//   ]) {
//     for (final key in possibleKeys) {
//       if (data.containsKey(key) && data[key] != null) {
//         return data[key];
//       }
//     }
//     return defaultValue;
//   }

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
//     if (value == null) return 0;
//     if (value is int) return value;
//     if (value is num) return value.toInt();

//     return int.tryParse(value.toString()) ?? 0;
//   }

//   String _formatNumber(dynamic value) {
//     final number = _toDouble(value);
//     final isWholeNumber = number == number.roundToDouble();

//     final text = isWholeNumber
//         ? number.toStringAsFixed(0)
//         : number.toStringAsFixed(2);

//     final parts = text.split('.');
//     final integerPart = parts[0];

//     final formattedInteger = integerPart.replaceAllMapped(
//       RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
//       (match) => '${match[1]},',
//     );

//     if (parts.length == 1 || parts[1] == '00') {
//       return formattedInteger;
//     }

//     return '$formattedInteger.${parts[1]}';
//   }

//   Map<String, dynamic> _decodeResponse(String body) {
//     if (body.trim().isEmpty) return {};

//     try {
//       final decoded = jsonDecode(body);

//       if (decoded is Map) {
//         return Map<String, dynamic>.from(decoded);
//       }

//       if (decoded is String) {
//         return {'message': decoded};
//       }

//       return {'message': decoded.toString()};
//     } catch (_) {
//       // Backend may return plain text instead of JSON.
//       return {'message': body.trim()};
//     }
//   }

//   String _getErrorMessage(String body, int statusCode) {
//     final data = _decodeResponse(body);

//     final message = _getValue(
//       data,
//       ['message', 'Message', 'error', 'Error', 'title'],
//     );

//     if (message != null && message.toString().trim().isNotEmpty) {
//       return message.toString();
//     }

//     final remaining = _getValue(
//       data,
//       ['remaining_classes', 'remainingClasses'],
//     );

//     if (remaining != null) {
//       return 'Payment could not be completed. Remaining classes: $remaining';
//     }

//     return 'Request failed. Status code: $statusCode';
//   }

//   int _childId(dynamic child) {
//     return _toInt(
//       _getValue(_asMap(child), ['studentId', 'StudentId']),
//     );
//   }

//   // =========================================================
//   // FETCH CHILDREN FEE
//   // =========================================================

//   Future<void> fetchChildrenFee() async {
//     if (!mounted) return;

//     setState(() {
//       isLoading = true;
//     });

//     try {
//       final response = await ApiClient.get('/api/Parent/children-fee');

//       if (!mounted) return;

//       if (response.statusCode == 200) {
//         final data = _decodeResponse(response.body);

//         final rawChildren = _getValue(
//           data,
//           ['children', 'Children'],
//           [],
//         );

//         final loadedChildren =
//             rawChildren is List ? rawChildren : <dynamic>[];

//         setState(() {
//           feeData = data;
//           childrenList = loadedChildren;

//           // Keep the selected child if they still exist.
//           if (selectedStudentId != null) {
//             final stillExists = childrenList.any(
//               (child) => _childId(child) == selectedStudentId,
//             );

//             if (!stillExists) {
//               selectedStudentId = null;
//             }
//           }

//           if (childrenList.isNotEmpty && selectedStudentId == null) {
//             selectedStudentId = _childId(childrenList.first);
//           }

//           isLoading = false;
//         });
//       } else {
//         setState(() {
//           isLoading = false;
//         });

//         _showSnackBar(
//           _getErrorMessage(response.body, response.statusCode),
//           isError: true,
//         );
//       }
//     } catch (e) {
//       if (!mounted) return;

//       setState(() {
//         isLoading = false;
//       });

//       _showSnackBar('Unable to load fee statement: $e', isError: true);
//     }
//   }

//   // =========================================================
//   // SEND PAYMENT API
//   // =========================================================

//   Future<void> sendPayment(int feeId, double amount) async {
//     if (isSendingPayment || !mounted) return;

//     setState(() {
//       isSendingPayment = true;
//     });

//     try {
//       // Backend:
//       // POST /api/Parent/send-payment
//       // { "feeId": 1, "amount": 2500 }

//       final response = await ApiClient.post(
//         '/api/Parent/send-payment',
//         {
//           'feeId': feeId,
//           'amount': amount,
//         },
//       );

//       if (!mounted) return;

//       final responseData = _decodeResponse(response.body);

//       if (response.statusCode >= 200 &&
//           response.statusCode < 300) {
//         final message = _getValue(
//           responseData,
//           ['message', 'Message'],
//           'Payment Sent Successfully.',
//         );

//         _showSnackBar(message.toString(), isSuccess: true);

//         // Refresh the fee statement after successful payment.
//         await fetchChildrenFee();
//       } else {
//         _showSnackBar(
//           _getErrorMessage(response.body, response.statusCode),
//           isError: true,
//         );
//       }
//     } catch (e) {
//       if (!mounted) return;

//       _showSnackBar('Payment failed: $e', isError: true);
//     } finally {
//       if (mounted) {
//         setState(() {
//           isSendingPayment = false;
//         });
//       }
//     }
//   }

//   // =========================================================
//   // PAYMENT DIALOG
//   // =========================================================

//   Future<void> _showPaymentDialog(
//     bool isFullPayment,
//     Map<String, dynamic> selectedChild,
//     Map<String, dynamic> courseFee,
//   ) async {
//     final remainingBalance = _toDouble(
//       _getValue(courseFee, ['remaining', 'Remaining'], 0),
//     );

//     if (remainingBalance <= 0) {
//       _showSnackBar('There is no remaining balance.', isError: true);
//       return;
//     }

//     final controller = TextEditingController();

//     if (isFullPayment) {
//       controller.text = remainingBalance.toStringAsFixed(2);
//     }

//     String? validationError;

//     final studentName = _getValue(
//       selectedChild,
//       ['studentName', 'StudentName'],
//       'Student',
//     ).toString();

//     final enteredAmount = await showDialog<double>(
//       context: context,
//       barrierDismissible: false,
//       builder: (dialogContext) {
//         return StatefulBuilder(
//           builder: (context, dialogSetState) {
//             return Dialog(
//               insetPadding: const EdgeInsets.symmetric(
//                 horizontal: 16,
//                 vertical: 24,
//               ),
//               shape: RoundedRectangleBorder(
//                 borderRadius: BorderRadius.circular(22),
//               ),
//               child: ConstrainedBox(
//                 constraints: const BoxConstraints(maxWidth: 480),
//                 // Scrollable so the keyboard never causes an overflow.
//                 child: SingleChildScrollView(
//                   padding: const EdgeInsets.all(22),
//                   child: Column(
//                     mainAxisSize: MainAxisSize.min,
//                     crossAxisAlignment: CrossAxisAlignment.start,
//                     children: [
//                       Center(
//                         child: Container(
//                           height: 54,
//                           width: 54,
//                           decoration: BoxDecoration(
//                             color: primaryColor.withOpacity(0.10),
//                             borderRadius: BorderRadius.circular(17),
//                           ),
//                           child: const Icon(
//                             Icons.account_balance_wallet_outlined,
//                             color: primaryColor,
//                             size: 28,
//                           ),
//                         ),
//                       ),
//                       const SizedBox(height: 16),
//                       Center(
//                         child: Text(
//                           isFullPayment
//                               ? 'Full Fee Payment'
//                               : 'Partial Fee Payment',
//                           textAlign: TextAlign.center,
//                           style: const TextStyle(
//                             fontSize: 19,
//                             fontWeight: FontWeight.bold,
//                             color: textColor,
//                           ),
//                         ),
//                       ),
//                       const SizedBox(height: 5),
//                       Center(
//                         child: Text(
//                           studentName,
//                           maxLines: 1,
//                           overflow: TextOverflow.ellipsis,
//                           style: TextStyle(
//                             fontSize: 13,
//                             color: Colors.grey.shade600,
//                           ),
//                         ),
//                       ),
//                       const SizedBox(height: 22),

//                       // Remaining balance
//                       Container(
//                         width: double.infinity,
//                         padding: const EdgeInsets.all(16),
//                         decoration: BoxDecoration(
//                           color: backgroundColor,
//                           borderRadius: BorderRadius.circular(15),
//                           border: Border.all(color: Colors.grey.shade200),
//                         ),
//                         child: Column(
//                           children: [
//                             Text(
//                               'REMAINING BALANCE',
//                               style: TextStyle(
//                                 color: Colors.grey.shade600,
//                                 fontSize: 10,
//                                 fontWeight: FontWeight.bold,
//                                 letterSpacing: 1,
//                               ),
//                             ),
//                             const SizedBox(height: 7),
//                             FittedBox(
//                               fit: BoxFit.scaleDown,
//                               child: Text(
//                                 'Rs. ${_formatNumber(remainingBalance)}',
//                                 style: const TextStyle(
//                                   color: primaryColor,
//                                   fontSize: 25,
//                                   fontWeight: FontWeight.bold,
//                                 ),
//                               ),
//                             ),
//                           ],
//                         ),
//                       ),
//                       const SizedBox(height: 20),

//                       const Text(
//                         'Payment Amount',
//                         style: TextStyle(
//                           fontWeight: FontWeight.w600,
//                           fontSize: 13,
//                           color: textColor,
//                         ),
//                       ),
//                       const SizedBox(height: 9),

//                       TextField(
//                         controller: controller,
//                         enabled: !isFullPayment,
//                         keyboardType:
//                             const TextInputType.numberWithOptions(
//                           decimal: true,
//                         ),
//                         decoration: InputDecoration(
//                           prefixText: 'Rs. ',
//                           hintText: 'Enter amount',
//                           filled: true,
//                           fillColor: Colors.grey.shade50,
//                           errorText: validationError,
//                           contentPadding: const EdgeInsets.symmetric(
//                             horizontal: 15,
//                             vertical: 15,
//                           ),
//                           border: OutlineInputBorder(
//                             borderRadius: BorderRadius.circular(12),
//                           ),
//                           enabledBorder: OutlineInputBorder(
//                             borderRadius: BorderRadius.circular(12),
//                             borderSide: BorderSide(
//                               color: Colors.grey.shade300,
//                             ),
//                           ),
//                           focusedBorder: OutlineInputBorder(
//                             borderRadius: BorderRadius.circular(12),
//                             borderSide: const BorderSide(
//                               color: primaryColor,
//                               width: 1.5,
//                             ),
//                           ),
//                         ),
//                       ),

//                       if (isFullPayment) ...[
//                         const SizedBox(height: 8),
//                         Text(
//                           'The full remaining balance will be submitted.',
//                           style: TextStyle(
//                             fontSize: 11,
//                             color: Colors.grey.shade600,
//                           ),
//                         ),
//                       ],

//                       const SizedBox(height: 24),

//                       Row(
//                         children: [
//                           Expanded(
//                             child: OutlinedButton(
//                               onPressed: () {
//                                 Navigator.pop(dialogContext);
//                               },
//                               style: OutlinedButton.styleFrom(
//                                 foregroundColor: Colors.grey.shade700,
//                                 padding: const EdgeInsets.symmetric(
//                                   vertical: 13,
//                                 ),
//                                 side: BorderSide(
//                                   color: Colors.grey.shade300,
//                                 ),
//                                 shape: RoundedRectangleBorder(
//                                   borderRadius: BorderRadius.circular(11),
//                                 ),
//                               ),
//                               child: const Text('Cancel'),
//                             ),
//                           ),
//                           const SizedBox(width: 12),
//                           Expanded(
//                             child: ElevatedButton(
//                               onPressed: () {
//                                 final amount = double.tryParse(
//                                   controller.text.trim(),
//                                 );

//                                 if (amount == null || amount <= 0) {
//                                   dialogSetState(() {
//                                     validationError =
//                                         'Enter a valid payment amount.';
//                                   });
//                                   return;
//                                 }

//                                 if (amount > remainingBalance) {
//                                   dialogSetState(() {
//                                     validationError =
//                                         'Amount exceeds remaining balance.';
//                                   });
//                                   return;
//                                 }

//                                 Navigator.pop(dialogContext, amount);
//                               },
//                               style: ElevatedButton.styleFrom(
//                                 backgroundColor: primaryColor,
//                                 foregroundColor: Colors.white,
//                                 padding: const EdgeInsets.symmetric(
//                                   vertical: 13,
//                                 ),
//                                 elevation: 0,
//                                 shape: RoundedRectangleBorder(
//                                   borderRadius: BorderRadius.circular(11),
//                                 ),
//                               ),
//                               child: const Text(
//                                 'Continue',
//                                 style: TextStyle(
//                                   fontWeight: FontWeight.bold,
//                                 ),
//                               ),
//                             ),
//                           ),
//                         ],
//                       ),
//                     ],
//                   ),
//                 ),
//               ),
//             );
//           },
//         );
//       },
//     );

//     // IMPORTANT: dispose AFTER the dialog close animation finishes.
//     // Disposing immediately caused the red error screen
//     // ("TextEditingController used after being disposed").
//     Future.delayed(const Duration(milliseconds: 500), () {
//       controller.dispose();
//     });

//     if (enteredAmount == null || !mounted) return;

//     final feeId = _toInt(
//       _getValue(courseFee, ['feeId', 'FeeId']),
//     );

//     if (feeId <= 0) {
//       _showSnackBar(
//         'Invalid fee ID. Please refresh and try again.',
//         isError: true,
//       );
//       return;
//     }

//     // Let the dialog finish closing before updating the screen.
//     await Future.delayed(const Duration(milliseconds: 250));

//     if (!mounted) return;

//     await sendPayment(feeId, enteredAmount);
//   }

//   // =========================================================
//   // SNACKBAR
//   // =========================================================

//   void _showSnackBar(
//     String message, {
//     bool isError = false,
//     bool isSuccess = false,
//   }) {
//     if (!mounted) return;

//     final color = isError
//         ? Colors.red.shade700
//         : isSuccess
//             ? Colors.green.shade700
//             : primaryColor;

//     ScaffoldMessenger.of(context)
//       ..hideCurrentSnackBar()
//       ..showSnackBar(
//         SnackBar(
//           content: Text(
//             message,
//             style: const TextStyle(
//               color: Colors.white,
//               fontWeight: FontWeight.w500,
//             ),
//           ),
//           backgroundColor: color,
//           behavior: SnackBarBehavior.floating,
//           margin: const EdgeInsets.all(14),
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(12),
//           ),
//         ),
//       );
//   }

//   // =========================================================
//   // REUSABLE WIDGETS
//   // =========================================================

//   Widget _buildLogo({double size = 38}) {
//     return Container(
//       height: size,
//       width: size,
//       padding: const EdgeInsets.all(4),
//       decoration: BoxDecoration(
//         color: primaryColor.withOpacity(0.08),
//         borderRadius: BorderRadius.circular(12),
//       ),
//       child: Image.asset(
//         'assets/images/logo.png',
//         fit: BoxFit.contain,
//         errorBuilder: (context, error, stackTrace) {
//           return const Icon(
//             Icons.school_rounded,
//             color: primaryColor,
//             size: 27,
//           );
//         },
//       ),
//     );
//   }

//   Widget _buildSectionTitle(String title, {String? subtitle}) {
//     return Column(
//       crossAxisAlignment: CrossAxisAlignment.start,
//       children: [
//         Text(
//           title,
//           style: const TextStyle(
//             fontSize: 17,
//             fontWeight: FontWeight.bold,
//             color: textColor,
//           ),
//         ),
//         if (subtitle != null) ...[
//           const SizedBox(height: 4),
//           Text(
//             subtitle,
//             style: TextStyle(
//               fontSize: 12,
//               color: Colors.grey.shade600,
//             ),
//           ),
//         ],
//       ],
//     );
//   }

//   Widget _buildSummaryValue(
//     String label,
//     dynamic value,
//     Color valueColor,
//   ) {
//     return Expanded(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             label,
//             maxLines: 1,
//             overflow: TextOverflow.ellipsis,
//             style: TextStyle(
//               fontSize: 11,
//               color: Colors.white.withOpacity(0.65),
//             ),
//           ),
//           const SizedBox(height: 6),
//           FittedBox(
//             fit: BoxFit.scaleDown,
//             alignment: Alignment.centerLeft,
//             child: Text(
//               'Rs. ${_formatNumber(value)}',
//               style: TextStyle(
//                 color: valueColor,
//                 fontSize: 15,
//                 fontWeight: FontWeight.bold,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildStudentSummary(Map<String, dynamic> student) {
//     final totalFee = _getValue(student, ['totalFee', 'TotalFee'], 0);
//     final totalPaid = _getValue(student, ['totalPaid', 'TotalPaid'], 0);
//     final totalRemaining =
//         _getValue(student, ['totalRemaining', 'TotalRemaining'], 0);

//     final studentName =
//         _getValue(student, ['studentName', 'StudentName'], 'Student');

//     return Container(
//       padding: const EdgeInsets.all(17),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(18),
//         border: Border.all(color: Colors.grey.shade200),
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
//                 height: 40,
//                 width: 40,
//                 decoration: BoxDecoration(
//                   color: primaryColor.withOpacity(0.10),
//                   borderRadius: BorderRadius.circular(12),
//                 ),
//                 child: const Icon(
//                   Icons.person_outline_rounded,
//                   color: primaryColor,
//                 ),
//               ),
//               const SizedBox(width: 11),
//               Expanded(
//                 child: Text(
//                   '$studentName\u2019s Fee Summary',
//                   maxLines: 2,
//                   overflow: TextOverflow.ellipsis,
//                   style: const TextStyle(
//                     fontWeight: FontWeight.bold,
//                     fontSize: 15,
//                     color: textColor,
//                   ),
//                 ),
//               ),
//             ],
//           ),
//           const Padding(
//             padding: EdgeInsets.symmetric(vertical: 15),
//             child: Divider(height: 1),
//           ),
//           Row(
//             children: [
//               _buildStudentAmount('Total Fee', totalFee, textColor),
//               _buildStudentAmount('Paid', totalPaid, Colors.green.shade700),
//               _buildStudentAmount(
//                 'Remaining',
//                 totalRemaining,
//                 Colors.red.shade700,
//               ),
//             ],
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildStudentAmount(
//     String title,
//     dynamic amount,
//     Color color,
//   ) {
//     return Expanded(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             title,
//             style: TextStyle(
//               fontSize: 11,
//               color: Colors.grey.shade600,
//             ),
//           ),
//           const SizedBox(height: 5),
//           FittedBox(
//             fit: BoxFit.scaleDown,
//             alignment: Alignment.centerLeft,
//             child: Text(
//               'Rs. ${_formatNumber(amount)}',
//               style: TextStyle(
//                 fontSize: 13,
//                 fontWeight: FontWeight.bold,
//                 color: color,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // Button content that always fits its width (no right overflow).
//   Widget _buttonContent(IconData icon, String label) {
//     return FittedBox(
//       fit: BoxFit.scaleDown,
//       child: Row(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           Icon(icon, size: 17),
//           const SizedBox(width: 6),
//           Text(label),
//         ],
//       ),
//     );
//   }

//   Widget _buildCourseCard(
//     Map<String, dynamic> student,
//     Map<String, dynamic> courseFee,
//   ) {
//     final totalFee = _toDouble(
//       _getValue(courseFee, ['totalFee', 'TotalFee'], 0),
//     );

//     final paid = _toDouble(
//       _getValue(courseFee, ['paid', 'Paid'], 0),
//     );

//     final remaining = _toDouble(
//       _getValue(courseFee, ['remaining', 'Remaining'], 0),
//     );

//     final isPaid = remaining <= 0;
//     final courseName = _getValue(
//       courseFee,
//       ['course', 'Course'],
//       'Course',
//     ).toString();

//     final tutorName = _getValue(
//       courseFee,
//       ['tutor', 'Tutor'],
//       'Instructor',
//     ).toString();

//     return Container(
//       margin: const EdgeInsets.only(bottom: 14),
//       padding: const EdgeInsets.all(17),
//       decoration: BoxDecoration(
//         color: Colors.white,
//         borderRadius: BorderRadius.circular(18),
//         border: Border.all(color: Colors.grey.shade200),
//         boxShadow: [
//           BoxShadow(
//             color: Colors.black.withOpacity(0.025),
//             blurRadius: 10,
//             offset: const Offset(0, 3),
//           ),
//         ],
//       ),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             crossAxisAlignment: CrossAxisAlignment.start,
//             children: [
//               Container(
//                 height: 43,
//                 width: 43,
//                 decoration: BoxDecoration(
//                   color: secondaryColor.withOpacity(0.08),
//                   borderRadius: BorderRadius.circular(13),
//                 ),
//                 child: const Icon(
//                   Icons.menu_book_rounded,
//                   color: secondaryColor,
//                   size: 22,
//                 ),
//               ),
//               const SizedBox(width: 12),
//               Expanded(
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.start,
//                   children: [
//                     Text(
//                       courseName,
//                       maxLines: 2,
//                       overflow: TextOverflow.ellipsis,
//                       style: const TextStyle(
//                         fontSize: 15,
//                         fontWeight: FontWeight.bold,
//                         color: textColor,
//                       ),
//                     ),
//                     const SizedBox(height: 5),
//                     Row(
//                       children: [
//                         Icon(
//                           Icons.person_outline,
//                           size: 14,
//                           color: Colors.grey.shade600,
//                         ),
//                         const SizedBox(width: 4),
//                         Expanded(
//                           child: Text(
//                             tutorName,
//                             maxLines: 1,
//                             overflow: TextOverflow.ellipsis,
//                             style: TextStyle(
//                               fontSize: 12,
//                               color: Colors.grey.shade600,
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),
//                   ],
//                 ),
//               ),
//               const SizedBox(width: 8),
//               Container(
//                 padding: const EdgeInsets.symmetric(
//                   horizontal: 10,
//                   vertical: 6,
//                 ),
//                 decoration: BoxDecoration(
//                   color: isPaid
//                       ? Colors.green.shade50
//                       : Colors.orange.shade50,
//                   borderRadius: BorderRadius.circular(20),
//                 ),
//                 child: Text(
//                   isPaid ? 'Paid' : 'Pending',
//                   style: TextStyle(
//                     fontSize: 11,
//                     fontWeight: FontWeight.bold,
//                     color: isPaid
//                         ? Colors.green.shade700
//                         : Colors.orange.shade800,
//                   ),
//                 ),
//               ),
//             ],
//           ),

//           const SizedBox(height: 18),

//           // Course fee details
//           Container(
//             padding: const EdgeInsets.all(13),
//             decoration: BoxDecoration(
//               color: backgroundColor,
//               borderRadius: BorderRadius.circular(13),
//             ),
//             child: Row(
//               children: [
//                 _buildCourseAmount('Total Fee', totalFee, textColor),
//                 _buildCourseAmount('Paid', paid, Colors.green.shade700),
//                 _buildCourseAmount(
//                   'Remaining',
//                   remaining,
//                   isPaid ? Colors.green.shade700 : Colors.red.shade700,
//                 ),
//               ],
//             ),
//           ),

//           if (!isPaid) ...[
//             const SizedBox(height: 16),
//             Row(
//               children: [
//                 Expanded(
//                   child: ElevatedButton(
//                     onPressed: isSendingPayment
//                         ? null
//                         : () => _showPaymentDialog(
//                               true,
//                               student,
//                               courseFee,
//                             ),
//                     style: ElevatedButton.styleFrom(
//                       backgroundColor: primaryColor,
//                       foregroundColor: Colors.white,
//                       disabledBackgroundColor: Colors.grey.shade300,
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
//                       'Pay Full',
//                     ),
//                   ),
//                 ),
//                 const SizedBox(width: 10),
//                 Expanded(
//                   child: OutlinedButton(
//                     onPressed: isSendingPayment
//                         ? null
//                         : () => _showPaymentDialog(
//                               false,
//                               student,
//                               courseFee,
//                             ),
//                     style: OutlinedButton.styleFrom(
//                       foregroundColor: primaryColor,
//                       side: const BorderSide(color: primaryColor),
//                       padding: const EdgeInsets.symmetric(
//                         vertical: 13,
//                         horizontal: 6,
//                       ),
//                       shape: RoundedRectangleBorder(
//                         borderRadius: BorderRadius.circular(11),
//                       ),
//                     ),
//                     child: _buttonContent(
//                       Icons.payments_outlined,
//                       'Partial Pay',
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ] else ...[
//             const SizedBox(height: 13),
//             Row(
//               children: [
//                 Icon(
//                   Icons.verified_rounded,
//                   size: 17,
//                   color: Colors.green.shade700,
//                 ),
//                 const SizedBox(width: 7),
//                 Expanded(
//                   child: Text(
//                     'This course fee has been fully paid.',
//                     style: TextStyle(
//                       fontSize: 12,
//                       color: Colors.green.shade700,
//                       fontWeight: FontWeight.w600,
//                     ),
//                   ),
//                 ),
//               ],
//             ),
//           ],
//         ],
//       ),
//     );
//   }

//   Widget _buildCourseAmount(
//     String title,
//     double amount,
//     Color color,
//   ) {
//     return Expanded(
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             title,
//             style: TextStyle(
//               fontSize: 10,
//               color: Colors.grey.shade600,
//             ),
//           ),
//           const SizedBox(height: 5),
//           FittedBox(
//             fit: BoxFit.scaleDown,
//             alignment: Alignment.centerLeft,
//             child: Text(
//               'Rs. ${_formatNumber(amount)}',
//               style: TextStyle(
//                 fontSize: 12,
//                 fontWeight: FontWeight.bold,
//                 color: color,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildEmptyState() {
//     return Center(
//       child: Padding(
//         padding: const EdgeInsets.symmetric(
//           horizontal: 30,
//           vertical: 65,
//         ),
//         child: Column(
//           children: [
//             Container(
//               height: 85,
//               width: 85,
//               decoration: BoxDecoration(
//                 color: primaryColor.withOpacity(0.08),
//                 borderRadius: BorderRadius.circular(25),
//               ),
//               child: const Icon(
//                 Icons.receipt_long_outlined,
//                 size: 42,
//                 color: primaryColor,
//               ),
//             ),
//             const SizedBox(height: 18),
//             const Text(
//               'No Fee Records Found',
//               style: TextStyle(
//                 fontSize: 18,
//                 fontWeight: FontWeight.bold,
//                 color: textColor,
//               ),
//             ),
//             const SizedBox(height: 8),
//             Text(
//               'There are currently no fee records available for your children.',
//               textAlign: TextAlign.center,
//               style: TextStyle(
//                 fontSize: 13,
//                 height: 1.5,
//                 color: Colors.grey.shade600,
//               ),
//             ),
//             const SizedBox(height: 20),
//             OutlinedButton.icon(
//               onPressed: fetchChildrenFee,
//               icon: const Icon(Icons.refresh),
//               label: const Text('Refresh'),
//               style: OutlinedButton.styleFrom(
//                 foregroundColor: primaryColor,
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }

//   // =========================================================
//   // MAIN UI
//   // =========================================================

//   @override
//   Widget build(BuildContext context) {
//     final totalFamilyFee = _getValue(
//       feeData,
//       ['totalFee', 'TotalFee'],
//       0,
//     );

//     final totalFamilyPaid = _getValue(
//       feeData,
//       ['totalPaid', 'TotalPaid'],
//       0,
//     );

//     final totalFamilyRemaining = _getValue(
//       feeData,
//       ['totalRemaining', 'TotalRemaining'],
//       0,
//     );

//     Map<String, dynamic>? currentStudent;

//     if (childrenList.isNotEmpty) {
//       for (final child in childrenList) {
//         if (_childId(child) == selectedStudentId) {
//           currentStudent = _asMap(child);
//           break;
//         }
//       }

//       currentStudent ??= _asMap(childrenList.first);
//     }

//     final rawCourses = currentStudent == null
//         ? null
//         : _getValue(currentStudent, ['courses', 'Courses'], []);

//     final List<dynamic> courses =
//         rawCourses is List ? rawCourses : <dynamic>[];

//     return Scaffold(
//       backgroundColor: backgroundColor,
//       appBar: AppBar(
//         backgroundColor: Colors.white,
//         elevation: 0,
//         surfaceTintColor: Colors.white,
//         leading: IconButton(
//           icon: const Icon(
//             Icons.arrow_back_rounded,
//             color: textColor,
//           ),
//           onPressed: () => Navigator.of(context).pop(),
//         ),
//         title: Row(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             _buildLogo(size: 35),
//             const SizedBox(width: 10),
//             const Flexible(
//               child: Column(
//                 crossAxisAlignment: CrossAxisAlignment.start,
//                 mainAxisSize: MainAxisSize.min,
//                 children: [
//                   Text(
//                     'House of Tutor',
//                     maxLines: 1,
//                     overflow: TextOverflow.ellipsis,
//                     style: TextStyle(
//                       fontSize: 15,
//                       fontWeight: FontWeight.bold,
//                       color: textColor,
//                     ),
//                   ),
//                   Text(
//                     'Family Fee Statement',
//                     maxLines: 1,
//                     overflow: TextOverflow.ellipsis,
//                     style: TextStyle(
//                       fontSize: 10,
//                       color: Colors.grey,
//                       fontWeight: FontWeight.normal,
//                     ),
//                   ),
//                 ],
//               ),
//             ),
//           ],
//         ),
//         actions: [
//           IconButton(
//             tooltip: 'Refresh',
//             onPressed: isLoading ? null : fetchChildrenFee,
//             icon: const Icon(
//               Icons.refresh_rounded,
//               color: primaryColor,
//             ),
//           ),
//           const SizedBox(width: 5),
//         ],
//       ),
//       body: isLoading
//           ? const Center(
//               child: CircularProgressIndicator(
//                 color: primaryColor,
//               ),
//             )
//           : RefreshIndicator(
//               color: primaryColor,
//               onRefresh: fetchChildrenFee,
//               child: childrenList.isEmpty
//                   ? ListView(
//                       physics: const AlwaysScrollableScrollPhysics(),
//                       children: [
//                         _buildEmptyState(),
//                       ],
//                     )
//                   : SingleChildScrollView(
//                       physics: const AlwaysScrollableScrollPhysics(),
//                       padding: const EdgeInsets.fromLTRB(17, 20, 17, 30),
//                       child: Column(
//                         crossAxisAlignment: CrossAxisAlignment.start,
//                         children: [
//                           // Page heading
//                           const Text(
//                             'Family Statement',
//                             style: TextStyle(
//                               fontSize: 23,
//                               fontWeight: FontWeight.bold,
//                               color: textColor,
//                             ),
//                           ),
//                           const SizedBox(height: 5),
//                           Text(
//                             'Manage and review your children\u2019s course payments.',
//                             style: TextStyle(
//                               fontSize: 12,
//                               color: Colors.grey.shade600,
//                             ),
//                           ),
//                           const SizedBox(height: 20),

//                           // Overall family summary
//                           Container(
//                             width: double.infinity,
//                             padding: const EdgeInsets.all(20),
//                             decoration: BoxDecoration(
//                               gradient: const LinearGradient(
//                                 colors: [
//                                   Color(0xFF173D45),
//                                   Color(0xFF1E8E7E),
//                                 ],
//                                 begin: Alignment.topLeft,
//                                 end: Alignment.bottomRight,
//                               ),
//                               borderRadius: BorderRadius.circular(21),
//                               boxShadow: [
//                                 BoxShadow(
//                                   color: primaryColor.withOpacity(0.20),
//                                   blurRadius: 16,
//                                   offset: const Offset(0, 7),
//                                 ),
//                               ],
//                             ),
//                             child: Column(
//                               crossAxisAlignment: CrossAxisAlignment.start,
//                               children: [
//                                 Row(
//                                   mainAxisAlignment:
//                                       MainAxisAlignment.spaceBetween,
//                                   children: [
//                                     Text(
//                                       'FAMILY OVERVIEW',
//                                       style: TextStyle(
//                                         color: Colors.white.withOpacity(0.75),
//                                         fontSize: 10,
//                                         fontWeight: FontWeight.bold,
//                                         letterSpacing: 1.3,
//                                       ),
//                                     ),
//                                     Container(
//                                       padding: const EdgeInsets.all(9),
//                                       decoration: BoxDecoration(
//                                         color: Colors.white.withOpacity(0.14),
//                                         borderRadius:
//                                             BorderRadius.circular(11),
//                                       ),
//                                       child: const Icon(
//                                         Icons.account_balance_wallet_outlined,
//                                         color: Colors.white,
//                                         size: 21,
//                                       ),
//                                     ),
//                                   ],
//                                 ),
//                                 const SizedBox(height: 18),
//                                 Text(
//                                   'Total Remaining Balance',
//                                   style: TextStyle(
//                                     color: Colors.white.withOpacity(0.8),
//                                     fontSize: 12,
//                                   ),
//                                 ),
//                                 const SizedBox(height: 5),
//                                 FittedBox(
//                                   fit: BoxFit.scaleDown,
//                                   child: Text(
//                                     'Rs. ${_formatNumber(totalFamilyRemaining)}',
//                                     style: const TextStyle(
//                                       color: Colors.white,
//                                       fontSize: 30,
//                                       fontWeight: FontWeight.bold,
//                                     ),
//                                   ),
//                                 ),
//                                 const SizedBox(height: 20),
//                                 Container(
//                                   height: 1,
//                                   color: Colors.white.withOpacity(0.20),
//                                 ),
//                                 const SizedBox(height: 17),
//                                 Row(
//                                   children: [
//                                     _buildSummaryValue(
//                                       'Total Fee',
//                                       totalFamilyFee,
//                                       Colors.white,
//                                     ),
//                                     Container(
//                                       height: 35,
//                                       width: 1,
//                                       color: Colors.white.withOpacity(0.2),
//                                     ),
//                                     const SizedBox(width: 14),
//                                     _buildSummaryValue(
//                                       'Total Paid',
//                                       totalFamilyPaid,
//                                       const Color(0xFFB9F6CA),
//                                     ),
//                                     Container(
//                                       height: 35,
//                                       width: 1,
//                                       color: Colors.white.withOpacity(0.2),
//                                     ),
//                                     const SizedBox(width: 14),
//                                     _buildSummaryValue(
//                                       'Remaining',
//                                       totalFamilyRemaining,
//                                       const Color(0xFFFFCDD2),
//                                     ),
//                                   ],
//                                 ),
//                               ],
//                             ),
//                           ),

//                           const SizedBox(height: 26),

//                           // Student selector
//                           _buildSectionTitle(
//                             'Select Student',
//                             subtitle:
//                                 'Choose a child to view their course fees.',
//                           ),
//                           const SizedBox(height: 13),

//                           SizedBox(
//                             height: 48,
//                             child: ListView.separated(
//                               scrollDirection: Axis.horizontal,
//                               itemCount: childrenList.length,
//                               separatorBuilder: (_, __) =>
//                                   const SizedBox(width: 9),
//                               itemBuilder: (context, index) {
//                                 final child = _asMap(childrenList[index]);

//                                 final childId = _toInt(
//                                   _getValue(
//                                     child,
//                                     ['studentId', 'StudentId'],
//                                   ),
//                                 );

//                                 final childName = _getValue(
//                                   child,
//                                   ['studentName', 'StudentName'],
//                                   'Student',
//                                 ).toString();

//                                 final isSelected =
//                                     childId == selectedStudentId;

//                                 return ChoiceChip(
//                                   avatar: Icon(
//                                     Icons.person_rounded,
//                                     size: 17,
//                                     color: isSelected
//                                         ? Colors.white
//                                         : primaryColor,
//                                   ),
//                                   label: Text(childName),
//                                   selected: isSelected,
//                                   showCheckmark: false,
//                                   selectedColor: primaryColor,
//                                   backgroundColor: Colors.white,
//                                   labelStyle: TextStyle(
//                                     color: isSelected
//                                         ? Colors.white
//                                         : textColor,
//                                     fontSize: 12,
//                                     fontWeight: FontWeight.w600,
//                                   ),
//                                   side: BorderSide(
//                                     color: isSelected
//                                         ? primaryColor
//                                         : Colors.grey.shade300,
//                                   ),
//                                   shape: RoundedRectangleBorder(
//                                     borderRadius: BorderRadius.circular(25),
//                                   ),
//                                   onSelected: (_) {
//                                     setState(() {
//                                       selectedStudentId = childId;
//                                     });
//                                   },
//                                 );
//                               },
//                             ),
//                           ),

//                           const SizedBox(height: 20),

//                           if (currentStudent != null) ...[
//                             _buildStudentSummary(currentStudent),
//                             const SizedBox(height: 25),

//                             _buildSectionTitle(
//                               'Course Breakdown',
//                               subtitle:
//                                   'Payment details for each enrolled course.',
//                             ),
//                             const SizedBox(height: 13),

//                             if (courses.isEmpty)
//                               Container(
//                                 width: double.infinity,
//                                 padding: const EdgeInsets.all(22),
//                                 decoration: BoxDecoration(
//                                   color: Colors.white,
//                                   borderRadius: BorderRadius.circular(16),
//                                   border: Border.all(
//                                     color: Colors.grey.shade200,
//                                   ),
//                                 ),
//                                 child: Column(
//                                   children: [
//                                     Icon(
//                                       Icons.menu_book_outlined,
//                                       color: Colors.grey.shade400,
//                                       size: 35,
//                                     ),
//                                     const SizedBox(height: 10),
//                                     Text(
//                                       'No course fee records found.',
//                                       style: TextStyle(
//                                         color: Colors.grey.shade600,
//                                         fontSize: 13,
//                                       ),
//                                     ),
//                                   ],
//                                 ),
//                               )
//                             else
//                               ...courses.map((course) {
//                                 return _buildCourseCard(
//                                   currentStudent!,
//                                   _asMap(course),
//                                 );
//                               }).toList(),
//                           ],
//                         ],
//                       ),
//                     ),
//             ),
//     );
//   }
// }
