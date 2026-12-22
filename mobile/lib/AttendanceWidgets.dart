import 'package:flutter/material.dart';

import 'package:house_of_tutor/services/attendance_api.dart';

// =====================================================
// SHARED THEME FOR THE ATTENDANCE MODULE
// Matches House of Tutor's teal cards and flat lib/ screens.
// =====================================================

const Color kAttPrimary = Color(0xFF00897B);
const Color kAttPrimaryLight = Color(0xFFE0F2F1);
const Color kAttBackground = Color(0xFFF5F7F8);
const Color kAttText = Color(0xFF263238);
const Color kAttMuted = Color(0xFF6B7F7A);
const Color kAttBorder = Color(0xFFE3ECEA);
const Color kAttDanger = Color(0xFFD32F2F);
const Color kAttWarning = Color(0xFFB7791F);
const Color kAttSuccess = Color(0xFF2E7D32);
const Color kAttPurple = Color(0xFF6A1B9A);

/// Who is looking at a shared attendance, report or make-up screen.
enum AttendanceRole { tutor, student, parent }

const List<String> kAttendanceStatuses = [
  'Present',
  'Absent',
  'Late',
  'Excused',
];

const Map<String, String> kMissedTopicLabels = {
  'Pending': 'Make-up needed',
  'MakeupScheduled': 'Make-up scheduled',
  'CompletedInMakeup': 'Completed in make-up',
  'AttendedLater': 'Attended in a later class',
};

const List<String> _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

Color statusColor(String? status) {
  switch (status) {
    case 'Present':
    case 'Completed':
    case 'CompletedInMakeup':
    case 'AttendedLater':
      return kAttSuccess;
    case 'Late':
    case 'MakeupScheduled':
      return kAttWarning;
    case 'Absent':
    case 'Cancelled':
    case 'Pending':
      return kAttDanger;
    case 'Excused':
      return kAttPurple;
    case 'Scheduled':
      return kAttPrimary;
    default:
      return kAttMuted;
  }
}

// =====================================================
// SAFE JSON & FORMAT HELPERS (PURE — EASY TO TEST)
// =====================================================

List<Map<String, dynamic>> jsonList(dynamic value) {
  if (value is! List) return <Map<String, dynamic>>[];
  return [
    for (final item in value)
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}

Map<String, dynamic> jsonMap(dynamic value) {
  return value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
}

int? attIntOrNull(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  final text = value.toString().trim();
  if (text.isEmpty || text.toLowerCase() == 'null') return null;
  return int.tryParse(text);
}

int attInt(dynamic value, [int fallback = 0]) =>
    attIntOrNull(value) ?? fallback;

String attStr(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  final text = value.toString().trim();
  if (text.isEmpty || text.toLowerCase() == 'null') return fallback;
  return text;
}

List<dynamic> attItems(dynamic value) =>
    value is List ? value : const <dynamic>[];

/// Extracts a valid yyyy-MM-dd key from `"2026-12-22"` or an ISO date-time.
String shortDate(dynamic value) {
  final raw = value is DateTime ? apiDate(value) : attStr(value);
  final match = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(raw);
  if (match == null) return '';
  final y = int.parse(match.group(1)!);
  final m = int.parse(match.group(2)!);
  final d = int.parse(match.group(3)!);
  final dt = DateTime(y, m, d);
  if (dt.year != y || dt.month != m || dt.day != d) return '';
  return '${y.toString().padLeft(4, '0')}-'
      '${m.toString().padLeft(2, '0')}-'
      '${d.toString().padLeft(2, '0')}';
}

/// `"2026-12-22"` or `"2026-12-22T00:00:00"` -> `"22 Dec 2026"`.
/// Does not depend on device timezone conversion or locale initialization.
String niceDate(dynamic value) {
  final iso = shortDate(value);
  if (iso.isEmpty) return '';
  final parts = iso.split('-');
  return '${int.parse(parts[2])} ${_months[int.parse(parts[1]) - 1]} ${parts[0]}';
}

/// `"14:30:00"` or `"2026-12-22T14:30:00"` -> `"2:30 pm"`.
String niceTime(dynamic value) {
  var raw = attStr(value);
  if (raw.contains('T')) raw = raw.split('T').last;
  final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(raw);
  if (match == null) return '';
  final hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2)!);
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return '';
  final shortHour = hour % 12 == 0 ? 12 : hour % 12;
  return '$shortHour:${minute.toString().padLeft(2, '0')} '
      '${hour < 12 ? 'am' : 'pm'}';
}

/// Formats a value for the API's `TimeOnly` (`HH:mm:ss`).
String apiTimeOf(dynamic value) {
  var raw = attStr(value);
  if (raw.contains('T')) raw = raw.split('T').last;
  final match = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?').firstMatch(raw);
  if (match == null) return '';
  final hour = match.group(1)!.padLeft(2, '0');
  final minute = match.group(2)!;
  final second = match.group(3) ?? '00';
  return '$hour:$minute:$second';
}

String timeRange(Map item) {
  final start = niceTime(item['startTime']);
  final end = niceTime(item['endTime']);
  if (start.isEmpty || end.isEmpty) return start.isEmpty ? end : start;
  return '$start – $end';
}

String niceDateTime(dynamic value) {
  final date = niceDate(value);
  final time = niceTime(value);
  if (date.isEmpty) return time;
  return time.isEmpty ? date : '$date • $time';
}

String apiDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

String apiTime(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}:00';

String topicNames(dynamic topics) {
  final names = <String>[];
  for (final item in attItems(topics)) {
    final name = item is Map ? attStr(item['topicName']) : attStr(item);
    if (name.isNotEmpty) names.add(name);
  }
  return names.join(', ');
}

/// Compares class items on date and start time (ascending).
int compareClassItems(Map<String, dynamic> a, Map<String, dynamic> b) {
  final byDate = shortDate(a['classDate']).compareTo(shortDate(b['classDate']));
  if (byDate != 0) return byDate;
  return apiTimeOf(a['startTime']).compareTo(apiTimeOf(b['startTime']));
}

// =====================================================
// NAVIGATION, MESSAGES & DIALOGS
// =====================================================

Future<void> openAttendancePage(BuildContext context, Widget page) {
  return Navigator.push<void>(context, MaterialPageRoute(builder: (_) => page));
}

void showAttendanceMessage(
  BuildContext context,
  String message, {
  bool error = false,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? kAttDanger : kAttPrimary,
        behavior: SnackBarBehavior.floating,
      ),
    );
}

Future<bool> confirmAttendanceAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(cancelLabel, style: const TextStyle(color: kAttMuted)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirmLabel, style: const TextStyle(color: kAttDanger)),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

// =====================================================
// PAGE PARTS
// =====================================================

PreferredSizeWidget attendanceAppBar(String title, {List<Widget>? actions}) {
  return AppBar(
    backgroundColor: Colors.white,
    foregroundColor: kAttText,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    centerTitle: true,
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
    ),
    actions: actions,
  );
}

/// Loads data once, shows a spinner or an error with Retry, supports
/// pull-to-refresh, and ignores out-of-date responses from older requests.
class LoadView<T> extends StatefulWidget {
  const LoadView({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final List<Widget> Function(
    BuildContext context,
    T data,
    Future<void> Function() reload,
  )
  builder;

  @override
  State<LoadView<T>> createState() => _LoadViewState<T>();
}

class _LoadViewState<T> extends State<LoadView<T>> {
  T? _data;
  String? _error;
  bool _loading = true;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final request = ++_request;
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final data = await widget.load();
      if (!mounted || request != _request) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = attendanceMessageOf(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;

    if (data == null && _loading && _error == null) {
      return const Center(child: CircularProgressIndicator(color: kAttPrimary));
    }

    return RefreshIndicator(
      color: kAttPrimary,
      onRefresh: _reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
        children: [
          if (_error != null)
            AttendanceCard(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: kAttDanger,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: const TextStyle(color: kAttDanger),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SecondaryButton(label: 'Try again', onPressed: _reload),
              ],
            ),
          if (data != null) ...widget.builder(context, data, _reload),
        ],
      ),
    );
  }
}

class AttendanceCard extends StatelessWidget {
  const AttendanceCard({
    super.key,
    required this.children,
    this.onTap,
    this.color,
  });

  final List<Widget> children;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: color ?? Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: kAttBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

class CardTitle extends StatelessWidget {
  const CardTitle(this.text, {super.key, this.badge});

  final String text;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: kAttText,
            ),
          ),
        ),
        if (badge != null)
          Flexible(
            fit: FlexFit.loose,
            child: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: badge,
            ),
          ),
      ],
    );
  }
}

class CardText extends StatelessWidget {
  const CardText(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        text,
        style: TextStyle(fontSize: 13, color: color ?? kAttMuted),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: kAttText,
        ),
      ),
    );
  }
}

class EmptyText extends StatelessWidget {
  const EmptyText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: kAttMuted),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key, this.label});

  final String status;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color),
      ),
      child: Text(
        label ?? status,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: color,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class StatusPicker extends StatelessWidget {
  const StatusPicker({
    super.key,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });

  final String? selected;
  final ValueChanged<String> onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final status in kAttendanceStatuses)
          ChoiceChip(
            label: Text(status),
            selected: selected == status,
            showCheckmark: false,
            selectedColor: statusColor(status),
            backgroundColor: Colors.white,
            disabledColor: Colors.white,
            side: BorderSide(color: enabled ? statusColor(status) : kAttBorder),
            labelStyle: TextStyle(
              color: selected == status
                  ? Colors.white
                  : (enabled ? statusColor(status) : kAttMuted),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            onSelected: enabled ? (_) => onSelected(status) : null,
          ),
      ],
    );
  }
}

class AttendanceStats extends StatelessWidget {
  const AttendanceStats(this.data, {super.key});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    Widget stat(String label, String value) {
      return Expanded(
        child: Column(
          children: [
            Text(
              value,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: kAttPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, color: kAttMuted),
            ),
          ],
        ),
      );
    }

    final rawPercent = data['attendancePercentage'];
    final percent = rawPercent is num ? rawPercent : attInt(rawPercent);

    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 2),
      child: Row(
        children: [
          stat('Classes', '${attInt(data['totalClasses'])}'),
          stat('Attended', '${attInt(data['attendedClasses'])}'),
          stat('Missed', '${attInt(data['missedClasses'])}'),
          stat('Attendance', '$percent%'),
        ],
      ),
    );
  }
}

class SegmentTabs extends StatelessWidget {
  const SegmentTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onChanged,
  });

  final List<String> tabs;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: kAttPrimaryLight,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          for (final tab in tabs)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(tab),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tab == selected ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    tab,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: tab == selected ? kAttPrimary : kAttMuted,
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

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: kAttPrimary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: kAttPrimary.withValues(alpha: 0.4),
          disabledForegroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onPressed: busy ? null : onPressed,
        child: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.4,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 19),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.danger = false,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool danger;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final color = danger ? kAttDanger : kAttPrimary;
    return SizedBox(
      width: double.infinity,
      height: 42,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color.withValues(alpha: 0.7)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        ),
        onPressed: busy ? null : onPressed,
        child: busy
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  color: color,
                  strokeWidth: 2.2,
                ),
              )
            : Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
      ),
    );
  }
}

class LabeledDropdown<T> extends StatelessWidget {
  const LabeledDropdown({
    super.key,
    required this.label,
    required this.hint,
    required this.value,
    required this.items,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final String hint;
  final T? value;
  final Map<T, String> items;
  final ValueChanged<T?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(label),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kAttBorder),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                isExpanded: true,
                value: value,
                hint: Text(hint),
                dropdownColor: Colors.white,
                items: [
                  for (final entry in items.entries)
                    DropdownMenuItem<T>(
                      value: entry.key,
                      child: Text(entry.value, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: enabled ? onChanged : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

InputDecoration attendanceInput(String label, {String? hint}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    filled: true,
    fillColor: Colors.white,
    counterText: '',
    floatingLabelStyle: const TextStyle(color: kAttPrimary),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: kAttBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: kAttPrimary, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: kAttDanger),
    ),
  );
}

class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: enabled ? onTap : null,
        child: InputDecorator(
          isEmpty: value.isEmpty,
          decoration: attendanceInput(
            label,
          ).copyWith(suffixIcon: Icon(icon, size: 19, color: kAttPrimary)),
          child: value.isEmpty ? null : Text(value),
        ),
      ),
    );
  }
}

// =====================================================
// TUTOR ELIGIBILITY (NON-VISITING, APPROVED)
// =====================================================

/// Shows [child] only when the logged-in tutor is an approved Non-Visiting
/// tutor, matching `NonVisitingTutor(User)` in the ASP.NET backend.
class NonVisitingTutorOnly extends StatefulWidget {
  const NonVisitingTutorOnly({super.key, required this.child});

  final Widget child;

  @override
  State<NonVisitingTutorOnly> createState() => _NonVisitingTutorOnlyState();
}

class _NonVisitingTutorOnlyState extends State<NonVisitingTutorOnly> {
  late final Future<dynamic> _eligibility;

  @override
  void initState() {
    super.initState();
    _eligibility = AttendanceApi.get('Attendance/tutor/eligibility');
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<dynamic>(
      future: _eligibility,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final eligible = data is Map && data['eligible'] == true;
        return eligible ? widget.child : const SizedBox.shrink();
      },
    );
  }
}












































// import 'package:flutter/material.dart';
// import 'package:intl/intl.dart';

// import 'package:house_of_tutor/services/attendance_api.dart';

// // =====================================================
// // Shared look, helpers and widgets of the attendance
// // screens (tutor, student, parent and admin).
// // =====================================================

// const Color kAttPrimary = Color(0xFF00897B);
// const Color kAttPrimaryLight = Color(0xFFE0F2F1);
// const Color kAttBackground = Color(0xFFF5F7F8);
// const Color kAttText = Color(0xFF263238);
// const Color kAttMuted = Color(0xFF6B7F7A);
// const Color kAttBorder = Color(0xFFE3ECEA);
// const Color kAttDanger = Color(0xFFD32F2F);
// const Color kAttWarning = Color(0xFFB7791F);
// const Color kAttSuccess = Color(0xFF2E7D32);
// const Color kAttPurple = Color(0xFF6A1B9A);

// /// Who is looking at a shared attendance or make-up screen.
// enum AttendanceRole { tutor, student, parent }

// const List<String> kAttendanceStatuses = [
//   'Present',
//   'Absent',
//   'Late',
//   'Excused',
// ];

// /// Text shown for the state of a missed topic.
// const Map<String, String> kMissedTopicLabels = {
//   'Pending': 'Make-up needed',
//   'MakeupScheduled': 'Make-up scheduled',
//   'CompletedInMakeup': 'Completed in make-up',
//   'AttendedLater': 'Attended in a later class',
// };

// Color statusColor(String? status) {
//   switch (status) {
//     case 'Present':
//     case 'Completed':
//     case 'CompletedInMakeup':
//     case 'AttendedLater':
//       return kAttSuccess;
//     case 'Late':
//     case 'MakeupScheduled':
//       return kAttWarning;
//     case 'Absent':
//     case 'Cancelled':
//     case 'Pending':
//       return kAttDanger;
//     case 'Excused':
//       return kAttPurple;
//     case 'Scheduled':
//       return kAttPrimary;
//     default:
//       return kAttMuted;
//   }
// }

// // =====================================================
// // DATA HELPERS
// // =====================================================

// /// A decoded JSON array as a list of maps.
// List<Map<String, dynamic>> jsonList(dynamic value) => [
//       for (final item in (value as List? ?? const []))
//         Map<String, dynamic>.from(item as Map),
//     ];

// /// The topic names of a class, separated by commas.
// String topicNames(dynamic topics) =>
//     jsonList(topics).map((t) => t['topicName']).join(', ');

// /// "2026-12-22" or "2026-12-22T10:00:00" -> "22 Dec 2026"
// String niceDate(dynamic value) {
//   final date = DateTime.tryParse(value?.toString() ?? '');
//   return date == null ? '' : DateFormat('d MMM yyyy').format(date);
// }

// /// "14:30:00" -> "2:30 pm"
// String niceTime(dynamic value) {
//   final parts = (value?.toString() ?? '').split(':');
//   if (parts.length < 2) return '';

//   final hour = int.tryParse(parts[0]);
//   final minute = int.tryParse(parts[1]);
//   if (hour == null || minute == null) return '';

//   final shortHour = hour % 12 == 0 ? 12 : hour % 12;
//   final suffix = hour < 12 ? 'am' : 'pm';
//   return '$shortHour:${minute.toString().padLeft(2, '0')} $suffix';
// }

// /// "2:00 pm – 3:00 pm" for an item with startTime and endTime.
// String timeRange(Map item) =>
//     '${niceTime(item['startTime'])} – ${niceTime(item['endTime'])}';

// /// The formats the API expects for DateOnly and TimeOnly.
// String apiDate(DateTime date) => DateFormat('yyyy-MM-dd').format(date);

// String apiTime(TimeOfDay time) => '${time.hour.toString().padLeft(2, '0')}:'
//     '${time.minute.toString().padLeft(2, '0')}:00';

// // =====================================================
// // NAVIGATION, MESSAGES AND DIALOGS
// // =====================================================

// /// Opens [page] and completes when the user comes back.
// Future<void> openAttendancePage(BuildContext context, Widget page) =>
//     Navigator.push<void>(context, MaterialPageRoute(builder: (_) => page));

// void showAttendanceMessage(
//   BuildContext context,
//   String message, {
//   bool error = false,
// }) {
//   ScaffoldMessenger.of(context)
//     ..hideCurrentSnackBar()
//     ..showSnackBar(
//       SnackBar(
//         content: Text(message),
//         backgroundColor: error ? kAttDanger : kAttPrimary,
//         behavior: SnackBarBehavior.floating,
//       ),
//     );
// }

// Future<bool> confirmAttendanceAction(
//   BuildContext context, {
//   required String title,
//   required String message,
//   required String confirmLabel,
//   String cancelLabel = 'Cancel',
// }) async {
//   final confirmed = await showDialog<bool>(
//     context: context,
//     builder: (dialogContext) => AlertDialog(
//       title: Text(title),
//       content: Text(message),
//       actions: [
//         TextButton(
//           onPressed: () => Navigator.pop(dialogContext, false),
//           child: Text(cancelLabel, style: const TextStyle(color: kAttMuted)),
//         ),
//         TextButton(
//           onPressed: () => Navigator.pop(dialogContext, true),
//           child: Text(confirmLabel, style: const TextStyle(color: kAttDanger)),
//         ),
//       ],
//     ),
//   );
//   return confirmed ?? false;
// }

// // =====================================================
// // PAGE PARTS
// // =====================================================

// PreferredSizeWidget attendanceAppBar(String title) {
//   return AppBar(
//     backgroundColor: Colors.white,
//     foregroundColor: kAttText,
//     surfaceTintColor: Colors.transparent,
//     elevation: 0,
//     centerTitle: true,
//     title: Text(
//       title,
//       style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
//     ),
//   );
// }

// /// Loads data when the screen opens, shows a spinner or the error with a
// /// retry button, and supports pull-to-refresh.
// ///
// /// The builder gets [reload], to call after returning from another screen.
// class LoadView<T> extends StatefulWidget {
//   const LoadView({super.key, required this.load, required this.builder});

//   final Future<T> Function() load;

//   final List<Widget> Function(
//     BuildContext context,
//     T data,
//     Future<void> Function() reload,
//   ) builder;

//   @override
//   State<LoadView<T>> createState() => _LoadViewState<T>();
// }

// class _LoadViewState<T> extends State<LoadView<T>> {
//   T? _data;
//   String? _error;
//   bool _loading = true;

//   @override
//   void initState() {
//     super.initState();
//     _reload();
//   }

//   Future<void> _reload() async {
//     if (!mounted) return;
//     setState(() => _loading = true);

//     try {
//       final data = await widget.load();
//       if (!mounted) return;
//       setState(() {
//         _data = data;
//         _error = null;
//         _loading = false;
//       });
//     } catch (e) {
//       if (!mounted) return;
//       setState(() {
//         _error = e.toString();
//         _loading = false;
//       });
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     final data = _data;

//     if (data == null && _loading) {
//       return const Center(
//         child: CircularProgressIndicator(color: kAttPrimary),
//       );
//     }

//     return RefreshIndicator(
//       color: kAttPrimary,
//       onRefresh: _reload,
//       child: ListView(
//         physics: const AlwaysScrollableScrollPhysics(),
//         padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
//         children: [
//           if (_error != null)
//             AttendanceCard(
//               children: [
//                 Text(_error!, style: const TextStyle(color: kAttDanger)),
//                 const SizedBox(height: 10),
//                 SecondaryButton(label: 'Try again', onPressed: _reload),
//               ],
//             ),
//           if (data != null) ...widget.builder(context, data, _reload),
//         ],
//       ),
//     );
//   }
// }

// /// White rounded card. Tappable when [onTap] is given.
// class AttendanceCard extends StatelessWidget {
//   const AttendanceCard({super.key, required this.children, this.onTap});

//   final List<Widget> children;
//   final VoidCallback? onTap;

//   @override
//   Widget build(BuildContext context) {
//     return Padding(
//       padding: const EdgeInsets.only(bottom: 10),
//       child: Material(
//         color: Colors.white,
//         shape: RoundedRectangleBorder(
//           borderRadius: BorderRadius.circular(14),
//           side: const BorderSide(color: kAttBorder),
//         ),
//         clipBehavior: Clip.antiAlias,
//         child: InkWell(
//           onTap: onTap,
//           child: Padding(
//             padding: const EdgeInsets.all(14),
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: children,
//             ),
//           ),
//         ),
//       ),
//     );
//   }
// }

// class CardTitle extends StatelessWidget {
//   const CardTitle(this.text, {super.key, this.badge});

//   final String text;
//   final Widget? badge;

//   @override
//   Widget build(BuildContext context) {
//     return Row(
//       children: [
//         Expanded(
//           child: Text(
//             text,
//             style: const TextStyle(
//               fontSize: 15.5,
//               fontWeight: FontWeight.w700,
//               color: kAttText,
//             ),
//           ),
//         ),
//         ?badge,
//       ],
//     );
//   }
// }

// class CardText extends StatelessWidget {
//   const CardText(this.text, {super.key});

//   final String text;

//   @override
//   Widget build(BuildContext context) {
//     return Padding(
//       padding: const EdgeInsets.only(top: 3),
//       child: Text(
//         text,
//         style: const TextStyle(fontSize: 13, color: kAttMuted),
//       ),
//     );
//   }
// }

// class SectionTitle extends StatelessWidget {
//   const SectionTitle(this.text, {super.key});

//   final String text;

//   @override
//   Widget build(BuildContext context) {
//     return Padding(
//       padding: const EdgeInsets.only(top: 8, bottom: 8),
//       child: Text(
//         text,
//         style: const TextStyle(
//           fontSize: 14,
//           fontWeight: FontWeight.w800,
//           color: kAttText,
//         ),
//       ),
//     );
//   }
// }

// class EmptyText extends StatelessWidget {
//   const EmptyText(this.text, {super.key});

//   final String text;

//   @override
//   Widget build(BuildContext context) {
//     return Padding(
//       padding: const EdgeInsets.symmetric(vertical: 20),
//       child: Text(
//         text,
//         textAlign: TextAlign.center,
//         style: const TextStyle(color: kAttMuted),
//       ),
//     );
//   }
// }

// class StatusBadge extends StatelessWidget {
//   const StatusBadge(this.status, {super.key, this.label});

//   final String status;
//   final String? label;

//   @override
//   Widget build(BuildContext context) {
//     final color = statusColor(status);

//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
//       decoration: BoxDecoration(
//         color: color.withValues(alpha: 0.08),
//         borderRadius: BorderRadius.circular(20),
//         border: Border.all(color: color),
//       ),
//       child: Text(
//         label ?? status,
//         style: TextStyle(
//           color: color,
//           fontSize: 12,
//           fontWeight: FontWeight.w600,
//         ),
//       ),
//     );
//   }
// }

// /// Present / Absent / Late / Excused choice for one student.
// class StatusPicker extends StatelessWidget {
//   const StatusPicker({
//     super.key,
//     required this.selected,
//     required this.onSelected,
//   });

//   final String? selected;
//   final ValueChanged<String> onSelected;

//   @override
//   Widget build(BuildContext context) {
//     return Wrap(
//       spacing: 6,
//       children: [
//         for (final status in kAttendanceStatuses)
//           ChoiceChip(
//             label: Text(status),
//             selected: selected == status,
//             showCheckmark: false,
//             selectedColor: statusColor(status),
//             backgroundColor: Colors.white,
//             side: BorderSide(color: statusColor(status)),
//             labelStyle: TextStyle(
//               color: selected == status ? Colors.white : statusColor(status),
//               fontSize: 12,
//               fontWeight: FontWeight.w600,
//             ),
//             onSelected: (_) => onSelected(status),
//           ),
//       ],
//     );
//   }
// }

// /// Classes / Attended / Missed / Attendance % of one student.
// class AttendanceStats extends StatelessWidget {
//   const AttendanceStats(this.data, {super.key});

//   final Map<String, dynamic> data;

//   @override
//   Widget build(BuildContext context) {
//     Widget stat(String label, String value) {
//       return Expanded(
//         child: Column(
//           children: [
//             Text(
//               value,
//               style: const TextStyle(
//                 fontSize: 18,
//                 fontWeight: FontWeight.w800,
//                 color: kAttPrimary,
//               ),
//             ),
//             Text(
//               label,
//               style: const TextStyle(fontSize: 11, color: kAttMuted),
//             ),
//           ],
//         ),
//       );
//     }

//     return Padding(
//       padding: const EdgeInsets.only(top: 10),
//       child: Row(
//         children: [
//           stat('Classes', '${data['totalClasses']}'),
//           stat('Attended', '${data['attendedClasses']}'),
//           stat('Missed', '${data['missedClasses']}'),
//           stat('Attendance', '${data['attendancePercentage']}%'),
//         ],
//       ),
//     );
//   }
// }

// /// Row of tabs, e.g. Classes | Students.
// class SegmentTabs extends StatelessWidget {
//   const SegmentTabs({
//     super.key,
//     required this.tabs,
//     required this.selected,
//     required this.onChanged,
//   });

//   final List<String> tabs;
//   final String selected;
//   final ValueChanged<String> onChanged;

//   @override
//   Widget build(BuildContext context) {
//     return Container(
//       margin: const EdgeInsets.only(bottom: 12),
//       padding: const EdgeInsets.all(3),
//       decoration: BoxDecoration(
//         color: kAttPrimaryLight,
//         borderRadius: BorderRadius.circular(10),
//       ),
//       child: Row(
//         children: [
//           for (final tab in tabs)
//             Expanded(
//               child: GestureDetector(
//                 behavior: HitTestBehavior.opaque,
//                 onTap: () => onChanged(tab),
//                 child: Container(
//                   padding: const EdgeInsets.symmetric(vertical: 9),
//                   decoration: BoxDecoration(
//                     color: tab == selected ? Colors.white : Colors.transparent,
//                     borderRadius: BorderRadius.circular(8),
//                   ),
//                   child: Text(
//                     tab,
//                     textAlign: TextAlign.center,
//                     style: TextStyle(
//                       fontSize: 13,
//                       fontWeight: FontWeight.w700,
//                       color: tab == selected ? kAttPrimary : kAttMuted,
//                     ),
//                   ),
//                 ),
//               ),
//             ),
//         ],
//       ),
//     );
//   }
// }

// class PrimaryButton extends StatelessWidget {
//   const PrimaryButton({
//     super.key,
//     required this.label,
//     required this.onPressed,
//     this.icon,
//     this.busy = false,
//   });

//   final String label;
//   final VoidCallback? onPressed;
//   final IconData? icon;
//   final bool busy;

//   @override
//   Widget build(BuildContext context) {
//     return SizedBox(
//       width: double.infinity,
//       height: 46,
//       child: ElevatedButton(
//         style: ElevatedButton.styleFrom(
//           backgroundColor: kAttPrimary,
//           foregroundColor: Colors.white,
//           elevation: 0,
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(12),
//           ),
//         ),
//         onPressed: busy ? null : onPressed,
//         child: busy
//             ? const SizedBox(
//                 width: 20,
//                 height: 20,
//                 child: CircularProgressIndicator(
//                   color: kAttPrimary,
//                   strokeWidth: 2.2,
//                 ),
//               )
//             : Row(
//                 mainAxisAlignment: MainAxisAlignment.center,
//                 children: [
//                   if (icon != null) ...[
//                     Icon(icon, size: 19),
//                     const SizedBox(width: 8),
//                   ],
//                   Flexible(
//                     child: Text(
//                       label,
//                       overflow: TextOverflow.ellipsis,
//                       style: const TextStyle(fontWeight: FontWeight.w700),
//                     ),
//                   ),
//                 ],
//               ),
//       ),
//     );
//   }
// }

// /// Outlined button, red when [danger] is true.
// class SecondaryButton extends StatelessWidget {
//   const SecondaryButton({
//     super.key,
//     required this.label,
//     required this.onPressed,
//     this.danger = false,
//   });

//   final String label;
//   final VoidCallback? onPressed;
//   final bool danger;

//   @override
//   Widget build(BuildContext context) {
//     final color = danger ? kAttDanger : kAttPrimary;

//     return SizedBox(
//       width: double.infinity,
//       child: OutlinedButton(
//         style: OutlinedButton.styleFrom(
//           foregroundColor: color,
//           side: BorderSide(color: color),
//           shape: RoundedRectangleBorder(
//             borderRadius: BorderRadius.circular(12),
//           ),
//         ),
//         onPressed: onPressed,
//         child: Text(
//           label,
//           textAlign: TextAlign.center,
//           style: const TextStyle(fontWeight: FontWeight.w700),
//         ),
//       ),
//     );
//   }
// }

// /// Dropdown with a label above it.
// class LabeledDropdown<T> extends StatelessWidget {
//   const LabeledDropdown({
//     super.key,
//     required this.label,
//     required this.hint,
//     required this.value,
//     required this.items,
//     required this.onChanged,
//   });

//   final String label;
//   final String hint;
//   final T? value;

//   /// Value -> text shown in the list.
//   final Map<T, String> items;
//   final ValueChanged<T?> onChanged;

//   @override
//   Widget build(BuildContext context) {
//     return Padding(
//       padding: const EdgeInsets.only(bottom: 10),
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           SectionTitle(label),
//           Container(
//             padding: const EdgeInsets.symmetric(horizontal: 12),
//             decoration: BoxDecoration(
//               color: Colors.white,
//               borderRadius: BorderRadius.circular(12),
//               border: Border.all(color: kAttBorder),
//             ),
//             child: DropdownButtonHideUnderline(
//               child: DropdownButton<T>(
//                 isExpanded: true,
//                 value: value,
//                 hint: Text(hint),
//                 dropdownColor: Colors.white,
//                 items: [
//                   for (final entry in items.entries)
//                     DropdownMenuItem<T>(
//                       value: entry.key,
//                       child: Text(
//                         entry.value,
//                         overflow: TextOverflow.ellipsis,
//                       ),
//                     ),
//                 ],
//                 onChanged: onChanged,
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }

// InputDecoration attendanceInput(String label) {
//   return InputDecoration(
//     labelText: label,
//     filled: true,
//     fillColor: Colors.white,
//     counterText: '',
//     floatingLabelStyle: const TextStyle(color: kAttPrimary),
//     enabledBorder: OutlineInputBorder(
//       borderRadius: BorderRadius.circular(12),
//       borderSide: const BorderSide(color: kAttBorder),
//     ),
//     focusedBorder: OutlineInputBorder(
//       borderRadius: BorderRadius.circular(12),
//       borderSide: const BorderSide(color: kAttPrimary, width: 1.5),
//     ),
//   );
// }

// /// A tappable field that shows a picked date or time.
// class PickerField extends StatelessWidget {
//   const PickerField({
//     super.key,
//     required this.label,
//     required this.value,
//     required this.icon,
//     required this.onTap,
//   });

//   final String label;

//   /// Empty when nothing has been picked yet.
//   final String value;
//   final IconData icon;
//   final VoidCallback onTap;

//   @override
//   Widget build(BuildContext context) {
//     return Padding(
//       padding: const EdgeInsets.only(bottom: 10),
//       child: InkWell(
//         borderRadius: BorderRadius.circular(12),
//         onTap: onTap,
//         child: InputDecorator(
//           isEmpty: value.isEmpty,
//           decoration: attendanceInput(label).copyWith(
//             suffixIcon: Icon(icon, size: 19, color: kAttPrimary),
//           ),
//           child: value.isEmpty ? null : Text(value),
//         ),
//       ),
//     );
//   }
// }

// // =====================================================
// // TUTOR ELIGIBILITY
// // =====================================================

// /// Shows [child] only to approved Non-Visiting tutors, because group
// /// attendance and make-up classes belong to their LT study groups.
// class NonVisitingTutorOnly extends StatefulWidget {
//   const NonVisitingTutorOnly({super.key, required this.child});

//   final Widget child;

//   @override
//   State<NonVisitingTutorOnly> createState() => _NonVisitingTutorOnlyState();
// }

// class _NonVisitingTutorOnlyState extends State<NonVisitingTutorOnly> {
//   late final Future<dynamic> _eligibility =
//       AttendanceApi.get('/api/Attendance/tutor/eligibility');

//   @override
//   Widget build(BuildContext context) {
//     return FutureBuilder<dynamic>(
//       future: _eligibility,
//       builder: (context, snapshot) {
//         final data = snapshot.data;
//         final eligible = data is Map && data['eligible'] == true;
//         return eligible ? widget.child : const SizedBox.shrink();
//       },
//     );
//   }
// }
