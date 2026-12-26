import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicDashboard.dart';
import 'package:house_of_tutor/AcademicWidgets.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/academic_service.dart';

class StudentAssessments extends StatefulWidget {
  const StudentAssessments({super.key});

  @override
  State<StudentAssessments> createState() => _StudentAssessmentsState();
}

class _StudentAssessmentsState extends State<StudentAssessments> {
  final _page = GlobalKey<AttendancePageState<List<Map<String, dynamic>>>>();
  String _filter = 'All';

  @override
  Widget build(BuildContext context) =>
      AttendancePage<List<Map<String, dynamic>>>(
        key: _page,
        title: 'Assessments & Results',
        load: () async =>
            rows(await AcademicService.get('/api/student/assessments')),
        builder: (context, items) {
          final shown = items
              .where((a) => switch (_filter) {
                    'Assignments' => a['assessmentType'] == 'Assignment',
                    'Results' => a['published'] == true,
                    _ => true,
                  })
              .toList();
          return [
            AttendanceButton(
              title: 'My progress dashboard',
              onPressed: () => openAttendancePage(context,
                  const AcademicDashboard(path: '/api/academics/me', title: 'My Progress')),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final filter in ['All', 'Assignments', 'Results'])
                  ChoiceChip(
                    label: Text(filter),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (shown.isEmpty) const AttendanceEmpty('Nothing here yet.'),
            for (final a in shown)
              AttendanceCard(
                onTap: () async {
                  await openAttendancePage(context,
                      StudentAssessmentDetail(assessmentId: a['assessmentId'] as int));
                  _page.currentState?.reload();
                },
                children: [
                  AttendanceTitle('${a['title']}'),
                  AttendanceNote(
                      '${a['courseTitle']} · ${assessmentTypes[a['assessmentType']]} · ${day(a['assessmentDate'])}'),
                  if (a['submissionDeadline'] != null)
                    AttendanceNote('Due ${dayTime(a['submissionDeadline'])}'),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, children: [
                    if (a['submissionStatus'] != null)
                      academicBadge('${a['submissionStatus']}'),
                    if (a['result'] != null) academicBadge('${a['result']}'),
                  ]),
                ],
              ),
          ];
        },
      );
}

class StudentAssessmentDetail extends StatefulWidget {
  const StudentAssessmentDetail({super.key, required this.assessmentId});

  final int assessmentId;

  @override
  State<StudentAssessmentDetail> createState() => _StudentAssessmentDetailState();
}

class _StudentAssessmentDetailState extends State<StudentAssessmentDetail> {
  final _page = GlobalKey<AttendancePageState<Map<String, dynamic>>>();
  List<PlatformFile> _files = [];
  bool _busy = false;

  Future<void> _pick() async {
    final picked = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const [
        'pdf', 'doc', 'docx', 'ppt', 'pptx', 'xls', 'xlsx', 'txt', 'zip', 'jpg', 'jpeg', 'png'
      ],
    );
    if (picked != null && mounted) setState(() => _files = picked.files);
  }

  Future<void> _submit() async {
    if (_files.length > 5 || _files.any((f) => f.size > 10 * 1024 * 1024)) {
      showAttendanceMessage(context, 'Choose up to 5 files of 10 MB or less each.', error: true);
      return;
    }
    setState(() => _busy = true);
    final ok = await academicAction(
        context, () => AcademicService.submit(widget.assessmentId, _files));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _files = [];
    });
    if (ok) _page.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => AttendancePage<Map<String, dynamic>>(
        key: _page,
        title: 'Assessment',
        load: () async => Map<String, dynamic>.from(await AcademicService.get(
            '/api/student/assessments/${widget.assessmentId}') as Map),
        builder: (context, a) => [
          AttendanceCard(children: [
            AttendanceTitle('${a['title']}'),
            AttendanceNote(
                '${a['courseTitle']} · ${assessmentTypes[a['assessmentType']]} · ${a['tutorName']}'),
            AttendanceNote('Date: ${day(a['assessmentDate'])}'),
            if (a['submissionDeadline'] != null)
              AttendanceNote('Deadline: ${dayTime(a['submissionDeadline'])}'),
            AttendanceNote(
                'Total ${num2(a['totalMarks'])} · passing ${num2(a['passingMarks'])}'),
            if ((a['topics'] as List).isNotEmpty)
              AttendanceNote('Topics: ${(a['topics'] as List).join(', ')}'),
            if (a['description'] != null) AttendanceNote('${a['description']}'),
            if (a['instructions'] != null)
              AttendanceNote('Instructions: ${a['instructions']}'),
            if (a['questionFileName'] != null)
              questionFileButton(context, a['assessmentId'] as int, a['questionFileName']),
          ]),
          if (a['published'] == true)
            AttendanceCard(children: [
              const AttendanceTitle('Result'),
              Text(
                a['isAbsent'] == true
                    ? 'Absent'
                    : '${num2(a['marks'])}/${num2(a['totalMarks'])} · ${percent(a['percentage'])}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Align(alignment: Alignment.centerLeft, child: academicBadge('${a['result']}')),
              if (a['feedback'] != null) AttendanceNote('Feedback: ${a['feedback']}'),
            ])
          else
            const AttendanceCard(children: [
              AttendanceNote('Marks and feedback appear after your tutor publishes them.'),
            ]),
          if (a['submissionStatus'] != null) ...[
            const AttendanceSection('My submission'),
            AttendanceCard(children: [
              Align(
                  alignment: Alignment.centerLeft,
                  child: academicBadge('${a['submissionStatus']}')),
              if (a['submittedAt'] != null)
                AttendanceNote('Submitted ${dayTime(a['submittedAt'])}'),
              for (final file in rows(a['files']))
                TextButton.icon(
                  onPressed: () => saveDownload(context,
                      '/api/academics/files/${file['fileId']}', '${file['originalName']}'),
                  icon: const Icon(Icons.download),
                  label: Text('${file['originalName']}'),
                ),
              if (a['canSubmit'] == true) ...[
                for (final file in _files) AttendanceNote('Selected: ${file.name}'),
                AttendanceButton(title: 'Choose files', outlined: true, onPressed: _pick),
                AttendanceButton(
                  title: a['submittedAt'] == null ? 'Submit assignment' : 'Replace submission',
                  busy: _busy,
                  onPressed: _files.isEmpty ? null : _submit,
                ),
              ] else if (a['submitBlockedReason'] != null)
                AttendanceNote('${a['submitBlockedReason']}'),
            ]),
          ],
        ],
      );
}
