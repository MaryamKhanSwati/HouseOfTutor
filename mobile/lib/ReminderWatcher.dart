import 'dart:async';

import 'package:flutter/material.dart';

import 'package:house_of_tutor/services/auth_store.dart';
import 'package:house_of_tutor/services/reminder_service.dart';

// =====================================================
// ROOT NAVIGATOR KEY
//
// ReminderWatcher is mounted INSIDE MaterialApp.builder,
// which sits ABOVE the Navigator. showDialog called with
// that context throws "No Navigator found", so the popup
// never appeared. main.dart assigns this key to
// MaterialApp(navigatorKey: ...) and the watcher shows its
// full-screen popup through rootNavigatorKey.currentContext.
// =====================================================

final GlobalKey<NavigatorState> rootNavigatorKey =
    GlobalKey<NavigatorState>();

// =====================================================
// REMINDER WATCHER
//
// Put this widget ONCE inside your app (see WHERE_TO_CHANGE)
// and it will:
//
//   1. Poll GET /api/Reminder/pending every 30 seconds
//      (only while a Tutor/Student is logged in).
//
//   2. Pop up the FULL-SCREEN "Your class is starting soon"
//      popup when the BACKEND says a class starts in
//      15 minutes.
//
//   3. Re-show the popup on every backend re-send
//      (sentCount increases) while the user has NOT
//      acknowledged it -> "repeats every 2 min until you
//      acknowledge it".
//
//   4. NEVER show it again once the user acknowledged
//      (the row leaves the pending list on the backend).
//
// The widget itself builds nothing (SizedBox.shrink) —
// it only hosts the polling + popup.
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

  // reminder currently displayed (one at a time)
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

    // one popup at a time
    if (_current != null) return;

    // the popup needs a Navigator context — available only
    // after MaterialApp(navigatorKey: rootNavigatorKey) built
    if (rootNavigatorKey.currentContext == null) return;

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
          final bool shown = await _showReminderPopup(item);

          // only remember it as shown when the popup really
          // opened; otherwise the next poll retries
          if (shown) {
            _lastShownSentCount[item.requestId] = item.sentCount;
          }

          break; // one at a time
        }
      }
    } finally {
      _checking = false;
    }
  }

  // =====================================================
  // SHOW THE FULL-SCREEN REMINDER POPUP
  // =====================================================

  Future<bool> _showReminderPopup(ClassReminderItem item) async {
    // context of the ROOT navigator (see rootNavigatorKey)
    final BuildContext? navigatorContext =
        rootNavigatorKey.currentContext;

    if (!mounted || navigatorContext == null) return false;

    setState(() {
      _current = item;
    });

    await showDialog<void>(
      context: navigatorContext,
      useRootNavigator: true,
      barrierDismissible: true, // back / tap outside = later
      builder: (_) => ReminderPopup(item: item),
    );

    if (mounted) {
      setState(() {
        _current = null;
      });
    }

    // re-check soon after it closes: if the backend
    // re-sends while still unacknowledged, it comes back
    await Future.delayed(const Duration(seconds: 3));

    if (mounted) {
      await _check();
    }

    return true;
  }

  @override
  Widget build(BuildContext context) {
    // invisible — this widget only runs timers
    return const SizedBox.shrink();
  }
}

// =====================================================
// THE FULL-SCREEN "YOUR CLASS IS STARTING SOON" POPUP
//
//  - course name
//  - day + date + class time
//  - student name AND tutor name
//  - live countdown in minutes and seconds
//  - "repeats every 2 min until you acknowledge it"
//  - buttons: Remind me later / Acknowledge reminder
//
// Acknowledge -> POST /api/Reminder/accept -> the backend
// never sends this reminder to me again.
// =====================================================

class ReminderPopup extends StatefulWidget {
  final ClassReminderItem item;

  const ReminderPopup({super.key, required this.item});

  @override
  State<ReminderPopup> createState() =>
      _ReminderPopupState();
}

class _ReminderPopupState extends State<ReminderPopup> {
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
  // COUNTDOWN — minutes and seconds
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

    // "12 min 45 sec" — minutes AND seconds
    return '$minutes min '
        '${seconds.toString().padLeft(2, '0')} sec';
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
  // DATE / TIME / DAY LINE
  // =====================================================

  String get _dateLine {
    final ClassReminderItem item = widget.item;
    final List<String> parts = [];

    if (item.day.isNotEmpty) parts.add(item.day);

    final String pretty = _prettyDate(item.classDate);

    if (pretty.isNotEmpty) parts.add(pretty);

    if (parts.isEmpty) return 'Date not set';

    return parts.join('  •  ');
  }

  String _prettyDate(String raw) {
    if (raw.isEmpty) return '';

    final DateTime? parsed = DateTime.tryParse(raw);

    if (parsed == null) return raw;

    const List<String> months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];

    return '${parsed.day} '
        '${months[parsed.month - 1]} ${parsed.year}';
  }

  // =====================================================
  // ACKNOWLEDGE  (POST /api/Reminder/accept)
  // =====================================================

  Future<void> _acknowledge() async {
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
        ? 'Reminder already acknowledged'
        : result.bothAccepted
            ? 'Acknowledged — both tutor and student '
                'confirmed. No more reminders for this class.'
            : 'Acknowledged — you won\'t be reminded '
                'again.';

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(snack),
        backgroundColor: primaryColor,
        behavior: SnackBarBehavior.floating,
      ),
    );

    Navigator.of(context).pop(); // close the popup
  }

  // =====================================================
  // BUILD — FULL SCREEN
  // =====================================================

  @override
  Widget build(BuildContext context) {
    final ClassReminderItem item = widget.item;
    final Duration remaining = _remaining;

    return Material(
      color: Colors.white,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            24,
            32,
            24,
            24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ----------------------------------------
              // ALARM ICON
              // ----------------------------------------
              Center(
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: const BoxDecoration(
                    color: Color(0xffe0f2f1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.alarm,
                    color: primaryColor,
                    size: 44,
                  ),
                ),
              ),

              const SizedBox(height: 20),

              // ----------------------------------------
              // TITLE
              // ----------------------------------------
              const Text(
                'Your class is starting soon',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),

              const SizedBox(height: 18),

              // ----------------------------------------
              // COURSE NAME
              // ----------------------------------------
              Text(
                item.courseTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: primaryColor,
                ),
              ),

              const SizedBox(height: 20),

              // ----------------------------------------
              // DATE • TIME • DAY  +  STUDENT + TUTOR
              // ----------------------------------------
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xffe0f2f1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    _infoRow(
                      Icons.calendar_today,
                      _dateLine,
                    ),

                    if (item.time.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _infoRow(
                        Icons.schedule,
                        item.time,
                      ),
                    ],

                    const SizedBox(height: 14),
                    const Divider(height: 1, color: Colors.white),
                    const SizedBox(height: 14),

                    _infoRow(
                      Icons.person,
                      'Student: ${item.studentName}',
                    ),

                    const SizedBox(height: 10),

                    _infoRow(
                      Icons.person_outline,
                      'Tutor: ${item.tutorName}',
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // ----------------------------------------
              // LIVE COUNTDOWN — minutes and seconds
              // ----------------------------------------
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 18,
                  horizontal: 16,
                ),
                decoration: BoxDecoration(
                  color: primaryColor,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    const Text(
                      'STARTS IN',
                      style: TextStyle(
                        fontSize: 13,
                        letterSpacing: 1.4,
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _formatRemaining(remaining),
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius:
                          BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: _progress,
                        minHeight: 8,
                        backgroundColor: Colors.white24,
                        valueColor:
                            const AlwaysStoppedAnimation<
                                Color>(
                          Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // ----------------------------------------
              // REPEAT NOTICE
              // ----------------------------------------
              const Text(
                'This reminder may repeat every 2 min '
                'until you acknowledge it.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontStyle: FontStyle.italic,
                  color: Colors.black54,
                ),
              ),

              // ----------------------------------------
              // ERROR (if acknowledge failed)
              // ----------------------------------------
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.red,
                    fontSize: 13,
                  ),
                ),
              ],

              const SizedBox(height: 24),

              // ----------------------------------------
              // BUTTONS
              // ----------------------------------------
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _submitting
                          ? null
                          : () =>
                              Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.grey,
                        side: const BorderSide(
                          color: Colors.grey,
                        ),
                        padding:
                            const EdgeInsets.symmetric(
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Remind me later',
                        style: TextStyle(fontSize: 15),
                      ),
                    ),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: _submitting
                          ? null
                          : _acknowledge,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        padding:
                            const EdgeInsets.symmetric(
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(12),
                        ),
                      ),
                      child: _submitting
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child:
                                  CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Acknowledge reminder',
                              style:
                                  TextStyle(fontSize: 15),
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
  }

  Widget _infoRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 18, color: primaryColor),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 15,
              color: Colors.black87,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
