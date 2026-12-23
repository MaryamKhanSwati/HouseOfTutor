import 'package:house_of_tutor/services/api_client.dart';
import 'package:house_of_tutor/services/attendance_service.dart';
import 'package:http/http.dart';

// ====================================================================
// STUDENT PERFORMANCE  (PerformanceController -> /api/performance/...)
// ====================================================================

int _int(dynamic value) => (value as num?)?.toInt() ?? 0;

double _double(dynamic value) => (value as num?)?.toDouble() ?? 0;

String? _text(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

List<T> _list<T>(dynamic value, T Function(Map<dynamic, dynamic>) fromJson) =>
    value is List ? value.whereType<Map>().map(fromJson).toList() : <T>[];

/// A student linked to the logged-in tutor.
class PerformanceStudent {
  const PerformanceStudent({required this.studentId, required this.name});

  final int studentId;
  final String name;

  factory PerformanceStudent.fromJson(Map<dynamic, dynamic> json) => PerformanceStudent(
        studentId: _int(json['studentId']),
        name: _text(json['name']) ?? 'Student',
      );
}

class CoursePerformance {
  const CoursePerformance({
    required this.courseTitle,
    required this.grade,
    required this.totalClasses,
    required this.completedClasses,
    required this.completionPercentage,
    required this.attendanceRecords,
    required this.attendancePercentage,
  });

  final String courseTitle;
  final String? grade;
  final int totalClasses;
  final int completedClasses;
  final double completionPercentage;
  final int attendanceRecords;
  final double attendancePercentage;

  factory CoursePerformance.fromJson(Map<dynamic, dynamic> json) => CoursePerformance(
        courseTitle: _text(json['courseTitle']) ?? 'Course',
        grade: _text(json['grade']),
        totalClasses: _int(json['totalClasses']),
        completedClasses: _int(json['completedClasses']),
        completionPercentage: _double(json['completionPercentage']),
        attendanceRecords: _int(json['attendanceRecords']),
        attendancePercentage: _double(json['attendancePercentage']),
      );
}

class CourseGrade {
  const CourseGrade({
    required this.title,
    required this.grade,
    required this.marksObtained,
    required this.totalMarks,
  });

  final String title;
  final String? grade;

  /// Null for letter grades such as "A" or "B+".
  final double? marksObtained;
  final int totalMarks;

  factory CourseGrade.fromJson(Map<dynamic, dynamic> json) => CourseGrade(
        title: _text(json['title']) ?? 'Course grade',
        grade: _text(json['grade']),
        marksObtained: (json['marksObtained'] as num?)?.toDouble(),
        totalMarks: _int(json['totalMarks']),
      );
}

class PerformanceAttendance {
  const PerformanceAttendance({
    required this.courseTitle,
    required this.attendanceStatus,
    required this.classType,
    required this.date,
    required this.remarks,
  });

  final String courseTitle;
  final String attendanceStatus;

  /// "Group class" or "Make-up class"
  final String? classType;
  final String? date;
  final String? remarks;

  factory PerformanceAttendance.fromJson(Map<dynamic, dynamic> json) => PerformanceAttendance(
        courseTitle: _text(json['courseTitle']) ?? 'Course',
        attendanceStatus: _text(json['attendanceStatus']) ?? 'Unknown',
        classType: _text(json['classType']),
        date: _text(json['classDate']) ?? _text(json['markedAt']),
        remarks: _text(json['remarks']),
      );
}

class TutorFeedbackNote {
  const TutorFeedbackNote({
    required this.note,
    required this.courseTitle,
    required this.tutorName,
    required this.rating,
    required this.createdAt,
  });

  final String note;
  final String? courseTitle;
  final String? tutorName;
  final int? rating;
  final String? createdAt;

  factory TutorFeedbackNote.fromJson(Map<dynamic, dynamic> json) => TutorFeedbackNote(
        note: _text(json['note']) ?? 'Tutor feedback',
        courseTitle: _text(json['courseTitle']),
        tutorName: _text(json['tutorName']),
        rating: (json['rating'] as num?)?.toInt(),
        createdAt: _text(json['createdAt']),
      );
}

class PerformanceReport {
  const PerformanceReport({
    this.studentId = 0,
    required this.studentName,
    required this.attendancePercentage,
    required this.attendanceRecords,
    required this.averageMarks,
    required this.gradedCourses,
    required this.totalClasses,
    required this.completedClasses,
    required this.courses,
    required this.marks,
    required this.attendance,
    required this.notes,
  });

  final int studentId;
  final String studentName;
  final double attendancePercentage;
  final int attendanceRecords;

  /// Null when the student has no numeric grade.
  final double? averageMarks;
  final int gradedCourses;
  final int totalClasses;
  final int completedClasses;
  final List<CoursePerformance> courses;
  final List<CourseGrade> marks;
  final List<PerformanceAttendance> attendance;
  final List<TutorFeedbackNote> notes;

  factory PerformanceReport.fromJson(Map<dynamic, dynamic> json) => PerformanceReport(
        studentId: _int(json['studentId']),
        studentName: _text(json['studentName']) ?? 'Student',
        attendancePercentage: _double(json['attendancePercentage']),
        attendanceRecords: _int(json['attendanceRecords']),
        averageMarks: (json['averageMarks'] as num?)?.toDouble(),
        gradedCourses: _int(json['gradedCourses']),
        totalClasses: _int(json['totalClasses']),
        completedClasses: _int(json['completedClasses']),
        courses: _list(json['courses'], CoursePerformance.fromJson),
        marks: _list(json['marks'], CourseGrade.fromJson),
        attendance: _list(json['attendance'], PerformanceAttendance.fromJson),
        notes: _list(json['notes'], TutorFeedbackNote.fromJson),
      );
}

class PerformanceService {
  PerformanceService._();

  /// The logged-in student's own report.
  static Future<PerformanceReport> mine() => _report('/api/performance/mine');

  /// Students of the logged-in tutor.
  static Future<List<PerformanceStudent>> students() async => _list(
        await AttendanceService.read(
          ApiClient.get('/api/performance/students'),
        ),
        PerformanceStudent.fromJson,
      );

  /// One of the tutor's students, limited to that tutor's courses.
  static Future<PerformanceReport> ofStudent(int studentId) =>
      _report('/api/performance/students/$studentId');

  static Future<PerformanceReport> _report(String path) async {
    final data = await AttendanceService.read(ApiClient.get(path));
    if (data is Map) return PerformanceReport.fromJson(data);
    throw const AttendanceException('The server returned an invalid response.');
  }
}
