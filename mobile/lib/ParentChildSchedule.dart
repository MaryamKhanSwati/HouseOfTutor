import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';

/// Flutter port of the group frontend's ParentChildSchedule screen.
/// Use: ParentChildSchedule(child: childMap)
/// API: GET /api/Parent/child-schedule/{studentId}
class ParentChildSchedule extends StatefulWidget {
  final Map<String, dynamic> child;

  const ParentChildSchedule({super.key, required this.child});

  @override
  State<ParentChildSchedule> createState() => _ParentChildScheduleState();
}

class _ParentChildScheduleState extends State<ParentChildSchedule> {
  static const _primary = Color(0xFF1E8E7E);
  List<dynamic> _items = [];
  bool _loading = true;

  int? get _studentId {
    final raw = widget.child['studentId'] ??
        widget.child['student_id'] ??
        widget.child['StudentId'];
    return int.tryParse(raw?.toString() ?? '');
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  dynamic _value(Map item, String lower, String upper) => item[lower] ?? item[upper];

  Future<void> _load() async {
    setState(() => _loading = true);
    final id = _studentId;
    if (id == null) {
      setState(() => _loading = false);
      _message('Student ID is missing from the selected child.');
      return;
    }
    try {
      final response = await ApiClient.get('/api/Parent/child-schedule/$id');
      if (!mounted) return;
      if (response.statusCode == 200) {
        final body = response.body.isEmpty ? [] : jsonDecode(response.body);
        setState(() {
          _items = body is List ? body : [];
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
        _message(ApiClient.messageFromBody(response.body) ?? 'Unable to load child schedule.');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      _message('Unable to connect to the server.');
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _text(Map item, String lower, String upper, String fallback) =>
      (_value(item, lower, upper)?.toString().trim().isNotEmpty ?? false)
          ? _value(item, lower, upper).toString()
          : fallback;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('Child Schedule'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        elevation: 0,
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? ListView(children: const [SizedBox(height: 260), Center(child: CircularProgressIndicator())])
            : _items.isEmpty
                ? ListView(
                    children: const [
                      SizedBox(height: 150),
                      Icon(Icons.event_busy, size: 54, color: Color(0xFF94A3B8)),
                      SizedBox(height: 16),
                      Center(child: Text('No schedule found', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                      SizedBox(height: 8),
                      Center(child: Text('There are no scheduled sessions for this child.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF64748B)))),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final raw = _items[index];
                      final item = raw is Map ? raw : <String, dynamic>{};
                      final day = _text(item, 'day', 'Day', 'Day not specified');
                      final time = _text(item, 'time', 'Time', 'Time not specified');
                      final type = _text(item, 'type', 'Type', 'Session');
                      final start = _text(item, 'startDate', 'StartDate', '—');
                      final end = _text(item, 'endDate', 'EndDate', '—');
                      return Card(
                        elevation: 0,
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              const Icon(Icons.calendar_month, color: _primary),
                              const SizedBox(width: 9),
                              Expanded(child: Text(day, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(color: const Color(0xFFE8F5F2), borderRadius: BorderRadius.circular(20)),
                                child: Text(type, style: const TextStyle(color: _primary, fontWeight: FontWeight.w600, fontSize: 12)),
                              ),
                            ]),
                            const SizedBox(height: 16),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(color: const Color(0xFFF3F7F7), borderRadius: BorderRadius.circular(12)),
                              child: Row(children: [
                                const Icon(Icons.access_time, size: 19, color: _primary),
                                const SizedBox(width: 9),
                                Expanded(child: Text(time, style: const TextStyle(fontWeight: FontWeight.w600))),
                              ]),
                            ),
                            const Divider(height: 24),
                            Row(children: [
                              Expanded(child: _dateColumn('START DATE', start)),
                              const SizedBox(width: 12),
                              Expanded(child: _dateColumn('END DATE', end)),
                            ]),
                          ]),
                        ),
                      );
                    },
                  ),
      ),
    );
  }

  Widget _dateColumn(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, letterSpacing: .7, color: Color(0xFF64748B), fontWeight: FontWeight.w700)),
          const SizedBox(height: 5),
          Text(value, style: const TextStyle(color: Color(0xFF334155))),
        ],
      );
}
