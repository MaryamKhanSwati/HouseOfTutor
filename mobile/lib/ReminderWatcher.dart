import 'dart:async';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/auth_store.dart';
import 'package:house_of_tutor/services/reminder_service.dart';

/// Root navigator used for the reminder dialog. Keep this assigned to
/// MaterialApp.navigatorKey (main.dart) and mount ReminderWatcher once in the
/// MaterialApp.builder stack.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

class ReminderWatcher extends StatefulWidget {
  const ReminderWatcher({super.key});

  @override
  State<ReminderWatcher> createState() => _ReminderWatcherState();
}

class _ReminderWatcherState extends State<ReminderWatcher>
    with WidgetsBindingObserver {
  static const Duration _pollInterval = Duration(seconds: 30);

  Timer? _pollTimer;
  final Map<int, int> _lastShownSentCount = {};
  bool _checking = false;
  bool _popupShowing = false;
  String? _sessionKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkReminders());
    _pollTimer = Timer.periodic(_pollInterval, (_) => _checkReminders());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkReminders();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkReminders() async {
    if (!mounted || _checking || _popupShowing) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }

    // Acquire the lock before awaiting storage to prevent overlapping timer,
    // app-resume, and navigation-triggered checks.
    _checking = true;
    try {
      await AuthStore.instance.hydrate();
      if (!mounted) return;

      final token = AuthStore.instance.token;
      final role = (AuthStore.instance.role ?? '').trim().toLowerCase();
      final userId = AuthStore.instance.userId;
      final isReminderRole = role == 'student' || role == 'tutor';

      if (token == null || token.isEmpty || !isReminderRole) {
        _lastShownSentCount.clear();
        _sessionKey = null;
        return;
      }

      final nextSessionKey = '$role:${userId ?? 'unknown'}';
      if (_sessionKey != nextSessionKey) {
        _sessionKey = nextSessionKey;
        _lastShownSentCount.clear();
      }

      final navigator = rootNavigatorKey.currentState;
      if (navigator == null || !navigator.mounted) return;

      final reminders = await ReminderService.fetchPending();
      if (!mounted ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
          rootNavigatorKey.currentState == null) {
        return;
      }

      for (final item in reminders) {
        if (item.requestId <= 0) continue;
        final previousCount = _lastShownSentCount[item.requestId];
        if (previousCount != null && item.sentCount <= previousCount) continue;

        // Record before opening the modal: the dialog itself may trigger app
        // lifecycle events, and we must not display the same reminder twice.
        _lastShownSentCount[item.requestId] = item.sentCount;
        _popupShowing = true;
        try {
          await showDialog<void>(
            context: navigator.context,
            useRootNavigator: true,
            barrierDismissible: true,
            builder: (_) => ReminderPopup(item: item),
          );
        } catch (error) {
          _lastShownSentCount.remove(item.requestId);
          debugPrint('Could not show class reminder: $error');
        } finally {
          _popupShowing = false;
        }
        break; // Show only one reminder at a time.
      }
    } catch (error) {
      // This runs in the background: preserve the app experience and retry on
      // the next poll/resume instead of interrupting the user with an alert.
      debugPrint('Class reminder poll failed: $error');
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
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
    if (d.isNegative || d.inSeconds == 0) return 'Starting now';

    final int hours = d.inHours;
    final int minutes = d.inMinutes % 60;
    final int seconds = d.inSeconds % 60;

    if (hours > 0) return 'Starts in ${hours}h ${minutes}m';
    if (minutes > 0) {
      return 'Starts in ${minutes}m ${seconds.toString().padLeft(2, '0')}s';
    }
    return 'Starts in ${seconds}s';
  }

  // =====================================================
  // DATE / TIME / DAY LINE
  // =====================================================

  String get _dateLine {
    final ClassReminderItem item = widget.item;
    final List<String> parts = [];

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

    Navigator.of(context).pop(); // close the popup after acknowledgement
  }

  // =====================================================
  // CENTERED CLASS REMINDER MODAL (matches React Native flow)
  // =====================================================

  @override
  Widget build(BuildContext context) {
    final ClassReminderItem item = widget.item;
    final Duration remaining = _remaining;
    final bool isTutor = item.recipientRole.toLowerCase() == 'tutor';
    final String counterpart = isTutor
        ? (item.studentName.isEmpty ? 'your student' : item.studentName)
        : (item.tutorName.isEmpty ? 'your tutor' : item.tutorName);
    final String counterpartLabel = isTutor ? 'Student' : 'Tutor';
    final String dayAndTime = [
      if (item.day.isNotEmpty) item.day,
      if (item.time.isNotEmpty) item.time,
    ].join(', ');

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 700),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE6F4F1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.alarm_rounded,
                      size: 30, color: primaryColor),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'CLASS REMINDER',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: primaryColor,
                  letterSpacing: 1.4,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Your class is starting soon',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF0F172A),
                  fontSize: 20,
                  height: 1.3,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                _formatRemaining(remaining),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: primaryColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 17),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Column(
                  children: [
                    _infoRow(Icons.menu_book_rounded, 'Course',
                        item.courseTitle.isEmpty ? 'Class' : item.courseTitle),
                    _infoRow(Icons.person_outline_rounded, counterpartLabel,
                        counterpart),
                    _infoRow(Icons.event_rounded, 'Date', _dateLine),
                    _infoRow(
                      Icons.schedule_rounded,
                      'Time',
                      dayAndTime.isEmpty ? 'Time not available' : dayAndTime,
                      isLast: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 13),
              const Text(
                'This reminder may repeat every 2 minutes until you acknowledge it.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 11,
                  height: 1.45,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Color(0xFFB91C1C), fontSize: 12),
                ),
              ],
              const SizedBox(height: 15),
              SizedBox(
                height: 49,
                child: ElevatedButton.icon(
                  onPressed: _submitting ? null : _acknowledge,
                  icon: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_circle_outline_rounded,
                          size: 20),
                  label: Text(_submitting
                      ? 'Saving acknowledgement…'
                      : 'Acknowledge reminder'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: primaryColor.withOpacity(0.6),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13)),
                    textStyle: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              SizedBox(
                height: 44,
                child: TextButton(
                  onPressed: _submitting
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text(
                    'Remind me later',
                    style: TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 12,
                        fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(
    IconData icon,
    String label,
    String value, {
    bool isLast = false,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 39),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(
                bottom: BorderSide(color: Color(0xFFE2E8F0), width: 0.5),
              ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: const Color(0xFF64748B)),
          const SizedBox(width: 8),
          SizedBox(
            width: 52,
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
                    color: Color(0xFF0F172A),
                    fontSize: 12,
                    fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
