import 'dart:async';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_config.dart';
import 'package:house_of_tutor/services/reminder_service.dart';

class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen>
    with WidgetsBindingObserver {
  static const Color _primary = Color(0xFF249688);

  final List<ClassReminderItem> _reminders = [];
  Timer? _refreshTimer;
  Timer? _clockTimer;
  bool _loading = true;
  bool _refreshing = false;
  bool _accepting = false;
  int? _acceptingRequestId;
  String? _error;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _load(showLoader: false);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load(showLoader: false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _clockTimer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool showLoader = true, bool pullRefresh = false}) async {
    if (!mounted) return;
    setState(() {
      if (pullRefresh) {
        _refreshing = true;
      } else if (showLoader) {
        _loading = true;
      }
      _error = null;
    });

    try {
      final items = await ReminderService.fetchPending();
      if (!mounted) return;
      setState(() {
        _reminders
          ..clear()
          ..addAll(items);
        _loading = false;
        _refreshing = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        _error = _friendlyError(error.toString());
      });
    }
  }

  Future<void> _acknowledge(ClassReminderItem item) async {
    if (_accepting) return;
    setState(() {
      _accepting = true;
      _acceptingRequestId = item.requestId;
    });

    final result = await ReminderService.accept(item.requestId);
    if (!mounted) return;

    setState(() {
      _accepting = false;
      _acceptingRequestId = null;
    });

    if (!result.success) {
      _showMessage(result.message, error: true);
      return;
    }

    setState(() {
      _reminders.removeWhere((row) => row.requestId == item.requestId);
    });
    _showMessage(
      result.alreadyAccepted
          ? 'This reminder was already acknowledged.'
          : result.bothAccepted
              ? 'Both you and the other participant acknowledged this class.'
              : 'You acknowledged this class reminder.',
    );
  }

  void _showMessage(String message, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error ? const Color(0xFFB91C1C) : _primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Duration _remaining(ClassReminderItem item) {
    if (item.classStart != null) return item.classStart!.difference(_now);
    if (item.minutesUntilClass != null) {
      return Duration(minutes: item.minutesUntilClass!);
    }
    return Duration.zero;
  }

  String _remainingLabel(Duration remaining) {
    if (remaining.inSeconds <= 0) return 'Starting now';
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes % 60;
    final seconds = remaining.inSeconds % 60;
    if (hours > 0) return 'Starts in ${hours}h ${minutes}m';
    if (minutes > 0) {
      return 'Starts in ${minutes}m ${seconds.toString().padLeft(2, '0')}s';
    }
    return 'Starts in ${seconds}s';
  }

  String _counterpart(ClassReminderItem item) {
    final name = item.recipientRole.toLowerCase() == 'tutor'
        ? item.studentName
        : item.tutorName;
    if (name.trim().isNotEmpty) return name;
    return item.recipientRole.toLowerCase() == 'tutor' ? 'Student' : 'Tutor';
  }

  String _dateLabel(String raw) {
    if (raw.isEmpty) return 'Date unavailable';
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
    if (match == null) return raw;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final month = int.tryParse(match.group(2) ?? '') ?? 0;
    final day = int.tryParse(match.group(3) ?? '') ?? 0;
    final year = match.group(1) ?? '';
    if (month < 1 || month > 12) return raw;
    return '$day ${months[month - 1]} $year';
  }

  String _lastSentLabel(DateTime? time) {
    if (time == null) return '';
    final local = time.toLocal();
    return 'Last reminder: ${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  String _friendlyError(String raw) {
    final message = raw.replaceFirst('Exception: ', '');
    final normalized = message.toLowerCase();
    if (normalized.contains('socketexception') ||
        normalized.contains('no route to host') ||
        normalized.contains('connection refused') ||
        normalized.contains('network error occurred') ||
        normalized.contains('failed host lookup')) {
      return 'Cannot connect to the House of Tutor API at $apiBaseUrl. '
          'Check that this is your computer’s current IPv4 address, your '
          'phone and computer are on the same Wi-Fi, the API is running on '
          'port $kApiHttpPort, and your computer firewall allows TCP '
          '$kApiHttpPort.';
    }
    return message;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Class Reminders',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            Text('Upcoming accepted classes',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400)),
          ],
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Refresh reminders',
            onPressed: _refreshing || _loading
                ? null
                : () => _load(pullRefresh: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: _primary,
        onRefresh: () => _load(pullRefresh: true),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            _infoBanner(),
            const SizedBox(height: 15),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 42),
                child: Column(
                  children: [
                    CircularProgressIndicator(color: _primary),
                    SizedBox(height: 12),
                    Text('Checking for class reminders…',
                        style: TextStyle(color: Color(0xFF64748B))),
                  ],
                ),
              )
            else if (_error != null && _reminders.isEmpty)
              _errorCard()
            else if (_reminders.isEmpty)
              _emptyCard()
            else ..._reminders.map(_reminderCard),
          ],
        ),
      ),
    );
  }

  Widget _infoBanner() => Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: const Color(0xFFE6F4F1),
          borderRadius: BorderRadius.circular(13),
        ),
        child: const Row(
          children: [
            Icon(Icons.info_outline_rounded, color: _primary, size: 20),
            SizedBox(width: 9),
            Expanded(
              child: Text(
                'You are reminded 15 minutes before an accepted class. A reminder repeats every 2 minutes until you acknowledge it.',
                style: TextStyle(
                    color: Color(0xFF16665D), fontSize: 12, height: 1.45),
              ),
            ),
          ],
        ),
      );

  Widget _errorCard() => _stateCard(
        icon: Icons.cloud_off_outlined,
        title: 'Could not load reminders',
        message: _error ?? 'Please try again.',
        action: TextButton.icon(
          onPressed: _loading ? null : () => _load(),
          icon: const Icon(Icons.refresh),
          label: const Text('Try again'),
        ),
      );

  Widget _emptyCard() => _stateCard(
        icon: Icons.alarm_off_rounded,
        title: 'No class reminders right now',
        message:
            'When an accepted class is within 15 minutes, its reminder will appear here. Pull down to refresh.',
      );

  Widget _stateCard({
    required IconData icon,
    required String title,
    required String message,
    Widget? action,
  }) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(25),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            Icon(icon, size: 44, color: const Color(0xFF94A3B8)),
            const SizedBox(height: 12),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Color(0xFF0F172A),
                    fontSize: 16,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 7),
            Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Color(0xFF64748B), fontSize: 12, height: 1.5)),
            if (action != null) ...[const SizedBox(height: 12), action],
          ],
        ),
      );

  Widget _reminderCard(ClassReminderItem item) {
    final remaining = _remaining(item);
    final urgent = remaining.inMinutes < 5;
    final otherRole = item.recipientRole.toLowerCase() == 'tutor'
        ? 'Student'
        : 'Tutor';
    final sentCount = item.sentCount < 1 ? 1 : item.sentCount;
    final busy = _acceptingRequestId == item.requestId;
    final lastSent = _lastSentLabel(item.lastSentAt);
    final schedule = [
      if (item.day.isNotEmpty) item.day,
      if (item.time.isNotEmpty) item.time,
    ].join(', ');

    return Container(
      margin: const EdgeInsets.only(bottom: 13),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD7E9E5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: const Color(0xFFE6F4F1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.alarm_rounded, color: _primary),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.courseTitle.isEmpty ? 'Class' : item.courseTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Color(0xFF0F172A),
                            fontSize: 15,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(_remainingLabel(remaining),
                        style: TextStyle(
                            color: urgent ? const Color(0xFFDC2626) : _primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('Sent $sentCount×',
                    style: const TextStyle(
                        color: Color(0xFF475569),
                        fontSize: 10,
                        fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 11),
          _infoRow(Icons.person_outline, otherRole, _counterpart(item)),
          _infoRow(Icons.event_outlined, 'Date', _dateLabel(item.classDate)),
          _infoRow(
            Icons.schedule_rounded,
            'Time',
            schedule.isEmpty ? 'Not available' : schedule,
          ),
          if (lastSent.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(lastSent,
                    style: const TextStyle(
                        color: Color(0xFF94A3B8), fontSize: 10)),
              ),
            ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _accepting ? null : () => _acknowledge(item),
              icon: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check_circle_outline, size: 19),
              label: Text(busy ? 'Saving…' : 'Acknowledge class reminder'),
              style: FilledButton.styleFrom(
                backgroundColor: _primary,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) => Container(
        constraints: const BoxConstraints(minHeight: 35),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0xFFE2E8F0), width: 0.5)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 17, color: const Color(0xFF64748B)),
            const SizedBox(width: 8),
            SizedBox(
              width: 48,
              child: Text(label,
                  style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 11,
                      fontWeight: FontWeight.w700)),
            ),
            Expanded(
              child: Text(value,
                  textAlign: TextAlign.right,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Color(0xFF1E293B),
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      );
}
