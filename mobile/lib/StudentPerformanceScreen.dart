import 'package:flutter/material.dart';
import 'package:house_of_tutor/AcademicDashboard.dart';
import 'package:house_of_tutor/AttendanceWidgets.dart';
import 'package:house_of_tutor/services/attendance_service.dart';
import 'package:house_of_tutor/services/performance_service.dart';

// ====================================================================
// MY PERFORMANCE (student) / STUDENT PERFORMANCE (tutor)
// ====================================================================
//
// Student: opens their own report.
// Tutor  : pass tutorMode: true to choose one of their students first.

class StudentPerformanceScreen extends StatefulWidget {
  const StudentPerformanceScreen({super.key, this.tutorMode = false});

  final bool tutorMode;

  @override
  State<StudentPerformanceScreen> createState() =>
      _StudentPerformanceScreenState();
}

class _StudentPerformanceScreenState extends State<StudentPerformanceScreen> {
  List<PerformanceStudent> _students = [];
  int? _selectedId;

  PerformanceReport? _report;
  String? _error;
  bool _loading = true;

  // Only the newest request may update the screen, so a slow answer for the
  // previous student never appears under the newly selected one.
  int _latest = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ==================================================================
  // DATA
  // ==================================================================

  Future<void> _load() async {
    final request = ++_latest;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (widget.tutorMode) {
        final students = await PerformanceService.students();
        if (!mounted || request != _latest) return;
        setState(() {
          _students = students;
          if (!students.any((student) => student.studentId == _selectedId)) {
            _selectedId = students.isEmpty ? null : students.first.studentId;
            _report = null;
          }
        });
      }

      final studentId = _selectedId;
      final PerformanceReport? report;
      if (!widget.tutorMode) {
        report = await PerformanceService.mine();
      } else if (studentId != null) {
        report = await PerformanceService.ofStudent(studentId);
      } else {
        report = null;
      }

      if (!mounted || request != _latest) return;
      setState(() {
        _report = report;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _latest) return;
      setState(() {
        _error = error is AttendanceException
            ? error.message
            : 'Unable to load the performance report.';
        _loading = false;
      });
    }
  }

  void _chooseStudent(int studentId) {
    if (studentId == _selectedId) return;
    setState(() {
      _selectedId = studentId;
      _report = null;
    });
    _load();
  }

  // ==================================================================
  // UI
  // ==================================================================

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final error = _error;

    return Scaffold(
      backgroundColor: attendanceBackground,
      appBar: attendanceAppBar(
        widget.tutorMode ? 'Student Performance' : 'My Performance',
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: attendancePrimary,
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 18, 14, 40),
            children: [
              if (_students.isNotEmpty)
                AttendanceDropdown<int>(
                  label: 'Student',
                  placeholder: 'Choose student',
                  selected: [?_selectedId],
                  onChanged: (ids) => _chooseStudent(ids.first),
                  options: [
                    for (final student in _students)
                      AttendanceOption(student.studentId, student.name),
                  ],
                ),
              if (error != null)
                AttendanceCard(
                  children: [
                    Text(
                      error,
                      style: const TextStyle(color: attendanceDanger),
                    ),
                    AttendanceButton(
                      title: 'Try again',
                      outlined: true,
                      onPressed: _load,
                    ),
                  ],
                ),
              if (report != null)
                ..._reportSections(report)
              else if (_loading)
                const Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: AttendanceLoader(),
                )
              else if (error == null)
                const AttendanceEmpty('No linked students found.'),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _reportSections(PerformanceReport report) => [
        AttendanceTitle(report.studentName),
        AttendanceButton(
          title: 'Assessment progress',
          onPressed: () => openAttendancePage(
            context,
            AcademicDashboard(
              path: widget.tutorMode
                  ? '/api/academics/tutor/students/${report.studentId}'
                  : '/api/academics/me',
              title: widget.tutorMode ? report.studentName : 'My Progress',
            ),
          ),
        ),
        const SizedBox(height: 10),
        ..._summary(report),
        const AttendanceSection('Course performance'),
        if (report.courses.isEmpty)
          const AttendanceEmpty('No course performance records yet.'),
        ...report.courses.map(_courseCard),
        const AttendanceSection('Self-reported course grades'),
        if (report.marks.isEmpty)
          const AttendanceEmpty('No course grades have been added yet.'),
        ...report.marks.map(_gradeCard),
        const AttendanceSection('Attendance history'),
        if (report.attendance.isEmpty)
          const AttendanceEmpty('No attendance history yet.'),
        ...report.attendance.map(_attendanceCard),
        const AttendanceSection('Tutor feedback'),
        if (report.notes.isEmpty)
          const AttendanceEmpty('No tutor feedback yet.'),
        ...report.notes.map(_feedbackCard),
      ];

  List<Widget> _summary(PerformanceReport report) {
    final records = report.attendanceRecords;
    final average = report.averageMarks;
    final total = report.totalClasses;
    final completed = report.completedClasses;

    return [
      _metricCard(
        title: 'Attendance',
        value: records > 0 ? _percent(report.attendancePercentage) : 'No records',
        progress: report.attendancePercentage / 100,
        helper: records > 0
            ? '$records attendance record${records == 1 ? '' : 's'}'
            : 'Attendance appears after a class is marked.',
      ),
      _metricCard(
        title: 'Self-reported grade',
        value: average != null
            ? _percent(average)
            : report.gradedCourses > 0
                ? '${report.gradedCourses} course '
                    'grade${report.gradedCourses == 1 ? '' : 's'}'
                : 'No grades',
        progress: (average ?? 0) / 100,
        helper: 'Entered by the student. Assessment marks are under '
            'Assessment progress.',
      ),
      _metricCard(
        title: 'Class progress',
        value: '$completed / $total booked classes',
        progress: total == 0 ? 0 : completed / total,
        helper: 'Accepted and completed bookings; cancelled classes are '
            'excluded.',
      ),
    ];
  }

  static String _percent(double value) => '${value.toStringAsFixed(1)}%';

  Widget _bar(double progress) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(
          value: progress.clamp(0.0, 1.0),
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
          color: attendancePrimary,
          backgroundColor: attendanceBorder,
        ),
      );

  Widget _metricCard({
    required String title,
    required String value,
    required double progress,
    required String helper,
  }) =>
      AttendanceCard(
        children: [
          AttendanceTitle(title),
          _bar(progress),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: attendanceText,
            ),
          ),
          AttendanceNote(helper),
        ],
      );

  Widget _courseCard(CoursePerformance course) => AttendanceCard(
        children: [
          Row(
            children: [
              Expanded(child: AttendanceTitle(course.courseTitle)),
              if (course.grade != null) ...[
                const SizedBox(width: 8),
                // "Scheduled" is the teal badge colour.
                AttendanceBadge(
                  status: 'Scheduled',
                  label: 'Grade ${course.grade}',
                ),
              ],
            ],
          ),
          _bar(course.completionPercentage / 100),
          AttendanceNote(
            '${course.completedClasses} of ${course.totalClasses} booked '
            'classes completed (${_percent(course.completionPercentage)})',
          ),
          AttendanceNote(
            course.attendanceRecords > 0
                ? 'Attendance: ${_percent(course.attendancePercentage)} '
                    '(${course.attendanceRecords} '
                    'record${course.attendanceRecords == 1 ? '' : 's'})'
                : 'No attendance records for this course',
          ),
        ],
      );

  Widget _gradeCard(CourseGrade mark) {
    final marks = mark.marksObtained;
    return AttendanceCard(
      children: [
        AttendanceTitle(mark.title),
        AttendanceNote(
          [
            if (mark.grade != null) 'Grade: ${mark.grade}',
            if (marks != null)
              '${marks.toStringAsFixed(marks % 1 == 0 ? 0 : 1)}'
                  '/${mark.totalMarks}',
          ].join(' · '),
        ),
      ],
    );
  }

  Widget _attendanceCard(PerformanceAttendance item) => AttendanceCard(
        children: [
          AttendanceTitle(item.courseTitle, status: item.attendanceStatus),
          AttendanceNote(
            [?item.classType, if (item.date != null) niceDate(item.date)]
                .join(' · '),
          ),
          if (item.remarks != null) AttendanceNote(item.remarks!),
        ],
      );

  Widget _feedbackCard(TutorFeedbackNote note) => AttendanceCard(
        children: [
          Text(
            note.note,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: attendanceText,
            ),
          ),
          AttendanceNote(
            [
              ?note.courseTitle,
              ?note.tutorName,
              if (note.rating != null) 'Rating: ${note.rating}/5',
              if (note.createdAt != null) niceDate(note.createdAt),
            ].join(' · '),
          ),
        ],
      );
}












































// import 'dart:convert';
// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/services/api_client.dart';

// class StudentPerformanceScreen extends StatefulWidget {
//   final bool tutorMode;
//   const StudentPerformanceScreen({super.key, this.tutorMode=false});
//   @override State<StudentPerformanceScreen> createState()=>_StudentPerformanceScreenState();
// }
// class _StudentPerformanceScreenState extends State<StudentPerformanceScreen>{
//   List<dynamic> students=[]; int? selected; Map<String,dynamic>? report; bool loading=true; String? error;
//   @override void initState(){super.initState();_load();}
//   Future<void> _load() async { try {
//     if(widget.tutorMode){final r=await ApiClient.get('/api/performance/students');if(r.statusCode!=200)throw Exception('Unable to load your students.');students=jsonDecode(r.body);if(selected==null&&students.isNotEmpty)selected=students.first['studentId'];if(selected!=null)await _report();}
//     else {final r=await ApiClient.get('/api/performance/mine');if(r.statusCode!=200)throw Exception('Unable to load performance report.');report=jsonDecode(r.body);}
//     if(mounted)setState(()=>loading=false);
//   }catch(e){if(mounted)setState((){loading=false;error=e.toString().replaceFirst('Exception: ','');});} }
//   Future<void> _report() async {final r=await ApiClient.get('/api/performance/students/$selected');if(r.statusCode!=200)throw Exception('Unable to load selected student report.');report=jsonDecode(r.body);}
//   Widget _metric(String title,String value,double p)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(fontWeight:FontWeight.bold)),const SizedBox(height:8),LinearProgressIndicator(value:p.clamp(0,1)),const SizedBox(height:5),Text(value)])));
//   @override Widget build(BuildContext context){return Scaffold(appBar:AppBar(title:Text(widget.tutorMode?'Student Performance':'My Performance')),body:loading?const Center(child:CircularProgressIndicator()):error!=null?Center(child:Text(error!)):ListView(padding:const EdgeInsets.all(16),children:[
//     if(widget.tutorMode) DropdownButton<int>(value:selected,hint:const Text('Choose student'),isExpanded:true,items:students.map((s)=>DropdownMenuItem<int>(value:s['studentId'],child:Text(s['name']??'Student'))).toList(),onChanged:(v)async{setState(()=>selected=v);try{await _report();setState((){});}catch(e){setState(()=>error=e.toString());}}),
//     if(report==null)const Text('No linked students found.') else ...[
//       _metric('Attendance','${report!['attendancePercentage']}%',(report!['attendancePercentage'] as num).toDouble()/100),
//       _metric('Average marks','${report!['averageMarks']}%',(report!['averageMarks'] as num).toDouble()/100),
//       _metric('Learning progress','${report!['completedClasses']} / ${report!['totalClasses']} classes', (report!['totalClasses']==0?0:report!['completedClasses']/report!['totalClasses']).toDouble()),
//       const ListTile(title:Text('Assessment marks'),subtitle:Text('Obtained / total')),
//       ...(report!['marks'] as List).map((m)=>ListTile(title:Text('${m['title']} · ${m['assessmentType']}'),subtitle:Text('${m['marksObtained']} / ${m['totalMarks']} · ${m['assessmentDate']}'))),
//       const ListTile(title:Text('Attendance history')),
//       ...(report!['attendance'] as List).map((a)=>ListTile(leading:Icon(a['attendanceStatus']=='Present'?Icons.check_circle:Icons.cancel,color:a['attendanceStatus']=='Present'?Colors.green:Colors.red),title:Text(a['attendanceStatus']),subtitle:Text(a['markedAt'].toString()))),
//       const ListTile(title:Text('Tutor progress notes')),
//       ...(report!['notes'] as List).map((n)=>ListTile(leading:const Icon(Icons.notes),title:Text(n['note']),subtitle:Text(n['createdAt'].toString()))),
//     ]]) );}
// }
