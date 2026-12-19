import 'package:flutter/foundation.dart';

import 'package:house_of_tutor/services/api_client.dart';

// =====================================================
// CLASS REMINDER SERVICE
//
// Talks to the backend reminder API:
//
//   GET  /api/Reminder/pending
//       -> un-accepted reminders of the logged-in
//          Tutor / Student (the 15-minute window,
//          calculated in the BACKEND)
//
//   POST /api/Reminder/accept   { "requestId": 123 }
//       -> marks MY reminder as accepted;
//          the backend never sends it to me again
//
//   GET  /api/Reminder/status/{requestId}
//       -> tutorAccepted / studentAccepted / bothAccepted
// =====================================================

class ClassReminderItem {
  final int reminderId;
  final int requestId;
  final String recipientRole; // 'Tutor' | 'Student'

  final String courseTitle;
  final String day;
  final String time;
  final String classDate; // 'yyyy-MM-dd' or ''
  final DateTime? classStart;
  final int? minutesUntilClass;

  final int sentCount;
  final DateTime? lastSentAt;

  final String tutorName;
  final String studentName;

  const ClassReminderItem({
    required this.reminderId,
    required this.requestId,
    required this.recipientRole,
    required this.courseTitle,
    required this.day,
    required this.time,
    required this.classDate,
    required this.classStart,
    required this.minutesUntilClass,
    required this.sentCount,
    required this.lastSentAt,
    required this.tutorName,
    required this.studentName,
  });

  factory ClassReminderItem.fromJson(Map<String, dynamic> json) {
    return ClassReminderItem(
      reminderId: _toInt(json['reminderId']) ?? 0,
      requestId: _toInt(json['requestId']) ?? 0,
      recipientRole: _text(json['recipientRole'], ''),
      courseTitle: _text(json['courseTitle'], 'Class'),
      day: _text(json['day'], ''),
      time: _text(json['time'], ''),
      classDate: _text(json['classDate'], ''),
      classStart: _parseDateTime(json['classStart']),
      minutesUntilClass: _toInt(json['minutesUntilClass']),
      sentCount: _toInt(json['sentCount']) ?? 0,
      lastSentAt: _parseDateTime(json['lastSentAt']),
      tutorName: _text(json['tutorName'], 'Tutor'),
      studentName: _text(json['studentName'], 'Student'),
    );
  }

  // The OTHER party, from my point of view
  String get counterpartName =>
      recipientRole == 'Tutor' ? studentName : tutorName;

  String get counterpartRoleLabel =>
      recipientRole == 'Tutor' ? 'Student' : 'Tutor';

  // -----------------------------------------------------
  // Defensive parsing helpers (backend may send nulls)
  // -----------------------------------------------------

  static int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim());
  }

  static String _text(dynamic value, String fallback) {
    if (value == null) return fallback;

    final String result = value.toString().trim();

    if (result.isEmpty || result.toLowerCase() == 'null') {
      return fallback;
    }

    return result;
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;

    try {
      return DateTime.parse(value.toString());
    } catch (_) {
      return null;
    }
  }
}

// =====================================================
// RESULT OF POST /api/Reminder/accept
// =====================================================

class AcceptReminderResult {
  final bool success;
  final String message;
  final bool bothAccepted;
  final bool alreadyAccepted;

  const AcceptReminderResult({
    required this.success,
    required this.message,
    this.bothAccepted = false,
    this.alreadyAccepted = false,
  });
}

// =====================================================
// RESULT OF GET /api/Reminder/status/{requestId}
// =====================================================

class ReminderStatus {
  final int requestId;
  final bool tutorAccepted;
  final bool studentAccepted;
  final bool bothAccepted;

  const ReminderStatus({
    required this.requestId,
    required this.tutorAccepted,
    required this.studentAccepted,
    required this.bothAccepted,
  });
}

class ReminderService {
  ReminderService._();

  // =====================================================
  // GET /api/Reminder/pending
  //
  // 200 -> list of un-accepted reminders
  // 404 -> parent/admin logged in (no reminders) -> []
  // =====================================================

  static Future<List<ClassReminderItem>> fetchPending() async {
    final response = await ApiClient.get('/api/Reminder/pending');

    debugPrint('Reminders Status: ${response.statusCode}');
    debugPrint('Reminders Body: ${response.body}');

    // The old API returned 404 when a non-Student/Tutor called this route.
    // Treat it as an empty list; the watcher now only polls these two roles.
    if (response.statusCode == 404) return [];

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        ApiClient.messageFromBody(response.body) ??
            'Could not load class reminders (HTTP ${response.statusCode}).',
      );
    }

    final dynamic decoded = await ApiClient.decodeJson(response);
    final dynamic rows = decoded is List
        ? decoded
        : decoded is Map
            ? decoded['reminders']
            : null;

    if (rows is! List) {
      throw Exception('The server returned an invalid reminders response.');
    }

    return rows
        .whereType<Map>()
        .map(
          (item) => ClassReminderItem.fromJson(
            Map<String, dynamic>.from(item),
          ),
        )
        .where((item) => item.requestId > 0)
        .toList();
  }

  // =====================================================
  // POST /api/Reminder/accept
  // Body: { "requestId": 123 }
  //
  // After a SUCCESSFUL accept the backend NEVER sends
  // this reminder to this person again.
  // =====================================================

  static Future<AcceptReminderResult> accept(
    int requestId,
  ) async {
    try {
      final response = await ApiClient.post(
        '/api/Reminder/accept',
        {'requestId': requestId},
      );

      debugPrint('Accept Reminder Status: ${response.statusCode}');
      debugPrint('Accept Reminder Body: ${response.body}');

      final dynamic decoded =
          await ApiClient.decodeJson(response);

      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          decoded is Map) {
        return AcceptReminderResult(
          success: true,
          message:
              decoded['message']?.toString() ??
              'Reminder accepted successfully',
          bothAccepted: decoded['bothAccepted'] == true,
          alreadyAccepted: decoded['alreadyAccepted'] == true,
        );
      }

      return AcceptReminderResult(
        success: false,
        message:
            ApiClient.messageFromBody(response.body) ??
            'Failed to accept reminder '
                '(Status: ${response.statusCode})',
      );
    } catch (e) {
      debugPrint('accept Reminder Error: $e');
      return AcceptReminderResult(
        success: false,
        message: 'An error occurred: $e',
      );
    }
  }

  // =====================================================
  // GET /api/Reminder/status/{requestId}
  // =====================================================

  static Future<ReminderStatus?> fetchStatus(
    int requestId,
  ) async {
    try {
      final response = await ApiClient.get(
        '/api/Reminder/status/$requestId',
      );

      if (response.statusCode >= 200 &&
          response.statusCode < 300) {
        final dynamic decoded =
            await ApiClient.decodeJson(response);

        if (decoded is Map) {
          return ReminderStatus(
            requestId: requestId,
            tutorAccepted: decoded['tutorAccepted'] == true,
            studentAccepted: decoded['studentAccepted'] == true,
            bothAccepted: decoded['bothAccepted'] == true,
          );
        }
      }

      return null;
    } catch (e) {
      debugPrint('fetchStatus Error: $e');
      return null;
    }
  }
}
