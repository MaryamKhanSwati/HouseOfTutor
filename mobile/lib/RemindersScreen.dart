import 'package:flutter/material.dart';

import 'package:house_of_tutor/services/reminder_service.dart';

// =====================================================
// CLASS REMINDERS SCREEN
//
// List of the logged-in Tutor / Student's un-accepted
// class reminders (the 15-minute window calculated by
// the backend).
//
//   - live countdown per class
//   - "Reminder sent x times" (backend re-sends every
//     2 minutes until you Accept)
//   - Accept button -> POST /api/Reminder/accept
//     -> removed from the list, never sent again
//
// Open it from your drawer / home:
//
//   Navigator.push(
//     context,
//     MaterialPageRoute(
//       builder: (_) => const RemindersScreen(),
//     ),
//   );
// =====================================================

class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() =>
      _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  static const Color primaryColor = Color(0xff009688);

  bool isLoading = true;
  String errorMessage = '';

  List<ClassReminderItem> reminders = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  // =====================================================
  // FETCH PENDING REMINDERS
  // =====================================================

  Future<void> _load() async {
    if (!mounted) return;

    setState(() {
      isLoading = true;
      errorMessage = '';
    });

    final List<ClassReminderItem> items =
        await ReminderService.fetchPending();

    if (!mounted) return;

    setState(() {
      reminders = items;
      isLoading = false;
    });
  }

  // =====================================================
  // ACCEPT ONE REMINDER
  // =====================================================

  Future<void> _accept(ClassReminderItem item) async {
    final AcceptReminderResult result =
        await ReminderService.accept(item.requestId);

    if (!mounted) return;

    if (!result.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // remove from the local list right away
    setState(() {
      reminders =
          reminders.where((r) => r.requestId != item.requestId).toList();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.bothAccepted
              ? 'Accepted — both tutor and student confirmed. '
                  'No more reminders for this class.'
              : 'Accepted — you won\'t be reminded again.',
        ),
        backgroundColor: primaryColor,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // =====================================================
  // HELPERS
  // =====================================================

  String _formatRemaining(Duration d) {
    if (d.isNegative || d.inSeconds == 0) {
      return 'starting now';
    }

    final int hours = d.inHours;
    final int minutes = d.inMinutes % 60;
    final int seconds = d.inSeconds % 60;

    if (hours > 0) return 'in $hours h $minutes min';
    if (minutes > 0) {
      return 'in $minutes min '
          '${seconds.toString().padLeft(2, '0')} sec';
    }

    return 'in $seconds sec';
  }

  Duration _remainingOf(ClassReminderItem item) {
    if (item.classStart != null) {
      return item.classStart!.difference(DateTime.now());
    }

    if (item.minutesUntilClass != null) {
      return Duration(minutes: item.minutesUntilClass!);
    }

    return Duration.zero;
  }

  // =====================================================
  // BUILD
  // =====================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        title: const Text(
          'Class Reminders',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: isLoading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: primaryColor,
        onRefresh: _load,
        child: isLoading
            ? const Center(
                child: CircularProgressIndicator(
                  color: primaryColor,
                ),
              )
            : errorMessage.isNotEmpty
                ? _buildError()
                : reminders.isEmpty
                    ? _buildEmpty()
                    : _buildList(),
      ),
    );
  }

  // -----------------------------------------------------
  // ERROR STATE
  // -----------------------------------------------------

  Widget _buildError() {
    return ListView(
      children: [
        const SizedBox(height: 80),
        Icon(
          Icons.cloud_off,
          size: 56,
          color: Colors.grey.shade400,
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            errorMessage,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: TextButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
            style: TextButton.styleFrom(
              foregroundColor: primaryColor,
            ),
          ),
        ),
      ],
    );
  }

  // -----------------------------------------------------
  // EMPTY STATE
  // -----------------------------------------------------

  Widget _buildEmpty() {
    return ListView(
      children: [
        const SizedBox(height: 90),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 40),
          padding: const EdgeInsets.all(18),
          decoration: const BoxDecoration(
            color: Color(0xffe0f2f1),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.alarm_off,
            size: 44,
            color: primaryColor,
          ),
        ),
        const SizedBox(height: 16),
        const Center(
          child: Text(
            'No class reminders right now',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 36),
            child: Text(
              'You will be reminded 15 minutes before every '
              'class until you accept it.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ),
        ),
      ],
    );
  }

  // -----------------------------------------------------
  // LIST
  // -----------------------------------------------------

  Widget _buildList() {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // --------------------------------------------
        // INFO BANNER
        // --------------------------------------------
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xffe0f2f1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline,
                  color: primaryColor, size: 18),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Reminders repeat every 2 minutes until '
                  'you Accept. After accepting, they stop '
                  'forever.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: primaryColor,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ...reminders.map(_buildCard),
      ],
    );
  }

  // -----------------------------------------------------
  // ONE REMINDER CARD
  // -----------------------------------------------------

  Widget _buildCard(ClassReminderItem item) {
    final Duration remaining = _remainingOf(item);
    final bool isUrgent = !remaining.isNegative &&
        remaining.inMinutes < 5;

    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ------------------------------------
            // TOP: course + countdown chip
            // ------------------------------------
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: Color(0xffe0f2f1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.school,
                    color: primaryColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.courseTitle,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: isUrgent
                        ? Colors.red.shade50
                        : const Color(0xffe0f2f1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _formatRemaining(remaining),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isUrgent
                          ? Colors.red.shade700
                          : primaryColor,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // ------------------------------------
            // DETAILS
            // ------------------------------------
            _detailRow(
              Icons.schedule,
              '${item.day.isEmpty ? 'Day not set' : item.day}'
                  '${item.time.isEmpty ? '' : '  •  ${item.time}'}',
            ),

            if (item.classDate.isNotEmpty) ...[
              const SizedBox(height: 6),
              _detailRow(
                Icons.calendar_today,
                item.classDate,
              ),
            ],

            const SizedBox(height: 6),
            _detailRow(
              Icons.person_outline,
              '${item.counterpartRoleLabel}: '
                  '${item.counterpartName}',
            ),

            const SizedBox(height: 6),
            _detailRow(
              Icons.notifications_active_outlined,
              'Reminder sent ${item.sentCount} '
                  'time${item.sentCount == 1 ? '' : 's'}',
              muted: true,
            ),

            const SizedBox(height: 12),

            // ------------------------------------
            // ACCEPT BUTTON
            // ------------------------------------
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => _accept(item),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'Accept',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(
    IconData icon,
    String text, {
    bool muted = false,
  }) {
    return Row(
      children: [
        Icon(
          icon,
          size: 16,
          color: muted
              ? Colors.grey.shade500
              : Colors.grey.shade700,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13.5,
              color: muted
                  ? Colors.grey.shade600
                  : Colors.grey.shade800,
            ),
          ),
        ),
      ],
    );
  }
}
