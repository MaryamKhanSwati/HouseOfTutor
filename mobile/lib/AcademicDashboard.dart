import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicWidgets.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/academic_service.dart';

/// One student's academic progress. The API decides who may open [path], so the
/// same screen serves the student, the tutor, a parent and the admin.
class AcademicDashboard extends StatefulWidget {
  const AcademicDashboard({super.key, required this.path, this.title = 'Academic Progress'});

  /// For example `/api/academics/me`. The PDF is at `$path/pdf`.
  final String path;
  final String title;

  @override
  State<AcademicDashboard> createState() => _AcademicDashboardState();
}

class _AcademicDashboardState extends State<AcademicDashboard> {
  late Future<dynamic> _report = AcademicService.get(widget.path);
  int? _courseId;

  Future<void> _reload() async {
    final next = AcademicService.get(widget.path);
    setState(() => _report = next);
    try {
      await next;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 4,
        child: Scaffold(
          backgroundColor: attendanceBackground,
          appBar: AppBar(
            title: Text(widget.title),
            backgroundColor: attendancePrimary,
            foregroundColor: Colors.white,
            actions: [
              IconButton(
                tooltip: 'Download PDF report',
                icon: const Icon(Icons.picture_as_pdf_outlined),
                onPressed: () => saveDownload(
                    context, '${widget.path}/pdf', 'progress-report.pdf'),
              ),
            ],
            bottom: const TabBar(
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              indicatorColor: Colors.white,
              tabs: [
                Tab(text: 'Overview'),
                Tab(text: 'Subjects'),
                Tab(text: 'Topics'),
                Tab(text: 'History'),
              ],
            ),
          ),
          body: FutureBuilder<dynamic>(
            future: _report,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: AttendanceLoader());
              }
              if (snapshot.hasError) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('${snapshot.error}', textAlign: TextAlign.center),
                        AttendanceButton(title: 'Try again', onPressed: _reload),
                      ],
                    ),
                  ),
                );
              }
              final report = Map<String, dynamic>.from(snapshot.data as Map);
              return TabBarView(
                children: [
                  _page(_overview(report)),
                  _page(_subjects(report)),
                  _page(_topics(report)),
                  _page(_history(report)),
                ],
              );
            },
          ),
        ),
      );

  Widget _page(List<Widget> children) => RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
          children: children,
        ),
      );

  List<Widget> _overview(Map<String, dynamic> report) {
    final summary = Map<String, dynamic>.from(report['summary'] as Map);
    final weakSubjects =
        rows(report['subjects']).where((s) => s['isWeak'] == true).toList();
    final weakTopics =
        rows(report['topics']).where((t) => t['status'] == 'Weak').toList();
    final results = rows(report['results']);
    final assignments = rows(report['assignments']);
    String marks(String p, String m) => summary[p] == null
        ? '-'
        : '${percent(summary[p])} (${summary[m]})';

    return [
      AttendanceTitle('${report['studentName']}'),
      const SizedBox(height: 10),
      AcademicMetrics({
        'Overall percentage': percent(summary['averagePercentage']),
        'Total assessments': '${summary['totalAssessments']}',
        'Attempted': '${summary['attempted']}',
        'Absent': '${summary['absent']}',
        'Highest': marks('highestPercentage', 'highestMarks'),
        'Lowest': marks('lowestPercentage', 'lowestMarks'),
        'Passed': '${summary['passed']}',
        'Failed': '${summary['failed']}',
        'Pending assignments': '${summary['pendingAssignments']}',
        'Completed assignments': '${summary['completedAssignments']}',
      }),
      AttendanceCard(children: [
        const AttendanceTitle('Improvement'),
        AttendanceNote(trendText(summary['trend'])),
      ]),
      const AttendanceSection('Weak subjects and topics'),
      if (weakSubjects.isEmpty && weakTopics.isEmpty)
        const AttendanceEmpty('No weak subjects or topics in published results.'),
      for (final s in weakSubjects)
        AttendanceCard(children: [
          Text('${s['courseTitle']}: ${percent(s['average'])}'),
          const Align(alignment: Alignment.centerLeft, child: Text('Weak subject', style: TextStyle(color: attendanceDanger))),
        ]),
      for (final t in weakTopics)
        AttendanceCard(children: [
          AttendanceTitle('${t['topicName']} · ${percent(t['average'])}'),
          AttendanceNote('${t['courseTitle']}. ${t['recommendation'] ?? ''}'),
        ]),
      const AttendanceSection('Recent results'),
      if (results.isEmpty) const AttendanceEmpty('No published results yet.'),
      ...results.take(5).map(_resultCard),
      const AttendanceSection('Assignments'),
      if (assignments.isEmpty) const AttendanceEmpty('No assignments yet.'),
      for (final a in assignments.take(8))
        AttendanceCard(children: [
          AttendanceTitle('${a['title']}'),
          AttendanceNote('${a['courseTitle']} · due ${dayTime(a['deadline'])}'),
          Align(
              alignment: Alignment.centerLeft,
              child: academicBadge('${a['status']}')),
        ]),
    ];
  }

  Widget _resultCard(Map<String, dynamic> r) => AttendanceCard(
        children: [
          AttendanceTitle('${r['title']}${r['isRetake'] == true ? ' (retake)' : ''}'),
          AttendanceNote(
              '${r['courseTitle']} · ${assessmentTypes[r['type']] ?? r['type']} · ${day(r['date'])} · ${r['tutorName']}'),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    r['isAbsent'] == true
                        ? 'Absent'
                        : '${num2(r['obtainedMarks'])}/${num2(r['totalMarks'])} · ${percent(r['percentage'])}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                academicBadge(r['isAbsent'] == true
                    ? 'Absent'
                    : r['passed'] == true
                        ? 'Passed'
                        : 'Failed'),
              ],
            ),
          ),
          if (r['counted'] != true)
            const AttendanceNote('Kept in history; another attempt counts towards the average.'),
          if (r['feedback'] != null) AttendanceNote('Feedback: ${r['feedback']}'),
        ],
      );

  List<Widget> _subjects(Map<String, dynamic> report) {
    final subjects = rows(report['subjects']);
    if (subjects.isEmpty) {
      return const [AttendanceEmpty('No subject results yet.')];
    }
    final weak = (report['thresholds'] as Map)['weak'] as num;
    return [
      const AttendanceSection('Subject-wise performance'),
      PercentBars(
        [for (final s in subjects) ('${s['courseTitle']}', s['average'] as num?)],
        weakBelow: weak,
      ),
      for (final s in subjects) ...[
        AttendanceSection('${s['courseTitle']}'),
        AttendanceCard(children: [
          AttendanceNote(
              'Passed ${s['passed']} · Failed ${s['failed']} · ${trendText(s['trend'])}'),
        ]),
        if (s['midTerm'] != null || s['final'] != null) ...[
          const AttendanceNote('Mid-Term compared with Final'),
          const SizedBox(height: 6),
          PercentBars(
            [
              ('Mid-Term Exam', s['midTerm'] as num?),
              ('Final Exam', s['final'] as num?),
            ],
            weakBelow: weak,
          ),
          if (s['midToFinalChange'] != null)
            AttendanceCard(children: [
              Text((s['midToFinalChange'] as num) >= 0
                  ? 'Improved by ${num2(s['midToFinalChange'])} points from Mid-Term to Final.'
                  : 'Declined by ${num2(-(s['midToFinalChange'] as num))} points from Mid-Term to Final.'),
            ]),
        ],
      ],
    ];
  }

  List<Widget> _topics(Map<String, dynamic> report) {
    final topics = rows(report['topics']);
    if (topics.isEmpty) {
      return const [
        AttendanceEmpty('Topic results appear after assessments with topics are published.')
      ];
    }
    final weak = (report['thresholds'] as Map)['weak'] as num;
    final courses = {for (final t in topics) '${t['courseTitle']}'};
    return [
      for (final course in courses) ...[
        AttendanceSection(course),
        PercentBars(
          [
            for (final t in topics.where((t) => t['courseTitle'] == course))
              ('${t['topicName']}', t['average'] as num?),
          ],
          weakBelow: weak,
        ),
        for (final t in topics.where((t) => t['courseTitle'] == course))
          AttendanceCard(children: [
            AttendanceTitle('${t['topicName']}'),
            AttendanceNote(
                '${t['assessments']} assessment(s) · ${t['completed'] == true ? 'Covered in class' : 'No class record'}'),
            Align(alignment: Alignment.centerLeft, child: academicBadge('${t['status']}')),
            if (t['recommendation'] != null) AttendanceNote('${t['recommendation']}'),
          ]),
      ],
    ];
  }

  List<Widget> _history(Map<String, dynamic> report) {
    final results = rows(report['results']);
    if (results.isEmpty) {
      return const [AttendanceEmpty('No published results yet.')];
    }
    final courses = <int, String>{
      for (final r in results) r['courseId'] as int: '${r['courseTitle']}'
    };
    final selected = courses.containsKey(_courseId) ? _courseId! : courses.keys.first;
    final mine = results.where((r) => r['courseId'] == selected).toList().reversed.toList();
    final monthly = rows(report['monthly']);

    return [
      AttendanceDropdown<int>(
        label: 'Subject',
        placeholder: 'Choose subject',
        selected: [selected],
        onChanged: (ids) => setState(() => _courseId = ids.first),
        options: [
          for (final course in courses.entries) AttendanceOption(course.key, course.value)
        ],
      ),
      PercentLine(
        [
          for (final r in mine)
            if (r['percentage'] != null && r['counted'] == true)
              (day(r['date']), r['percentage'] as num)
        ],
        label: 'Assessment history (%)',
      ),
      const AttendanceSection('Monthly progress (all subjects)'),
      PercentLine(
        [for (final m in monthly) ('${m['month']}', m['average'] as num)],
        label: 'Monthly average (%)',
      ),
      for (final m in monthly.reversed)
        AttendanceCard(children: [
          AttendanceTitle('${m['month']} · ${percent(m['average'])}'),
          AttendanceNote(
              '${m['assessments']} assessment(s) · passed ${m['passed']} · failed ${m['failed']}'),
        ]),
      const AttendanceSection('All results'),
      ...results.map(_resultCard),
    ];
  }
}
