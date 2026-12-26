import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicWidgets.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/academic_service.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

/// Study group fees of the student, or of the parent's children.
class StudyGroupFees extends StatefulWidget {
  const StudyGroupFees({super.key, this.isParent = false});

  final bool isParent;

  @override
  State<StudyGroupFees> createState() => _StudyGroupFeesState();
}

class _StudyGroupFeesState extends State<StudyGroupFees> {
  final _page = GlobalKey<AttendancePageState<Map<String, dynamic>>>();

  Future<void> _pay(Map<String, dynamic> fee) async {
    final paid = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PayDialog(fee: fee),
    );
    if (paid == true) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => AttendancePage<Map<String, dynamic>>(
        key: _page,
        title: 'Study Group Fees',
        load: () async =>
            Map<String, dynamic>.from(await AcademicService.get('/api/GroupFee/mine') as Map),
        builder: (context, data) {
          final fees = rows(data['fees']);
          final running = rows(data['running']);
          return [
            if (fees.isEmpty && running.isEmpty)
              const AttendanceEmpty('No study group fees.'),
            for (final fee in fees) _feeCard(fee),
            if (running.isNotEmpty) ...[
              const AttendanceSection('So far, not payable yet'),
              const AttendanceNote(
                  'Payable when the group ends or the student leaves it.'),
              for (final r in running)
                AttendanceCard(children: [
                  AttendanceTitle('${r['groupName']}'),
                  if (widget.isParent) AttendanceNote('${r['studentName']}'),
                  AttendanceNote('${r['courseTitle']}'),
                  AttendanceNote('${r['sessions']} class(es) · Rs. ${num2(r['amount'])}'),
                ]),
            ],
          ];
        },
      );

  Widget _feeCard(Map<String, dynamic> fee) {
    final remaining = fee['remaining'] as num;
    final awaiting = fee['awaiting'] == true;
    final status = remaining <= 0 ? 'Paid' : awaiting ? 'Awaiting tutor' : 'Unpaid';
    return AttendanceCard(children: [
      AttendanceTitle('${fee['groupName']}'),
      if (widget.isParent) AttendanceNote('${fee['studentName']}'),
      AttendanceNote('${fee['courseTitle']} · ${fee['tutorName']}'),
      AttendanceNote('${fee['sessions']} class(es) · ${day(fee['createdDate'])}'),
      AttendanceNote(
          'Fee Rs. ${num2(fee['amount'])} · paid Rs. ${num2(fee['paid'])} · remaining Rs. ${num2(remaining)}'),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: AttendanceBadge(
          status: remaining <= 0 ? 'Present' : awaiting ? 'Late' : 'Absent',
          label: status,
        ),
      ),
      if (fee['lastRejection'] != null && remaining > 0)
        AttendanceNote('Last payment rejected: ${fee['lastRejection']}'),
      if (remaining > 0 && !awaiting)
        fee['canPay'] == true
            ? AttendanceButton(title: 'Pay', onPressed: () => _pay(fee))
            : AttendanceNote(
                widget.isParent ? 'The student pays this fee.' : 'Your parent pays this fee.'),
    ]);
  }
}

class _PayDialog extends StatefulWidget {
  const _PayDialog({required this.fee});

  final Map<String, dynamic> fee;

  @override
  State<_PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends State<_PayDialog> {
  late final _amount = TextEditingController(text: num2(widget.fee['remaining']));
  final _reference = TextEditingController();
  PlatformFile? _proof;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['jpg', 'jpeg', 'png', 'webp']);
    if (picked != null && mounted) setState(() => _proof = picked.files.single);
  }

  Future<void> _send() async {
    final amount = num.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0 || amount > (widget.fee['remaining'] as num)) {
      setState(() => _error = 'Enter an amount up to Rs. ${num2(widget.fee['remaining'])}.');
      return;
    }
    if (_proof?.path == null) {
      setState(() => _error = 'Add the payment screenshot.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AttendanceService.read(ApiClient.uploadFile(
        '/api/GroupFee/pay',
        file: File(_proof!.path!),
        fields: {
          'groupFeeId': '${widget.fee['groupFeeId']}',
          'amount': '$amount',
          'transactionReference': _reference.text.trim(),
        },
        fileFieldName: 'screenshot',
      ));
      if (!mounted) return;
      showAttendanceMessage(context, 'Payment sent to the tutor for verification.');
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = widget.fee['account'] as Map?;
    return AlertDialog(
      title: const Text('Pay group fee'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(account == null
                ? 'The tutor has not added a payment account yet. Ask them where to pay.'
                : 'Pay to ${account['bankName']}\n${account['accountHolderName']}\n${account['accountNumber']}'),
            const SizedBox(height: 14),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: attendanceInput('Amount (Rs.)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _reference,
              maxLength: 100,
              decoration: attendanceInput('Transaction reference (optional)'),
            ),
            TextButton.icon(
              onPressed: _busy ? null : _pick,
              icon: const Icon(Icons.image_outlined),
              label: Text(_proof?.name ?? 'Add payment screenshot'),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: attendanceDanger)),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Sending...' : 'Send')),
      ],
    );
  }
}
