import 'package:flutter/material.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/attendance_service.dart';

// ====================================================================
// ADMIN: TOPICS OF ONE SUBJECT (add, edit, delete, reactivate)
// Tutors choose from these topics when they mark attendance.
// ====================================================================

class AdminCourseTopics extends StatefulWidget {
  const AdminCourseTopics({super.key, required this.courseId});

  final int courseId;

  @override
  State<AdminCourseTopics> createState() => _AdminCourseTopicsState();
}

class _AdminCourseTopicsState extends State<AdminCourseTopics> {
  final _page = GlobalKey<AttendancePageState<CourseTopics>>();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _description = TextEditingController();

  CourseTopicItem? _editing;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  /// Runs one change and reloads the list. Returns false when it failed.
  Future<bool> _run(Future<String> Function() action) async {
    setState(() => _busy = true);
    try {
      final message = await action();
      if (!mounted) return true;
      showAttendanceMessage(context, message);
      await _page.currentState?.reload();
      return true;
    } catch (error) {
      if (mounted) {
        showAttendanceMessage(context, error.toString(), error: true);
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _setForm(CourseTopicItem? topic) {
    setState(() => _editing = topic);
    _name.text = topic?.topicName ?? '';
    _description.text = topic?.description ?? '';
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final editing = _editing;
    final name = _name.text.trim();
    final description = _description.text.trim();

    final saved = await _run(
      () => editing == null
          ? AttendanceService.addTopics(
              widget.courseId,
              [name],
              description: description.isEmpty ? null : description,
            )
          : AttendanceService.updateTopic(
              editing,
              topicName: name,
              description: description,
            ),
    );
    if (saved && mounted) _setForm(null);
  }

  Future<void> _delete(CourseTopicItem topic) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Topic'),
        content: Text(
          topic.inUse
              ? '"${topic.topicName}" has class records, so it will be '
                  'deactivated and kept in history.'
              : 'Delete "${topic.topicName}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: attendanceDanger),
            child: Text(topic.inUse ? 'Deactivate' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final deleted =
        await _run(() => AttendanceService.deleteTopic(topic.topicId));
    if (deleted && mounted && _editing?.topicId == topic.topicId) {
      _setForm(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AttendancePage<CourseTopics>(
      key: _page,
      title: 'Topics',
      load: () => AttendanceService.courseTopics(widget.courseId),
      builder: (context, data) => [
        _form(data.courseTitle),
        const SizedBox(height: 6),
        if (data.topics.isEmpty) const AttendanceEmpty('No topics yet.'),
        ...data.topics.map(_topicCard),
      ],
    );
  }

  Widget _form(String courseTitle) => AttendanceCard(
        children: [
          AttendanceTitle(courseTitle),
          AttendanceSection(_editing == null ? 'New Topic' : 'Edit Topic'),
          const SizedBox(height: 4),
          TextField(
            controller: _name,
            maxLength: 200,
            decoration: attendanceInput('Topic name'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _description,
            maxLength: 500,
            decoration: attendanceInput('Description (optional)'),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _name,
            builder: (context, value, _) => AttendanceButton(
              title: _editing == null ? 'Add Topic' : 'Save Changes',
              busy: _busy,
              onPressed: value.text.trim().isEmpty ? null : _save,
            ),
          ),
          if (_editing != null)
            AttendanceButton(
              title: 'Cancel Edit',
              outlined: true,
              onPressed: _busy ? null : () => _setForm(null),
            ),
        ],
      );

  Widget _topicCard(CourseTopicItem topic) => AttendanceCard(
        children: [
          Row(
            children: [
              Expanded(child: AttendanceTitle(topic.topicName)),
              if (!topic.isActive)
                const AttendanceBadge(status: 'Cancelled', label: 'Inactive'),
            ],
          ),
          if (topic.description != null) AttendanceNote(topic.description!),
          Row(
            children: [
              Expanded(
                child: AttendanceButton(
                  title: 'Edit',
                  outlined: true,
                  onPressed: _busy ? null : () => _setForm(topic),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: topic.isActive
                    ? AttendanceButton(
                        title: 'Delete',
                        outlined: true,
                        danger: true,
                        onPressed: _busy ? null : () => _delete(topic),
                      )
                    : AttendanceButton(
                        title: 'Reactivate',
                        outlined: true,
                        onPressed: _busy
                            ? null
                            : () => _run(
                                  () => AttendanceService.updateTopic(
                                    topic,
                                    status: 'Active',
                                  ),
                                ),
                      ),
              ),
            ],
          ),
        ],
      );
}

// ====================================================================
// TOPIC INPUTS OF THE "ADD SUBJECT" FORM
// ====================================================================

class TopicListInput extends StatefulWidget {
  const TopicListInput({
    super.key,
    required this.onChanged,
    this.enabled = true,
  });

  /// Receives the topic names that are not blank.
  final ValueChanged<List<String>> onChanged;
  final bool enabled;

  @override
  State<TopicListInput> createState() => _TopicListInputState();
}

class _TopicListInputState extends State<TopicListInput> {
  final List<TextEditingController> _topics = [];

  @override
  void dispose() {
    for (final topic in _topics) {
      topic.dispose();
    }
    super.dispose();
  }

  void _notify() => widget.onChanged([
        for (final topic in _topics)
          if (topic.text.trim().isNotEmpty) topic.text.trim(),
      ]);

  void _remove(TextEditingController topic) {
    setState(() => _topics.remove(topic));
    _notify();
    // The field still uses the controller until this frame is done.
    WidgetsBinding.instance.addPostFrameCallback((_) => topic.dispose());
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, topic) in _topics.indexed)
          Padding(
            key: ObjectKey(topic),
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: topic,
                    enabled: widget.enabled,
                    maxLength: 200,
                    decoration: attendanceInput('Topic ${index + 1}'),
                    onChanged: (_) => _notify(),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove topic ${index + 1}',
                  onPressed: widget.enabled ? () => _remove(topic) : null,
                  icon: const Icon(Icons.close, color: attendanceDanger),
                ),
              ],
            ),
          ),
        AttendanceButton(
          title: '+ Add Topic',
          outlined: true,
          onPressed: widget.enabled
              ? () => setState(() => _topics.add(TextEditingController()))
              : null,
        ),
      ],
    );
  }
}
