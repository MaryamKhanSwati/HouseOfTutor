import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/api_client.dart';

class StudentProgressSection extends StatefulWidget {
  const StudentProgressSection({super.key});

  @override
  State<StudentProgressSection> createState() => StudentProgressSectionState();
}

class StudentProgressSectionState extends State<StudentProgressSection> {
  List<dynamic>? courses;
  String? error;
  int? selectedId;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final response = await ApiClient.get('/api/student/progress');
    if (!mounted) return;
    if (response.statusCode != 200) {
      setState(() { error = 'Unable to load progress. Please try again.'; courses = null; });
      return;
    }
    try {
      final data = jsonDecode(response.body) as List<dynamic>;
      setState(() {
        courses = data;
        error = null;
        if (!data.any((c) => c['courseId'] == selectedId)) {
          selectedId = data.isEmpty ? null : data.first['courseId'] as int;
        }
      });
    } catch (_) {
      setState(() { error = 'Unable to read progress. Please try again.'; courses = null; });
    }
  }

  @override
  Widget build(BuildContext context) {
    const teal = Color(0xFF0F766E);
    if (error != null) {
      return Card(child: ListTile(title: Text(error!), trailing: IconButton(
        tooltip: 'Retry', icon: const Icon(Icons.refresh), onPressed: refresh)));
    }
    if (courses == null) return const Center(child: CircularProgressIndicator());
    if (courses!.isEmpty) {
      return const Card(child: ListTile(title: Text('Course progress'),
        subtitle: Text('No booked classes yet. Progress appears after a booking is accepted.')));
    }
    final course = courses!.firstWhere((c) => c['courseId'] == selectedId);
    final percent = (course['completionPercentage'] as num).toDouble();
    final comments = (course['tutorComments'] as List<dynamic>).cast<String>();
    final rating = course['averageTutorRating'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Course progress', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          DropdownButton<int>(
            isExpanded: true, value: selectedId,
            items: courses!.map((c) => DropdownMenuItem<int>(value: c['courseId'] as int,
              child: Text(c['courseTitle'] as String, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (value) => setState(() => selectedId = value),
          ),
          Wrap(spacing: 24, runSpacing: 8, children: [
            Text('Total: ${course['totalClasses']}'),
            Text('Completed: ${course['completedClasses']}'),
            Text('Remaining: ${course['remainingClasses']}'),
          ]),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: (percent / 100).clamp(0.0, 1.0).toDouble(), color: teal),
          const SizedBox(height: 6),
          Text('${percent.toStringAsFixed(1)}% complete'),
          const SizedBox(height: 12),
          const Text('Student performance', style: TextStyle(fontWeight: FontWeight.bold)),
          if (rating != null) Text('Tutor rating: $rating / 5 (${course['tutorRatingCount']} ratings)'),
          if (rating == null && comments.isEmpty)
            const Text('No tutor performance feedback available yet.'),
          for (final comment in comments) Padding(
            padding: const EdgeInsets.only(top: 4), child: Text('Tutor: $comment')),
          const SizedBox(height: 6),
          const Text('Based on accepted and completed bookings; cancelled and replaced classes are excluded.',
            style: TextStyle(fontSize: 12, color: Colors.black54)),
        ]),
      ),
    );
  }
}
