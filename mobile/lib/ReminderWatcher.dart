import 'dart:async';

import 'package:flutter/material.dart';

import 'package:house_of_tutor/services/auth_store.dart';
import 'package:house_of_tutor/services/reminder_service.dart';

// =====================================================
// REMINDER WATCHER
//
// Put this widget ONCE inside your app (see README) and
// it will:
//
//   1. Poll GET /api/Reminder/pending every 30 seconds
//      (only while a Tutor/Student is logged in).
//
//   2. Pop up the "Class starting soon!" dialog when the
//      BACKEND says a class starts in 15 minutes.
//
//   3. Re-show the dialog on every backend re-send
//      (sentCount increases) while the user has NOT
//      accepted yet  ->  "send again and again".
//
//   4. NEVER show it again once the user accepted
//      (the row leaves the pending list on the backend).
//
// The widget itself builds nothing (SizedBox.shrink) —
// it only hosts the polling + dialog.
// =====================================================

class ReminderWatcher extends StatefulWidget {
  const ReminderWatcher({super.key});

  @override
  State<ReminderWatcher> createState() =>
      _ReminderWatcherState();
}

class _ReminderWatcherState extends State<ReminderWatcher> {
  // Backend re-check interval
  static const Duration pollInterval = Duration(seconds: 30);

  Timer? _pollTimer;

  // requestId -> sentCount that was already shown to the user
  final Map<int, int> _lastShownSentCount = {};

  // reminder currently displayed in a dialog (one at a time)
  ClassReminderItem? _current;

  bool _checking = false;

  @override
  void initState() {
    super.initState();

    // first check right away, then every 30 seconds
    _check();

    _pollTimer = Timer.periodic(pollInterval, (_) => _check());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  // =====================================================
  // POLL THE BACKEND
  // =====================================================

  Future<void> _check() async {
    if (_checking) return;
    if (!mounted) return;

    // only when somebody is logged in
    await AuthStore.instance.hydrate();

    final String? token = AuthStore.instance.token;

    if (token == null || token.isEmpty) return;

    // one dialog at a time
    if (_current != null) return;

    _checking = true;

    try {
      final List<ClassReminderItem> items =
          await ReminderService.fetchPending();

      if (!mounted) return;

      for (final ClassReminderItem item in items) {
        if (item.requestId <= 0) continue;

        final int? lastShown =
            _lastShownSentCount[item.requestId];

        // show when:
        //   - never shown before, OR
        //   - the backend re-sent it (sentCount increased)
        if (lastShown == null || item.sentCount > lastShown) {
          _lastShownSentCount[item.requestId] = item.sentCount;

          await _showReminderDialog(item);
          break; // one at a time
        }
      }
    } finally {
      _checking = false;
    }
  }

  // =====================================================
  // SHOW THE REMINDER DIALOG
  // =====================================================

  Future<void> _showReminderDialog(
    ClassReminderItem item,
  ) async {
    if (!mounted) return;

    setState(() {
      _current = item;
    });

    await showDialog<void>(
      context: context,
      barrierDismissible: true, // user may swipe it away
      builder: (_) => ReminderDialog(item: item),
    );

    if (mounted) {
      setState(() {
        _current = null;
      });
    }

    // re-check soon after it closes: if the backend
    // re-sends while still unaccepted, it comes back
    await Future.delayed(const Duration(seconds: 3));

    if (mounted) {
      await _check();
    }
  }

  @override
  Widget build(BuildContext context) {
    // invisible — this widget only runs timers
    return const SizedBox.shrink();
  }
}

// =====================================================
// THE "CLASS STARTING SOON" DIALOG
//
// Live countdown + Accept button.
// Accept -> POST /api/Reminder/accept -> closed forever.
// =====================================================

class ReminderDialog extends StatefulWidget {
  final ClassReminderItem item;

  const ReminderDialog({super.key, required this.item});

  @override
  State<ReminderDialog> createState() =>
      _ReminderDialogState();
}

class _ReminderDialogState extends State<ReminderDialog> {
  static const Color primaryColor = Color(0xff009688);

  static const int leadMinutes = 15;

  Timer? _ticker;
  DateTime _now = DateTime.now();

  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();

    // tick every second so the countdown is live
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        if (mounted) {
          setState(() {
            _now = DateTime.now();
          });
        }
      },
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  // =====================================================
  // COUNTDOWN
  // =====================================================

  Duration get _remaining {
    final DateTime? start = widget.item.classStart;

    if (start != null) {
      return start.difference(_now);
    }

    final int? minutes = widget.item.minutesUntilClass;

    if (minutes != null) {
      return Duration(minutes: minutes);
    }

    return Duration.zero;
  }

  String _formatRemaining(Duration d) {
    if (d.isNegative || d.inSeconds == 0) {
      return 'Starting now';
    }

    final int hours = d.inHours;
    final int minutes = d.inMinutes % 60;
    final int seconds = d.inSeconds % 60;

    if (hours > 0) {
      return '$hours h $minutes min';
    }

    if (minutes > 0) {
      return '$minutes min ${seconds.toString().padLeft(2, '0')} sec';
    }

    return '$seconds sec';
  }

  double get _progress {
    final Duration d = _remaining;

    if (d.isNegative) return 1.0;

    final double total =
        const Duration(minutes: leadMinutes).inSeconds
            .toDouble();

    final double done = 1.0 - (d.inSeconds / total);

    // .clamp() returns num -> convert back to double
    return done.clamp(0.0, 1.0).toDouble();
  }

  // =====================================================
  // ACCEPT
  // =====================================================

  Future<void> _accept() async {
    if (_submitting) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    final AcceptReminderResult result =
        await ReminderService.accept(widget.item.requestId);

    if (!mounted) return;

    if (!result.success) {
      setState(() {
        _submitting = false;
        _error = result.message;
      });
      return;
    }

    // --------------------------------------------
    // SUCCESS: backend will never send it again
    // --------------------------------------------

    final String snack = result.alreadyAccepted
        ? 'Reminder already accepted'
        : result.bothAccepted
            ? 'Accepted — both tutor and student confirmed. '
                'No more reminders for this class.'
            : 'Accepted — you won\'t be reminded again.';

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(snack),
        backgroundColor: primaryColor,
        behavior: SnackBarBehavior.floating,
      ),
    );

    Navigator.of(context).pop(); // close the dialog
  }

  // =====================================================
  // BUILD
  // =====================================================

  @override
  Widget build(BuildContext context) {
    final ClassReminderItem item = widget.item;
    final Duration remaining = _remaining;

    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: const BoxDecoration(
              color: Color(0xffe0f2f1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.alarm,
              color: primaryColor,
              size: 26,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Class starting soon!',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ----------------------------------------
          // COURSE
          // ----------------------------------------
          Text(
            item.courseTitle,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),

          const SizedBox(height: 10),

          _infoRow(
            Icons.schedule,
            '${item.day.isEmpty ? 'Day not set' : item.day}'
                '${item.time.isEmpty ? '' : '  •  ${item.time}'}',
          ),

          if (item.classDate.isNotEmpty) ...[
            const SizedBox(height: 6),
            _infoRow(Icons.calendar_today, item.classDate),
          ],

          const SizedBox(height: 6),
          _infoRow(
            item.recipientRole == 'Tutor'
                ? Icons.person
                : Icons.person_outline,
            '${item.counterpartRoleLabel}: '
                '${item.counterpartName}',
          ),

          const SizedBox(height: 14),

          // ----------------------------------------
          // LIVE COUNTDOWN
          // ----------------------------------------
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              vertical: 12,
              horizontal: 14,
            ),
            decoration: BoxDecoration(
              color: const Color(0xffe0f2f1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                const Text(
                  'STARTS IN',
                  style: TextStyle(
                    fontSize: 12,
                    letterSpacing: 1.2,
                    color: primaryColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _formatRemaining(remaining),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: primaryColor,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: _progress,
                    minHeight: 6,
                    backgroundColor: Colors.white,
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(
                      primaryColor,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ----------------------------------------
          // ERROR (if accept failed)
          // ----------------------------------------
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: const TextStyle(
                color: Colors.red,
                fontSize: 13,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).pop(),
          child: const Text(
            'Remind me later',
            style: TextStyle(color: Colors.grey),
          ),
        ),
        ElevatedButton(
          onPressed: _submitting ? null : _accept,
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryColor,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: _submitting
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Accept'),
        ),
      ],
    );
  }

  Widget _infoRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Colors.grey.shade600),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey.shade800,
            ),
          ),
        ),
      ],
    );
  }
}
