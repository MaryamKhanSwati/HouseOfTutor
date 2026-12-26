import 'package:http/http.dart' as http;

import 'package:house_of_tutor/services/api_client.dart';

// ====================================================================
// ATTENDANCE, COURSE TOPICS AND MAKE-UP CLASSES
// ====================================================================
//
// Every backend call of the attendance flow lives here:
//   AttendanceController   -> /api/Attendance/...
//   MakeupClassController  -> /api/MakeupClass/...
//   TopicController        -> /api/Topic/...
//
// Dates are kept as "yyyy-MM-dd" and times as "HH:mm:ss" strings, exactly
// as the backend sends (DateOnly / TimeOnly) and expects them.

/// Who is looking at a shared attendance screen.
enum AttendanceRole { tutor, student, parent }

/// The attendance values accepted by the backend (AttendanceRules.cs).
const List<String> attendanceStatuses = [
  'Present',
  'Absent',
  'Late',
  'Excused',
];

/// Carries the message sent by the server, ready to show to the user.
class AttendanceException implements Exception {
  const AttendanceException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

// ====================================================================
// DATE AND TIME HELPERS
// ====================================================================

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _pad(int value) => value.toString().padLeft(2, '0');

/// DateTime -> "yyyy-MM-dd"
String toApiDate(DateTime date) =>
    '${date.year}-${_pad(date.month)}-${_pad(date.day)}';

/// 14, 30 -> "14:30:00"
String toApiTime(int hour, int minute) => '${_pad(hour)}:${_pad(minute)}:00';

/// "2026-12-23" -> "23 Dec 2026"
String niceDate(String? value) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value ?? '');
  if (match == null) return value ?? '';
  final month = int.parse(match.group(2)!);
  if (month < 1 || month > 12) return value!;
  return '${int.parse(match.group(3)!)} ${_months[month - 1]} ${match.group(1)}';
}

/// "14:30:00" -> "2:30 pm"
String niceTime(String? value) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(value ?? '');
  if (match == null) return value ?? '';
  final hour = int.parse(match.group(1)!);
  return '${hour % 12 == 0 ? 12 : hour % 12}:${match.group(2)} '
      '${hour < 12 ? 'am' : 'pm'}';
}

String niceTimeRange(String start, String end) =>
    '${niceTime(start)} – ${niceTime(end)}';

// ====================================================================
// JSON HELPERS
// ====================================================================

int _int(dynamic value) => _intOrNull(value) ?? 0;

int? _intOrNull(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

double _double(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

String _str(dynamic value, [String fallback = '']) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? fallback : text;
}

String? _strOrNull(dynamic value) {
  final text = _str(value);
  return text.isEmpty ? null : text;
}

List<T> _list<T>(dynamic value, T Function(Map<dynamic, dynamic>) fromJson) =>
    value is List ? value.whereType<Map>().map(fromJson).toList() : <T>[];

// ====================================================================
// MODELS
// ====================================================================

/// A topic as it appears on a class, a make-up class or the class form.
class TopicItem {
  const TopicItem({
    required this.topicId,
    required this.topicName,
    this.alreadyCovered = false,
  });

  final int topicId;
  final String topicName;
  final bool alreadyCovered;

  factory TopicItem.fromJson(Map<dynamic, dynamic> json) => TopicItem(
        topicId: _int(json['topicId']),
        topicName: _str(json['topicName'], 'Topic'),
        alreadyCovered: json['alreadyCovered'] == true,
      );

  static String names(List<TopicItem> topics) =>
      topics.map((topic) => topic.topicName).join(', ');
}

/// A study group of the logged-in tutor.
class TutorAttendanceGroup {
  const TutorAttendanceGroup({
    required this.studyGroupId,
    required this.groupName,
    required this.courseTitle,
    required this.memberCount,
    required this.classCount,
  });

  final int studyGroupId;
  final String groupName;
  final String courseTitle;
  final int memberCount;
  final int classCount;

  factory TutorAttendanceGroup.fromJson(Map<dynamic, dynamic> json) =>
      TutorAttendanceGroup(
        studyGroupId: _int(json['studyGroupId']),
        groupName: _str(json['groupName'], 'Study Group'),
        courseTitle: _str(json['courseTitle'], 'Course'),
        memberCount: _int(json['memberCount']),
        classCount: _int(json['classCount']),
      );
}

/// The four figures shown on every attendance card.
class AttendanceFigures {
  const AttendanceFigures({
    required this.total,
    required this.attended,
    required this.missed,
    required this.percentage,
  });

  final int total;
  final int attended;
  final int missed;
  final double percentage;

  factory AttendanceFigures.fromJson(Map<dynamic, dynamic> json) =>
      AttendanceFigures(
        total: _int(json['totalClasses']),
        attended: _int(json['attendedClasses']),
        missed: _int(json['missedClasses']),
        percentage: _double(json['attendancePercentage']),
      );

  /// 100.0 -> "100%", 66.7 -> "66.7%"
  String get percentLabel => percentage == percentage.roundToDouble()
      ? '${percentage.toInt()}%'
      : '$percentage%';
}

/// One student of a group, as listed for the tutor.
class GroupStudentAttendance {
  const GroupStudentAttendance({
    required this.studentId,
    required this.studentName,
    required this.figures,
    required this.outstandingTopics,
  });

  final int studentId;
  final String studentName;
  final AttendanceFigures figures;
  final int outstandingTopics;

  factory GroupStudentAttendance.fromJson(Map<dynamic, dynamic> json) =>
      GroupStudentAttendance(
        studentId: _int(json['studentId']),
        studentName: _str(json['studentName'], 'Student'),
        figures: AttendanceFigures.fromJson(json),
        outstandingTopics: _int(json['outstandingTopics']),
      );
}

/// A student and their attendance status in one class.
class StudentMark {
  const StudentMark({
    required this.studentId,
    required this.studentName,
    this.attendanceStatus,
    this.remarks,
    this.isRequired = true,
  });

  final int studentId;
  final String studentName;
  final String? attendanceStatus;
  final String? remarks;

  /// Make-up classes only: false once the student no longer has to attend.
  final bool isRequired;

  factory StudentMark.fromJson(Map<dynamic, dynamic> json) => StudentMark(
        studentId: _int(json['studentId']),
        studentName: _str(json['studentName'], 'Student'),
        attendanceStatus: _strOrNull(json['attendanceStatus']),
        remarks: _strOrNull(json['remarks']),
        isRequired: json['isRequired'] != false,
      );
}

/// A class whose attendance has been saved by the tutor.
class GroupClassRecord {
  const GroupClassRecord({
    required this.groupClassId,
    required this.classDate,
    required this.startTime,
    required this.endTime,
    required this.topics,
    required this.attendance,
    this.remarks,
  });

  final int groupClassId;
  final String classDate;
  final String startTime;
  final String endTime;
  final String? remarks;
  final List<TopicItem> topics;
  final List<StudentMark> attendance;

  factory GroupClassRecord.fromJson(Map<dynamic, dynamic> json) =>
      GroupClassRecord(
        groupClassId: _int(json['groupClassId']),
        classDate: _str(json['classDate']),
        startTime: _str(json['startTime']),
        endTime: _str(json['endTime']),
        remarks: _strOrNull(json['remarks']),
        topics: _list(json['topics'], TopicItem.fromJson),
        attendance: _list(json['attendance'], StudentMark.fromJson),
      );
}

/// A class on the group's schedule (it comes from an accepted request).
class ScheduledGroupClass {
  const ScheduledGroupClass({
    required this.requestId,
    required this.classDate,
    required this.startTime,
    required this.endTime,
    this.marked = false,
    this.attendanceStatus,
  });

  final int requestId;
  final String classDate;
  final String startTime;
  final String endTime;

  /// Tutor's class form: attendance has already been saved.
  final bool marked;

  /// Student's class list: the student's own status, null until marked.
  final String? attendanceStatus;

  factory ScheduledGroupClass.fromJson(Map<dynamic, dynamic> json) =>
      ScheduledGroupClass(
        requestId: _int(json['requestId']),
        classDate: _str(json['classDate']),
        startTime: _str(json['startTime']),
        endTime: _str(json['endTime']),
        marked: json['marked'] == true,
        attendanceStatus: _strOrNull(json['attendanceStatus']),
      );

  String get label =>
      '${niceDate(classDate)}, ${niceTimeRange(startTime, endTime)}';
}

/// Everything the "Mark Attendance" screen needs.
class ClassFormData {
  const ClassFormData({
    required this.scheduledClasses,
    required this.students,
    required this.topics,
    this.nextClassDate,
  });

  final List<ScheduledGroupClass> scheduledClasses;
  final String? nextClassDate;
  final List<StudentMark> students;
  final List<TopicItem> topics;

  factory ClassFormData.fromJson(Map<dynamic, dynamic> json) => ClassFormData(
        scheduledClasses:
            _list(json['scheduledClasses'], ScheduledGroupClass.fromJson),
        nextClassDate: _strOrNull(json['nextClassDate']),
        students: _list(json['students'], StudentMark.fromJson),
        topics: _list(json['topics'], TopicItem.fromJson),
      );
}

/// One study group of a student, with that student's figures.
class StudentGroupSummary {
  const StudentGroupSummary({
    required this.studyGroupId,
    required this.groupName,
    required this.courseTitle,
    required this.tutorName,
    required this.figures,
    required this.outstandingTopics,
  });

  final int studyGroupId;
  final String groupName;
  final String courseTitle;
  final String tutorName;
  final AttendanceFigures figures;
  final int outstandingTopics;

  factory StudentGroupSummary.fromJson(Map<dynamic, dynamic> json) =>
      StudentGroupSummary(
        studyGroupId: _int(json['studyGroupId']),
        groupName: _str(json['groupName'], 'Study Group'),
        courseTitle: _str(json['courseTitle'], 'Course'),
        tutorName: _str(json['tutorName'], 'Tutor'),
        figures: AttendanceFigures.fromJson(json),
        outstandingTopics: _int(json['outstandingTopics']),
      );
}

/// One course over one-to-one, group and make-up classes.
class CourseAttendance {
  const CourseAttendance({
    required this.courseTitle,
    required this.figures,
    required this.excusedClasses,
    required this.lowAttendance,
    required this.topicsDone,
    required this.topicsTotal,
  });

  final String courseTitle;
  final AttendanceFigures figures;

  /// Excused or on approved leave, so left out of the percentage.
  final int excusedClasses;
  final bool lowAttendance;
  final int topicsDone;
  final int topicsTotal;

  factory CourseAttendance.fromJson(Map<dynamic, dynamic> json) =>
      CourseAttendance(
        courseTitle: _str(json['courseTitle'], 'Course'),
        figures: AttendanceFigures.fromJson(json),
        excusedClasses: _int(json['excusedClasses']),
        lowAttendance: json['lowAttendance'] == true,
        topicsDone: _int(json['topicsDone']),
        topicsTotal: _int(json['topicsTotal']),
      );
}

/// A time when the tutor and the chosen students are all free.
class MakeupSlot {
  const MakeupSlot({
    required this.classDate,
    required this.startTime,
    required this.endTime,
  });

  final String classDate;
  final String startTime;
  final String endTime;

  factory MakeupSlot.fromJson(Map<dynamic, dynamic> json) => MakeupSlot(
        classDate: _str(json['classDate']),
        startTime: _str(json['startTime']),
        endTime: _str(json['endTime']),
      );

  String get label =>
      '${niceDate(classDate)}, ${niceTimeRange(startTime, endTime)}';
}

class ReportClass {
  const ReportClass({
    required this.classDate,
    required this.startTime,
    required this.endTime,
    required this.attendanceStatus,
    required this.topics,
  });

  final String classDate;
  final String startTime;
  final String endTime;
  final String attendanceStatus;
  final List<TopicItem> topics;

  factory ReportClass.fromJson(Map<dynamic, dynamic> json) => ReportClass(
        classDate: _str(json['classDate']),
        startTime: _str(json['startTime']),
        endTime: _str(json['endTime']),
        attendanceStatus: _str(json['attendanceStatus'], 'Unknown'),
        topics: _list(json['topics'], TopicItem.fromJson),
      );
}

class AbsentDate {
  const AbsentDate({required this.classDate, required this.attendanceStatus});

  final String classDate;
  final String attendanceStatus;

  factory AbsentDate.fromJson(Map<dynamic, dynamic> json) => AbsentDate(
        classDate: _str(json['classDate']),
        attendanceStatus: _str(json['attendanceStatus'], 'Absent'),
      );
}

class MissedTopicItem {
  const MissedTopicItem({
    required this.topicName,
    required this.missedOn,
    required this.state,
    this.makeupClassId,
  });

  final String topicName;
  final List<String> missedOn;

  /// Pending | MakeupScheduled | CompletedInMakeup | AttendedLater
  final String state;
  final int? makeupClassId;

  factory MissedTopicItem.fromJson(Map<dynamic, dynamic> json) =>
      MissedTopicItem(
        topicName: _str(json['topicName'], 'Topic'),
        missedOn: json['missedOn'] is List
            ? (json['missedOn'] as List).map((date) => _str(date)).toList()
            : const [],
        state: _str(json['state'], 'Pending'),
        makeupClassId: _intOrNull(json['makeupClassId']),
      );

  String get stateLabel => switch (state) {
        'Pending' => 'Make-up needed',
        'MakeupScheduled' => 'Make-up scheduled',
        'CompletedInMakeup' => 'Completed in make-up',
        'AttendedLater' => 'Attended in a later class',
        _ => state,
      };
}

/// Full attendance detail of one student in one group.
class StudentAttendanceReport {
  const StudentAttendanceReport({
    required this.studentName,
    required this.courseTitle,
    required this.groupName,
    required this.tutorName,
    required this.figures,
    required this.classes,
    required this.absentDates,
    required this.missedTopics,
  });

  final String studentName;
  final String courseTitle;
  final String groupName;
  final String tutorName;
  final AttendanceFigures figures;
  final List<ReportClass> classes;
  final List<AbsentDate> absentDates;
  final List<MissedTopicItem> missedTopics;

  factory StudentAttendanceReport.fromJson(Map<dynamic, dynamic> json) =>
      StudentAttendanceReport(
        studentName: _str(json['studentName'], 'Student'),
        courseTitle: _str(json['courseTitle'], 'Course'),
        groupName: _str(json['groupName'], 'Study Group'),
        tutorName: _str(json['tutorName'], 'Tutor'),
        figures: AttendanceFigures.fromJson(json),
        classes: _list(json['classes'], ReportClass.fromJson),
        absentDates: _list(json['absentDates'], AbsentDate.fromJson),
        missedTopics: _list(json['missedTopics'], MissedTopicItem.fromJson),
      );
}

class MakeupClassItem {
  const MakeupClassItem({
    required this.makeupClassId,
    this.isOneToOne = false,
    required this.groupName,
    required this.courseTitle,
    required this.tutorName,
    required this.classDate,
    required this.startTime,
    required this.endTime,
    required this.status,
    required this.topics,
    required this.students,
    this.remarks,
    this.roomName,
    this.canBookRoom = false,
  });

  final int makeupClassId;

  /// Booked for one student instead of a study group.
  final bool isOneToOne;
  final String groupName;
  final String courseTitle;
  final String tutorName;
  final String classDate;
  final String startTime;
  final String endTime;

  /// Scheduled | Completed | Cancelled
  final String status;
  final String? remarks;
  final String? roomName;

  /// LT rooms belong to Non-Visiting tutors only.
  final bool canBookRoom;
  final List<TopicItem> topics;
  final List<StudentMark> students;

  factory MakeupClassItem.fromJson(Map<dynamic, dynamic> json) =>
      MakeupClassItem(
        makeupClassId: _int(json['makeupClassId']),
        isOneToOne: json['studentId'] != null,
        groupName: _str(json['groupName'],
            json['studentId'] != null ? 'One-to-one' : 'Study Group'),
        courseTitle: _str(json['courseTitle'], 'Course'),
        tutorName: _str(json['tutorName'], 'Tutor'),
        classDate: _str(json['classDate']),
        startTime: _str(json['startTime']),
        endTime: _str(json['endTime']),
        status: _str(json['status'], 'Scheduled'),
        remarks: _strOrNull(json['remarks']),
        roomName: _strOrNull(json['roomName']),
        canBookRoom: json['canBookRoom'] == true,
        topics: _list(json['topics'], TopicItem.fromJson),
        students: _list(json['students'], StudentMark.fromJson),
      );
}

class MakeupGroupOption {
  const MakeupGroupOption({required this.studyGroupId, required this.groupName});

  final int studyGroupId;
  final String groupName;

  factory MakeupGroupOption.fromJson(Map<dynamic, dynamic> json) =>
      MakeupGroupOption(
        studyGroupId: _int(json['studyGroupId']),
        groupName: _str(json['groupName'], 'Study Group'),
      );
}

class MakeupCourseOption {
  const MakeupCourseOption({
    required this.courseId,
    required this.courseTitle,
    required this.groups,
  });

  final int courseId;
  final String courseTitle;
  final List<MakeupGroupOption> groups;

  factory MakeupCourseOption.fromJson(Map<dynamic, dynamic> json) =>
      MakeupCourseOption(
        courseId: _int(json['courseId']),
        courseTitle: _str(json['courseTitle'], 'Course'),
        groups: _list(json['groups'], MakeupGroupOption.fromJson),
      );
}

class MissedTopicOption {
  const MissedTopicOption({
    required this.topicId,
    required this.topicName,
    required this.studentCount,
  });

  final int topicId;
  final String topicName;
  final int studentCount;

  factory MissedTopicOption.fromJson(Map<dynamic, dynamic> json) =>
      MissedTopicOption(
        topicId: _int(json['topicId']),
        topicName: _str(json['topicName'], 'Topic'),
        studentCount: _int(json['studentCount']),
      );
}

class MissedStudentOption {
  const MissedStudentOption({
    required this.studentId,
    required this.studentName,
    required this.missedTopics,
    required this.alreadyScheduled,
  });

  final int studentId;
  final String studentName;
  final List<TopicItem> missedTopics;
  final List<TopicItem> alreadyScheduled;

  factory MissedStudentOption.fromJson(Map<dynamic, dynamic> json) =>
      MissedStudentOption(
        studentId: _int(json['studentId']),
        studentName: _str(json['studentName'], 'Student'),
        missedTopics: _list(json['missedTopics'], TopicItem.fromJson),
        alreadyScheduled: _list(json['alreadyScheduled'], TopicItem.fromJson),
      );
}

class LtRoomOption {
  const LtRoomOption({required this.ltRoomId, required this.roomName});

  final int ltRoomId;
  final String roomName;

  factory LtRoomOption.fromJson(Map<dynamic, dynamic> json) => LtRoomOption(
        ltRoomId: _int(json['ltRoomId']),
        roomName: _str(json['roomName'], 'LT Room'),
      );
}

/// A topic row on the admin "Topics" screen.
class CourseTopicItem {
  const CourseTopicItem({
    required this.topicId,
    required this.topicName,
    required this.status,
    required this.inUse,
    this.description,
    this.topicOrder,
  });

  final int topicId;
  final String topicName;
  final String? description;
  final int? topicOrder;
  final String status;

  /// Class records refer to it, so deleting only deactivates it.
  final bool inUse;

  bool get isActive => status == 'Active';

  factory CourseTopicItem.fromJson(Map<dynamic, dynamic> json) =>
      CourseTopicItem(
        topicId: _int(json['topicId']),
        topicName: _str(json['topicName'], 'Topic'),
        description: _strOrNull(json['description']),
        topicOrder: _intOrNull(json['topicOrder']),
        status: _str(json['status'], 'Active'),
        inUse: json['inUse'] == true,
      );
}

class CourseTopics {
  const CourseTopics({required this.courseTitle, required this.topics});

  final String courseTitle;
  final List<CourseTopicItem> topics;

  factory CourseTopics.fromJson(Map<dynamic, dynamic> json) => CourseTopics(
        courseTitle: _str(json['courseTitle'], 'Subject'),
        topics: _list(json['topics'], CourseTopicItem.fromJson),
      );
}

// ====================================================================
// SERVICE
// ====================================================================

class AttendanceService {
  AttendanceService._();

  // ------------------------------------------------------------------
  // Response handling
  // ------------------------------------------------------------------

  /// Decoded body of a successful response, otherwise an [AttendanceException].
  static Future<dynamic> read(Future<http.Response> request) async {
    final response = await request;
    final status = response.statusCode;

    if (status >= 200 && status < 300) return ApiClient.decodeJson(response);

    if (status == 401) {
      throw const AttendanceException(
        'Your session has expired. Please log in again.',
        statusCode: 401,
      );
    }
    // ApiClient turns a failed connection into this 500 response.
    if (response.body.contains('Network error occurred')) {
      throw const AttendanceException('Unable to connect to server.');
    }
    throw AttendanceException(
      ApiClient.messageFromBody(response.body) ?? 'Request failed ($status).',
      statusCode: status,
    );
  }

  static Future<List<T>> _readList<T>(
    Future<http.Response> request,
    T Function(Map<dynamic, dynamic>) fromJson,
  ) async =>
      _list(await read(request), fromJson);

  static Future<Map<dynamic, dynamic>> _readMap(
    Future<http.Response> request,
  ) async {
    final data = await read(request);
    if (data is Map) return data;
    throw const AttendanceException('The server returned an invalid response.');
  }

  static Future<String> _readMessage(
    Future<http.Response> request,
    String fallback,
  ) async {
    final data = await read(request);
    return data is Map ? _str(data['message'], fallback) : fallback;
  }

  // ------------------------------------------------------------------
  // Tutor: groups, classes and marking attendance
  // ------------------------------------------------------------------

  static Future<List<TutorAttendanceGroup>> tutorGroups() => _readList(
        ApiClient.get('/api/Attendance/tutor/groups'),
        TutorAttendanceGroup.fromJson,
      );

  static Future<List<GroupClassRecord>> groupClassHistory(int groupId) =>
      _readList(
        ApiClient.get('/api/Attendance/tutor/groups/$groupId/classes'),
        GroupClassRecord.fromJson,
      );

  static Future<List<GroupStudentAttendance>> groupStudents(int groupId) =>
      _readList(
        ApiClient.get('/api/Attendance/tutor/groups/$groupId/students'),
        GroupStudentAttendance.fromJson,
      );

  static Future<ClassFormData> classForm(int groupId) async =>
      ClassFormData.fromJson(await _readMap(
        ApiClient.get('/api/Attendance/tutor/groups/$groupId/class-form'),
      ));

  /// Saves a new class, or corrects a saved one when [groupClassId] is given.
  static Future<String> saveClassAttendance({
    required int groupId,
    required String classDate,
    required String startTime,
    required String endTime,
    required List<int> topicIds,
    required List<StudentMark> attendance,
    String? remarks,
    int? groupClassId,
  }) {
    final body = {
      'classDate': classDate,
      'startTime': startTime,
      'endTime': endTime,
      'remarks': remarks,
      'topicIds': topicIds,
      'attendance': attendance.map(_markToJson).toList(),
    };
    return _readMessage(
      groupClassId == null
          ? ApiClient.post(
              '/api/Attendance/tutor/groups/$groupId/classes', body)
          : ApiClient.put('/api/Attendance/tutor/classes/$groupClassId', body),
      'Attendance saved.',
    );
  }

  static Map<String, dynamic> _markToJson(StudentMark mark) => {
        'studentId': mark.studentId,
        'status': mark.attendanceStatus,
        'remarks': mark.remarks,
      };

  // ------------------------------------------------------------------
  // Student and parent: summary, report and class list
  // ------------------------------------------------------------------

  /// The logged-in student's groups, or a child's when [childId] is given.
  static Future<List<StudentGroupSummary>> summary({int? childId}) => _readList(
        ApiClient.get(childId == null
            ? '/api/Attendance/student/summary'
            : '/api/Attendance/parent/children/$childId/summary'),
        StudentGroupSummary.fromJson,
      );

  /// Every course of the student, with the low attendance warning.
  static Future<List<CourseAttendance>> courses({int? childId}) => _readList(
        ApiClient.get(childId == null
            ? '/api/Attendance/student/courses'
            : '/api/Attendance/parent/children/$childId/courses'),
        CourseAttendance.fromJson,
      );

  /// [studentId] is required for tutors and parents.
  static Future<StudentAttendanceReport> report({
    required AttendanceRole role,
    required int groupId,
    int? studentId,
  }) async {
    final path = switch (role) {
      AttendanceRole.tutor =>
        '/api/Attendance/tutor/groups/$groupId/students/$studentId',
      AttendanceRole.student => '/api/Attendance/student/groups/$groupId',
      AttendanceRole.parent =>
        '/api/Attendance/parent/children/$studentId/groups/$groupId',
    };
    return StudentAttendanceReport.fromJson(
      await _readMap(ApiClient.get(path)),
    );
  }

  static Future<List<ScheduledGroupClass>> memberClasses(int groupId) =>
      _readList(
        ApiClient.get('/api/Attendance/student/groups/$groupId/classes'),
        ScheduledGroupClass.fromJson,
      );

  // ------------------------------------------------------------------
  // Make-up classes
  // ------------------------------------------------------------------

  static Future<List<MakeupClassItem>> makeupClasses({
    required AttendanceRole role,
    int? studentId,
  }) =>
      _readList(
        ApiClient.get(switch (role) {
          AttendanceRole.tutor => '/api/MakeupClass/tutor',
          AttendanceRole.student => '/api/MakeupClass/student',
          AttendanceRole.parent =>
            '/api/MakeupClass/parent/children/$studentId',
        }),
        MakeupClassItem.fromJson,
      );

  static Future<MakeupClassItem> makeupClass(int makeupClassId) async =>
      MakeupClassItem.fromJson(
        await _readMap(ApiClient.get('/api/MakeupClass/$makeupClassId')),
      );

  static Future<List<MakeupCourseOption>> makeupCourses() => _readList(
        ApiClient.get('/api/MakeupClass/tutor/courses'),
        MakeupCourseOption.fromJson,
      );

  static Future<List<LtRoomOption>> rooms() => _readList(
        ApiClient.get('/api/MakeupClass/tutor/rooms'),
        LtRoomOption.fromJson,
      );

  /// Only the rooms that can still be booked at this date and time.
  static Future<List<LtRoomOption>> freeRooms(
    String date,
    String start,
    String end,
  ) =>
      _readList(
        ApiClient.get(
          '/api/MakeupClass/tutor/rooms?date=$date'
          '&start=${Uri.encodeQueryComponent(start)}'
          '&end=${Uri.encodeQueryComponent(end)}',
        ),
        LtRoomOption.fromJson,
      );

  static Future<List<MakeupSlot>> makeupSlots(Iterable<int> studentIds) =>
      _readList(
        ApiClient.get(
          '/api/MakeupClass/tutor/slots'
          '?${studentIds.map((id) => 'studentIds=$id').join('&')}',
        ),
        MakeupSlot.fromJson,
      );

  static Future<String> changeMakeupRoom(int makeupClassId, int? ltRoomId) =>
      _readMessage(
        ApiClient.put('/api/MakeupClass/tutor/$makeupClassId/room', {
          'ltRoomId': ltRoomId,
        }),
        'Room changed.',
      );

  static Future<List<MissedTopicOption>> missedTopics(int groupId) => _readList(
        ApiClient.get('/api/MakeupClass/tutor/groups/$groupId/missed-topics'),
        MissedTopicOption.fromJson,
      );

  static Future<List<MissedStudentOption>> missedStudents(
    int groupId,
    List<int> topicIds,
  ) =>
      _readList(
        ApiClient.get(
          '/api/MakeupClass/tutor/groups/$groupId/missed-students'
          '?${topicIds.map((id) => 'topicIds=$id').join('&')}',
        ),
        MissedStudentOption.fromJson,
      );

  static Future<String> createMakeupClass({
    int? groupId,
    int? studentId,
    int? courseId,
    required String classDate,
    required String startTime,
    required String endTime,
    required List<int> topicIds,
    required List<int> studentIds,
    int? ltRoomId,
    String? remarks,
  }) =>
      _readMessage(
        ApiClient.post('/api/MakeupClass/tutor', {
          'studyGroupId': groupId,
          'studentId': studentId,
          'courseId': courseId,
          'classDate': classDate,
          'startTime': startTime,
          'endTime': endTime,
          'ltRoomId': ltRoomId,
          'remarks': remarks,
          'topicIds': topicIds,
          'studentIds': studentIds,
        }),
        'Make-up class scheduled and students notified.',
      );

  static Future<String> saveMakeupAttendance(
    int makeupClassId,
    List<StudentMark> attendance,
  ) =>
      _readMessage(
        ApiClient.put('/api/MakeupClass/tutor/$makeupClassId/attendance', {
          'attendance': attendance.map(_markToJson).toList(),
        }),
        'Make-up attendance saved.',
      );

  static Future<String> cancelMakeupClass(int makeupClassId) => _readMessage(
        ApiClient.put('/api/MakeupClass/tutor/$makeupClassId/cancel', null),
        'Make-up class cancelled.',
      );

  // ------------------------------------------------------------------
  // Admin: topics of a subject
  // ------------------------------------------------------------------

  static Future<CourseTopics> courseTopics(int courseId) async =>
      CourseTopics.fromJson(
        await _readMap(ApiClient.get('/api/Topic/course/$courseId')),
      );

  static Future<String> addTopics(
    int courseId,
    List<String> names, {
    String? description,
  }) =>
      _readMessage(
        ApiClient.post('/api/Topic/course/$courseId', {
          'topics': names
              .map((name) => {'topicName': name, 'description': description})
              .toList(),
        }),
        'Topic added.',
      );

  static Future<String> updateTopic(
    CourseTopicItem topic, {
    String? topicName,
    String? description,
    String? status,
  }) =>
      _readMessage(
        ApiClient.put('/api/Topic/${topic.topicId}', {
          'topicName': topicName ?? topic.topicName,
          'description': description ?? topic.description,
          'topicOrder': topic.topicOrder,
          'status': status ?? topic.status,
        }),
        'Topic updated.',
      );

  static Future<String> deleteTopic(int topicId) => _readMessage(
        ApiClient.delete('/api/Topic/$topicId'),
        'Topic deleted.',
      );
}
