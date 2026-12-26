import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicWidgets.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/academic_service.dart';

/// Change password, for every role.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _hidden = true;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_current, _next, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    if (_current.text.isEmpty || _next.text.isEmpty) {
      showAttendanceMessage(context, 'Fill in every field.', error: true);
      return;
    }
    if (_next.text != _confirm.text) {
      showAttendanceMessage(context, 'The new passwords do not match.', error: true);
      return;
    }
    setState(() => _busy = true);
    final ok = await academicAction(
      context,
      () => AcademicService.post('/api/Auth/change-password', {
        'currentPassword': _current.text,
        'newPassword': _next.text,
      }),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  Widget _field(TextEditingController controller, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: controller,
          obscureText: _hidden,
          enableSuggestions: false,
          autocorrect: false,
          decoration: attendanceInput(label),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: attendanceBackground,
        appBar: attendanceAppBar('Change Password'),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _field(_current, 'Current password'),
            _field(_next, 'New password'),
            _field(_confirm, 'Confirm new password'),
            const AttendanceNote(
              'At least 8 characters with a capital letter, a small letter, '
              'a number and a special character.',
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Show passwords'),
              value: !_hidden,
              onChanged: (v) => setState(() => _hidden = v != true),
            ),
            AttendanceButton(title: 'Change Password', busy: _busy, onPressed: _save),
          ],
        ),
      );
}
