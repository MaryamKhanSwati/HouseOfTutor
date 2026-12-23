import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

// ====================================================================
// SHARED WIDGETS OF THE ATTENDANCE, TOPIC AND MAKE-UP SCREENS
// ====================================================================

const Color attendancePrimary = Color(0xff009688);
const Color attendanceBackground = Color(0xfff5f5f5);
const Color attendanceText = Color(0xff2d2d2d);
const Color attendanceMuted = Color(0xff6b7280);
const Color attendanceDanger = Color(0xffdc2626);
const Color attendanceBorder = Color(0xffe2e8f0);

const Color _success = Color(0xff15803d);
const Color _warning = Color(0xffb7791f);
const Color _info = Color(0xff475a7a);

/// Colour of an attendance, make-up class or missed topic status.
Color attendanceStatusColor(String status) => switch (status) {
      'Present' ||
      'Completed' ||
      'CompletedInMakeup' ||
      'AttendedLater' =>
        _success,
      'Late' || 'MakeupScheduled' => _warning,
      'Absent' || 'Cancelled' || 'Pending' => attendanceDanger,
      'Scheduled' => attendancePrimary,
      'Excused' => _info,
      _ => attendanceMuted,
    };

/// Opens a page and completes when the user comes back from it.
Future<T?> openAttendancePage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

void showAttendanceMessage(
  BuildContext context,
  String message, {
  bool error = false,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? attendanceDanger : attendancePrimary,
        behavior: SnackBarBehavior.floating,
      ),
    );
}

// ====================================================================
// PAGE
// ====================================================================

/// A screen that loads its data, with pull-to-refresh, error and retry.
///
/// Call [AttendancePageState.reload] through a GlobalKey to load again,
/// e.g. after returning from a form.
class AttendancePage<T> extends StatefulWidget {
  const AttendancePage({
    super.key,
    required this.title,
    required this.load,
    required this.builder,
  });

  final String title;
  final Future<T> Function() load;
  final List<Widget> Function(BuildContext context, T data) builder;

  @override
  State<AttendancePage<T>> createState() => AttendancePageState<T>();
}

class AttendancePageState<T> extends State<AttendancePage<T>> {
  T? _data;
  String? _error;
  bool _loading = true;

  // Only the newest request may update the screen.
  int _latest = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final id = ++_latest;
    if (!_loading) setState(() => _loading = true);

    try {
      final data = await widget.load();
      if (!mounted || id != _latest) return;
      setState(() {
        _data = data;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || id != _latest) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;

    return Scaffold(
      backgroundColor: attendanceBackground,
      appBar: attendanceAppBar(widget.title),
      body: SafeArea(
        child: RefreshIndicator(
          color: attendancePrimary,
          onRefresh: reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
            children: [
              if (_error != null)
                AttendanceCard(
                  children: [
                    Text(
                      _error!,
                      style: const TextStyle(color: attendanceDanger),
                    ),
                    AttendanceButton(
                      title: 'Try again',
                      outlined: true,
                      onPressed: reload,
                    ),
                  ],
                ),
              if (data != null)
                ...widget.builder(context, data)
              else if (_loading)
                const Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: AttendanceLoader(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

PreferredSizeWidget attendanceAppBar(String title) => AppBar(
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      centerTitle: true,
      backgroundColor: attendancePrimary,
      foregroundColor: Colors.white,
    );

class AttendanceLoader extends StatelessWidget {
  const AttendanceLoader({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.all(12),
        child: Center(
          child: CircularProgressIndicator(color: attendancePrimary),
        ),
      );
}

// ====================================================================
// CARD AND TEXT
// ====================================================================

class AttendanceCard extends StatelessWidget {
  const AttendanceCard({super.key, required this.children, this.onTap});

  final List<Widget> children;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: attendanceBorder),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

class AttendanceTitle extends StatelessWidget {
  const AttendanceTitle(this.text, {super.key, this.status});

  final String text;

  /// Shown as a badge on the right.
  final String? status;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: attendanceText,
            ),
          ),
        ),
        if (status != null) ...[
          const SizedBox(width: 8),
          AttendanceBadge(status: status!),
        ],
      ],
    );
  }
}

class AttendanceNote extends StatelessWidget {
  const AttendanceNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          text,
          style: const TextStyle(fontSize: 13, color: attendanceMuted),
        ),
      );
}

class AttendanceSection extends StatelessWidget {
  const AttendanceSection(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 8),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: attendanceText,
          ),
        ),
      );
}

class AttendanceEmpty extends StatelessWidget {
  const AttendanceEmpty(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: attendanceMuted),
        ),
      );
}

class AttendanceBadge extends StatelessWidget {
  const AttendanceBadge({super.key, required this.status, this.label});

  final String status;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final color = attendanceStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label ?? status,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Classes / Attended / Missed / Attendance %
class AttendanceStats extends StatelessWidget {
  const AttendanceStats(this.figures, {super.key});

  final AttendanceFigures figures;

  @override
  Widget build(BuildContext context) {
    Widget stat(String label, String value) => Expanded(
          child: Column(
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: attendancePrimary,
                ),
              ),
              Text(
                label,
                style: const TextStyle(fontSize: 11, color: attendanceMuted),
              ),
            ],
          ),
        );

    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Row(
        children: [
          stat('Classes', '${figures.total}'),
          stat('Attended', '${figures.attended}'),
          stat('Missed', '${figures.missed}'),
          stat('Attendance', figures.percentLabel),
        ],
      ),
    );
  }
}

// ====================================================================
// BUTTON AND TABS
// ====================================================================

class AttendanceButton extends StatelessWidget {
  const AttendanceButton({
    super.key,
    required this.title,
    required this.onPressed,
    this.outlined = false,
    this.danger = false,
    this.busy = false,
  });

  final String title;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final bool outlined;
  final bool danger;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final color = danger ? attendanceDanger : attendancePrimary;
    final action = busy ? null : onPressed;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    const padding = EdgeInsets.symmetric(vertical: 13, horizontal: 14);

    final child = busy
        ? SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: color),
          )
        : Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.bold),
          );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      child: outlined
          ? OutlinedButton(
              onPressed: action,
              style: OutlinedButton.styleFrom(
                foregroundColor: color,
                side: BorderSide(
                  color: action == null ? attendanceBorder : color,
                ),
                padding: padding,
                shape: shape,
              ),
              child: child,
            )
          : ElevatedButton(
              onPressed: action,
              style: ElevatedButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: padding,
                shape: shape,
              ),
              child: child,
            ),
    );
  }
}

class AttendanceTabs extends StatelessWidget {
  const AttendanceTabs({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<String> options;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xffe6ebee),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final option in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: option == value,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(option),
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color:
                          option == value ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      option,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: option == value
                            ? attendancePrimary
                            : attendanceMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ====================================================================
// ATTENDANCE MARKING
// ====================================================================

/// A student's name with Present / Absent / Late / Excused to choose from.
class StudentStatusCard extends StatelessWidget {
  const StudentStatusCard({
    super.key,
    required this.studentName,
    required this.status,
    required this.onChanged,
  });

  final String studentName;
  final String? status;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return AttendanceCard(
      children: [
        AttendanceTitle(studentName),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            for (final option in attendanceStatuses)
              ChoiceChip(
                label: Text(option),
                selected: option == status,
                showCheckmark: false,
                onSelected: (_) => onChanged(option),
                backgroundColor: Colors.white,
                selectedColor: attendanceStatusColor(option),
                side: BorderSide(color: attendanceStatusColor(option)),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: option == status
                      ? Colors.white
                      : attendanceStatusColor(option),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

// ====================================================================
// FORM FIELDS
// ====================================================================

/// A labelled box that opens something when tapped.
class AttendanceField extends StatelessWidget {
  const AttendanceField({
    super.key,
    required this.label,
    required this.value,
    required this.placeholder,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String? value;
  final String placeholder;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: attendanceInput(label).copyWith(
            floatingLabelBehavior: FloatingLabelBehavior.always,
            suffixIcon: Icon(icon, size: 21, color: attendanceMuted),
          ),
          child: Text(
            value ?? placeholder,
            style: TextStyle(
              fontSize: 14,
              color: value == null ? Colors.grey : attendanceText,
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration attendanceInput(String label) => InputDecoration(
      labelText: label,
      filled: true,
      fillColor: Colors.white,
      counterText: '',
      floatingLabelStyle: const TextStyle(
        color: attendanceText,
        fontWeight: FontWeight.w600,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: attendanceBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: attendancePrimary),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );

class AttendanceOption<T> {
  const AttendanceOption(this.value, this.label, {this.note});

  final T value;
  final String label;
  final String? note;
}

/// Dropdown with single or multiple selection. The list opens as a sheet.
class AttendanceDropdown<T> extends StatelessWidget {
  const AttendanceDropdown({
    super.key,
    required this.label,
    required this.placeholder,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.multiple = false,
  });

  final String label;
  final String placeholder;
  final List<AttendanceOption<T>> options;
  final List<T> selected;
  final ValueChanged<List<T>> onChanged;
  final bool multiple;

  Future<void> _open(BuildContext context) async {
    FocusScope.of(context).unfocus();

    final result = await showModalBottomSheet<List<T>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (_) => _OptionSheet<T>(
        title: label,
        options: options,
        selected: selected,
        multiple: multiple,
      ),
    );
    if (result != null) onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    final chosen = options
        .where((option) => selected.contains(option.value))
        .map((option) => option.label)
        .join(', ');

    return AttendanceField(
      label: label,
      value: chosen.isEmpty ? null : chosen,
      placeholder: placeholder,
      icon: Icons.expand_more,
      onTap: () => _open(context),
    );
  }
}

class _OptionSheet<T> extends StatefulWidget {
  const _OptionSheet({
    required this.title,
    required this.options,
    required this.selected,
    required this.multiple,
  });

  final String title;
  final List<AttendanceOption<T>> options;
  final List<T> selected;
  final bool multiple;

  @override
  State<_OptionSheet<T>> createState() => _OptionSheetState<T>();
}

class _OptionSheetState<T> extends State<_OptionSheet<T>> {
  late final List<T> _selected = List<T>.of(widget.selected);

  void _tap(T value) {
    if (!widget.multiple) {
      Navigator.pop(context, <T>[value]);
      return;
    }
    setState(() {
      if (!_selected.remove(value)) _selected.add(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AttendanceTitle(widget.title),
            const SizedBox(height: 8),
            Flexible(
              child: widget.options.isEmpty
                  ? const AttendanceEmpty('Nothing to select.')
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final option in widget.options)
                          AttendanceCheckRow(
                            label: option.label,
                            note: option.note,
                            checked: _selected.contains(option.value),
                            multiple: widget.multiple,
                            onTap: () => _tap(option.value),
                          ),
                      ],
                    ),
            ),
            if (widget.multiple)
              AttendanceButton(
                title: 'Done',
                onPressed: () => Navigator.pop(context, _selected),
              ),
          ],
        ),
      ),
    );
  }
}

class AttendanceCheckRow extends StatelessWidget {
  const AttendanceCheckRow({
    super.key,
    required this.label,
    required this.checked,
    required this.onTap,
    this.note,
    this.multiple = true,
  });

  final String label;
  final String? note;
  final bool checked;
  final bool multiple;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = multiple
        ? (checked ? Icons.check_box : Icons.check_box_outline_blank)
        : (checked ? Icons.radio_button_checked : Icons.radio_button_off);

    return Semantics(
      checked: checked,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Icon(
                icon,
                size: 22,
                color: checked ? attendancePrimary : attendanceMuted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 14,
                        color: attendanceText,
                      ),
                    ),
                    if (note != null) AttendanceNote(note!),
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
