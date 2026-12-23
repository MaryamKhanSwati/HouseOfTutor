import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicDashboard.dart';
import 'package:house_of_tutor/AcademicWidgets.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/TutorAssessmentDetail.dart';
import 'package:house_of_tutor/TutorAssessmentForm.dart';
import 'package:house_of_tutor/services/academic_service.dart';

/// The tutor's assessments. [examsOnly] opens the Mid-Term and Final management view.
class TutorAssessments extends StatefulWidget {
  const TutorAssessments({super.key, this.examsOnly = false});

  final bool examsOnly;

  @override
  State<TutorAssessments> createState() => _TutorAssessmentsState();
}

class _TutorAssessmentsState extends State<TutorAssessments> {
  final _page = GlobalKey<AttendancePageState<List<Map<String, dynamic>>>>();
  String? _type;

  Future<void> _open(Widget page) async {
    await openAttendancePage(context, page);
    _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final types = widget.examsOnly
        ? {'MidTerm': assessmentTypes['MidTerm']!, 'Final': assessmentTypes['Final']!}
        : assessmentTypes;
    return AttendancePage<List<Map<String, dynamic>>>(
      key: _page,
      title: widget.examsOnly ? 'Mid-Term & Final Exams' : 'Assessments',
      load: () async => rows(await AcademicService.get(widget.examsOnly
          ? '/api/assessments?type=MidTerm,Final'
          : '/api/assessments')),
      builder: (context, items) {
        final shown = items
            .where((a) => _type == null || a['assessmentType'] == _type)
            .toList();
        return [
          AttendanceButton(
            title: widget.examsOnly ? 'Schedule an exam' : 'Create assessment',
            onPressed: () => _open(TutorAssessmentForm(
                initialType: widget.examsOnly ? (_type ?? 'MidTerm') : 'Quiz')),
          ),
          AttendanceButton(
            title: 'Topic-wise performance and student progress',
            outlined: true,
            onPressed: () => openAttendancePage(context, const TutorProgress()),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('All'),
                selected: _type == null,
                onSelected: (_) => setState(() => _type = null),
              ),
              for (final type in types.entries)
                ChoiceChip(
                  label: Text(type.value),
                  selected: _type == type.key,
                  onSelected: (_) => setState(() => _type = type.key),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (shown.isEmpty) const AttendanceEmpty('No assessments yet.'),
          for (final a in shown)
            AttendanceCard(
              onTap: () => _open(
                  TutorAssessmentDetail(assessmentId: a['assessmentId'] as int)),
              children: [
                AttendanceTitle(
                    '${a['title']}${a['retakeOfAssessmentId'] != null ? ' (retake)' : ''}'),
                AttendanceNote(
                    '${a['courseTitle']} · ${assessmentTypes[a['assessmentType']]} · ${day(a['assessmentDate'])}'),
                AttendanceNote(
                    'Results published: ${a['publishedCount']}/${a['studentCount']}'),
                const SizedBox(height: 6),
                Align(alignment: Alignment.centerLeft, child: academicBadge('${a['status']}')),
              ],
            ),
        ];
      },
    );
  }
}

/// Topic-wise results of the tutor's assessments and each student's progress.
class TutorProgress extends StatefulWidget {
  const TutorProgress({super.key});

  @override
  State<TutorProgress> createState() => _TutorProgressState();
}

class _TutorProgressState extends State<TutorProgress> {
  final _page = GlobalKey<AttendancePageState<Map<String, dynamic>>>();
  int? _courseId;

  @override
  Widget build(BuildContext context) => AttendancePage<Map<String, dynamic>>(
        key: _page,
        title: 'Progress Monitoring',
        load: () async => Map<String, dynamic>.from(await AcademicService.get(
                '/api/academics/tutor/overview${_courseId == null ? '' : '?courseId=$_courseId'}')
            as Map),
        builder: (context, data) {
          final topics = rows(data['topics']);
          final students = rows(data['students']);
          return [
            AttendanceDropdown<int>(
              label: 'Subject',
              placeholder: 'All subjects',
              selected: [?_courseId],
              onChanged: (ids) {
                _courseId = ids.first == 0 ? null : ids.first;
                _page.currentState?.reload();
              },
              options: [
                const AttendanceOption(0, 'All subjects'),
                for (final c in rows(data['courses']))
                  AttendanceOption(c['courseId'] as int, '${c['courseTitle']}'),
              ],
            ),
            const AttendanceSection('Topic-wise performance (weakest first)'),
            if (topics.isEmpty)
              const AttendanceEmpty('Publish results for assessments with topics to see this.')
            else
              PercentBars([
                for (final t in topics)
                  ('${t['topicName']} · ${t['courseTitle']}', t['average'] as num?)
              ]),
            for (final t in topics)
              AttendanceCard(children: [
                AttendanceTitle('${t['topicName']}'),
                AttendanceNote(
                    '${t['assessments']} assessment(s) · ${t['completed'] == true ? 'Covered in class' : 'No class record'} · ${t['weakStudents']} weak student(s)'),
                Wrap(spacing: 6, children: [
                  academicBadge('${t['status']}'),
                  if (t['needsRevision'] == true)
                    const AttendanceBadge(status: 'Late', label: 'Needs revision'),
                ]),
              ]),
            const AttendanceSection('Students'),
            if (students.isEmpty) const AttendanceEmpty('No enrolled students.'),
            for (final s in students)
              AttendanceCard(
                onTap: () => openAttendancePage(
                    context,
                    AcademicDashboard(
                      path: '/api/academics/tutor/students/${s['studentId']}',
                      title: '${s['name']}',
                    )),
                children: [
                  AttendanceTitle('${s['name']}'),
                  AttendanceNote(
                      'Average ${percent(s['average'])} · ${s['assessments']} assessment(s)'),
                  Wrap(spacing: 6, children: [
                    if (s['trend'] != 'NotEnoughData') academicBadge('${s['trend']}'),
                    if (s['isWeak'] == true) academicBadge('Weak'),
                  ]),
                ],
              ),
          ];
        },
      );
}
