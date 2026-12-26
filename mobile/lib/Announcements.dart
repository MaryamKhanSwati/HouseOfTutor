import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicWidgets.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/academic_service.dart';
import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

const Map<String, String> _audiences = {
  'All': 'Everyone',
  'Student': 'Students',
  'Tutor': 'Tutors',
  'Parent': 'Parents',
};

Future<List<Map<String, dynamic>>> _loadAnnouncements() async =>
    rows(await AcademicService.get('/api/Announcement'));

/// All announcements for the logged-in role. The admin can also write them.
class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key, this.canEdit = false});

  final bool canEdit;

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  final _page = GlobalKey<AttendancePageState<List<Map<String, dynamic>>>>();

  Future<void> _edit([Map<String, dynamic>? item]) async {
    final body = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _AnnouncementDialog(item: item),
    );
    if (body == null || !mounted) return;
    final ok = await academicAction(
      context,
      () => item == null
          ? AcademicService.post('/api/Announcement', body)
          : AcademicService.put('/api/Announcement/${item['announcementId']}', body),
    );
    if (ok) _page.currentState?.reload();
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    if (!await confirmAcademic(context, 'Delete announcement', 'Delete "${item['title']}"?') ||
        !mounted) {
      return;
    }
    final ok = await academicAction(
      context,
      () => AttendanceService.read(
          ApiClient.delete('/api/Announcement/${item['announcementId']}')),
    );
    if (ok) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => AttendancePage<List<Map<String, dynamic>>>(
        key: _page,
        title: 'Announcements',
        load: _loadAnnouncements,
        builder: (context, items) => [
          if (widget.canEdit) ...[
            AttendanceButton(title: 'New Announcement', onPressed: _edit),
            const SizedBox(height: 14),
          ],
          if (items.isEmpty) const AttendanceEmpty('No announcements.'),
          for (final item in items)
            AttendanceCard(children: [
              AttendanceTitle('${item['title']}'),
              Text('${item['message']}', style: const TextStyle(height: 1.4)),
              const SizedBox(height: 6),
              AttendanceNote([
                day(item['createdDate']),
                if (widget.canEdit) 'For: ${_audiences[item['audience']] ?? item['audience']}',
              ].join(' · ')),
              if (widget.canEdit)
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(onPressed: () => _edit(item), child: const Text('Edit')),
                  TextButton(
                    onPressed: () => _delete(item),
                    style: TextButton.styleFrom(foregroundColor: attendanceDanger),
                    child: const Text('Delete'),
                  ),
                ]),
            ]),
        ],
      );
}

class _AnnouncementDialog extends StatefulWidget {
  const _AnnouncementDialog({this.item});

  final Map<String, dynamic>? item;

  @override
  State<_AnnouncementDialog> createState() => _AnnouncementDialogState();
}

class _AnnouncementDialogState extends State<_AnnouncementDialog> {
  late final _title = TextEditingController(text: '${widget.item?['title'] ?? ''}');
  late final _message = TextEditingController(text: '${widget.item?['message'] ?? ''}');
  late String _audience = '${widget.item?['audience'] ?? 'All'}';
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  void _save() {
    if (_title.text.trim().isEmpty || _message.text.trim().isEmpty) {
      setState(() => _error = 'Write a title and a message.');
      return;
    }
    Navigator.pop(context, {
      'title': _title.text.trim(),
      'message': _message.text.trim(),
      'audience': _audience,
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.item == null ? 'New announcement' : 'Edit announcement'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: _title, maxLength: 100, decoration: attendanceInput('Title')),
            const SizedBox(height: 8),
            TextField(
                controller: _message,
                maxLength: 1000,
                minLines: 3,
                maxLines: 6,
                decoration: attendanceInput('Message')),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _audience,
              decoration: attendanceInput('Show to'),
              items: [
                for (final a in _audiences.entries)
                  DropdownMenuItem(value: a.key, child: Text(a.value)),
              ],
              onChanged: (v) => _audience = v ?? 'All',
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error!, style: const TextStyle(color: attendanceDanger)),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      );
}

/// The two newest announcements on a home screen. Takes no space when there are none.
class AnnouncementStrip extends StatefulWidget {
  const AnnouncementStrip({super.key, this.padding = const EdgeInsets.only(bottom: 16)});

  final EdgeInsets padding;

  @override
  State<AnnouncementStrip> createState() => _AnnouncementStripState();
}

class _AnnouncementStripState extends State<AnnouncementStrip> {
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await _loadAnnouncements();
      if (mounted) setState(() => _items = items);
    } catch (_) {
      // The home screen still works without announcements.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: widget.padding,
      child: Material(
        color: const Color(0xfffff7e6),
        borderRadius: BorderRadius.circular(12),
        child: ListTile(
          onTap: () => openAttendancePage(context, const AnnouncementsScreen()),
          leading: const Icon(Icons.campaign_outlined, color: Color(0xffb7791f)),
          title: const Text('Announcements',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final item in _items.take(2))
                Text('${item['title']}: ${item['message']}',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
          trailing: const Icon(Icons.chevron_right),
        ),
      ),
    );
  }
}
